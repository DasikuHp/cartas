class_name IntentBadge
extends Control
## Insignia de intención flotando sobre la cabeza del enemigo. La información
## completa es un pilar del GDD (pilar 4), así que esto NUNCA se oculta: sólo
## cambia, y cuando cambia lo anuncia con un pulso.

const ICON := 52.0
const FLOAT_PX := 6.0

var _panel: PanelContainer
var _icon: TextureRect
var _label: Label
var _last_key: String = ""
var _t: float = 0.0


func setup() -> IntentBadge:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.BG_DEEP, SymTheme.OUTLINE, 3, 22))
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(box)
	_icon = SymTheme.glow_icon(null, ICON, SymTheme.DMG_RED)
	box.add_child(_icon)
	_label = SymTheme.title_label("", 34, SymTheme.TEXT_LIGHT)
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(_label)
	return self


## `intent` es la entrada de CombatEngine.current_intents().
func show_intent(intent: Dictionary, enemy) -> void:
	var move: String = intent.get("move", "")
	var text := _text(intent, enemy)
	var key := "%s|%s" % [move, text]
	_icon.texture = SymTheme.intent_icon(intent.get("icon", "sword"))
	_icon.modulate = SymTheme.DMG_RED if move == "attack" else SymTheme.BLOCK_BLUE
	_label.text = text
	_label.add_theme_color_override("font_color",
		SymTheme.DMG_RED.lightened(0.35) if move == "attack" else SymTheme.TEXT_LIGHT)
	if key != _last_key and _last_key != "":
		_pulse()
	_last_key = key
	_panel.reset_size()
	_panel.position = -_panel.size / 2.0


func _text(intent: Dictionary, enemy) -> String:
	match intent.get("move", ""):
		"attack":
			return str(int(intent["amount"]) + enemy.power_stacks("strength"))
		"block":
			return str(int(intent["amount"]))
		"heal":
			return str(int(intent["amount"]))
		"apply_power":
			return "+%d" % int(intent.get("stacks", 0))
	return "?"


func _pulse() -> void:
	_panel.pivot_offset = _panel.size / 2.0
	var tw := TweenKit.scale_tween(_panel)
	tw.tween_property(_panel, "scale", Vector2.ONE * 1.22, 0.1)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.16)


func _process(delta: float) -> void:
	# Flotación lenta: nada en la arena está nunca completamente quieto.
	_t += delta
	if _panel != null:
		_panel.position.y = -_panel.size.y / 2.0 + sin(_t * 1.6) * FLOAT_PX
