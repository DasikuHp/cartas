class_name DamageNumber
extends Label
## Número flotante escalado por magnitud (GDD §7). Se autodestruye al acabar.

const KIND_COLOR := {
	"damage": SymTheme.DMG_RED,
	"block": SymTheme.BLOCK_BLUE,
	"heal": SymTheme.VENOM_GREEN,
	"poison": SymTheme.VENOM_GREEN,
	"power": SymTheme.ENERGY_YELLOW,
}


## Lanza un número en `parent`, centrado en `at` (coordenadas de `parent`).
static func spawn(parent: Control, at: Vector2, amount: int, kind: String = "damage") -> void:
	var n := DamageNumber.new()
	var size := TweenKit.number_size_for(amount)
	n.text = ("+%d" % amount) if kind in ["block", "heal"] else str(amount)
	n.add_theme_font_override("font", SymTheme.font_title())
	n.add_theme_font_size_override("font_size", size)
	n.add_theme_color_override("font_color", KIND_COLOR.get(kind, SymTheme.TEXT_LIGHT))
	# Contorno oscuro: legible sobre cualquier fondo pintado (ART_DIRECTION).
	n.add_theme_constant_override("outline_size", 8)
	n.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.z_index = 200
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(n)
	n.pivot_offset = n.size / 2.0
	n.position = at - n.size / 2.0
	n._animate(amount)


func _animate(amount: int) -> void:
	# Los golpes grandes entran con más pegada: escala inicial mayor.
	var punch := 1.0 + clampf(float(amount) / 40.0, 0.0, 0.6)
	scale = Vector2.ONE * punch
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "position:y", position.y - TweenKit.NUMBER_RISE_PX,
		TweenKit.NUMBER_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "scale", Vector2.ONE, 0.18) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(self, "modulate:a", 0.0, TweenKit.NUMBER_TIME * 0.5) \
		.set_delay(TweenKit.NUMBER_TIME * 0.5)
	tw.chain().tween_callback(queue_free)
