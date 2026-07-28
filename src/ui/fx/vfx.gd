class_name Vfx
extends RefCounted
## Efectos de partículas procedurales. Todo se construye en código con texturas
## de gradiente generadas al vuelo: cero assets, cero créditos, y se tinta con
## la paleta de SymTheme para que nada se salga del lenguaje bioluminiscente.
##
## Antes el proyecto no tenía ni un GPUParticles2D. Un golpe era un número
## apareciendo; ahora es carne saltando.

# Texturas compartidas: se generan una vez y las reutiliza todo el juego.
static var _dot: ImageTexture = null
static var _ring: ImageTexture = null
static var _shard: ImageTexture = null
static var _spike: ImageTexture = null


## Esquirla: rombo afilado. El daño se lee GEOMÉTRICO y puntiagudo, no orgánico
## — un punto redondo blando no comunica corte, comunica polvo.
static func shard_texture() -> ImageTexture:
	if _shard == null:
		var s := 64
		var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
		var c := (float(s) - 1.0) / 2.0
		for y in s:
			for x in s:
				# Distancia de rombo (norma L1): bordes rectos y punta afilada.
				var dx := absf(float(x) - c) / c
				var dy := absf(float(y) - c) / c
				var d := dx * 0.42 + dy   # estirado en vertical = esquirla
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, pow(a, 0.7)))
		_shard = ImageTexture.create_from_image(img)
	return _shard


## Onda de PÚAS: el radio del anillo varía con el ángulo, así que en vez de un
## círculo sale una estrella irregular que se expande.
static func spike_ring_texture() -> ImageTexture:
	if _spike == null:
		var s := 256
		var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
		var c := (float(s) - 1.0) / 2.0
		for y in s:
			for x in s:
				var v := Vector2(float(x) - c, float(y) - c)
				var d := v.length() / c
				var th := v.angle()
				# 7 púas: impar, para que no se lea simétrico ni ordenado.
				var r := 0.80 + 0.14 * cos(th * 7.0) + 0.05 * cos(th * 3.0 + 1.1)
				var k := (d - r) / 0.085
				var a := exp(-k * k) if d <= 1.05 else 0.0
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_spike = ImageTexture.create_from_image(img)
	return _spike


## Punto blando: la partícula genérica (chispas, esporas, gotas).
##
## Se construye píxel a píxel en vez de con GradientTexture2D+FILL_RADIAL:
## aquel no daba la caída de alfa esperada y las partículas salían como
## CUADRADOS opacos. Un bucle explícito no tiene sorpresas de API.
static func dot_texture() -> ImageTexture:
	if _dot == null:
		_dot = _make(64, func(d: float) -> float:
			return pow(clampf(1.0 - d, 0.0, 1.0), 2.2))
	return _dot


## Anillo: onda expansiva. Banda gaussiana centrada cerca del borde.
static func ring_texture() -> ImageTexture:
	if _ring == null:
		_ring = _make(256, func(d: float) -> float:
			if d > 1.0:
				return 0.0
			var x := (d - 0.84) / 0.11
			return exp(-x * x))
	return _ring


