class_name RunState
extends RefCounted
## Esqueleto de run: consume la secuencia de encounters.json, mantiene el deck
## maestro y el HP persistente. El botín post-combate
## Todo lo aleatorio
## de la run usa el stream "rewards" — el combate usa "combat".

const BASE_HP: int = 60
const REST_HEAL: int = 20
## Lo que te cura cerrar una vuelta de la espiral. Menos que una hoguera larga a
## propósito: la vuelta siguiente no arranca en limpio.
const CYCLE_HEAL: int = 25

## ────────────────────────── LOS DEDOS ──────────────────────────
## La moneda del juego. El alquiler NO lo paga el mazo entero: lo pagan las
## cartas PRESTADAS y solo ellas.
##
## Empiezas con tres cartas que el tendero te fía —ataque, defensa y robo— y por
## esas tres te reclama cada ronda. Si le pides más (hasta tres por visita), cada
## una suma a la cuenta. Lo que COMPRAS con dedos es tuyo y no paga nada.
##
## Por qué así y no por mazo entero: castigar cada carta del mazo penalizaba
## también lo que te habías ganado, y volvía el juego avaro. Cobrar solo lo fiado
## deja la decisión donde tiene que estar — pedir prestado es cómodo hoy y caro
## cada ronda a partir de mañana.
const ALQUILER_POR_CARTA: int = 10
## Cuántas te fía el tendero de una vez.
const PRESTAMO_MAX_CARTAS: int = 3
## Lo que paga cada tipo de enfrentamiento, antes de multiplicadores.
const BOTIN := {"combat": 80, "elite": 140, "boss": 220, "rest": 0}
## SIN QUE TE TOQUEN, EL DOBLE. Y encadenar combates limpios sube más, hasta el
## tope: es la curva de maestría del jugador, el espejo de lo que el bestiario
## aprende de él. Recibir un solo punto de daño la rompe entera.
const NO_HIT_MULT: float = 2.0
const NO_HIT_RACHA: float = 0.5
const NO_HIT_TOPE: float = 4.0
## Precios de tienda por peldaño, y el sello justo por debajo del peldaño 2.
## Todos se DUPLICAN por vuelta de la espiral: vuelta 1 son 50/100/150, vuelta 2
## son 100/200/300.
const PRECIO_TIER := {1: 50, 2: 100, 3: 150, 4: 240, 5: 360}
const PRECIO_SELLO: int = 70
## PEDIR PRESTADO. Si no te llega para un peldaño 2 o 3, te lo llevas igual y te
## queda una deuda. La deuda no es un préstamo blando: crece cada ronda y mientras
## la tengas la tienda no te vende nada.
const PRESTAMO := {2: 20, 3: 30, 4: 50, 5: 80}
const DEUDA_INTERES: float = 0.5
## MAZO 1 — el mazo con el que arranca el leproso.
##
## Diez cartas, y las CUATRO familias representadas desde el primer turno. No es
## un detalle de sabor: el altar y la cámara autoran por par ordenado de familias
## (`data/fusion_archetypes.json`), así que un mazo de dos familias dejaría fuera
## la mayor parte del sistema hasta bien entrado el acto. Con estas diez, todas
## las combinaciones son alcanzables ya en el primer combate.
##
## Los ids NO se renombran: los tienen escritos `test_combat.gd` y los tests de
## fusión.
##
##   4x Dentellada  (fauces)      el golpe seco, la columna del mazo
##   3x Vendas      (caparazón)   el bloqueo, y el otro lado de todo tenedor
##   1x Muñones     (fauces)      multigolpe: enseña que dos golpes != un golpe
##   1x Socorro     (membranas)   robo: la mano que pide ayuda
##   1x Miasma      (glándulas)   veneno: la cuarta familia, y el arranque de la
##                                vía podrida
const STARTER: Array = [
	"card_zarpazo", "card_zarpazo", "card_zarpazo", "card_zarpazo",
	"card_caparazon", "card_caparazon", "card_caparazon",
	"card_mordisco_doble", "card_secrecion", "card_esporas",
]
## MAZO 2 — el del burgués, mismo esqueleto: cuatro familias desde el turno 1 y
## la MONEDA en la mano inicial (Cara o Cruz es al burgués lo que Miasma al
## leproso: la cuarta ranura y el arranque de su vía).
const STARTER_BURGUES: Array = [
	"card_letra_cambio", "card_letra_cambio", "card_letra_cambio", "card_letra_cambio",
	"card_aval", "card_aval", "card_aval",
	"card_doble_cobro", "card_soborno", "card_cara_o_cruz",
]
## MAZO 3 — el del mago: cuatro elementos desde el turno 1, con la Zarza como
## cuarta ranura (enredo) igual que Miasma metía el veneno.
const STARTER_MAGO: Array = [
	"card_chispazo", "card_chispazo", "card_chispazo", "card_chispazo",
	"card_muro_escarcha", "card_muro_escarcha", "card_muro_escarcha",
	"card_doble_llama", "card_sifon", "card_zarza",
]
## Qué mazo (campo `deck` de las plantillas) juega cada personaje.
const CHARACTER_DECK := {"leproso": "leproso", "burgues": "coinflip", "mago": "mago"}

