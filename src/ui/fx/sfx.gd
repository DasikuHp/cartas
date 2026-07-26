class_name Sfx
extends Node
## Reproductor de efectos con pool. Mapea nombres lógicos a los .ogg de Kenney
## (CC0) que ya estaban importados en el repo y sin usar.
##
## Uso: Sfx.setup(root) una vez, luego Sfx.play("card_play") desde cualquier
## sitio. Si el bus "SFX" no existe cae a Master sin romperse.

const POOL_SIZE := 12
const IFACE := "res://assets/kenney/interface-sounds/Audio/%s.ogg"
const UI := "res://assets/kenney/ui-audio/Audio/%s.ogg"

const BANK := {
	"card_hover": [UI % "rollover1", UI % "rollover2", UI % "rollover3"],
	"card_pick": [IFACE % "click_002", IFACE % "click_004"],
	"card_play": [IFACE % "drop_003", IFACE % "drop_004"],
	"card_draw": [IFACE % "scratch_001", IFACE % "scratch_003"],
	"card_reject": [IFACE % "error_005"],
	"hit": [IFACE % "glass_003", IFACE % "glass_005"],
	"block": [IFACE % "switch_004"],
	"heal": [IFACE % "confirmation_002"],
	"power": [IFACE % "pluck_001", IFACE % "pluck_002"],
	"death": [IFACE % "glitch_003"],
	"symbiosis": [IFACE % "bong_001"],
	"turn_end": [IFACE % "maximize_003"],
	"victory": [IFACE % "confirmation_004"],
	"defeat": [IFACE % "glitch_001"],
	"ui_click": [IFACE % "click_001"],
}

## Volumen relativo por familia de sonido, en dB. Los de UI van bajos para no
## competir con los impactos.
const GAIN := {
	"card_hover": -18.0,
	"card_pick": -10.0,
	"card_draw": -12.0,
	"ui_click": -10.0,
	"block": -4.0,
	"power": -6.0,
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
