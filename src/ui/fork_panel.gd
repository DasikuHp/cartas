class_name ForkPanel
extends Control
## EL TENEDOR — el instante en que una fusión se bifurca y hay que elegir.
##
## Es la MISMA pregunta en los dos sitios donde aparece, así que es el mismo
## panel: en el altar de combate decides el sentido (A+B y B+A dan cartas
## distintas), y en la cámara de amalgama decides el brazo (ascenso limpio, o
## aberración contra vestigio). Aquí está lo que va a nacer, aquí está lo que te
## va a cobrar, elige.
##
## Regla dura: nada se acepta sin poder leerlo antes. Una maldición que no se
## entiende no es una decisión, es una trampa (invariante del plan). Por eso cada
## vía trae la CARTA REAL —con sus sellos heredados dibujados en el marco—, su
## texto de reglas generado del resultado, y la factura en rojo herida.
##
## Cada vía es `{title, flavour, card: CardInstance, note, warn, color}`.

signal chosen(index: int)
signal cancelled

const COL_W := 340.0
const COL_H := 630.0
const COL_SEP := 54.0
const ENTER_TIME := 0.28
const ENTER_STAGGER := 0.07
const ENTER_RISE := 44.0
const HOVER_SCALE := 1.045
const CARD_LIFT := 12.0
const DIM := 0.42            # a cuánto se apaga la vía que NO estás mirando

var _db: Db
var _title: String = ""
var _subtitle: String = ""
var _cancel_text: String = ""
var _paths: Array = []

var _veil: ColorRect
var _stack: Control          # todo lo que se coloca a mano cuelga de aquí
var _columns: Array = []     # Control por vía; es lo que escala y se apaga
var _cards: Array = []       # la CardView de cada vía, para el levantamiento
var _glows: Array = []       # el resplandor de color detrás de cada carta
var _seps: Array = []        # las "O" entre vías
var _title_l: Label
var _rule: ColorRect
var _subtitle_l: Label
var _cancel_btn: Button
var _locked: bool = false    # ya se eligió: no aceptar más clics


func setup(db: Db, p_title: String, p_subtitle: String, paths: Array,
		cancel_text: String = "RETIRAR LA OFRENDA") -> ForkPanel:
	_db = db
	_title = p_title
	_subtitle = p_subtitle
	_paths = paths
	_cancel_text = cancel_text
	# Traga el input: mientras el tenedor está abierto no se juega nada detrás.
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Por encima de las cartas (z 100), por debajo de la mano-cursor (z 250).
	z_index = 200
	_build()
	return self


func _build() -> void:
	_veil = ColorRect.new()
	_veil.color = Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.0)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)

	# Viñeta encima del velo: la elección pasa en un cerco de luz, no en una
	# pantalla plana de menú.
	var vig := TextureRect.new()
	vig.texture = SymTheme.vignette_texture()
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)

	_stack = Control.new()
	_stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stack)

	_title_l = SymTheme.title_label(_title, 42, SymTheme.ENERGY_YELLOW)
	_title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_l.add_theme_constant_override("outline_size", 8)
	_title_l.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(_title_l)

	# Un filo ámbar que se abre bajo el título: la escena "corta" al entrar.
	_rule = ColorRect.new()
	_rule.color = SymTheme.ENERGY_YELLOW
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(_rule)

	_subtitle_l = SymTheme.body_label(_subtitle, 17, SymTheme.TEXT_LIGHT.darkened(0.18))
	_subtitle_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(_subtitle_l)

	for i in _paths.size():
		_columns.append(_build_column(_paths[i] as Dictionary, i))
		if i > 0:
			_seps.append(_build_separator())

	_cancel_btn = Button.new()
	_cancel_btn.text = _cancel_text
	_cancel_btn.pressed.connect(_on_cancel)
	_stack.add_child(_cancel_btn)