var db: Db
var rng: RngService
var master_seed: int = 0
## Qué mano juega esta run — el personaje elegido en el menú. Decide el juego de
## PNGs y el bloque de puntas de HandCursor.POSES. El mazo de arranque sigue
## siendo STARTER para todos hasta que exista el mazo 2.
var character: String = "leproso"
var deck: Array = []             # CardInstance
var player_hp: int = BASE_HP
var player_max_hp: int = BASE_HP
var encounter_index: int = 0
## LA ESPIRAL. Ganar el acto no acaba la run: la reinicia una vuelta más abajo,
## con el mazo y la criatura que traes. Empieza en 1 y no tiene techo — sólo se
## sale muriendo.
var cycle: int = 1
var next_uid: int = 1
var plasma: int = 0              # recurso de fusión (§4.1): solo lo pagan élite/jefe
## Los DEDOS que llevas encima, lo que DEBES, y cuántos combates seguidos llevas
## sin que te toquen.
var dedos: int = 0
var deuda: int = 0
var no_hit_streak: int = 0
## Amalgamar cierra la tienda esa ronda: o forjas con lo que tienes, o compras.
## Nunca las dos. Es lo que hace que cada ronda sea una decisión y no una lista.
var tienda_cerrada: bool = false
## EL TENDERO YA TE DESPACHÓ. Se pone al cerrar el trato y sobrevive al guardado:
## el tipo se queda tumbado con las dos peinetas hasta la ronda siguiente, y no
## vuelve a ofrecerte nada aunque salgas al menú y entres otra vez.
var tendero_cerrado: bool = false
## MECÁNICAS YA EXPLICADAS. Un bicho solo se agita pidiendo atención la primera
## vez que saca un arma que no has visto; lo que ya te contaron no vuelve a dar
## la lata. Va en el guardado porque el aprendizaje es de la run, no del combate.
var mecanicas_vistas: Array = []
var defeated: bool = false

## Las TRES VÍAS de recompensa tras un enfrentamiento. Ya no se coge "lo que
## quieras" ni se puede renunciar al botín: eliges UNA vía y, dentro de ella, UNA
## cosa. Esa es toda la presión del bucle — cada victoria te obliga a decidir en
## qué crece la run, y las tres crecen en direcciones distintas.
##
##   ESTADÍSTICAS  lo cosechado del bicho (partes, §1: el bestiario es la tienda)
##                 y SELLOS para pegar a una carta. Mejora permanente del cuerpo.
##   CARTAS        tres cartas del pool, ya MEJORADAS. Mejora del mazo por volumen.
##   AMALGAMA      un plasma y la cámara abierta: gastas DOS cartas para forjar
##                 una. Es la única vía que hace el mazo más pequeño y más raro.
const ROUTE_STATS := "estadisticas"
const ROUTE_CARDS := "cartas"
const ROUTE_AMALGAM := "amalgama"
const ROUTES: Array = [ROUTE_STATS, ROUTE_CARDS, ROUTE_AMALGAM]
const ROUTE_OPTIONS := 3
## Cuántos sellos se ofrecen. Dos, no tres: sin las partes la vía se quedó corta
## y tres sellos seguidos eran demasiada permanencia por combate.
const SEAL_OPTIONS := 2

var pending_routes: Dictionary = {}   # vía -> Array de opciones

