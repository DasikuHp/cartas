class_name CardView
extends Control
## Vista de una carta con física de mano. Marco por rareza, icono de familia
## tintado, coste, nombre en Cinzel y reglas en Alegreya. El texto lo renderiza
## SIEMPRE la UI (D10).
##
## Movimiento: la carta persigue su posición objetivo por interpolación con
## delta (no por tween), y la inclinación sale de la VELOCIDAD del arrastre, no
## de su índice en la mano. Números en TweenKit, medidos sobre referencia real.

signal card_clicked(view: CardView)
signal drag_started(view: CardView)
signal drag_released(view: CardView)

## Aspecto 3:4, el mismo del marco generado. Antes era 210x290 y el texto de
## reglas no cabía dentro de la ventana inferior del marco.
const CARD_SIZE := Vector2(246.0, 328.0)
const REFLOW_SPEED := 16.0
## Marco POR MAZO. La clave es el campo `deck` de la plantilla del principal.
const FRAME := {
	"leproso": "res://assets/cards/frame.png",
	"coinflip": "res://assets/cards/frame_burgues.png",
	"mago": "res://assets/cards/frame_mago.png",
}
## Ilustración por carta. Si no está, la carta cae al icono de familia y se ve
## igual de bien montada: el arte entra soltando el PNG, sin tocar código.
## Las ilustraciones viven separadas por mazo (`assets/cards/art/<mazo>/`); el
## mazo sale del campo `deck` de la plantilla del PRINCIPAL — lo que prometía el
## viejo `const DECK` cuando solo había uno. `_libres/` se comparte.
const ART := "res://assets/cards/art/%s/%s.png"
## MARCO POR PELDAÑO. El marco es lo primero que se ve de una carta, así que es
## donde se lee el rango: plata al 2, oro al 3, violeta al 4, incandescente al 5,
## y del 3 en adelante con velo iridiscente. Los genera
## `scripts/make_tier_frames.sh` tiñendo el marco base — check-first: si el
## fichero del peldaño no está, se usa el marco de siempre.
const FRAME_TIER := "res://assets/cards/frames/frame_%s_t%d.png"

## Zonas del marco, en coordenadas normalizadas MEDIDAS SOBRE CADA PNG. El
## marco no es decoración pegada encima: define dónde va cada cosa, y cada mazo
## trae el suyo con las ventanas en sitios distintos — compartir zonas
## descolocaría arte y texto igual que compartir puntas descolocaba las manos.
const ZONES := {
	"leproso": {
		"art": Rect2(0.185, 0.135, 0.633, 0.467),     # ventana grande
		"name": Rect2(0.195, 0.596, 0.610, 0.054),    # barra ambarina divisoria
		"rules": Rect2(0.175, 0.680, 0.650, 0.178),   # panel inferior
		"cost_center": Vector2(0.105, 0.078),
		"cost_r": 0.088,
	},
	"coinflip": {
		"art": Rect2(0.155, 0.108, 0.695, 0.480),
		"name": Rect2(0.180, 0.600, 0.640, 0.058),
		"rules": Rect2(0.165, 0.670, 0.670, 0.200),
		"cost_center": Vector2(0.128, 0.094),          # medallón de la esquina
		"cost_r": 0.082,
	},
	"mago": {
		"art": Rect2(0.171, 0.101, 0.670, 0.483),      # ventana superior
		"name": Rect2(0.190, 0.594, 0.620, 0.052),     # travesaño divisorio
		"rules": Rect2(0.162, 0.642, 0.667, 0.230),    # ventana inferior
		"cost_center": Vector2(0.113, 0.101),          # medallón estrellado
		"cost_r": 0.065,
	},
}
## Los sellos bajan por el margen izquierdo, justo debajo del disco de coste.
const SEALS_TOP := 62.0

enum State { IDLE, HOVER, DRAG }

