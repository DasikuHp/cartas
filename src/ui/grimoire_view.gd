class_name GrimoireView
extends Control
## EL GRIMORIO — el registro de lo que TÚ has forjado.
##
## La pestaña es el LIBRO (assets/ui/grimorio.png, arte del usuario) apoyado en
## el borde de la mesa. Al abrirlo ya no sale una lista de texto: sale el ÁRBOL
## de lo forjado a pantalla completa — las cartas REALES, en grande, agrupadas
## por el principal que mandó en cada fusión, con la rueda para acercarte y el
## arrastre para moverte. Solo las fusiones ya HECHAS: no es un catálogo de lo
## posible —eso mataría el descubrimiento—, es la prueba de lo encontrado.
##
## Y avisa. Cuando forjas algo que ya tenías, el libro se sacude y lo dice.

const TAB := Vector2(206.0, 62.0)
const BOOK_ICON := "res://assets/ui/grimorio.png"
const SCREEN := Vector2(1920.0, 1080.0)
## Composición del árbol: el principal a la izquierda de su grupo, una fila por
## descubrimiento (+ B ▸ resultado), grupos apilados.
const CARD_S := 0.72               # escala de las cartas del árbol
const ROW_H := 280.0
const GROUP_GAP := 56.0
const X_B := 330.0                 # columna de la carta absorbida
const X_ARROW := 640.0
const X_RESULT := 700.0
const ZOOM_MIN := 0.35
const ZOOM_MAX := 1.8

var _run: RunState
var _db: Db
var _tab: Panel
var _count_l: Label
var _overlay: Control = null
var _canvas: Control = null
var _notice: Label
var _notice_tween: Tween
var _press_pos: Vector2 = Vector2.ZERO
var _panning: bool = false


func setup(run: RunState, db: Db) -> GrimoireView:
	_run = run
	_db = db
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = TAB
	z_index = 210            # por encima de las cartas, por debajo de la mano-cursor
	_build_tab()
	refresh()
	return self


func _build_tab() -> void:
	# La pestaña: el libro asomando por el borde de la mesa.
	_tab = Panel.new()
	_tab.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.SURFACE.r, SymTheme.SURFACE.g, SymTheme.SURFACE.b, 0.94),
		SymTheme.CHITIN_AMBER, 2, 6))
	_tab.size = TAB
	_tab.pivot_offset = TAB / 2.0
	_tab.mouse_filter = Control.MOUSE_FILTER_STOP
	_tab.gui_input.connect(_on_tab_input)
	_tab.mouse_entered.connect(func(): Sfx.play("card_hover"))
	add_child(_tab)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab.add_child(row)
	# El libro sobresale del lomo: más alto que la pestaña, a propósito.
	var book := TextureRect.new()
	book.texture = load(BOOK_ICON) if ResourceLoader.exists(BOOK_ICON) else null
	book.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	book.custom_minimum_size = Vector2(44.0, 60.0)
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(book)
	var title := SymTheme.title_label("GRIMORIO", 19, SymTheme.TEXT_LIGHT)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	_count_l = SymTheme.title_label("0", 19, SymTheme.ENERGY_YELLOW)
	_count_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_count_l)

	# El aviso de repetición: sale del lomo hacia arriba y se apaga solo.
	_notice = SymTheme.title_label("", 18, SymTheme.DMG_RED.lightened(0.32))
	_notice.add_theme_constant_override("outline_size", 6)
	_notice.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_notice.size = Vector2(470.0, 30.0)
	_notice.position = Vector2(-264.0, -36.0)
	_notice.modulate.a = 0.0
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notice)


func refresh() -> void:
	if _run == null:
		return
	_count_l.text = str(_run.grimoire.keys().size())


# --- El libro abierto: el árbol -------------------------------------------------

