class_name HandCursor
extends Control
## Tu mano ES el cursor. Se oculta el puntero del sistema y esta mano lo
## sustituye: persigue al ratón con retraso, se inclina según la velocidad a la
## que la mueves, respira, y cambia de pose según lo que estás haciendo.
##
## Los números de seguimiento e inclinación NO son inventados: son los mismos
## que ya usan las cartas (TweenKit.CARD_FOLLOW_SPEED = 22, CARD_ROT_SPEED = 12),
## medidos sobre referencia real. Que la mano y las cartas compartan velocidad es
## justo lo que hace que no se sienta que una arrastra a la otra.

signal pose_changed(pose: String)

## Altura en pantalla de la mano. El ancho lo decide el aspecto de cada textura:
## las imágenes están recortadas al contenido y son verticales (mano + muñeca),
## así que forzarlas a un cuadro cuadrado las dejaba diminutas.
const HEIGHT := 470.0
const DIR := "res://assets/hands/%s_%s.png"

## Poses y su "punta" en coordenadas normalizadas de la textura: el punto que
## queda exactamente bajo el ratón, y que es TAMBIÉN el centro de rotación y
## escala — así la mano pivota desde el dedo y no desde su centro.
##
## UN BLOQUE POR PERSONAJE, y no es opcional: cada punta está medida sobre el
## recorte concreto de ese PNG, y cada personaje tiene su propio encuadre. Las
## puntas del leproso puestas sobre las manos del burgués despegan la mano del
## cursor — no hay números "compartibles".
##
## Leproso: las tres primeras se redibujaron el 27 jul (mano de hueso y verrugas)
## y sus puntas están medidas sobre el recorte NUEVO; `pinch` agarra por la
## esquina de arriba a la izquierda, no por el centro, así que esos números no
## deben "corregirse" hacia los antiguos.
const POSES := {
	"leproso": {
		"point": Vector2(0.348, 0.018),  # yema del índice — estado por defecto
		"pinch": Vector2(0.09, 0.09),    # donde pulgar e índice se tocan: ahí cuelga la carta
		"flip": Vector2(0.50, 0.015),    # yema del corazón — DAÑO
		"ok": Vector2(0.56, 0.017),      # la uña más alta — DEFENSA
		# Gestos POR EFECTO, solo para lo que la actitud no sabe decir. Cada uno trae
		# su estado DENTRO del dibujo: el veneno no es un tinte por código, es una
		# mano distinta, con la carne agrietada y verde.
		"drip": Vector2(0.46, 0.03),     # goteo verde — veneno
		"offer": Vector2(0.46, 0.06),    # cuenco hacia arriba — curación
		"fist": Vector2(0.46, 0.03),     # puño — energía
		"graft": Vector2(0.46, 0.02),    # dedos anudados — fusión
	},
	# EL MAGO: solo las 4 básicas — su mazo llega más adelante y sus gestos
	# temáticos (fuego, escarcha, hierba) los pedirá el mazo cuando exista.
	# Medidas con scripts/hand_poses_shots.gd, como todas.
	"mago": {
		"point": Vector2(0.355, 0.052),  # yema del índice (garra)
		"pinch": Vector2(0.16, 0.13),    # donde se tocan las dos garras
		"flip": Vector2(0.554, 0.037),   # yema del corazón — DAÑO
		"ok": Vector2(0.472, 0.046),     # el dedo más alto del abanico — DEFENSA
		# Los CAST por elemento llegan con el arte: el sprite solo se monta si
		# su PNG existe, y estas puntas se medirán entonces con el harness.
		# Cada elemento son DOS frames encadenados: nace en la palma (cast_X) y
		# crece/suelta (cast_X_2). El arcano no viaja: su glifo gira en la mano.
		# Punta = el píxel opaco más alto del recorte (garra o cresta del
		# elemento), medido con measure_tips y verificado con el harness.
		"cast_fuego": Vector2(0.421, 0.010),
		"cast_fuego_2": Vector2(0.499, 0.0),
		"cast_escarcha": Vector2(0.472, 0.011),
		# escarcha_2: el píxel más alto es un copo suelto a la derecha; la punta
		# se ancla a la cresta del dedo corazón, no al copo.
		"cast_escarcha_2": Vector2(0.46, 0.012),
		"cast_hierba": Vector2(0.417, 0.010),
		"cast_hierba_2": Vector2(0.489, 0.009),
		"cast_arcano": Vector2(0.480, 0.012),
		"cast_arcano_2": Vector2(0.474, 0.011),
		# El _3 es el DISPARO: el puñetazo del slime lanza el hechizo. Se pone
		# por código al nacer el proyectil, no por la cadena.
		"cast_fuego_3": Vector2(0.333, 0.0),
		"cast_escarcha_3": Vector2(0.315, 0.0),
		"cast_hierba_3": Vector2(0.5, 0.01),
		# Fusiones: un cast por PAR de familias, en el orden de FAM_ORDER.
		"cast_fuego_escarcha": Vector2(0.604, 0.008),
		"cast_fuego_hierba": Vector2(0.484, 0.010),
		"cast_escarcha_hierba": Vector2(0.518, 0.028),
	},
	# Medidas con scripts/hand_poses_shots.gd: captura cada pose con una cruz en
	# el punto del ratón y se corrige hasta que la yema cae en la cruz.
	"burgues": {
		"point": Vector2(0.386, 0.038),  # yema del índice
		"pinch": Vector2(0.193, 0.077),  # donde se tocan pulgar e índice
		"flip": Vector2(0.227, 0.024),   # yema del corazón — DAÑO
		"ok": Vector2(0.603, 0.057),     # el dedo más alto del abanico — DEFENSA
		# La punta de `coin` es la YEMA, no la moneda: la moneda gira por encima
		# del dedo y es lo que sube el borde superior del recorte, por eso este
		# 0.22 no se parece al ~0.03 de las demás y no debe "corregirse".
		"coin": Vector2(0.372, 0.223),   # moneda girando sobre el índice — lanzar
		"catch": Vector2(0.50, 0.04),    # puño cerrado, luz dorada — la espera
		"rub": Vector2(0.466, 0.064),    # frotar los dedos — dinero
		"palm": Vector2(0.465, 0.052),   # palma pidiendo — cobrar
	},
}