var card: CardInstance
var selectable: bool = true
var state: int = State.IDLE
var home_position: Vector2 = Vector2.ZERO
var home_rotation: float = 0.0
## Cuando se apunta, la carta deja de seguir al ratón y se queda anclada aquí,
## encima de la mano, mientras el arco hace el trabajo [ref: StS].
var aim_anchor: Variant = null

var _db: Db
var _frame: TextureRect
var _shadow: Panel
var _cost_label: Label
var _target_pos: Vector2 = Vector2.ZERO
var _rot_target: float = 0.0
var _last_x: float = 0.0
var _scripted: bool = false      # una animación guionizada manda sobre _process
## La física de mano sólo se activa cuando alguien fija un "home". En las
## pantallas de draft y fusión las cartas viven dentro de contenedores y deben
## dejarse colocar por ellos: allí sólo se conserva el hover.
var _free_layout: bool = false
var _goal_scale: float = -1.0
var _scale_tween: Tween
var _seals: SealMarks = null      # null si la carta no tiene ningún sello
var _litany: Control = null       # qué hace cada sello; se abre al pasar el cursor
var _litany_tween: Tween
var _lock: TextureRect = null     # el candado de las cartas selladas por el enemigo


func setup(db: Db, ci: CardInstance) -> CardView:
	_db = db
	card = ci
	size = CARD_SIZE
	custom_minimum_size = CARD_SIZE
	pivot_offset = CARD_SIZE / 2.0
	# En draft/fusión las cartas viven en contenedores: sin esto el contenedor
	# las estira a su alto y la carta deja de parecer una carta.
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_on_hover_in)
	mouse_exited.connect(_on_hover_out)
	return self


# --- Colocación --------------------------------------------------------------

## La mano fija dónde vive la carta. `snap` la teletransporta (primer reparto).
func set_home(pos: Vector2, rot: float, snap: bool = false) -> void:
	_free_layout = true
	home_position = pos
	home_rotation = rot
	if state == State.IDLE:
		_target_pos = pos
		_rot_target = rot
	if snap:
		position = pos
		rotation = rot
		_rot_target = rot
		_last_x = pos.x


func _process(delta: float) -> void:
	_process_foil(delta)
	if _scripted or not _free_layout:
		return
	if state == State.DRAG:
		if aim_anchor != null:
			# Modo apuntado: la carta se ancla y se endereza; manda el arco.
			position = TweenKit.damp(position, aim_anchor, TweenKit.CARD_FOLLOW_SPEED, delta)
			rotation = TweenKit.damp(rotation, 0.0, TweenKit.CARD_ROT_SPEED, delta)
			_last_x = position.x
			return
		_target_pos = get_global_mouse_position() - size / 2.0
		position = TweenKit.damp(position, _target_pos, TweenKit.CARD_FOLLOW_SPEED, delta)
		_tilt_from_velocity(delta)
	else:
		position = TweenKit.damp(position, _target_pos, REFLOW_SPEED, delta)
		rotation = TweenKit.damp(rotation, _rot_target, TweenKit.CARD_ROT_SPEED, delta)
		_last_x = position.x


## Inclinación por velocidad: la carta ondea como tela al arrastrarla rápido.
func _tilt_from_velocity(delta: float) -> void:
	var max_rot := deg_to_rad(TweenKit.CARD_ROT_MAX_DEG)
	var desired := clampf(
		(position.x - _last_x) * TweenKit.CARD_ROT_FACTOR * -0.06,
		-max_rot, max_rot)
	rotation = TweenKit.damp(rotation, desired, TweenKit.CARD_ROT_SPEED, delta)
	_last_x = position.x


# --- Estados -----------------------------------------------------------------

