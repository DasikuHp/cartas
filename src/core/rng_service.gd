class_name RngService
extends RefCounted
## Tres streams de RNG semillados e independientes (D5): la presentación jamás
## desincroniza la lógica. Estado serializable como String (64 bits no caben en float JSON).

## "ai" es el stream del CEREBRO enemigo (enemy_brain.gd). Va aparte de "combat"
## a propósito: si el bicho pensara con el mismo stream que baraja tu mazo, cada
## decisión suya te cambiaría las cartas que robas y el determinismo de los tests
## de barajado se caería al primer cambio de pesos.
const STREAMS: Array[String] = ["combat", "rewards", "presentation", "ai"]

var master_seed: int = 0
var _rngs: Dictionary = {}


static func create(p_master_seed: int) -> RngService:
	var s := RngService.new()
	s.master_seed = p_master_seed
	for stream in STREAMS:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(str(p_master_seed) + ":" + stream)
		s._rngs[stream] = rng
	return s


func randi_range(stream: String, from: int, to: int) -> int:
	return _stream(stream).randi_range(from, to)


func randf01(stream: String) -> float:
	return _stream(stream).randf()


func shuffle(stream: String, arr: Array) -> void:
	# Fisher-Yates con el stream indicado; in-place.
	var rng := _stream(stream)
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func pick(stream: String, arr: Array):
	assert(not arr.is_empty())
	return arr[_stream(stream).randi_range(0, arr.size() - 1)]


func to_dict() -> Dictionary:
	var out := {"master_seed": str(master_seed), "streams": {}}
	for stream in STREAMS:
		var rng: RandomNumberGenerator = _rngs[stream]
		out["streams"][stream] = {"seed": str(rng.seed), "state": str(rng.state)}
	return out


static func from_dict(d: Dictionary) -> RngService:
	var s := RngService.create(int(d.get("master_seed", "0")))
	var streams: Dictionary = d.get("streams", {})
	for stream in STREAMS:
		if streams.has(stream):
			var rng: RandomNumberGenerator = s._rngs[stream]
			rng.seed = int(streams[stream]["seed"])
			rng.state = int(streams[stream]["state"])
	return s


func _stream(stream: String) -> RandomNumberGenerator:
	assert(_rngs.has(stream), "stream RNG desconocido: " + stream)
	return _rngs[stream]