## Qué gesto le toca a cada operación de carta, POR PERSONAJE. El orden importa:
## una carta que hace varias cosas se lee por la PRIMERA que aparece aquí.
##
## DAÑO y BLOQUEO no están: los dice la ACTITUD —la peineta y el OK—, que es lo
## que el jugador ya sabe leer. En el leproso la tabla crece por TEMA (veneno,
## espinas…); en el burgués crece por lo que el dinero SABE hacer: pagar deuda
## frota los dedos, cobrar (robo/energía) pide con la palma. La TIRADA no está
## aquí: dispara la cadena coin → catch y su actitud la pone la moneda al caer.
const EFFECT_POSE := {
	"leproso": [
		["pudredumbre", "drip"],
		["heal", "offer"],
		["energy", "fist"],
	],
	"burgues": [
		["pay_debt", "rub"],
		["draw", "palm"],
		["energy", "palm"],
	],
}
## Orden canónico de familias del mago: fija el nombre del cast de cada fusión
## (cast_fuego_escarcha, nunca cast_escarcha_fuego).
const FAM_ORDER := ["fuego", "escarcha", "hierba", "arcano"]
const CROSSFADE := 0.09
## Cadena de poses pendiente tras la actual (coin → catch → …): cada una aguanta
## su POSE_HOLD y cae a la siguiente. Generaliza el `then` de dos pasos.
var _chain: Array = []
const POSE_HOLD := 0.55            # cuánto se queda una pose reactiva antes de volver
## Encaje de golpe: cuánto se va la mano y cuánto gira en cada impacto. El primer
## golpe de una carta ya lo cuenta el gesto; estos son los SIGUIENTES.
const JAB_PX := 26.0
const JAB_ROT := 0.20
const JAB_DECAY := 9.0

var character: String = "leproso"
var pose: String = "point"
## Fija la mano en un punto e ignora el ratón. Solo para los harness de captura:
## Input.warp_mouse() no funciona en un script de SceneTree sin foco de ventana,
## así que las capturas no eran reproducibles.
var override_target: Variant = null

var _sprites: Dictionary = {}      # pose -> Control (TextureRect o placeholder)
var _pivot: Control                # contenedor que escala/rota; la mano vive dentro
var _target: Vector2 = Vector2.ZERO
var _last_x: float = 0.0
var _breath: float = 0.0
var _hold: float = 0.0
var _squash: float = 0.0
## A qué pose cae esta cuando se le acabe el aguante. Es lo que encadena el gesto
## de EFECTO (garra, goteo…) con la ACTITUD de siempre (peineta, OK): primero
## enseña qué ha hecho, después qué opina.
var _next_pose: String = ""
var _jab: float = 0.0              # impulso del último golpe encajado
var _jab_dir: float = 1.0
## Inclinación por velocidad, GUARDADA APARTE de la rotación del pivote.
##
## Antes el jab se sumaba directamente a `_pivot.rotation`, y esa misma rotación
## era el punto de partida del amortiguado del frame siguiente: el tirón se
## realimentaba a sí mismo. En equilibrio la mano se quedaba en
## `JAB_ROT / (CARD_ROT_SPEED * delta)` radianes — 57° a 60 fps y 138° a 144, o
## sea la vuelta entera cuanto mejor fuera tu máquina. Teniendo el tilt en su
## propia variable, la rotación es siempre tilt + jab y no puede acumularse.
var _tilt: float = 0.0


