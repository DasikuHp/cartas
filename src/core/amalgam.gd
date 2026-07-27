class_name Amalgam
extends RefCounted
## AMALGAMAMIENTO — la fusión con TIERS y DIRECCIÓN.
##
## A+B no es lo mismo que B+A: el PRIMERO es el principal, y quien manda decide
## qué sale. El tier de cada carta (`tier` en cards.json, 1 por defecto) mide su
## rango; los tiers negativos son cartas corruptas.
##
##   principal >= secundaria  →  ASCENSO
##       El principal absorbe. Sus efectos se DUPLICAN y hereda los del otro.
##       Sube un tier. Es la vía limpia.
##
##   principal <  secundaria  →  el principal no puede contener lo que absorbe,
##       y el jugador elige entre dos salidas:
##
##       ABERRACIÓN  el poder escala con la DIFERENCIA de tiers, y con ella la
##                   maldición. Inversamente proporcional: cuanto más te pasas,
##                   más te da y más te cobra. Tier negativo.
##       VESTIGIO    poco pero limpio: un efecto menor, sin maldición.
##
## **Nada de escalado en la vía normal.** Cada brazo devuelve una CARTA AUTORADA de
## `data/fusion_archetypes.json`, indexada por el par ORDENADO de familias. Antes
## esto sumaba importes y aplicaba un x1.25 de sinergia, y daba variedad aparente:
## todas las fusiones se sentían igual porque eran la misma operación con otros
## números. Ahora cada combinación tiene nombre y mecánica propias, y A+B y B+A son
## entradas distintas del JSON — la dirección no multiplica, cambia de carta.
##
## Un par CONCRETO con receta en `fusion_rules.json` manda sobre el arquetipo, y si
## algún día apareciera un par de familias SIN arquetipo escrito, `_merge` sigue ahí
## como red: peor carta, pero carta. Prioridad: receta > arquetipo > merge.
##
## Las maldiciones son pasivas de MAZO, no efectos de carta: pesan mientras esa
## carta esté en el mazo, aunque no la juegues nunca. Ese es el coste real.

const MODE_ASCENSO := "ascenso"
const MODE_ABERRACION := "aberracion"
const MODE_VESTIGIO := "vestigio"

## Maldiciones disponibles, de menos a más brutal. La UI las explica con
## `curse_text`; una maldición que no se entiende antes de aceptarla es una
## trampa, no una decisión.
const CURSES := ["sangria", "fragil", "ciego", "sin_ataque"]

const CURSE_TEXT := {
	"sangria": "Pierdes 2 de vida al empezar cada turno.",
	"fragil": "Empiezas cada turno con 1 de energía menos.",
	"ciego": "Robas 1 carta menos cada turno.",
	"sin_ataque": "No puedes jugar cartas de ataque.",
}


static func tier_of(ci: CardInstance, db: Db) -> float:
	if not is_zero_approx(ci.tier_override):
		return ci.tier_override
	if ci.is_hybrid():
		return 2.0
	return float(db.card(ci.template_id).tier)


## Qué saldría de amalgamar `principal` con `secundaria`, SIN crearlo. La UI
## pinta esto antes de que el jugador confirme.
##
## LOS TRES BRAZOS ESTÁN SIEMPRE. Antes el tenedor solo se abría si te pasabas de
## rango: fusionar dentro de tu rango era un botón con una sola salida, y eso no es
## una decisión. Ahora subir limpio, subir corrupto o quedarse con las sobras se
## elige SIEMPRE, y a qué altura cae cada brazo lo dice la escalera (`rung.gd`).
static func preview(principal: CardInstance, secundaria: CardInstance, db: Db) -> Dictionary:
	if principal == secundaria:
		return {"ok": false, "reason": "misma_instancia", "modes": []}
	if not principal.is_implemented(db) or not secundaria.is_implemented(db):
		return {"ok": false, "reason": "carta_spec", "modes": []}
	var tp := tier_of(principal, db)
	var ts := tier_of(secundaria, db)
	var rungs := {
		MODE_ASCENSO: Rung.ascenso(tp, ts),
		MODE_ABERRACION: Rung.aberracion(tp, ts),
		MODE_VESTIGIO: Rung.vestigio(tp, ts),
	}
	return {
		"ok": true, "reason": "",
		"tiers": [tp, ts],                 # los rangos que ENTRAN: la clave los usa ordenados
		"gap": ts - tp,
		"tier": rungs[MODE_ASCENSO],       # el peldaño del brazo limpio
		"rungs": rungs,
		"modes": [MODE_ASCENSO, MODE_ABERRACION, MODE_VESTIGIO],
		"curses": _curses_for(rungs[MODE_ABERRACION]),
		"recipe": Fusion.recipe_for(principal, secundaria, db),
	}


