extends TestCase
## Suelo anti-degeneración del acto 1 (GDD §4.1). Dos contratos:
## 1) ESTRUCTURAL: el plasma solo lo pagan élite/jefe → la primera híbrida de una
##    run solo puede pelear contra el JEFE (los combates normales van antes).
## 2) ARITMÉTICO (cota peor-caso, más fuerte que una sim semillada): para CADA
##    híbrida alcanzable, el daño máximo del turno 1 con la mano IDEAL —híbrida +
##    el mejor relleno posible del pool, con todos los bonus de partes
##    alcanzables y el veneno contado 1:1— no mata al jefe.


func test_plasma_only_from_elite_and_boss_nodes() -> void:
	var db := Db.load_all()
	for node in db.encounters():
		if node.get("type", "") == "combat":
			for eid in node.get("pool", []):
				assert_eq(db.enemy(eid).drops_plasma, false,
					"un combate normal no puede pagar plasma (rompería el suelo)")
	assert_true(db.enemy("enemy_mantis_veterana").drops_plasma, "la élite paga plasma")
	assert_true(db.enemy("enemy_colmena_alfa").drops_plasma, "el jefe paga plasma")


func test_no_reachable_hybrid_kills_boss_turn_one() -> void:
	var db := Db.load_all()
	var boss_hp := _boss_hp(db)
	var dmg_bonus := _max_reachable_stat(db, "damage_bonus")
	var pudredumbre_bonus := _max_reachable_stat(db, "pudredumbre_bonus")
	# Mejor daño de relleno por energía sobrante (knapsack sin límite de copias —
	# cota superior a cualquier mano real). POR MAZO: una run juega un solo mazo,
	# así que el relleno del par leproso no puede ser oro burgués ni al revés.
	var filler_by_deck := {
		"leproso": _best_filler_damage(db, dmg_bonus, pudredumbre_bonus, "leproso"),
		"coinflip": _best_filler_damage(db, dmg_bonus, pudredumbre_bonus, "coinflip"),
		"mago": _best_filler_damage(db, dmg_bonus, pudredumbre_bonus, "mago"),
	}
	var implemented: Array = []
	for t in db.all_cards():
		if t.implemented:
			implemented.append(t)
	var checked := 0
	for i in implemented.size():
		# `range(i, …)` y no `range(i + 1, …)`: desde que una familia fusiona consigo
		# misma, dos copias de la misma plantilla son un par legal en juego, y ese
		# par quedaba fuera del contrato.
		for j in range(i, implemented.size()):
			var ta: CardTemplate = implemented[i]
			var tb: CardTemplate = implemented[j]
			# Mazos distintos no se funden (can_fuse los corta): par inalcanzable.
			if ta.deck != tb.deck:
				continue
			if not Fusion.compatible(ta.family, tb.family, db.fusion_blocked):
				continue
			checked += 1
			var h := Fusion.fuse(CardInstance.create(ta.id, 1), CardInstance.create(tb.id, 2), db, 3)
			var cost: int = h.effective_cost(db)
			if cost > 3:
				continue  # injugable en el turno 1: el suelo se cumple trivialmente
			var filler: Array = filler_by_deck[ta.deck]
			var total: int = _card_damage(h.effective_effects(db), dmg_bonus, pudredumbre_bonus) + filler[3 - cost]
			assert_true(total < boss_hp,
				"%s: %d de daño máximo turno 1 >= %d HP del jefe (fusión degenerada)" % [h.fusion_name, total, boss_hp])
	assert_true(checked > 0, "hay pares fusionables que comprobar")
	# Y el suelo BASE sin fusión también aguanta, en LOS DOS mazos:
	assert_true(filler_by_deck["leproso"][3] < boss_hp,
		"ni la mejor mano leprosa sin híbrida mata al jefe turno 1")
	assert_true(filler_by_deck["coinflip"][3] < boss_hp,
		"ni la mejor mano burguesa (moneda al brazo bueno) mata al jefe turno 1")
	assert_true(filler_by_deck["mago"][3] < boss_hp,
		"ni la mejor mano del mago mata al jefe turno 1")