func setup(p_character: String = "leproso") -> HandCursor:
	character = p_character
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	z_index = 250
	# El pivote es un punto: cada sprite se desplaza para que su "punta" caiga
	# en (0,0), así rotar y escalar el pivote gira la mano desde el dedo.
	_pivot = Control.new()
	_pivot.size = Vector2.ZERO
	_pivot.pivot_offset = Vector2.ZERO
	_pivot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pivot)
	for name in POSES[character]:
		# Los gestos por efecto solo existen si su PNG existe. Sin esto saldría el
		# polígono de desarrollo en medio de una partida con arte real.
		if name in ["point", "pinch", "flip", "ok"] or ResourceLoader.exists(DIR % [character, name]):
			_sprites[name] = _build_pose(name)
	_apply_visibility(pose, true)
	return self


func _ready() -> void:
	# get_global_mouse_position() necesita viewport: no se puede llamar en setup(),
	# que corre antes de entrar al árbol.
	_target = get_global_mouse_position()
	position = _target
	_last_x = position.x


func _build_pose(name: String) -> Control:
	var path := DIR % [character, name]
	var node: Control
	var dim := Vector2(HEIGHT * 0.36, HEIGHT)
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path)
		# El ancho sale del aspecto real de la textura recortada.
		dim = Vector2(HEIGHT * float(tex.get_width()) / float(tex.get_height()), HEIGHT)
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.size = dim
		node = tr
	else:
		# El arte todavía no está: silueta provisional para poder ajustar el TACTO
		# antes de tener las imágenes. Se sustituye sola cuando aparezcan.
		node = _placeholder(name, dim)
	# Desplazamiento para que la punta de la pose quede en el origen del pivote.
	node.position = -(POSES[character][name] as Vector2) * dim
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.modulate.a = 0.0
	_pivot.add_child(node)
	return node


## Silueta poligonal mínima, distinta por pose, solo para desarrollo.
func _placeholder(name: String, dim: Vector2) -> Control:
	var poly := Polygon2D.new()
	var w := dim.x
	var h := dim.y
	var pts := PackedVector2Array()
	match name:
		"point":
			pts = PackedVector2Array([
				Vector2(0.38, 0.02), Vector2(0.46, 0.02), Vector2(0.48, 0.42),
				Vector2(0.66, 0.46), Vector2(0.72, 0.62), Vector2(0.70, 1.0),
				Vector2(0.24, 1.0), Vector2(0.22, 0.56), Vector2(0.34, 0.44)])
		"pinch":
			pts = PackedVector2Array([
				Vector2(0.40, 0.06), Vector2(0.52, 0.10), Vector2(0.46, 0.26),
				Vector2(0.66, 0.44), Vector2(0.72, 0.64), Vector2(0.70, 1.0),
				Vector2(0.24, 1.0), Vector2(0.22, 0.54), Vector2(0.34, 0.30)])
		"flip":
			pts = PackedVector2Array([
				Vector2(0.46, 0.02), Vector2(0.55, 0.02), Vector2(0.58, 0.48),
				Vector2(0.72, 0.60), Vector2(0.70, 1.0), Vector2(0.26, 1.0),
				Vector2(0.24, 0.58), Vector2(0.42, 0.48)])
		_:
			pts = PackedVector2Array([
				Vector2(0.42, 0.08), Vector2(0.56, 0.16), Vector2(0.50, 0.30),
				Vector2(0.36, 0.24), Vector2(0.34, 0.44), Vector2(0.70, 0.56),
				Vector2(0.70, 1.0), Vector2(0.24, 1.0), Vector2(0.22, 0.50)])
	var scaled := PackedVector2Array()
	for p in pts:
		scaled.append(Vector2(p.x * w, p.y * h))
	poly.polygon = scaled
	poly.color = SymTheme.SURFACE.lightened(0.12)
	var host := Control.new()
	host.size = dim
	host.add_child(poly)
	return host


# --- Poses -------------------------------------------------------------------

