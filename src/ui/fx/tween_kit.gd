class_name TweenKit
extends RefCounted
## Todas las duraciones, curvas y magnitudes del juice en un solo sitio. Ningún
## número mágico suelto por la UI.
##
## Los valores marcados [ref] están medidos sobre referencias reales, no
## inventados (ver docs/JUICE_REFS.md):
##   - Balatro's Card Dragging & Game Feel in Godot 4.4 (youtu.be/x5RVUs6Qhls)
##   - Slay the Spire Clone Godot 4: Card Aiming (youtu.be/Mt6JaE1xn6w)

# --- Carta: escala -----------------------------------------------------------
const CARD_SCALE_IDLE := 1.0
const CARD_SCALE_HOVER := 1.10     # [ref] 0.22 / 0.2
const CARD_SCALE_DRAG := 1.30      # [ref] 0.26 / 0.2
const CARD_SCALE_TIME := 0.125     # [ref] duración exacta del tween de escala

# --- Carta: posición y rotación ----------------------------------------------
## El arrastre NO usa tween: interpola por delta para ser independiente de fps.
const CARD_FOLLOW_SPEED := 22.0    # [ref] lerp hacia el ratón
const CARD_ROT_SPEED := 12.0       # [ref] lerp de la rotación
const CARD_ROT_FACTOR := 0.85      # [ref] cuánta velocidad hace falta para el máximo
const CARD_ROT_MAX_DEG := 22.0     # [ref] tope de inclinación al arrastrar

const CARD_LIFT_PX := 70.0         # cuánto sube la carta al pasar el cursor
const CARD_SLIDE_TIME := 0.22      # recolocación de la mano al entrar/salir una carta
const CARD_DRAW_TIME := 0.26       # vuelo desde el mazo
const CARD_DRAW_STAGGER := 0.06    # retraso entre cartas robadas
const CARD_PLAY_RISE_TIME := 0.18  # vuelo al centro al jugarse
const CARD_PLAY_HOLD := 0.09       # pausa en el centro antes de irse
const CARD_PLAY_EXIT_TIME := 0.22  # disolución hacia el descarte
const CARD_REJECT_SHAKE_PX := 8.0  # sacudida al intentar una jugada inválida
const CARD_REJECT_TIME := 0.28

# --- Sombra ------------------------------------------------------------------
const SHADOW_OFFSET := Vector2(-12.0, 12.0)   # [ref] izquierda y abajo
const SHADOW_ALPHA := 0.39                    # [ref] negro con alfa 100/255

# --- z-index -----------------------------------------------------------------
const Z_CARD_HOVER := 100          # [ref] delante de las demás cartas
const Z_CARD_IDLE := 0

# --- Arco de targeting -------------------------------------------------------
const ARC_POINTS := 8              # [ref] muestras del Line2D
const ARC_WIDTH := 10.0
## [ref] easing que convierte la recta en arco: 1 - (1 - t)^3
static func arc_ease(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)

# --- Impacto -----------------------------------------------------------------
const HITSTOP_MIN := 0.06          # GDD §7: 60-100 ms
const HITSTOP_MAX := 0.10
const HITSTOP_DMG_FULL := 20.0     # daño a partir del cual el hitstop es máximo

const SHAKE_PER_DAMAGE := 20.0     # trauma += daño / esto
const SHAKE_TRAUMA_MIN := 0.15
const SHAKE_TRAUMA_MAX := 0.60
const SHAKE_DECAY := 1.8           # trauma perdido por segundo
const SHAKE_MAX_OFFSET := 26.0     # desplazamiento a trauma = 1.0

const FLASH_TIME := 0.09           # destello blanco al recibir daño
const SQUASH_TIME := 0.12          # encogimiento al recibir el golpe

# --- Números flotantes -------------------------------------------------------
const NUMBER_SIZE_BASE := 34
const NUMBER_SIZE_PER_DMG := 1.6
const NUMBER_SIZE_MAX := 96
const NUMBER_RISE_PX := 70.0
const NUMBER_TIME := 0.7

# --- Ritmo de la cascada de resolución ---------------------------------------
const STEP_GAP := 0.10             # pausa entre eventos encadenados
const SEMITONE := 1.059463         # GDD §7: pitch sube un semitono por eslabón

# --- Respiración (identidad orgánica) ----------------------------------------
## Respiración: ciclo corto y algo más marcado. A 2,4 s parecía que el bicho
## estaba quieto; a 1,4 s se lee que está vivo y agitado.
const BREATH_PERIOD := 1.4
const BREATH_AMOUNT := 0.032       # escala 0.968 .. 1.032


## Tween estándar para escala de carta: mata el anterior y aplica la curva [ref].
static func scale_tween(node: Node) -> Tween:
	var tw := node.create_tween()
	tw.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	return tw


## Tween de movimiento suave (recolocación, vuelo de carta).
static func move_tween(node: Node) -> Tween:
	var tw := node.create_tween()
	tw.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	return tw


## Interpolación por delta, independiente del frame rate [ref].
static func damp(from: Variant, to: Variant, speed: float, delta: float) -> Variant:
	return lerp(from, to, clampf(speed * delta, 0.0, 1.0))


static func hitstop_for(amount: int) -> float:
	var t := clampf(float(amount) / HITSTOP_DMG_FULL, 0.0, 1.0)
	return lerpf(HITSTOP_MIN, HITSTOP_MAX, t)


static func trauma_for(amount: int) -> float:
	return clampf(float(amount) / SHAKE_PER_DAMAGE, SHAKE_TRAUMA_MIN, SHAKE_TRAUMA_MAX)


static func number_size_for(amount: int) -> int:
	return int(minf(NUMBER_SIZE_BASE + float(amount) * NUMBER_SIZE_PER_DMG, NUMBER_SIZE_MAX))


## Espera real: ignora Engine.time_scale para no colgarse durante el hitstop.
static func wait(node: Node, seconds: float) -> Signal:
	return node.get_tree().create_timer(seconds, true, false, true).timeout
