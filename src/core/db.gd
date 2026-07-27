class_name Db
extends RefCounted
## Loader de data/*.json a plantillas inmutables (D2). Solo lectura tras load_all.
## La validación fuerte de contenido vive en scripts/validate_data.mjs; aquí solo
## referencias mínimas para fallar pronto.

var cards: Dictionary = {}      # id -> CardTemplate
var parts: Dictionary = {}      # id -> PartTemplate
var enemies: Dictionary = {}    # id -> EnemyTemplate
var fusion_blocked: Array = []  # EXCEPCIONES: pares de familias que NO fusionan (GDD §4.1)
var fusion_recipes: Array = []  # pares concretos -> carta con id propio (tenedor)
## Cartas autoradas por PAR ORDENADO DE FAMILIAS y brazo del tenedor. Es lo que
## cubre la baraja entera sin una sola fórmula de escalado (ver el _doc del JSON).
var fusion_archetypes: Dictionary = {}
## LA ESCALERA. Cartas autoradas por PELDAÑO, con clave plana `Rung.key()`:
## `<brazo>/<rango_principal>+<rango_secundaria>/<familia_del_principal>`.
## Manda sobre `fusion_archetypes`, que se queda como red para los peldaños que
## todavía no tienen carta escrita. Ver `src/core/rung.gd`.
var rungs: Dictionary = {}
var _encounters: Array = []


static func load_all(base_path: String = "res://data") -> Db:
	var db := Db.new()
	for entry in _read_json_array(base_path + "/cards.json"):
		var c := CardTemplate.from_dict(entry)
		assert(not db.cards.has(c.id), "card id duplicado: " + c.id)
		db.cards[c.id] = c
	for entry in _read_json_array(base_path + "/parts.json"):
		var p := PartTemplate.from_dict(entry)
		assert(not db.parts.has(p.id), "part id duplicado: " + p.id)
		db.parts[p.id] = p
	for entry in _read_json_array(base_path + "/enemies.json"):
		var e := EnemyTemplate.from_dict(entry)
		assert(not db.enemies.has(e.id), "enemy id duplicado: " + e.id)
		db.enemies[e.id] = e
	var enc: Dictionary = _read_json_dict(base_path + "/encounters.json")
	db._encounters = (enc.get("act1", []) as Array).duplicate(true)
	var fr: Dictionary = _read_json_dict(base_path + "/fusion_rules.json")
	db.fusion_blocked = (fr.get("incompatible", []) as Array).duplicate(true)
	db.fusion_recipes = (fr.get("recipes", []) as Array).duplicate(true)
	db.fusion_archetypes = _read_json_dict(base_path + "/fusion_archetypes.json")
	db.rungs = _read_json_dict(base_path + "/rungs.json")
	db._check_refs()
	return db


## Carta autorada de un PELDAÑO. Se pregunta dos veces: primero por la familia
## concreta del principal, y si ese peldaño existe pero aún no tiene carta para esa
## familia, por el peldaño a secas. Devuelve {} si no hay ninguna de las dos — el
## llamador cae entonces a `archetype()` y, en último término, a `_merge`.
func rung(arm: String, tier_a: float, tier_b: float, family: String) -> Dictionary:
	var exacta: Dictionary = rungs.get(Rung.key(arm, tier_a, tier_b, family), {})
	if not exacta.is_empty():
		return exacta.duplicate(true)
	return (rungs.get(Rung.rung_key(arm, tier_a, tier_b), {}) as Dictionary).duplicate(true)


## Carta autorada para un brazo del tenedor. `key` es el par ORDENADO de familias
## ("fauces>caparazon") para ascenso y aberración, y la familia del principal a
## secas para el vestigio. Devuelve {} si no hay entrada — el llamador decide.
func archetype(arm: String, key: String) -> Dictionary:
	var table: Dictionary = fusion_archetypes.get(arm, {})
	return (table.get(key, {}) as Dictionary).duplicate(true)


func card(id: String) -> CardTemplate:
	assert(cards.has(id), "carta desconocida: " + id)
	return cards[id]


func part(id: String) -> PartTemplate:
	assert(parts.has(id), "parte desconocida: " + id)
	return parts[id]


func enemy(id: String) -> EnemyTemplate:
	assert(enemies.has(id), "enemigo desconocido: " + id)
	return enemies[id]


func encounters() -> Array:
	return _encounters.duplicate(true)


func all_cards() -> Array:
	return cards.values()


func all_parts() -> Array:
	return parts.values()


func _check_refs() -> void:
	for e in enemies.values():
		if e.part_drop != "":
			assert(parts.has(e.part_drop), "part_drop inexistente: %s (enemigo %s)" % [e.part_drop, e.id])
	for node in _encounters:
		for eid in node.get("pool", []):
			assert(enemies.has(eid), "encounters referencia enemigo inexistente: " + eid)


static func _read_json_array(path: String) -> Array:
	var parsed = _read_json(path)
	assert(parsed is Array, path + " debe ser un array JSON")
	return parsed


static func _read_json_dict(path: String) -> Dictionary:
	var parsed = _read_json(path)
	assert(parsed is Dictionary, path + " debe ser un objeto JSON")
	return parsed


static func _read_json(path: String):
	var f := FileAccess.open(path, FileAccess.READ)
	assert(f != null, "no se pudo abrir " + path)
	var parsed = JSON.parse_string(f.get_as_text())
	assert(parsed != null, "JSON inválido en " + path)
	return parsed
