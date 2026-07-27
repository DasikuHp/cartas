class_name Sfx
extends Node
## Reproductor de efectos con pool. Mapea nombres lógicos a los .ogg de Kenney
## (CC0) que ya estaban importados en el repo y sin usar.
##
## Uso: Sfx.setup(root) una vez, luego Sfx.play("card_play") desde cualquier
## sitio. Si el bus "SFX" no existe cae a Master sin romperse.

const POOL_SIZE := 12
const SFX := "res://assets/sfx/%s.wav"

## Banco sintetizado por scripts/gen_sfx.gd. Antes esto tiraba de los .ogg de
## interfaz de Kenney: un zarpazo contra una polilla sonaba a `glass_003`, un
## tintineo de cristal. Ahora cada sonido está hecho para lo que representa.
const BANK := {
	"card_hover": [SFX % "card_hover"],
	"card_pick": [SFX % "card_pick"],
	"card_play": [SFX % "card_play"],
	"card_draw": [SFX % "card_draw"],
	"card_reject": [SFX % "reject"],
	"hit": [SFX % "hit_soft"],
	"hit_hard": [SFX % "hit_hard"],
	"crit": [SFX % "crit"],
	"block": [SFX % "block"],
	"heal": [SFX % "heal"],
	"power": [SFX % "pudredumbre"],
	"pudredumbre": [SFX % "pudredumbre"],
	"death": [SFX % "death"],
	"symbiosis": [SFX % "symbiosis"],
	"milestone": [SFX % "milestone"],
	"energy": [SFX % "energy"],
	"turn_end": [SFX % "card_draw"],
	"victory": [SFX % "milestone"],
	"defeat": [SFX % "death"],
	"ui_click": [SFX % "card_pick"],
}

## Volumen relativo por familia, en dB. Los de interfaz van bajos para no
## competir con los impactos, que son los que tienen que pegar.
const GAIN := {
	"card_hover": -20.0,
	"card_pick": -13.0,
	"card_draw": -13.0,
	"ui_click": -13.0,
	"energy": -10.0,
	"block": -5.0,
	"power": -8.0,
	"pudredumbre": -8.0,
	"heal": -7.0,
	"hit": -2.0,
	"hit_hard": 0.0,
	"crit": 0.0,
	"milestone": -1.0,
}

static var _inst: Sfx = null

var _pool: Array[AudioStreamPlayer] = []
var _next: int = 0
var _cache: Dictionary = {}
var _rng := RandomNumberGenerator.new()


## Crea el reproductor global. Idempotente: llamarlo dos veces no duplica nada.
static func setup(root: Node) -> void:
	if _inst != null and is_instance_valid(_inst):
		return
	_inst = Sfx.new()
	_inst.name = "Sfx"
	root.add_child(_inst)


static func play(key: String, pitch: float = 1.0, extra_db: float = 0.0) -> void:
	if _inst == null or not is_instance_valid(_inst):
		return
	_inst._play(key, pitch, extra_db)


func _ready() -> void:
	_rng.randomize()
	var bus := _ensure_bus("SFX")
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = bus
		add_child(p)
		_pool.append(p)


## Crea el bus si falta, en vez de guardar un default_bus_layout.tres a mano.
func _ensure_bus(name: String) -> String:
	if AudioServer.get_bus_index(name) >= 0:
		return name
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, name)
	AudioServer.set_bus_send(idx, "Master")
	return name


func _play(key: String, pitch: float, extra_db: float) -> void:
	var options: Array = BANK.get(key, [])
	if options.is_empty() or _pool.is_empty():
		return
	var path: String = options[_rng.randi_range(0, options.size() - 1)]
	var stream: AudioStream = _cache.get(path, null)
	if stream == null:
		if not ResourceLoader.exists(path):
			return
		stream = load(path)
		_cache[path] = stream
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = stream
	# Variación de tono para que la repetición no canse (salvo si la piden fija).
	p.pitch_scale = pitch if not is_equal_approx(pitch, 1.0) else _rng.randf_range(0.94, 1.06)
	p.volume_db = float(GAIN.get(key, 0.0)) + extra_db
	p.play()
