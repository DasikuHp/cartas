class_name Sfx
extends Node
## Reproductor de efectos con pool. Cada clave lista candidatos y suena EL PRIMERO
## QUE EXISTE, así que un sonido nuevo entra con solo soltar el mp3 en su carpeta.
##
## Los sintetizados de relleno se BORRARON el 29 jul: sonaban a placeholder y un
## placeholder que se oye cien veces por combate hace más daño que el silencio.
## Una clave con la lista vacía simplemente no suena — a propósito, hasta que
## exista su grabación.
##
## Uso: Sfx.setup(root) una vez, luego Sfx.play("card_play") desde cualquier
## sitio. Si el bus "SFX" no existe cae a Master sin romperse.

const POOL_SIZE := 12
## Los mp3 GRABADOS, por carpeta. Cada clave del banco puede listar varios
## candidatos: se coge EL PRIMERO QUE EXISTE, así que un mp3 nuevo sustituye al
## sintetizado con solo soltarlo en su sitio, y si todavía no está, el juego
## sigue sonando con el viejo en vez de callarse.
const COMUN := "res://assets/sfx/comun/%s.mp3"
const LEPROSO := "res://assets/sfx/leproso/%s.mp3"
const BURGUES := "res://assets/sfx/burgues/%s.mp3"
const MAGO := "res://assets/sfx/mago/%s.mp3"
## Los tres puramente de interfaz salen de la librería Kenney (CC0) que ya vive
## en `assets/kenney/`: un clic y un roce de carta no tienen sabor, así que no
## chocan con lo orgánico del resto. Van en .ogg, que es como vienen.
const UI := "res://assets/sfx/comun/%s.ogg"

const BANK := {
	# --- interfaz y combate: el mp3 grabado manda, el sintetizado es la red ---
	"card_hover": [UI % "card_hover"],
	"card_pick": [UI % "card_pick"],
	"card_play": [COMUN % "carta_juega"],
	"card_draw": [COMUN % "carta_roba"],
	"card_reject": [COMUN % "sin_dedos"],
	"hit": [COMUN % "golpe"],
	"hit_hard": [COMUN % "golpe_fuerte", COMUN % "golpe"],
	"crit": [COMUN % "golpe_fuerte", COMUN % "golpe"],
	# --- LAS ARMAS DEL BESTIARIO ---
	"robo_enemigo": [COMUN % "robo_enemigo"],
	"sello_boca": [COMUN % "sello_boca"],
	"ritual": [COMUN % "ritual"],
	"tecla": [COMUN % "tecla"],
	"block": [COMUN % "bloqueo"],
	# SIN GRABACIÓN PROPIA TODAVÍA. En vez de callar o de meter un pitido de
	# librería, suena material del propio juego con el tono cambiado (ver PITCH):
	# se reconoce como del mismo mundo y se sustituye solo el día que llegue el
	# mp3 de verdad, porque ese irá el PRIMERO de la lista.
	"heal": [COMUN % "curar", LEPROSO % "membranas"],
	"power": [LEPROSO % "pudredumbre"],
	"pudredumbre": [LEPROSO % "pudredumbre"],
	"death": [COMUN % "muerte"],
	"symbiosis": [COMUN % "simbiosis", COMUN % "amalgama"],
	"milestone": [COMUN % "foil"],
	"energy": [COMUN % "energia", COMUN % "foil"],
	"turn_end": [COMUN % "carta_roba"],
	"victory": [COMUN % "dedos"],
	"defeat": [COMUN % "muerte"],
	"ui_click": [UI % "ui_click"],
	# --- los momentos estrella ---
	"amalgama": [COMUN % "amalgama"],
	"sacrificio": [COMUN % "sacrificio"],
	"sello": [COMUN % "sello"],
	"foil": [COMUN % "foil"],
	# --- LOS DEDOS ---
	"dedos": [COMUN % "dedos"],
	"compra": [COMUN % "compra"],
	"alquiler": [COMUN % "alquiler"],
	"sin_dedos": [COMUN % "sin_dedos"],
	# --- LA ORDALÍA ---
	"ordalia_cerco": [COMUN % "ordalia_cerco"],
	"ordalia_ok": [COMUN % "ordalia_ok"],
	"ordalia_fallo": [COMUN % "ordalia_fallo"],
	# --- EL LEPROSO, por familia ---
	"fam_fauces": [LEPROSO % "fauces", COMUN % "golpe"],
	"fam_caparazon": [LEPROSO % "caparazon"],
	"fam_glandulas": [LEPROSO % "glandulas"],
	"fam_membranas": [LEPROSO % "membranas"],
	"campana": [LEPROSO % "campana"],
	"lepra": [LEPROSO % "lepra"],
	"pustula": [LEPROSO % "pustula"],
	"vida_max": [LEPROSO % "vida_max", LEPROSO % "lepra"],
	# --- EL BURGUÉS ---
	"fam_contrato": [BURGUES % "contrato"],
	"fam_patrimonio": [BURGUES % "patrimonio"],
	"fam_interes": [BURGUES % "interes"],
	"fam_influencia": [BURGUES % "influencia"],
	"moneda_vuela": [BURGUES % "moneda_vuela"],
	"moneda_cara": [BURGUES % "moneda_cara"],
	"moneda_cruz": [BURGUES % "moneda_cruz"],
	"deuda": [BURGUES % "deuda"],
	"embargo": [BURGUES % "embargo"],
	"hipoteca": [BURGUES % "hipoteca"],
	# --- EL MAGO: lanzamiento e IMPACTO son sonidos distintos ---
	"cast_fuego": [MAGO % "explosion_fuego"],
	"cast_escarcha": [MAGO % "ice"],
	"cast_hierba": [MAGO % "zarza"],
	"cast_arcano": [MAGO % "sifon_arcano"],
	"impacto_fuego": [MAGO % "impacto_fuego", MAGO % "explosion_fuego"],
	"impacto_escarcha": [MAGO % "impacto_escarcha", MAGO % "ice"],
	"impacto_hierba": [MAGO % "impacto_hierba", MAGO % "zarza"],
	"impacto_arcano": [MAGO % "impacto_arcano", MAGO % "sifon_arcano"],
	"chispa": [MAGO % "chispa"],
	"luz": [MAGO % "light"],
	"aurora": [MAGO % "aurora_boreal"],
	"explosion": [MAGO % "explosion_fuego"],
	"grieta": [MAGO % "grieta", MAGO % "impacto_arcano"],
}

