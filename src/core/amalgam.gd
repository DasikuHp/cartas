class_name Amalgam
extends RefCounted
## AMALGAMAMIENTO — la fusión con TIERS y DIRECCIÓN.
##
## A+B no es lo mismo que B+A: el PRIMERO es el principal, y quien manda decide
## qué sale. El tier de cada carta (`tier` en cards.json, 1 por defecto) mide su
## rango; los tiers negativos son cartas corruptas.
##
##   principal >= secundaria  →  ASCENSO, la vía limpia. Sube un tier, sin factura.
##   principal <  secundaria  →  no puedes contener lo que absorbes, y eliges:
##       ABERRACIÓN  te da más de lo que cabe, y te lo cobra con una maldición
##                   tanto peor cuanto más te pasaste de rango. Tier negativo.
##       VESTIGIO    lo que queda: un rastro del principal, y ninguna deuda.
##
## **Nada de escalado.** Cada brazo devuelve una CARTA AUTORADA de
## `data/fusion_archetypes.json`, indexada por el par ORDENADO de familias. Antes
## esto sumaba importes y aplicaba un x1.25 de sinergia, y daba variedad aparente:
## todas las fusiones se sentían igual porque eran la misma operación con otros
## números. Ahora cada combinación tiene nombre y mecánica propias, y A+B y B+A son
## entradas distintas del JSON — la dirección no multiplica, cambia de carta.
##
## Un par CONCRETO con receta en `fusion_rules.json` manda sobre el arquetipo.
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


static func tier_of(ci: CardInstance, db: Db) -> int:
	if ci.tier_override != 0:
		return ci.tier_override
	if ci.is_hybrid():
		return 2
	return db.card(ci.template_id).tier


## Qué saldría de amalgamar `principal` con `secundaria`, SIN crearlo. La UI
## pinta esto antes de que el jugador confirme.
static func preview(principal: CardInstance, secundaria: CardInstance, db: Db) -> Dictionary:
	if principal == secundaria:
		return {"ok": false, "reason": "misma_instancia", "modes": []}
	if not principal.is_implemented(db) or not secundaria.is_implemented(db):
		return {"ok": false, "reason": "carta_spec", "modes": []}
	var tp := tier_of(principal, db)
	var ts := tier_of(secundaria, db)
	var gap := ts - tp
	if gap <= 0:
		return {
			"ok": true, "reason": "", "gap": gap, "tier": tp + 1,
			"modes": [MODE_ASCENSO],
			"recipe": Fusion.recipe_for(principal, secundaria, db),
		}
	# El principal es de rango inferior: se abre el otro brazo del tenedor.
	return {
		"ok": true, "reason": "", "gap": gap,
		"tier": -gap,                      # la aberración nace corrupta
		"modes": [MODE_ABERRACION, MODE_VESTIGIO],
		"curses": _curses_for(gap),
		"recipe": "",
	}


## Cuantas más veces te pasas de rango, más cara la factura.
static func _curses_for(gap: int) -> Array:
	var n := clampi(gap, 1, CURSES.size())
	var out: Array = []
	for i in n:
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


static func _family_of(ci: CardInstance, db: Db) -> String:
	var fams := ci.effective_families(db)
	return String(fams[0]) if not fams.is_empty() else "ninguna"


## Vuelca una carta autorada del JSON sobre la instancia nacida.
static func _apply_archetype(h: CardInstance, arch: Dictionary, tier: int) -> void:
	h.fusion_name = String(arch["name"])
	h.fusion_type = String(arch["type"])
	h.fusion_cost = int(arch["cost"])
	h.fusion_effects = (arch["effects"] as Array).duplicate(true)
	h.fusion_text = String(arch["text"])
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
	# Y si no, manda el arquetipo del par de familias. La identidad la pone el
	# PRINCIPAL, así que A+B y B+A son entradas distintas del JSON y por tanto
	# cartas distintas: la dirección no es un multiplicador, es otra carta.
	var arch := db.archetype("ascenso", family_key(a, b, db))
	assert(not arch.is_empty(), "sin arquetipo de ascenso para " + family_key(a, b, db))
	_apply_archetype(h, arch, int(pv["tier"]))
	return h


static func _aberracion(a: CardInstance, b: CardInstance, db: Db, p_uid: int,
		pv: Dictionary) -> CardInstance:
	var h := Fusion.fuse(a, b, db, p_uid)
	# Absorbes por encima de tu rango: la carta autorada del brazo negro te da más
	# de lo que puedes contener, y la factura la pone la DIFERENCIA de rangos.
	var arch := db.archetype("aberracion", family_key(a, b, db))
	assert(not arch.is_empty(), "sin arquetipo de aberracion para " + family_key(a, b, db))
	_apply_archetype(h, arch, int(pv["tier"]))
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
	var arch := db.archetype("vestigio", _family_of(a, db))
	assert(not arch.is_empty(), "sin arquetipo de vestigio para " + _family_of(a, db))
	_apply_archetype(h, arch, 1)
	return h
