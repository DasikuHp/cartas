class_name FusionScreen
extends Control
## CÁMARA DE AMALGAMA — la fusión permanente entre combates.
##
## Antes esta pantalla llamaba a `Fusion.fuse` a pelo: no sabía de tiers, ni de
## dirección, ni del brazo bajo del tenedor, ni de maldiciones. Ahora conduce
## `Amalgam`, que es donde vive todo eso, y por tanto obliga a decir dos cosas que
## antes no se decían:
##
##   1. QUIÉN MANDA. El primero que eliges es el PRINCIPAL: su identidad es la que
##      sobrevive. A+B y B+A son cartas distintas, así que hay botón de invertir y
##      los dos papeles están escritos en pantalla, no implícitos en el orden.
##   2. QUÉ TE VA A COSTAR. Si el principal es de rango inferior se abre el
##      tenedor —ABERRACIÓN contra VESTIGIO— y la maldición se lee ENTERA antes de
##      confirmar. Una maldición que no se entiende no es una decisión, es una
##      trampa.

signal fusion_done

const REASON_TEXT := {
	"sin_plasma": "No queda plasma.",
	"misma_instancia": "Elige dos cartas distintas.",
	"hibrida_no_refusiona": "Una híbrida no puede volver a amalgamarse (máx 1 fusión por carta).",
	"carta_spec": "Esa carta aún no está implementada.",
	"familias_incompatibles": "Esas familias no son compatibles (whitelist de fusión).",
	"huesped_de_simbionte": "Un simbionte de tu mazo depende de esa carta: no puede consumirse.",
	"modo_no_ofrecido": "Ese brazo del tenedor no se abre con estas dos cartas.",
}

const MODE_TITLE := {
	Amalgam.MODE_ASCENSO: "ASCENSO",
	Amalgam.MODE_ABERRACION: "ABERRACIÓN",
	Amalgam.MODE_VESTIGIO: "VESTIGIO",
}

const MODE_FLAVOUR := {
	Amalgam.MODE_ASCENSO:
		"El principal absorbe y se lo queda todo. La vía limpia: sube un rango y no hay factura.",
	Amalgam.MODE_ABERRACION:
		"Absorbes por encima de tu rango. Te da más de lo que puedes contener, y por eso te cobra.",
	Amalgam.MODE_VESTIGIO:
		"Poco, pero limpio. De lo que absorbes solo queda un rastro, y ninguna deuda.",
}

const MODE_COLOR := {
	Amalgam.MODE_ASCENSO: SymTheme.ENERGY_YELLOW,
	Amalgam.MODE_ABERRACION: SymTheme.DMG_RED,
	Amalgam.MODE_VESTIGIO: SymTheme.BLOCK_BLUE,
}

const BADGE := 34.0

var _db: Db
var _run: RunState
var _principal: CardView = null      # el primero que eliges: manda
var _secundaria: CardView = null     # el segundo: se disuelve dentro
var _grid: GridContainer
var _status: Label
var _slot_p: Label
var _slot_s: Label
var _swap_btn: Button
var _fuse_btn: Button
var _plasma_label: Label
var _fx: Control                     # capa de nacimiento, por encima de todo
var _fork: ForkPanel = null
var _grimoire: GrimoireView = null
var _busy: bool = false


