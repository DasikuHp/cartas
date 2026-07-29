class_name ArmHealth
extends Control
## TU VIDA ES TU BRAZO. Sustituye la barra del jugador (rediseño 28 jul): el
## mismo brazo que mide la energía, partido en 8 bandas con ffmpeg
## (`scripts/cut_arm_health.sh`), se apaga de la MANO hacia la muñeca según te
## van pegando. La barra genérica no era de nadie; este brazo es el tuyo, y es el
## de tu personaje —leproso, burgués o mago tienen brazos distintos—.
##
## El número sigue estando, y grande: hay que poder hacer la cuenta de si el
## golpe que se avecina te mata. Ver forma no exime de dar cifra.
##
## API espejo de ActorView para que el AnimDirector no note el cambio:
## `sync`, `hit_point`, `react_hit`, `react_block`, `set_values`, `kind`.

const SEGMENTS := 8
const ARM_H := 380.0
const SRC := "res://assets/ui/vida/brazo_%s_%d.png"
## Mismo apagado que la energía (combat_screen.ARM_OFF): un solo idioma para los
## dos brazos, el que gastas y el que te queda.
const OFF := Color(0.30, 0.27, 0.24, 0.85)
const FILL_DELAY := 0.3          # el retardo fantasma de la barra de siempre

var kind := "player"
var unit = null

var _segs: Array[TextureRect] = []
var _hp_label: Label
var _max_label: Label
var _block_box: PanelContainer
var _block_label: Label
var _hp: int = 0
var _max_hp: int = 1
var _shown_alive: int = -1
var _arm_w: float = 100.0


func setup(character: String) -> ArmHealth:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var char_id := character if ResourceLoader.exists(SRC % [character, 0]) else "leproso"
	var seg_h := ARM_H / float(SEGMENTS)
	for i in SEGMENTS:
		var tex: Texture2D = load(SRC % [char_id, i]) if ResourceLoader.exists(SRC % [char_id, i]) \
			else null
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		# STRETCH_SCALE, no KEEP_ASPECT: las bandas tienen que quedar PEGADAS. Con
		# aspecto centrado aparecían costuras entre trozo y trozo.
		r.stretch_mode = TextureRect.STRETCH_SCALE
		if tex != null:
			_arm_w = ARM_H * float(tex.get_width()) / float(tex.get_height() * SEGMENTS)
		r.size = Vector2(_arm_w, seg_h)
		r.position = Vector2(0.0, float(i) * seg_h)
		r.pivot_offset = Vector2(_arm_w * 0.5, seg_h * 0.5)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(r)
		_segs.append(r)
	size = Vector2(_arm_w, ARM_H)

	# La cifra, a la izquierda del brazo y alineada a la derecha: los números
	# crecen hacia el brazo, no se alejan de él.
	_hp_label = SymTheme.title_label("0", 44, SymTheme.TEXT_LIGHT)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_label.add_theme_constant_override("outline_size", 8)
	_hp_label.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_hp_label.size = Vector2(130.0, 52.0)
	_hp_label.position = Vector2(-142.0, 6.0)
	_hp_label.pivot_offset = Vector2(130.0, 26.0)
	_hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hp_label)
	_max_label = SymTheme.body_label("/ 0", 18, SymTheme.TEXT_LIGHT.darkened(0.25))
	_max_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_max_label.add_theme_constant_override("outline_size", 5)
	_max_label.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_max_label.size = Vector2(130.0, 24.0)
	_max_label.position = Vector2(-142.0, 56.0)
	_max_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_max_label)

	# El escudo: mismo lenguaje que la barra de los enemigos (health_bar.gd).
	_block_box = PanelContainer.new()
	_block_box.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.BLOCK_BLUE, SymTheme.OUTLINE, 2, 14))
	_block_box.position = Vector2(-92.0, 92.0)
	_block_box.visible = false
	_block_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_block_label = SymTheme.title_label("0", 22, SymTheme.BG_DEEP)
	_block_box.add_child(_block_label)
	add_child(_block_box)
	return self


func sync(p_unit, animated: bool = true) -> void:
	unit = p_unit
	set_values(p_unit.hp, p_unit.max_hp, p_unit.block, animated)


## Cuántas bandas siguen vivas. Se cuentan desde la MUÑECA: lo primero que
## pierdes es la mano, que es con lo que juegas. Con 1 solo punto de vida queda
## una banda encendida — que no parezca que ya estás muerto.
func _alive_count() -> int:
	if _hp <= 0:
		return 0
	return clampi(int(ceil(float(_hp) / float(_max_hp) * SEGMENTS)), 1, SEGMENTS)


