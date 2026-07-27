extends TestCase
## T40-T47: AMALGAMAMIENTO — tiers, dirección (A+B ≠ B+A), fusión REAL de
## efectos (no concatenación) y maldiciones que pesan en el mazo.

var _uid: int = 0


func _c(id: String) -> CardInstance:
	_uid += 1
	return CardInstance.create(id, _uid)


func _amount(effects: Array, op: String) -> int:
	for e in effects:
		if e.get("op", "") == op:
			return int(e.get("amount", 0))
	return -1


func _count(effects: Array, op: String) -> int:
	var n := 0
	for e in effects:
		if e.get("op", "") == op:
			n += 1
	return n


## CAMBIO DE CONTENIDO A PROPOSITO (T40-T42): la amalgama ya no funde importes con
## un x1.25 de sinergia. Cada brazo devuelve una CARTA AUTORADA de
## data/fusion_archetypes.json indexada por el par ORDENADO de familias, asi que lo
## que hay que comprobar ya no es la aritmetica: es que la direccion cambie de carta
## y que toda la baraja tenga una.
func test_t40_direccion_importa_el_principal_manda() -> void:
	var db := Db.load_all()
	# Zarpazo (fauces) y Muda (caparazon): mismo tier y SIN receta concreta, que es
	# donde manda el arquetipo de familias.
	var ab := Amalgam.make(_c("card_zarpazo"), _c("card_muda"), db, 900, Amalgam.MODE_ASCENSO)
	var ba := Amalgam.make(_c("card_muda"), _c("card_zarpazo"), db, 901, Amalgam.MODE_ASCENSO)
	assert_ne(ab, null); assert_ne(ba, null)
	assert_ne(ab.display_name(db), ba.display_name(db),
		"T40: invertir el par da otra CARTA, no los mismos numeros al reves")
	assert_eq(ab.effective_type(db), "attack", "T40: la identidad la pone el principal")
	assert_eq(ba.effective_type(db), "skill", "T40: al invertir, cambia la identidad")
	assert_eq(ab.display_name(db), db.archetype("ascenso", "fauces>caparazon")["name"])
	assert_eq(ba.display_name(db), db.archetype("ascenso", "caparazon>fauces")["name"])


func test_t41_toda_la_baraja_tiene_carta_autorada() -> void:
	var db := Db.load_all()
	# Ni un solo par de familias puede caer en el vacio: si falta uno, hay una
	# fusion del juego que no tiene carta y saldria una instancia sin nombre.
	var fams := ["fauces", "caparazon", "glandulas", "membranas"]
	for a in fams:
		assert_true(not db.archetype("vestigio", a).is_empty(), "falta vestigio de " + a)
		for b in fams:
			var k: String = "%s>%s" % [a, b]
			for arm in ["ascenso", "aberracion"]:
				var arch := db.archetype(arm, k)
				assert_true(not arch.is_empty(), "falta arquetipo %s de %s" % [arm, k])
				assert_true(String(arch["name"]) != "", "arquetipo sin nombre: " + k)
				assert_true((arch["effects"] as Array).size() >= 1, "arquetipo vacio: " + k)


func test_t42_ninguna_salida_se_repite() -> void:
	var db := Db.load_all()
	# Dos combinaciones distintas no pueden producir la misma carta: eso seria
	# volver a "variedad aparente".
	var vistos := {}
	for arm in ["ascenso", "aberracion"]:
		for k in (db.fusion_archetypes[arm] as Dictionary).keys():
			var n: String = db.archetype(arm, String(k))["name"]
			assert_true(not vistos.has(n), "T42: nombre repetido en arquetipos: " + n)
			vistos[n] = true


func test_t43_bajar_de_rango_abre_el_otro_brazo() -> void:
	var db := Db.load_all()
	# Zarpazo (tier 1) como principal absorbiendo una rara (tier 2).
	var pv := Amalgam.preview(_c("card_zarpazo"), _c("card_bastion_quitinoso"), db)
	assert_true(pv["ok"])
	assert_eq(int(pv["gap"]), 1)
	assert_true((pv["modes"] as Array).has(Amalgam.MODE_ABERRACION))
	assert_true((pv["modes"] as Array).has(Amalgam.MODE_VESTIGIO),
		"T43: por debajo de rango el jugador ELIGE entre las dos salidas")
	# Y al reves es un ascenso limpio, sin eleccion.
	var inv := Amalgam.preview(_c("card_bastion_quitinoso"), _c("card_zarpazo"), db)
	assert_eq((inv["modes"] as Array), [Amalgam.MODE_ASCENSO])