## TONO FIJO por clave, para los que todavía suenan con material prestado del
## propio juego: cambiar el tono es lo que hace que un sonido reconocible pase por
## otro distinto. Cuando llegue la grabación propia, se borra la línea y ya.
const PITCH := {
	"heal": 0.94,
	"symbiosis": 1.16,
	"energy": 1.28,
	"hit_hard": 0.82,
	"crit": 0.78,
	"vida_max": 0.86,
	"grieta": 1.22,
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
## Se cuelga del ÁRBOL RAÍZ, no de quien llama. Antes colgaba de la pantalla de
## combate, y como la sala del tutorial ES una pantalla de combate, el
## reproductor nacía dentro de ella: al salir del tutorial, la sala se liberaba y
## se lo llevaba puesto. El combate de verdad llamaba a `setup` en ese mismo
## frame, veía el nodo todavía vivo y no lo recreaba — así que la PRIMERA MANO DE
## LA PARTIDA se jugaba entera en silencio. Colgado de la raíz vive toda la
## sesión y sobrevive a cualquier cambio de pantalla.
##
## También se recrea si el nodo sigue existiendo pero ya está fuera del árbol o
## en cola de borrado: un nodo huérfano no reproduce nada y no avisa.
static func setup(root: Node) -> void:
	if _inst != null and is_instance_valid(_inst) 			and _inst.is_inside_tree() and not _inst.is_queued_for_deletion():
		return
	if _inst != null and is_instance_valid(_inst):
		_inst.queue_free()
	_inst = Sfx.new()
	_inst.name = "Sfx"
	var arbol := root.get_tree()
	if arbol != null and arbol.root != null:
		arbol.root.add_child.call_deferred(_inst)
	else:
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
	# El tono fijo del banco solo se aplica si quien llama no pidió uno concreto.
	if is_equal_approx(pitch, 1.0) and PITCH.has(key):
		pitch = float(PITCH[key])
	var options: Array = BANK.get(key, [])
	if options.is_empty() or _pool.is_empty():
		return
	# EL PRIMERO QUE EXISTE. La lista va del más propio al más genérico: el mp3
	# grabado manda, y el sintetizado de siempre queda de red.
	var path := ""
	for cand in options:
		if ResourceLoader.exists(String(cand)):
			path = String(cand)
			break
	if path == "":
		return
	var stream: AudioStream = _cache.get(path, null)
	if stream == null:
		stream = load(path)
		_cache[path] = stream
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = stream
	# Variación de tono para que la repetición no canse (salvo si la piden fija).
	p.pitch_scale = pitch if not is_equal_approx(pitch, 1.0) else _rng.randf_range(0.94, 1.06)
	p.volume_db = float(GAIN.get(key, 0.0)) + extra_db
	p.play()