## Cambia de pose. `hold` la mantiene un momento; `then` es a qué pose cae después
## en vez de volver directamente a "point". `keep_chain` es solo para el avance
## interno de una cadena: cualquier gesto externo la cancela — un gesto nuevo
## manda sobre la secuencia pendiente.
func set_pose(name: String, hold: bool = false, then: String = "", keep_chain: bool = false) -> void:
	if not keep_chain:
		_chain.clear()
	if not _sprites.has(name) or name == pose:
		if hold:
			_hold = POSE_HOLD
			_next_pose = then
		return
	_next_pose = then
	var prev := pose
	pose = name
	_hold = POSE_HOLD if hold else 0.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_sprites[prev], "modulate:a", 0.0, CROSSFADE)
	tw.tween_property(_sprites[name], "modulate:a", 1.0, CROSSFADE)
	# Un golpe seco al cambiar: es lo que hace que el gesto se sienta hecho y no
	# interpolado.
	_squash = 1.0
	pose_changed.emit(name)


## Cadena de gestos: cada uno aguanta su POSE_HOLD y cae al siguiente. Es la
## secuencia de la apuesta —coin (lanza) → catch (la espera)—; el resultado lo
## pone quien lo sabe: la moneda al aterrizar.
func set_pose_chain(poses: Array) -> void:
	if poses.is_empty():
		return
	set_pose(String(poses[0]), true)
	_chain = poses.slice(1)


## Pose reactiva según la carta jugada. Van los DOS juegos de gestos, encadenados:
## primero el gesto del EFECTO —qué acaba de hacer la mano— y al soltarlo cae en la
## ACTITUD de siempre —qué opina de haberlo hecho—, la peineta tras pegar y el OK
## tras protegerse. Esa pareja es la lectura básica y no la sustituye nadie.
##
## El veneno se mira por el PODER, no por la operación: `apply_power` también pone
## fuerza o espinas, y la mano verde solo tiene sentido cuando lo que sale de ella
## es veneno. Y se mira TODA la carta, simbiosis incluida: una carta que solo echa
## veneno cuando encadena sigue siendo una carta de veneno, y la mano tiene que
## decirlo igual — si no, el gesto miente justo en el turno que importa.
func react_to_card(db: Db, card: CardInstance) -> void:
	var ops := {}
	var effs: Array = card.effective_effects(db).duplicate()
	for block in card.effective_symbiosis(db):
		effs.append_array(block.get("effects", []) as Array)
	# La TIRADA manda sobre todo: lanza la cadena coin → catch y la actitud la
	# pone la moneda al caer (flip_resolved), no esta función — decidirla aquí
	# sería amañar el resultado antes de tirarlo.
	for eff in effs:
		if String(eff.get("op", "")) == "flip" \
				and _sprites.has("coin") and _sprites.has("catch"):
			set_pose_chain(["coin", "catch"])
			return
	# El resto de ops se miran APLANADAS: lo que la carta puede hacer, gane o
	# pierda, cuenta para el gesto.
	for eff in CombatEngine.flatten_effects(effs):
		var op := String(eff.get("op", ""))
		ops[op] = true
		if op == "apply_power" and String(eff.get("power", "")) == "pudredumbre":
			ops["pudredumbre"] = true
	# La ACTITUD la marca lo que la carta hace DE VERDAD al jugarla, no lo que
	# haría si encadenase: el daño condicional no saca la peineta.
	ops["damage"] = false
	for eff in card.effective_effects(db):
		if String(eff.get("op", "")) == "damage":
			ops["damage"] = true
	var attitude := "flip" if ops["damage"] else "ok"
	# EL MAGO fusionado lanza el hechizo del PAR: la mano de la fusión existe por
	# pareja de familias (fuego+escarcha…), en el orden canónico de FAM_ORDER.
	if character == "mago" and card.is_hybrid():
		var fams: Array = card.effective_families(db).duplicate()
		fams.sort_custom(func(a, b): return FAM_ORDER.find(String(a)) < FAM_ORDER.find(String(b)))
		var pair := "cast_" + String(fams[0])
		if fams.size() > 1 and fams[1] != fams[0]:
			pair += "_" + String(fams[1])
		if _sprites.has(pair):
			set_pose(pair, true, attitude)
			return
	# Lo nacido de una fusión saca el injerto, que es lo único que solo pasa ahí.
	if card.is_hybrid() and _sprites.has("graft"):
		set_pose("graft", true, attitude)
		return
	# EL MAGO lanza por ELEMENTO: la familia de la carta elige la mano de cast
	# (cuando su PNG exista); el proyectil y el impacto hacen el resto.
	if character == "mago" and not card.is_hybrid():
		var cast := "cast_" + db.card(card.template_id).family
		if _sprites.has(cast):
			# Dos frames encadenados: el elemento nace (cast_X) y crece/suelta
			# (cast_X_2). La ACTITUD no va aquí: la pone el combate cuando el
			# proyectil IMPACTA — igual que la moneda la pone al caer.
			if _sprites.has(cast + "_2"):
				set_pose_chain([cast, cast + "_2"])
			else:
				set_pose(cast, true, attitude)
			return
	for entry in EFFECT_POSE.get(character, []):
		if ops.has(entry[0]) and _sprites.has(entry[1]):
			set_pose(entry[1], true, attitude)
			return
	# Sin arte del gesto todavía, la actitud va sola.
	set_pose(attitude, true)


