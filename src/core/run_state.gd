class_name RunState
extends RefCounted
## Esqueleto de run: consume la secuencia de encounters.json, mantiene el deck
## maestro, las partes de la criatura y el HP persistente. El draft post-combate
## SIEMPRE ofrece el harvest como primera(s) opción(es) (GDD §1). Todo lo aleatorio
## de la run usa el stream "rewards" — el combate usa "combat".

const BASE_HP: int = 60
const REST_HEAL: int = 20
const STARTER: Array = [
	"card_zarpazo", "card_zarpazo", "card_zarpazo", "card_zarpazo",
	"card_caparazon", "card_caparazon", "card_caparazon", "card_secrecion",
]
const STARTING_PARTS: Array = ["part_fauces_basicas", "part_placa_basica"]

var db: Db
var rng: RngService
var master_seed: int = 0
var deck: Array = []             # CardInstance
var creature_parts: Array = []   # PartInstance
var player_hp: int = BASE_HP
var player_max_hp: int = BASE_HP
var encounter_index: int = 0
var next_uid: int = 1
var pending_rewards: Array = []  # [{type:"part"|"card", id}]
var plasma: int = 0              # recurso de fusión (§4.1): solo lo pagan élite/jefe
var defeated: bool = false


static func start_new(p_db: Db, p_master_seed: int) -> RunState:
	var run := RunState.new()
	run.db = p_db
	run.master_seed = p_master_seed
	run.rng = RngService.create(p_master_seed)
	for id in STARTER:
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
	pending_rewards = []
	# El harvest SIEMPRE es opción de draft (una por parte cosechada)…
	for part_id in r.get("harvest_part_ids", []):
		pending_rewards.append({"type": "part", "id": part_id})
	# …más 2 cartas del pool por rareza (75% común / 25% rara), stream rewards.
	for i in 2:
		pending_rewards.append({"type": "card", "id": _roll_card_reward()})
	encounter_index += 1


func reward_options() -> Array:
	return pending_rewards.duplicate(true)


## Elige UNA opción del draft (o skip_reward): mazo pequeño = mazo rápido.
func pick_reward(idx: int) -> void:
	assert(idx >= 0 and idx < pending_rewards.size())
	var opt: Dictionary = pending_rewards[idx]
	if opt["type"] == "part":
		creature_parts.append(PartInstance.create(opt["id"]))
	else:
		deck.append(CardInstance.create(opt["id"], next_uid))
		next_uid += 1
	pending_rewards = []


func skip_reward() -> void:
	pending_rewards = []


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
	deck.erase(a)
	deck.erase(b)
	deck.append(born)
	plasma -= 1
	return {"ok": true, "reason": "", "card": born}


func _card_by_uid(p_uid: int) -> CardInstance:
	for ci in deck:
		if ci.uid == p_uid:
			return ci
	assert(false, "uid no está en el deck: %d" % p_uid)
	return null


func _roll_card_reward() -> String:
	var rarity := "common" if rng.randi_range("rewards", 0, 99) < 75 else "rare"
	var pool: Array = []
	for t in db.all_cards():
		if t.rarity == rarity and t.implemented:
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
		"rng": rng.to_dict(),
		"deck": deck_d,
		"creature_parts": parts_d,
		"player_hp": player_hp,
		"player_max_hp": player_max_hp,
		"encounter_index": encounter_index,
		"next_uid": next_uid,
		"pending_rewards": pending_rewards.duplicate(true),
		"plasma": plasma,
		"defeated": defeated,
	}


static func from_dict(d: Dictionary, p_db: Db) -> RunState:
	var run := RunState.new()
	run.db = p_db
	run.master_seed = int(d.get("master_seed", "0"))
	run.rng = RngService.from_dict(d["rng"])
	for cd in d.get("deck", []):
		run.deck.append(CardInstance.from_dict(cd))
	for pd in d.get("creature_parts", []):
		run.creature_parts.append(PartInstance.from_dict(pd))
	run.player_hp = int(d["player_hp"])
	run.player_max_hp = int(d["player_max_hp"])
	run.encounter_index = int(d["encounter_index"])
	run.next_uid = int(d["next_uid"])
	run.pending_rewards = (d.get("pending_rewards", []) as Array).duplicate(true)
	run.plasma = int(d.get("plasma", 0))
	run.defeated = d.get("defeated", false)
	return run