func _on_hover_in() -> void:
	if not selectable or state == State.DRAG:
		return
	state = State.HOVER
	if _free_layout:
		# Al levantarse se endereza: se lee entera aunque el abanico esté cerrado.
		_target_pos = home_position + Vector2(0.0, -TweenKit.CARD_LIFT_PX)
		_rot_target = 0.0
	z_index = TweenKit.Z_CARD_HOVER
	_set_scale(TweenKit.CARD_SCALE_HOVER)
	Sfx.play("card_hover")
	_show_litany()


func _on_hover_out() -> void:
	_hide_litany()
	if state == State.DRAG:
		return
	state = State.IDLE
	_target_pos = home_position
	_rot_target = home_rotation
	z_index = TweenKit.Z_CARD_IDLE
	_set_scale(TweenKit.CARD_SCALE_IDLE)


func begin_drag() -> void:
	if not selectable:
		return
	state = State.DRAG
	z_index = TweenKit.Z_CARD_HOVER
	_set_scale(TweenKit.CARD_SCALE_DRAG)
	Sfx.play("card_pick")
	drag_started.emit(self)


func end_drag() -> void:
	if state != State.DRAG:
		return
	state = State.IDLE
	aim_anchor = null
	z_index = TweenKit.Z_CARD_IDLE
	_target_pos = home_position
	_rot_target = home_rotation
	_set_scale(TweenKit.CARD_SCALE_IDLE)
	drag_released.emit(self)


## Tween de escala con guard: no se reinicia si ya vamos hacia ese valor [ref].
func _set_scale(goal: float) -> void:
	if is_equal_approx(_goal_scale, goal):
		return
	_goal_scale = goal
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = TweenKit.scale_tween(self)
	_scale_tween.tween_property(self, "scale", Vector2.ONE * goal, TweenKit.CARD_SCALE_TIME)


# --- Letanía de sellos -------------------------------------------------------

## Despliega qué hace cada sello. Se construye la primera vez que hace falta: una
## carta sin sellos no paga ni un nodo por esto.
func _show_litany() -> void:
	if _seals == null:
		return
	if _litany == null:
		_litany = SealMarks.litany(card.seals)
		_litany.z_index = 6
		add_child(_litany)
	# Se abre al lado que tenga sitio: en el extremo derecho del abanico un panel
	# a la derecha se saldría de la pantalla.
	var margin := 16.0
	var screen_w := get_viewport_rect().size.x
	var to_right := global_position.x + CARD_SIZE.x + margin + SealMarks.LITANY_W < screen_w - 20.0
	var x := CARD_SIZE.x + margin if to_right else -SealMarks.LITANY_W - margin
	_litany.visible = true
	_litany.modulate.a = 0.0
	_litany.position = Vector2(x + (-12.0 if to_right else 12.0), SEALS_TOP - 12.0)
	if _litany_tween != null and _litany_tween.is_valid():
		_litany_tween.kill()
	_litany_tween = TweenKit.move_tween(_litany)
	_litany_tween.set_parallel(true)
	_litany_tween.tween_property(_litany, "position:x", x, 0.14)
	_litany_tween.tween_property(_litany, "modulate:a", 1.0, 0.12)


func _hide_litany() -> void:
	if _litany == null:
		return
	if _litany_tween != null and _litany_tween.is_valid():
		_litany_tween.kill()
	_litany_tween = _litany.create_tween()
	_litany_tween.tween_property(_litany, "modulate:a", 0.0, 0.09)
	_litany_tween.tween_callback(func(): _litany.visible = false)


## Una carta que no se puede jugar se apaga. Si además está SELLADA o cerrada por
## el cerrojo, no basta con apagarla: se marca en rojo apagado y se le clava un
## candado encima, porque "no me llega la energía" y "me lo han prohibido" son
## dos problemas distintos y se resuelven distinto.
func set_playable(playable: bool, reason: String = "") -> void:
	selectable = playable
	var locked := not playable and reason in ["sello_ataque", "sello_guardia", "cerrojo",
		"maldicion"]
	if playable:
		modulate = Color.WHITE
	else:
		modulate = Color(0.52, 0.34, 0.32) if locked else Color(0.46, 0.44, 0.42)
	_set_lock(locked, reason)


