class_name CardInstance
extends RefCounted
## Estado POR COPIA de una carta (D3). La plantilla nunca se muta.
## Una HÍBRIDA (fusión, GDD §4.1) no tiene plantilla propia: materializa nombre,
## coste, tipo, familias, efectos y symbiosis en la instancia al fusionarse
## (herencia de los efectos EFECTIVOS de los padres, upgrades incluidos) y se
## serializa completa — el save es autocontenido.

var uid: int = 0
var template_id: String = ""
var upgraded: bool = false
var times_played: int = 0
var fusion_lineage: Array = []   # ids de plantillas padre; 2 entradas = híbrida (cap §4.1)
var fusion_name: String = ""
var fusion_type: String = ""     # "attack" si algún padre lo era
var fusion_cost: int = 0
var fusion_families: Array = []
var fusion_effects: Array = []
var fusion_symbiosis: Array = [] # bloques symbiosis heredados de los padres
var fusion_text: String = ""
## Clave de ilustración de lo nacido: "fusion/<brazo>_<familiaA>_<familiaB>". Sin
## esto una carta amalgamada tendría que heredar el arte del principal, y las 36
## fusiones autoradas se verían todas como una de sus dos madres.
var fusion_art: String = ""
## Nacida de un SACRIFICIO en combate: se consume al jugarse, pase lo que pase.
## Es lo que separa la fusión táctica (rápida, de un turno) de la permanente
## (plasma, entre combates).
var ephemeral: bool = false
## Rango. 0 = usa el de la plantilla. Negativo = carta corrupta (aberración).
## Peldaño de la escalera. Es FLOAT porque los subtiers son medios peldaños: mezclar
## dos rangos distintos da 2,5 y no 2 ni 3. 0 = sin override, usa el de la plantilla.
var tier_override: float = 0.0
## Maldiciones de MAZO: pesan mientras la carta esté en el mazo, se juegue o no.
var curses: Array = []
## SELLOS pegados a esta carta. Cambian lo que HACE y sobreviven a cualquier
## fusion: lo nacido hereda los de sus dos padres. Ver seals.gd.
var seals: Array = []


static func create(p_template_id: String, p_uid: int) -> CardInstance:
	var ci := CardInstance.new()
	ci.template_id = p_template_id
	ci.uid = p_uid
	return ci


func is_hybrid() -> bool:
	return fusion_lineage.size() >= 2


## Ids de plantilla que esta carta "cuenta como" (symbiosis, GDD §4.2): una carta
## normal es su plantilla; una híbrida cuenta como sus DOS padres.
func counts_as_ids() -> Array:
	if is_hybrid():
		return fusion_lineage.duplicate()
	return [template_id]


func effective_cost(db: Db) -> int:
	if is_hybrid():
		return fusion_cost
	return db.card(template_id).cost


func effective_effects(db: Db) -> Array:
	if is_hybrid():
		return fusion_effects.duplicate(true)
	var t := db.card(template_id)
	if upgraded and t.upgrade.has("effects"):
		return (t.upgrade["effects"] as Array).duplicate(true)
	return t.effects.duplicate(true)


func effective_type(db: Db) -> String:
	if is_hybrid():
		return fusion_type
	return db.card(template_id).type


func effective_families(db: Db) -> Array:
	if is_hybrid():
		return fusion_families.duplicate()
	return [db.card(template_id).family]


## Bloques symbiosis de la carta: [] o [bloque] para una normal; 0-2 para híbrida.
func effective_symbiosis(db: Db) -> Array:
	if is_hybrid():
		return fusion_symbiosis.duplicate(true)
	var t := db.card(template_id)
	if t.symbiosis.is_empty():
		return []
	return [t.symbiosis.duplicate(true)]


func is_implemented(db: Db) -> bool:
	if is_hybrid():
		return true
	return db.card(template_id).implemented


func display_name(db: Db) -> String:
	if is_hybrid():
		return fusion_name
	var t := db.card(template_id)
	return t.name + ("+" if upgraded else "")


func display_text(db: Db) -> String:
	if is_hybrid():
		return fusion_text
	var t := db.card(template_id)
	if upgraded and t.upgrade.has("text"):
		return t.upgrade["text"]
	return t.text


func upgrade() -> void:
	upgraded = true


func to_dict() -> Dictionary:
	return {
		"uid": uid,
		"template_id": template_id,
		"upgraded": upgraded,
		"times_played": times_played,
		"fusion_lineage": fusion_lineage.duplicate(),
		"fusion_name": fusion_name,
		"fusion_type": fusion_type,
		"fusion_cost": fusion_cost,
		"fusion_families": fusion_families.duplicate(),
		"fusion_effects": fusion_effects.duplicate(true),
		"fusion_symbiosis": fusion_symbiosis.duplicate(true),
		"fusion_text": fusion_text,
		"ephemeral": ephemeral,
		"tier_override": tier_override,
		"curses": curses.duplicate(),
		"seals": seals.duplicate(),
	}


static func from_dict(d: Dictionary) -> CardInstance:
	var ci := CardInstance.new()
	ci.uid = int(d["uid"])
	ci.template_id = d["template_id"]
	ci.upgraded = d.get("upgraded", false)
	ci.times_played = int(d.get("times_played", 0))
	ci.fusion_lineage = (d.get("fusion_lineage", []) as Array).duplicate()
	ci.fusion_name = d.get("fusion_name", "")
	ci.fusion_type = d.get("fusion_type", "")
	ci.fusion_cost = int(d.get("fusion_cost", 0))
	ci.fusion_families = (d.get("fusion_families", []) as Array).duplicate()
	ci.fusion_effects = (d.get("fusion_effects", []) as Array).duplicate(true)
	ci.fusion_symbiosis = (d.get("fusion_symbiosis", []) as Array).duplicate(true)
	ci.fusion_text = d.get("fusion_text", "")
	ci.fusion_art = d.get("fusion_art", "")
	ci.ephemeral = d.get("ephemeral", false)
	ci.tier_override = float(d.get("tier_override", 0.0))
	ci.curses = (d.get("curses", []) as Array).duplicate()
	ci.seals = (d.get("seals", []) as Array).duplicate()
	return ci
