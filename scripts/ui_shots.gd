extends SceneTree
## Harness de playtest visual: monta cada pantalla con una run REAL, renderiza
## frames de verdad (correr SIN --headless) y guarda capturas en docs/shots/.
## Uso: godot --path . -s res://scripts/ui_shots.gd
## Verifica en imagen: anclajes del composite de criatura, layout de combate,
## draft con harvest primero, cámara de fusión con preview y descanso.


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	var db := Db.load_all()
	var run := RunState.start_new(db, 20260726)
	# Criatura evolucionada: varias familias y un rasgo a nivel 3 (tinte+escala).
	run.creature_parts.append(PartInstance.create("part_garra_mantis"))
	run.creature_parts.append(PartInstance.create("part_glandula_acida"))
	run.creature_parts.append(PartInstance.create("part_membrana_alar"))
	run.creature_parts.append(PartInstance.create("part_fauces_basicas", 2))
	run.plasma = 1
	run.deck.append(CardInstance.create("card_nectar_simbiotico", run.next_uid))
	run.next_uid += 1
	run.deck.append(CardInstance.create("card_esporas", run.next_uid))
	run.next_uid += 1
	# 1. Combate real del primer nodo.
	var engine := run.make_combat()
	var combat := CombatScreen.new()
	combat.setup(db, engine, "res://assets/ai/bg_cienaga.png", run.creature_parts, run)
	# La mano ES el cursor. En un script de SceneTree no hay foco de ventana y
	# Input.warp_mouse() no surte efecto, así que se fija con el override.
	combat.hand_cursor().override_target = Vector2(1010.0, 806.0)
	await _shot(combat, "combat")
	# 2. Draft tras "vencer a la élite" (plasma y harvest visibles).
	run.apply_combat_result({"victory": true, "player_hp": 48,
		"harvest_part_ids": ["part_garra_mantis"], "plasma_dropped": 1})
	var draft := DraftScreen.new()
	draft.setup(db, run)
	await _shot(draft, "draft")
	# 3. Cámara de fusión.
	var fusion := FusionScreen.new()
	fusion.setup(db, run)
	await _shot(fusion, "fusion")
	# 4. Descanso.
	var rest := RestScreen.new()
	rest.setup(db, run)
	await _shot(rest, "rest")
	# 5. Título (la escena main completa, tal y como arranca el juego).
	var main_scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	await _shot(main_scene, "title")

	# 5b. El selector de mano: por defecto (leproso al centro) y con el burgués
	# traído al centro — composición, placa y atenuado de las laterales.
	await _shot(HandSelectScreen.new().setup(), "hand_select")
	var select := HandSelectScreen.new().setup()
	await _shot(select, "hand_select_burgues", 34, func(): select._select(1))

	# 6. Altar cebado con el tenedor abierto. Va al final y con una run NUEVA para
	# no mover los streams de RNG de las capturas anteriores.
	var run2 := RunState.start_new(db, 20260726)
	var sac := CombatScreen.new()
	sac.setup(db, run2.make_combat(), "res://assets/ai/bg_cienaga.png", run2.creature_parts, run2)
	sac.hand_cursor().override_target = Vector2(560.0, 700.0)
	await _shot(sac, "sacrificio", 46, func(): sac.harness_offer(2))

	# 7. El tenedor de la AMALGAMA, que es el que tiene brazo maldito. Se monta el
	# panel solo: llegar aquí jugando exige dos clics que este script no puede dar,
	# y lo que hay que verificar es su composición.
	var low := CardInstance.create("card_zarpazo", 900)
	var high := CardInstance.create("card_bastion_quitinoso", 901)
	var paths: Array = []
	for mode in [Amalgam.MODE_ABERRACION, Amalgam.MODE_VESTIGIO]:
		paths.append(FusionScreen.mode_path(db, mode, Amalgam.make(low, high, db, 0, mode)))
	var fork := ForkPanel.new().setup(db, "AMALGAMA",
		"Dentellada manda · Bastión quitinoso se disuelve dentro. Cuesta 1 de plasma.",
		paths, "NO TOCAR NADA")
	await _shot(fork, "tenedor", 34)
	quit(0)


func _shot(screen: Control, shot_name: String, settle: int = 20,
		after: Callable = Callable()) -> void:
	root.add_child(screen)
	# Algunas capturas necesitan tocar la pantalla YA montada (el altar no se puede
	# cebar antes de entrar al árbol: los tweens necesitan estar dentro).
	if after.is_valid():
		for i in 4:
			await process_frame
		after.call()
	# Con la UI animada hacen falta más frames: la mano se reparte, las barras
	# se llenan y los actores respiran. 6 frames pillaban la escena a medio montar.
	for i in settle:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png("res://docs/shots/%s.png" % shot_name)
	print("shot: ", shot_name)
	screen.queue_free()
	await process_frame
