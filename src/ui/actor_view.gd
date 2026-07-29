class_name ActorView
extends Control
## Un actor persistente de la arena (criatura del jugador o enemigo): sombra,
## sprite grande plantado en el suelo, barra de vida, estados y —si es enemigo—
## insignia de intención sobre la cabeza.
##
## Persistente es la palabra clave: este nodo NO se destruye en cada refresco.
## Antes cada acción hacía queue_free() de todo y volvía a construirlo, lo que
## mataba cualquier Tween al frame siguiente y hacía imposible animar nada.

signal clicked(view: ActorView)

const BAR_GAP := 16.0
const STATUS_GAP := 10.0
const BADGE_LIFT := 24.0
const SHADOW_H_RATIO := 0.13

var kind: String = "enemy"      # "player" | "enemy"
var unit = null                 # Combatant / EnemyUnit del motor

var _sprite: TextureRect
var _visual: Control            # lo que se anima: el sprite, o el composite
var _visual_base := Vector2.ONE # escala base del composite (el sprite es 1:1)
var _shadow: TextureRect        # penumbra ancha
var _contact: TextureRect       # núcleo oscuro bajo el cuerpo
var _bar: HealthBar
var _status: StatusStrip
var _badge: IntentBadge
var _name: Label
var _breath_t: float = 0.0
var _hovered: bool = false
var _targetable: bool = false
var _flash_tween: Tween


## `chrome_only` monta el actor SIN cuerpo: sólo barra y estados. Es lo que usa
## el jugador desde que la criatura desapareció — el cuerpo del jugador es su
## mano, que vive en HandCursor y sigue al ratón.
func setup(p_kind: String, display_name: String, height: float, bar_width: float,
		chrome_only: bool = false) -> ActorView:
	kind = p_kind
	custom_minimum_size = Vector2(height, height if not chrome_only else 0.0)
	size = custom_minimum_size
	# Sólo los enemigos se clican; el jugador no es objetivo.
	mouse_filter = Control.MOUSE_FILTER_STOP if kind == "enemy" else Control.MOUSE_FILTER_IGNORE
	_breath_t = randf() * TAU   # desfase para que no respiren todos a la vez

	if chrome_only:
		return _setup_chrome(bar_width)

	# Sombra en DOS capas. Una sola elipse blanda no lee como contacto: hace
	# falta un núcleo oscuro justo bajo el cuerpo más una penumbra ancha. Sin
	# esto los enemigos parecían flotar.
	_shadow = _shadow_layer(0.34)     # penumbra
	_contact = _shadow_layer(0.55)    # núcleo de contacto

	_sprite = TextureRect.new()
	# Flash de impacto por shader (la "fase 2" que anunciaba react_hit): material
	# propio por instancia — compartirlo haría parpadear a todos los bichos a la vez.
	var flash_mat := ShaderMaterial.new()
	flash_mat.shader = load("res://assets/shaders/flash_white.gdshader")
	_sprite.material = flash_mat
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# STRETCH_SCALE, no KEEP_ASPECT_CENTERED: el rect se calcula ya con el
	# aspecto real de la textura en _layout_body(), y se APOYA en el suelo de la
	# caja. Centrar dentro de un cuadrado dejaba aire debajo del bicho y la
	# sombra caía separada.
	_sprite.stretch_mode = TextureRect.STRETCH_SCALE
	_sprite.size = Vector2(height, height)
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sprite)
	_visual = _sprite
	_layout_body(null)

	var below := height + BAR_GAP
	# La vida del enemigo es SIEMPRE roja (28 jul): es sangre ajena, no un
	# semáforo. La tuya vive en el brazo (ArmHealth) y avisa por otro camino.
	_bar = HealthBar.new().setup(bar_width, SymTheme.DMG_RED)
	_bar.position = Vector2((height - bar_width) / 2.0, below)
	add_child(_bar)

	_status = StatusStrip.new().setup()
	_status.position = Vector2(height / 2.0, below + HealthBar.BAR_H + STATUS_GAP)
	add_child(_status)

	_name = SymTheme.title_label(display_name, 22, SymTheme.TEXT_LIGHT)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_constant_override("outline_size", 6)
	_name.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_name.size = Vector2(height, 30.0)
	_name.position = Vector2(0.0, below - 34.0)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)

	if kind == "enemy":
		_badge = IntentBadge.new().setup()
		_badge.position = Vector2(height / 2.0, -BADGE_LIFT)
		add_child(_badge)
		mouse_entered.connect(func(): _hovered = true; _refresh_tint())
		mouse_exited.connect(func(): _hovered = false; _refresh_tint())
		gui_input.connect(_on_gui_input)
	return self


