class_name RestScreen
extends Control
## Nodo de descanso: curar (RunState.resolve_rest) y acceso a la fusión si hay
## plasma. Sin opciones inventadas: lo que el run soporta (restricción).

signal rest_done
signal fusion_requested

var _run: RunState


func setup(_db: Db, run: RunState) -> void:
	_run = run
	_build()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(SymTheme.backdrop("res://assets/ai/bg_cienaga.png", 0.45))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	center.add_child(vbox)
	vbox.add_child(SymTheme.title_label("NIDO DE DESCANSO", 30, SymTheme.BILE_GREEN))
	vbox.add_child(SymTheme.body_label(
		"HP %d/%d · La criatura digiere lo cazado." % [_run.player_hp, _run.player_max_hp], 16))
	var rest_btn := Button.new()
	rest_btn.text = "Descansar (+%d HP)" % RunState.REST_HEAL
	rest_btn.pressed.connect(_on_rest)
	vbox.add_child(rest_btn)
	if _run.plasma > 0:
		var fuse_btn := Button.new()
		fuse_btn.text = "Amalgamar cartas (%d plasma)" % _run.plasma
		fuse_btn.pressed.connect(func(): fusion_requested.emit())
		vbox.add_child(fuse_btn)


func _on_rest() -> void:
	_run.resolve_rest()
	rest_done.emit()