func _open_overlay() -> void:
	if _overlay != null:
		return
	refresh()
	Sfx.play("ui_click")
	_overlay = Control.new()
	# La vista es global pero este nodo vive en la esquina: se compensa.
	_overlay.position = -position
	_overlay.size = SCREEN
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.gui_input.connect(_on_overlay_input)
	add_child(_overlay)
	var veil := ColorRect.new()
	veil.color = Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.93)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(veil)

	_canvas = Control.new()
	_canvas.position = Vector2(200.0, 150.0)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_canvas)
	_build_tree()

	# Cabecera fija (no hace zoom): el libro y las instrucciones.
	var head := HBoxContainer.new()
	head.position = Vector2(60.0, 34.0)
	head.add_theme_constant_override("separation", 18)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(head)
	var book := TextureRect.new()
	book.texture = load(BOOK_ICON) if ResourceLoader.exists(BOOK_ICON) else null
	book.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	book.custom_minimum_size = Vector2(64.0, 86.0)
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(book)
	var title := SymTheme.title_label("LO QUE HAS FORJADO", 34, SymTheme.CHITIN_AMBER)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(title)
	var hint := SymTheme.body_label(
		"rueda: acercar · arrastra: moverte · clic: cerrar", 15,
		SymTheme.TEXT_LIGHT.darkened(0.35))
	hint.position = Vector2(64.0, 124.0)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(hint)
	_overlay.modulate.a = 0.0
	var tw := _overlay.create_tween()
	tw.tween_property(_overlay, "modulate:a", 1.0, 0.16)


func _close_overlay() -> void:
	if _overlay == null:
		return
	Sfx.play("ui_click")
	var ov := _overlay
	_overlay = null
	_canvas = null
	var tw := ov.create_tween()
	tw.tween_property(ov, "modulate:a", 0.0, 0.12)
	tw.tween_callback(ov.queue_free)


## El árbol: un grupo por PRINCIPAL (la carta cuya identidad sobrevivió), y
## dentro, una fila por cada absorción descubierta: + B ▸ lo que nació.
func _build_tree() -> void:
	var groups := {}
	var order: Array = []
	var keys: Array = _run.grimoire.keys()
	keys.sort()
	for k in keys:
		var parts := String(k).split(">")
		if parts.size() != 2:
			continue
		if not groups.has(parts[0]):
			groups[parts[0]] = []
			order.append(parts[0])
		(groups[parts[0]] as Array).append({
			"b": parts[1], "data": _run.grimoire[k] as Dictionary})
	if order.is_empty():
		var empty := SymTheme.body_label(
			"Nada todavía. Echa dos cartas al altar y verás qué sale.", 22,
			SymTheme.TEXT_LIGHT.darkened(0.3))
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.add_child(empty)
		return
	var card_h := CardView.CARD_SIZE.y * CARD_S
	var y := 0.0
	for a_id in order:
		var rows: Array = groups[a_id]
		var group_h := maxf(ROW_H * float(rows.size()), card_h + 20.0)
		# El principal, centrado en la altura de su grupo.
		_tree_card(String(a_id), Vector2(0.0, y + (group_h - card_h) / 2.0))
		for i in rows.size():
			var row_y := y + ROW_H * float(i)
			var entry: Dictionary = rows[i]
			var plus := SymTheme.title_label("+", 44, SymTheme.TEXT_LIGHT.darkened(0.2))
			plus.position = Vector2(X_B - 62.0, row_y + card_h / 2.0 - 32.0)
			plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_canvas.add_child(plus)
			_tree_card(String(entry["b"]), Vector2(X_B, row_y))
			var arrow := SymTheme.title_label("▸", 44, SymTheme.CHITIN_AMBER)
			arrow.position = Vector2(X_ARROW - 26.0, row_y + card_h / 2.0 - 32.0)
			arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_canvas.add_child(arrow)
			_canvas.add_child(_result_plaque(entry["data"] as Dictionary,
				Vector2(X_RESULT, row_y + card_h / 2.0 - 55.0)))
		y += group_h + GROUP_GAP


## Una carta REAL del árbol: la plantilla dibujada con su marco y su arte.
func _tree_card(template_id: String, at: Vector2) -> void:
	var cv := CardView.new().setup(_db, CardInstance.create(template_id, 0))
	cv.selectable = false
	cv.scale = Vector2.ONE * CARD_S
	# La escala pivota en el centro: se compensa para colocar por la esquina.
	cv.position = at - CardView.CARD_SIZE * (1.0 - CARD_S) / 2.0
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(cv)


