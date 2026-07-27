class_name AltarView
extends Control
## EL ALTAR — donde el sacrificio deja de ser una función del motor y pasa a ser
## un gesto.
##
## `CombatEngine.sacrifice()` llevaba desde su commit sin poder invocarse jugando.
## Esto es su cuerpo: un cuenco de hueso con brasas plantado a la izquierda de la
## arena. Arrastras dos cartas dentro y arden. No es un botón "SACRIFICAR" pegado
## en una esquina — el altar TIENE HAMBRE, y se le nota antes de que sueltes:
## en cuanto arrastras algo que puede tragar, sube el rescoldo y respira más
## hondo. Ese tirón es toda la mecánica de enganche que hace falta aquí.
##
## Todo se dibuja en código, como `Vfx`: cero assets, cero créditos.

const SIZE := Vector2(320.0, 350.0)
const BOWL_CENTER := Vector2(160.0, 214.0)
const BOWL_RX := 124.0        # semieje del brocal
const BOWL_RY := 31.0         # aplastamiento del brocal (vista ligeramente cenital)
const BOWL_DEPTH := 92.0      # cuánto baja la panza del cuenco
const RIM_W := 5.0

## Dónde se queda cada ofrenda, en coordenadas locales del altar.
const SLOTS := [Vector2(96.0, 92.0), Vector2(224.0, 92.0)]
const SLOT_SCALE := 0.62
const SLOT_TILT := 0.17       # se ladean hacia el cuenco, como cayendo dentro

const GLOW_IDLE := 0.30
const GLOW_HUNGRY := 0.66
const BREATH_PERIOD := 2.2

## Motivos por los que el altar escupe la ofrenda. Los `reason` crudos de
## `CombatEngine.can_sacrifice()` no se le enseñan a nadie.
const REFUSAL := {
	"fuera_de_turno": "El altar solo arde en tu turno.",
	"sin_energia": "Hace falta 1 de energía para prenderlo.",
	"misma_instancia": "Dos cartas distintas.",
	"no_en_mano": "Esa carta ya no está en tu mano.",
	"hibrida_no_refusiona": "Lo ya amalgamado no vuelve al fuego.",
	"carta_spec": "Esa carta todavía no existe del todo.",
	"familias_incompatibles": "Esas dos carnes no prenden juntas.",
}

var hunger: float = 0.0       # 0 inerte, 1 hambriento. Lo tweenean set_hungry().

var _glow: TextureRect
var _embers: GPUParticles2D
var _inscription: Label
var _hint: Label
var _refusal: Label
var _cost: int = 1
var _fed: int = 0
var _hungry: bool = false
var _flicker: float = 0.0
var _breath: float = 0.0
var _refusal_tween: Tween


func setup(cost: int) -> AltarView:
	_cost = cost
	size = SIZE
	custom_minimum_size = SIZE
	pivot_offset = BOWL_CENTER
	# El altar no se clica: se le da de comer soltando cartas encima, y de eso se
	# entera la pantalla de combate al resolver el arrastre.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	return self


func _build() -> void:
	# Rescoldo dentro del cuenco. Textura de punto de Vfx (construida píxel a
	# píxel) y blend aditivo: es lumbre, no una mancha.
	_glow = TextureRect.new()
	_glow.texture = Vfx.dot_texture()
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	# Sube sobre la boca: es la luz que se DERRAMA hacia arriba, no un aro
	# alrededor del cuenco. Lo de dentro ya lo pinta `_fire_pool`.
	_glow.size = Vector2(340.0, 250.0)
	_glow.position = BOWL_CENTER - _glow.size / 2.0 - Vector2(0.0, 46.0)
	_glow.pivot_offset = _glow.size / 2.0
	_glow.modulate = Color(SymTheme.ENERGY_YELLOW.r, SymTheme.ENERGY_YELLOW.g,
		SymTheme.ENERGY_YELLOW.b, GLOW_IDLE)
	_glow.material = SymTheme.glow_material()
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glow)

	_embers = _build_embers()
	add_child(_embers)

	_inscription = SymTheme.title_label("SACRIFICIO", 21, SymTheme.TEXT_LIGHT.darkened(0.2))
	_inscription.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inscription.add_theme_constant_override("outline_size", 6)
	_inscription.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_inscription.size = Vector2(SIZE.x, 30.0)
	_inscription.position = Vector2(0.0, 338.0)
	_inscription.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_inscription)

	_hint = SymTheme.body_label("", 14, SymTheme.TEXT_LIGHT.darkened(0.42))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.size = Vector2(SIZE.x, 24.0)
	_hint.position = Vector2(0.0, 366.0)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)

	_refusal = SymTheme.title_label("", 17, SymTheme.DMG_RED.lightened(0.2))
	_refusal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_refusal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_refusal.add_theme_constant_override("outline_size", 6)
	_refusal.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_refusal.size = Vector2(SIZE.x, 54.0)
	_refusal.position = Vector2(0.0, 148.0)
	_refusal.modulate.a = 0.0
	_refusal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_refusal)

	set_fed(0)


