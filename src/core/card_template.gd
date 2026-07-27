class_name CardTemplate
extends RefCounted
## Plantilla INMUTABLE de carta (D3): el estado por copia vive en CardInstance.

var id: String
var name: String
var type: String            # attack | skill
var family: String          # fauces | caparazon | glandulas | membranas | ninguna
var cost: int
var rarity: String          # starter | common | rare | legendary
var text: String
var effects: Array          # [{op, amount?, target?, power?, stacks?}]
var tags: Array
var upgrade: Dictionary     # {text, effects} — vacío si no tiene
var symbiosis: Dictionary   # {host, zone, effects} — vacío si no es simbionte (GDD §4.2)
var tier: int = 1
var implemented: bool       # false = solo spec (p.ej. legendaria de fase 3)
## Rango. Manda en el amalgamamiento: A+B no es B+A, y quien tiene mas tier
## absorbe. Por defecto 1; las raras 2, las puntas del tenedor 3.


static func from_dict(d: Dictionary) -> CardTemplate:
	var t := CardTemplate.new()
	t.id = d["id"]
	t.name = d["name"]
	t.type = d["type"]
	t.family = d.get("family", "ninguna")
	t.cost = int(d["cost"])
	t.rarity = d.get("rarity", "common")
	t.text = d.get("text", "")
	t.effects = (d.get("effects", []) as Array).duplicate(true)
	t.tags = (d.get("tags", []) as Array).duplicate()
	t.upgrade = (d.get("upgrade", {}) as Dictionary).duplicate(true)
	t.symbiosis = (d.get("symbiosis", {}) as Dictionary).duplicate(true)
	t.implemented = d.get("implemented", true)
	t.tier = int(d.get("tier", 1))
	return t
