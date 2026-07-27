class_name BellView
extends Control
## LA CAMPANA DEL LEPROSO — el pulso, hecho objeto.
##
## El ritmo estaba solo en el borde de la carta y en el tirón de la mano: se
## sentía, pero no se APRENDÍA. Faltaba lo que cualquier juego de timing tiene y
## que aquí además es literal en la ficción — el leproso va anunciándose con una
## campana. Ahora la campana **se arma antes de sonar**: sube durante todo el
## compás y cae de golpe en el latido, así que el momento se ve venir con medio
## segundo de antelación en vez de adivinarse.
##
## Y es la misma campana la que enseña el castigo: cada TEMBLOR la deja más
## torcida y le quita luz. Cuando ya no puedes con el ritmo, la campana lo dice
## antes que ningún contador.

const SIZE := Vector2(190.0, 250.0)
const ART := "res://assets/cards/art/campana.png"
## Cuánto se arma en el compás y cuánto cae al golpe, en radianes.
const SWING := 0.30
const STRIKE := 0.16
## Halo de golpe: el destello ámbar del badajo contra el bronce.
const HALO := 300.0

var _pivot: Control            # cuelga del yugo, así que gira por ARRIBA
var _art: Control
var _halo: TextureRect
var _tremble: int = 0
var _strike: float = 0.0       # 1 justo al golpear, decae solo


func setup() -> BellView:
	size = SIZE
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# El pivote es el yugo: una campana gira por donde cuelga, no por su centro.
	_pivot = Control.new()
	_pivot.size = SIZE
	_pivot.pivot_offset = Vector2(SIZE.x / 2.0, 0.0)
	_pivot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pivot)

	_halo = TextureRect.new()
	_halo.texture = Vfx.dot_texture()
	_halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_halo.stretch_mode = TextureRect.STRETCH_SCALE
	_halo.size = Vector2.ONE * HALO
	_halo.position = Vector2(SIZE.x / 2.0 - HALO / 2.0, SIZE.y * 0.55 - HALO / 2.0)
	_halo.modulate = Color(SymTheme.ENERGY_YELLOW.r, SymTheme.ENERGY_YELLOW.g,
		SymTheme.ENERGY_YELLOW.b, 0.0)
	_halo.material = SymTheme.glow_material()
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pivot.add_child(_halo)

	_art = _build_art()
	_pivot.add_child(_art)
	return self


## La ilustración si está; si no, una campana dibujada, para que la mecánica se
## pueda ajustar sin esperar al arte.
func _build_art() -> Control:
	if ResourceLoader.exists(ART):
		var tr := TextureRect.new()
		tr.texture = load(ART)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size = SIZE
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return tr
	var host := Control.new()
	host.size = SIZE
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var poly := Polygon2D.new()
	var w := SIZE.x
	var h := SIZE.y
	poly.polygon = PackedVector2Array([
		Vector2(0.46, 0.10), Vector2(0.54, 0.10), Vector2(0.56, 0.26),
		Vector2(0.72, 0.52), Vector2(0.78, 0.74), Vector2(0.22, 0.74),
		Vector2(0.28, 0.52), Vector2(0.44, 0.26),
	])
	var scaled := PackedVector2Array()
	for p in poly.polygon:
		scaled.append(Vector2(p.x * w, p.y * h))
	poly.polygon = scaled
	poly.color = SymTheme.TEXT_LIGHT.darkened(0.55)
	host.add_child(poly)
	return host


## Cuánto queda para el golpe, de 0 (acaba de sonar) a 1 (está a punto). Lo pasa
## la pantalla desde el `Pulse`; la campana no lleva su propio reloj para que no
## puedan desincronizarse entre ellos.
func set_phase(k: float) -> void:
	var t := clampf(k, 0.0, 1.0)
	# Se ARMA durante el compás: sube despacio y cae de golpe. Esa asimetría es
	# todo el aviso — lo que se ve venir es la caída, no el sonido.
	var lean := -SWING * ease(t, 2.2)
	_pivot.rotation = lean + _strike * STRIKE
	_halo.modulate.a = _strike * 0.5
	# Torcida y apagada según tiembles: el castigo se ve en el objeto.
	var sick := float(clampi(_tremble, 0, Rhythm.TREMBLE_MAX)) / float(Rhythm.TREMBLE_MAX)
	_art.modulate = Color.WHITE.lerp(SymTheme.DMG_RED.darkened(0.2), sick * 0.55)
	_pivot.position.x = sick * 6.0 * sin(t * TAU * 3.0)


## El badajo. La campana da el golpe y suena; el resto de la pantalla no dice nada.
func toll() -> void:
	_strike = 1.0
	Sfx.play("energy", 0.34, -10.0)
	Vfx.ring(self, Vector2(SIZE.x / 2.0, SIZE.y * 0.6),
		SymTheme.ENERGY_YELLOW, 130.0, 0.28)


func set_tremble(stacks: int) -> void:
	_tremble = maxi(0, stacks)


func _process(delta: float) -> void:
	_strike = maxf(_strike - delta * 5.0, 0.0)
