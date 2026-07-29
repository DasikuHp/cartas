extends SceneTree
## Harness de playtest visual: monta cada pantalla con una run REAL, renderiza
## frames de verdad (correr SIN --headless) y guarda capturas en docs/shots/.
## Uso: godot --path . -s res://scripts/ui_shots.gd
## Verifica en imagen: layout de combate,
## botín, cámara de fusión con preview y descanso.


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	var db := Db.load_all()
	var run := RunState.start_new(db, 20260726)
	run.plasma = 1
	run.deck.append(CardInstance.create("card_nectar_simbiotico", run.next_uid))
	run.next_uid += 1
	run.deck.append(CardInstance.create("card_esporas", run.next_uid))
	run.next_uid += 1
	# 1. Combate real del primer nodo.
	var engine := run.make_combat()
	var combat := CombatScreen.new()
	combat.setup(db, engine, "res://assets/ai/bg_cienaga.png", run)
	# La mano ES el cursor. En un script de SceneTree no hay foco de ventana y
	# Input.warp_mouse() no surte efecto, así que se fija con el override.
	combat.hand_cursor().override_target = Vector2(1010.0, 806.0)
	await _shot(combat, "combat")
	# 2. Draft tras "vencer a la élite" (plasma y harvest visibles).
	# Con RECIBO: se cobra el botín sin recibir daño (para ver la bonificación) y
	# se paga el alquiler del mazo, que es lo que hay que poder leer de un vistazo.
	var recibo := {"botin": run.cobrar_botin("elite", true)}
	run.correr_interes()
	recibo["alquiler"] = run.pagar_alquiler()
	run.apply_combat_result({"victory": true, "player_hp": 48,
		"plasma_dropped": 1})
	var draft := DraftScreen.new()
	draft.setup(db, run, recibo)
	await _shot(draft, "draft", 20, Callable(), false)
	# El tendero ABIERTO: enseña dos cartas antes de fiarlas, y todo lo que dice
	# vive al costado — encima tapaba el botín, debajo se salía de la pantalla.
	await _shot(draft, "draft_tendero", 14, func() -> void:
		draft._tendero._abrir_bolsa()
		draft._tendero._ensenar(2), false)
	# Y DESPACHADO: tras aceptar se queda con las dos peinetas, sin rebobinar.
	await _shot(draft, "draft_tendero_final", 14, func() -> void:
		draft._tendero._aceptar())
	# 3. Cámara de fusión.
	var fusion := FusionScreen.new()
	fusion.setup(db, run)
	# Con las dos ranuras llenas: lo que hay que verificar es que LO QUE SALE
	# pinta la carta antes de gastar el plasma.
	await _shot(fusion, "fusion", 20, func() -> void:
		fusion._on_card_clicked(fusion._grid.get_child(0) as CardView)
		fusion._on_card_clicked(fusion._grid.get_child(4) as CardView))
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

	# 5c. LA ORDALÍA: la prueba de pulso de élites y jefe. Se monta el overlay
	# solo — llegar aquí jugando exige un turno entero contra la mantis, y lo que
	# hay que verificar es que la diana y el cerco se ven y se entienden.
	await _shot(OrdealOverlay.new().setup({"hits": 2, "window": 1.1}, 4242), "ordalia", 24)

	# 5e. El menú de ESC, con la configuración abierta (que es lo que hay que ver:
	# los tres volúmenes, la resolución y la pantalla completa).
	var root_pausa := GameRoot.new()
	await _shot(root_pausa, "pausa", 20, func() -> void:
		root_pausa.set_anchors_preset(Control.PRESET_FULL_RECT)
		root_pausa.size = Vector2(1920.0, 1080.0)
		root_pausa.run = RunState.start_new(db, 20260728, "leproso")
		root_pausa._open_pause()
		root_pausa._pause.call_deferred("_toggle_options"))
	# EL MENÚ DE PAUSA PAUSA EL ÁRBOL DE VERDAD, y el harness comparte árbol con
	# todo lo que venga después. Sin devolverlo aquí, las capturas siguientes salen
	# CONGELADAS —sin typewriter, sin tweens, sin nada— y parece que la animación
	# está rota cuando lo que está parado es el reloj.
	paused = false

	# 5d. LA ESPIRAL: la puerta entre vueltas. Se monta con una run que ya cerró
	# el acto y va por la vuelta 2, para ver la regla que se estrena abajo.
	# El GameRoot monta el título en su `_ready`, así que la run se le pone DESPUÉS
	# de estar en el árbol (por eso va en el callback `after`).
	var root_espiral := GameRoot.new()
	await _shot(root_espiral, "espiral", 26, func() -> void:
		# En el juego real el GameRoot es la escena raíz y ocupa la ventana; aquí
		# cuelga suelto del árbol, así que hay que darle el tamaño a mano o sus
		# hijos anclados a "pantalla completa" se anclan a un rect de 0×0.
		root_espiral.set_anchors_preset(Control.PRESET_FULL_RECT)
		root_espiral.size = Vector2(1920.0, 1080.0)
		root_espiral.run = RunState.start_new(db, 20260728, "leproso")
		root_espiral.run.cycle = 2
		root_espiral.run.encounter_index = db.encounters().size()
		root_espiral._show_cycle_gate())

	# 5f. LA SALA DE AYUDA. Es la pantalla de COMBATE con el hueco del enemigo
	# vacío, LA MANO VACÍA y el ítem ¿AYUDA? colgado ahí. Se capturan el ítem sin
	# abrir, una página con su carta flotando, el contrato con las tres, y la
	# caída a la mano — que es lo que enlaza con la primera partida.
	var run_t := RunState.start_new(db, 20260729, "burgues")
	var sala := CombatScreen.new()
	sala.setup(db, run_t.make_tutorial(), "res://assets/ai/bg_cienaga.png", run_t)
	var tuto := TutorialScreen.montar_en(sala, "burgues")
	await _shot(sala, "tutorial_item", 20, Callable(), false)
	await _shot(sala, "tutorial_ataque", 8, func() -> void: tuto.harness_pagina(0, 26), false)
	await _shot(sala, "tutorial_robo", 6, func() -> void: tuto.harness_pagina(2), false)
	await _shot(sala, "tutorial_mecanica", 6, func() -> void: tuto.harness_pagina(3), false)
	await _shot(sala, "tutorial_contrato", 6, func() -> void: tuto.harness_pagina(4), false)
	await _shot(sala, "tutorial_caida", 18, func() -> void: tuto._aceptar(), false)

	# 5g. EL COMBATE DEL MAGO: lo único que hay que ver aquí es la GRIETA del bicho
	# en el aviso — la información que sólo él tiene.
	var run_m := RunState.start_new(db, 20260729, "mago")
	var mago := CombatScreen.new()
	mago.setup(db, run_m.make_combat(), "res://assets/ai/bg_cienaga.png", run_m)
	# Con el ¿AYUDA? AVISANDO: el contrato de la esquina se agita y enciende su
	# aspa cuando hay un arma nueva sobre la mesa. Pulsarlo es opcional.
	await _shot(mago, "combate_mago", 26, func() -> void:
		mago._mecanica_pendiente = "steal_cards"
		mago._aviso_ayuda.visible = true, false)
	# Y la EXPLICACIÓN, si le das.
	await _shot(mago, "mecanica_popup", 12, func() -> void:
		mago._explicar_mecanica("steal_cards"))

	# 6. Altar cebado con el tenedor abierto. Va al final y con una run NUEVA para
	# no mover los streams de RNG de las capturas anteriores.
	var run2 := RunState.start_new(db, 20260726)
	var sac := CombatScreen.new()
	sac.setup(db, run2.make_combat(), "res://assets/ai/bg_cienaga.png", run2)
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


## `libera` a false deja la pantalla montada para la captura siguiente: la sala de
## ayuda encadena cuatro tomas de LA MISMA pantalla y remontarla en cada una
## reiniciaría el ítem.
func _shot(screen: Control, shot_name: String, settle: int = 20,
		after: Callable = Callable(), libera: bool = true) -> void:
	if screen.get_parent() != null:
		await _reshot(screen, shot_name, settle, after)
		return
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
	if not libera:
		return
	screen.queue_free()
	await process_frame


## Otra toma de una pantalla que YA está montada.
func _reshot(screen: Control, shot_name: String, settle: int,
		after: Callable) -> void:
	if after.is_valid():
		after.call()
	for i in settle:
		await process_frame
	root.get_texture().get_image().save_png("res://docs/shots/%s.png" % shot_name)
	print("shot: ", shot_name)