## ENCAJE DE GOLPE. Una carta de dos impactos tiene que verse como DOS: el gesto
## solo se hace una vez, así que a partir del segundo la mano da un tirón seco que
## alterna de lado. Sin esto un multigolpe se lee igual que un golpe.
func jab(index: int = 0) -> void:
	if index <= 0:
		return
	_jab = 1.0
	_jab_dir = -1.0 if index % 2 == 0 else 1.0
	_squash = maxf(_squash, 0.8)
	# Y se rearma el aguante: la pose no se cae a mitad de una ráfaga.
	if _hold > 0.0:
		_hold = POSE_HOLD


## Un pinchazo de escala. Lo dispara lo que pasa en la mesa —el altar al arder—,
## no un reloj: la mano acusa los golpes, no los cuenta.
func punch(strength: float = 0.5) -> void:
	_squash = maxf(_squash, clampf(strength, 0.0, 1.0) * 0.6)


func _apply_visibility(name: String, instant: bool) -> void:
	for n in _sprites:
		var a := 1.0 if n == name else 0.0
		if instant:
			(_sprites[n] as Control).modulate.a = a


# --- Movimiento --------------------------------------------------------------

func _process(delta: float) -> void:
	_target = override_target if override_target != null else get_global_mouse_position()
	position = TweenKit.damp(position, _target, TweenKit.CARD_FOLLOW_SPEED, delta)

	# Inclinación derivada de la VELOCIDAD, igual que las cartas: la mano ondea
	# al moverla rápido y se endereza sola al parar.
	var max_rot := deg_to_rad(TweenKit.CARD_ROT_MAX_DEG * 0.7)
	var desired := 0.0
	# Con el ratón fuera de la ventana el sistema deja de dar posiciones buenas, y
	# el salto al volver a entrar se lee como un latigazo. Fuera, la mano se
	# endereza; no adivina.
	if override_target != null or get_viewport_rect().has_point(_target):
		desired = clampf(
			(position.x - _last_x) * TweenKit.CARD_ROT_FACTOR * -0.05,
			-max_rot, max_rot)
	_tilt = TweenKit.damp(_tilt, desired, TweenKit.CARD_ROT_SPEED, delta)
	_last_x = position.x

	# Las poses reactivas (peineta, OK) se sostienen un momento y se deshacen
	# solas: el gesto es una reacción, no un estado.
	if _hold > 0.0:
		_hold -= delta
		if _hold <= 0.0:
			if not _chain.is_empty():
				var link := String(_chain.pop_front())
				set_pose(link, true, "", true)
			elif _next_pose != "" and _next_pose != pose:
				var nxt := _next_pose
				_next_pose = ""
				set_pose(nxt, true)
			elif pose != "point":
				_next_pose = ""
				set_pose("point")

	# Respiración + el golpe de la pose, compuestos sobre la misma escala.
	_breath += delta
	var b := 1.0 + sin(_breath * TAU / TweenKit.BREATH_PERIOD) * TweenKit.BREATH_AMOUNT
	_squash = maxf(_squash - delta * 5.0, 0.0)
	var s := 1.0 + _squash * 0.16
	_pivot.scale = Vector2(b * s, (2.0 - b) * s)

	# Encaje del golpe: se va de lado y gira, y vuelve solo. La rotación se COMPONE
	# —tilt más jab—, nunca se acumula sobre la del frame anterior.
	_jab = maxf(_jab - delta * JAB_DECAY, 0.0)
	var kick := Vector2.ZERO
	if _jab > 0.0:
		kick = Vector2(_jab_dir * JAB_PX * _jab, -JAB_PX * 0.4 * _jab)
	_pivot.rotation = _tilt + _jab_dir * JAB_ROT * _jab
	if _pivot.position != kick:
		_pivot.position = kick


func _notification(what: int) -> void:
	# El puntero del sistema estorba: la mano lo sustituye.
	if what == NOTIFICATION_ENTER_TREE:
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	elif what == NOTIFICATION_EXIT_TREE:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
