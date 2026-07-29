extends SceneTree
## Tres cartas del mago en fila, para ver que el arte ya no lleva el rectángulo
## negro y que el foil del marco no lo pisa.

func _init() -> void:
	_run()

func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	root.add_child(SymTheme.backdrop("res://assets/ai/bg_nido.png", 0.4))
	var db := Db.load_all()
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 30)
	fila.position = Vector2(300.0, 300.0)
	root.add_child(fila)
	for id in ["card_piromancia", "card_erupcion", "card_polen", "card_fortaleza"]:
		if not db.cards.has(id):
			continue
		var ci := CardInstance.create(id, 1)
		ci.upgraded = true
		var cv := CardView.new().setup(db, ci)
		cv.scale = Vector2(1.3, 1.3)
		fila.add_child(cv)
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png("res://docs/shots/mago_cartas.png")
	print("shot mago_cartas")
	quit(0)