func test_t44_la_aberracion_cobra_maldicion_y_nace_corrupta() -> void:
	var db := Db.load_all()
	var ab := Amalgam.make(_c("card_zarpazo"), _c("card_bastion_quitinoso"), db, 904,
		Amalgam.MODE_ABERRACION)
	assert_ne(ab, null)
	assert_true(ab.curses.size() >= 1, "T44: hay factura")
	assert_true(Amalgam.tier_of(ab, db) < 0, "T44: nace con tier negativo")
	assert_true(ab.display_text(db).contains("MALDICIÓN"),
		"T44: la maldicion se dice en el texto, no se esconde")


func test_t45_el_vestigio_es_limpio_pero_pobre() -> void:
	var db := Db.load_all()
	var ve := Amalgam.make(_c("card_zarpazo"), _c("card_bastion_quitinoso"), db, 905,
		Amalgam.MODE_VESTIGIO)
	var ab := Amalgam.make(_c("card_zarpazo"), _c("card_bastion_quitinoso"), db, 906,
		Amalgam.MODE_ABERRACION)
	assert_eq(ve.curses.size(), 0, "T45: el vestigio no maldice")
	# El vestigio es un rastro del PRINCIPAL (fauces), asi que se llama por su
	# familia; la aberracion se llama por el par.
	assert_eq(ve.display_name(db), db.archetype("vestigio", "fauces")["name"])
	assert_eq(ab.display_name(db), db.archetype("aberracion", "fauces>caparazon")["name"])
	var dmg_ve := _amount(ve.effective_effects(db), "damage")
	var dmg_ab := _amount(ab.effective_effects(db), "damage")
	assert_true(dmg_ab > dmg_ve,
		"T45: la aberracion da mas (%d) que el vestigio (%d) — ese es el trato" % [dmg_ab, dmg_ve])


func test_t46_la_maldicion_pesa_por_estar_en_el_mazo() -> void:
	var db := Db.load_all()
	var maldita := _c("card_caparazon")
	maldita.curses = ["sin_ataque"]
	var deck := [maldita, _c("card_zarpazo"), _c("card_zarpazo"),
		_c("card_zarpazo"), _c("card_caparazon"), _c("card_caparazon")]
	var e := CombatEngine.new()
	e.start(db, RngService.create(11), Combatant.create("leproso", 60), deck, ["enemy_escarabajo"])
	assert_true(e.active_curses.has("sin_ataque"),
		"T46: la maldicion se lee del MAZO al empezar el combate")
	var atk: CardInstance = null
	for ci in e.cards.hand:
		if ci.template_id == "card_zarpazo":
			atk = ci
			break
	if atk != null:
		assert_true(not e.play_card(atk, e.enemies[0]),
			"T46: con `sin_ataque` no se pueden jugar ataques, aunque la maldita ni se toque")


func test_t47_fragil_y_ciego_muerden_al_empezar_el_turno() -> void:
	var db := Db.load_all()
	var maldita := _c("card_caparazon")
	maldita.curses = ["fragil", "ciego"]
	var deck := [maldita]
	for i in 8:
		deck.append(_c("card_caparazon"))
	var e := CombatEngine.new()
	e.start(db, RngService.create(11), Combatant.create("leproso", 60), deck, ["enemy_escarabajo"])
	assert_eq(e.player.energy, CombatEngine.BASE_ENERGY - 1, "T47: `fragil` quita 1 de energia")
	assert_eq(e.cards.hand.size(), CombatEngine.BASE_DRAW - 1, "T47: `ciego` quita 1 de robo")


