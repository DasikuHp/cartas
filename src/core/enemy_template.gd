class_name EnemyTemplate
extends RefCounted
## Plantilla INMUTABLE de enemigo. part_drop 1:1 (GDD §3): el jugador planifica la cacería.

var id: String
var name: String
var max_hp: int
var is_boss: bool
var intent_mode: String     # cycle | random
var intents: Array          # [{move, amount?, power?, stacks?, target?, times?, icon}]
var part_drop: String       # id de PartTemplate que suelta al morir
var drops_plasma: bool      # true solo en élite/jefe: sostiene el suelo de fusión (§4.1)
var sprite: String


static func from_dict(d: Dictionary) -> EnemyTemplate:
	var t := EnemyTemplate.new()
	t.id = d["id"]
	t.name = d["name"]
	t.max_hp = int(d["max_hp"])
	t.is_boss = d.get("is_boss", false)
	t.intent_mode = d.get("intent_mode", "cycle")
	t.intents = (d.get("intents", []) as Array).duplicate(true)
	t.part_drop = d.get("part_drop", "")
	t.drops_plasma = d.get("drops_plasma", false)
	t.sprite = d.get("sprite", "")
	return t