## GRIMORIO — qué fusiones has forjado ya. Solo las HECHAS: no es un catálogo de
## lo posible (eso sería un manual de instrucciones), es el registro de lo que
## has descubierto tú. Y sirve para avisar cuando estás a punto de repetir.
var grimoire: Dictionary = {}         # "id_a>id_b" -> {name, count, kind}


static func start_new(p_db: Db, p_master_seed: int, p_character: String = "leproso") -> RunState:
	var run := RunState.new()
	run.db = p_db
	run.master_seed = p_master_seed
	run.character = p_character
	run.rng = RngService.create(p_master_seed)
	var starter: Array = STARTER
	if p_character == "burgues":
		starter = STARTER_BURGUES
	elif p_character == "mago":
		starter = STARTER_MAGO
	# TRES VAN FIADAS: el ataque, la defensa y el robo. Son las que el tendero te
	# presta al empezar y las únicas por las que cobra alquiler hasta que le pidas
	# más; el resto del mazo de arranque es tuyo.
	#
	# Se marca UNA DE CADA CLASE y no las tres primeras del array: las tres
	# primeras son tres copias del mismo ataque, y el contrato del tutorial enseña
	# precisamente esas tres cartas distintas. Que lo que se explica y lo que se
	# cobra sean lo mismo.
	var pendientes: Array = ["ataque", "defensa", "robo"]
	for id in starter:
		var ci := CardInstance.create(String(id), run.next_uid)
		var clase := _clase_basica(p_db, String(id))
		if pendientes.has(clase):
			ci.prestada = true
			pendientes.erase(clase)
		run.deck.append(ci)
		run.next_uid += 1
	return run


## Qué papel juega una carta del mazo de arranque. Sirve para marcar las fiadas y
## para que el tutorial enseñe exactamente esas tres.
static func _clase_basica(p_db: Db, id: String) -> String:
	var t := p_db.card(id)
	if t == null:
		return ""
	if t.type == "attack":
		return "ataque"
	if t.text.begins_with("Roba"):
		return "robo"
	if t.text.begins_with("Gana") and t.text.contains("bloqueo"):
		return "defensa"
	return ""


## LAS REGLAS DE LA ESPIRAL. Cada vuelta añade UNA regla nueva, y las reglas no
## son números más gordos: son cosas que antes no pasaban. Ese es el punto —
## bajar otra vez tiene que sentirse distinto, no más largo.
##
## De la vuelta 6 en adelante ya no hay reglas nuevas que inventar sin repetirse,
## así que empieza la HOSTILIDAD: los bichos van creciendo. Se dice aquí en claro
## porque es la parte honesta y aburrida del "sin fin".
const CYCLE_RULES: Array = [
	{"id": "vigilia", "name": "LA VIGILIA",
		"desc": "Cada combate empieza con una ordalía encima."},
	{"id": "enjambre", "name": "EL ENJAMBRE",
		"desc": "Los combates normales vienen de dos en dos."},
	{"id": "mordaza", "name": "LA MORDAZA",
		"desc": "Entras a cada combate con un tipo de carta sellado."},
	{"id": "usura", "name": "LA USURA",
		"desc": "Robas una carta menos cada turno."},
]


## Qué reglas están activas en la vuelta actual: se acumulan, una por vuelta.
func cycle_rules() -> Array:
	var out: Array = []
	for i in mini(cycle - 1, CYCLE_RULES.size()):
		out.append(CYCLE_RULES[i])
	return out


## Cuánto han crecido los bichos por pura repetición (vueltas más allá de las
## reglas). 0 mientras haya regla nueva que estrenar.
func hostility() -> int:
	return maxi(cycle - 1 - CYCLE_RULES.size(), 0)


func has_rule(rule_id: String) -> bool:
	for r in cycle_rules():
		if String(r["id"]) == rule_id:
			return true
	return false


## Se acabó el acto (no la run: la run sólo acaba muriendo).
func is_complete() -> bool:
	return defeated or encounter_index >= db.encounters().size()


## OTRA VUELTA. Conservas mazo, criatura y plasma; recuperas algo de vida y el
## mapa vuelve a empezar con una regla más en contra.
func advance_cycle() -> void:
	cycle += 1
	encounter_index = 0
	player_hp = mini(player_max_hp, player_hp + CYCLE_HEAL)


# ────────────────────────── LOS DEDOS ──────────────────────────

## Todo lo que se compra sube con la vuelta de la espiral. Ir más abajo no es solo
## más difícil: también es más caro.
func _multiplicador_vuelta() -> int:
	return int(pow(2.0, float(cycle - 1)))


