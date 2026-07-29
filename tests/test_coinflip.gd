extends TestCase
## Contratos del mazo 2 (COIN-FLIP): la TIRADA es determinista por semilla y
## aplica el brazo que dice la moneda; la DEUDA muerde y crece; la MORA bloquea
## pagos; el EMBARGO salta del combate a la run; el DOBLE O NADA difiere el bote
## y nunca deja el turno colgado; y los mazos no se mezclan.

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
	var player := Combatant.create("burgues", 60)
	e.start(db, RngService.create(seed_val), player, _deck(deck_ids), ["enemy_escarabajo"])
	return e


func _find_in_hand(e: CombatEngine, template_id: String) -> CardInstance:
	for ci in e.cards.hand:
		if ci.template_id == template_id:
			return ci
	return null


func test_flip_determinista_por_semilla() -> void:
	var seq_a: Array = []
	var seq_b: Array = []
	for seq in [seq_a, seq_b]:
		var e := _engine(["card_cara_o_cruz", "card_cara_o_cruz", "card_cara_o_cruz",
			"card_cara_o_cruz", "card_cara_o_cruz"], 314)
		e.bus.subscribe("flip_resolved", func(p: Dictionary) -> void: seq.append(p["won"]))
		for i in 3:
			var c := _find_in_hand(e, "card_cara_o_cruz")
			e.play_card(c, e.enemies[0])
	assert_eq(seq_a.size(), 3, "tres tiradas emitidas")
	assert_eq(seq_b, seq_a, "misma semilla, misma moneda")


func test_flip_aplica_el_brazo_que_dice_la_moneda() -> void:
	var e := _engine(["card_cara_o_cruz", "card_cara_o_cruz", "card_cara_o_cruz",
		"card_cara_o_cruz", "card_cara_o_cruz"], 99)
	var outcomes: Array = []
	e.bus.subscribe("flip_resolved", func(p: Dictionary) -> void: outcomes.append(p["won"]))
	var hp0: int = e.enemies[0].hp
	var c := _find_in_hand(e, "card_cara_o_cruz")
	e.play_card(c, e.enemies[0])
	assert_eq(outcomes.size(), 1, "una tirada")
	if outcomes[0]:
		assert_eq(e.enemies[0].hp, hp0 - 10, "cara: 10 de daño")
		assert_eq(e.player.power_stacks("deuda"), 0, "cara: sin deuda")
	else:
		assert_eq(e.enemies[0].hp, hp0, "cruz: el daño no ocurre")
		assert_eq(e.player.power_stacks("deuda"), 2, "cruz: 2 de DEUDA")


func test_flip_exige_objetivo_aunque_el_dano_este_anidado() -> void:
	var e := _engine(["card_cara_o_cruz", "card_cara_o_cruz", "card_cara_o_cruz",
		"card_cara_o_cruz", "card_cara_o_cruz"])
	var c := _find_in_hand(e, "card_cara_o_cruz")
	assert_true(not e.play_card(c, null),
		"el daño vive en el brazo cara: sin objetivo no se juega")


func test_deuda_muerde_y_crece() -> void:
	var e := _engine(["card_aval", "card_aval", "card_aval", "card_aval", "card_aval"])
	e.player.add_power(e, "deuda", 2)
	var bites: Array = []
	e.bus.subscribe("hp_lost", func(p: Dictionary) -> void:
		if p["target"] == e.player:
			bites.append(p["amount"]))
	e.end_turn()
	assert_true(bites.has(2), "la deuda muerde stacks al fin de tu turno")
	assert_eq(e.player.power_stacks("deuda"), 3, "y CRECE 1: interés compuesto")


func test_pagar_reduce_y_a_cero_quita_el_power() -> void:
	var e := _engine(["card_poliza", "card_refinanciacion", "card_aval",
		"card_aval", "card_aval"])
	e.player.add_power(e, "deuda", 3)
	e.play_card(_find_in_hand(e, "card_poliza"))
	assert_eq(e.player.power_stacks("deuda"), 2, "Póliza paga 1")
	e.play_card(_find_in_hand(e, "card_refinanciacion"))
	assert_eq(e.player.power_stacks("deuda"), 0, "Refinanciación paga el resto")
	assert_true(e.player.get_power("deuda") == null,
		"a cero el power se QUITA: nada de deudas fantasma")


func test_mora_bloquea_el_pago_pero_la_hipoteca_traspasa() -> void:
	# La MORA congela los pagos: mientras esté puesta, la deuda no baja pagando.
	# Y esa es exactamente la razón de ser de LA HIPOTECA — no paga, traspasa: la
	# deuda se le cuelga al bicho y a partir de ahí le come a él.
	var e := _engine(["card_poliza", "card_rescate", "card_aval", "card_aval", "card_aval"])
	e.player.add_power(e, "deuda", 4)
	e.player.add_power(e, "mora", 1)
	e.play_card(_find_in_hand(e, "card_poliza"))
	assert_eq(e.player.power_stacks("deuda"), 4, "la MORA bloquea el pago")
	e.play_card(_find_in_hand(e, "card_rescate"), e.enemies[0])
	assert_eq(e.player.power_stacks("deuda"), 0, "LA HIPOTECA te quita la deuda de encima")
	assert_eq(e.enemies[0].power_stacks("hipoteca"), 4, "y se la pone entera a él")
	assert_eq(e.player.power_stacks("mora"), 1, "y la mora se queda")


