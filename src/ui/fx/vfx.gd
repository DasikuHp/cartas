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
static func ambient_spores(parent: Node, area: Vector2, z: int = 90) -> GPUParticles2D:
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
	var v := SymTheme.PUDRE_GREEN
	var b := SymTheme.BILE_GREEN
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
