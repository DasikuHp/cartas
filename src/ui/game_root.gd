class_name GameRoot
extends Control
## Shell del juego: título → run (combate/draft/descanso/fusión) → fin. Cambia
## pantallas según el estado de RunState, auto-guarda tras cada paso y restaura
## desde user://symbiont_save.json. La lógica vive en src/core; esto solo orquesta.

const SAVE_PATH := "user://symbiont_save.json"
const CRT_ENABLED := true
const BACKGROUNDS := {
	"combat": "res://assets/ai/bg_cienaga.png",
	"elite": "res://assets/ai/bg_cueva_quitinosa.png",
	"boss": "res://assets/ai/bg_nido.png",
}

var db: Db
var run: RunState
var _screen: Control = null


func _ready() -> void:
	theme = SymTheme.build()
	db = Db.load_all()
	if CRT_ENABLED:
		_mount_crt_filter()
	_show_title()


## Overlay global CRT: CanvasLayer alto para quedar sobre cualquier pantalla.
func _mount_crt_filter() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/crt_filter.gdshader")
	rect.material = mat
	layer.add_child(rect)
	add_child(layer)


func _swap_screen(next: Control) -> void:
	if _screen != null:
		_screen.queue_free()
	_screen = next
	add_child(next)


func _show_title() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/ai/bg_nido.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.modulate = Color(0.45, 0.4, 0.5)
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)
	vbox.add_child(SymTheme.title_label("SYMBIONT", 64, SymTheme.ENERGY_YELLOW))
	vbox.add_child(SymTheme.body_label("El mazo ES el cuerpo.", 18))
	var new_btn := Button.new()
	new_btn.text = "Nueva run"
	new_btn.pressed.connect(_on_new_run)
	vbox.add_child(new_btn)
	if FileAccess.file_exists(SAVE_PATH):
		var cont := Button.new()
		cont.text = "Continuar"
		cont.pressed.connect(_on_continue)
		vbox.add_child(cont)
	_swap_screen(root)


## "Nueva run" ya no arranca nada: primero se elige la mano (boceto 27 jul).
func _on_new_run() -> void:
	var screen := HandSelectScreen.new().setup()
	screen.hand_chosen.connect(_start_run)
	_swap_screen(screen)


## La run nace aquí, con la mano elegida en el carrusel.
func _start_run(character: String) -> void:
	run = RunState.start_new(db, int(Time.get_unix_time_from_system()), character)
	_save()
	_next_node()


func _on_continue() -> void:
	run = SaveIo.load_run(SAVE_PATH, db)
	if run.has_rewards():
		_show_draft()   # el save cayó a mitad de botín: no se pierde
	else:
		_next_node()


func _save() -> void:
	SaveIo.save_run(run, SAVE_PATH)


## Decide la pantalla del nodo actual de la run.
func _next_node() -> void:
	_save()
	if run.defeated:
		_show_end("LA CRIATURA HA CAÍDO", SymTheme.DMG_RED)
		return
	if run.is_complete():
		_show_end("ACTO 1 SUPERADO — LA COLMENA HA CAÍDO", SymTheme.ENERGY_YELLOW)
		return
	var node := run.current_encounter()
	match node.get("type", ""):
		"rest":
			_show_rest()
		_:
			_show_combat(node.get("type", "combat"))


func _show_combat(node_type: String) -> void:
	var engine := run.make_combat()
	var screen := CombatScreen.new()
	screen.setup(db, engine, BACKGROUNDS.get(node_type, BACKGROUNDS["combat"]),
		run.creature_parts, run)
	screen.combat_finished.connect(_on_combat_finished)
	_swap_screen(screen)


func _on_combat_finished(result: Dictionary) -> void:
	run.apply_combat_result(result)
	_save()
	if result.get("victory", false) and run.has_rewards():
		_show_draft()
	else:
		_next_node()


func _show_draft() -> void:
	var screen := DraftScreen.new()
	screen.setup(db, run)
	screen.reward_taken.connect(_on_reward_taken)
	screen.fusion_requested.connect(_show_fusion.bind("draft"))
	_swap_screen(screen)


func _on_reward_taken() -> void:
	_next_node()


func _show_rest() -> void:
	var screen := RestScreen.new()
	screen.setup(db, run)
	screen.rest_done.connect(_next_node)
	screen.fusion_requested.connect(_show_fusion.bind("rest"))
	_swap_screen(screen)


func _show_fusion(origin: String) -> void:
	var screen := FusionScreen.new()
	screen.setup(db, run)
	screen.fusion_done.connect(_on_fusion_done.bind(origin))
	_swap_screen(screen)


func _on_fusion_done(origin: String) -> void:
	_save()
	# Desde el botín, elegir la vía AMALGAMA ya gastó la recompensa: al salir de la
	# cámara se avanza, no se vuelve a ofrecer el botín.
	if origin == "draft":
		_next_node()
	else:
		_show_rest()


func _show_end(msg: String, color: Color) -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(SymTheme.backdrop("res://assets/ai/bg_nido.png", 0.4))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)
	vbox.add_child(SymTheme.title_label(msg, 36, color))
	var creature := CreatureView.new()
	creature.show_creature(db, run.creature_parts)
	vbox.add_child(creature)
	var again := Button.new()
	again.text = "Nueva run"
	again.pressed.connect(_on_new_run)
	vbox.add_child(again)
	_swap_screen(root)
