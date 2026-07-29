class_name SealMarks
extends Control
## Los SELLOS, marcados a fuego en el canto de la carta.
##
## No son una fila de iconos pegada encima: son cicatrices en el marco, discos de
## hueso quemado hundidos en el margen izquierdo, donde el marco ya deja sitio
## libre bajo el disco de coste. Un sello es para siempre —sobrevive a cualquier
## fusión (`Seals.inherit`)— así que tiene que leerse como algo hecho A la carta,
## no algo puesto SOBRE ella.
##
## Cada marca late con su PROPIA fase: dos sellos nunca laten a la vez, así que
## una carta muy sellada se ve inquieta en la mano en vez de parpadear al unísono
## como un panel de LEDs.
##
## Y al pasar el cursor por la carta se despliega la LETANÍA: qué hace cada uno,
## con su nombre. Un sello que no se entiende antes de jugarlo no es una decisión.

## 46, no 30: a 30 el sigilo del lacre no se distinguía en la carta y los sellos
## —que son la capa de profundidad del juego y encima se compran con dedos— no se
## veían. La carta mide 246 de ancho, así que 46 es casi un quinto: se lee.
const DISC := 46.0            # diámetro del disco quemado
const GAP := 6.0              # hueco entre marcas
const HALO := 2.1             # cuánto desborda el resplandor al disco
const PULSE_PERIOD := 2.6     # ciclo del latido, en segundos
const PULSE_SCALE := 0.09     # cuánto crece en el pico
const PHASE_STEP := 0.7       # desfase entre marcas consecutivas, en radianes

const LITANY_W := 300.0

var ids: Array = []

var _holders: Array = []      # Control por sello, es lo que late
var _halos: Array = []        # el resplandor caliente de cada uno
var _t: float = 0.0


func setup(p_ids: Array) -> SealMarks:
	ids = p_ids.duplicate()
	# El strip no intercepta nada: la carta entera sigue siendo arrastrable.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := ids.size()
	size = Vector2(DISC, maxf(0.0, float(n) * (DISC + GAP) - GAP))
	custom_minimum_size = size
	for i in n:
		_build_mark(String(ids[i]), i)
	return self


func _build_mark(id: String, index: int) -> void:
	var color := SymTheme.seal_color(id)
	var holder := Control.new()
	holder.size = Vector2(DISC, DISC)
	holder.pivot_offset = Vector2(DISC, DISC) / 2.0
	holder.position = Vector2(0.0, float(index) * (DISC + GAP))
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)

	# Rescoldo bajo la marca: el hierro todavía está caliente. Se construye con
	# la textura de punto de Vfx, que se genera píxel a píxel — con
	# GradientTexture2D + FILL_RADIAL saldría un cuadrado opaco.
	var halo := TextureRect.new()
	halo.texture = Vfx.dot_texture()
	halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	halo.stretch_mode = TextureRect.STRETCH_SCALE
	halo.size = Vector2.ONE * DISC * HALO
	halo.position = (Vector2(DISC, DISC) - halo.size) / 2.0
	halo.modulate = Color(color.r, color.g, color.b, 0.30)
	halo.material = SymTheme.glow_material()
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(halo)

	# El disco: hueso quemado con el borde al color del sello.
	var disc := Panel.new()
	disc.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.BG_DEEP, color, 2, int(DISC / 2.0)))
	disc.size = Vector2(DISC, DISC)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(disc)

	holder.add_child(_sigil(id, color))
	_holders.append(holder)
	_halos.append(halo)


## El sigilo. Arte propio si existe (alfa suyo, blend normal); si no, el SVG de
## game-icons por `glow_icon`, que quema su fondo negro con blend aditivo.
func _sigil(id: String, color: Color) -> Control:
	var d := DISC * 0.62
	var node: TextureRect
	if SymTheme.seal_is_art(id):
		node = TextureRect.new()
		node.texture = SymTheme.seal_icon(id)
		node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		node = SymTheme.glow_icon(SymTheme.seal_icon(id), d, color.lightened(0.25))
	node.size = Vector2.ONE * d
	node.custom_minimum_size = node.size
	node.position = (Vector2(DISC, DISC) - node.size) / 2.0
	return node


func _process(delta: float) -> void:
	_t += delta
	for i in _holders.size():
		var phase := _t * TAU / PULSE_PERIOD + float(i) * PHASE_STEP
		var s := 1.0 + (sin(phase) * 0.5 + 0.5) * PULSE_SCALE
		(_holders[i] as Control).scale = Vector2.ONE * s
		var h: TextureRect = _halos[i]
		h.modulate.a = 0.18 + (sin(phase) * 0.5 + 0.5) * 0.26


# --- Letanía -----------------------------------------------------------------

## Panel con lo que hace CADA sello de la carta, con su nombre. Lo monta la carta
## al pasar el cursor. Estático porque no necesita el strip: solo los ids.
static func litany(p_ids: Array) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.SURFACE, SymTheme.CHITIN_AMBER, 2, 6))
	panel.custom_minimum_size = Vector2(LITANY_W, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var head := SymTheme.title_label("MARCADA", 15, SymTheme.CHITIN_AMBER)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	for id in p_ids:
		col.add_child(_litany_row(String(id)))
	return panel


static func _litany_row(id: String) -> Control:
	var color := SymTheme.seal_color(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var icon: TextureRect
	if SymTheme.seal_is_art(id):
		icon = TextureRect.new()
		icon.texture = SymTheme.seal_icon(id)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2.ONE * 28.0
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		icon = SymTheme.glow_icon(SymTheme.seal_icon(id), 28.0, color.lightened(0.25))
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var name_l := SymTheme.title_label(Seals.name_of(id), 15, color.lightened(0.2))
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_l)
	var text_l := SymTheme.body_label(Seals.text_of(id), 13, SymTheme.TEXT_LIGHT)
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.custom_minimum_size = Vector2(LITANY_W - 70.0, 0.0)
	text_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(text_l)
	return row