func precio_carta(tier: int) -> int:
	return int(PRECIO_TIER.get(clampi(tier, 1, 5), PRECIO_TIER[5])) * _multiplicador_vuelta()


func precio_sello() -> int:
	return PRECIO_SELLO * _multiplicador_vuelta()


func deuda_de_prestamo(tier: int) -> int:
	return int(PRESTAMO.get(clampi(tier, 2, 5), PRESTAMO[5])) * _multiplicador_vuelta()


## Cuántas cartas del mazo llevas FIADAS. Son las únicas que pagan alquiler.
func cartas_prestadas() -> int:
	var n := 0
	for ci in deck:
		if ci.prestada:
			n += 1
	return n


## Lo que te reclaman esta ronda: solo por lo fiado, y subiendo con la vuelta.
func alquiler() -> int:
	return ALQUILER_POR_CARTA * cartas_prestadas() * cycle


## El tendero te fía cartas. Cada una entra MARCADA: pagará alquiler cada ronda
## hasta que dejes de tenerla (fusionarla o gastarla la quita de la cuenta).
func pedir_fiado(template_ids: Array) -> Dictionary:
	if template_ids.size() > PRESTAMO_MAX_CARTAS:
		return {"ok": false, "reason": "demasiadas"}
	var nacidas: Array = []
	for tid in template_ids:
		var ci := CardInstance.create(String(tid), next_uid)
		ci.prestada = true
		next_uid += 1
		deck.append(ci)
		nacidas.append(ci)
	return {"ok": true, "reason": "", "cartas": nacidas,
		"alquiler_nuevo": alquiler()}


## Cuántos dedos deja este combate, con el desglose para poder enseñarlo: la
## bonificación por no recibir un solo golpe es la mitad del sistema, así que
## tiene que verse de dónde sale.
func cobrar_botin(tipo: String, sin_dano: bool) -> Dictionary:
	var base := int(BOTIN.get(tipo, BOTIN["combat"]))
	var mult := 1.0
	if sin_dano:
		no_hit_streak += 1
		mult = minf(NO_HIT_MULT + NO_HIT_RACHA * float(no_hit_streak - 1), NO_HIT_TOPE)
	else:
		no_hit_streak = 0
	var total := int(round(float(base) * mult))
	dedos += total
	return {"base": base, "mult": mult, "total": total,
		"racha": no_hit_streak, "sin_dano": sin_dano}


## Pasar por caja. Lo que no puedas pagar se convierte en DEUDA — no se perdona,
## y con deuda encima la tienda te cierra la puerta.
func pagar_alquiler() -> Dictionary:
	var debido := alquiler()
	var pagado := mini(dedos, debido)
	dedos -= pagado
	var impagado := debido - pagado
	if impagado > 0:
		deuda += impagado
	return {"debido": debido, "pagado": pagado, "impagado": impagado, "deuda": deuda}


## El interés corre al abrir cada ronda nueva. Se llama junto con el alquiler.
func correr_interes() -> void:
	if deuda > 0:
		deuda = int(ceil(float(deuda) * (1.0 + DEUDA_INTERES)))


func puede_comprar() -> bool:
	return deuda <= 0 and not tienda_cerrada


## Compra una carta de la tienda. `prestado` a true se la lleva sin tener el
## dinero: paga lo que puedas y el resto queda a deber.
func comprar_carta(template_id: String, tier: int, prestado: bool = false) -> Dictionary:
	if not puede_comprar():
		return {"ok": false, "reason": "deuda" if deuda > 0 else "tienda_cerrada"}
	var precio := precio_carta(tier)
	if dedos < precio:
		if not prestado or tier < 2:
			return {"ok": false, "reason": "sin_dedos"}
		dedos = 0
		deuda += deuda_de_prestamo(tier)
	else:
		dedos -= precio
	var born := CardInstance.create(template_id, next_uid)
	next_uid += 1
	deck.append(born)
	return {"ok": true, "reason": "", "carta": born, "precio": precio}