## El candado: un icono sobre el centro de la carta. Se crea la primera vez que
## hace falta — la mayoría de las cartas no se sellan nunca.
func _set_lock(on: bool, reason: String) -> void:
	if not on:
		if _lock != null:
			_lock.visible = false
		return
	if _lock == null:
		_lock = SymTheme.glow_icon(load(SymTheme.INTENT_ICON["lock"]), 76.0,
			SymTheme.DMG_RED.lightened(0.25))
		_lock.position = (size - Vector2(76.0, 76.0)) * 0.5
		_lock.z_index = 5
		add_child(_lock)
	_lock.visible = true
	_lock.tooltip_text = "Cerrojo: ya has jugado tus cartas" if reason == "cerrojo" \
		else "Sellada: no puedes jugarla este turno"


## La selección tiñe el HUESO del marco, no añade un borde de color encima: el
## marco es el objeto, así que reacciona él.
func set_selected(on: bool) -> void:
	if _frame == null:
		return
	# El hueso del marco se apaga de base: a blanco puro brillaba más que la
	# mano y se comía la escena.
	const DIM := 0.76
	if on:
		_frame.modulate = Color.WHITE.lerp(SymTheme.ENERGY_YELLOW, 0.5)
	else:
		var rarity: Color = SymTheme.RARITY_COLOR[_rarity_key()]
		var k := 0.0 if _rarity_key() in ["starter", "common"] else 0.45
		_frame.modulate = Color.WHITE.lerp(rarity, k) * DIM


# --- Animaciones guionizadas -------------------------------------------------

## Robo: sale del mazo encogida y aterriza en su sitio de la mano.
func animate_draw(from: Vector2, delay: float) -> void:
	_scripted = true
	position = from
	rotation = randf_range(-0.5, 0.5)
	scale = Vector2.ONE * 0.4
	modulate.a = 0.0
	var tw := TweenKit.move_tween(self)
	tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(self, "position", home_position, TweenKit.CARD_DRAW_TIME)
	tw.tween_property(self, "rotation", home_rotation, TweenKit.CARD_DRAW_TIME)
	tw.tween_property(self, "scale", Vector2.ONE, TweenKit.CARD_DRAW_TIME)
	tw.tween_property(self, "modulate:a", 1.0, TweenKit.CARD_DRAW_TIME * 0.5)
	tw.chain().tween_callback(func():
		_scripted = false
		_target_pos = home_position
		_rot_target = home_rotation
		_goal_scale = TweenKit.CARD_SCALE_IDLE)


## Jugada: vuela al centro, se sostiene un instante y se disuelve al descarte.
func animate_play(center: Vector2, discard: Vector2) -> void:
	_scripted = true
	state = State.IDLE
	z_index = TweenKit.Z_CARD_HOVER + 10
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	var tw := TweenKit.move_tween(self)
	tw.set_parallel(true)
	tw.tween_property(self, "position", center - size / 2.0, TweenKit.CARD_PLAY_RISE_TIME)
	tw.tween_property(self, "rotation", 0.0, TweenKit.CARD_PLAY_RISE_TIME)
	tw.tween_property(self, "scale", Vector2.ONE * 1.3, TweenKit.CARD_PLAY_RISE_TIME) \
		.set_trans(Tween.TRANS_BACK)
	tw.chain().tween_interval(TweenKit.CARD_PLAY_HOLD)
	tw.chain().set_parallel(true)
	tw.tween_property(self, "position", discard, TweenKit.CARD_PLAY_EXIT_TIME) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "scale", Vector2.ONE * 0.2, TweenKit.CARD_PLAY_EXIT_TIME)
	tw.tween_property(self, "modulate:a", 0.0, TweenKit.CARD_PLAY_EXIT_TIME)
	tw.chain().tween_callback(queue_free)


