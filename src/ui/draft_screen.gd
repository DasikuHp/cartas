class_name DraftScreen
extends Control
## Draft post-combate (el corazón dopaminérgico, GDD §1): el harvest del enemigo
## derrotado SIEMPRE es la primera opción; saltarse la recompensa siempre es
## legal (mazo pequeño = mazo rápido).

signal reward_taken
signal fusion_requested

var _db: Db
var _run: RunState


func setup(db: Db, run: RunState) -> void:
	_db = db
	_run = run
	_build()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(SymTheme.backdrop("res://assets/ai/bg_nido.png", 0.5))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	center.add_child(vbox)
	vbox.add_child(SymTheme.title_label("BOTÍN DE LA CACERÍA", 30, SymTheme.ENERGY_YELLOW))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	vbox.add_child(row)
	var options := _run.reward_options()
	for i in options.size():
		row.add_child(_option_view(options[i], i))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	vbox.add_child(buttons)
	var skip := Button.new()
	skip.text = "Rechazar botín"
	skip.pressed.connect(_on_skip)
	buttons.add_child(skip)
	if _run.plasma > 0:
		var fuse_btn := Button.new()
		fuse_btn.text = "Amalgamar (%d plasma)" % _run.plasma
		fuse_btn.pressed.connect(func(): fusion_requested.emit())
		buttons.add_child(fuse_btn)


func _option_view(opt: Dictionary, idx: int) -> Control:
	if opt["type"] == "card":
		var cv := CardView.new().setup(_db, CardInstance.create(opt["id"], 0))
		cv.card_clicked.connect(_on_card_option.bind(idx))
		return cv
	# Parte: icono de familia + nombre + a qué nivel de rasgo llegaría.
	var t := _db.part(opt["id"])
	var panel := PanelContainer.new()
	panel.custom_minimum_size = CardView.CARD_SIZE
	panel.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.SURFACE, SymTheme.FAMILY_COLOR.get(t.family, SymTheme.TEXT_LIGHT), 4, 10))
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vbox)
	vbox.add_child(SymTheme.title_label("INJERTO", 13, SymTheme.ENERGY_YELLOW))
	vbox.add_child(SymTheme.title_label(t.name, 17))
	vbox.add_child(SymTheme.glow_icon(SymTheme.family_icon(t.family), 76.0,
		SymTheme.FAMILY_COLOR.get(t.family, SymTheme.TEXT_LIGHT)))
	var current := 0
	for pi in _run.creature_parts:
		if pi.template_id == t.id:
			current += pi.level
	vbox.add_child(SymTheme.body_label("Rasgo %d → %d" % [current, current + 1], 14))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(_on_part_gui_input.bind(idx))
	return panel


func _on_part_gui_input(event: InputEvent, idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_pick(idx)


func _on_card_option(_cv: CardView, idx: int) -> void:
	_pick(idx)


func _pick(idx: int) -> void:
	_run.pick_reward(idx)
	reward_taken.emit()


func _on_skip() -> void:
	_run.skip_reward()
	reward_taken.emit()
