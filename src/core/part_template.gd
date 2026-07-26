class_name PartTemplate
extends RefCounted
## Plantilla INMUTABLE de parte de criatura. El nivel vive en PartInstance;
## el nivel de RASGO es la suma de instancias del mismo id (GDD §2).

var id: String
var name: String
var family: String
var per_level: Dictionary   # stat -> cantidad por nivel (aditivo)
var keyword_level_3: String # keyword plana al llegar el rasgo a 3
var keyword_level_5: String # keyword exponencial que la SUSTITUYE a 5
var sprite: String


static func from_dict(d: Dictionary) -> PartTemplate:
	var t := PartTemplate.new()
	t.id = d["id"]
	t.name = d["name"]
	t.family = d["family"]
	t.per_level = (d.get("per_level", {}) as Dictionary).duplicate(true)
	t.keyword_level_3 = d.get("keyword_level_3", "")
	t.keyword_level_5 = d.get("keyword_level_5", "")
	t.sprite = d.get("sprite", "")
	return t