## Descarte al final del turno: cae hacia la pila.
func animate_discard(discard: Vector2, delay: float) -> void:
	_scripted = true
	var tw := TweenKit.move_tween(self)
	tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(self, "position", discard, 0.3).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "rotation", randf_range(-1.2, 1.2), 0.3)
	tw.tween_property(self, "scale", Vector2.ONE * 0.25, 0.3)
	tw.tween_property(self, "modulate:a", 0.0, 0.3)
	tw.chain().tween_callback(queue_free)


## Ofrenda: el altar se queda la carta. Deja de seguir al abanico y se planta
## donde le digan, ladeada hacia el cuenco y encogida. La carta SIGUE en la mano
## del motor —el sacrificio lo exige—, solo deja de vivir en el abanico.
func animate_to_slot(center: Vector2, rot: float, k: float) -> void:
	_hide_litany()
	_scripted = true
	state = State.IDLE
	aim_anchor = null
	selectable = false
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_goal_scale = k
	z_index = TweenKit.Z_CARD_IDLE + 5
	var tw := TweenKit.move_tween(self)
	tw.set_parallel(true)
	tw.tween_property(self, "position", center - CARD_SIZE / 2.0, 0.26)
	tw.tween_property(self, "rotation", rot, 0.26)
	tw.tween_property(self, "scale", Vector2.ONE * k, 0.26).set_trans(Tween.TRANS_BACK)


## Ofrenda retirada: recupera la física de abanico. Quien la llama tiene que
## resincronizar la mano después — es ella quien sabe dónde va ahora la carta.
func release_from_slot() -> void:
	_scripted = false
	selectable = true
	z_index = TweenKit.Z_CARD_IDLE
	_last_x = position.x
	_goal_scale = TweenKit.CARD_SCALE_IDLE
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = TweenKit.scale_tween(self)
	_scale_tween.tween_property(self, "scale", Vector2.ONE * TweenKit.CARD_SCALE_IDLE,
		TweenKit.CARD_SCALE_TIME)


## Consumida por el altar: se hunde girando en el cuenco y desaparece.
func animate_devoured(bowl: Vector2, delay: float) -> void:
	_hide_litany()
	_scripted = true
	selectable = false
	var tw := TweenKit.move_tween(self)
	tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(self, "position", bowl - CARD_SIZE / 2.0, 0.34) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "rotation", rotation + PI * 1.5, 0.34)
	tw.tween_property(self, "scale", Vector2.ONE * 0.05, 0.34).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "modulate", SymTheme.ENERGY_YELLOW, 0.2)
	tw.chain().tween_callback(queue_free)


## Jugada rechazada: sacudida horizontal. Antes no pasaba absolutamente nada.
func animate_reject() -> void:
	Sfx.play("card_reject")
	_scripted = true
	var base := position
	var tw := create_tween()
	var d := TweenKit.CARD_REJECT_SHAKE_PX
	for i in 3:
		tw.tween_property(self, "position:x", base.x + d, TweenKit.CARD_REJECT_TIME / 6.0)
		tw.tween_property(self, "position:x", base.x - d, TweenKit.CARD_REJECT_TIME / 6.0)
		d *= 0.6
	tw.tween_property(self, "position", base, 0.06)
	tw.tween_callback(func(): _scripted = false)


# --- Construcción ------------------------------------------------------------

## Qué ilustración le toca. Para una carta normal, la suya. Para una NACIDA DE
## FUSIÓN, la suya y NADA MÁS.
##
## Antes, si el arte propio de la fusión no existía en disco, se caía a la del
## PRINCIPAL. Eso hacía que A+B enseñara la foto de A, y con ella la sensación de
## que fusionar no cambiaba nada — el mazo parecía el mismo todo el rato. Ahora
## una fusión sin arte propio deja la ventana a su SIGILO (ver `_build`), que al
## menos dice "esto es otra cosa". El arte de verdad entra solo con ponerlo en
## disco, sin tocar código.
func _art_id() -> String:
	var deck: String = _db.card(card.template_id).deck
	if card.is_hybrid():
		if card.fusion_art != "" and ResourceLoader.exists(ART % [deck, card.fusion_art]):
			return card.fusion_art
		return ""
	if ResourceLoader.exists(ART % [deck, card.template_id]):
		return card.template_id
	return ""