func test_embargo_salta_del_combate_a_la_run() -> void:
	var e := _engine(["card_letra_cambio", "card_letra_cambio", "card_letra_cambio",
		"card_letra_cambio", "card_letra_cambio"])
	e.player.add_power(e, "embargo", 2)
	e.enemies[0].hp = 1
	e.play_card(_find_in_hand(e, "card_letra_cambio"), e.enemies[0])
	assert_eq(e.phase, CombatEngine.Phase.VICTORY)
	assert_eq(e.result()["embargo_stacks"], 2,
		"los stacks se capturan ANTES del teardown")
	# Y la run los cobra: pierde 2 cartas al azar, con suelo de mazo starter.
	var db := Db.load_all()
	var run := RunState.start_new(db, 7, "burgues")
	run.deck.append(CardInstance.create("card_propina", run.next_uid))
	run.next_uid += 1
	run.deck.append(CardInstance.create("card_propina", run.next_uid))
	run.next_uid += 1
	var before := run.deck.size()
	run.apply_combat_result({"victory": true, "player_hp": 50,
		"embargo_stacks": 2})
	assert_eq(run.deck.size(), before - 2, "el embargo quita 2 cartas de la RUN")
	var run2 := RunState.start_new(db, 8, "burgues")
	run2.apply_combat_result({"victory": true, "player_hp": 50,
		"embargo_stacks": 5})
	assert_eq(run2.deck.size(), 10,
		"suelo: el embargo nunca deja el mazo por debajo del starter")


func test_doble_o_nada_difiere_el_bote_y_bloquea_el_turno() -> void:
	# La primera tirada tiene que salir cara para abrir el bote: se busca la
	# semilla — la decisión es del jugador, la moneda solo tiene que ser honesta.
	for seed_val in range(1, 60):
		var e := _engine(["card_subasta", "card_subasta", "card_subasta",
			"card_subasta", "card_subasta"], seed_val)
		var hp0: int = e.enemies[0].hp
		var c := _find_in_hand(e, "card_subasta")
		e.play_card(c, e.enemies[0])
		if e.pending_double.is_empty():
			continue   # cruz a la primera: esta semilla no abre bote
		assert_eq(e.enemies[0].hp, hp0, "el bote se DIFIERE: aún sin daño")
		assert_true(not e.play_card(_find_in_hand(e, "card_subasta"), e.enemies[0]),
			"con bote abierto no se juega otra carta")
		var turn0: int = e.turn
		e.end_turn()
		assert_eq(e.turn, turn0, "con bote abierto no se pasa turno")
		e.double_collect()
		assert_true(e.pending_double.is_empty(), "cobrar cierra el bote")
		assert_eq(e.enemies[0].hp, hp0 - 10, "y aplica el brazo cara ×1")
		return
	fail_test("ninguna semilla de 1..59 abrió bote: algo está roto")


func test_doble_o_nada_relanzar_hasta_cerrar() -> void:
	for seed_val in range(1, 60):
		var e := _engine(["card_subasta", "card_subasta", "card_subasta",
			"card_subasta", "card_subasta"], seed_val)
		var hp0: int = e.enemies[0].hp
		e.play_card(_find_in_hand(e, "card_subasta"), e.enemies[0])
		if e.pending_double.is_empty():
			continue
		var relances_ganados := 0
		var guard := 0
		while not e.pending_double.is_empty() and guard < 20:
			var antes: int = int(e.pending_double["relances"])
			e.double_relaunch()
			if not e.pending_double.is_empty():
				relances_ganados = int(e.pending_double["relances"])
				assert_eq(relances_ganados, antes + 1, "cara: el relance cuenta")
				assert_eq(int(e.pending_double["mult"]), 2 ** relances_ganados,
					"y el mult se dobla")
			guard += 1
		assert_true(e.pending_double.is_empty(), "el bote siempre se cierra")
		if e.enemies[0].hp == hp0:
			# Cerró perdiendo: brazo cruz (2) + 2 por relance ganado.
			assert_eq(e.player.power_stacks("deuda"), 2 + 2 * relances_ganados,
				"cruz: deuda del brazo más 2 por relance")
		return
	fail_test("ninguna semilla de 1..59 abrió bote")


func test_starter_y_pool_del_burgues() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 42, "burgues")
	var ids: Array = []
	for ci in run.deck:
		ids.append(ci.template_id)
	ids.sort()
	var expected: Array = RunState.STARTER_BURGUES.duplicate()
	expected.sort()
	assert_eq(ids, expected, "el burgués arranca con SU mazo")
	for i in 30:
		var reward_id: String = run._roll_card_reward()
		assert_eq(db.card(reward_id).deck, "coinflip",
			"el botín del burgués nunca ofrece carne del leproso")
	var run_l := RunState.start_new(db, 42, "leproso")
	for i in 30:
		assert_eq(db.card(run_l._roll_card_reward()).deck, "leproso",
			"y el del leproso nunca ofrece oro")
	# EL MAGO ya tiene mazo propio: starter elemental y botín filtrado.
	var run_m := RunState.start_new(db, 42, "mago")
	var ids_m: Array = []
	for ci in run_m.deck:
		ids_m.append(ci.template_id)
	ids_m.sort()
	var expected_m: Array = RunState.STARTER_MAGO.duplicate()
	expected_m.sort()
	assert_eq(ids_m, expected_m, "el mago arranca con SU starter elemental")
	for i in 10:
		assert_eq(db.card(run_m._roll_card_reward()).deck, "mago",
			"y su botín nunca ofrece carne ni oro")


func test_los_mazos_no_se_funden() -> void:
	var db := Db.load_all()
	var zarpazo := CardInstance.create("card_zarpazo", 900)
	var letra := CardInstance.create("card_letra_cambio", 901)
	var chk := Fusion.can_fuse(zarpazo, letra, [zarpazo, letra], 5, db)
	assert_true(not chk["ok"])
	assert_eq(chk["reason"], "mazos_distintos", "la carne no se funde con el oro")
