extends TestCase
## T60-T65: RITMO. Lo que hay que blindar no son los numeros, es la REGLA DE
## DISENNO: la base es acertar, y fallar te deja POR DEBAJO de lo que dice la
## carta. Una primera version daba perfecto x2 / bien x1.5 / fallo x1.0 y era todo
## premio; eso no es flow, es una propina.


func _engine(deck_ids: Array = []) -> CombatEngine:
	var db := Db.load_all()
	var deck: Array = []
	var ids: Array = deck_ids if not deck_ids.is_empty() else [
		"card_zarpazo", "card_zarpazo", "card_zarpazo", "card_zarpazo",
		"card_zarpazo", "card_zarpazo", "card_zarpazo", "card_zarpazo"]
	var uid := 1
	for id in ids:
		deck.append(CardInstance.create(id, uid))
		uid += 1
	var e := CombatEngine.new()
	e.start(db, RngService.create(7), Combatant.create("leproso", 90), deck,
		["enemy_escarabajo"])
	return e


func _first_attack(e: CombatEngine) -> CardInstance:
	for ci in e.cards.hand:
		if ci.effective_type(e.db) == "attack":
			return ci
	return null


func test_t60_fallar_deja_por_debajo_de_la_base() -> void:
	assert_true(Rhythm.base_multiplier(Rhythm.GRADE_MISS) < 1.0,
		"T60: desincronizar tiene que COSTAR, no premiar menos")
	assert_true(Rhythm.base_multiplier(Rhythm.GRADE_AUTO) < 1.0,
		"T60: el auto-acierto de accesibilidad es un intercambio, no un atajo")
	assert_eq(Rhythm.base_multiplier(Rhythm.GRADE_SYNC), 1.0,
		"T60: la BASE es acertar — lo que pone la carta")
	assert_true(Rhythm.base_multiplier(Rhythm.GRADE_PERFECT) > 1.0)
	assert_eq(Rhythm.base_multiplier(Rhythm.GRADE_NONE), 1.0,
		"T60: sin ritmo, el juego se comporta igual que antes")


func test_t61_el_temblor_estrecha_la_ventana_en_los_dos_sentidos() -> void:
	var limpia := Rhythm.window_ms(0)
	var temblando := Rhythm.window_ms(Rhythm.TREMBLE_MAX)
	assert_true(temblando < limpia,
		"T61: fallar hace que fallar sea mas facil (%f < %f)" % [temblando, limpia])
	# Y con la ventana estrecha, un desfase que antes valia deja de valer.
	var borde := limpia * 0.95
	assert_eq(Rhythm.judge(borde, 0), Rhythm.GRADE_SYNC)
	assert_eq(Rhythm.judge(borde, Rhythm.TREMBLE_MAX), Rhythm.GRADE_MISS,
		"T61: el mismo gesto falla cuando ya vas temblando")


func test_t62_el_motor_escala_los_importes_con_la_nota() -> void:
	var base := _engine()
	var atk := _first_attack(base)
	assert_ne(atk, null)
	var hp_antes: int = base.enemies[0].hp
	assert_true(base.play_card(atk, base.enemies[0], Rhythm.GRADE_MISS))
	var dmg_fallo: int = hp_antes - base.enemies[0].hp

	var otro := _engine()
	var atk2 := _first_attack(otro)
	var hp2: int = otro.enemies[0].hp
	assert_true(otro.play_card(atk2, otro.enemies[0], Rhythm.GRADE_PERFECT))
	var dmg_perfecto: int = hp2 - otro.enemies[0].hp
	assert_true(dmg_perfecto > dmg_fallo,
		"T62: el perfecto pega mas que el fallo (%d vs %d)" % [dmg_perfecto, dmg_fallo])


func test_t63_perfecto_paga_temblor_y_fallar_lo_acumula() -> void:
	var e := _engine()
	e.tremble = 2
	var atk := _first_attack(e)
	assert_true(e.play_card(atk, e.enemies[0], Rhythm.GRADE_PERFECT))
	assert_eq(e.tremble, 1, "T63: un perfecto paga una deuda")
	assert_eq(e.chain, 1, "T63: y encadena")
	var atk2 := _first_attack(e)
	assert_true(e.play_card(atk2, e.enemies[0], Rhythm.GRADE_MISS))
	assert_eq(e.tremble, 2, "T63: desincronizar suma Temblor")
	assert_eq(e.chain, 0, "T63: y rompe la cadena")


func test_t64_la_cadena_no_cruza_el_turno() -> void:
	var e := _engine()
	var atk := _first_attack(e)
	assert_true(e.play_card(atk, e.enemies[0], Rhythm.GRADE_SYNC))
	assert_eq(e.chain, 1)
	e.end_turn()
	assert_eq(e.chain, 0, "T64: la cadena es tension DENTRO del turno")


func test_t65_temblar_a_tope_cuesta_sangre_al_acabar_el_turno() -> void:
	var e := _engine()
	e.tremble = Rhythm.TREMBLE_MAX
	var hp_antes: int = e.player.hp
	e.end_turn()
	assert_true(e.player.hp <= hp_antes - Rhythm.TREMBLE_BITE,
		"T65: a tres, la mano tiembla tanto que te cuesta vida")


func test_t66_el_near_miss_dice_la_verdad() -> void:
	var txt := Rhythm.near_miss(Rhythm.GRADE_MISS, 41.0, 6)
	assert_true(txt.contains("41"), "T66: se dice el desfase REAL en ms: " + txt)
	assert_true(txt.contains("tarde"), "T66: y de que lado se fallo")
	assert_true(txt.contains("6"), "T66: y en cuanto se rompio la cadena")
	assert_true(Rhythm.near_miss(Rhythm.GRADE_MISS, -41.0, 0).contains("pronto"))
