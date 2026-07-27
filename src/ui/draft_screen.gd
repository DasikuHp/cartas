class_name DraftScreen
extends Control
## LO QUE QUEDA DEL BICHO — la pantalla de después de cada enfrentamiento.
##
## Antes era un draft: tres cosas sueltas en fila y un botón de "rechazar botín".
## Eso no decidía nada. Ahora son **tres VÍAS** y solo entras por una:
##
##   ESTADÍSTICAS  lo cosechado del cuerpo (partes) y SELLOS para marcar una carta.
##                 Crece TU CUERPO. Es lo único permanente de verdad.
##   CARTAS        tres cartas ya mejoradas. Crece el MAZO — y un mazo grande es
##                 un mazo lento, así que no es gratis.
##   AMALGAMA      un plasma y la cámara abierta. Es la única vía que hace el mazo
##                 más PEQUEÑO y más raro.
##
## No hay renuncia y no hay "coge lo que quieras": elegir una vía es cerrar las
## otras dos, y ahí está toda la presión del bucle.
##
## Las tres vías son puertas: se abren, respiran y se apagan entre sí al pasar el
## cursor, igual que el tenedor. Al entrar en una, las otras se caen de la mesa.

signal reward_taken
signal fusion_requested

const CARD_W := 420.0
const CARD_H := 560.0
const GAP := 46.0

const ROUTE_TITLE := {
	RunState.ROUTE_STATS: "LO QUE ERA SUYO",
	RunState.ROUTE_CARDS: "LO QUE SABÍA HACER",
	RunState.ROUTE_AMALGAM: "LO QUE PUEDE SER",
}

const ROUTE_FLAVOUR := {
	RunState.ROUTE_STATS: "Te injertas lo que le arrancaste, o marcas una carta con un sello. Crece tu cuerpo.",
	RunState.ROUTE_CARDS: "Tres cartas, ya mejoradas. Crece el mazo — y un mazo grande es un mazo lento.",
	RunState.ROUTE_AMALGAM: "Un plasma y la cámara abierta. Dos cartas entran, una sale: el mazo se hace pequeño y raro.",
}

const ROUTE_COLOR := {
	RunState.ROUTE_STATS: SymTheme.VENOM_GREEN,
	RunState.ROUTE_CARDS: SymTheme.ENERGY_YELLOW,
	RunState.ROUTE_AMALGAM: SymTheme.FLESH_VIOLET,
}

var _db: Db
var _run: RunState
var _routes: Array = []          # Control por vía, en el orden de RunState.ROUTES
var _fx: Control
var _picker: Control = null      # a qué carta se le pega el sello
var _busy: bool = false


func setup(db: Db, run: RunState) -> void:
	_db = db
	_run = run
	_build()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var back := SymTheme.backdrop("res://assets/ai/bg_nido.png", 0.4)
	add_child(back)
	Vfx.ambient_spores(back, Vector2(1920.0, 1080.0), 2)

	var head := SymTheme.title_label("LO QUE QUEDA DEL BICHO", 44, SymTheme.ENERGY_YELLOW)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_constant_override("outline_size", 8)
	head.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	head.size = Vector2(1920.0, 60.0)
	head.position = Vector2(0.0, 96.0)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)

	var sub := SymTheme.body_label(
		"Una vía. Solo una. Elegir es cerrar las otras dos.", 18,
		SymTheme.TEXT_LIGHT.darkened(0.2))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.size = Vector2(1920.0, 30.0)
	sub.position = Vector2(0.0, 156.0)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub)

	var total := CARD_W * 3.0 + GAP * 2.0
	var left := (1920.0 - total) / 2.0
	for i in RunState.ROUTES.size():
		var route: String = RunState.ROUTES[i]
		var col := _build_route(route, Vector2(left + float(i) * (CARD_W + GAP), 250.0))
		_routes.append(col)

	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.z_index = 150
	add_child(_fx)

	_play_entrance()


