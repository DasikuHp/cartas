class_name Rhythm
extends RefCounted
## RITMO — el pulso del leproso, y la ventana en la que se juega cada carta.
##
## Modelo Super Mario RPG / Sea of Stars: la carta hace lo que hace, pero CUÁNDO
## la sueltas decide cuánto. Regla dura de diseño: **la base es acertar**. Fallar
## no es "ganar un poco menos", es quedarse POR DEBAJO de lo que la carta dice.
## Una primera versión daba perfecto x2 / bien x1.5 / fallo x1.0 y era todo premio;
## eso no es flow, es una propina.
##
##   PERFECTO     x1.4  y te quita un Temblor
##   SINCRONÍA    x1.0  la base, lo que pone la carta
##   DESINCRONÍA  x0.6  y te SUMA un Temblor
##   AUTOMÁTICO   x0.9  la opción de accesibilidad: por debajo de la base, para
##                      que sea un intercambio y no un atajo
##
## TEMBLOR: cada acumulación estrecha tu ventana un 12 %, y a 3 la mano tiembla y
## te cuesta vida al acabar el turno. Fallar hace que fallar sea más fácil, y
## acertar hace que acertar lo sea: el reto sigue a la habilidad en los DOS
## sentidos, que es justo lo que pide el flow.
##
## CADENA: cada acierto encadenado suma un 20 %. Se rompe al desincronizar y al
## acabar el turno, así que es tensión dentro del turno, no una bola de nieve.

const GRADE_NONE := "sin_ritmo"      # el juego sin la mecánica: multiplicador 1.0
const GRADE_PERFECT := "perfecto"
const GRADE_SYNC := "sincronia"
const GRADE_MISS := "desincronia"
const GRADE_AUTO := "automatico"

## Segundos entre latidos. 1,15 s ≈ 52 ppm: el pulso lento de alguien que se está
## muriendo despacio, no un metrónomo de ritmo musical.
const PERIOD := 1.15
const WINDOW_MS := 150.0             # media ventana de sincronía, sin Temblor
const PERFECT_MS := 48.0             # media ventana del perfecto
const TREMBLE_NARROW := 0.12         # cuánto estrecha la ventana cada Temblor
const TREMBLE_MAX := 3
const TREMBLE_BITE := 2              # vida que cuesta temblar al acabar el turno

const MULT_PERFECT := 1.4
const MULT_SYNC := 1.0
const MULT_MISS := 0.6
const MULT_AUTO := 0.9
const CHAIN_STEP := 0.2
const CHAIN_MAX := 5                 # tope: la cadena tensa, no rompe el juego

const LABEL := {
	GRADE_PERFECT: "PERFECTO",
	GRADE_SYNC: "A TIEMPO",
	GRADE_MISS: "DESINCRONIZADO",
	GRADE_AUTO: "AUTOMÁTICO",
}


## Media ventana efectiva, en milisegundos, con el Temblor que tengas encima.
static func window_ms(tremble: int, base: float = WINDOW_MS) -> float:
	var t := clampi(tremble, 0, TREMBLE_MAX)
	return maxf(24.0, base * (1.0 - TREMBLE_NARROW * float(t)))


## Qué ha sido eso. `offset_ms` es la distancia AL LATIDO más cercano, con signo:
## negativo = te has adelantado, positivo = has llegado tarde.
static func judge(offset_ms: float, tremble: int) -> String:
	var d := absf(offset_ms)
	if d <= window_ms(tremble, PERFECT_MS):
		return GRADE_PERFECT
	if d <= window_ms(tremble):
		return GRADE_SYNC
	return GRADE_MISS


static func base_multiplier(grade: String) -> float:
	match grade:
		GRADE_PERFECT:
			return MULT_PERFECT
		GRADE_SYNC:
			return MULT_SYNC
		GRADE_MISS:
			return MULT_MISS
		GRADE_AUTO:
			return MULT_AUTO
	return 1.0


## El multiplicador final: la nota, más lo que lleves encadenado. Fallar no
## encadena, así que la cadena solo multiplica lo que ya iba bien.
static func multiplier(grade: String, chain: int) -> float:
	var m := base_multiplier(grade)
	if grade == GRADE_PERFECT or grade == GRADE_SYNC:
		m *= 1.0 + CHAIN_STEP * float(clampi(chain, 0, CHAIN_MAX))
	return m


## Escala un importe. Nunca baja de 1: una carta jugada mal sigue haciendo algo.
static func scale(amount: int, mult: float) -> int:
	if is_equal_approx(mult, 1.0):
		return amount
	return maxi(1, int(round(float(amount) * mult)))


## NEAR-MISS HONESTO: se dice lo que ha pasado de verdad, con su número. Nunca se
## amaña el RNG para fabricar un "casi" — el casi ya ocurrió, esto solo lo saca a
## la superficie, que es lo que engancha sin mentir.
static func near_miss(grade: String, offset_ms: float, chain_broken: int) -> String:
	match grade:
		GRADE_MISS:
			var late := "tarde" if offset_ms > 0.0 else "pronto"
			var txt := "CASI — %d ms %s" % [int(absf(offset_ms)), late]
			if chain_broken >= 2:
				txt += "  ·  CADENA ROTA EN ×%d" % chain_broken
			return txt
		GRADE_PERFECT:
			return "PERFECTO"
		GRADE_SYNC:
			return "A TIEMPO — %d ms" % int(absf(offset_ms))
	return LABEL.get(grade, "")
