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


## CAMBIO DE CONTENIDO A PROPOSITO: el botin ya no es una fila de tres cosas
## sueltas con boton de rechazar, son TRES VIAS y solo se entra por una.
func test_t20_reward_routes_deterministic_with_seed() -> void:
	var db := Db.load_all()
	var a := RunState.start_new(db, 314)
	var b := RunState.start_new(db, 314)
	var c := RunState.start_new(db, 999)
	var fake_result := {"victory": true, "player_hp": 50}
	a.apply_combat_result(fake_result)
	b.apply_combat_result(fake_result)
	c.apply_combat_result(fake_result)
	assert_eq(a.reward_routes(), b.reward_routes(), "T20: misma semilla, mismo botin")
	assert_ne(c.reward_routes(), a.reward_routes(), "semilla distinta, botin distinto")
	# Las PARTES salieron del botín el 28 jul: la vía de estadísticas son dos
	# sellos y nada más. El harvest se sigue calculando, pero ya no se ofrece.
	var stats: Array = a.reward_routes()[RunState.ROUTE_STATS]
	assert_eq(stats.size(), RunState.SEAL_OPTIONS, "la via son DOS sellos")
	for s in stats:
		assert_eq(String(s["type"]), "seal", "y solo sellos")
	for i in range(1, stats.size()):
		assert_eq(stats[i]["type"], "seal")
	var cards: Array = a.reward_routes()[RunState.ROUTE_CARDS]
	assert_eq(cards.size(), RunState.ROUTE_OPTIONS)
	assert_true(cards[0]["upgraded"], "T20: las cartas del botin vienen MEJORADAS")


func test_t20b_comprar_no_cierra_la_tienda_pero_amalgamar_si() -> void:
	# Cambio del 29 jul: con los DEDOS, coger una cosa ya no te echa. Si te llega
	# para dos cartas te llevas dos; lo comprado se retira del mostrador y el
	# resto sigue a la venta. La AMALGAMA es la excepcion: se paga con la tienda.
	var db := Db.load_all()
	var run := RunState.start_new(db, 77)
	run.apply_combat_result({"victory": true, "player_hp": 50})
	var before := run.deck.size()
	var cuantas: int = (run.reward_routes()[RunState.ROUTE_CARDS] as Array).size()
	assert_true(run.take_reward(RunState.ROUTE_CARDS, 0)["ok"])
	assert_eq(run.deck.size(), before + 1, "T20b: la carta entra en el mazo")
	assert_true(run.deck[-1].upgraded, "T20b: y entra mejorada")
	assert_true(run.has_rewards(), "T20b: la tienda sigue abierta")
	assert_eq((run.reward_routes()[RunState.ROUTE_CARDS] as Array).size(), cuantas - 1,
		"T20b: pero lo comprado ya no esta en el mostrador")
	assert_true(run.take_reward(RunState.ROUTE_CARDS, 0)["ok"], "T20b: y se puede comprar mas")
	assert_eq(run.deck.size(), before + 2)
	# La amalgama sí lo cierra todo.
	assert_true(run.take_reward(RunState.ROUTE_AMALGAM, 0)["ok"])
	assert_true(not run.has_rewards(), "T20b: amalgamar cierra el boton entero")


func test_t20c_el_sello_necesita_carta_y_no_se_repite() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 91)
	run.apply_combat_result({"victory": true, "player_hp": 50})
	var seal_id: String = (run.reward_routes()[RunState.ROUTE_STATS] as Array)[0]["id"]
	assert_eq(run.take_reward(RunState.ROUTE_STATS, 0, -1)["reason"], "sin_carta",
		"T20c: un sello suelto no existe, va pegado a algo")
	var uid: int = run.deck[0].uid
	assert_true(run.take_reward(RunState.ROUTE_STATS, 0, uid)["ok"])
	assert_true(run.deck[0].seals.has(seal_id), "T20c: la carta queda marcada")


func test_character_roundtrip_y_saves_viejos() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 13, "burgues")
	assert_eq(run.character, "burgues", "start_new fija el personaje")
	var back := RunState.from_dict(run.to_dict(), db)
	assert_eq(back.character, "burgues", "el personaje sobrevive al roundtrip")
	# Un save de antes del mazo 2 no trae la clave: era siempre el leproso.
	var old := run.to_dict()
	old.erase("character")
	assert_eq(RunState.from_dict(old, db).character, "leproso",
		"save viejo sin personaje carga como leproso")