## Genera una textura RGBA cuadrada de lado `size`. `falloff` recibe la
## distancia normalizada al centro (0 = centro, 1 = borde del círculo inscrito)
## y devuelve el alfa. El color va blanco: lo tinta el color_ramp/modulate.
static func _make(size: int, falloff: Callable) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (float(size) - 1.0) / 2.0
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := clampf(float(falloff.call(d)), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func _ramp(from: Color, to: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## Emisor de un solo disparo que se libera solo al terminar.
static func _burst(parent: Node, pos: Vector2, amount: int, lifetime: float,
		mat: ParticleProcessMaterial, tex: Texture2D, z: int = 150) -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false      # las partículas no siguen al emisor: quedan en el mundo
	p.process_material = mat
	p.texture = tex
	p.z_index = z
	# El visibility_rect por defecto es 200x200 alrededor del emisor: con
	# velocidades de 600 px/s las partículas se salen y Godot culea el nodo
	# entero, así que no se veía NADA. Hay que declararlo a mano.
	p.visibility_rect = Rect2(-1200, -1200, 2400, 2400)
	# `emitting` nace en true, así que asignarle true otra vez no rearranca el
	# ciclo one_shot. Se apaga antes de entrar al árbol y se rearranca dentro.
	p.emitting = false
	parent.add_child(p)
	p.restart()
	p.emitting = true
	# Margen sobre el lifetime para que no se corte la última partícula.
	p.get_tree().create_timer(lifetime + 0.6, true, false, true).timeout.connect(p.queue_free)
	return p


# --- Efectos ------------------------------------------------------------------

## Impacto: chispas radiales + onda. `power` 0..1 escala todo.
static func impact(parent: Node, pos: Vector2, color: Color, power: float = 0.5) -> void:
	var pw := clampf(power, 0.15, 1.0)
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 14.0
	mat.direction = Vector3(0, -1, 0)
	mat.spread = 180.0
	mat.initial_velocity_min = 160.0 * pw
	mat.initial_velocity_max = 620.0 * pw
	mat.gravity = Vector3(0, 900, 0)
	mat.damping_min = 120.0
	mat.damping_max = 320.0
	mat.scale_min = 0.3 * pw
	mat.scale_max = 1.15 * pw
	# Esquirlas giradas al azar: metralla, no polvo. Sin rotación se leerían
	# todas iguales y el conjunto vuelve a parecer orgánico.
	mat.angle_min = -180.0
	mat.angle_max = 180.0
	mat.angular_velocity_min = -420.0
	mat.angular_velocity_max = 420.0
	mat.color_ramp = _ramp(color.lightened(0.55), Color(color.r, color.g, color.b, 0.0))
	_burst(parent, pos, int(22 + 46 * pw), 0.55, mat, shard_texture())
	ring(parent, pos, color, 70.0 + 210.0 * pw, 0.32)


## Salpicadura orgánica: gotas gordas que caen y se quedan un instante.
static func splatter(parent: Node, pos: Vector2, color: Color, power: float = 0.5) -> void:
	var pw := clampf(power, 0.15, 1.0)
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 10.0
	mat.direction = Vector3(0, -1, 0)
	mat.spread = 65.0
	mat.initial_velocity_min = 220.0 * pw
	mat.initial_velocity_max = 520.0 * pw
	mat.gravity = Vector3(0, 1700, 0)
	mat.scale_min = 0.4 * pw
	mat.scale_max = 1.5 * pw
	mat.angular_velocity_min = -220.0
	mat.angular_velocity_max = 220.0
	mat.color_ramp = _ramp(color.darkened(0.15), Color(color.r, color.g, color.b, 0.0))
	_burst(parent, pos, int(10 + 20 * pw), 0.9, mat, shard_texture(), 140)


## Onda expansiva: un anillo que crece y se desvanece.
static func ring(parent: Node, pos: Vector2, color: Color, radius: float, time: float = 0.35) -> void:
	var r := TextureRect.new()
	r.texture = spike_ring_texture()
	# Gira un poco cada vez: dos ondas seguidas no se superponen idénticas.
	r.pivot_offset = Vector2(radius, radius)
	r.rotation = randf_range(-PI, PI)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size = Vector2(radius, radius) * 2.0
	r.pivot_offset = r.size / 2.0
	r.position = pos - r.size / 2.0
	r.modulate = Color(color.r, color.g, color.b, 0.9)
	r.scale = Vector2.ONE * 0.25
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.z_index = 145
	parent.add_child(r)
	var tw := r.create_tween()
	tw.set_parallel(true)
	tw.tween_property(r, "scale", Vector2.ONE, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(r, "modulate:a", 0.0, time)
	tw.chain().tween_callback(r.queue_free)


## Muerte: nube gorda que sube y se disuelve, más goteo hacia abajo.
static func death_cloud(parent: Node, pos: Vector2, color: Color) -> void:
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 90.0
	mat.direction = Vector3(0, -1, 0)
	mat.spread = 40.0
	mat.initial_velocity_min = 40.0
	mat.initial_velocity_max = 160.0
	mat.gravity = Vector3(0, -110, 0)
	mat.damping_min = 40.0
	mat.damping_max = 90.0
	mat.scale_min = 1.6
	mat.scale_max = 4.2
	mat.color_ramp = _ramp(color.lightened(0.2), Color(color.r, color.g, color.b, 0.0))
	_burst(parent, pos, 46, 1.5, mat, dot_texture(), 130)
	splatter(parent, pos, color, 1.0)
	ring(parent, pos, color, 320.0, 0.6)


## Esporas de ambiente: motas que flotan siempre. Es lo que hace que la arena
## parezca un sitio vivo y no un collage de PNGs quietos. Emisor persistente.
## `tint`: color base de las motas — por defecto el verde pútrido del pantano;
## el mago ambienta en violeta arcano (lo pasa quien monta la pantalla).
static func ambient_spores(parent: Node, area: Vector2, z: int = 90,
		tint: Color = Color.TRANSPARENT) -> GPUParticles2D:
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(area.x / 2.0, area.y / 2.0, 1.0)
	mat.direction = Vector3(0.2, -1, 0)
	mat.spread = 28.0
	mat.initial_velocity_min = 6.0
	mat.initial_velocity_max = 26.0
	mat.gravity = Vector3(4, -9, 0)
	# Diminutas y tenues: son atmósfera, no confeti. Con escala 0.42 parecían
	# escombros flotando por delante de los actores.
	mat.scale_min = 0.05
	mat.scale_max = 0.16
	# Aparecen y se van suavemente: sin rampa de alfa parpadean al nacer.
	var g := Gradient.new()
	var v := SymTheme.PUDRE_GREEN if tint == Color.TRANSPARENT else tint
	var b := SymTheme.BILE_GREEN if tint == Color.TRANSPARENT else tint.lightened(0.35)
	g.set_color(0, Color(v.r, v.g, v.b, 0.0))
	g.add_point(0.28, Color(v.r, v.g, v.b, 0.34))
	g.add_point(0.72, Color(b.r, b.g, b.b, 0.26))
	g.set_color(1, Color(b.r, b.g, b.b, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = g
	mat.color_ramp = ramp

	var p := GPUParticles2D.new()
	p.amount = 46
	p.lifetime = 11.0
	p.preprocess = 11.0       # ya hay esporas en el aire en el primer frame
	p.local_coords = false
	p.process_material = mat
	p.texture = dot_texture()
	p.z_index = z
	p.position = area / 2.0
	p.visibility_rect = Rect2(-area.x, -area.y, area.x * 3.0, area.y * 3.0)
	parent.add_child(p)
	return p


## Destello de pantalla completa. Para golpes gordos y para los hitos.
static func screen_flash(parent: Control, color: Color, intensity: float = 0.35,
		time: float = 0.22) -> void:
	var r := ColorRect.new()
	r.color = Color(color.r, color.g, color.b, clampf(intensity, 0.0, 1.0))
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.z_index = 400
	parent.add_child(r)
	var tw := r.create_tween()
	tw.tween_property(r, "color:a", 0.0, time).set_ease(Tween.EASE_OUT)
	tw.tween_callback(r.queue_free)


## Velo de sangre: la pantalla se llena por los bordes cuando TE golpean a ti.
## Es la señal más barata y más clara de "esto me ha pasado a mí" — el número
## flotante encima del enemigo no distingue quién recibe.
static func blood_veil(parent: Control, intensity: float = 0.6) -> void:
	var r := TextureRect.new()
	r.texture = SymTheme.vignette_texture()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.z_index = 380
	var c := SymTheme.DMG_RED.darkened(0.25)
	r.modulate = Color(c.r, c.g, c.b, 0.0)
	parent.add_child(r)
	var a := clampf(intensity, 0.0, 1.0)
	var tw := r.create_tween()
	tw.tween_property(r, "modulate:a", a, 0.06)
	tw.tween_property(r, "modulate:a", a * 0.45, 0.12)
	tw.tween_property(r, "modulate:a", 0.0, 0.55).set_ease(Tween.EASE_IN)
	tw.tween_callback(r.queue_free)


## Rebote: la escena entera encoge y vuelve. Se aplica al pivote de la arena,
## no a la cámara, porque esta UI no tiene Camera2D.
static func punch(node: Control, amount: float = 0.05) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.pivot_offset = node.size / 2.0
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector2.ONE * (1.0 + amount), 0.05) \
		.set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE, 0.28) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)


## Estela detrás de una carta que vuela.
static func trail(parent: Node, pos: Vector2, color: Color) -> void:
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 26.0
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 40.0
	mat.initial_velocity_min = 20.0
	mat.initial_velocity_max = 90.0
	mat.gravity = Vector3(0, 140, 0)
	mat.scale_min = 0.2
	mat.scale_max = 0.7
	mat.color_ramp = _ramp(color, Color(color.r, color.g, color.b, 0.0))
	_burst(parent, pos, 16, 0.5, mat, dot_texture(), 120)


## Hito cruzado (umbral de rasgo, simbiosis en cadena): el momento grande.
static func milestone(parent: Control, pos: Vector2, color: Color) -> void:
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 8.0
	mat.direction = Vector3(0, -1, 0)
	mat.spread = 180.0
	mat.initial_velocity_min = 300.0
	mat.initial_velocity_max = 1000.0
	mat.gravity = Vector3(0, 620, 0)
	mat.damping_min = 90.0
	mat.damping_max = 260.0
	mat.scale_min = 0.4
	mat.scale_max = 1.5
	mat.angle_min = -180.0
	mat.angle_max = 180.0
	mat.angular_velocity_min = -540.0
	mat.angular_velocity_max = 540.0
	mat.color_ramp = _ramp(Color(1, 1, 1, 1), Color(color.r, color.g, color.b, 0.0))
	_burst(parent, pos, 96, 1.1, mat, shard_texture(), 220)
	ring(parent, pos, color, 320.0, 0.5)
	ring(parent, pos, Color.WHITE, 190.0, 0.34)
	screen_flash(parent, color, 0.3, 0.3)


# --- LOS PROYECTILES del mago (mazo 3) ----------------------------------------
## Clon del patrón de la moneda: un asset dibujado vuela de la mano al enemigo
## y el impacto revienta en aditivo. Check-first en cada pieza: si el PNG del
## elemento aún no existe, vuela una esfera luminosa tintada — al soltar los
## ficheros con estos nombres, el arte entra sin tocar código.

const ELEMENT_COLOR := {
	"fuego": Color("e2762c"),
	"escarcha": Color("7fb8d9"),
	"hierba": Color("6fae4a"),
	# FUSIONES: el par canónico (orden de HandCursor.FAM_ORDER) también vuela.
	"fuego_escarcha": Color("e8e0f0"),   # el vapor donde chocan
	"fuego_hierba": Color("b8c832"),     # lima ardiendo
	"escarcha_hierba": Color("8fd9b8"),  # menta helada
}
const BOLA := "res://assets/cards/art/mago/vfx/vfx_bola_%s_%d.png"
const IMPACTO := "res://assets/cards/art/mago/vfx/vfx_impacto_%s_%d.png"
const PROJ_SIZE := 96.0
const PROJ_TIME := 0.42
const PROJ_ARC := 110.0            # cuánto sube el arco a mitad de vuelo
const PROJ_BIRTH := 0.12           # la bola CRECE en la mano antes de salir
const PROJ_PRE := 0.06             # un frame de bola_3 hinchada justo antes del golpe

## Lanza el proyectil del elemento. Devuelve el Tween del vuelo para que quien
## lo lanza pueda esperarlo (`await tw.finished`) antes de soltar los números.
static func projectile(parent: Control, from: Vector2, to: Vector2, element: String) -> Tween:
	var color: Color = ELEMENT_COLOR.get(element, Color.WHITE)
	var f1 := BOLA % [element, 1]
	var f2 := BOLA % [element, 2]
	var node := TextureRect.new()
	if ResourceLoader.exists(f1):
		node.texture = load(f1)
	else:
		# Aún sin arte: esfera luminosa del color del elemento, en aditivo.
		node.texture = dot_texture()
		node.material = SymTheme.glow_material()
		node.modulate = color
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.size = Vector2(PROJ_SIZE, PROJ_SIZE)
	node.pivot_offset = node.size / 2.0
	node.position = from - node.size / 2.0
	node.z_index = 260
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	# Estela del color del elemento, saliendo de la mano.
	trail(parent, from, color)
	var has_frames := ResourceLoader.exists(f1) and ResourceLoader.exists(f2)
	var tex1: Texture2D = node.texture
	var tex2: Texture2D = load(f2) if has_frames else null
	var f3 := BOLA % [element, 3]
	var tex3: Texture2D = load(f3) if ResourceLoader.exists(f3) else null
	# ACTO 2 en tres tiempos: nace CRECIENDO en la mano, vuela alternando los
	# frames 1↔2 (nacer/estirada) sobre el arco, y llega hinchada (bola_3) un
	# instante antes de reventar. El tween devuelto termina EN el golpe: quien
	# hace await sigue justo cuando el impacto estampa.
	# Vuelo en loop 1-2-3-2 (ida y vuelta) si hay tres frames; con dos, alterna.
	var loop_seq: Array = [tex1, tex2, tex3, tex2] if tex3 != null else [tex1, tex2]
	var fly := func(t: float) -> void:
		var pos := from.lerp(to, t) + Vector2(0.0, -PROJ_ARC * sin(PI * t))
		node.position = pos - node.size / 2.0
		node.rotation = (to - from).angle() * minf(t * 2.0, 1.0)
		if has_frames:
			node.texture = loop_seq[int(t * 12.0) % loop_seq.size()]
	var tw := node.create_tween()
	node.scale = Vector2.ONE * 0.25
	tw.tween_property(node, "scale", Vector2.ONE, PROJ_BIRTH) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_method(fly, 0.0, 1.0, PROJ_TIME)
	if tex3 != null:
		# El pre-estallido: la bola hinchada, quieta sobre la herida, un frame.
		tw.tween_callback(func() -> void:
			node.texture = tex3
			node.scale = Vector2.ONE * 1.25)
		tw.tween_interval(PROJ_PRE)
	tw.tween_callback(func() -> void:
		impact_burst(parent, to, element)
		node.queue_free())
	return tw


## ACTO 3 suelto: también lo usan las cartas SIN objetivo (un bloqueo de
## escarcha revienta sobre tu propia barra de vida, sin viaje).
static func impact_burst(parent: Control, at: Vector2, element: String) -> void:
	var color: Color = ELEMENT_COLOR.get(element, Color.WHITE)
	# ACTO 3 en dos frames dibujados, ambos en aditivo (su negro no dibuja):
	# impacto_1 REVIENTA estampándose con TRANS_BACK, e impacto_2 DISIPA — las
	# brasas cayendo, la nieve asentándose, las esporas flotando.
	var p1 := IMPACTO % [element, 1]
	var p2 := IMPACTO % [element, 2]
	if ResourceLoader.exists(p1):
		var boom := _impact_frame(parent, at, p1)
		var tw := boom.create_tween()
		tw.set_parallel(true)
		tw.tween_property(boom, "scale", Vector2.ONE * 1.2, 0.20) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(boom, "modulate:a", 0.0, 0.42).set_delay(0.08)
		tw.chain().tween_callback(boom.queue_free)
	if ResourceLoader.exists(p2):
		# Entra cuando el estallido afloja (0.16s), deriva hacia abajo y se apaga.
		var after := _impact_frame(parent, at, p2)
		after.modulate.a = 0.0
		after.scale = Vector2.ONE * 0.9
		var tw2 := after.create_tween()
		tw2.set_parallel(true)
		tw2.tween_property(after, "modulate:a", 1.0, 0.10).set_delay(0.16)
		tw2.tween_property(after, "scale", Vector2.ONE * 1.15, 0.55) \
			.set_ease(Tween.EASE_OUT).set_delay(0.16)
		tw2.tween_property(after, "position:y", after.position.y + 26.0, 0.55) \
			.set_ease(Tween.EASE_IN).set_delay(0.16)
		tw2.tween_property(after, "modulate:a", 0.0, 0.40).set_delay(0.50)
		tw2.chain().tween_callback(after.queue_free)
	impact(parent, at, color, 0.55)
	ring(parent, at, color, 150.0, 0.3)


## Un frame de impacto aditivo, montado y colocado; la animación la pone quien llama.
static func _impact_frame(parent: Control, at: Vector2, path: String) -> TextureRect:
	var r := TextureRect.new()
	r.texture = load(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size = Vector2(280.0, 280.0)
	r.pivot_offset = r.size / 2.0
	r.position = at - r.size / 2.0
	r.material = SymTheme.glow_material()
	r.scale = Vector2.ONE * 0.4
	r.z_index = 259
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


## EL FLASH DEL DISPARO: la silueta blanca de la mano (cast_flash.png, dibujada)
## estampada 70 ms sobre la mano en el instante del puñetazo — el impact frame
## del lanzamiento. Aditivo: su negro no dibuja.
const CAST_FLASH := "res://assets/cards/art/mago/vfx/cast_flash.png"

static func hand_flash(parent: Control, at: Vector2) -> void:
	if not ResourceLoader.exists(CAST_FLASH):
		return
	var f := _impact_frame(parent, at, CAST_FLASH)
	f.size = Vector2(260.0, 320.0)
	f.pivot_offset = f.size / 2.0
	f.position = at - f.size / 2.0
	f.scale = Vector2.ONE * 1.05
	f.z_index = 262
	var tw := f.create_tween()
	tw.tween_interval(0.07)
	tw.tween_property(f, "modulate:a", 0.0, 0.12)
	tw.tween_callback(f.queue_free)


## SELLOS DE ESTADO del mago: al aplicar un power con sello dibujado, la estampa
## se clava sobre el bicho con golpe — calcado del sello de deuda de la moneda.
## El power id manda; el fichero usa el participio del estado ("enredado").
const SELLO := "res://assets/cards/art/mago/vfx/sello_%s.png"
const SELLO_DE_POWER := {
	"quemadura": "quemadura",
	"enredo": "enredado",
	"congelado": "congelado",
}

static func seal_stamp(parent: Control, at: Vector2, power_id: String) -> bool:
	if not SELLO_DE_POWER.has(power_id):
		return false
	var path := SELLO % SELLO_DE_POWER[power_id]
	if not ResourceLoader.exists(path):
		return false
	var sello := TextureRect.new()
	sello.texture = load(path)
	sello.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sello.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sello.size = Vector2(150.0, 150.0)
	sello.pivot_offset = sello.size / 2.0
	sello.position = at - sello.size / 2.0
	sello.rotation = deg_to_rad(randf_range(-9.0, 9.0))
	sello.scale = Vector2.ONE * 2.0
	sello.modulate.a = 0.0
	sello.z_index = 261
	sello.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(sello)
	var tw := sello.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sello, "scale", Vector2.ONE, 0.20) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(sello, "modulate:a", 1.0, 0.12)
	tw.chain().tween_interval(0.7)
	tw.chain().tween_property(sello, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(sello.queue_free)
	return true


## EL ARCANO no viaja: un glifo de runas gira sobre la mano y estalla ahí mismo
## (robo, energía). Aditivo como los impactos — su negro no dibuja.
## Devuelve el Tween, que termina AL estallar: quien llama pone ahí la actitud.
const GLIFO := "res://assets/cards/art/mago/vfx/glifo_arcano_%d.png"
const ARCANO_COLOR := Color("9b6fd6")

static func arcane_glyph(parent: Control, at: Vector2) -> Tween:
	var p1 := GLIFO % 1
	var p2 := GLIFO % 2
	if not ResourceLoader.exists(p1):
		# Sin arte aún: el momento existe igual, en procedural violeta.
		ring(parent, at, ARCANO_COLOR, 130.0, 0.4)
		var stub := parent.create_tween()
		stub.tween_interval(0.45)
		stub.tween_callback(func() -> void: impact(parent, at, ARCANO_COLOR, 0.4))
		return stub
	var glyph := _impact_frame(parent, at, p1)
	glyph.size = Vector2(230.0, 230.0)
	glyph.pivot_offset = glyph.size / 2.0
	glyph.position = at - glyph.size / 2.0
	var tw := glyph.create_tween()
	tw.set_parallel(true)
	tw.tween_property(glyph, "scale", Vector2.ONE, 0.16) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	# Gira mientras "carga": el giro ES la anticipación del arcano.
	tw.tween_property(glyph, "rotation", TAU * 0.75, 0.62).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func() -> void:
		var burst_tw := glyph.create_tween()
		if ResourceLoader.exists(p2):
			glyph.texture = load(p2)
			glyph.rotation = 0.0
			burst_tw.set_parallel(true)
			burst_tw.tween_property(glyph, "scale", Vector2.ONE * 1.4, 0.24) \
				.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
			burst_tw.tween_property(glyph, "modulate:a", 0.0, 0.38).set_delay(0.08)
		else:
			burst_tw.tween_property(glyph, "modulate:a", 0.0, 0.25)
		burst_tw.chain().tween_callback(glyph.queue_free)
		impact(parent, at, ARCANO_COLOR, 0.45)
		ring(parent, at, ARCANO_COLOR, 140.0, 0.3))
	return tw


# --- LA MONEDA del burgués (mazo 2) -------------------------------------------
## Arte REAL del mazo, no procedural: la cara y la cruz son los PNG del usuario
## y el estallido de oro y el sello de deuda son los VFX dibujados del mazo. El
## único papel del código es moverlos — el tema sigue viviendo en el dibujo.

## La moneda vuela con el PNG del usuario si existe; si no, con el disco
## de oro neutro generado aquí como respaldo.
const COIN_CARA := "res://assets/cards/art/coinflip/vfx/moneda_cara.png"
const COIN_CRUZ := "res://assets/cards/art/coinflip/vfx/moneda_cruz.png"
const COIN_ORO := [
	"res://assets/cards/art/coinflip/vfx/vfx_oro_1.png",
	"res://assets/cards/art/coinflip/vfx/vfx_oro_2.png",
]
const COIN_SELLO_DEUDA := "res://assets/cards/art/coinflip/vfx/sello_deuda.png"
const COIN_SIZE := 384.0
const COIN_RISE := 170.0
const COIN_AIR := 0.85       # cuánto vuela; la espera ES la anticipación
const COIN_SPINS := 5.0      # vueltas completas en el aire

## La tirada, ENSEÑADA: la moneda sube desde la mano girando (cara/cruz
## alternando con la escala X, como gira una moneda de verdad) y cae mostrando
## lo que el motor ya tiró. La animación enseña el resultado, jamás lo maquilla.
## `on_land` recibe won al aterrizar — ahí la mano pone su actitud.
## Disco de oro (cara clara, cruz oscura) mientras no exista el arte acordado.
## Borde más oscuro para que gire legible.
static var _coin_fallback: Dictionary = {}

static func _coin_texture(face_cara: bool) -> Texture2D:
	var path := COIN_CARA if face_cara else COIN_CRUZ
	if ResourceLoader.exists(path):
		return load(path)
	var key := "cara" if face_cara else "cruz"
	if not _coin_fallback.has(key):
		var s := 128
		var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
		var c := (float(s) - 1.0) / 2.0
		var base := Color(0.87, 0.66, 0.30) if face_cara else Color(0.62, 0.46, 0.22)
		var rim := base.darkened(0.45)
		for y in s:
			for x in s:
				var d := Vector2(float(x) - c, float(y) - c).length() / c
				if d > 1.0:
					img.set_pixel(x, y, Color(0, 0, 0, 0))
				else:
					var col := rim if d > 0.82 else base.lightened(maxf(0.25 - d * 0.35, 0.0))
					col.a = clampf((1.0 - d) * 14.0, 0.0, 1.0)
					img.set_pixel(x, y, col)
		_coin_fallback[key] = ImageTexture.create_from_image(img)
	return _coin_fallback[key]


static func coin_toss(parent: Control, from: Vector2, won: bool,
		on_land: Callable = Callable()) -> void:
	var coin := TextureRect.new()
	coin.texture = _coin_texture(true)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.size = Vector2(COIN_SIZE, COIN_SIZE)
	coin.pivot_offset = coin.size / 2.0
	coin.position = from - coin.size / 2.0
	coin.z_index = 260   # por delante de la mano (250): la moneda vuela hacia ti
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(coin)
	# Arco: sube seco y cae con peso.
	var pos := coin.create_tween()
	pos.tween_property(coin, "position:y", coin.position.y - COIN_RISE, COIN_AIR * 0.5) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	pos.tween_property(coin, "position:y", coin.position.y, COIN_AIR * 0.5) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	# Giro: la escala X es el canto; el lado visible alterna con el coseno.
	var cara: Texture2D = _coin_texture(true)
	var cruz: Texture2D = _coin_texture(false)
	var spin := coin.create_tween()
	spin.tween_method(func(t: float) -> void:
		var c := cos(t * TAU)
		coin.scale.x = maxf(absf(c), 0.07)
		coin.texture = cara if c >= 0.0 else cruz, 0.0, COIN_SPINS, COIN_AIR)
	spin.tween_callback(func() -> void:
		coin.texture = cara if won else cruz
		coin.scale = Vector2.ONE
		if won:
			_coin_win(parent, coin)
		else:
			_coin_lose(parent, coin)
		if on_land.is_valid():
			on_land.call(won))


## Cara: el oro estalla (aditivo: su negro no dibuja) y la moneda se va arriba
## brillando. El premio se VE aunque el bote se difiera.
static func _coin_win(parent: Control, coin: TextureRect) -> void:
	var center: Vector2 = coin.position + coin.size / 2.0
	var oro := TextureRect.new()
	oro.texture = load(COIN_ORO[randi() % COIN_ORO.size()])
	oro.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	oro.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	oro.size = Vector2(300.0, 300.0)
	oro.pivot_offset = oro.size / 2.0
	oro.position = center - oro.size / 2.0
	oro.material = SymTheme.glow_material()
	oro.scale = Vector2.ONE * 0.35
	oro.z_index = 259
	oro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(oro)
	var tw := oro.create_tween()
	tw.set_parallel(true)
	tw.tween_property(oro, "scale", Vector2.ONE * 1.25, 0.30) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(oro, "modulate:a", 0.0, 0.55).set_delay(0.12)
	tw.chain().tween_callback(oro.queue_free)
	impact(parent, center, SymTheme.ENERGY_YELLOW, 0.5)
	ring(parent, center, SymTheme.ENERGY_YELLOW, 160.0, 0.32)
	var up := coin.create_tween()
	up.set_parallel(true)
	up.tween_property(coin, "position:y", coin.position.y - 60.0, 0.4) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	up.tween_property(coin, "modulate:a", 0.0, 0.4)
	up.chain().tween_callback(coin.queue_free)


## Cruz: la moneda cae muerta y el SELLO DE DEUDA se estampa encima, con golpe.
## El estado entra dibujado, no tintado: el sello es el arte del mazo.
static func _coin_lose(parent: Control, coin: TextureRect) -> void:
	var center: Vector2 = coin.position + coin.size / 2.0
	var drop := coin.create_tween()
	drop.set_parallel(true)
	drop.tween_property(coin, "position:y", coin.position.y + 26.0, 0.3) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	drop.tween_property(coin, "modulate", Color(0.5, 0.45, 0.4, 0.0), 0.5)
	drop.chain().tween_callback(coin.queue_free)
	var sello := TextureRect.new()
	sello.texture = load(COIN_SELLO_DEUDA)
	sello.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sello.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sello.size = Vector2(240.0, 120.0)
	sello.pivot_offset = sello.size / 2.0
	sello.position = center - sello.size / 2.0
	sello.rotation = deg_to_rad(-7.0)
	sello.scale = Vector2.ONE * 2.0
	sello.modulate.a = 0.0
	sello.z_index = 261
	sello.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(sello)
	var tw := sello.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sello, "scale", Vector2.ONE, 0.20) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(sello, "modulate:a", 1.0, 0.12)
	tw.chain().tween_interval(0.7)
	tw.chain().tween_property(sello, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(sello.queue_free)