## EL TEXTO NUNCA SE SALE DE LA CARTA. Antes la caja era rígida (58 px de alto),
## el Label no recortaba y estaba centrado en vertical, así que una carta de
## peldaño alto —o cualquier aberración, que se lleva la maldición concatenada—
## desbordaba por arriba Y por abajo a la vez: se comía el nombre y se salía del
## marco. Ahora hay tres barreras, en este orden:
##
##   1. si el texto escrito no cabe, se cambia por el RESUMEN telegráfico de sus
##      efectos ("10 daño · 5 Pudredumbre · Consumir")
##   2. si el resumen tampoco cabe, se baja el cuerpo de letra hasta el mínimo
##   3. y si aun así no cabe, se recorta — `clip_text` está puesto siempre
##
## El texto ENTERO se lee en el ATRIL (combat_screen.READ_RECT), que existe justo
## para eso. La carta es un vistazo; el atril es la letra pequeña.
const RULES_SIZE_MAX := 13
const RULES_SIZE_MIN := 9


func _fit_rules(label: Label, box: Vector2) -> void:
	# La fuente se pide a SymTheme y no al Label: `get_theme_font` sobre un nodo
	# que todavía no está en el árbol puede devolver null, y con null "todo cabe"
	# — que es como el clamp se quedaba mirando mientras el texto se salía.
	var font := SymTheme.font_body()
	for texto in [card.display_text(_db), card.summary_text(_db)]:
		if String(texto) == "":
			continue
		for size in range(RULES_SIZE_MAX, RULES_SIZE_MIN - 1, -1):
			if _text_fits(String(texto), font, size, box):
				label.text = String(texto)
				label.add_theme_font_size_override("font_size", size)
				return
	# Nada cabe ni al mínimo: se pone el resumen recortado. Pasa sólo con cartas
	# que ya deberían haberse simplificado, y prefiero verlo cortado a verlo fuera.
	label.text = card.summary_text(_db)
	label.add_theme_font_size_override("font_size", RULES_SIZE_MIN)


