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
	var venom_bonus := _max_reachable_stat(db, "venom_bonus")
	# Mejor daño de relleno por energía sobrante (knapsack sin límite de copias —
	# cota superior a cualquier mano real):
	var filler := _best_filler_damage(db, dmg_bonus, venom_bonus)
	var implemented: Array = []
	for t in db.all_cards():
		if t.implemented:
			implemented.append(t)
	var checked := 0
	for i in implemented.size():
		for j in range(i + 1, implemented.size()):
			var ta: CardTemplate = implemented[i]
			var tb: CardTemplate = implemented[j]
			if not Fusion.compatible(ta.family, tb.family, db.fusion_pairs):
				continue
			checked += 1
			var h := Fusion.fuse(CardInstance.create(ta.id, 1), CardInstance.create(tb.id, 2), db, 3)
			var cost: int = h.effective_cost(db)
			if cost > 3:
				continue  # injugable en el turno 1: el suelo se cumple trivialmente
			var total: int = _card_damage(h.effective_effects(db), dmg_bonus, venom_bonus) + filler[3 - cost]
			assert_true(total < boss_hp,
				"%s: %d de daño máximo turno 1 >= %d HP del jefe (fusión degenerada)" % [h.fusion_name, total, boss_hp])
	assert_true(checked > 0, "hay pares fusionables que comprobar")
	# Y el suelo BASE sin fusión también aguanta:
	assert_true(filler[3] < boss_hp, "ni la mejor mano sin híbrida mata al jefe turno 1")


func _boss_hp(db: Db) -> int:
	for e in db.enemies.values():
		if e.is_boss:
			return e.max_hp
	fail_test("no hay jefe en los datos")
	return 0


## Cota superior burda y automática: suma del stat en TODAS las partes a nivel 1.
## Ninguna criatura pre-jefe puede superarla (harvest 1:1, 4 nodos de combate).
func _max_reachable_stat(db: Db, stat: String) -> int:
	var total := 0
	for p in db.all_parts():
		total += int(p.per_level.get(stat, 0))
	return total


## Daño potencial turno-1 de una carta: golpes con bonus + veneno contado 1:1.
func _card_damage(effects: Array, dmg_bonus: int, venom_bonus: int) -> int:
	var total := 0
	for eff in effects:
		match eff.get("op", ""):
			"damage":
				total += int(eff["amount"]) + dmg_bonus
			"apply_power":
				if eff.get("power", "") == "venom":
					total += int(eff["stacks"]) + venom_bonus
	return total


## dp[e] = mejor daño con e de energía usando cartas implementadas sin límite de
## copias (unbounded knapsack — cota superior a cualquier mano real).
func _best_filler_damage(db: Db, dmg_bonus: int, venom_bonus: int) -> Array:
	for t in db.all_cards():
		# Una carta gratis con daño haría infinita la cota (infinitas copias):
		if t.implemented and t.cost <= 0 and _card_damage(t.effects, dmg_bonus, venom_bonus) > 0:
			fail_test("carta de coste 0 con daño: %s (rompe la cota del suelo)" % t.id)
	var dp: Array = [0, 0, 0, 0]
	for e in range(1, 4):
		for t in db.all_cards():
			if not t.implemented or t.cost <= 0 or t.cost > e:
				continue
			var dmg := _card_damage(t.effects, dmg_bonus, venom_bonus)
			dp[e] = maxi(dp[e], dp[e - t.cost] + dmg)
	return dp
