class_name HandSelectScreen
extends Control
## Selector de mano (boceto del 27 jul, revisión "flotando"): pulsas jugar y
## DESPUÉS eliges con qué mano juegas. Las parejas de manos van RECORTADAS
## (rembg) y flotan sueltas sobre el fondo — nada de tarjetas ni marcos.
##
## El movimiento no es un tween: cada pareja persigue su sitio con el mismo
## amortiguado por delta que usan las cartas y el cursor (TweenKit.damp), se
## inclina según la velocidad a la que viaja y, quieta, respira y se mece con
## dos ondas desfasadas. La elegida lleva un halo ámbar aditivo detrás.

signal hand_chosen(character: String)

## El orden es el del carrusel. Arte: la pareja OK + point de cada personaje,
## recortada con rembg y cropeada al contenido (assets/hands/menu/).
const CHARACTERS := [
	{"id": "leproso", "name": "EL LEPROSO", "art": "res://assets/hands/menu/menu_leproso.png"},
	{"id": "burgues", "name": "EL BURGUÉS", "art": "res://assets/hands/menu/menu_burgues.png"},
	# El mago aún no tiene mazo propio: juega con el del leproso PRESTADO (la
	# placa lo dice) para poder ver su mano en combate. Cuando exista su mazo,
	# se quita el apellido de la placa y RunState le da su STARTER — nada más.
	{"id": "mago", "name": "EL MAGO — MAZO PRESTADO",
		"art": "res://assets/hands/menu/menu_mago.png"},
]
const ART_HEIGHT := 560.0          # alto en pantalla de la pareja seleccionada
const SPACING := 470.0             # distancia entre centros del carrusel
const SIDE_SCALE := 0.55           # las no seleccionadas, a poco más de media
const SIDE_DIM := Color(0.52, 0.5, 0.47)
const HOVER_LIFT := 18.0

## Físicas del vuelo entre huecos, CALMADAS a petición (28 jul): "que no se
## mueva tanto, casi que no se mueva, y más lento". Flotan apenas.
const FOLLOW_SPEED := 5.0
const TILT_FACTOR := 0.0012        # inclinación por px recorrido en el frame
const TILT_MAX := 0.09             # radianes
const TILT_SPEED := 4.0            # amortiguado de vuelta a la vertical

## Flotación en reposo: dos ondas con periodos que no son múltiplos (bob y
## vaivén), a amplitud mínima — presencia, no baile.
const BOB_AMP := 3.0
const BOB_PERIOD := 5.6
const SWAY_AMP := 0.008            # radianes
const SWAY_PERIOD := 7.3

var _idx: int = 0
var _chosen := false
var _hover := false                # el ratón está sobre la pareja seleccionada
var _time := 0.0
var _squash := 0.0                 # golpe de escala al elegir/deslizar
var _row: Control
var _plaque: Label
## Por personaje: {holder, art, glow, size, last_x, tilt}
var _hands: Array = []


func setup() -> HandSelectScreen:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(SymTheme.backdrop("res://assets/ai/bg_nido.png", 0.4))

	var title := SymTheme.title_label("ELIGE TU MANO", 44, SymTheme.ENERGY_YELLOW)
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.position.y = 64.0
	add_child(title)

	_row = Control.new()
	_row.set_anchors_preset(Control.PRESET_CENTER)
	_row.position.y -= 30.0
	add_child(_row)
	for i in CHARACTERS.size():
		_hands.append(_build_hand(i))

	_plaque = SymTheme.title_label("", 34)
	var plaque_box := PanelContainer.new()
	plaque_box.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.SURFACE, SymTheme.CHITIN_AMBER, 2, 10))
	plaque_box.add_child(_plaque)
	plaque_box.set_anchors_preset(Control.PRESET_CENTER)
	plaque_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plaque_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	plaque_box.position.y = ART_HEIGHT * 0.5 + 44.0
	add_child(plaque_box)

	_build_arrow("<", -1)
	_build_arrow(">", 1)
	_plaque.text = CHARACTERS[_idx]["name"]
	_snap()
	return self


func _build_hand(i: int) -> Dictionary:
	var tex: Texture2D = load(CHARACTERS[i]["art"])
	var dim := Vector2(ART_HEIGHT * float(tex.get_width()) / float(tex.get_height()), ART_HEIGHT)
	var holder := Control.new()
	holder.size = dim
	holder.pivot_offset = dim * 0.5
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# El halo va DETRÁS y en aditivo: su negro no dibuja, solo queda la luz.
	var glow := TextureRect.new()
	glow.texture = _glow_texture()
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	var gdim := dim.y * 1.15
	glow.size = Vector2(gdim, gdim)
	glow.position = (dim - glow.size) * 0.5
	glow.material = SymTheme.glow_material()
	glow.modulate.a = 0.0
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(glow)
	var art := TextureRect.new()
	art.texture = tex
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size = dim
	art.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	art.gui_input.connect(_on_hand_input.bind(i))
	art.mouse_entered.connect(_on_hand_hover.bind(i, true))
	art.mouse_exited.connect(_on_hand_hover.bind(i, false))
	holder.add_child(art)
	_row.add_child(holder)
	return {"holder": holder, "art": art, "glow": glow, "size": dim,
		"last_x": 0.0, "tilt": 0.0}


