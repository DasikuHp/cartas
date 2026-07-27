class_name Rung
extends RefCounted
## LA ESCALERA — la aritmética de los peldaños de fusión, y nada más.
##
## Vive aparte de `Amalgam` a propósito: son funciones puras sobre números, sin Db,
## sin CardInstance y sin JSON, así que se pueden probar de una en una y leer sin
## tener el motor entero en la cabeza. `Amalgam` decide QUÉ carta sale; esto decide
## a QUÉ PELDAÑO cae.
##
## ## Cómo sube
##
##   mismo rango      →  el mayor + 1      salto entero, la vía limpia
##   rangos distintos →  el mayor + 0,5    SUBTIER, medio peldaño
##
## Mezclar da MÁS que quedarse en tu rango, pero deja media escalera colgando. Esa
## es toda la tensión: `1 · 1,5 · 2 · 2,5 · 3 …`, y **sin techo** — el tope se quitó
## porque el coste del arte dejó de ser la restricción.
##
## ## El espejo
##
## El lado negativo es la misma escalera hacia abajo: `-1 · -1,5 · -2 …`, con
## subtiers igual que arriba. Un peldaño negativo pega más que su gemelo positivo y
## cobra maldiciones de MAZO — pesan aunque no juegues la carta. Se llega por dos
## puertas: fusionando negativas a propósito, o absorbiendo por encima de tu rango.
##
## ## La dirección
##
## `key()` mete el par ORDENADO de rangos, así que `1+2` y `2+1` son entradas
## distintas de la tabla y por tanto cartas distintas. Vale para cualquier par de
## peldaños, subtiers incluidos: la dirección no es un multiplicador, es otra carta.

const STEP_SAME := 1.0    # igual con igual
const STEP_MIX := 0.5     # rangos distintos: medio peldaño

const ARM_ASCENSO := "ascenso"
const ARM_ABERRACION := "aberracion"
const ARM_VESTIGIO := "vestigio"

## El vestigio siempre cae aquí: es lo que queda cuando no puedes contener nada.
const VESTIGIO_RUNG := 1.0

## Tope de maldiciones. Son cuatro y no crecen: a partir de ahí el peldaño da más
## poder pero ya no puede cobrarte más caro, porque no hay con qué.
const MAX_CURSES := 4


## Cuánto sube la escalera al fundir estos dos rangos. Se compara la MAGNITUD, así
## que fundir −2 con 2 cuenta como "mismo rango": lo que importa es cuánto pesa cada
## uno, no de qué lado de la escalera viene.
static func step(tier_a: float, tier_b: float) -> float:
	return STEP_SAME if is_equal_approx(absf(tier_a), absf(tier_b)) else STEP_MIX


## Magnitud del peldaño resultante. Siempre por encima del MEJOR de los dos padres:
## una fusión nunca devuelve algo de menos rango del que metiste.
static func magnitude(tier_a: float, tier_b: float) -> float:
	return maxf(absf(tier_a), absf(tier_b)) + step(tier_a, tier_b)


## Los tres brazos del tenedor. Existen SIEMPRE, no solo cuando te pasas de rango:
## el jugador elige subir limpio, subir corrupto, o quedarse con las sobras.
static func ascenso(tier_a: float, tier_b: float) -> float:
	return magnitude(tier_a, tier_b)


static func aberracion(tier_a: float, tier_b: float) -> float:
	return -magnitude(tier_a, tier_b)


static func vestigio(_tier_a: float, _tier_b: float) -> float:
	return VESTIGIO_RUNG


## ¿Es un medio peldaño? Lo usa la UI para marcarlos, porque un subtier es una
## posición inestable y tiene que verse distinta de un peldaño entero.
static func is_subtier(tier: float) -> bool:
	return not is_equal_approx(tier, roundf(tier))


## Cuántas maldiciones cobra un peldaño. Solo los negativos cobran, y la factura la
## marca la magnitud: −2 cuesta una, −3 dos, −4 tres, y de −5 para abajo las cuatro.
## Un subtier no cobra más que el peldaño entero que tiene debajo — pasarte a medias
## no te cuesta una maldición entera.
static func curse_count(tier: float) -> int:
	if tier >= 0.0:
		return 0
	return clampi(int(floor(absf(tier))) - 1, 1, MAX_CURSES)


## Etiqueta del peldaño para las CLAVES: punto decimal y sin ceros de sobra, porque
## esto va dentro de una clave de JSON y tiene que ser estable.
## `1.0 → "1"`, `2.5 → "2.5"`, `-3.0 → "-3"`.
static func label(tier: float) -> String:
	if is_equal_approx(tier, roundf(tier)):
		return str(int(roundf(tier)))
	return String.num(tier, 1)


## Cómo se lee un peldaño en pantalla. Coma decimal, que es lo que se escribe en
## español, y un signo explícito en los negativos para que no se confundan con un
## guion de la maquetación.
static func display(tier: float) -> String:
	var txt := label(tier).replace(".", ",")
	return txt if tier < 0.0 else txt


## Clave de la tabla de peldaños.
##
##     <brazo>/<rango_principal>+<rango_secundaria>/<familia_del_principal>
##
## El PELDAÑO manda: decide qué carta sale. La familia solo elige CUÁL de las de ese
## peldaño, o sea el sabor y el arte. Por eso la autoría es de ~5 cartas por peldaño
## y no de 16 pares de familias — es lo único que escala cuando entren más mazos.
static func key(arm: String, tier_a: float, tier_b: float, family: String) -> String:
	return "%s/%s+%s/%s" % [arm, label(tier_a), label(tier_b), family]


## Clave sin familia: el peldaño a secas. Es a lo que se cae cuando ese peldaño
## existe pero todavía no tiene carta escrita para esa familia.
static func rung_key(arm: String, tier_a: float, tier_b: float) -> String:
	return "%s/%s+%s" % [arm, label(tier_a), label(tier_b)]
