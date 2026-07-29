extends SceneTree
## Recorre el camino REAL del tutorial: portada → mano elegida → sala de ayuda →
## botón EMPEZAR → primer combate. Comprueba que al salir del tutorial se entra
## en la partida y no en cualquier otro sitio.
##
## Uso: godot --path . -s res://scripts/tutorial_flow_probe.gd


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	var gr := GameRoot.new()
	gr.set_anchors_preset(Control.PRESET_FULL_RECT)
	gr.size = Vector2(1920.0, 1080.0)
	root.add_child(gr)
	for i in 6:
		await process_frame
	gr._start_run("burgues")
	for i in 120:
		await process_frame
	print("pantalla tras arrancar: ", gr._screen)
	var tuto: TutorialScreen = _buscar(gr)
	if tuto == null:
		print("FALLO: no hay TutorialScreen en el árbol")
		quit(1)
		return
	print("mano en la sala: ", (gr._screen as CombatScreen).engine.cards.hand.size())
	tuto.abrir()
	for i in 4:
		await process_frame
	var sala_previa: Control = gr._screen
	tuto._aceptar()
	# Se espera POR CONDICIÓN y no por número de frames: este script corre sin
	# vsync y mil frames vacíos pueden ser una décima de segundo real, así que
	# contar frames no dice nada sobre si el barrido ha terminado.
	var guard := 0
	while gr._screen == sala_previa and guard < 4000:
		await process_frame
		guard += 1
	print("pantalla tras EMPEZAR: ", gr._screen)
	if gr._screen is CombatScreen:
		var e: CombatEngine = (gr._screen as CombatScreen).engine
		print("  sala_ayuda=", e.sala_ayuda, " enemigos=", e.enemies.size(),
			" mano=", e.cards.hand.size())
	quit(0)


func _buscar(n: Node) -> TutorialScreen:
	if n is TutorialScreen:
		return n
	for c in n.get_children():
		var r := _buscar(c)
		if r != null:
			return r
	return null
