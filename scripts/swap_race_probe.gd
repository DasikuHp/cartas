extends SceneTree
## Fuerza la carrera que dejaba la partida colgada: pedir el combate mientras la
## sala de ayuda todavía está entrando con su barrido.
func _init() -> void: _run()
func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	var gr := GameRoot.new()
	gr.set_anchors_preset(Control.PRESET_FULL_RECT)
	gr.size = Vector2(1920.0, 1080.0)
	root.add_child(gr)
	for i in 6:
		await process_frame
	gr._start_run("mago")
	await process_frame            # el barrido acaba de empezar
	gr._on_tutorial_done(false)    # y ya se pide el combate: la carrera
	var guard := 0
	while guard < 6000:
		await process_frame
		guard += 1
		if gr._screen is CombatScreen and not (gr._screen as CombatScreen).engine.sala_ayuda:
			break
	var ok := gr._screen is CombatScreen and not (gr._screen as CombatScreen).engine.sala_ayuda
	if ok:
		var e: CombatEngine = (gr._screen as CombatScreen).engine
		print("OK: entra en partida — enemigos=", e.enemies.size(), " mano=", e.cards.hand.size())
	else:
		print("COLGADO: sigue en ", gr._screen)
	quit(0 if ok else 1)