func _build_arrow(glyph: String, dir: int) -> void:
	var btn := Button.new()
	btn.text = glyph
	btn.add_theme_font_size_override("font_size", 44)
	btn.custom_minimum_size = Vector2(72.0, 96.0)
	btn.set_anchors_preset(Control.PRESET_CENTER)
	btn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	btn.grow_vertical = Control.GROW_DIRECTION_BOTH
	btn.position = Vector2(dir * (SPACING + ART_HEIGHT * 0.5 + 40.0), -30.0)
	btn.pressed.connect(func() -> void:
		if not _chosen:
			_select(posmod(_idx + dir, CHARACTERS.size())))
	add_child(btn)


## Textura del halo: gradiente radial ámbar que muere en transparente.
static func _glow_texture() -> GradientTexture2D:
	var c := SymTheme.ENERGY_YELLOW
	var g := Gradient.new()
	g.set_color(0, Color(c.r, c.g, c.b, 0.34))
	g.set_color(1, Color(c.r, c.g, c.b, 0.0))
	g.add_point(0.55, Color(c.r, c.g, c.b, 0.10))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.98, 0.5)
	t.width = 512
	t.height = 512
	return t


# --- Selección ----------------------------------------------------------------

func _on_hand_input(event: InputEvent, i: int) -> void:
	if _chosen or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not (mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT):
		return
	if i == _idx:
		_choose()
	else:
		_select(i)


func _on_hand_hover(i: int, entered: bool) -> void:
	if i == _idx:
		_hover = entered


func _select(idx: int) -> void:
	if idx == _idx or _chosen:
		return
	_idx = idx
	_hover = false
	# Un golpecito al aterrizar la nueva en el centro: el desliz se siente hecho.
	_squash = maxf(_squash, 0.45)
	_plaque.text = CHARACTERS[_idx]["name"]


## Elegir: golpe de escala —el mismo lenguaje del resto del juego— y se emite el
## personaje cuando el golpe ya se ve. Un personaje sin mazo todavía no arranca:
## sacude la placa y se queda — mirar sí, jugar aún no.
func _choose() -> void:
	if not bool(CHARACTERS[_idx].get("playable", true)):
		_squash = maxf(_squash, 0.5)
		var tw := TweenKit.scale_tween(_plaque)
		tw.tween_property(_plaque, "scale", Vector2(1.12, 1.12), 0.09)
		tw.tween_property(_plaque, "scale", Vector2.ONE, 0.18)
		return
	_chosen = true
	_squash = 1.0
	await TweenKit.wait(self, 0.25)
	hand_chosen.emit(String(CHARACTERS[_idx]["id"]))


# --- Físicas ------------------------------------------------------------------

## Dónde le toca estar a cada pareja y cómo de grande/viva.
func _targets(i: int) -> Dictionary:
	var d: Dictionary = _hands[i]
	var dim: Vector2 = d["size"]
	var selected := i == _idx
	var pos := Vector2((i - _idx) * SPACING, 0.0) - dim * 0.5
	if selected and _hover and not _chosen:
		pos.y -= HOVER_LIFT
	var s := 1.0 if selected else SIDE_SCALE
	if selected:
		s *= 1.0 + _squash * 0.18
	return {"pos": pos, "scale": s,
		"mod": Color.WHITE if selected else SIDE_DIM,
		"glow_a": 1.0 if selected else 0.0}


## Coloca todo de golpe, sin viaje: solo al montar la pantalla.
func _snap() -> void:
	for i in _hands.size():
		var d: Dictionary = _hands[i]
		var t := _targets(i)
		var holder: Control = d["holder"]
		holder.position = t["pos"]
		holder.scale = Vector2(t["scale"], t["scale"])
		holder.modulate = t["mod"]
		(d["glow"] as TextureRect).modulate.a = t["glow_a"]
		holder.z_index = 10 if i == _idx else 0
		d["last_x"] = holder.position.x


func _process(delta: float) -> void:
	_time += delta
	_squash = maxf(_squash - delta * 5.0, 0.0)
	for i in _hands.size():
		var d: Dictionary = _hands[i]
		var holder: Control = d["holder"]
		var t := _targets(i)
		holder.position = TweenKit.damp(holder.position, t["pos"], FOLLOW_SPEED, delta)
		var s: float = TweenKit.damp(holder.scale.x, t["scale"], FOLLOW_SPEED, delta)
		# Respiración sutil encima de la escala, desfasada por pareja.
		var breath := 1.0 + sin(_time * TAU / TweenKit.BREATH_PERIOD + i * 2.1) * 0.005
		holder.scale = Vector2(s * breath, s * breath)
		holder.modulate = TweenKit.damp(holder.modulate, t["mod"], 10.0, delta)
		holder.z_index = 10 if i == _idx else 0
		var glow: TextureRect = d["glow"]
		glow.modulate.a = TweenKit.damp(glow.modulate.a, t["glow_a"], 8.0, delta)
		# Inclinación por velocidad, como el cursor y las cartas: la mano se
		# tumba hacia donde viaja y se endereza sola al llegar.
		var desired := clampf((holder.position.x - float(d["last_x"])) * TILT_FACTOR,
			-TILT_MAX, TILT_MAX)
		d["tilt"] = TweenKit.damp(float(d["tilt"]), desired, TILT_SPEED, delta)
		d["last_x"] = holder.position.x
		# Flotación: bob vertical en el arte y vaivén de rotación en el conjunto,
		# con fases por pareja para que no se mezan a coro.
		(d["art"] as TextureRect).position.y = sin(_time * TAU / BOB_PERIOD + i * 2.1) * BOB_AMP
		holder.rotation = float(d["tilt"]) \
			+ sin(_time * TAU / SWAY_PERIOD + i * 1.3) * SWAY_AMP