func test_t48_cada_direccion_su_carta_autorada() -> void:
	var db := Db.load_all()
	# El mismo par, invertido, produce cartas DISTINTAS y autoradas a mano.
	var ab := Amalgam.make(_c("card_zarpazo"), _c("card_caparazon"), db, 950, Amalgam.MODE_ASCENSO)
	var ba := Amalgam.make(_c("card_caparazon"), _c("card_zarpazo"), db, 951, Amalgam.MODE_ASCENSO)
	assert_eq(ab.template_id, "card_santo_mutilado", "T48: A+B tiene su carta")
	assert_eq(ba.template_id, "card_mano_vendada", "T48: B+A tiene OTRA carta")
	assert_eq(db.card(ab.template_id).type, "attack", "T48: un ataque que ademas protege")
	assert_eq(db.card(ba.template_id).type, "skill", "T48: una defensa que ademas golpea")


## Mazo minimo de dos cartas concretas, con el plasma que se le pida. Es lo que
## necesita RunState.amalgamate, que trabaja por uid contra el mazo maestro.
func _run_with(id_a: String, id_b: String, plasma: int) -> RunState:
	var run := RunState.start_new(Db.load_all(), 4242)
	run.deck.clear()
	for id in [id_a, id_b]:
		run.deck.append(CardInstance.create(id, run.next_uid))
		run.next_uid += 1
	run.plasma = plasma
	return run


func test_t50_amalgamar_desde_la_run_gasta_plasma_y_sustituye() -> void:
	# Bastion (tier 2) absorbiendo a Zarpazo (tier 1): ascenso limpio.
	var run := _run_with("card_bastion_quitinoso", "card_zarpazo", 1)
	var uid_a: int = run.deck[0].uid
	var uid_b: int = run.deck[1].uid
	var r := run.amalgamate(uid_a, uid_b, Amalgam.MODE_ASCENSO)
	assert_true(r["ok"], "T50: el ascenso es legal con plasma")
	assert_eq(run.plasma, 0, "T50: cuesta 1 de plasma")
	assert_eq(run.deck.size(), 1, "T50: las dos padres salen y entra UNA nacida")
	assert_eq(run.deck[0], r["card"], "T50: la que queda en el mazo es la nacida")
	for ci in run.deck:
		assert_true(ci.uid != uid_a and ci.uid != uid_b, "T50: los padres ya no estan")


func test_t51_sin_plasma_no_hay_amalgama() -> void:
	var run := _run_with("card_bastion_quitinoso", "card_zarpazo", 0)
	var r := run.amalgamate(run.deck[0].uid, run.deck[1].uid, Amalgam.MODE_ASCENSO)
	assert_true(not r["ok"])
	assert_eq(r["reason"], "sin_plasma")
	assert_eq(run.deck.size(), 2, "T51: el mazo no se toca cuando se rechaza")


func test_t52_un_modo_no_ofrecido_no_cuesta_nada() -> void:
	# Ascenso (el principal manda en rango): la aberracion NO se ofrece.
	var run := _run_with("card_bastion_quitinoso", "card_zarpazo", 1)
	var chk := run.can_amalgamate(run.deck[0].uid, run.deck[1].uid)
	assert_true(chk["ok"])
	assert_eq(((chk["preview"] as Dictionary)["modes"] as Array), [Amalgam.MODE_ASCENSO],
		"T52: por encima de rango solo hay un brazo")
	var r := run.amalgamate(run.deck[0].uid, run.deck[1].uid, Amalgam.MODE_ABERRACION)
	assert_true(not r["ok"], "T52: forzar el brazo que no existe se rechaza")
	assert_eq(r["reason"], "modo_no_ofrecido")
	assert_eq(run.plasma, 1, "T52: y no cuesta plasma")
	assert_eq(run.deck.size(), 2, "T52: ni toca el mazo")


func test_t49_las_ocho_recetas_son_direccionales_y_distintas() -> void:
	var db := Db.load_all()
	assert_eq(db.fusion_recipes.size(), 8, "T49: cuatro pares x dos sentidos")
	var salidas := {}
	for r in db.fusion_recipes:
		var into: String = r["into"]
		assert_true(not salidas.has(into), "T49: ninguna salida se repite: " + into)
		salidas[into] = true
		var t := db.card(into)
		assert_ne(t, null, "T49: la receta apunta a una carta real")
		assert_true(t.effects.size() >= 2, "T49: toda punta hace mas de una cosa")