func set_values(hp: int, max_hp: int, block: int, animated: bool = true) -> void:
	var was := _hp
	_hp = hp
	_max_hp = maxi(max_hp, 1)
	_hp_label.text = str(_hp)
	_max_label.text = "/ %d" % _max_hp
	_hp_label.add_theme_color_override("font_color", _hp_color())
	_block_box.visible = block > 0
	_block_label.text = str(block)
	var alive := _alive_count()
	if alive == _shown_alive:
		return
	var first := _shown_alive < 0
	_shown_alive = alive
	for i in SEGMENTS:
		var lit := i >= SEGMENTS - alive
		var seg := _segs[i]
		var target := Color.WHITE if lit else OFF
		if not animated or first:
			seg.modulate = target
			seg.position.y = float(i) * (ARM_H / float(SEGMENTS))
			seg.rotation = 0.0
			continue
		if seg.modulate.is_equal_approx(target):
			continue
		if lit:
			_regrow(seg, i)
		else:
			_wither(seg, i)
	if animated and not first and hp < was:
		_punch_number()


## El número también avisa: verde de sobra → ámbar → rojo, la misma escalera de
## color que tenía la barra. Es lo único que se conserva de ella.
func _hp_color() -> Color:
	var ratio := clampf(float(_hp) / float(_max_hp), 0.0, 1.0)
	if ratio > 0.5:
		return SymTheme.TEXT_LIGHT
	return SymTheme.CHITIN_AMBER.lightened(0.15) if ratio > 0.25 else SymTheme.DMG_RED


## Una banda que muere: destello rojo, se descuelga y se apaga. Cae con retardo
## —el mismo `FILL_DELAY` del fantasma de la barra— para que primero veas el
## golpe y después la pérdida, no las dos cosas encimadas.
func _wither(seg: TextureRect, i: int) -> void:
	var base_y := float(i) * (ARM_H / float(SEGMENTS))
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(seg, "modulate", SymTheme.DMG_RED.lightened(0.4), 0.07)
	tw.chain().tween_interval(FILL_DELAY)
	tw.chain().tween_property(seg, "modulate", OFF, 0.22)
	tw.parallel().tween_property(seg, "position:y", base_y + 14.0, 0.26) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(seg, "rotation", (0.09 if i % 2 == 0 else -0.09), 0.26)


## Curarse: la banda vuelve desde abajo con un golpe de escala. La carne
## regresa, no se "rellena".
func _regrow(seg: TextureRect, i: int) -> void:
	var base_y := float(i) * (ARM_H / float(SEGMENTS))
	seg.scale = Vector2(0.86, 0.7)
	var tw := TweenKit.scale_tween(seg)
	tw.set_parallel(true)
	tw.tween_property(seg, "modulate", Color.WHITE, 0.18)
	tw.tween_property(seg, "position:y", base_y, 0.22)
	tw.tween_property(seg, "rotation", 0.0, 0.22)
	tw.tween_property(seg, "scale", Vector2.ONE, 0.26) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func _punch_number() -> void:
	_hp_label.scale = Vector2(1.25, 1.25)
	var tw := TweenKit.scale_tween(_hp_label)
	tw.tween_property(_hp_label, "scale", Vector2.ONE, 0.24)


## Los números flotantes nacen sobre el brazo, a media altura.
func hit_point() -> Vector2:
	return position + Vector2(_arm_w * 0.5, ARM_H * 0.45)


## Sin cuerpo en la arena, el golpe SACUDE el brazo entero: sigue habiendo
## reacción física aunque el jugador no tenga sprite.
func react_hit() -> void:
	var base := position.x
	var t := create_tween()
	t.tween_property(self, "position:x", base + 12.0, 0.05)
	t.tween_property(self, "position:x", base - 9.0, 0.05)
	t.tween_property(self, "position:x", base, 0.08)


func react_block() -> void:
	_block_box.scale = Vector2(1.3, 1.3)
	var tw := TweenKit.scale_tween(_block_box)
	tw.tween_property(_block_box, "scale", Vector2.ONE, 0.22)


## Morir: el brazo entero se descuelga. El director llama a `die()` sobre quien
## cae sea quien sea, así que esto NO es opcional — sin él, morir el jugador
## reventaba con "método no encontrado".
func die() -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "modulate:a", 0.0, 0.6)
	tw.tween_property(self, "position:y", position.y + 90.0, 0.6) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "rotation", 0.22, 0.6)
