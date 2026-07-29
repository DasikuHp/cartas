class_name HealthBar
extends Control
## Barra de vida con franja de "daño reciente": el relleno baja enseguida y una
## franja clara lo alcanza 300 ms después, para que se lea cuánto acabas de
## perder. Antes esto era el texto plano "HP 61/61".

const BAR_H := 26.0
const FILL_DELAY := 0.3
const FILL_TIME := 0.18
const GHOST_TIME := 0.35

const INSET := 4.0

var _frame: Panel
var _bg: ColorRect
var _ghost: ColorRect
var _fill: ColorRect
var _label: Label
var _block_box: PanelContainer
var _block_label: Label

var _hp: int = 0
var _max_hp: int = 1
var _ghost_ratio: float = 1.0
var _ghost_tween: Tween
## Con color fijo la barra deja de hacer de semáforo: es lo que quieres para el
## ENEMIGO, cuya vida siempre es roja —bajarla es la buena noticia— mientras que
## la tuya avisa cambiando de color. `null` = semáforo de siempre.
var _fixed_color = null


func setup(width: float, fixed_color = null) -> HealthBar:
	_fixed_color = fixed_color
	custom_minimum_size = Vector2(width, BAR_H)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Marco de verdad en vez de un rectángulo plano: fondo hundido + borde.
	_frame = Panel.new()
	_frame.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.BG_DEEP, SymTheme.OUTLINE, 3, 7))
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_bg = _rect(SymTheme.SURFACE.darkened(0.4))
	# La franja de daño reciente tiene que CONTRASTAR con el relleno. Sobre verde
	# se lee en rojo; sobre una barra roja hay que irse a hueso o desaparece.
	_ghost = _rect(SymTheme.TEXT_LIGHT if _fixed_color != null
		else SymTheme.DMG_RED.lightened(0.35))
	_fill = _rect(_fixed_color if _fixed_color != null else SymTheme.BILE_GREEN.lightened(0.18))
	_label = SymTheme.title_label("", 15, SymTheme.TEXT_LIGHT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_constant_override("outline_size", 5)
	_label.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	# Escudo de bloqueo: sólo aparece cuando hay bloqueo (antes era texto suelto).
	_block_box = PanelContainer.new()
	_block_box.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.BLOCK_BLUE, SymTheme.OUTLINE, 2, 14))
	_block_box.visible = false
	_block_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_block_label = SymTheme.title_label("0", 16, SymTheme.BG_DEEP)
	_block_box.add_child(_block_label)
	add_child(_block_box)
	return self


func _rect(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _bg != null:
		_layout()


## `animated` a false en el primer pintado, para no ver la barra llenarse sola.
func set_values(hp: int, max_hp: int, block: int, animated: bool = true) -> void:
	var was := _hp
	_hp = hp
	_max_hp = maxi(max_hp, 1)
	_label.text = "%d / %d" % [_hp, _max_hp]
	_block_box.visible = block > 0
	_block_label.text = str(block)
	var ratio := clampf(float(_hp) / float(_max_hp), 0.0, 1.0)
	# El color avisa antes que el número: verde → ámbar → rojo. Con color fijo
	# (enemigos) sólo se oscurece al bajar: sigue siendo la misma barra roja.
	if _fixed_color != null:
		_fill.color = (_fixed_color as Color).darkened((1.0 - ratio) * 0.3)
	else:
		_fill.color = SymTheme.BILE_GREEN.lightened(0.18) if ratio > 0.5 \
			else (SymTheme.CHITIN_AMBER.lightened(0.1) if ratio > 0.25 else SymTheme.DMG_RED)
	if not animated:
		_ghost_ratio = ratio
		_layout()
		return
	if hp < was:
		_tween_fill(ratio)
	else:
		# Curarse: la franja sube con el relleno, sin retardo.
		_ghost_ratio = ratio
		_tween_fill(ratio, false)


func _tween_fill(ratio: float, delayed_ghost: bool = true) -> void:
	var w := size.x - INSET * 2.0
	var tw := create_tween()
	tw.tween_property(_fill, "size:x", w * ratio, FILL_TIME) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if not delayed_ghost:
		_ghost.size.x = w * ratio
		return
	if _ghost_tween != null and _ghost_tween.is_valid():
		_ghost_tween.kill()
	_ghost_tween = create_tween()
	_ghost_tween.tween_interval(FILL_DELAY)
	_ghost_tween.tween_property(_ghost, "size:x", w * ratio, GHOST_TIME) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	_ghost_tween.tween_callback(func(): _ghost_ratio = ratio)


func _layout() -> void:
	var h := size.y
	var inner := Vector2(size.x - INSET * 2.0, h - INSET * 2.0)
	var origin := Vector2(INSET, INSET)
	_frame.position = Vector2.ZERO
	_frame.size = size
	_bg.position = origin
	_bg.size = inner
	var ratio := clampf(float(_hp) / float(_max_hp), 0.0, 1.0)
	_ghost.position = origin
	_ghost.size = Vector2(inner.x * maxf(_ghost_ratio, ratio), inner.y)
	_fill.position = origin
	_fill.size = Vector2(inner.x * ratio, inner.y)
	_block_box.position = Vector2(-16.0, (h - 36.0) / 2.0)
