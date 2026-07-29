extends SceneTree
## EL TEXTO NUNCA SE SALE DE LA CARTA — el guardián de ese invariante.
##
## Monta un CardView REAL de cada carta del juego y de cada fusión autorada (los
## tres brazos, los tres mazos), y comprueba que el texto que acaba pintándose
## cabe en la ventana de reglas de su marco. No mide una fórmula: mide el Label
## que se dibuja, con su fuente y su cuerpo de letra finales.
##
## Uso: godot --headless --path . -s res://scripts/canvas_probe.gd
## Sale 1 si alguna carta desborda.

var _malas: Array = []
var _vistas := 0


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	var db := Db.load_all()
	for t in db.all_cards():
		if not t.implemented:
			continue
		await _check(db, CardInstance.create(t.id, 1), t.id)
		var up := CardInstance.create(t.id, 2)
		up.upgraded = true
		await _check(db, up, t.id + "+")
	# Y las fusiones, que son las que de verdad se pasaban de largo.
	var pares := {
		"leproso": ["card_zarpazo", "card_caparazon"],
		"mago": ["card_chispazo", "card_muro_escarcha"],
		"coinflip": ["card_letra_cambio", "card_aval"],
	}
	for mazo in pares:
		var a := CardInstance.create(pares[mazo][0], 900)
		var b := CardInstance.create(pares[mazo][1], 901)
		for modo in [Amalgam.MODE_ASCENSO, Amalgam.MODE_ABERRACION, Amalgam.MODE_VESTIGIO]:
			await _check(db, Amalgam.make(a, b, db, 0, modo), "%s/%s" % [mazo, modo])

	print("canvas: %d cartas medidas, %d desbordan" % [_vistas, _malas.size()])
	for m in _malas:
		print("  DESBORDA ", m)
	quit(1 if not _malas.is_empty() else 0)


func _check(db: Db, ci: CardInstance, etiqueta: String) -> void:
	var cv := CardView.new().setup(db, ci)
	root.add_child(cv)
	await process_frame
	_vistas += 1
	var deck: String = db.card(ci.template_id).deck
	var caja: Vector2 = (CardView.ZONES[deck]["rules"] as Rect2).size * CardView.CARD_SIZE
	for n in cv.get_children():
		var l := n as Label
		if l == null or l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			continue
		var alto: float = SymTheme.font_body().get_multiline_string_size(
			l.text, HORIZONTAL_ALIGNMENT_CENTER, caja.x,
			l.get_theme_font_size("font_size"), -1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND).y
		if alto > caja.y + 0.5:
			_malas.append("%s (%s): %.0f px en una caja de %.0f" % [etiqueta, deck, alto, caja.y])
	cv.queue_free()