func comprar_sello(seal_id: String, target_uid: int) -> Dictionary:
	if not puede_comprar():
		return {"ok": false, "reason": "deuda" if deuda > 0 else "tienda_cerrada"}
	if dedos < precio_sello():
		return {"ok": false, "reason": "sin_dedos"}
	var ci := find_card(target_uid)
	if ci == null:
		return {"ok": false, "reason": "sin_carta"}
	if ci.seals.has(seal_id):
		return {"ok": false, "reason": "sello_repetido"}
	dedos -= precio_sello()
	ci.seals.append(seal_id)
	return {"ok": true, "reason": ""}


func current_encounter() -> Dictionary:
	if is_complete():
		return {}
	return db.encounters()[encounter_index]


## Nodo de descanso: cura fija y avanza.
func resolve_rest() -> void:
	assert(current_encounter().get("type", "") == "rest")
	player_hp = min(player_max_hp, player_hp + REST_HEAL)
	encounter_index += 1


## Monta el combate del nodo actual: criatura con partes + HP de la run, deck
## maestro y enemigo elegido del pool con el stream rewards.
func make_combat() -> CombatEngine:
	var node := current_encounter()
	assert(node.get("type", "") in ["combat", "elite", "boss"], "el nodo actual no es combate")
	# El jugador es un Combatant pelado: la CRIATURA de partes se retiró entera el
	# 28 jul. No tenía cuerpo en la arena, sus partes salieron del botín y sus
	# bonus eran números invisibles — justo lo que no queremos.
	var creature := Combatant.create("Simbionte", player_max_hp)
	creature.hp = player_hp
	var enemy_id: String = rng.pick("rewards", node["pool"])
	var enemy_ids: Array = [enemy_id]
	# EL ENJAMBRE (vuelta 3+): los combates normales vienen de dos en dos. Élites
	# y jefe se quedan solos — ya traen bastante encima.
	if has_rule("enjambre") and String(node.get("type", "")) == "combat":
		enemy_ids.append(rng.pick("rewards", node["pool"]))
	var engine := CombatEngine.new()
	engine.modifiers = {
		"ordalia_inicial": 1 if has_rule("vigilia") else 0,
		"sello_inicial": has_rule("mordaza"),
		"robo_menos": 1 if has_rule("usura") else 0,
		"hostilidad": hostility(),
		# La primera vuelta perdona: los bichos entran con algo menos de vida.
		"indulgencia": cycle == 1,
	}
	# El personaje viaja al combate porque los RITUALES lo consultan: castigan al
	# arquetipo, así que el mismo ataque pudre, endeuda o quema según con quién juegues.
	engine.character = character
	# Y con él viaja lo que el bestiario haya aprendido de ti en runs anteriores.
	engine.brain = EnemyBrain.new().setup(
		BrainStore.profile_for(BrainStore.load_all(), character))
	# EL PRIMER COMBATE DE LA RUN arranca con las tres fiadas en la mano: es lo
	# que acaba de caer del contrato, y verlo aterrizar y jugarlo es la misma
	# frase. Sólo el primero, y sólo en la primera vuelta.
	engine.apertura_fiadas = cycle == 1 and encounter_index == 0
	engine.start(db, rng, creature, deck.duplicate(), enemy_ids)
	return engine


## LA SALA DE AYUDA: un combate de verdad —tu mano, tu grimorio, tu brazo— pero
## SIN bicho enfrente. En el hueco del enemigo cuelga el ítem ¿AYUDA?.
##
## Se monta con un motor aparte y una copia del RNG (`RngService.create`) para no
## mover los streams de la run: la sala no cuenta como encuentro y no puede
## cambiar el primer combate de verdad.
##
## Con la lista de enemigos vacía el motor NO declara victoria solo: solo la
## comprueba tras un golpe o al cerrar el turno, así que la sala se queda quieta
## en PLAYER_MAIN todo el rato que quieras.
func make_tutorial() -> CombatEngine:
	var creature := Combatant.create("Simbionte", player_max_hp)
	creature.hp = player_hp
	var engine := CombatEngine.new()
	engine.character = character
	engine.sala_ayuda = true
	engine.start(db, RngService.create(master_seed), creature, deck.duplicate(), [])
	return engine




