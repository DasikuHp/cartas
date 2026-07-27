class_name HandSelectScreen
extends Control
## Selector de mano (boceto del 27 jul): pulsas jugar y DESPUÉS eliges con qué
## mano juegas. Carrusel horizontal — la mano seleccionada queda en el centro y
## en grande, las demás a los lados, pequeñas y apagadas; flechas en los
## extremos y una placa debajo con el nombre. Clic en una lateral la trae al
## centro; clic en la central la elige y arranca la run.

signal hand_chosen(character: String)

## El orden es el del carrusel. Cada entrada trae su arte de menú (la pareja
## OK + point del personaje, tinta sobre negro) — el fondo negro puro se queda:
## enmarcado en la tarjeta oscura ES el cuadro.
const CHARACTERS := [
	{"id": "leproso", "name": "EL LEPROSO", "art": "res://assets/hands/menu/menu_leproso.png"},
	{"id": "burgues", "name": "EL BURGUÉS", "art": "res://assets/hands/menu/menu_burgues.png"},
]
const CARD_SIZE := Vector2(420.0, 560.0)
const SPACING := 470.0             # distancia entre centros de tarjeta
const SIDE_SCALE := 0.55           # las no seleccionadas, a poco más de media
const SIDE_DIM := Color(0.52, 0.5, 0.47)
const SLIDE_TIME := 0.24
const HOVER_SCALE := 1.05

var _idx: int = 0
var _cards: Array = []             # Panel por personaje, en el orden de CHARACTERS
var _row: Control
var _plaque: Label
var _chosen := false               # ya se eligió: no aceptar más input


func setup() -> HandSelectScreen:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(SymTheme.backdrop("res://assets/ai/bg_nido.png", 0.4))

	var title := SymTheme.title_label("ELIGE TU MANO", 44, SymTheme.ENERGY_YELLOW)
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.position.y = 64.0
	add_child(title)

	# El carrusel vive en un punto: el centro de la pantalla, algo subido para
	# dejar sitio a la placa. Las tarjetas se colocan relativas a él.
	_row = Control.new()
	_row.set_anchors_preset(Control.PRESET_CENTER)
	_row.position.y -= 30.0
	add_child(_row)
	for i in CHARACTERS.size():
		_cards.append(_build_card(i))

	_plaque = SymTheme.title_label("", 34)
	var plaque_box := PanelContainer.new()
	plaque_box.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.SURFACE, SymTheme.CHITIN_AMBER, 2, 10))
	plaque_box.add_child(_plaque)
	plaque_box.set_anchors_preset(Control.PRESET_CENTER)
	plaque_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plaque_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	plaque_box.position.y = CARD_SIZE.y * 0.5 + 44.0
	add_child(plaque_box)

	_build_arrow("<", -1)
	_build_arrow(">", 1)
	_layout(true)
	return self


func _build_card(i: int) -> Panel:
	var card := Panel.new()
	card.size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	card.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.BG_DEEP, SymTheme.FLESH_VIOLET, 3, 12))
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var art := TextureRect.new()
	art.texture = load(CHARACTERS[i]["art"])
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.position = Vector2(12.0, 12.0)
	art.size = CARD_SIZE - Vector2(24.0, 24.0)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(art)
	card.gui_input.connect(_on_card_input.bind(i))
	card.mouse_entered.connect(_on_card_hover.bind(i, true))
	card.mouse_exited.connect(_on_card_hover.bind(i, false))
	_row.add_child(card)
	return card


func _build_arrow(glyph: String, dir: int) -> void:
	var btn := Button.new()
	btn.text = glyph
	btn.add_theme_font_size_override("font_size", 44)
	btn.custom_minimum_size = Vector2(72.0, 96.0)
	btn.set_anchors_preset(Control.PRESET_CENTER)
	btn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	btn.grow_vertical = Control.GROW_DIRECTION_BOTH
	btn.position = Vector2(dir * (SPACING + CARD_SIZE.x * 0.5 + 40.0), -30.0)
	btn.pressed.connect(func() -> void:
		if not _chosen:
			_select(posmod(_idx + dir, CHARACTERS.size())))
	add_child(btn)


# --- Selección ----------------------------------------------------------------

func _on_card_input(event: InputEvent, i: int) -> void:
	if _chosen or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not (mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT):
		return
	if i == _idx:
		_choose()
	else:
		_select(i)


func _on_card_hover(i: int, entered: bool) -> void:
	# El lift solo lo tiene la tarjeta del centro: es la única "pulsable" como
	# elección; las laterales ya responden trayéndose al centro.
	if _chosen or i != _idx:
		return
	var tw := TweenKit.scale_tween(_cards[i])
	var s := HOVER_SCALE if entered else 1.0
	tw.tween_property(_cards[i], "scale", Vector2(s, s), TweenKit.CARD_SCALE_TIME)


func _select(idx: int) -> void:
	if idx == _idx:
		return
	_idx = idx
	_layout(false)


## Coloca cada tarjeta según su distancia a la seleccionada: la del centro
## grande y viva, las demás desplazadas, pequeñas y apagadas.
func _layout(instant: bool) -> void:
	for j in _cards.size():
		var card: Panel = _cards[j]
		var target := Vector2((j - _idx) * SPACING, 0.0) - CARD_SIZE * 0.5
		var s := 1.0 if j == _idx else SIDE_SCALE
		var tint := Color.WHITE if j == _idx else SIDE_DIM
		card.z_index = 10 if j == _idx else 0
		if instant:
			card.position = target
			card.scale = Vector2(s, s)
			card.modulate = tint
		else:
			var tw := TweenKit.move_tween(card)
			tw.set_parallel(true)
			tw.tween_property(card, "position", target, SLIDE_TIME)
			tw.tween_property(card, "scale", Vector2(s, s), SLIDE_TIME)
			tw.tween_property(card, "modulate", tint, SLIDE_TIME)
	_plaque.text = CHARACTERS[_idx]["name"]


## Elegir: un golpe de escala en la tarjeta —el mismo lenguaje del resto del
## juego, el gesto se siente hecho— y se emite el personaje.
func _choose() -> void:
	_chosen = true
	var card: Panel = _cards[_idx]
	var tw := TweenKit.scale_tween(card)
	tw.tween_property(card, "scale", Vector2(1.14, 1.14), 0.12)
	tw.chain().tween_property(card, "scale", Vector2.ONE, 0.10)
	tw.finished.connect(func() -> void:
		hand_chosen.emit(String(CHARACTERS[_idx]["id"])))
