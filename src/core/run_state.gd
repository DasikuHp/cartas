class_name RunState
extends RefCounted
## Esqueleto de run: consume la secuencia de encounters.json, mantiene el deck
## maestro, las partes de la criatura y el HP persistente. El draft post-combate
## SIEMPRE ofrece el harvest como primera(s) opción(es) (GDD §1). Todo lo aleatorio
## de la run usa el stream "rewards" — el combate usa "combat".

const BASE_HP: int = 60
const REST_HEAL: int = 20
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
const STARTING_PARTS: Array = ["part_fauces_basicas", "part_placa_basica"]

var db: Db
var rng: RngService
var master_seed: int = 0
## Qué mano juega esta run — el personaje elegido en el menú. Decide el juego de
## PNGs y el bloque de puntas de HandCursor.POSES. El mazo de arranque sigue
## siendo STARTER para todos hasta que exista el mazo 2.
var character: String = "leproso"
var deck: Array = []             # CardInstance
var creature_parts: Array = []   # PartInstance
var player_hp: int = BASE_HP
var player_max_hp: int = BASE_HP
var encounter_index: int = 0
var next_uid: int = 1
var plasma: int = 0              # recurso de fusión (§4.1): solo lo pagan élite/jefe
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
	for id in starter:
		run.deck.append(CardInstance.create(id, run.next_uid))
		run.next_uid += 1
	for pid in STARTING_PARTS:
		run.creature_parts.append(PartInstance.create(pid))
	return run


func is_complete() -> bool:
	return defeated or encounter_index >= db.encounters().size()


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
	var creature := build_creature()
	var enemy_id: String = rng.pick("rewards", node["pool"])
	var engine := CombatEngine.new()
	engine.start(db, rng, creature, deck.duplicate(), [enemy_id])
	return engine


func build_creature() -> Creature:
	var c := Creature.create_creature(db, "Simbionte", player_max_hp)
	for pi in creature_parts:
		c.add_part(pi)
	# add_part cura el delta de max_hp_bonus; el HP real lo fija la run:
	c.hp = min(c.max_hp, player_hp + (c.max_hp - player_max_hp))
	return c


func apply_combat_result(r: Dictionary) -> void:
	if r.get("defeat", false):
		defeated = true
		return
	player_hp = min(player_max_hp, int(r.get("player_hp", player_hp)))
	plasma += int(r.get("plasma_dropped", 0))
	# EL EMBARGO se cobra aquí: el único estado que salta del combate a la run.
	# Pierde cartas AL AZAR (stream "rewards", determinista) con un suelo: nunca
	# deja el mazo por debajo del tamaño del starter — injugable no es divertido.
	var embargoed := mini(int(r.get("embargo_stacks", 0)), deck.size() - STARTER.size())
	for i in maxi(embargoed, 0):
		var lost: CardInstance = rng.pick("rewards", deck)
		deck.erase(lost)
	pending_routes = _roll_routes(r.get("harvest_part_ids", []))
	encounter_index += 1


## Contenido de las tres vías. Todo lo aleatorio sale del stream "rewards", así
## que una misma semilla ofrece exactamente el mismo botín (T20).
func _roll_routes(harvest: Array) -> Dictionary:
	# ESTADÍSTICAS: manda lo cosechado del bicho que acabas de matar, y se
	# completa con sellos — la otra mejora permanente que existe en el juego.
	var stats: Array = []
	for part_id in harvest:
		stats.append({"type": "part", "id": part_id})
	var pool: Array = Seals.all_ids().duplicate()
	while stats.size() < ROUTE_OPTIONS and not pool.is_empty():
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
	var opts: Array = pending_routes[route]
	if idx < 0 or idx >= opts.size():
		return {"ok": false, "reason": "opcion_no_ofrecida"}
	var opt: Dictionary = opts[idx]
	match String(opt.get("type", "")):
		"part":
			creature_parts.append(PartInstance.create(opt["id"]))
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
func amalgamate(uid_a: int, uid_b: int, mode: String) -> Dictionary:
	var chk := can_amalgamate(uid_a, uid_b)
	if not chk["ok"]:
		return chk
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
	var parts_d: Array = []
	for pi in creature_parts:
		parts_d.append(pi.to_dict())
	return {
		"master_seed": str(master_seed),
		"character": character,
		"rng": rng.to_dict(),
		"deck": deck_d,
		"creature_parts": parts_d,
		"player_hp": player_hp,
		"player_max_hp": player_max_hp,
		"encounter_index": encounter_index,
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
	for pd in d.get("creature_parts", []):
		run.creature_parts.append(PartInstance.from_dict(pd))
	run.player_hp = int(d["player_hp"])
	run.player_max_hp = int(d["player_max_hp"])
	run.encounter_index = int(d["encounter_index"])
	run.next_uid = int(d["next_uid"])
	run.pending_routes = (d.get("pending_routes", {}) as Dictionary).duplicate(true)
	run.grimoire = (d.get("grimoire", {}) as Dictionary).duplicate(true)
	run.plasma = int(d.get("plasma", 0))
	run.defeated = d.get("defeated", false)
	return run
