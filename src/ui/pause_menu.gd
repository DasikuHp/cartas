class_name PauseMenu
extends Control
## EL MENÚ DE PAUSA — ESC en cualquier momento de la partida.
##
## Cuelga de GameRoot y no de la pantalla de turno, así que sobrevive a los
## cambios de pantalla y funciona igual en combate, botín, descanso o fusión.
## Congela el árbol (`get_tree().paused`) y se procesa a sí mismo aparte.
##
## Cinco salidas: seguir, tocar opciones, cambiar de mano, volver al menú o
## guardar y salir. Las tres últimas usan el autoguardado que ya existe (uno por
## nodo de la run): el COMBATE en curso no se serializa —decisión vieja del
## motor—, así que salir a mitad de una pelea la reinicia. Eso se dice en
## pantalla, no se esconde.

signal resumed
signal to_title
signal to_hands
signal quit_game

const CONFIG_PATH := "user://symbiont_config.json"
## Los buses de audio se crean en código (no hay `default_bus_layout` propio):
## Master manda sobre Música y Efectos, que es lo que pide el menú.
const BUS_MUSIC := "Musica"
## "SFX" ya lo crea `Sfx._ensure_bus`: se reutiliza en vez de inventar otro bus
## paralelo que no escucharía nadie.
const BUS_SFX := "SFX"
## Resoluciones ofrecidas. Todas 16:9 — el juego compone sobre 1920×1080 con
## `stretch/aspect=expand`, así que otra proporción deformaría la escena.
const RESOLUTIONS: Array = [
	{"label": "1280 × 720", "size": Vector2i(1280, 720)},
	{"label": "1600 × 900", "size": Vector2i(1600, 900)},
	{"label": "1920 × 1080", "size": Vector2i(1920, 1080)},
]

var _panel: VBoxContainer
var _options: VBoxContainer
var _confirm: Control = null


func setup(in_combat: bool, in_run: bool = true) -> PauseMenu:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 500
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED

	var veil := ColorRect.new()
	veil.color = Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.84)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = VBoxContainer.new()
	_panel.add_theme_constant_override("separation", 10)
	center.add_child(_panel)

	var title := SymTheme.title_label("PAUSA", 56, SymTheme.ENERGY_YELLOW)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_panel.add_child(title)

	var seguir := SymTheme.menu_button("Continuar", 340.0)
	seguir.pressed.connect(_on_resume)
	_panel.add_child(seguir)

	var conf := SymTheme.menu_button("Configuración", 340.0)
	conf.pressed.connect(_toggle_options)
	_panel.add_child(conf)

	_options = _build_options()
	_options.visible = false
	_panel.add_child(_options)

	# Cambiar de mano es empezar de cero: se pregunta antes.
	if in_run:
		var manos := SymTheme.menu_button("Elegir otra mano", 340.0)
		manos.pressed.connect(func() -> void: _ask(
			"Elegir otra mano empieza una RUN NUEVA.\nLa actual se pierde.",
			func() -> void: _unpause(); to_hands.emit()))
		_panel.add_child(manos)

	var menu := SymTheme.menu_button("Volver al menú", 340.0)
	menu.pressed.connect(func() -> void: _unpause(); to_title.emit())
	_panel.add_child(menu)

	var salir := SymTheme.menu_button("Guardar y salir", 340.0)
	salir.pressed.connect(func() -> void: _unpause(); quit_game.emit())
	_panel.add_child(salir)

	# La letra pequeña honesta: en combate el guardado es del NODO, no del turno.
	if in_combat:
		var nota := SymTheme.body_label(
			"El combate en curso no se guarda: al volver empieza de nuevo.", 15,
			SymTheme.TEXT_LIGHT.darkened(0.25))
		nota.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_panel.add_child(nota)

	return self


## La pausa se echa AL ENTRAR EN EL ÁRBOL, no en `setup()`. `setup` se llama
## sobre un nodo recién creado que todavía no cuelga de nadie, así que allí
## `get_tree()` es null y congelar el juego reventaba con "Invalid assignment of
## property 'paused' on a null instance". El menú nunca llegó a abrirse hasta que
## el harness de capturas lo destapó.
func _ready() -> void:
	get_tree().paused = true
	# El director de animación juega con `Engine.time_scale` para el hitstop; si
	# la pausa lo pilla a media sacudida el menú se abriría a cámara lenta.
	Engine.time_scale = 1.0


# --- Configuración -------------------------------------------------------------