func setup(db: Db, run: RunState) -> void:
	_db = db
	_run = run
	_build()
	_refresh()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var back := SymTheme.backdrop("res://assets/ai/bg_cueva_quitinosa.png", 0.34)
	add_child(back)
	# Esporas también aquí: la cámara es un sitio vivo, no un menú sobre una foto.
	Vfx.ambient_spores(back, Vector2(1920.0, 1080.0), 2)

	# Márgenes: sin esto la rejilla se pega a los bordes y el título se corta.
	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 44)
	pad.add_theme_constant_override("margin_right", 44)
	pad.add_theme_constant_override("margin_top", 30)
	pad.add_theme_constant_override("margin_bottom", 30)
	add_child(pad)
	var main := HBoxContainer.new()
	main.add_theme_constant_override("separation", 28)
	pad.add_child(main)

	# Izquierda: el mazo en rejilla.
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	main.add_child(left)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	left.add_child(head)
	head.add_child(SymTheme.title_label("CÁMARA DE AMALGAMA", 34,
		SymTheme.FLESH_VIOLET.lightened(0.34)))
	_plasma_label = SymTheme.title_label("", 22, SymTheme.ENERGY_YELLOW)
	_plasma_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	head.add_child(_plasma_label)
	var rule_top := ColorRect.new()
	rule_top.color = SymTheme.FLESH_VIOLET
	rule_top.custom_minimum_size = Vector2(0.0, 2.0)
	left.add_child(rule_top)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_grid = GridContainer.new()
	# Cinco columnas: con cuatro sobraban 400 px de vacío a la derecha del mazo.
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_grid)

	# Derecha: quién manda, qué bloquea, y el botón. Va dentro de un panel para
	# que se lea como el instrumental de la cámara y no como texto flotando.
	var right_panel := PanelContainer.new()
	right_panel.add_theme_stylebox_override("panel",
		SymTheme.panel_style(Color(SymTheme.SURFACE.r, SymTheme.SURFACE.g,
			SymTheme.SURFACE.b, 0.92), SymTheme.CHITIN_AMBER, 2, 8))
	right_panel.custom_minimum_size = Vector2(360, 0)
	right_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	main.add_child(right_panel)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right_panel.add_child(right)

	right.add_child(SymTheme.title_label("EL ORDEN IMPORTA", 21, SymTheme.TEXT_LIGHT))
	var rule := SymTheme.body_label(
		"El primero que elijas MANDA: su identidad es la que sobrevive. Invertirlos da otra carta.",
		14, SymTheme.TEXT_LIGHT.darkened(0.3))
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(rule)

	_slot_p = _slot_label(right, "I · PRINCIPAL", SymTheme.ENERGY_YELLOW)
	_slot_s = _slot_label(right, "II · ABSORBIDA", SymTheme.FLESH_VIOLET.lightened(0.35))

	_swap_btn = Button.new()
	_swap_btn.text = "INVERTIR"
	_swap_btn.disabled = true
	_swap_btn.pressed.connect(_on_swap)
	right.add_child(_swap_btn)

	_status = SymTheme.body_label("Elige dos cartas del mazo.", 15)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)

	_fuse_btn = Button.new()
	_fuse_btn.text = "AMALGAMAR"
	_fuse_btn.disabled = true
	_fuse_btn.pressed.connect(_on_amalgamate)
	right.add_child(_fuse_btn)

	var leave := Button.new()
	leave.text = "Volver"
	leave.pressed.connect(func(): fusion_done.emit())
	right.add_child(leave)

	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.z_index = 150
	add_child(_fx)

	# Mismo libro que en combate, misma esquina: el grimorio es uno solo.
	_grimoire = GrimoireView.new().setup(_run)
	_grimoire.position = Vector2(24.0, 1080.0 - GrimoireView.TAB.y - 14.0)
	add_child(_grimoire)


## Una ranura del tenedor: el rótulo del papel y, debajo, qué carta lo ocupa.
func _slot_label(parent: Control, role: String, color: Color) -> Label:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	var head := SymTheme.title_label(role, 16, color)
	box.add_child(head)
	var value := SymTheme.body_label("—", 15, SymTheme.TEXT_LIGHT.darkened(0.2))
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(value)
	return value


func _refresh() -> void:
	_principal = null
	_secundaria = null
	_plasma_label.text = "Plasma: %d" % _run.plasma
	for c in _grid.get_children():
		c.queue_free()
	for ci in _run.deck:
		var cv := CardView.new().setup(_db, ci)
		cv.card_clicked.connect(_on_card_clicked)
		_grid.add_child(cv)
	_update_state()


# --- Selección ----------------------------------------------------------------

func _on_card_clicked(cv: CardView) -> void:
	if _busy:
		return
	if cv == _principal:
		_principal = _secundaria
		_secundaria = null
	elif cv == _secundaria:
		_secundaria = null
	elif _principal == null:
		_principal = cv
	elif _secundaria == null:
		_secundaria = cv
	else:
		# Con las dos ocupadas, la nueva empuja: la principal cede su sitio.
		_principal = _secundaria
		_secundaria = cv
	Sfx.play("ui_click")
	_update_state()


