extends TestCase
## T50-T57: SELLOS. Cada uno hace algo DISTINTO (ninguno es un porcentaje),
## sobreviven a la fusión, y combinan entre sí.

var _uid: int = 0


func _c(id: String, seals: Array = []) -> CardInstance:
	_uid += 1
	var ci := CardInstance.create(id, _uid)
	ci.seals = seals.duplicate()
	return ci


func _engine(deck: Array, seed_val: int = 11) -> CombatEngine:
	var e := CombatEngine.new()
	e.start(Db.load_all(), RngService.create(seed_val),
		Combatant.create("leproso", 60), deck, ["enemy_escarabajo"])
	return e


func _first(e: CombatEngine, id: String) -> CardInstance:
	for ci in e.cards.hand:
		if ci.template_id == id:
			return ci
	return null


func test_t50_sanguijuela_cura_la_mitad_del_dano() -> void:
	# Zarpazo = 6 de daño -> cura 3.
	var deck := [_c("card_zarpazo", ["sanguijuela"])]
	for i in 6:
		deck.append(_c("card_caparazon"))
	var e := _engine(deck)
	e.player.hp = 40
	var atk := _first(e, "card_zarpazo")
	assert_ne(atk, null)
	assert_true(e.play_card(atk, e.enemies[0]))
	assert_eq(e.player.hp, 43, "T50: se cura la mitad de lo que arranca")


func test_t51_grieta_envenena_por_el_dano_hecho() -> void:
	var deck := [_c("card_zarpazo", ["grieta"])]
	for i in 6:
		deck.append(_c("card_caparazon"))
	var e := _engine(deck)
	var atk := _first(e, "card_zarpazo")
	assert_true(e.play_card(atk, e.enemies[0]))
	assert_eq(e.enemies[0].power_stacks("pudredumbre"), 6,
		"T51: el veneno iguala al daño infligido, no un porcentaje")


func test_t52_mortaja_convierte_bloqueo_en_filo() -> void:
	var deck := [_c("card_zarpazo", ["mortaja"])]
	for i in 6:
		deck.append(_c("card_caparazon"))
	var e := _engine(deck)
	e.player.block = 7
	var hp_before: int = e.enemies[0].hp
	var atk := _first(e, "card_zarpazo")
	assert_true(e.play_card(atk, e.enemies[0]))
	assert_eq(hp_before - e.enemies[0].hp, 13,
		"T52: 6 de base + los 7 de bloqueo que tenías")


func test_t53_enjambre_juega_dos_veces_y_encarece() -> void:
	var deck := [_c("card_zarpazo", ["enjambre"])]
	for i in 6:
		deck.append(_c("card_caparazon"))
	var e := _engine(deck)
	var atk := _first(e, "card_zarpazo")
	assert_eq(Seals.cost_of(atk, atk.effective_cost(e.db)), 2, "T53: cuesta 1 más")
	var hp_before: int = e.enemies[0].hp
	assert_true(e.play_card(atk, e.enemies[0]))
	assert_eq(hp_before - e.enemies[0].hp, 12, "T53: y pega dos veces")


func test_t54_ceniza_duplica_pero_consume() -> void:
	var deck := [_c("card_caparazon", ["ceniza"])]
	for i in 6:
		deck.append(_c("card_zarpazo"))
	var e := _engine(deck)
	var def := _first(e, "card_caparazon")
	assert_true(e.play_card(def, null))
	assert_eq(e.player.block, 10, "T54: 5 de bloqueo duplicados")
	assert_true(e.cards.exhaust_pile.has(def), "T54: y la carta se consume")


func test_t55_coro_deja_la_siguiente_gratis() -> void:
	var deck := [_c("card_caparazon", ["coro"])]
	for i in 6:
		deck.append(_c("card_zarpazo"))
	var e := _engine(deck)
	assert_true(e.play_card(_first(e, "card_caparazon"), null))
	assert_true(e.free_next_card, "T55: queda la marca del Coro")
	var energy: int = e.player.energy
	assert_true(e.play_card(_first(e, "card_zarpazo"), e.enemies[0]))
	assert_eq(e.player.energy, energy, "T55: la siguiente sale gratis")
	assert_true(not e.free_next_card, "T55: y la marca se gasta")


func test_t56_hambre_crece_cada_vez() -> void:
	# Mazo de 5 justos: con BASE_DRAW = 5 entra entero en la mano, asi que la
	# instancia CON sello esta garantizada. Con un mazo mayor podia quedarse en
	# el robo y el test buscaba una carta sin sello.
	var deck := [_c("card_zarpazo", ["hambre"])]
	for i in 4:
		deck.append(_c("card_caparazon"))
	var e := _engine(deck)
	var atk: CardInstance = null
	for ci in e.cards.hand:
		if ci.seals.has("hambre"):
			atk = ci
	assert_ne(atk, null, "T56: la carta con sello esta en la mano")
	var hp0: int = e.enemies[0].hp
	assert_true(e.play_card(atk, e.enemies[0]))
	assert_eq(hp0 - e.enemies[0].hp, 7, "T56: primera vez, 6 + 1")


func test_t57_el_sello_sobrevive_a_la_fusion() -> void:
	var db := Db.load_all()
	var a := _c("card_zarpazo", ["grieta"])
	var b := _c("card_esporas", ["sanguijuela"])
	var h := Fusion.fuse(a, b, db, 700)
	assert_true(h.seals.has("grieta") and h.seals.has("sanguijuela"),
		"T57: lo nacido hereda los sellos de AMBOS padres — un sello es para siempre")
	# Y también por la vía de receta (que produce carta real, no híbrida).
	var r := Fusion.fuse(_c("card_zarpazo", ["ceniza"]), _c("card_caparazon"), db, 701)
	assert_eq(r.template_id, "card_santo_mutilado")
	assert_true(r.seals.has("ceniza"), "T57: también por receta")