func _build_embers() -> GPUParticles2D:
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(BOWL_RX * 0.65, 5.0, 1.0)
	mat.direction = Vector3(0, -1, 0)
	mat.spread = 22.0
	mat.initial_velocity_min = 30.0
	mat.initial_velocity_max = 96.0
	mat.gravity = Vector3(6, -40, 0)
	mat.damping_min = 12.0
	mat.damping_max = 40.0
	mat.scale_min = 0.12
	mat.scale_max = 0.4
	# Nacen blancas de calor y mueren en ámbar apagado.
	var g := Gradient.new()
	var hot := SymTheme.ENERGY_YELLOW.lightened(0.3)
	var cold := SymTheme.DMG_RED
	g.set_color(0, Color(hot.r, hot.g, hot.b, 0.0))
	g.add_point(0.2, Color(hot.r, hot.g, hot.b, 0.9))
	g.add_point(0.7, Color(cold.r, cold.g, cold.b, 0.5))
	g.set_color(1, Color(cold.r, cold.g, cold.b, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = g
	mat.color_ramp = ramp

	var p := GPUParticles2D.new()
	p.amount = 34
	p.lifetime = 1.7
	p.preprocess = 1.7        # ya hay brasas en el aire en el primer frame
	p.local_coords = false
	p.process_material = mat
	p.texture = Vfx.dot_texture()
	p.z_index = 4
	p.position = BOWL_CENTER
	# El visibility_rect por defecto es 200x200 alrededor del emisor y culearía
	# el nodo entero en cuanto una brasa se aleja.
	p.visibility_rect = Rect2(-400, -700, 800, 900)
	return p


# --- Dibujo del cuenco --------------------------------------------------------

func _draw() -> void:
	# Hueso frío, no madera: gris ceniza. El calor solo entra por el brocal.
	var bone := SymTheme.TEXT_LIGHT.darkened(0.66)
	var bone_lit := SymTheme.TEXT_LIGHT.darkened(0.62).lerp(SymTheme.ENERGY_YELLOW, hunger * 0.6)
	var foot_y := BOWL_CENTER.y + BOWL_DEPTH - 12.0

	# Sombra de contacto: sin esto el cuenco flota, igual que les pasaba a los
	# enemigos antes de tener sombra en dos capas.
	draw_colored_polygon(
		_arc_at(Vector2(BOWL_CENTER.x, foot_y + 34.0), BOWL_RX * 0.75, 13.0, 0.0, TAU, 28),
		Color(0, 0, 0, 0.45))

	# Pie.
	draw_colored_polygon(PackedVector2Array([
		Vector2(BOWL_CENTER.x - 28.0, foot_y),
		Vector2(BOWL_CENTER.x + 28.0, foot_y),
		Vector2(BOWL_CENTER.x + 54.0, foot_y + 34.0),
		Vector2(BOWL_CENTER.x - 54.0, foot_y + 34.0),
	]), bone.darkened(0.4))

	# Panza: la banda entre el borde CERCANO del brocal y una elipse mucho más
	# honda. Con el radio ondulado — un cuenco de hueso no sale de un torno.
	_band(BOWL_RY, BOWL_DEPTH, bone)
	# Fondo de la panza más oscuro: volumen sin gradiente ni shader.
	_band(BOWL_RY + 46.0, BOWL_DEPTH, bone.darkened(0.42))
	# Rebote cálido justo bajo el brocal: la lumbre de dentro lame la pared
	# cercana. Es lo que dice "hay fuego ahí" sin tener que ver el fuego.
	_band(BOWL_RY, BOWL_RY + 20.0, bone.lerp(SymTheme.ENERGY_YELLOW, 0.14 + hunger * 0.26))
	# Y contorno de tinta: el cuenco se recorta contra el fondo pintado.
	var edge := _arc_bone(BOWL_RX, BOWL_RY, 0.0, PI, 30)
	edge.append_array(_arc_bone(BOWL_RX, BOWL_DEPTH, PI, 0.0, 30))
	edge.append(edge[0])
	draw_polyline(edge, SymTheme.OUTLINE, 3.0)

	# Arañazos: el hueso está usado. Pocos y cortos — seis largos parecían una
	# empalizada, no un cuenco gastado.
	for i in 4:
		var t := 0.22 + float(i) * 0.19
		var x := BOWL_CENTER.x - BOWL_RX * 0.9 + BOWL_RX * 1.8 * t
		var top := BOWL_CENTER.y + BOWL_RY * 1.5
		var h := 11.0 + float((i * 11) % 14)
		draw_line(Vector2(x, top), Vector2(x - 3.0, top + h),
			Color(SymTheme.OUTLINE.r, SymTheme.OUTLINE.g, SymTheme.OUTLINE.b, 0.7), 1.5)

	# Boca: tinta. Es un agujero, no una tapa.
	draw_colored_polygon(_arc_bone(BOWL_RX, BOWL_RY, 0.0, TAU, 48), SymTheme.OUTLINE)

	# LUMBRE. Capas metidas DENTRO de la boca, hundidas hacia el fondo: el rescoldo
	# no puede derramarse fuera del cuenco, así que se dibuja aquí y no con una
	# textura redonda pegada encima. Es lo que convierte el cuenco en un altar.
	# Dos senos de periodo incomensurable: parpadeo de lumbre, no de LED.
	var flick := 1.0 + sin(_flicker * 5.3) * 0.07 + sin(_flicker * 11.7) * 0.04
	var heat := (0.42 + hunger * 0.58) * flick
	var coals := SymTheme.DMG_RED.darkened(0.32)
	var white_hot := Color(1.0, 0.93, 0.78)
	# Muchas capas finas: con seis se veían los anillos y parecía una diana.
	const LAYERS := 22
	for i in LAYERS:
		var t := float(i) / float(LAYERS - 1)    # 0 = borde de las brasas, 1 = núcleo
		_fire_pool(lerpf(0.82, 0.10, t), coals.lerp(white_hot, pow(t, 1.6)),
			lerpf(0.05, 0.22, t) * heat)

	# Brocal de hueso. Se enciende cuando el altar tiene hambre.
	var rim := _arc_bone(BOWL_RX, BOWL_RY, 0.0, TAU, 48)
	rim.append(rim[0])
	draw_polyline(rim, bone_lit, RIM_W)
	# Y un realce discreto en el borde CERCANO, que es el que recibe la luz.
	draw_polyline(_arc_bone(BOWL_RX, BOWL_RY, 0.55, PI - 0.55, 20),
		bone_lit.lightened(0.10), RIM_W * 0.34)


## Rellena la banda entre dos arcos de la MITAD CERCANA del cuenco, como tira de
## cuadriláteros.
##
## Hace falta porque `draw_colored_polygon` solo pinta polígonos CONVEXOS: la
## media luna entre el brocal y la panza no se dibujaba en absoluto — se comprobó
## pintándola de magenta y no salía nada, solo el contorno y el pie (que sí es
## convexo). Cada cuadrilátero de la tira sí lo es.
func _band(ry_top: float, ry_bottom: float, color: Color, steps: int = 28) -> void:
	var top := _arc_bone(BOWL_RX, ry_top, 0.0, PI, steps)
	var bottom := _arc_bone(BOWL_RX, ry_bottom, 0.0, PI, steps)
	for i in steps:
		draw_colored_polygon(PackedVector2Array([
			top[i], top[i + 1], bottom[i + 1], bottom[i]]), color)


## Charco de lumbre dentro de la boca, a escala `k` del brocal. Va hundido: el
## fuego está en el FONDO del cuenco, no flotando en el borde.
func _fire_pool(k: float, color: Color, alpha: float) -> void:
	draw_colored_polygon(
		_arc_at(BOWL_CENTER + Vector2(0.0, 7.0 * (1.0 - k)), BOWL_RX * k, BOWL_RY * k,
			0.0, TAU, 30),
		Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0)))


