class_name Creature
extends Combatant
## La criatura del jugador: partes injertadas con nivel apilable (GDD §2).
## Nivel de RASGO = suma de niveles de las PartInstance del mismo template_id.
## Umbral ≥3: keyword plana (aditiva). Umbral ≥5: la SUSTITUYE la exponencial
## (escala con nivel) — la moneda multiplicativa racionada.

var db: Db
var parts: Array = []   # PartInstance


static func create_creature(p_db: Db, p_name: String, p_max_hp: int) -> Creature:
	var c := Creature.new()
	c.db = p_db
	c.display_name = p_name
	c.max_hp = p_max_hp
	c.hp = p_max_hp
	return c


func add_part(pi: PartInstance) -> void:
	parts.append(pi)
	var hp_delta: int = int(db.part(pi.template_id).per_level.get("max_hp_bonus", 0)) * pi.level
	if hp_delta > 0:
		max_hp += hp_delta
		hp += hp_delta


func part_level(part_id: String) -> int:
	var total := 0
	for pi in parts:
		if pi.template_id == part_id:
			total += pi.level
	return total


## Keywords activas con su nivel de rasgo: [{keyword, level}]. Una por part_id.
func active_keywords() -> Array:
	var out: Array = []
	var seen := {}
	for pi in parts:
		if seen.has(pi.template_id):
			continue
		seen[pi.template_id] = true
		var lvl := part_level(pi.template_id)
		var t := db.part(pi.template_id)
		if lvl >= 5 and t.keyword_level_5 != "":
			out.append({"keyword": t.keyword_level_5, "level": lvl})
		elif lvl >= 3 and t.keyword_level_3 != "":
			out.append({"keyword": t.keyword_level_3, "level": lvl})
	return out


func has_keyword(keyword: String) -> bool:
	for k in active_keywords():
		if k["keyword"] == keyword:
			return true
	return false


## Suma pasiva de per_level de las partes + aportes de keywords aditivas/exponenciales.
func stat_bonus(stat: String) -> int:
	var total := 0
	for pi in parts:
		total += int(db.part(pi.template_id).per_level.get(stat, 0)) * pi.level
	for k in active_keywords():
		match k["keyword"]:
			"colmillos":
				if stat == "damage_bonus":
					total += 1
			"colmillos_por_nivel":
				if stat == "damage_bonus":
					total += int(k["level"])
			"digestion":
				if stat == "pudredumbre_bonus":
					total += 1
			"digestion_por_nivel":
				if stat == "pudredumbre_bonus":
					total += int(k["level"])
	return total


## Powers que el combate aplica en el SETUP (espinas de caparazón).
func combat_start_powers() -> Array:
	var out: Array = []
	for k in active_keywords():
		match k["keyword"]:
			"espinas_1":
				out.append({"power": "thorns", "stacks": 1})
			"espinas_por_nivel":
				out.append({"power": "thorns", "stacks": int(k["level"])})
	return out


## Robo extra por membranas: planeo (solo primer turno) / planeo_por_nivel (cada turno).
func draw_bonus(is_first_turn: bool) -> int:
	var total := 0
	for k in active_keywords():
		match k["keyword"]:
			"planeo":
				if is_first_turn:
					total += 1
			"planeo_por_nivel":
				total += 1
	return total


func parts_to_dict() -> Array:
	var out: Array = []
	for pi in parts:
		out.append(pi.to_dict())
	return out