func test_t21_run_state_json_roundtrip() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 55)
	run.apply_combat_result({"victory": true, "player_hp": 41})
	# El botín ya no da partes: se cobra un SELLO sobre la primera carta del mazo.
	run.take_reward(RunState.ROUTE_STATS, 0, run.deck[0].uid)
	var path := "user://test_save_symbiont.json"
	SaveIo.save_run(run, path)
	var back := SaveIo.load_run(path, db)
	assert_eq(back.player_hp, 41)
	assert_eq(back.encounter_index, 1)
	assert_eq(back.deck.size(), run.deck.size(), "mismo deck")
	assert_eq(back.deck[0].seals, run.deck[0].seals, "el sello sobrevive al guardado")
	assert_eq(back.next_uid, run.next_uid)
	# La secuencia RNG posterior debe ser IDÉNTICA (replay):
	var seq_orig: Array = []
	var seq_back: Array = []
	for i in 10:
		seq_orig.append(run.rng.randi_range("rewards", 0, 100000))
		seq_back.append(back.rng.randi_range("rewards", 0, 100000))
	assert_eq(seq_back, seq_orig, "T21: el RNG continúa exactamente donde estaba")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## EL TENDERO YA DESPACHADO sobrevive al guardado: si le cogiste las cartas, al
## volver del menú sigue tumbado con las dos peinetas y no te fía otra vez. Va en
## un test PROPIO porque cerrar una ronda consume el stream "rewards" y eso
## rompería la comprobación de continuidad del RNG del test de round-trip.
func test_tendero_despachado_sobrevive_al_guardado() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 91)
	run.tendero_cerrado = true
	var path := "user://test_save_tendero.json"
	SaveIo.save_run(run, path)
	assert_true(SaveIo.load_run(path, db).tendero_cerrado,
		"sigue despachado tras salir y entrar del menú")
	run.apply_combat_result({"victory": true, "player_hp": 50})
	assert_true(not run.tendero_cerrado, "ronda nueva, tienda abierta otra vez")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## LAS TRES FIADAS son una de cada clase —ataque, defensa y robo— y no tres copias
## del mismo golpe: son exactamente las que enseña el contrato del tutorial.
func test_las_tres_fiadas_son_una_de_cada() -> void:
	var db := Db.load_all()
	for quien in ["leproso", "burgues", "mago"]:
		var run := RunState.start_new(db, 7, String(quien))
		var fiadas: Array = []
		for ci in run.deck:
			if ci.prestada:
				fiadas.append(ci.template_id)
		assert_eq(fiadas.size(), 3, "%s: tres cartas fiadas" % quien)
		var unicas := {}
		for id in fiadas:
			unicas[id] = true
		assert_eq(unicas.size(), 3, "%s: tres cartas DISTINTAS" % quien)
		assert_eq(run.alquiler(), 30, "%s: y el alquiler sigue siendo el de tres" % quien)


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
				if run.has_rewards():
					# Se cobra un SELLO si cabe en alguna carta (una carta no admite
					# dos veces el mismo), y si no, una carta. Lo que se prueba es
					# que el botín SIEMPRE se puede cobrar por alguna vía.
					var taken := {"ok": false}
					for ci in run.deck:
						taken = run.take_reward(RunState.ROUTE_STATS, 0, ci.uid)
						if taken["ok"]:
							break
					if not taken["ok"]:
						taken = run.take_reward(RunState.ROUTE_CARDS, 0)
					assert_true(taken["ok"], "el botin siempre se puede cobrar")
		guard += 1
	assert_true(run.defeated or run.is_complete() or combats > 0,
		"la run avanza sin atascarse")
	assert_true(combats >= 1, "al menos el primer combate se jugó")
	if run.is_complete() and not run.defeated:
		# La criatura ya no crece por botín (las partes salieron el 28 jul); lo que
		# tiene que haber crecido es el MAZO: sellos pegados o cartas nuevas.
		var marcadas := 0
		for ci in run.deck:
			marcadas += ci.seals.size()
		assert_true(marcadas > 0 or run.deck.size() > 10,
			"el mazo creció durante la run (sellos o cartas)")
