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

const CARD_SIZE := Vector2(210.0, 290.0)
const REFLOW_SPEED := 16.0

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
var _panel: PanelContainer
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


func _on_hover_out() -> void:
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


func set_playable(playable: bool) -> void:
	selectable = playable
	modulate = Color.WHITE if playable else Color(0.5, 0.5, 0.58)
	_panel.modulate = Color.WHITE if playable else Color(0.85, 0.85, 0.9)


func set_selected(on: bool) -> void:
	var border: Color = SymTheme.VENOM_GREEN if on else SymTheme.RARITY_COLOR[_rarity_key()]
	_panel.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.SURFACE, border, 5 if on else 3, 12))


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

func _rarity_key() -> String:
	if card.is_hybrid():
		return "hybrid"
	return _db.card(card.template_id).rarity


func _build() -> void:
	# Sombra: mismo marco en negro, desplazado. Gira con la carta [ref].
	_shadow = Panel.new()
	_shadow.add_theme_stylebox_override("panel",
		SymTheme.panel_style(Color(0, 0, 0, TweenKit.SHADOW_ALPHA), Color(0, 0, 0, 0), 0, 12))
	_shadow.size = CARD_SIZE
	_shadow.position = TweenKit.SHADOW_OFFSET
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shadow)

	_panel = PanelContainer.new()
	# set_anchors_preset conserva los offsets actuales: si antes se le da un
	# size, el rect resultante sale DUPLICADO. Hay que fijar anclas y offsets.
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	set_selected(false)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(vbox)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(head)
	_cost_label = SymTheme.title_label(str(card.effective_cost(_db)), 24, SymTheme.BG_DEEP)
	var cost_panel := PanelContainer.new()
	cost_panel.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.ENERGY_YELLOW, SymTheme.OUTLINE, 2, 18))
	cost_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_panel.add_child(_cost_label)
	head.add_child(cost_panel)
	var name_l := SymTheme.title_label(card.display_name(_db), 16)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(name_l)

	var icons := HBoxContainer.new()
	icons.alignment = BoxContainer.ALIGNMENT_CENTER
	icons.size_flags_vertical = Control.SIZE_EXPAND_FILL
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(icons)
	for fam in card.effective_families(_db):
		icons.add_child(SymTheme.glow_icon(SymTheme.family_icon(fam), 82.0,
			SymTheme.FAMILY_COLOR.get(fam, SymTheme.TEXT_LIGHT)))

	var text_l := SymTheme.body_label(card.display_text(_db), 14)
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_l.custom_minimum_size = Vector2(0, 88)
	vbox.add_child(text_l)


func _on_gui_input(event: InputEvent) -> void:
	if not selectable or _scripted:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			card_clicked.emit(self)
			# Sólo la mano arrastra. En draft/fusión la carta se elige clicando.
			if _free_layout:
				begin_drag()
