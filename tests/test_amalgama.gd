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


func test_t40_direccion_importa_el_principal_manda() -> void:
	var db := Db.load_all()
	# Zarpazo (6 dmg) y Mortaja (11 block): mismo tier y SIN receta, que es donde
	# la direccion decide. Un par con receta produce su punta de tenedor en los
	# dos sentidos — la receta es una excepcion autorada y manda sobre todo.
	var ab := Amalgam.make(_c("card_zarpazo"), _c("card_muda"), db, 900, Amalgam.MODE_ASCENSO)
	var ba := Amalgam.make(_c("card_muda"), _c("card_zarpazo"), db, 901, Amalgam.MODE_ASCENSO)
	assert_ne(ab, null); assert_ne(ba, null)
	# A+B: ataque que ademas protege. B+A: defensa que ademas muerde.
	assert_eq(ab.effective_type(db), "attack", "T40: la identidad la pone el principal")
	assert_eq(ba.effective_type(db), "skill", "T40: al invertir, cambia la identidad")
	var dmg_ab := _amount(ab.effective_effects(db), "damage")
	var dmg_ba := _amount(ba.effective_effects(db), "damage")
	assert_true(dmg_ab > dmg_ba,
		"T40: el principal llega entero y lo absorbido mermado (%d vs %d)" % [dmg_ab, dmg_ba])
	var blk_ba := _amount(ba.effective_effects(db), "block")
	var blk_ab := _amount(ab.effective_effects(db), "block")
	assert_true(blk_ba > blk_ab, "T40: y al reves con el bloqueo")


func test_t41_funde_no_concatena() -> void:
	var db := Db.load_all()
	# Dos Zarpazo (6 dmg cada uno): al fundirse deben dar UN solo damage sumado
	# con sinergia, no dos entradas de 6.
	var h := Amalgam.make(_c("card_zarpazo"), _c("card_zarpazo"), db, 902, Amalgam.MODE_ASCENSO)
	assert_ne(h, null)
	var effs := h.effective_effects(db)
	assert_eq(_count(effs, "damage"), 1, "T41: se funden en UN efecto, no se apilan dos")
	var d := _amount(effs, "damage")
	assert_true(d > 6, "T41: y el resultado supera al original (%d)" % d)


func test_t42_el_multigolpe_sobrevive() -> void:
	var db := Db.load_all()
	# Mordisco doble son DOS damage de 3. Al fundirlo con Zarpazo (un damage),
	# solo uno debe emparejarse: sigue habiendo dos golpes.
	var h := Amalgam.make(_c("card_mordisco_doble"), _c("card_zarpazo"), db, 903,
		Amalgam.MODE_ASCENSO)
	assert_ne(h, null)
	assert_eq(_count(h.effective_effects(db), "damage"), 2,
		"T42: el emparejamiento es ENTRE listas, nunca dentro de una")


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
	var blk_ve := _amount(ve.effective_effects(db), "block")
	var blk_ab := _amount(ab.effective_effects(db), "block")
	assert_true(blk_ab > blk_ve,
		"T45: la aberracion da mas (%d) que el vestigio (%d) — ese es el trato" % [blk_ab, blk_ve])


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
