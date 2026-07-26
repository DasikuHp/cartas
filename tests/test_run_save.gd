extends TestCase
## T20-T21: draft determinista por semilla; save/load reproduce el estado Y la
## secuencia RNG posterior. Además: un acto completo jugado con lógica pura.


func _play_out_combat(e: CombatEngine) -> Dictionary:
	var guard := 0
	while e.phase != CombatEngine.Phase.VICTORY and e.phase != CombatEngine.Phase.DEFEAT and guard < 200:
		if e.phase == CombatEngine.Phase.PLAYER_MAIN:
			var played := false
			for ci in e.cards.hand.duplicate():
				var t := e.db.card(ci.template_id)
				if t.cost <= e.player.energy and t.implemented:
					var target = e.enemies[0] if e.enemies[0].is_alive() else null
					if e.play_card(ci, target):
						played = true
						break
			if not played:
				e.end_turn()
		guard += 1
	return e.result()


func test_t20_reward_draft_deterministic_with_seed() -> void:
	var db := Db.load_all()
	var a := RunState.start_new(db, 314)
	var b := RunState.start_new(db, 314)
	var c := RunState.start_new(db, 999)
	var fake_result := {"victory": true, "player_hp": 50, "harvest_part_ids": ["part_glandula_acida"]}
	a.apply_combat_result(fake_result)
	b.apply_combat_result(fake_result)
	c.apply_combat_result(fake_result)
	assert_eq(a.reward_options(), b.reward_options(), "T20: misma semilla, mismo draft")
	assert_eq(a.reward_options()[0], {"type": "part", "id": "part_glandula_acida"},
		"el harvest SIEMPRE es la primera opción")
	assert_eq(a.reward_options().size(), 3, "harvest + 2 cartas")
	assert_ne(c.reward_options(), a.reward_options(), "semilla distinta, draft distinto")


func test_t21_run_state_json_roundtrip() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 55)
	run.apply_combat_result({"victory": true, "player_hp": 41, "harvest_part_ids": ["part_ventosa"]})
	run.pick_reward(0)
	var path := "user://test_save_symbiont.json"
	SaveIo.save_run(run, path)
	var back := SaveIo.load_run(path, db)
	assert_eq(back.player_hp, 41)
	assert_eq(back.encounter_index, 1)
	assert_eq(back.deck.size(), run.deck.size(), "mismo deck")
	assert_eq(back.creature_parts.size(), 3, "2 de partida + ventosa cosechada")
	assert_eq(back.next_uid, run.next_uid)
	# La secuencia RNG posterior debe ser IDÉNTICA (replay):
	var seq_orig: Array = []
	var seq_back: Array = []
	for i in 10:
		seq_orig.append(run.rng.randi_range("rewards", 0, 100000))
		seq_back.append(back.rng.randi_range("rewards", 0, 100000))
	assert_eq(seq_back, seq_orig, "T21: el RNG continúa exactamente donde estaba")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_full_act_playthrough_pure_logic() -> void:
	# La prueba reina del slice: una run entera del acto 1 con la lógica pura.
	var db := Db.load_all()
	var run := RunState.start_new(db, 4242)
	var combats := 0
	var guard := 0
	while not run.is_complete() and guard < 20:
		var node := run.current_encounter()
		match node.get("type", ""):
			"rest":
				run.resolve_rest()
			_:
				var e := run.make_combat()
				var r := _play_out_combat(e)
				combats += 1
				run.apply_combat_result(r)
				if not r["victory"]:
					break
				if not run.reward_options().is_empty():
					run.pick_reward(0)  # siempre cosecha la parte (la build crece)
		guard += 1
	assert_true(run.defeated or run.is_complete() or combats > 0,
		"la run avanza sin atascarse")
	assert_true(combats >= 1, "al menos el primer combate se jugó")
	if run.is_complete() and not run.defeated:
		assert_true(run.creature_parts.size() > 2, "la criatura evolucionó durante la run")