func apply_combat_result(r: Dictionary) -> void:
	if r.get("defeat", false):
		defeated = true
		return
	# El techo sólo puede BAJAR: se coge el mínimo para que un resultado viejo o
	# manipulado no pueda devolverte vida máxima que ya te habías gastado.
	player_max_hp = mini(player_max_hp, int(r.get("player_max_hp", player_max_hp)))
	player_hp = min(player_max_hp, int(r.get("player_hp", player_hp)))
	plasma += int(r.get("plasma_dropped", 0))
	# EL EMBARGO se cobra aquí: el único estado que salta del combate a la run.
	# Pierde cartas AL AZAR (stream "rewards", determinista) con un suelo: nunca
	# deja el mazo por debajo del tamaño del starter — injugable no es divertido.
	var embargoed := mini(int(r.get("embargo_stacks", 0)), deck.size() - STARTER.size())
	# Se elige sobre una copia de la que se van sacando las ya elegidas: tirando
	# tres veces sobre el mazo entero, la misma carta podía salir dos veces y el
	# segundo `erase` no encontraba nada — perdías menos cartas de las debidas.
	var candidatas := deck.duplicate()
	for i in maxi(embargoed, 0):
		if candidatas.is_empty():
			break
		var lost: CardInstance = rng.pick("rewards", candidatas)
		candidatas.erase(lost)
		deck.erase(lost)
	pending_routes = _roll_routes()
	# Ronda nueva, tienda nueva: el tendero vuelve a atender.
	tendero_cerrado = false
	encounter_index += 1


## Contenido de las tres vías. Todo lo aleatorio sale del stream "rewards", así
## que una misma semilla ofrece exactamente el mismo botín (T20).
func _roll_routes() -> Dictionary:
	# SELLOS: dos, y nada más. Las PARTES y la CRIATURA entera se retiraron el 28
	# jul: el jugador no tiene cuerpo en la arena —su cuerpo es la mano— así que
	# injertarse una membrana no se veía por ningún sitio y sus bonus eran números
	# invisibles. Lo permanente ahora son los SELLOS.
	var stats: Array = []
	var pool: Array = Seals.all_ids().duplicate()
	while stats.size() < SEAL_OPTIONS and not pool.is_empty():
		var s: String = rng.pick("rewards", pool)
		pool.erase(s)
		stats.append({"type": "seal", "id": s})
	# CARTAS: del pool por rareza y YA mejoradas. Coger carta es engordar el mazo,
	# así que lo que se ofrece tiene que valer la pena por sí solo.
	var cards: Array = []
	for i in ROUTE_OPTIONS:
		cards.append({"type": "card", "id": _roll_card_reward(), "upgraded": true})
	return {
		ROUTE_STATS: stats,
		ROUTE_CARDS: cards,
		ROUTE_AMALGAM: [{"type": "plasma", "id": "plasma"}],
	}


func reward_routes() -> Dictionary:
	return pending_routes.duplicate(true)


func has_rewards() -> bool:
	return not pending_routes.is_empty()


## Toma UNA opción de UNA vía y cierra el botín. Un sello necesita además a qué
## carta se pega, porque un sello suelto no existe: vive pegado a algo.
func take_reward(route: String, idx: int, target_uid: int = -1) -> Dictionary:
	if not pending_routes.has(route):
		return {"ok": false, "reason": "via_no_ofrecida"}
	# LA DEUDA CIERRA LA TIENDA, y amalgamar también. La promesa estaba escrita en
	# `puede_comprar()` pero esta era la única puerta de compra que usaba el juego
	# y no la consultaba: se podía comprar con 40 de deuda encima. La AMALGAMA no
	# pasa por aquí —no cuesta dedos, cuesta la tienda— así que se deja abierta.
	if route != ROUTE_AMALGAM and not puede_comprar():
		return {"ok": false, "reason": "deuda" if deuda > 0 else "tienda_cerrada"}
	var opts: Array = pending_routes[route]
	if idx < 0 or idx >= opts.size():
		return {"ok": false, "reason": "opcion_no_ofrecida"}
	var opt: Dictionary = opts[idx]
	match String(opt.get("type", "")):
		"seal":
			var ci := find_card(target_uid)
			if ci == null:
				return {"ok": false, "reason": "sin_carta"}
			if ci.seals.has(opt["id"]):
				return {"ok": false, "reason": "sello_repetido"}
			ci.seals.append(opt["id"])
		"card":
			var born := CardInstance.create(opt["id"], next_uid)
			born.upgraded = bool(opt.get("upgraded", false))
			next_uid += 1
			deck.append(born)
		"plasma":
			plasma += 1
		_:
			return {"ok": false, "reason": "opcion_desconocida"}
	# LA TIENDA NO CIERRA AL COMPRAR. Antes coger una cosa vaciaba las tres vías y
	# te echaba: con los DEDOS eso dejó de tener sentido —si te llega para dos
	# cartas, te llevas dos— así que lo comprado se retira del mostrador y el
	# resto sigue ahí. La AMALGAMA sí cierra: ese es su precio, y lo cobra quien
	# la elige (`draft_screen`).
	opts.remove_at(idx)
	if route == ROUTE_AMALGAM:
		pending_routes = {}
	return {"ok": true, "reason": ""}