func _build_route(route: String, pos: Vector2) -> Control:
	var color: Color = ROUTE_COLOR[route]
	var col := Control.new()
	col.size = Vector2(CARD_W, CARD_H)
	col.custom_minimum_size = col.size
	col.pivot_offset = col.size / 2.0
	col.position = pos
	col.mouse_filter = Control.MOUSE_FILTER_STOP
	col.mouse_entered.connect(_on_hover.bind(route, true))
	col.mouse_exited.connect(_on_hover.bind(route, false))
	add_child(col)

	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.SURFACE.r, SymTheme.SURFACE.g, SymTheme.SURFACE.b, 0.9), color, 3, 10))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(panel)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(box)

	var title := SymTheme.title_label(ROUTE_TITLE[route], 26, color)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title)

	var flav := SymTheme.body_label(ROUTE_FLAVOUR[route], 14,
		SymTheme.TEXT_LIGHT.darkened(0.32))
	flav.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flav.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flav.custom_minimum_size = Vector2(CARD_W - 24.0, 62.0)
	flav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(flav)

	var opts: Array = (_run.reward_routes().get(route, []) as Array)
	for i in opts.size():
		box.add_child(_build_option(route, opts[i] as Dictionary, i, color))
	return col


## Una opción dentro de una vía: fila clicable con su icono, su nombre y qué hace.
func _build_option(route: String, opt: Dictionary, idx: int, color: Color) -> Control:
	var row := Button.new()
	row.custom_minimum_size = Vector2(CARD_W - 28.0, 96.0)
	row.add_theme_stylebox_override("normal",
		SymTheme.panel_style(SymTheme.BG_DEEP, color.darkened(0.4), 2, 6))
	row.add_theme_stylebox_override("hover",
		SymTheme.panel_style(SymTheme.SURFACE.lightened(0.06), color, 2, 6))
	row.add_theme_stylebox_override("pressed",
		SymTheme.panel_style(SymTheme.BG_DEEP, color, 2, 6))
	row.pressed.connect(_on_option.bind(route, idx, opt))
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", 12)
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("margin_left", 10)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(inner)

	inner.add_child(_option_icon(opt, color))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(col)
	var name_l := SymTheme.title_label(_option_name(opt), 19, SymTheme.TEXT_LIGHT)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_l)
	var text_l := SymTheme.body_label(_option_text(opt), 13,
		SymTheme.TEXT_LIGHT.darkened(0.24))
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.custom_minimum_size = Vector2(CARD_W - 130.0, 0.0)
	text_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(text_l)
	return row


func _option_icon(opt: Dictionary, color: Color) -> Control:
	var id := String(opt.get("id", ""))
	match String(opt.get("type", "")):
		"part":
			return SymTheme.glow_icon(SymTheme.family_icon(_db.part(id).family), 56.0, color)
		"seal":
			if SymTheme.seal_is_art(id):
				var tr := TextureRect.new()
				tr.texture = SymTheme.seal_icon(id)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.custom_minimum_size = Vector2.ONE * 56.0
				tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				return tr
			return SymTheme.glow_icon(SymTheme.seal_icon(id), 56.0, SymTheme.seal_color(id))
		"card":
			return SymTheme.glow_icon(SymTheme.family_icon(_db.card(id).family), 56.0, color)
	return SymTheme.glow_icon(SymTheme.family_icon("ninguna"), 56.0, color)


func _option_name(opt: Dictionary) -> String:
	var id := String(opt.get("id", ""))
	match String(opt.get("type", "")):
		"part":
			return _db.part(id).name
		"seal":
			return Seals.name_of(id)
		"card":
			return _db.card(id).name + ("+" if opt.get("upgraded", false) else "")
	return "Plasma"


func _option_text(opt: Dictionary) -> String:
	var id := String(opt.get("id", ""))
	match String(opt.get("type", "")):
		"part":
			var current := 0
			for pi in _run.creature_parts:
				if pi.template_id == id:
					current += pi.level
			return "Injerto. Rasgo %d → %d." % [current, current + 1]
		"seal":
			return Seals.text_of(id) + "  ·  elegirás a qué carta se pega."
		"card":
			var t := _db.card(id)
			return (t.upgrade.get("text", t.text) if opt.get("upgraded", false) else t.text)
	return "Abre la cámara de amalgama con un plasma."