## EL CONTRATO QUE FALTABA. El test de arriba mide `Fusion.fuse`, que es la híbrida
## GENÉRICA — y esa solo la usa hoy el sacrificio en combate. La fusión permanente
## que recibe el jugador la hace `Amalgam.make`, que sobreescribe coste y efectos con
## la carta AUTORADA de `data/fusion_archetypes.json`. Ningún test enfrentaba esos
## números al jefe, así que el suelo se estaba verificando sobre la función
## equivocada: al abrir las familias, 10 de las 16 llaves pasaron de contenido muerto
## a contenido jugable sin que nada las mirase.
##
## Y aquí el presupuesto NO es 3 de energía fijo: una carta que da energía se paga
## sola y agranda la mano del mismo turno. Ese es justo el agujero por el que se
## colaba el peor caso.
func test_no_reachable_archetype_kills_boss_turn_one() -> void:
	var db := Db.load_all()
	var boss_hp := _boss_hp(db)
	var dmg_bonus := _max_reachable_stat(db, "damage_bonus")
	var pudredumbre_bonus := _max_reachable_stat(db, "pudredumbre_bonus")
	var filler := _best_filler_damage(db, dmg_bonus, pudredumbre_bonus)
	var checked := 0
	for arm in db.fusion_archetypes:
		# El JSON trae también un `_doc` que es un array de texto: no es un brazo.
		if not (db.fusion_archetypes[arm] is Dictionary):
			continue
		for key in (db.fusion_archetypes[arm] as Dictionary):
			var arch: Dictionary = db.fusion_archetypes[arm][key]
			var effects: Array = arch.get("effects", [])
			var cost: int = int(arch.get("cost", 0))
			# Presupuesto real del turno 1: la base, menos lo que cuesta la carta, más
			# lo que la propia carta devuelve.
			var budget: int = CombatEngine.BASE_ENERGY - cost + _card_energy(effects)
			if budget < 0:
				continue  # injugable en el turno 1
			checked += 1
			var total: int = _card_damage(effects, dmg_bonus, pudredumbre_bonus) \
				+ filler[mini(budget, filler.size() - 1)]
			assert_true(total < boss_hp,
				"%s (%s %s): %d de daño máximo turno 1 >= %d HP del jefe" % [
					arch.get("name", key), arm, key, total, boss_hp])
	assert_true(checked > 0, "hay arquetipos que comprobar")


## Y el mismo contrato para LA ESCALERA. Es el mismo error de antes, un piso más
## arriba: `data/rungs.json` manda sobre `fusion_archetypes.json`, así que una carta
## de peldaño degenerada pasaría por delante de todo lo que ya vigilábamos. Cada
## peldaño nuevo que se escriba entra aquí solo, sin tocar el test.
func test_no_reachable_rung_kills_boss_turn_one() -> void:
	var db := Db.load_all()
	var boss_hp := _boss_hp(db)
	var dmg_bonus := _max_reachable_stat(db, "damage_bonus")
	var pudre_bonus := _max_reachable_stat(db, "pudredumbre_bonus")
	var filler := _best_filler_damage(db, dmg_bonus, pudre_bonus)
	var checked := 0
	for key in db.rungs:
		# El JSON trae un `_doc` que es un array de texto: no es una carta.
		if not (db.rungs[key] is Dictionary):
			continue
		var arch: Dictionary = db.rungs[key]
		var effects: Array = arch.get("effects", [])
		var cost: int = int(arch.get("cost", 0))
		var budget: int = CombatEngine.BASE_ENERGY - cost + _card_energy(effects)
		if budget < 0:
			continue
		checked += 1
		var total: int = _card_damage(effects, dmg_bonus, pudre_bonus) \
			+ filler[mini(budget, filler.size() - 1)]
		assert_true(total < boss_hp,
			"%s (%s): %d de daño máximo turno 1 >= %d HP del jefe" % [
				arch.get("name", key), key, total, boss_hp])
	assert_true(checked > 0, "hay peldaños que comprobar")


## DOS PELDAÑOS EN LA MISMA MANO. Desde que una híbrida vuelve a fusionarse, el
## plasma de un acto da para varias cartas de escalera, y el contrato de "una sola
## carta forjada + relleno" se quedó corto: mide un mundo que ya no existe.
##
## El plasma llega por la ruta AMALGAMA de cada victoria más el drop de la élite, así
## que antes del jefe caben holgadamente dos forjas. Se cogen las dos peores del
## catálogo —no hace falta que sean alcanzables juntas: es una cota superior— y se
## comprueba que ni así se resuelve el jefe en el turno 1.
func test_dos_peldanos_en_la_misma_mano_no_matan_al_jefe() -> void:
	var db := Db.load_all()
	var boss_hp := _boss_hp(db)
	var dmg_bonus := _max_reachable_stat(db, "damage_bonus")
	var pudre_bonus := _max_reachable_stat(db, "pudredumbre_bonus")
	var filler := _best_filler_damage(db, dmg_bonus, pudre_bonus)
	# Cada carta como {dano, coste, energia}: se ordenan por lo que aportan y se
	# juntan las dos de arriba.
	var cartas: Array = []
	for key in db.rungs:
		if not (db.rungs[key] is Dictionary):
			continue
		var arch: Dictionary = db.rungs[key]
		var effects: Array = arch.get("effects", [])
		cartas.append({
			"nombre": arch.get("name", key),
			"dano": _card_damage(effects, dmg_bonus, pudre_bonus),
			"neto": int(arch.get("cost", 0)) - _card_energy(effects),
		})
	# TODAS las parejas, no solo las dos de más daño: la pareja peligrosa suele ser
	# una cara y bestia con otra que se paga sola, no las dos más bestias —esas
	# normalmente ni caben en el turno. Coger solo el top 2 hacía que el test se
	# saliera por la puerta de atrás sin comprobar nada y pasara en verde.
	var checked := 0
	for i in cartas.size():
		for j in range(i + 1, cartas.size()):
			var a: Dictionary = cartas[i]
			var b: Dictionary = cartas[j]
			var budget: int = CombatEngine.BASE_ENERGY - int(a["neto"]) - int(b["neto"])
			if budget < 0:
				continue   # no caben las dos en el turno 1
			checked += 1
			var total: int = int(a["dano"]) + int(b["dano"]) \
				+ filler[mini(budget, filler.size() - 1)]
			assert_true(total < boss_hp,
				"%s + %s: %d de daño turno 1 >= %d HP del jefe (dos forjas resuelven el acto)" % [
					a["nombre"], b["nombre"], total, boss_hp])
	assert_true(checked > 0, "ninguna pareja de peldaños cabe en un turno: el test no mira nada")


