class_name TargetArrow
extends Node2D
## Arco de apuntado, al estilo Slay the Spire: nace en la carta y termina en el
## cursor. Antes de esto el único indicio de que estabas apuntando era un borde
## amarillo de 4 px en la carta.
##
## La curva sale de muestrear 8 puntos y aplicar el easing 1-(1-t)^3 al eje
## vertical, que convierte la recta en arco [ref: StS clone Godot 4].

const HEAD_SIZE := 26.0

var origin: Vector2 = Vector2.ZERO

var _line: Line2D
var _head: Polygon2D
var _t: float = 0.0


func setup() -> TargetArrow:
	z_index = 300
	visible = false
	_line = Line2D.new()
	_line.width = TweenKit.ARC_WIDTH
	_line.width_curve = _width_curve()
	_line.default_color = SymTheme.VENOM_GREEN
	_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(_line)
	_head = Polygon2D.new()
	_head.polygon = PackedVector2Array([
		Vector2(0, -HEAD_SIZE), Vector2(HEAD_SIZE * 0.82, HEAD_SIZE * 0.6),
		Vector2(0, HEAD_SIZE * 0.25), Vector2(-HEAD_SIZE * 0.82, HEAD_SIZE * 0.6),
	])
	_head.color = SymTheme.VENOM_GREEN
	add_child(_head)
	return self


func show_from(p_origin: Vector2) -> void:
	origin = p_origin
	visible = true


func hide_arrow() -> void:
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	var target := get_global_mouse_position()
	var d := target - origin
	var pts := PackedVector2Array()
	for i in TweenKit.ARC_POINTS:
		var t := float(i) / float(TweenKit.ARC_POINTS - 1)
		pts.append(origin + Vector2(d.x * t, d.y * TweenKit.arc_ease(t)))
	pts.append(target)
	_line.points = pts
	# La punta apunta según el último tramo del arco y late despacio.
	var prev: Vector2 = pts[pts.size() - 2]
	_head.position = target
	_head.rotation = (target - prev).angle() + PI / 2.0
	var pulse := 1.0 + sin(_t * 8.0) * 0.12
	_head.scale = Vector2.ONE * pulse
	var glow := 0.85 + sin(_t * 6.0) * 0.15
	_line.default_color = SymTheme.VENOM_GREEN * glow
	_head.color = SymTheme.VENOM_GREEN * glow


func _width_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.25))   # fina donde nace
	c.add_point(Vector2(0.7, 0.85))
	c.add_point(Vector2(1.0, 1.0))    # gruesa en la punta
	return c
