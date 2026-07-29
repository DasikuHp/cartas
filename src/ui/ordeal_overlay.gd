class_name OrdealOverlay
extends Control
## LA ORDALÍA — la prueba de pulso de los élites y del jefe.
##
## Un cerco se cierra sobre una diana. Pulsas cuando encaja. Fallas —pronto,
## tarde o no pulsas— y PIERDES EL TURNO entero: la mano se descarta y los bichos
## actúan sin que hayas hecho nada.
##
## Es la única mecánica del juego que no se resuelve pensando. Va aquí a
## propósito: contra un élite o el jefe, tener buen mazo deja de bastar.
##
## El motor no sabe nada de esto: sólo deja una ordalía pendiente
## (`CombatEngine.pending_ordeal`) y espera un `resolve_ordeal(bool)`.

signal finished(passed: bool)

const RING := 74.0            # radio de la diana
const TOL := 26.0             # margen de acierto, en píxeles de radio
const APPROACH := 2.9         # de cuánto más grande arranca el cerco
const MARGIN := Vector2(360.0, 260.0)   # dónde pueden salir las dianas

var _hits_needed: int = 2
var _window: float = 1.1      # segundos que tarda el cerco en cerrarse
var _done: int = 0
var _t: float = 0.0
var _center: Vector2 = Vector2.ZERO
var _flash: float = 0.0       # >0 acierto, <0 fallo (para pintar el destello)
var _over: bool = false
var _rng := RandomNumberGenerator.new()
var _counter: Label


func setup(spec: Dictionary, seed_val: int = 0) -> OrdealOverlay:
	_hits_needed = maxi(int(spec.get("hits", 2)), 1)
	_window = maxf(float(spec.get("window", 1.1)), 0.35)
	_rng.seed = seed_val
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 400

	var veil := ColorRect.new()
	veil.color = Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.72)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	var title := SymTheme.title_label("LA ORDALÍA", 64, SymTheme.DMG_RED)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 12)
	title.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	title.size = Vector2(1920.0, 80.0)
	title.position = Vector2(0.0, 70.0)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)

	var sub := SymTheme.body_label(
		"PULSA cuando el cerco encaje en la diana. Si fallas, pierdes el turno.", 22)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_constant_override("outline_size", 6)
	sub.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	sub.size = Vector2(1920.0, 30.0)
	sub.position = Vector2(0.0, 156.0)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub)

	_counter = SymTheme.title_label("", 30, SymTheme.ENERGY_YELLOW)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.add_theme_constant_override("outline_size", 7)
	_counter.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_counter.size = Vector2(1920.0, 40.0)
	_counter.position = Vector2(0.0, 196.0)
	_counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_counter)

	_next_target()
	return self


func _next_target() -> void:
	_t = 0.0
	_center = Vector2(
		_rng.randf_range(MARGIN.x, 1920.0 - MARGIN.x),
		_rng.randf_range(MARGIN.y + 120.0, 1080.0 - MARGIN.y))
	_counter.text = "%d / %d" % [_done, _hits_needed]
	queue_redraw()


func _process(delta: float) -> void:
	if _over:
		return
	_t += delta
	if _flash != 0.0:
		_flash = move_toward(_flash, 0.0, delta * 3.0)
	# El cerco llegó al centro sin que pulses: fallo por dejadez, que cuenta igual.
	if _t > _window + TOL / (RING * APPROACH) * _window:
		_fail()
	queue_redraw()


## Radio actual del cerco que se cierra.
func _approach_radius() -> float:
	return maxf(RING * APPROACH * (1.0 - _t / _window), 0.0)


func _gui_input(event: InputEvent) -> void:
	if _over or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not (mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	if absf(_approach_radius() - RING) <= TOL:
		_hit()
	else:
		_fail()


func _hit() -> void:
	_done += 1
	_flash = 1.0
	Sfx.play("card_pick")
	Vfx.ring(self, _center, SymTheme.PUDRE_GREEN, RING * 2.2, 0.3)
	if _done >= _hits_needed:
		_end(true)
	else:
		_next_target()


func _fail() -> void:
	_flash = -1.0
	Sfx.play("card_reject")
	Vfx.screen_flash(self, SymTheme.DMG_RED, 0.4, 0.35)
	_end(false)


func _end(passed: bool) -> void:
	_over = true
	_counter.text = "SUPERADA" if passed else "TURNO PERDIDO"
	_counter.add_theme_color_override("font_color",
		SymTheme.PUDRE_GREEN if passed else SymTheme.DMG_RED)
	queue_redraw()
	var tw := create_tween()
	tw.tween_interval(0.45)
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func() -> void:
		finished.emit(passed)
		queue_free())


func _draw() -> void:
	if _over and _flash == 0.0:
		return
	# La diana: el sitio donde el cerco tiene que encajar.
	var ok_zone := SymTheme.ENERGY_YELLOW
	if _flash > 0.0:
		ok_zone = SymTheme.PUDRE_GREEN
	elif _flash < 0.0:
		ok_zone = SymTheme.DMG_RED
	draw_arc(_center, RING, 0.0, TAU, 64, Color(ok_zone.r, ok_zone.g, ok_zone.b, 0.95), 5.0, true)
	# El margen de acierto, dibujado: la prueba no se juega a adivinar.
	draw_arc(_center, RING + TOL, 0.0, TAU, 64,
		Color(ok_zone.r, ok_zone.g, ok_zone.b, 0.22), 2.0, true)
	draw_arc(_center, maxf(RING - TOL, 2.0), 0.0, TAU, 64,
		Color(ok_zone.r, ok_zone.g, ok_zone.b, 0.22), 2.0, true)
	if _over:
		return
	# El cerco que se cierra.
	var r := _approach_radius()
	if r > 1.0:
		draw_arc(_center, r, 0.0, TAU, 72, SymTheme.TEXT_LIGHT, 4.0, true)