## Puntos de una elipse centrada en el brocal, de `from` a `to` radianes.
func _arc(rx: float, ry: float, from: float, to: float, steps: int) -> PackedVector2Array:
	return _arc_at(BOWL_CENTER, rx, ry, from, to, steps)


func _arc_at(c: Vector2, rx: float, ry: float, from: float, to: float,
		steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(from, to, float(i) / float(steps))
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Igual, pero con el radio ondulado. Dos senos de frecuencia impar, en función
## SOLO del ángulo: así el brocal, la panza y la boca ondulan idéntico y encajan.
func _arc_bone(rx: float, ry: float, from: float, to: float,
		steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(from, to, float(i) / float(steps))
		var k := 1.0 + 0.020 * sin(a * 5.0 + 0.7) + 0.012 * sin(a * 11.0 + 2.1)
		pts.append(BOWL_CENTER + Vector2(cos(a) * rx * k, sin(a) * ry * k))
	return pts


func _process(delta: float) -> void:
	# La lumbre parpadea siempre, así que el cuenco se repinta cada frame. Es UN
	# nodo con una decena de polígonos: más barato que montar un shader.
	_flicker += delta
	queue_redraw()
	# El cuenco respira, y respira MÁS cuando tiene hambre.
	_breath += delta
	var amp := 0.012 + hunger * 0.03
	var s := 1.0 + sin(_breath * TAU / BREATH_PERIOD) * amp
	_glow.scale = Vector2(s, s)


# --- Estado -------------------------------------------------------------------

## Puntos en coordenadas locales; la pantalla les suma la posición del altar.
func slot_center(i: int) -> Vector2:
	return SLOTS[clampi(i, 0, SLOTS.size() - 1)]


func slot_tilt(i: int) -> float:
	return SLOT_TILT if i == 0 else -SLOT_TILT


func bowl_center() -> Vector2:
	return BOWL_CENTER


## Se enciende en cuanto arrastras algo que puede tragar. Es el tirón.
func set_hungry(on: bool) -> void:
	if on == _hungry:
		return
	_hungry = on
	if on:
		Sfx.play("energy", 0.7, -8.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "hunger", 1.0 if on else 0.0, 0.22)
	tw.tween_property(_glow, "modulate:a", GLOW_HUNGRY if on else GLOW_IDLE, 0.22)
	_embers.speed_scale = 1.0
	var sp := create_tween()
	sp.tween_property(_embers, "speed_scale", 1.7 if on else 1.0, 0.3)


## Cuántas ofrendas hay ahora en el cuenco. Cambia lo que dice la inscripción,
## que es lo único que explica la mecánica al jugador.
func set_fed(n: int) -> void:
	_fed = n
	match n:
		0:
			_hint.text = "arrastra dos cartas · cuesta %d de energía" % _cost
		1:
			_hint.text = "una más"
		_:
			_hint.text = "arden"


## Escupe la ofrenda y DICE por qué. Un rechazo mudo es un bug a ojos del jugador.
func refuse(reason: String) -> void:
	_refusal.text = REFUSAL.get(reason, reason)
	Sfx.play("card_reject")
	if _refusal_tween != null and _refusal_tween.is_valid():
		_refusal_tween.kill()
	_refusal_tween = create_tween()
	_refusal_tween.tween_property(_refusal, "modulate:a", 1.0, 0.08)
	_refusal_tween.tween_interval(1.5)
	_refusal_tween.tween_property(_refusal, "modulate:a", 0.0, 0.4)
	# Sacudida seca del cuenco.
	var base := position
	var sh := create_tween()
	for i in 3:
		sh.tween_property(self, "position:x", base.x + 7.0, 0.04)
		sh.tween_property(self, "position:x", base.x - 7.0, 0.04)
	sh.tween_property(self, "position", base, 0.06)


## Llamarada: el altar se traga las dos y algo nace. El destello de pantalla y el
## shake los pone la pantalla de combate, que es quien tiene la capa de FX.
func flare() -> void:
	Vfx.ring(self, BOWL_CENTER, SymTheme.ENERGY_YELLOW, 260.0, 0.5)
	Vfx.splatter(self, BOWL_CENTER, SymTheme.DMG_RED, 0.8)
	_embers.restart()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_glow, "modulate:a", 1.0, 0.06)
	tw.tween_property(_glow, "scale", Vector2.ONE * 1.8, 0.12)
	tw.chain().set_parallel(true)
	tw.tween_property(_glow, "modulate:a", GLOW_IDLE, 0.6)
	tw.tween_property(_glow, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC)