func _build_column(path: Dictionary, index: int) -> Control:
	var color: Color = path.get("color", SymTheme.ENERGY_YELLOW)
	var col := Control.new()
	col.size = Vector2(COL_W, COL_H)
	col.custom_minimum_size = col.size
	col.pivot_offset = col.size / 2.0
	col.mouse_filter = Control.MOUSE_FILTER_STOP
	col.mouse_entered.connect(_on_hover.bind(index, true))
	col.mouse_exited.connect(_on_hover.bind(index, false))
	col.gui_input.connect(_on_column_input.bind(index))
	_stack.add_child(col)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 8)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(box)

	var head := SymTheme.title_label(String(path.get("title", "")), 27, color)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_constant_override("outline_size", 6)
	head.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)

	var flav := SymTheme.body_label(String(path.get("flavour", "")), 14,
		SymTheme.TEXT_LIGHT.darkened(0.34))
	flav.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flav.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flav.custom_minimum_size = Vector2(COL_W, 42.0)
	flav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(flav)

	# La carta que va a nacer, a tamaño real. Enseña sola sus sellos heredados.
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(COL_W, CardView.CARD_SIZE.y + 8.0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(holder)

	var glow := TextureRect.new()
	glow.texture = Vfx.dot_texture()
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.size = Vector2.ONE * 430.0
	glow.position = Vector2((COL_W - glow.size.x) / 2.0,
		(CardView.CARD_SIZE.y - glow.size.y) / 2.0)
	glow.modulate = Color(color.r, color.g, color.b, 0.0)
	glow.material = SymTheme.glow_material()
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(glow)
	_glows.append(glow)

	var cv := CardView.new().setup(_db, path.get("card") as CardInstance)
	cv.position = Vector2((COL_W - CardView.CARD_SIZE.x) / 2.0, 0.0)
	# Aquí la carta es un escaparate: el hover lo lleva la columna entera.
	cv.selectable = false
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(cv)
	_cards.append(cv)

	var note := SymTheme.body_label(String(path.get("note", "")), 15)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(COL_W, 0.0)
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(note)

	var warn_text := String(path.get("warn", ""))
	if warn_text != "":
		var warn := SymTheme.title_label(warn_text, 18, SymTheme.DMG_RED.lightened(0.34))
		warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.custom_minimum_size = Vector2(COL_W, 0.0)
		warn.add_theme_constant_override("outline_size", 5)
		warn.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
		warn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(warn)
	return col


## La "O" va en la fuente de cuerpo: en gótica se confunde con un cero.
func _build_separator() -> Label:
	var l := SymTheme.body_label("O", 34, SymTheme.TEXT_LIGHT.darkened(0.45))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(l)
	return l


func _ready() -> void:
	_place()
	_play_entrance()


## Colocación a mano: las columnas NO pueden vivir en un contenedor porque la
## entrada y el hover mueven su `position`, y un contenedor se la reescribiría en
## el siguiente layout.
func _place() -> void:
	var vp := get_viewport_rect().size
	var n := _columns.size()
	var total := COL_W * float(n) + COL_SEP * float(maxi(0, n - 1))
	var left := (vp.x - total) / 2.0
	var top := vp.y * 0.5 - COL_H / 2.0 + 34.0

	for i in n:
		var col: Control = _columns[i]
		col.position = Vector2(left + float(i) * (COL_W + COL_SEP), top)
	for i in _seps.size():
		var sep: Label = _seps[i]
		sep.size = Vector2(COL_SEP, 60.0)
		sep.position = Vector2(
			left + float(i + 1) * (COL_W + COL_SEP) - COL_SEP,
			top + COL_H * 0.34)

	_title_l.size = Vector2(vp.x, 58.0)
	_title_l.position = Vector2(0.0, top - 126.0)
	_rule.size = Vector2(0.0, 2.0)
	_rule.position = Vector2(vp.x / 2.0, top - 66.0)
	_subtitle_l.size = Vector2(minf(920.0, vp.x - 80.0), 48.0)
	_subtitle_l.position = Vector2((vp.x - _subtitle_l.size.x) / 2.0, top - 56.0)
	_cancel_btn.size = Vector2(300.0, 56.0)
	_cancel_btn.position = Vector2((vp.x - 300.0) / 2.0, top + COL_H + 26.0)


func _play_entrance() -> void:
	var veil_tw := create_tween()
	veil_tw.tween_property(_veil, "color:a", 0.86, 0.18)

	var vp := get_viewport_rect().size
	var rule_w := minf(560.0, vp.x - 120.0)
	var rule_tw := TweenKit.move_tween(_rule)
	rule_tw.set_parallel(true)
	rule_tw.tween_property(_rule, "size:x", rule_w, 0.34)
	rule_tw.tween_property(_rule, "position:x", (vp.x - rule_w) / 2.0, 0.34)

	for node in [_title_l, _subtitle_l, _cancel_btn]:
		(node as Control).modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(node, "modulate:a", 1.0, 0.24)

	for i in _columns.size():
		var col: Control = _columns[i]
		var home := col.position
		col.position = home + Vector2(0.0, ENTER_RISE)
		col.modulate.a = 0.0
		col.scale = Vector2.ONE * 0.95
		var tw := TweenKit.scale_tween(col)
		tw.tween_interval(0.10 + float(i) * ENTER_STAGGER)
		tw.set_parallel(true)
		tw.tween_property(col, "position", home, ENTER_TIME)
		tw.tween_property(col, "modulate:a", 1.0, ENTER_TIME * 0.7)
		tw.tween_property(col, "scale", Vector2.ONE, ENTER_TIME)
	Sfx.play("symbiosis", 0.82)


# --- Interacción --------------------------------------------------------------

func _on_hover(index: int, on: bool) -> void:
	if _locked:
		return
	Sfx.play("card_hover")
	for i in _columns.size():
		var col: Control = _columns[i]
		var mine := i == index
		var tw := TweenKit.scale_tween(col)
		tw.set_parallel(true)
		tw.tween_property(col, "scale",
			Vector2.ONE * (HOVER_SCALE if (on and mine) else 1.0), 0.14)
		# La vía que no miras se APAGA: elegir tiene que costar algo mirarlo.
		tw.tween_property(col, "modulate:a", DIM if (on and not mine) else 1.0, 0.16)
		var glow: TextureRect = _glows[i]
		tw.tween_property(glow, "modulate:a", 0.42 if (on and mine) else 0.0, 0.18)
		var cv: CardView = _cards[i]
		tw.tween_property(cv, "position:y", -CARD_LIFT if (on and mine) else 0.0, 0.16)


func _on_column_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		_choose(index)


func _choose(index: int) -> void:
	if _locked:
		return
	_locked = true
	Sfx.play("milestone")
	Vfx.screen_flash(self, Color.WHITE, 0.24, 0.3)
	for i in _columns.size():
		var col: Control = _columns[i]
		var tw := TweenKit.scale_tween(col)
		tw.set_parallel(true)
		if i == index:
			tw.tween_property(col, "scale", Vector2.ONE * 1.12, 0.16)
			tw.tween_property(col, "modulate:a", 1.0, 0.10)
		else:
			tw.tween_property(col, "position:y", col.position.y + 70.0, 0.26)
			tw.tween_property(col, "modulate:a", 0.0, 0.22)
	await TweenKit.wait(self, 0.34)
	chosen.emit(index)


func _on_cancel() -> void:
	if _locked:
		return
	_locked = true
	Sfx.play("card_reject")
	cancelled.emit()


func _input(event: InputEvent) -> void:
	# Salirse siempre es legal: el tenedor no secuestra la partida.
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_on_cancel()
		get_viewport().set_input_as_handled()