func _on_swap() -> void:
	var tmp := _principal
	_principal = _secundaria
	_secundaria = tmp
	Sfx.play("ui_click")
	_update_state()


## Repinta marcas, rótulos y el motivo del bloqueo. Aquí es donde la pantalla se
## gana lo de "muy explicativa": nunca hay un botón gris sin explicación al lado.
func _update_state() -> void:
	for c in _grid.get_children():
		var cv := c as CardView
		if cv == null:
			continue
		var role := ""
		if cv == _principal:
			role = "I"
		elif cv == _secundaria:
			role = "II"
		_mark(cv, role)

	_slot_p.text = _principal.card.display_name(_db) if _principal != null else "—"
	_slot_s.text = _secundaria.card.display_name(_db) if _secundaria != null else "—"
	_swap_btn.disabled = _principal == null or _secundaria == null
	_fuse_btn.disabled = true

	if _principal == null or _secundaria == null:
		_status.text = "Elige dos cartas del mazo." if _run.plasma > 0 else REASON_TEXT["sin_plasma"]
		return
	var chk := _run.can_amalgamate(_principal.card.uid, _secundaria.card.uid)
	if not chk["ok"]:
		_status.text = REASON_TEXT.get(chk["reason"], chk["reason"])
		return
	var pv: Dictionary = chk["preview"]
	var modes: Array = pv["modes"]
	if modes.size() == 1:
		_status.text = "%s absorbe a %s: ASCENSO limpio a rango %d." % [
			_principal.card.display_name(_db), _secundaria.card.display_name(_db),
			int(pv["tier"])]
	else:
		_status.text = "%s es de rango inferior: no puede contener lo que absorbe. Se abrirá el TENEDOR — aberración o vestigio." % \
			_principal.card.display_name(_db)
	_fuse_btn.disabled = false


