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


func set_playable(playable: bool) -> void:
	selectable = playable
	modulate = Color.WHITE if playable else Color(0.46, 0.44, 0.42)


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

## Qué ilustración le toca, probando de la más propia a la más heredada y
## quedándose con la PRIMERA QUE EXISTE DE VERDAD.
##
## Antes devolvía la más propia a secas, así que una carta con `fusion_art` apuntando
## a un arte todavía no dibujado se caía hasta el icono de familia, cuando tenía a
## mano la ilustración de su principal. Los peldaños nuevos entran así: nacen sin
## arte propio y llevan la cara de quien mandó en la fusión hasta que se dibujen.
func _art_id() -> String:
	var deck: String = _db.card(card.template_id).deck
	var candidatos: Array = []
	if card.fusion_art != "":
		candidatos.append(card.fusion_art)
	if card.is_hybrid() and not card.fusion_lineage.is_empty():
		candidatos.append(String(card.fusion_lineage[0]))
	candidatos.append(card.template_id)
	for c in candidatos:
		if ResourceLoader.exists(ART % [deck, c]):
			return String(c)
	return ""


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
	var frame_path: String = FRAME.get(deck, FRAME["leproso"])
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
	# Y si NO existe no se pone nada. Aquí antes caía el icono SVG de game-icons, y
	# esos iconos son para ESTADOS —pudredumbre, espinas, fuerza—, donde un pictograma
	# plano es exactamente lo que hace falta. Metidos en la ventana de ilustración
	# quedan cutres y rompen el estilo de la baraja, que es tinta y aguada. Antes de
	# llegar aquí ya se ha probado el arte del principal, así que la ventana vacía
	# solo pasa con una carta huérfana de verdad.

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

	# Reglas en el panel inferior.
	var rr := _rect(zones["rules"])
	var text_l := SymTheme.body_label(card.display_text(_db), 13)
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text_l.size = rr.size
	text_l.position = rr.position
	text_l.clip_text = false
	text_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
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

	set_selected(false)


func _on_gui_input(event: InputEvent) -> void:
	if not selectable or _scripted:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			card_clicked.emit(self)
			# Sólo la mano arrastra. En draft/fusión la carta se elige clicando.
			if _free_layout:
				begin_drag()
