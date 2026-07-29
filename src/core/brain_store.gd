class_name BrainStore
extends RefCounted
## LA MEMORIA DEL BESTIARIO — **una sola**, compartida por todos los bichos.
##
## No hay un cerebro por enemigo: hay UN cerebro, y cada bicho es una boca suya.
## Lo que aprende la larva del primer combate lo sabe el jefe. Lo que cambia de
## uno a otro son las ARMAS que tiene cada uno: el que no sabe robar no roba por
## mucho que el cerebro sepa que robarte funciona.
##
## Guarda dos cosas:
##
##   ti        cómo juegas (ataques vs habilidades, cuánto te cubres, cuánto
##             aguantas, qué te acabó matando)
##   tácticas  cuánto duele CADA TÁCTICA contra ti — indexada por la táctica
##             misma (`attack`, `seal_cards:attack`, `apply_power:pudredumbre`…)
##             y no por el bicho que la usó. Ese es todo el truco del cerebro
##             único: la táctica se aprende una vez y la heredan todos.
##
## Vive en `user://symbiont_brain.json`, aparte del save de la run — que se borra
## al morir. Lo que aprenden de ti tiene que sobrevivirte, o no es memoria.
##
## Aprende LENTO (media móvil α=0.08): hacen falta varios combates para mover una
## táctica. Un bicho que se readapta en dos turnos no se lee como inteligencia,
## se lee como trampa.
##
## Se guarda por PERSONAJE: el bestiario aprende a cazar al leproso, no "al
## jugador". Cambiar de mano es empezar de cero para ellos, y es justo.

const PATH := "user://symbiont_brain.json"
const ALPHA := 0.08          # cuánto pesa el combate de hoy frente a todo lo anterior
## v2 = cerebro único (tácticas compartidas). La v1 guardaba una memoria por
## bicho; se descarta al leerla en vez de migrarla — eran datos de otro diseño y
## fingir que valen sería mentirle al jugador sobre lo que "recuerdan".
const VERSION := 2


static func empty() -> Dictionary:
	return {"version": VERSION, "personajes": {}}


static func load_all(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return empty()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return empty()
	var parsed = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary) or int(parsed.get("version", 0)) != VERSION:
		return empty()
	return parsed


static func save_all(data: Dictionary, path: String = PATH) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))


## El trozo que le toca a un personaje, creándolo si es su primera vez.
static func profile_for(data: Dictionary, character: String) -> Dictionary:
	var pers: Dictionary = data.get("personajes", {})
	if not pers.has(character):
		pers[character] = {
			"combates": 0,
			"cartas_ataque": 0,     # cuántos ataques has jugado en total
			"cartas_skill": 0,      # cuántas habilidades
			"bloqueo_medio": 0.0,   # cuánto sueles tener puesto cuando te pegan
			"tacticas": {},         # táctica -> cuánto te duele
			"muertes": {},          # táctica -> veces que te ha rematado
		}
		data["personajes"] = pers
	return pers[character]


## Digiere el resumen de UN combate (`CombatEngine.result()["brain"]`).
## Todo entra con media móvil: un mal día no reescribe lo aprendido.
static func digest(data: Dictionary, character: String, summary: Dictionary) -> void:
	if summary.is_empty():
		return
	var prof := profile_for(data, character)
	prof["combates"] = int(prof.get("combates", 0)) + 1
	prof["cartas_ataque"] = int(prof.get("cartas_ataque", 0)) + int(summary.get("ataques", 0))
	prof["cartas_skill"] = int(prof.get("cartas_skill", 0)) + int(summary.get("skills", 0))
	var bloq_hoy := float(summary.get("bloqueo_medio", 0.0))
	prof["bloqueo_medio"] = float(prof.get("bloqueo_medio", bloq_hoy)) * (1.0 - ALPHA) \
		+ bloq_hoy * ALPHA
	var tacticas: Dictionary = prof.get("tacticas", {})
	for key in summary.get("tacticas", {}):
		var nuevo := float(summary["tacticas"][key])
		var viejo := float(tacticas.get(key, nuevo))
		tacticas[key] = viejo * (1.0 - ALPHA) + nuevo * ALPHA
	prof["tacticas"] = tacticas
	# Lo que te MATA no se promedia: se cuenta. Una táctica que ya te ha rematado
	# una vez es información demasiado buena para diluirla.
	if String(summary.get("muerto_por", "")) != "":
		var muertes: Dictionary = prof.get("muertes", {})
		var k := String(summary["muerto_por"])
		muertes[k] = int(muertes.get(k, 0)) + 1
		prof["muertes"] = muertes
	data["personajes"][character] = prof
