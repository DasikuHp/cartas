class_name PartInstance
extends RefCounted
## Parte injertada en la criatura. El nivel de RASGO = suma de niveles de todas
## las instancias del mismo template_id (regla Spore, GDD §2).

var template_id: String = ""
var level: int = 1


static func create(p_template_id: String, p_level: int = 1) -> PartInstance:
	var pi := PartInstance.new()
	pi.template_id = p_template_id
	pi.level = p_level
	return pi


func to_dict() -> Dictionary:
	return {"template_id": template_id, "level": level}


static func from_dict(d: Dictionary) -> PartInstance:
	return PartInstance.create(d["template_id"], int(d.get("level", 1)))
