class_name CardInstance
extends RefCounted
## Estado POR COPIA de una carta (D3). La plantilla nunca se muta.
## fusion_lineage y times_played existen ya (contratos GDD §4.1/§4.3) aunque
## fusión y metamorfosis se implementen en fases 2-3.

var uid: int = 0
var template_id: String = ""
var upgraded: bool = false
var times_played: int = 0
var fusion_lineage: Array = []   # ids de plantillas padre; máx 2; llenado en fase 2


static func create(p_template_id: String, p_uid: int) -> CardInstance:
	var ci := CardInstance.new()
	ci.template_id = p_template_id
	ci.uid = p_uid
	return ci


func effective_cost(db: Db) -> int:
	return db.card(template_id).cost


func effective_effects(db: Db) -> Array:
	var t := db.card(template_id)
	if upgraded and t.upgrade.has("effects"):
		return (t.upgrade["effects"] as Array).duplicate(true)
	return t.effects.duplicate(true)


func display_name(db: Db) -> String:
	var t := db.card(template_id)
	return t.name + ("+" if upgraded else "")


func upgrade() -> void:
	upgraded = true


func to_dict() -> Dictionary:
	return {
		"uid": uid,
		"template_id": template_id,
		"upgraded": upgraded,
		"times_played": times_played,
		"fusion_lineage": fusion_lineage.duplicate(),
	}


static func from_dict(d: Dictionary) -> CardInstance:
	var ci := CardInstance.new()
	ci.uid = int(d["uid"])
	ci.template_id = d["template_id"]
	ci.upgraded = d.get("upgraded", false)
	ci.times_played = int(d.get("times_played", 0))
	ci.fusion_lineage = (d.get("fusion_lineage", []) as Array).duplicate()
	return ci