static func _text_fits(texto: String, font: Font, size: int, box: Vector2) -> bool:
	if font == null:
		return false   # sin poder medir, se asume que NO cabe: se cae al resumen
	var medida := font.get_multiline_string_size(texto, HORIZONTAL_ALIGNMENT_CENTER,
		box.x, size, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	return medida.y <= box.y


## De qué peldaño es esta carta, para el marco y para el foil. La aberración
## cuenta por su ALTURA: una carta de -3 es tan rara como una de 3.
func _tier() -> float:
	if not is_zero_approx(card.tier_override):
		return absf(card.tier_override)
	return float(_db.card(card.template_id).tier)


func _frame_path(deck: String) -> String:
	var t := int(floor(_tier()))
	if t >= 2:
		var por_peldano: String = FRAME_TIER % [deck, mini(t, 5)]
		if ResourceLoader.exists(por_peldano):
			return por_peldano
	return FRAME.get(deck, FRAME["leproso"])


func _rarity_key() -> String:
	if card.is_hybrid():
		return "hybrid"
	return _db.card(card.template_id).rarity


func _rect(r: Rect2) -> Rect2:
	return Rect2(r.position * CARD_SIZE, r.size * CARD_SIZE)


func _build() -> void:
	# Sombra: silueta de la carta desplazada. Gira con ella [ref].
	_shadow = Panel.new()
	_shadow.add_theme_stylebox_override("panel",
		SymTheme.panel_style(Color(0, 0, 0, TweenKit.SHADOW_ALPHA), Color(0, 0, 0, 0), 0, 10))
	_shadow.size = CARD_SIZE
	_shadow.position = TweenKit.SHADOW_OFFSET
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shadow)

	# Fondo del interior: las ventanas del marco son negras y hay que rellenarlas
	# por detrás, o se ve la sombra a través.
	var back := ColorRect.new()
	back.color = SymTheme.SURFACE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)

	# El mazo del PRINCIPAL decide marco, zonas y carpeta de arte. Un mazo sin
	# marco propio todavía (el mago) cae al del leproso — check-first: cuando
	# exista frame_mago.png se añade a las tablas y nada más.
	var deck: String = _db.card(card.template_id).deck
	var zones: Dictionary = ZONES.get(deck, ZONES["leproso"])
	var frame_path: String = _frame_path(deck)
	_frame = TextureRect.new()
	_frame.texture = load(frame_path) if ResourceLoader.exists(frame_path) else null
	_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_frame.stretch_mode = TextureRect.STRETCH_SCALE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)

	# Arte en la ventana superior, POR ENCIMA del marco: sus ventanas son negro
	# opaco, así que cualquier cosa puesta detrás desaparece.
	var art := _rect(zones["art"])
	var art_path := ART % [deck, _art_id()]
	if ResourceLoader.exists(art_path):
		# Ilustración propia de la carta. Recortada a su bounding box y con alfa,
		# así que se coloca por el CUERPO y llena la ventana sin aire.
		var pic := TextureRect.new()
		pic.texture = load(art_path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.size = art.size
		pic.position = art.position
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pic)
	elif card.is_hybrid():
		# Fusión sin arte propio dibujado todavía: el SIGILO DE AMALGAMA (el ADN)
		# en el color de su brazo. Nunca la foto de un padre — que A+B enseñara la
		# cara de A era justo lo que hacía que fusionar no se notara.
		var sigil := SymTheme.glow_icon(
			load(SymTheme.FAMILY_ICON["ninguna"]), art.size.y * 0.78,
			SymTheme.FLESH_VIOLET.lightened(0.35) if card.tier_override < 0.0
				else SymTheme.ENERGY_YELLOW)
		sigil.position = art.position + (art.size - Vector2.ONE * art.size.y * 0.78) * 0.5
		add_child(sigil)
	# Y si NO existe no se pone nada. Aquí antes caía el icono SVG de game-icons, y
	# esos iconos son para ESTADOS —pudredumbre, espinas, fuerza—, donde un pictograma
	# plano es exactamente lo que hace falta. Metidos en la ventana de ilustración
	# quedan cutres y rompen el estilo de la baraja, que es tinta y aguada.

	# Nombre sobre la barra divisoria del marco, en hueso: el marco ahí es
	# oscuro, así que en negro no se leía nada.
	var nr := _rect(zones["name"])
	var name_l := SymTheme.title_label(card.display_name(_db), 18, SymTheme.TEXT_LIGHT)
	name_l.add_theme_constant_override("outline_size", 5)
	name_l.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.size = nr.size
	name_l.position = nr.position
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(name_l)

	# Reglas en el panel inferior. EL TEXTO NUNCA SE SALE DE LA CARTA.
	var rr := _rect(zones["rules"])
	var text_l := SymTheme.body_label("", RULES_SIZE_MAX)
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text_l.size = rr.size
	text_l.position = rr.position
	text_l.clip_text = true
	text_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit_rules(text_l, rr.size)
	add_child(text_l)

	# Coste: disco de hueso encajado en la esquina, por encima del marco.
	var cr: float = zones["cost_r"] * CARD_SIZE.x
	var cost_disc := Panel.new()
	cost_disc.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.ENERGY_YELLOW, SymTheme.OUTLINE, 3, int(cr)))
	cost_disc.size = Vector2.ONE * cr * 2.0
	cost_disc.position = (zones["cost_center"] as Vector2) * CARD_SIZE - Vector2.ONE * cr
	cost_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cost_disc)
	_cost_label = SymTheme.title_label(str(card.effective_cost(_db)), 26, SymTheme.BG_DEEP)
	_cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cost_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_disc.add_child(_cost_label)

	# Sellos: cicatrices bajando por el margen izquierdo, bajo el coste. Una carta
	# sin sellos no monta ni un nodo por esto.
	if not card.seals.is_empty():
		_seals = SealMarks.new().setup(card.seals)
		_seals.position = Vector2(
			(zones["cost_center"] as Vector2).x * CARD_SIZE.x - SealMarks.DISC / 2.0, SEALS_TOP)
		add_child(_seals)

	_build_foil()
	set_selected(false)