func _build_options() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var cfg := load_config()

	box.add_child(_slider("Música", float(cfg.get("volumen_musica", 0.8)),
		func(v: float) -> void:
			apply_bus_volume(BUS_MUSIC, v)
			_store("volumen_musica", v)))
	box.add_child(_slider("Efectos", float(cfg.get("volumen_efectos", 1.0)),
		func(v: float) -> void:
			apply_bus_volume(BUS_SFX, v)
			_store("volumen_efectos", v)))
	box.add_child(_slider("General", float(cfg.get("volumen_master", 1.0)),
		func(v: float) -> void:
			apply_master(v)
			_store("volumen_master", v)))

	var res_l := SymTheme.body_label("Resolución", 17)
	res_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(res_l)
	var res := OptionButton.new()
	res.custom_minimum_size = Vector2(340.0, 38.0)
	for i in RESOLUTIONS.size():
		res.add_item(String(RESOLUTIONS[i]["label"]), i)
	res.selected = clampi(int(cfg.get("resolucion", RESOLUTIONS.size() - 1)),
		0, RESOLUTIONS.size() - 1)
	res.item_selected.connect(func(i: int) -> void:
		apply_resolution(i)
		_store("resolucion", i))
	box.add_child(res)

	var full := CheckButton.new()
	full.text = "Pantalla completa"
	full.button_pressed = bool(cfg.get("fullscreen", false))
	full.toggled.connect(func(on: bool) -> void:
		apply_fullscreen(on)
		_store("fullscreen", on))
	box.add_child(full)
	return box


func _slider(label: String, value: float, on_change: Callable) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var l := SymTheme.body_label(label, 17)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(340.0, 26.0)
	s.value_changed.connect(on_change)
	box.add_child(s)
	return box


func _toggle_options() -> void:
	_options.visible = not _options.visible


# --- Confirmación --------------------------------------------------------------

## Lo que destruye una run se confirma. Sale sobre el propio menú, sin salir de él.
func _ask(text: String, on_yes: Callable) -> void:
	if _confirm != null and is_instance_valid(_confirm):
		_confirm.queue_free()
	_confirm = Control.new()
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.z_index = 10
	add_child(_confirm)
	var veil := ColorRect.new()
	veil.color = Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.88)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	center.add_child(col)
	var l := SymTheme.title_label(text, 26, SymTheme.DMG_RED.lightened(0.2))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	var si := SymTheme.menu_button("Sí, empezar de cero", 380.0)
	si.pressed.connect(on_yes)
	col.add_child(si)
	var no := SymTheme.menu_button("No, seguir jugando", 380.0)
	no.pressed.connect(func() -> void:
		_confirm.queue_free()
		_confirm = null)
	col.add_child(no)


# --- Cierre --------------------------------------------------------------------

func _on_resume() -> void:
	_unpause()
	resumed.emit()


func _unpause() -> void:
	get_tree().paused = false
	queue_free()


## ESC también cierra: entrar y salir con la misma tecla. `_input` (no
## `_unhandled_input`) porque el menú se traga la tecla antes que nadie.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		# Con una confirmación abierta, ESC la cancela; no cierra el menú entero.
		if _confirm != null and is_instance_valid(_confirm):
			_confirm.queue_free()
			_confirm = null
			return
		_on_resume()


# --- Configuración persistente -------------------------------------------------

## Se guarda en su PROPIO fichero, no en el save de la run: la run se borra al
## morir y el volumen no tiene por qué morir con ella.
static func load_config() -> Dictionary:
	if not FileAccess.file_exists(CONFIG_PATH):
		return {}
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


static func save_config(cfg: Dictionary) -> void:
	var f := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(cfg, "\t"))


func _store(key: String, value) -> void:
	var cfg := load_config()
	cfg[key] = value
	save_config(cfg)


## Crea los buses Música y Efectos si no existen. Se llama antes que nada, porque
## `Sfx` enruta sus reproductores al bus de efectos y necesita encontrarlo.
static func ensure_buses() -> void:
	for name_s in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(name_s) != -1:
			continue
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, name_s)
		AudioServer.set_bus_send(idx, "Master")


static func _to_db(v: float) -> float:
	return -80.0 if v <= 0.001 else linear_to_db(clampf(v, 0.0, 1.0))


static func apply_master(v: float) -> void:
	AudioServer.set_bus_volume_db(0, _to_db(v))


static func apply_bus_volume(bus: String, v: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, _to_db(v))


static func apply_fullscreen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on
		else DisplayServer.WINDOW_MODE_WINDOWED)


## Cambiar de resolución sólo tiene sentido en ventana: en pantalla completa la
## decide el monitor.
static func apply_resolution(idx: int) -> void:
	if idx < 0 or idx >= RESOLUTIONS.size():
		return
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		return
	DisplayServer.window_set_size(RESOLUTIONS[idx]["size"])


## Deja el juego como lo dejó el jugador la última vez. La llama GameRoot al nacer.
static func apply_saved_config() -> void:
	ensure_buses()
	var cfg := load_config()
	apply_master(float(cfg.get("volumen_master", 1.0)))
	apply_bus_volume(BUS_MUSIC, float(cfg.get("volumen_musica", 0.8)))
	apply_bus_volume(BUS_SFX, float(cfg.get("volumen_efectos", 1.0)))
	if cfg.has("resolucion"):
		apply_resolution(int(cfg["resolucion"]))
	if bool(cfg.get("fullscreen", false)):
		apply_fullscreen(true)
