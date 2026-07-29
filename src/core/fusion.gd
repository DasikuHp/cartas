class_name Fusion
extends RefCounted
## Fusión (gene splicing) — GDD §4.1, topes anti-degeneración D7:
## máx 1 fusión por carta (las híbridas no re-fusionan), TODAS las familias fusionan
## entre sí (excepciones en data/fusion_rules.json), coste = min+1, herencia de AMBOS
## arrays de efectos EFECTIVOS (upgrades incluidos) y MAX de contadores, jamás suma.
## El plasma es el recurso raro: solo lo sueltan élite/jefe (drops_plasma), así
## que ninguna híbrida existe antes de la élite — ese es el suelo del acto 1
## (contrato en test_fusion_floor.gd).
## Bloqueo anti-feel-bad (§4.2): no se consume una carta referenciada como
## huésped POR ID por un simbionte del mazo. Un host "family:X" no bloquea:
## una familia no se agota con una fusión (siempre se puede cosechar más).


## Receta autorada y DIRECCIONAL: `a` es el PRINCIPAL. A+B y B+A son entradas
## distintas y producen cartas distintas — antes esto emparejaba en los dos
## sentidos y la dirección no servía de nada.
static func recipe_for(a: CardInstance, b: CardInstance, db: Db) -> String:
	if a.is_hybrid() or b.is_hybrid():
		return ""
	for r in db.fusion_recipes:
		if r.get("a", "") == a.template_id and r.get("b", "") == b.template_id:
			return r.get("into", "")
	return ""


## ¿Este par tiene receta en ALGÚN sentido? Es lo que decide si se PERMITE
## fusionar; cuál sale lo decide `recipe_for` con el orden que elija el jugador.
static func has_recipe_either_way(a: CardInstance, b: CardInstance, db: Db) -> bool:
	return recipe_for(a, b, db) != "" or recipe_for(b, a, db) != ""


## TODO FUSIONA CON TODO. Quedan tres puertas, y ninguna es de contenido:
##
##   sin_plasma       el grifo. Es el ÚNICO limitador de cuántas veces subes.
##   misma_instancia  una carta no se funde consigo misma; hacen falta dos objetos.
##   carta_spec       una plantilla sin efectos daría una fusión vacía.
##
## Se cayeron dos que sí lo eran:
##
## **`hibrida_no_refusiona`** era el tope D7 contra la degeneración de `_merge`, la
## fusión genérica que concatenaba efectos. Con la escalera el resultado ya no es
## una concatenación sino una carta AUTORADA de su peldaño, y volver a fusionar es
## justamente cómo se sube: sin quitarlo, la escalera no podía pasar del peldaño 2 y
## los peldaños 2+2 eran inalcanzables. Lo que impide la degeneración ahora es el
## contrato aritmético de `test_fusion_floor.gd`, que mira cada peldaño escrito.
##
## **`huesped_de_simbionte`** impedía consumir una carta que otra nombraba por id.
## Era anti-feel-bad y solo disparaba en un par de toda la baraja; a cambio cerraba
## una puerta, y aquí mandan las opciones. Si te comes al huésped, la simbiosis
## simplemente no se cumple — que es lo mismo que pasa si no lo tienes en la mano.
static func can_fuse(a: CardInstance, b: CardInstance, _deck: Array, plasma: int, db: Db) -> Dictionary:
	if plasma < 1:
		return _no("sin_plasma")
	if a == b:
		return _no("misma_instancia")
	if not a.is_implemented(db) or not b.is_implemented(db):
		return _no("carta_spec")
	# Mazos distintos no se funden: el par cruzado no existe en ninguna tabla
	# autorada y caería siempre al _merge genérico — justo lo vetado.
	if db.card(a.template_id).deck != db.card(b.template_id).deck:
		return _no("mazos_distintos")
	# Una receta es una excepción autorada: manda sobre la regla de familias.
	if recipe_for(a, b, db) == "" \
			and not compatible(db.card(a.template_id).family, db.card(b.template_id).family, db.fusion_blocked):
		return _no("familias_incompatibles")
	return {"ok": true, "reason": ""}


## Crea la híbrida. NO consume plasma ni toca el deck: eso es del llamador (RunState).
## `allow_recipe` a false lo usan los brazos ABERRACIÓN y VESTIGIO de la cámara:
## una receta de par concreto es la punta LIMPIA del tenedor y sólo vale para el
## ascenso. Sin este freno, un par con receta devolvía la MISMA carta por los tres
## brazos —el tenedor ofrecía tres veces lo mismo— porque la receta cortocircuita
## antes de que el brazo pueda decir nada.
static func fuse(a: CardInstance, b: CardInstance, db: Db, p_uid: int,
		allow_recipe: bool = true) -> CardInstance:
	# Punta de tenedor: el par tiene receta, así que el resultado es una CARTA
	# REAL con su plantilla, no una híbrida. Por eso puede volver a fusionarse si
	# alguna receta la usa: el tope de "una fusión por carta" solo vigila la
	# fusión genérica, que es la que degenera.
	var into := recipe_for(a, b, db) if allow_recipe else ""
	if into != "":
		var named := CardInstance.create(into, p_uid)
		named.times_played = maxi(a.times_played, b.times_played)
		named.seals = Seals.inherit(a, b)
		return named
	var ta := db.card(a.template_id)
	var tb := db.card(b.template_id)
	var h := CardInstance.create(a.template_id, p_uid)
	h.fusion_lineage = [a.template_id, b.template_id]
	h.fusion_name = ta.name + "-" + tb.name
	h.fusion_type = "attack" if (ta.type == "attack" or tb.type == "attack") else "skill"
	h.fusion_cost = mini(a.effective_cost(db), b.effective_cost(db)) + 1
	h.fusion_families = [ta.family, tb.family]
	h.fusion_effects = a.effective_effects(db) + b.effective_effects(db)
	h.fusion_symbiosis = a.effective_symbiosis(db) + b.effective_symbiosis(db)
	h.fusion_text = a.display_text(db) + " " + b.display_text(db)
	h.times_played = maxi(a.times_played, b.times_played)
	# Un sello es para siempre: lo nacido hereda los de ambos padres.
	h.seals = Seals.inherit(a, b)
	return h


## POR DEFECTO TODO PAR FUSIONA, incluida una familia consigo misma. `blocked` son
## las EXCEPCIONES, y hoy está vacía.
##
## Era al revés —una whitelist de tres pares— y esa lista era la restricción que más
## juego tapaba: los 32 arquetipos autorados cubren los 16 pares ORDENADOS de
## familia, así que la whitelist dejaba 10 de esas 16 puertas cerradas sobre
## contenido que ya estaba escrito. Invertirla no añade cartas, destapa las que ya
## había. La perilla sigue existiendo para cerrar un par concreto en balanceo.
static func compatible(fam_a: String, fam_b: String, blocked: Array) -> bool:
	for p in blocked:
		if (p[0] == fam_a and p[1] == fam_b) or (p[0] == fam_b and p[1] == fam_a):
			return false
	return true


## Hosts (por id de plantilla) referenciados por simbiontes que SOBREVIVEN a la
## fusión — el mazo menos a y b: si el propio simbionte se fusiona, libera a su huésped.
static func _surviving_symbiont_hosts(deck: Array, a: CardInstance, b: CardInstance, db: Db) -> Dictionary:
	var out: Dictionary = {}
	for ci in deck:
		if ci == a or ci == b:
			continue
		for block in ci.effective_symbiosis(db):
			var host: String = block.get("host", "")
			if host != "" and not host.begins_with("family:"):
				out[host] = true
	return out


static func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