## La factura del brazo negro, y la marca la ALTURA del peldaño al que caes, no la
## distancia entre los padres: bajar a −4 cuesta lo mismo hayas llegado como hayas
## llegado.
static func _curses_for(rung: float) -> Array:
	var out: Array = []
	for i in Rung.curse_count(rung):
		out.append(CURSES[i])
	return out


## Crea la carta. `mode` debe ser uno de los `modes` que devolvió `preview`.
static func make(principal: CardInstance, secundaria: CardInstance, db: Db,
		p_uid: int, mode: String) -> CardInstance:
	var pv := preview(principal, secundaria, db)
	if not pv["ok"] or not (pv["modes"] as Array).has(mode):
		return null
	match mode:
		MODE_ASCENSO:
			return _ascenso(principal, secundaria, db, p_uid, pv)
		MODE_ABERRACION:
			return _aberracion(principal, secundaria, db, p_uid, pv)
		_:
			return _vestigio(principal, secundaria, db, p_uid, pv)


## Clave de arquetipo: el par ORDENADO de familias. Es la unidad autorable — 4x4
## combinaciones en vez de los 306 pares ordenados de cartas, que no se pueden
## escribir a mano y que con una fórmula darían variedad aparente y cero decisiones.
static func family_key(a: CardInstance, b: CardInstance, db: Db) -> String:
	return "%s>%s" % [_family_of(a, db), _family_of(b, db)]


## Nombre de fichero de la ilustración de un brazo. El ">" del par de familias no
## vale en una ruta, así que se sustituye por "_".
static func art_key(arm: String, key: String) -> String:
	return "fusion/%s_%s" % [arm, key.replace(">", "_")]


## Lo mismo para un peldaño: la clave ya trae el brazo dentro, y hay que limpiarle
## la barra, el más y el punto decimal para que sea un nombre de fichero.
static func rung_art_key(key: String) -> String:
	return "fusion/" + key.replace("/", "_").replace("+", "_").replace(".", "-")


## LA CADENA DE MANDO de qué carta sale. De más específico a más genérico:
##
##   1. PELDAÑO con familia   `ascenso/1+2/fauces`      lo que se escribe a mano
##   2. PELDAÑO a secas       `ascenso/1+2`             ese peldaño, sin sabor
##   3. PAR DE FAMILIAS       `fauces>glandulas`        la tabla vieja, como red
##   4. `{}`                  → el llamador cae a `_merge`
##
## Nunca se salta un escalón: si el peldaño existe manda el peldaño, y la tabla de
## familias solo contesta donde la escalera todavía no está escrita.
static func _pick(db: Db, arm: String, pv: Dictionary, a: CardInstance,
		b: CardInstance) -> Dictionary:
	var tiers: Array = pv.get("tiers", [1.0, 1.0])
	var fam := _family_of(a, db)
	var por_peldano := db.rung(arm, tiers[0], tiers[1], fam)
	if not por_peldano.is_empty():
		var k := Rung.key(arm, tiers[0], tiers[1], fam)
		if db.rungs.get(k, {}).is_empty():
			k = Rung.rung_key(arm, tiers[0], tiers[1])
		por_peldano["_art"] = rung_art_key(k)
		return por_peldano
	var fkey := family_key(a, b, db) if arm != MODE_VESTIGIO else fam
	var arch := db.archetype(arm, fkey)
	if not arch.is_empty():
		arch["_art"] = art_key(arm, fkey)
	return arch


static func _family_of(ci: CardInstance, db: Db) -> String:
	var fams := ci.effective_families(db)
	return String(fams[0]) if not fams.is_empty() else "ninguna"