## Numeral sobre la carta. El tinte del marco solo dice "elegida"; el papel —quién
## manda— necesita decirse con un número.
func _mark(cv: CardView, role: String) -> void:
	cv.set_selected(role != "")
	var old := cv.get_node_or_null("RoleBadge")
	if old != null:
		# Sale del árbol YA: si solo se encolara, dos repintados en el mismo frame
		# dejarían dos numerales (Godot renombra el segundo a RoleBadge2).
		cv.remove_child(old)
		old.queue_free()
	if role == "":
		return
	var color := SymTheme.ENERGY_YELLOW if role == "I" else SymTheme.FLESH_VIOLET.lightened(0.35)
	var badge := Panel.new()
	badge.name = "RoleBadge"
	badge.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.BG_DEEP, color, 3, int(BADGE / 2.0)))
	badge.size = Vector2.ONE * BADGE
	badge.position = Vector2(CardView.CARD_SIZE.x - BADGE - 12.0, 12.0)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.z_index = 4
	var l := SymTheme.title_label(role, 18, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(l)
	cv.add_child(badge)


# --- El tenedor ---------------------------------------------------------------

func _on_amalgamate() -> void:
	if _busy or _principal == null or _secundaria == null:
		return
	var chk := _run.can_amalgamate(_principal.card.uid, _secundaria.card.uid)
	if not chk["ok"]:
		_status.text = REASON_TEXT.get(chk["reason"], chk["reason"])
		return
	var a: CardInstance = _principal.card
	var b: CardInstance = _secundaria.card
	var modes: Array = (chk["preview"] as Dictionary)["modes"]
	var known := _run.grimoire_count(a.template_id, b.template_id)
	var paths: Array = []
	var offered: Array = []
	for mode in modes:
		var born := Amalgam.make(a, b, _db, 0, mode)
		if born == null:
			continue
		var p := mode_path(_db, String(mode), born)
		# Lo ya forjado se avisa ANTES de gastar el plasma.
		if known > 0:
			p["warn"] = ("YA FORJADO ×%d  ·  " % known) + String(p.get("warn", ""))
		paths.append(p)
		offered.append(mode)
	if known > 0 and _grimoire != null:
		_grimoire.warn_known(known)
	if offered.is_empty():
		_status.text = REASON_TEXT["modo_no_ofrecido"]
		return
	_busy = true
	_fork = ForkPanel.new().setup(_db, "AMALGAMA",
		"%s manda · %s se disuelve dentro. Cuesta 1 de plasma." % [
			a.display_name(_db), b.display_name(_db)],
		paths, "NO TOCAR NADA")
	_fork.chosen.connect(_on_mode_chosen.bind(offered, a.uid, b.uid))
	_fork.cancelled.connect(_on_fork_cancelled)
	add_child(_fork)


## Cómo se cuenta un brazo del tenedor. Estático porque el harness de capturas
## también lo necesita: si el panel se pinta con otros textos que el juego, la
## captura no verifica nada.
static func mode_path(db: Db, mode: String, born: CardInstance) -> Dictionary:
	# Las reglas y la maldición ya van escritas EN la carta. Debajo solo lo que la
	# carta no puede decir: el rango con el que nace.
	var note := "Nace en rango %d." % Amalgam.tier_of(born, db)
	var warn := ""
	if not born.curses.is_empty():
		# El texto de cada maldición ya va en la carta; lo que la carta NO puede
		# decir es que muerde por existir. Eso es lo que se añade aquí.
		warn = "▲ MALDICIÓN DE MAZO — pesa mientras la carta esté en tu mazo, la juegues o no."
	return {
		"title": MODE_TITLE.get(mode, mode),
		"flavour": MODE_FLAVOUR.get(mode, ""),
		"card": born,
		"note": note,
		"warn": warn,
		"color": MODE_COLOR.get(mode, SymTheme.ENERGY_YELLOW),
	}


func _on_mode_chosen(index: int, offered: Array, uid_a: int, uid_b: int) -> void:
	_close_fork()
	# Los templates de los padres se leen ANTES: `amalgamate` los saca del mazo.
	var ta := _card_template(uid_a)
	var tb := _card_template(uid_b)
	var r := _run.amalgamate(uid_a, uid_b, String(offered[index]))
	if not r["ok"]:
		_status.text = REASON_TEXT.get(r["reason"], r["reason"])
		_busy = false
		return
	var born := r["card"] as CardInstance
	if _grimoire != null:
		_grimoire.announce(born.display_name(_db), _run.grimoire_count(ta, tb))
	await _birth(born)
	_busy = false
	_refresh()


func _card_template(uid: int) -> String:
	var ci := _run.find_card(uid)
	return ci.template_id if ci != null else ""


## El nacimiento: la carta sube del centro de la cámara mientras revienta el
## hito. Sin esto, amalgamar sería rellenar un formulario y ver otra rejilla.
func _birth(born: CardInstance) -> void:
	var center := get_viewport_rect().size / 2.0
	Vfx.milestone(_fx, center, MODE_COLOR.get(
		Amalgam.MODE_ABERRACION if not born.curses.is_empty() else Amalgam.MODE_ASCENSO,
		SymTheme.ENERGY_YELLOW))
	Sfx.play("milestone")
	var cv := CardView.new().setup(_db, born)
	cv.selectable = false
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.pivot_offset = CardView.CARD_SIZE / 2.0
	cv.position = center - CardView.CARD_SIZE / 2.0 + Vector2(0.0, 60.0)
	cv.scale = Vector2.ONE * 0.4
	cv.modulate.a = 0.0
	_fx.add_child(cv)
	var tw := TweenKit.scale_tween(cv)
	tw.set_parallel(true)
	tw.tween_property(cv, "position:y", center.y - CardView.CARD_SIZE.y / 2.0, 0.4)
	tw.tween_property(cv, "scale", Vector2.ONE * 1.15, 0.4)
	tw.tween_property(cv, "modulate:a", 1.0, 0.25)
	tw.chain().tween_interval(0.85)
	tw.chain().set_parallel(true)
	tw.tween_property(cv, "modulate:a", 0.0, 0.3)
	tw.tween_property(cv, "scale", Vector2.ONE * 0.9, 0.3)
	tw.chain().tween_callback(cv.queue_free)
	await TweenKit.wait(self, 1.6)


func _on_fork_cancelled() -> void:
	_close_fork()
	_busy = false


func _close_fork() -> void:
	if _fork != null and is_instance_valid(_fork):
		_fork.queue_free()
	_fork = null
