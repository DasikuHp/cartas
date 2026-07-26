class_name CreatureView
extends Control
## Composición de la criatura por slots (ART_DIRECTION): chasis central + cada
## PartInstance montada en el slot de su familia con offset y z-index fijos POR
## SLOT. Al subir el rasgo la parte escala (1→3→5 = 1.0→1.15→1.3) y gana tinte
## de acento. La evolución se VE (pilar 3).

const VIEW_SIZE := Vector2(360, 360)
## Recorte sin fondo. El PNG original lleva el fondo negro pegado y en la arena
## se veía como una caja opaca encima del pantano.
const CHASSIS := "res://assets/ai/cut/chasis_simbionte.png"
const PART_SIZE := 58.0
const OUTLINE_GROW := 1.14

## Slot por familia: posición (sobre 360x360), z-index y desplazamiento por
## instancia extra de la misma familia. Ajustados con capturas reales
## (docs/shots/combat.png): dorso y membranas van DETRÁS del chasis.
## Coordenadas leídas sobre el chasis real (assets/ai/cut/chasis_simbionte.png,
## 1024² normalizado a 360²): la cabeza está abajo-derecha del centro, la cúpula
## dorsal arriba-centro, el flanco delantero a la izquierda y la cola a la derecha.
const SLOTS := {
	"fauces": {"pos": Vector2(228, 200), "z": 3, "shift": Vector2(24, 14)},
	"caparazon": {"pos": Vector2(166, 98), "z": -1, "shift": Vector2(34, -10)},
	"glandulas": {"pos": Vector2(92, 214), "z": 2, "shift": Vector2(-14, 26)},
	"membranas": {"pos": Vector2(288, 132), "z": -1, "shift": Vector2(20, -22)},
}


func _init() -> void:
	custom_minimum_size = VIEW_SIZE


func _sprite(tex: Texture2D, dim: Vector2, center: Vector2, z: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size = dim
	r.position = center - dim / 2.0
	r.z_index = z
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


## Reconstruye el composite entero (idempotente: se llama tras cada injerto).
func show_creature(db: Db, parts: Array) -> void:
	for c in get_children():
		c.queue_free()
	var chassis := TextureRect.new()
	chassis.texture = load(CHASSIS)
	chassis.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chassis.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chassis.size = VIEW_SIZE
	chassis.z_index = 0
	add_child(chassis)
	var family_counts: Dictionary = {}
	# Nivel de RASGO por template (suma de instancias, regla Spore):
	var trait_level: Dictionary = {}
	for pi in parts:
		trait_level[pi.template_id] = int(trait_level.get(pi.template_id, 0)) + pi.level
	for pi in parts:
		var t := db.part(pi.template_id)
		if not SLOTS.has(t.family) or t.sprite == "":
			continue
		var idx := int(family_counts.get(t.family, 0))
		family_counts[t.family] = idx + 1
		var slot: Dictionary = SLOTS[t.family]
		var lvl := int(trait_level[pi.template_id])
		var scale_f := 1.0 + minf(float(lvl - 1), 4.0) * 0.075   # 1→1.0, 3→1.15, 5→1.3
		var base := Vector2(PART_SIZE, PART_SIZE) * scale_f
		var center := (slot["pos"] as Vector2) + (slot["shift"] as Vector2) * idx
		var tex: Texture2D = load(t.sprite)
		# Contorno oscuro (ART_DIRECTION §13): una copia en silueta, un pelo más
		# grande, detrás. Es lo que integra el flat-Kenney con el render pintado.
		var outline := _sprite(tex, base * OUTLINE_GROW, center, int(slot["z"]) - 1)
		outline.modulate = Color(SymTheme.OUTLINE.r, SymTheme.OUTLINE.g, SymTheme.OUTLINE.b, 0.9)
		# Tinte SIEMPRE: integra el sprite ajeno en la paleta; el acento sube al
		# activarse la keyword (rasgo ≥3).
		# Tinte fuerte a propósito: los sprites planos de Kenney sólo dejan de
		# leerse como pegatinas si pierden su color original casi del todo.
		var accent: float = 0.92 if lvl >= 3 else 0.78
		var spr := _sprite(tex, base, center, int(slot["z"]))
		spr.modulate = Color.WHITE.lerp(SymTheme.FAMILY_COLOR.get(t.family, Color.WHITE), accent).darkened(0.28)