## Vuelca una carta autorada del JSON sobre la instancia nacida.
static func _apply_archetype(h: CardInstance, arch: Dictionary, tier: float,
		art_key: String = "") -> void:
	h.fusion_name = String(arch["name"])
	h.fusion_type = String(arch["type"])
	h.fusion_cost = int(arch["cost"])
	h.fusion_effects = (arch["effects"] as Array).duplicate(true)
	h.fusion_text = String(arch["text"])
	h.fusion_art = String(arch.get("_art", art_key))
	h.tier_override = tier


static func _ascenso(a: CardInstance, b: CardInstance, db: Db, p_uid: int,
		pv: Dictionary) -> CardInstance:
	# Si el par CONCRETO tiene punta de tenedor autorada, manda la receta.
	if pv.get("recipe", "") != "":
		var named := CardInstance.create(pv["recipe"], p_uid)
		named.tier_override = db.card(pv["recipe"]).tier
		named.seals = Seals.inherit(a, b)
		return named
	var h := Fusion.fuse(a, b, db, p_uid)
	# Y si no, manda la escalera. La identidad la pone el PRINCIPAL, así que 1+2 y
	# 2+1 son entradas distintas de la tabla y por tanto cartas distintas: la
	# dirección no es un multiplicador, es otra carta.
	var arch := _pick(db, MODE_ASCENSO, pv, a, b)
	if not arch.is_empty():
		_apply_archetype(h, arch, float(pv["tier"]))
		return h
	# Sin arquetipo escrito se cae a la fusión de importes. El principal llega
	# ENTERO; lo absorbido llega mermado. Donde coinciden, se suman y encima
	# sinergian. Por eso A+B y B+A siguen siendo cartas distintas incluso aquí: la
	# identidad y el efecto dominante los pone el primero.
	h.fusion_effects = _merge(a.effective_effects(db), b.effective_effects(db),
		1.0, 0.6, 1.25)
	h.fusion_name = "%s injertado con %s" % [a.display_name(db), b.display_name(db)]
	h.fusion_text = _describe(h.fusion_effects, db)
	h.fusion_type = a.effective_type(db)          # la identidad es del principal
	h.fusion_cost = maxi(a.effective_cost(db), b.effective_cost(db))
	h.tier_override = float(pv["tier"])
	return h


static func _aberracion(a: CardInstance, b: CardInstance, db: Db, p_uid: int,
		pv: Dictionary) -> CardInstance:
	var h := Fusion.fuse(a, b, db, p_uid)
	# El brazo negro te da más de lo que puedes contener, y la factura la pone la
	# ALTURA del peldaño al que caes.
	var rung: float = (pv["rungs"] as Dictionary)[MODE_ABERRACION]
	var arch := _pick(db, MODE_ABERRACION, pv, a, b)
	if not arch.is_empty():
		_apply_archetype(h, arch, rung)
	else:
		# Red: lo que entra viene AMPLIFICADO por lo hondo que hayas bajado, y esa
		# misma hondura es la que te cobra la maldición.
		h.fusion_effects = _merge(a.effective_effects(db), b.effective_effects(db),
			1.0, absf(rung) - 1.0, 1.35)
		h.fusion_name = "Aberración: " + a.display_name(db)
		h.fusion_type = a.effective_type(db)
		h.fusion_cost = maxi(1, a.effective_cost(db))
		h.fusion_text = _describe(h.fusion_effects, db)
		h.tier_override = rung
	h.curses = (pv["curses"] as Array).duplicate()
	var costes: Array = []
	for c in h.curses:
		costes.append(CURSE_TEXT.get(c, c))
	h.fusion_text = "%s\nMALDICIÓN — %s" % [h.fusion_text, " ".join(costes)]
	return h