# --- Grimorio -----------------------------------------------------------------

## La clave es el par ORDENADO: A+B y B+A son hallazgos distintos, así que se
## descubren por separado.
static func fusion_key(id_a: String, id_b: String) -> String:
	return "%s>%s" % [id_a, id_b]


func grimoire_count(id_a: String, id_b: String) -> int:
	var e: Dictionary = grimoire.get(fusion_key(id_a, id_b), {})
	return int(e.get("count", 0))


func record_fusion(id_a: String, id_b: String, born_name: String, kind: String) -> void:
	var k := fusion_key(id_a, id_b)
	var e: Dictionary = grimoire.get(k, {"name": born_name, "count": 0, "kind": kind})
	e["count"] = int(e.get("count", 0)) + 1
	e["name"] = born_name
	e["kind"] = kind
	grimoire[k] = e


## Fusión en la fase de mixeo (GDD §4.1). La UI muestra can_fuse_cards().reason
## cuando bloquea; fuse_cards gasta 1 plasma, consume a y b y añade la híbrida.
func can_fuse_cards(uid_a: int, uid_b: int) -> Dictionary:
	return Fusion.can_fuse(_card_by_uid(uid_a), _card_by_uid(uid_b), deck, plasma, db)


func fuse_cards(uid_a: int, uid_b: int) -> Dictionary:
	var a := _card_by_uid(uid_a)
	var b := _card_by_uid(uid_b)
	var chk := Fusion.can_fuse(a, b, deck, plasma, db)
	if not chk["ok"]:
		return chk
	var h := Fusion.fuse(a, b, db, next_uid)
	next_uid += 1
	deck.erase(a)
	deck.erase(b)
	deck.append(h)
	plasma -= 1
	return {"ok": true, "reason": "", "card": h}


## AMALGAMAMIENTO: la fusión con TIERS y DIRECCIÓN. `uid_a` es el PRINCIPAL y su
## identidad es la que sobrevive; A+B y B+A no dan la misma carta.
##
## Ninguna de las dos verificaciones que hacen falta cubre sola el caso, así que
## se componen: `Fusion.can_fuse` mira el plasma, la re-fusión de híbridas, el
## huésped de simbionte y las familias; `Amalgam.preview` mira la instancia
## repetida, la carta sin implementar, y sobre todo QUÉ brazos del tenedor se
## abren (ascenso limpio, o aberración contra vestigio).
func can_amalgamate(uid_a: int, uid_b: int) -> Dictionary:
	var a := _card_by_uid(uid_a)
	var b := _card_by_uid(uid_b)
	var chk := Fusion.can_fuse(a, b, deck, plasma, db)
	if not chk["ok"]:
		return chk
	var pv := Amalgam.preview(a, b, db)
	if not pv["ok"]:
		return {"ok": false, "reason": pv["reason"]}
	return {"ok": true, "reason": "", "preview": pv}


## Ejecuta el brazo elegido: gasta 1 plasma, consume las dos cartas y añade la
## nacida. Pedir un modo que el preview NO ofreció no cuesta nada y no toca el
## mazo — un tenedor no se puede forzar por el brazo que no existe.
func amalgamate(uid_a: int, uid_b: int, mode: String = Amalgam.MODE_ASCENSO) -> Dictionary:
	var chk := can_amalgamate(uid_a, uid_b)
	if not chk["ok"]:
		return chk
	# UNA SOLA VÍA. `Amalgam.make` aún sabe fabricar los brazos viejos para los
	# tests de la escalera, así que la puerta se cierra AQUÍ: por la run no entra
	# nada que no sea el ascenso limpio.
	if mode != Amalgam.MODE_ASCENSO:
		return {"ok": false, "reason": "modo_no_ofrecido"}
	var a := _card_by_uid(uid_a)
	var b := _card_by_uid(uid_b)
	var born := Amalgam.make(a, b, db, next_uid, mode)
	if born == null:
		return {"ok": false, "reason": "modo_no_ofrecido"}
	next_uid += 1
	record_fusion(a.template_id, b.template_id, born.display_name(db), "amalgama")
	deck.erase(a)
	deck.erase(b)
	deck.append(born)
	plasma -= 1
	return {"ok": true, "reason": "", "card": born}


