extends TestCase
## Contratos del mazo 3 (EL MAGO): la QUEMADURA muerde y mengua (fuego que se
## apaga), el ENREDO muerde y NO se va solo (la mala hierba), y los elementos
## se quedan cada uno en su mazo.

var _uid: int = 0


func _deck(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		_uid += 1
		out.append(CardInstance.create(id, _uid))
	return out


func _engine(deck_ids: Array, seed_val: int = 11) -> CombatEngine:
	var e := CombatEngine.new()
	var db := Db.load_all()
	var player := Combatant.create("mago", 60)
	e.start(db, RngService.create(seed_val), player, _deck(deck_ids), ["enemy_escarabajo"])
	return e


func _find_in_hand(e: CombatEngine, template_id: String) -> CardInstance:
	for ci in e.cards.hand:
		if ci.template_id == template_id:
			return ci
	return null


func test_quemadura_muerde_y_se_apaga() -> void:
	var e := _engine(["card_rescoldo", "card_muro_escarcha", "card_muro_escarcha",
		"card_muro_escarcha", "card_muro_escarcha"])
	e.play_card(_find_in_hand(e, "card_rescoldo"), e.enemies[0])
	assert_eq(e.enemies[0].power_stacks("quemadura"), 6, "Rescoldo aplica 6")
	var hp0: int = e.enemies[0].hp
	e.end_turn()
	assert_eq(e.enemies[0].hp, hp0 - 6, "la quemadura muerde stacks al fin del turno del dueño")
	assert_eq(e.enemies[0].power_stacks("quemadura"), 5, "y mengua 1: el fuego se apaga")


func test_enredo_muerde_y_no_se_va() -> void:
	var e := _engine(["card_zarza", "card_muro_escarcha", "card_muro_escarcha",
		"card_muro_escarcha", "card_muro_escarcha"])
	e.play_card(_find_in_hand(e, "card_zarza"), e.enemies[0])
	assert_eq(e.enemies[0].power_stacks("enredo"), 3, "Zarza aplica 3")
	var hp1: int = e.enemies[0].hp
	e.end_turn()
	var bite1: int = hp1 - e.enemies[0].hp
	assert_true(bite1 >= 3, "el enredo muerde stacks (más lo que hiciera el turno)")
	assert_eq(e.enemies[0].power_stacks("enredo"), 3,
		"y NO decae: la mala hierba no se va sola")


func test_los_elementos_no_cruzan_de_mazo() -> void:
	var db := Db.load_all()
	var chispazo := CardInstance.create("card_chispazo", 900)
	var zarpazo := CardInstance.create("card_zarpazo", 901)
	var letra := CardInstance.create("card_letra_cambio", 902)
	assert_eq(Fusion.can_fuse(chispazo, zarpazo, [], 5, db)["reason"], "mazos_distintos")
	assert_eq(Fusion.can_fuse(chispazo, letra, [], 5, db)["reason"], "mazos_distintos")
	# Y dentro del mazo del mago sí se fusiona (cae al _merge hasta tener tablas).
	var pira := CardInstance.create("card_pira", 903)
	assert_true(Fusion.can_fuse(chispazo, pira, [], 5, db)["ok"],
		"fuego con fuego fusiona dentro de su mazo")