## Energía NETA que la carta devuelve al jugarla. Una TIRADA aporta su brazo más
## generoso: cota peor-caso, la moneda puede caer de ese lado.
func _card_energy(effects: Array) -> int:
	var total := 0
	for eff in effects:
		if eff.get("op", "") == "energy":
			total += int(eff["amount"])
		elif eff.get("op", "") == "flip":
			total += maxi(_card_energy(eff.get("win", []) as Array),
				_card_energy(eff.get("lose", []) as Array))
	return total


func _boss_hp(db: Db) -> int:
	for e in db.enemies.values():
		if e.is_boss:
			return e.max_hp
	fail_test("no hay jefe en los datos")
	return 0


## Cota superior de los bonus permanentes que puedes llevar encima al llegar al
## jefe. Vale CERO desde que se retiró la criatura de partes (28 jul): el jugador
## ya no tiene cuerpo que injertar, y lo permanente son los SELLOS, que no suman
## daño plano — reescriben la carta.
##
## Se deja la función en vez de borrar sus cuatro llamadas porque la cota vuelve
## a hacer falta el día que algo dé daño plano permanente. Antes leía
## `db.all_parts()`, que ya no existe: la llamada cortaba los cuatro tests del
## suelo A MITAD y el runner los daba por verdes.
func _max_reachable_stat(_db: Db, _stat: String) -> int:
	return 0


## Daño potencial turno-1 de una carta: golpes con bonus + veneno contado 1:1.
## Una TIRADA cuenta su brazo de MÁS daño (la moneda puede caer ahí: peor caso).
## El multiplicador del DOBLE O NADA queda fuera a propósito: exige N caras
## seguidas (probabilidad 2^-N) y este suelo vigila lo GARANTIZADO, no la
## varianza que es la tesis del mazo.
func _card_damage(effects: Array, dmg_bonus: int, pudredumbre_bonus: int) -> int:
	var total := 0
	for eff in effects:
		match eff.get("op", ""):
			"damage":
				total += int(eff["amount"]) + dmg_bonus
			"apply_power":
				# Todo DoT sobre el enemigo cuenta 1:1: pudredumbre (carne),
				# quemadura y enredo (elementos del mago).
				if eff.get("power", "") == "pudredumbre":
					total += int(eff["stacks"]) + pudredumbre_bonus
				elif eff.get("power", "") in ["quemadura", "enredo"] \
						and eff.get("target", "") != "self":
					total += int(eff["stacks"])
			"flip":
				total += maxi(
					_card_damage(eff.get("win", []) as Array, dmg_bonus, pudredumbre_bonus),
					_card_damage(eff.get("lose", []) as Array, dmg_bonus, pudredumbre_bonus))
	return total


## Techo del presupuesto de energía que la tabla sabe contestar. La base son 3, y
## una carta que devuelve energía puede subirlo: se deja holgura para que el
## arquetipo más generoso siga cayendo dentro de la tabla y no se lea recortado.
const ENERGY_CEIL := 8

## dp[e] = mejor daño con e de energía usando cartas implementadas sin límite de
## copias (unbounded knapsack — cota superior a cualquier mano real). `deck`
## filtra el pool: las manos reales no mezclan mazos.
func _best_filler_damage(db: Db, dmg_bonus: int, pudredumbre_bonus: int, deck: String = "leproso") -> Array:
	for t in db.all_cards():
		# Una carta gratis con daño haría infinita la cota (infinitas copias):
		if t.implemented and t.cost <= 0 and _card_damage(t.effects, dmg_bonus, pudredumbre_bonus) > 0:
			fail_test("carta de coste 0 con daño: %s (rompe la cota del suelo)" % t.id)
	var dp: Array = []
	dp.resize(ENERGY_CEIL + 1)
	dp.fill(0)
	for e in range(1, ENERGY_CEIL + 1):
		for t in db.all_cards():
			if not t.implemented or t.deck != deck or t.cost <= 0 or t.cost > e:
				continue
			var dmg := _card_damage(t.effects, dmg_bonus, pudredumbre_bonus)
			dp[e] = maxi(dp[e], dp[e - t.cost] + dmg)
	return dp