## Igual que `_card_by_uid` pero sin aserción: la UI puede preguntar por un uid
## que ya no está (una carta consumida mientras el panel seguía abierto).
func find_card(p_uid: int) -> CardInstance:
	for ci in deck:
		if ci.uid == p_uid:
			return ci
	return null


func _card_by_uid(p_uid: int) -> CardInstance:
	for ci in deck:
		if ci.uid == p_uid:
			return ci
	assert(false, "uid no está en el deck: %d" % p_uid)
	return null


func _roll_card_reward() -> String:
	var my_deck: String = CHARACTER_DECK.get(character, "leproso")
	# Los mazos nuevos reparten legendarias en el botín (5%): sus cartas-tesis
	# son legendarias y aún no tienen peldaños de fusión que las fabriquen — sin
	# esta rendija serían código muerto. El leproso no cambia: sus legendarias
	# nacen del altar y de la cámara.
	var roll := rng.randi_range("rewards", 0, 99)
	var rarity := "common"
	if my_deck != "leproso":
		rarity = "common" if roll < 70 else ("rare" if roll < 95 else "legendary")
	else:
		rarity = "common" if roll < 75 else "rare"
	var pool: Array = []
	for t in db.all_cards():
		if t.rarity == rarity and t.implemented and t.deck == my_deck:
			pool.append(t.id)
	return rng.pick("rewards", pool)


func to_dict() -> Dictionary:
	var deck_d: Array = []
	for ci in deck:
		deck_d.append(ci.to_dict())
	return {
		"master_seed": str(master_seed),
		"character": character,
		"rng": rng.to_dict(),
		"deck": deck_d,
		"player_hp": player_hp,
		"player_max_hp": player_max_hp,
		"encounter_index": encounter_index,
		"cycle": cycle,
		"dedos": dedos,
		"deuda": deuda,
		"no_hit_streak": no_hit_streak,
		"tienda_cerrada": tienda_cerrada,
		"tendero_cerrado": tendero_cerrado,
		"mecanicas_vistas": mecanicas_vistas.duplicate(),
		"next_uid": next_uid,
		"pending_routes": pending_routes.duplicate(true),
		"grimoire": grimoire.duplicate(true),
		"plasma": plasma,
		"defeated": defeated,
	}


static func from_dict(d: Dictionary, p_db: Db) -> RunState:
	var run := RunState.new()
	run.db = p_db
	run.master_seed = int(d.get("master_seed", "0"))
	# Los saves de antes del mazo 2 no traen personaje: eran todos el leproso.
	run.character = String(d.get("character", "leproso"))
	run.rng = RngService.from_dict(d["rng"])
	for cd in d.get("deck", []):
		run.deck.append(CardInstance.from_dict(cd))
	run.player_hp = int(d["player_hp"])
	run.player_max_hp = int(d["player_max_hp"])
	run.encounter_index = int(d["encounter_index"])
	# Los saves anteriores a la espiral (28 jul) no traen vuelta: son la primera.
	run.cycle = int(d.get("cycle", 1))
	# Los saves anteriores a LOS DEDOS (29 jul) no traen economía: empiezan a cero.
	run.dedos = int(d.get("dedos", 0))
	run.deuda = int(d.get("deuda", 0))
	run.no_hit_streak = int(d.get("no_hit_streak", 0))
	run.tienda_cerrada = bool(d.get("tienda_cerrada", false))
	run.tendero_cerrado = bool(d.get("tendero_cerrado", false))
	run.mecanicas_vistas = (d.get("mecanicas_vistas", []) as Array).duplicate()
	run.next_uid = int(d["next_uid"])
	run.pending_routes = (d.get("pending_routes", {}) as Dictionary).duplicate(true)
	run.grimoire = (d.get("grimoire", {}) as Dictionary).duplicate(true)
	run.plasma = int(d.get("plasma", 0))
	run.defeated = d.get("defeated", false)
	return run
