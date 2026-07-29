class_name ScreenWipe
extends ColorRect
## LA TRANSICIÓN ENTRE PANTALLAS. Un barrido con forma que tapa, deja cambiar la
## pantalla por debajo y se retira. Es lo que separa un juego de un menú: sin esto
## las pantallas se sustituían de golpe, en un frame.
##
## El shader lo trajo el usuario (`assets/shaders/transition.gdshader`) y pide dos
## texturas que el zip NO traía: un GRADIENTE, que decide por dónde entra el
## barrido, y una FORMA, que le da el borde irregular. Las dos se generan aquí por
## código, así que no hay assets que se puedan perder.
##
## Uso: `await ScreenWipe.cover(padre)` tapa; luego cambias lo que haya debajo;
## luego `await wipe.reveal()` destapa y se borra solo.

const SHADER := "res://assets/shaders/transition.gdshader"
const COVER_TIME := 0.34
const REVEAL_TIME := 0.40


## Tapa la pantalla y devuelve el nodo, ya en el árbol, para poder destaparla.
static func cover(parent: Node, color: Color = SymTheme.BG_DEEP) -> ScreenWipe:
	var w := ScreenWipe.new()
	w.color = Color.WHITE          # el color de verdad lo pone el shader
	w.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.mouse_filter = Control.MOUSE_FILTER_STOP   # traga clics mientras cubre
	w.z_index = 900
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("node_resolution", Vector2(1920.0, 1080.0))
	mat.set_shader_parameter("gradient_texture", _gradient_texture())
	mat.set_shader_parameter("shape_texture", _shape_texture())
	mat.set_shader_parameter("shape_tiling", 7.0)
	mat.set_shader_parameter("shape_feathering", 0.5)
	mat.set_shader_parameter("shape_treshold", 1.0)
	mat.set_shader_parameter("width", 0.9)
	mat.set_shader_parameter("factor", 0.0)
	w.material = mat
	parent.add_child(w)
	await w._sweep(0.0, 1.0, COVER_TIME)
	return w


func reveal() -> void:
	# Al destapar el barrido sale por el otro lado: si volviera por donde vino,
	# la transición se leería como un error y no como un gesto.
	material.set_shader_parameter("gradient_texture", _gradient_texture(true))
	await _sweep(1.0, 0.0, REVEAL_TIME)
	queue_free()


func _sweep(from: float, to: float, secs: float) -> void:
	material.set_shader_parameter("factor", from)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		material.set_shader_parameter("factor", v), from, to, secs) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	await tw.finished


## POR DÓNDE entra el barrido: un gradiente lineal en diagonal. El shader compara
## cada píxel contra él, así que la forma del gradiente ES el recorrido.
static func _gradient_texture(invertido: bool = false) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color.BLACK)
	g.set_color(1, Color.WHITE)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 256
	t.fill_from = Vector2(1.0, 1.0) if invertido else Vector2(0.0, 0.0)
	t.fill_to = Vector2(0.0, 0.0) if invertido else Vector2(1.0, 1.0)
	return t


## EL BORDE del barrido: ruido, para que el frente avance roto y no como una
## regla. Es lo que hace que parezca carne o niebla y no una cortina de teatro.
static func _shape_texture() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.045
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = 128
	t.height = 128
	t.seamless = true
	return t
