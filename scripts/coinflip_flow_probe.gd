extends SceneTree
## Playtest del flujo del selector de mano, de punta a punta y con las pantallas
## REALES: título → "Nueva run" → carrusel → burgués al centro → elegir →
## combate con la mano del burgués pegada al cursor. Guarda capturas en
## docs/shots/flow_*.png y falla (exit 1) si cualquier paso no deja el juego
## donde debe. Correr SIN --headless.
##
## El probe escribe user://symbiont_save.json al arrancar la run: si el usuario
## tenía partida, se le respalda y se le devuelve al final.

var _fails := 0


func _init() -> void:
	_run()


func _check(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		push_error("FLOW FAIL: " + what)
	print(("OK  " if cond else "FAIL") + "  " + what)


func _settle(frames: int) -> void:
	for i in frames:
		await process_frame


func _shot(shot_name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png("res://docs/shots/%s.png" % shot_name)
	print("shot: ", shot_name)


func _find_button(node: Node, label: String) -> Button:
	if node is Button and (node as Button).text == label:
		return node
	for child in node.get_children():
		var hit := _find_button(child, label)
		if hit != null:
			return hit
	return null


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	# Respaldo del save real del usuario, si lo hay.
	var save_path := ProjectSettings.globalize_path("user://symbiont_save.json")
	var backup := ""
	if FileAccess.file_exists(save_path):
		backup = FileAccess.get_file_as_string(save_path)

	root.theme = SymTheme.build()
	var gr: GameRoot = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(gr)
	await _settle(20)

	# 1. Título → Nueva run abre el carrusel, NO una run.
	var new_btn := _find_button(gr, "Nueva run")
	_check(new_btn != null, "el título tiene botón Nueva run")
	new_btn.pressed.emit()
	await _settle(20)
	var select := gr._screen as HandSelectScreen
	_check(select != null, "Nueva run abre el selector de mano")
	_check(gr.run == null, "todavía no hay run: primero se elige la mano")
	_shot("flow_hand_select")

	# 2. Traer al burgués al centro y elegirlo.
	select._select(1)
	await _settle(25)
	_shot("flow_hand_select_burgues")
	select._choose()
	await _settle(40)
	var combat := gr._screen as CombatScreen
	_check(combat != null, "elegir arranca la run y entra en combate")
	if combat != null:
		var hand := combat.hand_cursor()
		_check(hand.character == "burgues", "la mano del combate es la del burgués")
		# La secuencia de la apuesta, pose a pose, con el cursor clavado.
		hand.override_target = Vector2(1010.0, 700.0)
		hand.set_pose("coin")
		await _settle(16)
		_shot("flow_combat_burgues_coin")
		hand.set_pose("catch")
		await _settle(16)
		_shot("flow_combat_burgues_catch")
	_check(gr.run != null and gr.run.character == "burgues",
		"la run recuerda el personaje")

	# 2c. El ATRIL con una carta puesta y el GRIMORIO en árbol, para verlos.
	if combat != null:
		if not combat.engine.cards.hand.is_empty():
			combat._open_reader(combat.engine.cards.hand[0])
			await _settle(14)
			_shot("flow_atril")
			combat._close_reader()
		gr.run.record_fusion("card_letra_cambio", "card_aval", "Aval Solidario", "altar")
		gr.run.record_fusion("card_letra_cambio", "card_cara_o_cruz", "Cláusula Viva", "amalgama")
		gr.run.record_fusion("card_soborno", "card_aval", "Testaferro", "altar")
		combat._grimoire.toggle()
		await _settle(14)
		_shot("flow_grimorio")
		combat._grimoire.toggle()

	# 2b. La moneda: cadena coin→catch y el VFX con sus dos finales, forzados
	# para verlos en captura (el resultado real lo decide el motor en juego).
	if combat != null:
		var hand := combat.hand_cursor()
		var from: Vector2 = Vector2(1010.0, 700.0) + Vector2(24.0, -70.0)
		hand.set_pose_chain(["coin", "catch"])
		Vfx.coin_toss(combat._fx, from, true)
		await _settle(22)
		_shot("flow_coin_vuelo")
		await _settle(40)
		_shot("flow_coin_oro")
		Vfx.coin_toss(combat._fx, from, false)
		await _settle(62)
		_shot("flow_coin_sello")

	# 2d. EL MAGO: la secuencia COMPLETA de un hechizo de fuego con el arte real,
	# en los 3 actos del sistema: la mano encadena cast_fuego → cast_fuego_2, el
	# proyectil nace en la palma, vuela alternando frames y llega hinchado, y el
	# golpe revienta en aditivo con la peineta y el sello de quemadura. El glifo
	# arcano, aparte — es el hechizo que no viaja.
	var db2 := Db.load_all()
	var run_mago := RunState.start_new(db2, 99, "mago")
	var cs := CombatScreen.new()
	cs.setup(db2, run_mago.make_combat(), "res://assets/ai/bg_cienaga.png",
		run_mago.creature_parts, run_mago)
	root.add_child(cs)
	cs.hand_cursor().override_target = Vector2(1010.0, 700.0)
	await _settle(20)
	var hand_m := cs.hand_cursor()
	_check(hand_m.character == "mago", "el combate del mago usa su mano")
	_check(hand_m._sprites.has("cast_fuego_2"), "el frame 2 del cast está montado")
	_shot("flow_mago_combate")
	# ACTO 1 — la mano: el fuego nace (cast) y crece (cast_2), encadenados.
	hand_m.set_pose_chain(["cast_fuego", "cast_fuego_2"])
	await _settle(10)
	_shot("flow_mago_cast_1")
	# El save_png de cada shot infla el delta y acelera los holds: esperar el
	# CAMBIO de pose, no un número de frames.
	var waited := 0
	while hand_m.pose == "cast_fuego" and waited < 90:
		await process_frame
		waited += 1
	_check(hand_m.pose == "cast_fuego_2", "la cadena cae en el frame 2 sola")
	_shot("flow_mago_cast_2")
	# ACTO 2 — el proyectil: nace en la palma, vuela con frames alternos.
	var tv0: ActorView = cs._enemy_views.values()[0]
	Vfx.projectile(cs._fx, Vector2(1030.0, 640.0), tv0.hit_point(), "fuego")
	await _settle(8)
	_shot("flow_mago_bola_nace")
	await _settle(14)
	_shot("flow_mago_bola_vuelo")
	# ACTO 3 — el golpe: impacto aditivo, la PEINETA llega ahora, y el sello.
	await _settle(14)
	hand_m.set_pose("flip", true)
	Vfx.seal_stamp(cs._fx, tv0.hit_point(), "quemadura")
	await _settle(10)
	_shot("flow_mago_impacto")
	# El ARCANO no viaja: glifo girando sobre la mano y estallando ahí.
	Vfx.arcane_glyph(cs._fx, Vector2(1030.0, 640.0))
	await _settle(20)
	_shot("flow_mago_glifo")
	cs.queue_free()
	await _settle(2)

	# 3. El save escrito restaura el personaje.
	var back := SaveIo.load_run("user://symbiont_save.json", gr.db)
	_check(back.character == "burgues", "Continuar restauraría al burgués")

	# Devolver el save del usuario a su sitio (o borrar el del probe).
	if backup != "":
		var f := FileAccess.open(save_path, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(save_path)
	print("FLOW: %d fallos" % _fails)
	quit(1 if _fails > 0 else 0)
