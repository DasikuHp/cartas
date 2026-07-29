class_name Amalgam
extends RefCounted
## AMALGAMAMIENTO — la fusión con TIERS y DIRECCIÓN.
##
## A+B no es lo mismo que B+A: el PRIMERO es el principal, y quien manda decide
## qué sale. El tier de cada carta (`tier` en cards.json, 1 por defecto) mide su
## rango; los tiers negativos son cartas corruptas.
##
## UNA SOLA SALIDA (29 jul). Antes había tenedor —ascenso, aberración, vestigio—
## y dos de los tres brazos eran castigos: una carta peor y una carta maldita. Un
## menú donde dos opciones son trampas no es una decisión, es un peaje. Ahora
## A+B da C, y punto: el principal absorbe, sube de peldaño y sale una carta
## nueva con su nombre, su arte y sus reglas.
##
## La decisión sigue estando, y está donde importa: QUÉ dos cartas metes y en qué
## ORDEN, porque A+B y B+A son entradas distintas de la tabla.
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
## Los dos brazos retirados. Las constantes siguen existiendo porque hay saves y
## grimorios que los tienen escritos, y porque `make` aún sabe fabricarlos para
## los tests; el juego no los ofrece nunca.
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
## Devuelve UNA salida. Todas las parejas valen —cualquier peldaño con cualquier
## otro, de cualquiera de los tres mazos— y ninguna trae maldición: descubrir qué
## da cada par es el objetivo, y descubrirlo no puede castigarte.
static func preview(principal: CardInstance, secundaria: CardInstance, db: Db) -> Dictionary:
	if principal == secundaria:
		return {"ok": false, "reason": "misma_instancia", "modes": []}
	if not principal.is_implemented(db) or not secundaria.is_implemented(db):
		return {"ok": false, "reason": "carta_spec", "modes": []}
	var tp := tier_of(principal, db)
	var ts := tier_of(secundaria, db)
	var rungs := {MODE_ASCENSO: Rung.ascenso(tp, ts)}
	return {
		"ok": true, "reason": "",
		"tiers": [tp, ts],                 # los rangos que ENTRAN: la clave los usa ordenados
		"gap": ts - tp,
		"tier": rungs[MODE_ASCENSO],       # el peldaño al que sube
		"rungs": rungs,
		"modes": [MODE_ASCENSO],
		"curses": [],                      # ninguna: la fusión ya no maldice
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
## Crea la carta. En el juego `mode` es siempre ASCENSO; los otros dos sólo los
## piden los tests y el harness, que comprueban que la escalera vieja sigue
## calculando lo que calculaba.
static func make(principal: CardInstance, secundaria: CardInstance, db: Db,
		p_uid: int, mode: String = MODE_ASCENSO) -> CardInstance:
	var pv := preview(principal, secundaria, db)
	if not pv["ok"]:
		return null
	if mode != MODE_ASCENSO:
		pv["rungs"] = {
			MODE_ABERRACION: Rung.aberracion(pv["tiers"][0], pv["tiers"][1]),
			MODE_VESTIGIO: Rung.vestigio(pv["tiers"][0], pv["tiers"][1]),
		}
		pv["curses"] = _curses_for(float(pv["rungs"].get(MODE_ABERRACION, 0.0)))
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
		# EL `_art` ESCRITO A MANO MANDA. Cada peldaño lleva el id de una carta que
		# ya existe en su mazo (`data/rungs.json`), y esa es su cara. Sólo si un
		# peldaño no lo trae se cae al nombre de fichero por convención — que hoy
		# no existe en disco, así que sin esto TODAS las fusiones se quedaban sin
		# ilustración por mucho `_art` que tuvieran escrito.
		if not por_peldano.has("_art"):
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


## LA FIRMA DE LA ABSORBIDA. El peldaño da el esqueleto —nombre, arte, coste y
## efectos— pero el esqueleto solo depende de la ALTURA y de la FAMILIA del
## principal, así que sin esto Chispazo+Muro y Doble Llama+Muro daban exactamente
## la misma carta. Fusionar tiene que ser absoluto: cada par, una carta.
##
## Así que lo absorbido deja su marca: su efecto dominante, A LA MITAD, y su
## nombre pegado al del peldaño. Media potencia y no entera porque el peldaño ya
## está balanceado por sí solo; lo que aporta la firma es identidad, no números.
static func _injertar_firma(h: CardInstance, principal: CardInstance,
		absorbida: CardInstance, db: Db) -> void:
	var firma := _firma_de(absorbida, db)
	if not firma.is_empty():
		_fundir_firma(h.fusion_effects, firma)
	# El nombre dice de dónde sale: el peldaño manda, y detrás van las dos que
	# entraron. Sin el apodo del PRINCIPAL, dos cartas de la misma familia y el
	# mismo rango daban exactamente el mismo nombre al absorber lo mismo — y ahí
	# fusionar dejaba de ser un hallazgo por pareja.
	h.fusion_name = "%s · %s+%s" % [h.fusion_name,
		_apodo(principal.display_name(db)), _apodo(absorbida.display_name(db))]
	# El texto se REESCRIBE desde los efectos que de verdad tiene: el del peldaño
	# ya no vale en cuanto se le injerta algo.
	h.fusion_text = _describe(h.fusion_effects, db)


## LA CARA NUNCA ES LA DE LO QUE ENTRA. Cada peldaño trae dos artes escritos
## (`_art` y `_art2`, ambos de cartas que ya existen en ese mazo); si el primero
## resulta ser justo una de las dos que estás fusionando, se usa el segundo. Ver
## la foto de un padre era lo que hacía sentir que fusionar no cambiaba nada.
static func _sin_cara_de_padre(h: CardInstance, a: CardInstance, b: CardInstance,
		arch: Dictionary) -> void:
	if h.fusion_art != a.template_id and h.fusion_art != b.template_id:
		return
	for clave in ["_art2", "_art3"]:
		var alt := String(arch.get(clave, ""))
		if alt != "" and alt != a.template_id and alt != b.template_id:
			h.fusion_art = alt
			return


## La firma NO se encadena, se FUNDE. Si la carta ya hacía lo mismo, se le suma
## al importe; sólo se añade una línea nueva cuando aporta algo que no había.
## Encadenarla dejaba textos de tres frases ("Inflige 9… Inflige 1…") que no
## caben en la caja de reglas y que además se leen como una carta mal escrita.
static func _fundir_firma(effects: Array, firma: Dictionary) -> void:
	var op := String(firma.get("op", ""))
	for e in effects:
		var d: Dictionary = e as Dictionary
		if String(d.get("op", "")) != op:
			continue
		# `block` y `heal` se escriben a veces sin `target` porque van a uno mismo
		# por defecto. Comparando en crudo, "" y "self" no casaban y la firma se
		# añadía como línea suelta en vez de sumarse — justo el texto de tres
		# frases que este método existe para evitar.
		var t_efecto := String(d.get("target", "self" if op in ["block", "heal"] else ""))
		var t_firma := String(firma.get("target", "self" if op in ["block", "heal"] else ""))
		if t_efecto != t_firma:
			continue
		if op == "apply_power" and d.get("power", "") != firma.get("power", ""):
			continue
		var campo := "stacks" if op == "apply_power" else "amount"
		d[campo] = int(d.get(campo, 0)) + int(firma.get(campo, 0))
		return
	effects.append(firma)


## El efecto dominante de una carta, reducido a la mitad. Se busca en el orden en
## que se lee una carta: lo que hace daño manda sobre lo que protege, y lo que
## protege sobre lo que da recursos.
static func _firma_de(ci: CardInstance, db: Db) -> Dictionary:
	var effs := ci.effective_effects(db)
	# Una tirada firma con su brazo bueno: es lo que la carta promete.
	var planos: Array = []
	for e in effs:
		var d: Dictionary = e as Dictionary
		if d.get("op", "") == "flip":
			planos.append_array((d.get("win", []) as Array))
		else:
			planos.append(d)
	for op in ["damage", "apply_power", "block", "draw", "energy"]:
		for e in planos:
			var d: Dictionary = e as Dictionary
			if d.get("op", "") != op:
				continue
			var out := d.duplicate(true)
			match op:
				"damage":
					out["amount"] = maxi(1, int(d.get("amount", 2)) / 2)
				"apply_power":
					out["stacks"] = maxi(1, int(d.get("stacks", 2)) / 2)
				"block":
					out["amount"] = maxi(1, int(d.get("amount", 2)) / 2)
				_:
					out["amount"] = 1
			return out
	return {}


## Con qué palabra se apellida la fusión: la primera del nombre de la absorbida
## que no sea un artículo. "Muro de Escarcha" → "Muro"; "LA SUPERNOVA" → "SUPERNOVA".
static func _apodo(nombre: String) -> String:
	var vacias := ["el", "la", "los", "las", "de", "del", "un", "una"]
	for palabra in nombre.split(" ", false):
		if not vacias.has(String(palabra).to_lower()):
			return String(palabra)
	return nombre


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
		# Lo jugado se hereda igual que en `Fusion.fuse`: si no, una carta con
		# Sello del Hambre perdía todo lo acumulado al fusionarse por receta y no
		# por peldaño — la misma acción con dos resultados distintos.
		named.times_played = maxi(a.times_played, b.times_played)
		return named
	var h := Fusion.fuse(a, b, db, p_uid, false)
	# Y si no, manda la escalera. La identidad la pone el PRINCIPAL, así que 1+2 y
	# 2+1 son entradas distintas de la tabla y por tanto cartas distintas: la
	# dirección no es un multiplicador, es otra carta.
	var arch := _pick(db, MODE_ASCENSO, pv, a, b)
	if not arch.is_empty():
		_apply_archetype(h, arch, float(pv["tier"]))
		_injertar_firma(h, a, b, db)
		_sin_cara_de_padre(h, a, b, arch)
		return h
	# Sin arquetipo escrito se cae a la fusión de importes. El principal llega
	# ENTERO; lo absorbido llega mermado. Donde coinciden, se suman y encima
	# sinergian. Por eso A+B y B+A siguen siendo cartas distintas incluso aquí: la
	# identidad y el efecto dominante los pone el primero.
	h.fusion_effects = _merge(a.effective_effects(db), b.effective_effects(db),
		1.0, 0.6, 1.25)
	h.fusion_name = _coined_name(MODE_ASCENSO, a, db)
	h.fusion_text = _describe(h.fusion_effects, db)
	h.fusion_type = a.effective_type(db)          # la identidad es del principal
	h.fusion_cost = maxi(a.effective_cost(db), b.effective_cost(db))
	h.tier_override = float(pv["tier"])
	return h


static func _aberracion(a: CardInstance, b: CardInstance, db: Db, p_uid: int,
		pv: Dictionary) -> CardInstance:
	var h := Fusion.fuse(a, b, db, p_uid, false)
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
		h.fusion_name = _coined_name(MODE_ABERRACION, a, db)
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
	var h := Fusion.fuse(a, b, db, p_uid, false)
	# Lo que queda cuando no puedes contener nada: un rastro del PRINCIPAL y ya.
	# Por eso el vestigio va por familia suelta — no recuerda al otro.
	var arch := _pick(db, MODE_VESTIGIO, _pv, a, b)
	if not arch.is_empty():
		_apply_archetype(h, arch, Rung.VESTIGIO_RUNG)
		return h
	# Red: limpio pero pobre, de lo que absorbes solo queda un rastro.
	h.fusion_effects = _merge(a.effective_effects(db), b.effective_effects(db),
		1.0, 0.34, 1.0)
	h.fusion_name = _coined_name(MODE_VESTIGIO, a, db)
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
## NOMBRE PROPIO para lo que nace por la red aritmética. Antes se llamaba
## "Aberración: <nombre del padre>" o "<A> injertado con <B>", así que la carta
## nueva salía llevando el nombre —y con el arte heredado, la CARA— de uno de sus
## padres: fusionar no se notaba. Una fusión es una carta nueva o no es nada, y
## eso empieza por cómo se llama.
##
## Esto es sólo la RED: lo normal es que responda una carta autorada de la
## escalera. Si ves estos nombres en el juego, es que falta autorar ese peldaño.
const COINED := {
	MODE_ASCENSO: ["Quimera", "Injerto", "Amasijo", "Simbionte"],
	MODE_ABERRACION: ["Aberración", "Engendro", "Deformidad", "Blasfemia"],
	MODE_VESTIGIO: ["Vestigio", "Rastro", "Jirón", "Resto"],
}


static func _coined_name(arm: String, principal: CardInstance, db: Db) -> String:
	var motes: Array = COINED.get(arm, COINED[MODE_ASCENSO])
	var fams := principal.effective_families(db)
	var fam := String(fams[0]) if not fams.is_empty() else "ninguna"
	# El mote lo elige la familia, no el azar: la misma vía da siempre el mismo
	# nombre, que es lo que permite reconocerla.
	var idx := absi(hash(fam)) % motes.size()
	return "%s de %s" % [motes[idx], fam]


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