func _setup_chrome(bar_width: float) -> ActorView:
	_bar = HealthBar.new().setup(bar_width)
	_bar.position = Vector2.ZERO
	add_child(_bar)
	_status = StatusStrip.new().setup()
	_status.position = Vector2(0.0, HealthBar.BAR_H + STATUS_GAP)
	add_child(_status)
	set_process(false)   # sin cuerpo no hay respiración que animar
	return self


## Coloca el actor por sus PIES, no por su esquina: así todos pisan el suelo
## de la arena aunque tengan alturas distintas.
func set_feet(feet: Vector2) -> void:
	position = feet - Vector2(size.x / 2.0, size.y)


func _shadow_layer(alpha: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = _shadow_texture()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.modulate = Color(0, 0, 0, alpha)
	add_child(r)
	return r


## Coloca cuerpo y sombras. El sprite conserva el aspecto de su textura y su
## BASE queda en el suelo de la caja; las sombras se dimensionan a partir del
## ancho real del cuerpo, no de la caja.
func _layout_body(tex: Texture2D) -> void:
	var h := size.y
	var body_h := h
	var body_w := h * 0.8
	if tex != null and tex.get_width() > 0 and tex.get_height() > 0:
		var aspect := float(tex.get_width()) / float(tex.get_height())
		body_w = body_h * aspect
		# Un bicho ancho (el caracol) no debe desbordar la caja: se limita por
		# ancho y se recalcula el alto conservando el aspecto.
		var max_w := size.x * 1.15
		if body_w > max_w:
			body_w = max_w
			body_h = body_w / aspect
	_sprite.size = Vector2(body_w, body_h)
	_sprite.position = Vector2((size.x - body_w) / 2.0, h - body_h)
	# Pivote en la base del cuerpo: la respiración estira hacia arriba desde el
	# suelo, no desde el centro de una caja con aire.
	_sprite.pivot_offset = Vector2(body_w / 2.0, body_h)

	var pen := Vector2(body_w * 1.05, body_w * 0.26)
	_shadow.size = pen
	_shadow.position = Vector2((size.x - pen.x) / 2.0, h - pen.y * 0.55)
	var core := Vector2(body_w * 0.58, body_w * 0.15)
	_contact.size = core
	_contact.position = Vector2((size.x - core.x) / 2.0, h - core.y * 0.6)


func set_sprite(path: String, tint: Color = Color.WHITE) -> void:
	if path == "" or not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	_sprite.texture = tex
	_sprite.modulate = tint
	_layout_body(tex)


## Para la criatura del jugador, que es un composite de partes y no una textura.
## `source_size` es el lado del espacio en el que está autorado el composite.
func set_content(node: Control, source_size: float) -> void:
	_sprite.visible = false
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := size.x / source_size
	_visual_base = Vector2(f, f)
	node.scale = _visual_base
	node.position = Vector2.ZERO
	node.pivot_offset = Vector2(source_size / 2.0, source_size)
	add_child(node)
	_visual = node


func sync(p_unit, animated: bool = true) -> void:
	unit = p_unit
	_bar.set_values(p_unit.hp, p_unit.max_hp, p_unit.block, animated)
	_status.sync(p_unit.powers)


func show_intent(intent: Dictionary) -> void:
	if _badge != null:
		_badge.show_intent(intent, unit)


## Marca este actor como objetivo válido de la carta que se está apuntando.
func set_targetable(on: bool) -> void:
	_targetable = on
	_refresh_tint()


## Punto donde nacen los números flotantes: el torso, no los pies. Sin cuerpo,
## nacen sobre la barra.
func hit_point() -> Vector2:
	if _visual == null:
		return position + Vector2(_bar.size.x / 2.0, -28.0)
	return position + Vector2(size.x / 2.0, size.y * 0.42)


## Reacción al golpe: destello + encogimiento. El número y el shake los lanza
## el AnimDirector, que es quien conoce la magnitud.
func react_hit() -> void:
	if _visual == null:
		# Sin cuerpo, el golpe sacude la barra: sigue habiendo reacción física.
		var t := create_tween()
		t.tween_property(_bar, "position:x", 10.0, 0.05)
		t.tween_property(_bar, "position:x", -8.0, 0.05)
		t.tween_property(_bar, "position:x", 0.0, 0.08)
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.set_parallel(true)
	# Flash por SHADER: silueta blanca plena que se apaga — el impact frame
	# clásico, imposible con modulate (que solo multiplica).
	if _visual == _sprite and _sprite.material is ShaderMaterial:
		var m := _sprite.material as ShaderMaterial
		m.set_shader_parameter("flash_amount", 1.0)
		_flash_tween.tween_method(func(v: float) -> void:
			m.set_shader_parameter("flash_amount", v), 1.0, 0.0, TweenKit.FLASH_TIME * 1.4) \
			.set_ease(Tween.EASE_OUT)
	else:
		_flash_tween.tween_property(_visual, "modulate", Color(2.6, 1.9, 1.9), TweenKit.FLASH_TIME * 0.35)
		_flash_tween.chain().tween_property(_visual, "modulate", Color.WHITE, TweenKit.FLASH_TIME)
	_flash_tween.parallel().tween_property(_visual, "scale", _visual_base * Vector2(1.14, 0.86),
		TweenKit.SQUASH_TIME * 0.4).set_ease(Tween.EASE_OUT)
	_flash_tween.chain().tween_property(_visual, "scale", _visual_base, TweenKit.SQUASH_TIME) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## Reacción al ganar bloqueo: un pulso azulado.
func react_block() -> void:
	if _visual == null:
		return
	var tw := create_tween()
	tw.tween_property(_visual, "modulate", SymTheme.BLOCK_BLUE.lightened(0.6), 0.08)
	tw.tween_property(_visual, "modulate", Color.WHITE, 0.22)


## Muerte: se deshace hacia abajo y se desvanece (el goteo con shader es fase 2).
func die() -> void:
	if _badge != null:
		_badge.visible = false
	set_process(false)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "modulate:a", 0.0, 0.45)
	tw.tween_property(_visual, "scale", _visual_base * Vector2(1.25, 0.15), 0.45) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "position:y", position.y + 40.0, 0.45)
	tw.chain().tween_callback(queue_free)


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(self)