# --- Interacción --------------------------------------------------------------

func _on_hover(route: String, on: bool) -> void:
	if _busy:
		return
	for i in RunState.ROUTES.size():
		var col: Control = _routes[i]
		var mine: bool = RunState.ROUTES[i] == route
		var tw := TweenKit.scale_tween(col)
		tw.set_parallel(true)
		tw.tween_property(col, "scale", Vector2.ONE * (1.03 if (on and mine) else 1.0), 0.14)
		tw.tween_property(col, "modulate:a", 0.4 if (on and not mine) else 1.0, 0.16)


func _on_option(route: String, idx: int, opt: Dictionary) -> void:
	if _busy:
		return
	# Un sello no existe suelto: hay que decir a qué carta se pega.
	if String(opt.get("type", "")) == "seal":
		_open_seal_picker(route, idx, String(opt["id"]))
		return
	_commit(route, idx, -1)


func _commit(route: String, idx: int, target_uid: int) -> void:
	var r := _run.take_reward(route, idx, target_uid)
	if not r["ok"]:
		return
	_busy = true
	Sfx.play("milestone")
	Vfx.screen_flash(_fx, ROUTE_COLOR.get(route, SymTheme.ENERGY_YELLOW), 0.24, 0.3)
	# Las vías no elegidas se caen de la mesa.
	for i in RunState.ROUTES.size():
		if RunState.ROUTES[i] == route:
			continue
		var col: Control = _routes[i]
		var tw := TweenKit.move_tween(col)
		tw.set_parallel(true)
		tw.tween_property(col, "position:y", col.position.y + 90.0, 0.3)
		tw.tween_property(col, "modulate:a", 0.0, 0.26)
	await TweenKit.wait(self, 0.36)
	# La amalgama no cierra la pantalla: te MANDA a la cámara con el plasma dentro.
	if route == RunState.ROUTE_AMALGAM:
		fusion_requested.emit()
	else:
		reward_taken.emit()


## Selector de carta para el sello: el mazo entero en rejilla, y la carta ya
## marcada con ese sello no se puede volver a marcar.
func _open_seal_picker(route: String, idx: int, seal_id: String) -> void:
	_busy = true
	_picker = Control.new()
	_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picker.mouse_filter = Control.MOUSE_FILTER_STOP
	_picker.z_index = 200
	add_child(_picker)

	var veil := ColorRect.new()
	veil.color = Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.9)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.add_child(veil)

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 60)
	pad.add_theme_constant_override("margin_right", 60)
	pad.add_theme_constant_override("margin_top", 30)
	pad.add_theme_constant_override("margin_bottom", 30)
	_picker.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	pad.add_child(box)

	var title := SymTheme.title_label(
		"%s — ¿a qué carta?" % Seals.name_of(seal_id), 30, SymTheme.seal_color(seal_id))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := SymTheme.body_label(
		"%s  ·  el sello es para siempre: sobrevive a cualquier fusión." % Seals.text_of(seal_id),
		16, SymTheme.TEXT_LIGHT.darkened(0.2))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	for ci in _run.deck:
		var cv := CardView.new().setup(_db, ci)
		if ci.seals.has(seal_id):
			cv.set_playable(false)      # ya la lleva: marcarla otra vez no hace nada
		else:
			cv.card_clicked.connect(func(v: CardView): _close_picker(); _commit(route, idx, v.card.uid))
		grid.add_child(cv)


func _close_picker() -> void:
	if _picker != null and is_instance_valid(_picker):
		_picker.queue_free()
	_picker = null
	_busy = false


func _play_entrance() -> void:
	for i in _routes.size():
		var col: Control = _routes[i]
		var home := col.position
		col.position = home + Vector2(0.0, 50.0)
		col.modulate.a = 0.0
		var tw := TweenKit.scale_tween(col)
		tw.tween_interval(0.08 + float(i) * 0.08)
		tw.set_parallel(true)
		tw.tween_property(col, "position", home, 0.3)
		tw.tween_property(col, "modulate:a", 1.0, 0.24)
