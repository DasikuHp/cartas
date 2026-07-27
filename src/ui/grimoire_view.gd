class_name GrimoireView
extends Control
## EL GRIMORIO — el registro de lo que TÚ has forjado.
##
## Vive en la esquina inferior izquierda, como un libro apoyado en el borde de la
## mesa. Se abre al clicarlo y lista **solo las fusiones ya hechas**: no es un
## catálogo de lo posible —eso sería un manual de instrucciones y mataría el
## descubrimiento—, es la prueba de lo que has encontrado.
##
## Y avisa. Cuando forjas algo que ya tenías, el libro se sacude y lo dice: repetir
## no está prohibido, pero tienes que saber que estás repitiendo.

const TAB := Vector2(206.0, 62.0)
const PANEL_W := 470.0
const PANEL_MAX_H := 560.0

var _run: RunState
var _tab: Panel
var _count_l: Label
var _panel: Control
var _list: VBoxContainer
var _empty_l: Label
var _notice: Label
var _open: bool = false
var _notice_tween: Tween


func setup(run: RunState) -> GrimoireView:
	_run = run
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = TAB
	z_index = 210            # por encima de las cartas, por debajo de la mano-cursor
	_build()
	refresh()
	return self


func _build() -> void:
	# La pestaña: un lomo de libro asomando por el borde.
	_tab = Panel.new()
	_tab.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.SURFACE.r, SymTheme.SURFACE.g, SymTheme.SURFACE.b, 0.94),
		SymTheme.CHITIN_AMBER, 2, 6))
	_tab.size = TAB
	_tab.pivot_offset = TAB / 2.0
	_tab.mouse_filter = Control.MOUSE_FILTER_STOP
	_tab.gui_input.connect(_on_tab_input)
	_tab.mouse_entered.connect(func(): Sfx.play("card_hover"))
	add_child(_tab)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab.add_child(row)
	row.add_child(SymTheme.glow_icon(
		load("res://assets/game-icons/lorc/dna1.svg"), 34.0, SymTheme.CHITIN_AMBER))
	var title := SymTheme.title_label("GRIMORIO", 19, SymTheme.TEXT_LIGHT)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	_count_l = SymTheme.title_label("0", 19, SymTheme.ENERGY_YELLOW)
	_count_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_count_l)

	# El aviso de repetición: sale del lomo hacia arriba y se apaga solo.
	_notice = SymTheme.title_label("", 18, SymTheme.DMG_RED.lightened(0.32))
	_notice.add_theme_constant_override("outline_size", 6)
	_notice.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_notice.size = Vector2(PANEL_W, 30.0)
	_notice.position = Vector2(0.0, -36.0)
	_notice.modulate.a = 0.0
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notice)

	# El panel abierto, encima del lomo.
	_panel = Control.new()
	_panel.size = Vector2(PANEL_W, PANEL_MAX_H)
	_panel.position = Vector2(0.0, -PANEL_MAX_H - 8.0)
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var bg := Panel.new()
	bg.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.96),
		SymTheme.CHITIN_AMBER, 2, 8))
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(bg)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	var head := SymTheme.title_label("LO QUE HAS FORJADO", 22, SymTheme.CHITIN_AMBER)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	_empty_l = SymTheme.body_label(
		"Nada todavía. Echa dos cartas al altar y verás qué sale.", 15,
		SymTheme.TEXT_LIGHT.darkened(0.36))
	_empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_empty_l)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)


## Repinta la lista con lo que el run tenga registrado ahora mismo.
func refresh() -> void:
	if _run == null:
		return
	var keys: Array = _run.grimoire.keys()
	keys.sort()
	_count_l.text = str(keys.size())
	_empty_l.visible = keys.is_empty()
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for k in keys:
		_list.add_child(_entry(String(k), _run.grimoire[k] as Dictionary))


func _entry(key: String, data: Dictionary) -> Control:
	var parts := key.split(">")
	var color := SymTheme.FLESH_VIOLET.lightened(0.35) \
		if String(data.get("kind", "")) == "amalgama" else SymTheme.CHITIN_AMBER
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_row)
	var name_l := SymTheme.title_label(String(data.get("name", key)), 18, color)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(name_l)
	var n := int(data.get("count", 1))
	if n > 1:
		var count_l := SymTheme.body_label("×%d" % n, 14, SymTheme.TEXT_LIGHT.darkened(0.4))
		count_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_row.add_child(count_l)
	# La receta, en crudo y con la flecha: el orden es la mitad del hallazgo.
	var recipe := SymTheme.body_label(
		"%s  ▸  %s" % [_pretty(parts[0]), _pretty(parts[1] if parts.size() > 1 else "")],
		13, SymTheme.TEXT_LIGHT.darkened(0.44))
	recipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(recipe)
	return row


## El id de plantilla en algo legible sin tener que cargar la Db aquí.
func _pretty(template_id: String) -> String:
	return template_id.trim_prefix("card_").replace("_", " ").capitalize()


# --- Interacción --------------------------------------------------------------

func _on_tab_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		toggle()


func toggle() -> void:
	_open = not _open
	Sfx.play("ui_click")
	if _open:
		refresh()
		_panel.visible = true
		_panel.modulate.a = 0.0
		_panel.position.y = -PANEL_MAX_H + 24.0
		var tw := TweenKit.move_tween(_panel)
		tw.set_parallel(true)
		tw.tween_property(_panel, "position:y", -PANEL_MAX_H - 8.0, 0.2)
		tw.tween_property(_panel, "modulate:a", 1.0, 0.16)
	else:
		var tw := _panel.create_tween()
		tw.tween_property(_panel, "modulate:a", 0.0, 0.12)
		tw.tween_callback(func(): _panel.visible = false)


## Una fusión acaba de entrar en el libro. `repeated` cuando ya la tenías: ahí es
## cuando el aviso importa.
func announce(born_name: String, repeated: int) -> void:
	refresh()
	var punch := TweenKit.scale_tween(_tab)
	punch.tween_property(_tab, "scale", Vector2.ONE * 1.14, 0.09)
	punch.tween_property(_tab, "scale", Vector2.ONE, 0.28)
	if repeated <= 1:
		_flash_notice("NUEVO EN EL GRIMORIO — %s" % born_name,
			SymTheme.ENERGY_YELLOW.lightened(0.2))
		Sfx.play("milestone")
	else:
		_flash_notice("YA LO HABÍAS FORJADO ×%d — %s" % [repeated, born_name],
			SymTheme.DMG_RED.lightened(0.32))


## Aviso previo, antes de confirmar: cuántas veces has hecho ya ESE par.
func warn_known(count: int) -> void:
	if count <= 0:
		return
	_flash_notice("ESTE PAR YA LO CONOCES ×%d" % count, SymTheme.DMG_RED.lightened(0.32))


func _flash_notice(text: String, color: Color) -> void:
	_notice.text = text
	_notice.add_theme_color_override("font_color", color)
	if _notice_tween != null and _notice_tween.is_valid():
		_notice_tween.kill()
	_notice.position.y = -30.0
	_notice_tween = TweenKit.move_tween(_notice)
	_notice_tween.set_parallel(true)
	_notice_tween.tween_property(_notice, "modulate:a", 1.0, 0.1)
	_notice_tween.tween_property(_notice, "position:y", -44.0, 0.3)
	_notice_tween.chain().tween_interval(2.0)
	_notice_tween.chain().tween_property(_notice, "modulate:a", 0.0, 0.5)