func _result_plaque(data: Dictionary, at: Vector2) -> Control:
	var kind := String(data.get("kind", ""))
	var color := SymTheme.FLESH_VIOLET.lightened(0.35) if kind == "amalgama" \
		else SymTheme.CHITIN_AMBER
	var plaque := Panel.new()
	plaque.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.SURFACE.r, SymTheme.SURFACE.g, SymTheme.SURFACE.b, 0.95),
		color, 2, 10))
	plaque.position = at
	plaque.size = Vector2(360.0, 110.0)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_l := SymTheme.title_label(String(data.get("name", "")), 24, color)
	name_l.position = Vector2(16.0, 12.0)
	name_l.size = Vector2(328.0, 34.0)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(name_l)
	var n := int(data.get("count", 1))
	var sub := SymTheme.body_label(
		("%s · forjada ×%d" % [kind, n]) if n > 1 else kind, 16,
		SymTheme.TEXT_LIGHT.darkened(0.3))
	sub.position = Vector2(16.0, 58.0)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(sub)
	return plaque


# --- Interacción ----------------------------------------------------------------

func _on_tab_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		toggle()


func toggle() -> void:
	if _overlay == null:
		_open_overlay()
	else:
		_close_overlay()


## Zoom con la rueda ANCLADO al ratón, paneo arrastrando, clic seco cierra.
func _on_overlay_input(event: InputEvent) -> void:
	if _canvas == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(1.12, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(1.0 / 1.12, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_panning = true
				_press_pos = mb.position
			else:
				_panning = false
				if _press_pos.distance_to(mb.position) < 6.0:
					_close_overlay()
	elif event is InputEventMouseMotion and _panning:
		_canvas.position += (event as InputEventMouseMotion).relative


func _zoom_at(factor: float, mouse: Vector2) -> void:
	var old: float = _canvas.scale.x
	var next := clampf(old * factor, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(next, old):
		return
	# El punto bajo el ratón se queda quieto: el zoom va hacia donde miras.
	_canvas.position = mouse - (mouse - _canvas.position) * (next / old)
	_canvas.scale = Vector2.ONE * next


## Una fusión acaba de entrar en el libro. `repeated` cuando ya la tenías: ahí es
## cuando el aviso importa.
func announce(born_name: String, repeated: int) -> void:
	refresh()
	var punch := TweenKit.scale_tween(_tab)
	punch.tween_property(_tab, "scale", Vector2.ONE * 1.14, 0.09)
	punch.tween_property(_tab, "scale", Vector2.ONE, 0.28)
	if repeated <= 1:
		_flash_notice("NUEVO EN EL GRIMORIO — %s" % born_name,
			SymTheme.ENERGY_YELLOW.lightened(0.2))
		Sfx.play("milestone")
	else:
		_flash_notice("YA LO HABÍAS FORJADO ×%d — %s" % [repeated, born_name],
			SymTheme.DMG_RED.lightened(0.32))


## Aviso previo, antes de confirmar: cuántas veces has hecho ya ESE par.
func warn_known(count: int) -> void:
	if count <= 0:
		return
	_flash_notice("ESTE PAR YA LO CONOCES ×%d" % count, SymTheme.DMG_RED.lightened(0.32))


func _flash_notice(text: String, color: Color) -> void:
	_notice.text = text
	_notice.add_theme_color_override("font_color", color)
	if _notice_tween != null and _notice_tween.is_valid():
		_notice_tween.kill()
	_notice.position.y = -30.0
	_notice_tween = TweenKit.move_tween(_notice)
	_notice_tween.set_parallel(true)
	_notice_tween.tween_property(_notice, "modulate:a", 1.0, 0.1)
	_notice_tween.tween_property(_notice, "position:y", -44.0, 0.3)
	_notice_tween.chain().tween_interval(2.0)
	_notice_tween.chain().tween_property(_notice, "modulate:a", 0.0, 0.5)