## EL FOIL — cuanto más alto es el peldaño, más brilla la carta. Es la lectura
## instantánea de "esto ya no es una carta de partida": no hace falta mirar el
## número, se ve desde el otro lado de la mesa.
##
## Un barrido claro que cruza la carta en diagonal, en aditivo (por eso el negro
## del degradado no pinta y solo queda la luz), a velocidad y opacidad crecientes
## con el peldaño. Del 2 en adelante; una carta de partida no brilla.
const FOIL_FROM_TIER := 2.0
const FOIL_MAX := 5.0

var _foil: TextureRect = null
var _foil_t: float = 0.0
var _foil_k: float = 0.0        # 0 = sin foil; 1 = peldaño tope


func _build_foil() -> void:
	var tier := absf(card.tier_override) if not is_zero_approx(card.tier_override) \
		else float(_db.card(card.template_id).tier)
	if tier < FOIL_FROM_TIER:
		return
	_foil_k = clampf((tier - FOIL_FROM_TIER) / (FOIL_MAX - FOIL_FROM_TIER), 0.0, 1.0)
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0, 0, 0, 0))
	g.add_point(0.46, Color(1, 1, 1, 0.10 + 0.22 * _foil_k))
	g.add_point(0.54, Color(1, 1, 1, 0.10 + 0.22 * _foil_k))
	g.add_point(0.5, Color(1, 0.96, 0.86, 0.22 + 0.5 * _foil_k))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 256
	t.fill_from = Vector2(0.0, 0.15)
	t.fill_to = Vector2(1.0, 0.85)
	# El barrido viaja de fuera a fuera, así que va dentro de una VENTANA que
	# recorta: sin esto el brillo se veía cruzando por fuera de la carta, sobre el
	# fondo, y delataba el truco.
	var ventana := Control.new()
	ventana.size = CARD_SIZE
	ventana.clip_contents = true
	ventana.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ventana.z_index = 3
	add_child(ventana)
	_foil = TextureRect.new()
	_foil.texture = t
	_foil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_foil.stretch_mode = TextureRect.STRETCH_SCALE
	_foil.size = CARD_SIZE
	_foil.material = SymTheme.glow_material()   # aditivo: el negro no dibuja
	_foil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ventana.add_child(_foil)
	set_process(true)


func _process_foil(delta: float) -> void:
	if _foil == null:
		return
	# El barrido cruza y descansa: un brillo continuo se vuelve ruido de fondo.
	_foil_t += delta * (0.32 + 0.28 * _foil_k)
	var ciclo := fmod(_foil_t, 1.0)
	_foil.position.x = lerpf(-CARD_SIZE.x, CARD_SIZE.x, minf(ciclo * 2.2, 1.0))
	_foil.modulate.a = 1.0 if ciclo < 0.46 else 0.0


func _on_gui_input(event: InputEvent) -> void:
	if not selectable or _scripted:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			card_clicked.emit(self)
			# Sólo la mano arrastra. En draft/fusión la carta se elige clicando.
			if _free_layout:
				begin_drag()