func _refresh_tint() -> void:
	if _visual == null:
		return
	# Objetivo válido → contorno bioluminiscente. Objetivo bajo el cursor → más.
	if _targetable and _hovered:
		_visual.modulate = Color.WHITE.lerp(SymTheme.PUDRE_GREEN, 0.45) * 1.25
	elif _targetable:
		_visual.modulate = Color(1.12, 1.14, 1.12)
	else:
		_visual.modulate = Color.WHITE


func _process(delta: float) -> void:
	# Respiración: ningún actor está nunca completamente quieto. Es lo que más
	# aporta a que la escena se sienta orgánica y no un collage de PNGs.
	if _visual == null:
		return
	_breath_t += delta
	if _flash_tween != null and _flash_tween.is_valid():
		return
	var s := 1.0 + sin(_breath_t * TAU / TweenKit.BREATH_PERIOD) * TweenKit.BREATH_AMOUNT
	# Se estira a lo alto y encoge a lo ancho: volumen constante, como respirar.
	_visual.scale = _visual_base * Vector2(2.0 - s, s)


## Elipse blanda de contacto. Se reutiliza la textura de punto de Vfx, que se
## construye píxel a píxel: con GradientTexture2D + FILL_RADIAL la sombra salía
## como un BORRÓN OPACO, y se veía clarísimo en cualquier enemigo cuyo sprite
## quedara oscuro encima.
func _shadow_texture() -> Texture2D:
	return Vfx.dot_texture()
