class_name StatusStrip
extends HBoxContainer
## Tira de estados: un icono con contador por poder activo. Sustituye a la
## concatenación de texto crudo ("pudredumbre 2  strength 1  ") que se leía como una
## variable de depuración.
##
## Reconciliación por id: los iconos que siguen activos no se destruyen, sólo
## actualizan el número (y pulsan cuando cambia).

const ICON_SIZE := 34.0

var _slots: Dictionary = {}   # id -> Control


func setup() -> StatusStrip:
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self


## `powers` es el array de Power del Combatant.
func sync(powers: Array) -> void:
	var seen := {}
	for pw in powers:
		seen[pw.id] = true
		if _slots.has(pw.id):
			_update(_slots[pw.id], pw.stacks)
		else:
			_slots[pw.id] = _make(pw.id, pw.stacks)
	for id in _slots.keys():
		if not seen.has(id):
			var node: Control = _slots[id]
			_slots.erase(id)
			_fade_out(node)


func _make(id: String, stacks: int) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.tooltip_text = SymTheme.power_label(id)
	var icon := SymTheme.glow_icon(SymTheme.power_icon(id), ICON_SIZE, SymTheme.power_color(id))
	icon.size = Vector2(ICON_SIZE, ICON_SIZE)
	root.add_child(icon)
	var badge := SymTheme.title_label(str(stacks), 16, SymTheme.TEXT_LIGHT)
	badge.name = "Badge"
	badge.add_theme_constant_override("outline_size", 6)
	badge.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	badge.position = Vector2(ICON_SIZE * 0.55, ICON_SIZE * 0.45)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(badge)
	add_child(root)
	# Entra creciendo, para que aplicar un estado se note.
	root.pivot_offset = Vector2(ICON_SIZE, ICON_SIZE) / 2.0
	root.scale = Vector2.ZERO
	TweenKit.scale_tween(root).tween_property(root, "scale", Vector2.ONE, 0.2)
	return root


func _update(root: Control, stacks: int) -> void:
	var badge := root.get_node_or_null("Badge") as Label
	if badge == null or badge.text == str(stacks):
		return
	badge.text = str(stacks)
	root.pivot_offset = Vector2(ICON_SIZE, ICON_SIZE) / 2.0
	var tw := TweenKit.scale_tween(root)
	tw.tween_property(root, "scale", Vector2.ONE * 1.35, 0.09)
	tw.tween_property(root, "scale", Vector2.ONE, 0.14)


func _fade_out(node: Control) -> void:
	var tw := node.create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "scale", Vector2.ZERO, 0.16)
	tw.tween_property(node, "modulate:a", 0.0, 0.16)
	tw.chain().tween_callback(node.queue_free)