static func _vestigio(a: CardInstance, b: CardInstance, db: Db, p_uid: int,
		_pv: Dictionary) -> CardInstance:
	var h := Fusion.fuse(a, b, db, p_uid)
	# Lo que queda cuando no puedes contener nada: un rastro del PRINCIPAL y ya.
	# Por eso el vestigio va por familia suelta — no recuerda al otro.
	var arch := _pick(db, MODE_VESTIGIO, _pv, a, b)
	if not arch.is_empty():
		_apply_archetype(h, arch, Rung.VESTIGIO_RUNG)
		return h
	# Red: limpio pero pobre, de lo que absorbes solo queda un rastro.
	h.fusion_effects = _merge(a.effective_effects(db), b.effective_effects(db),
		1.0, 0.34, 1.0)
	h.fusion_name = "Vestigio: " + a.display_name(db)
	h.fusion_type = a.effective_type(db)
	h.fusion_cost = maxi(1, a.effective_cost(db))
	h.tier_override = Rung.VESTIGIO_RUNG
	h.fusion_text = _describe(h.fusion_effects, db) + "
Sin maldición."
	return h


## Clave de emparejamiento: dos efectos "son lo mismo" si comparten operación,
## poder y objetivo.
static func _key(e: Dictionary) -> String:
	return "%s|%s|%s" % [e.get("op", ""), e.get("power", ""), e.get("target", "")]


static func _amount_key(e: Dictionary) -> String:
	if e.get("op", "") == "apply_power":
		return "stacks"
	return "amount"


static func _scale_one(e: Dictionary, k: float) -> Dictionary:
	var c: Dictionary = e.duplicate(true)
	var op: String = c.get("op", "")
	# `draw` y `energy` NO se escalan: multiplicar robo o energía rompe el
	# balance mucho antes que multiplicar daño.
	if op in ["draw", "energy", "exhaust_self"]:
		return c
	var ak := _amount_key(c)
	if c.has(ak):
		c[ak] = maxi(1, int(round(float(c[ak]) * k)))
	return c


## FUNDE dos listas de efectos en UNA carta nueva.
##
## No concatena: empareja cada efecto del principal con el primer efecto AÚN
## LIBRE del secundario que sea "lo mismo", y los suma con un bonus de sinergia.
## Lo que no encuentra pareja pasa con su propia escala. El emparejamiento es
## entre listas y nunca dentro de una, así que un multigolpe (dos `damage` de 3)
## sigue siendo multigolpe y no colapsa en un solo `damage` de 6 — que sería
## otra carta distinta frente a Espinas.
static func _merge(primary: Array, secondary: Array, kp: float, ks: float,
		synergy: float) -> Array:
	var used := {}
	var out: Array = []
	for pe in primary:
		var p: Dictionary = pe as Dictionary
		var pair := -1
		for i in secondary.size():
			if used.has(i):
				continue
			if _key(secondary[i] as Dictionary) == _key(p):
				pair = i
				break
		if pair < 0:
			out.append(_scale_one(p, kp))
			continue
		used[pair] = true
		var s: Dictionary = secondary[pair] as Dictionary
		var ak := _amount_key(p)
		var merged := _scale_one(p, kp)
		if merged.has(ak) and s.has(ak):
			var total := float(p[ak]) * kp + float(s[ak]) * ks
			merged[ak] = maxi(1, int(round(total * synergy)))
		out.append(merged)
	# Lo del secundario que no encontró pareja entra mermado.
	for i in secondary.size():
		if not used.has(i):
			out.append(_scale_one(secondary[i] as Dictionary, ks))
	return out


## Texto de reglas generado del resultado real: una carta creada no puede
## heredar los textos de sus padres, porque los números ya no son los suyos.
static func _describe(effects: Array, _db: Db) -> String:
	var partes: Array = []
	for e in effects:
		var d: Dictionary = e as Dictionary
		match d.get("op", ""):
			"damage":
				partes.append("Inflige %d de daño." % int(d.get("amount", 0)))
			"block":
				partes.append("Gana %d de bloqueo." % int(d.get("amount", 0)))
			"heal":
				partes.append("Cura %d." % int(d.get("amount", 0)))
			"draw":
				partes.append("Roba %d." % int(d.get("amount", 0)))
			"energy":
				partes.append("Gana %d de energía." % int(d.get("amount", 0)))
			"apply_power":
				partes.append("Aplica %d de %s." % [int(d.get("stacks", 0)),
					Powers.label_of(String(d.get("power", "")))])
			"exhaust_self":
				partes.append("Consumir.")
	return " ".join(partes)
