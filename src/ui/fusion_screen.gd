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
	"familias_incompatibles": "Ese par de familias está cerrado por balanceo.",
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
## LA MESA (izquierda) y EL MAZO (derecha). La mesa es fija; el mazo se lleva
## todo lo que sobra, que es lo que deja ver las cartas a tamaño real.
const MESA_W := 560.0
## Cuánto se ve la carta que va a nacer, en el hueco bajo la mesa.
const SALIDA_ZOOM := 0.92
const SLOT_W := 258.0
const GRID_COLS := 4

var _db: Db
var _run: RunState
var _principal: CardView = null      # el primero que eliges: manda
var _secundaria: CardView = null     # el segundo: se disuelve dentro
var _grid: GridContainer
var _status: Label
var _slot_p: Control        # la ranura I, con la carta puesta dentro
var _slot_s: Control        # la ranura II
var _swap_btn: Button
var _fuse_btn: Button
var _plasma_label: Label
var _fx: Control                     # capa de nacimiento, por encima de todo
var _salida: Control                 # la carta que saldría, pintada antes de pagar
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

	# IZQUIERDA: LA MESA. Las dos ranuras de verdad —con la carta puesta dentro,
	# no su nombre en una lista— y los mandos. Rediseño 28 jul: antes el mazo
	# ocupaba la izquierda y esto era una columna de texto a la derecha; se leía
	# como un formulario y no como una mesa de operaciones.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(MESA_W, 0.0)
	left.add_theme_constant_override("separation", 10)
	main.add_child(left)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	left.add_child(head)
	head.add_child(SymTheme.title_label("CÁMARA", 34,
		SymTheme.FLESH_VIOLET.lightened(0.34)))
	_plasma_label = SymTheme.title_label("", 22, SymTheme.ENERGY_YELLOW)
	_plasma_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	head.add_child(_plasma_label)

	var rule := SymTheme.body_label(
		"El primero MANDA. Invertirlos da otra carta.", 15,
		SymTheme.TEXT_LIGHT.darkened(0.3))
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(rule)

	# Las dos ranuras, en fila y del tamaño de una carta: lo que va a entrar en la
	# cámara se ve, no se lee.
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 14)
	left.add_child(slots)
	_slot_p = _build_slot(slots, "I · PRINCIPAL", SymTheme.ENERGY_YELLOW)
	_slot_s = _build_slot(slots, "II · ABSORBIDA", SymTheme.FLESH_VIOLET.lightened(0.35))

	_swap_btn = Button.new()
	_swap_btn.text = "INVERTIR"
	_swap_btn.disabled = true
	_swap_btn.custom_minimum_size = Vector2(0.0, 44.0)
	_swap_btn.pressed.connect(_on_swap)
	left.add_child(_swap_btn)

	_status = SymTheme.body_label("Elige dos cartas del mazo.", 15)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(MESA_W, 44.0)
	left.add_child(_status)

	# LO QUE SALE. Debajo de la mesa había medio metro de cueva vacía y la
	# decisión se tomaba a ciegas: se elegían dos cartas y se pagaba el plasma sin
	# ver el resultado. Ahora la carta que va a nacer se pinta AQUÍ, a tamaño
	# real, y se actualiza al cambiar cualquiera de las dos ranuras o el orden.
	var salida_head := SymTheme.title_label("LO QUE SALE", 18, SymTheme.ENERGY_YELLOW)
	salida_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	salida_head.custom_minimum_size = Vector2(MESA_W, 0.0)
	left.add_child(salida_head)
	_salida = Control.new()
	_salida.custom_minimum_size = Vector2(MESA_W, CardView.CARD_SIZE.y * SALIDA_ZOOM)
	_salida.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_salida)

	_fuse_btn = Button.new()
	_fuse_btn.text = "AMALGAMAR"
	_fuse_btn.disabled = true
	_fuse_btn.custom_minimum_size = Vector2(0.0, 52.0)
	_fuse_btn.pressed.connect(_on_amalgamate)
	left.add_child(_fuse_btn)

	var leave := Button.new()
	leave.text = "Volver"
	leave.pressed.connect(func(): fusion_done.emit())
	left.add_child(leave)

	# DERECHA: EL MAZO ENTERO, grande y ordenado por coste. Se lleva todo el ancho
	# que sobra, que es lo que permite que las cartas se vean a tamaño real.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	main.add_child(right)
	right.add_child(SymTheme.title_label("TU MAZO", 22, SymTheme.CHITIN_AMBER))
	var rule_top := ColorRect.new()
	rule_top.color = SymTheme.FLESH_VIOLET
	rule_top.custom_minimum_size = Vector2(0.0, 2.0)
	right.add_child(rule_top)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = GRID_COLS
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_grid)

	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.z_index = 150
	add_child(_fx)

	# Mismo libro que en combate, misma esquina: el grimorio es uno solo.
	_grimoire = GrimoireView.new().setup(_run, _db)
	_grimoire.position = Vector2(24.0, 1080.0 - GrimoireView.TAB.y - 14.0)
	add_child(_grimoire)


## Una RANURA de la mesa: el rótulo del papel y, debajo, un hueco del tamaño de
## una carta donde se pone la carta elegida. Vacía es un marco punteado con su
## numeral: se ve que falta algo y qué papel tiene.
func _build_slot(parent: Control, role: String, color: Color) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	parent.add_child(box)
	var head := SymTheme.title_label(role, 16, color)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.custom_minimum_size = Vector2(SLOT_W, 0.0)
	box.add_child(head)
	var hueco := Panel.new()
	hueco.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.7),
		Color(color.r, color.g, color.b, 0.55), 2, 10))
	hueco.custom_minimum_size = Vector2(SLOT_W, SLOT_W * CardView.CARD_SIZE.y
		/ CardView.CARD_SIZE.x)
	box.add_child(hueco)
	return hueco


## Pinta (o vacía) una ranura. La carta se dibuja DENTRO, a escala, con su marco
## y su arte: es la única manera de ver de verdad qué estás metiendo en la cámara.
func _fill_slot(hueco: Control, cv: CardView) -> void:
	for c in hueco.get_children():
		c.queue_free()
	if cv == null:
		return
	var mini := CardView.new().setup(_db, cv.card)
	mini.selectable = false
	mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k := SLOT_W / CardView.CARD_SIZE.x
	mini.scale = Vector2(k, k)
	mini.position = Vector2.ZERO
	hueco.add_child(mini)


func _refresh() -> void:
	_principal = null
	_secundaria = null
	_plasma_label.text = "Plasma: %d" % _run.plasma
	for c in _grid.get_children():
		c.queue_free()
	# ORDENADO por coste y luego por nombre: un mazo en el orden en que se metió
	# es un montón, no una mano de cartas.
	var mazo: Array = _run.deck.duplicate()
	mazo.sort_custom(func(a, b) -> bool:
		var ca: int = a.effective_cost(_db)
		var cb: int = b.effective_cost(_db)
		if ca != cb:
			return ca < cb
		return a.display_name(_db) < b.display_name(_db))
	for ci in mazo:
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

	_fill_slot(_slot_p, _principal)
	_fill_slot(_slot_s, _secundaria)
	_swap_btn.disabled = _principal == null or _secundaria == null
	_fuse_btn.disabled = true

	if _principal == null or _secundaria == null:
		_pintar_salida(null)
		_status.text = "Elige dos cartas del mazo." if _run.plasma > 0 else REASON_TEXT["sin_plasma"]
		return
	var chk := _run.can_amalgamate(_principal.card.uid, _secundaria.card.uid)
	if not chk["ok"]:
		_pintar_salida(null)
		_status.text = REASON_TEXT.get(chk["reason"], chk["reason"])
		return
	var pv: Dictionary = chk["preview"]
	_pintar_salida(Amalgam.make(_principal.card, _secundaria.card, _db, -1))
	_status.text = "%s absorbe a %s y sube a rango %d." % [
		_principal.card.display_name(_db), _secundaria.card.display_name(_db),
		int(pv["tier"])]
	var veces := _run.grimoire_count(_principal.card.template_id, _secundaria.card.template_id)
	if veces > 0:
		_status.text += "  Ya la has forjado %d ×." % veces
	_fuse_btn.disabled = false


## Pinta (o borra) la carta que saldría. Con `null` deja el hueco marcado pero
## vacío: se ve que ahí va a aparecer algo, que es media explicación de la
## pantalla. Sin esto se elegían dos cartas y se pagaba el plasma A CIEGAS.
func _pintar_salida(born: CardInstance) -> void:
	for c in _salida.get_children():
		c.queue_free()
	if born == null:
		return
	var lupa := Control.new()
	lupa.size = CardView.CARD_SIZE
	lupa.scale = Vector2.ONE * SALIDA_ZOOM
	lupa.position = Vector2((MESA_W - CardView.CARD_SIZE.x * SALIDA_ZOOM) * 0.5, 0.0)
	lupa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cv := CardView.new().setup(_db, born)
	cv.selectable = false
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lupa.add_child(cv)
	_salida.add_child(lupa)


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


# --- Amalgamar ----------------------------------------------------------------

## UNA SOLA SALIDA. Antes esto abría un tenedor de tres brazos donde dos eran
## castigos —una carta peor y una carta maldita—; ahora A+B da C y se funde de
## una. Lo que había que decidir ya está decidido arriba: qué dos cartas, y en
## qué orden.
func _on_amalgamate() -> void:
	if _busy or _principal == null or _secundaria == null:
		return
	var chk := _run.can_amalgamate(_principal.card.uid, _secundaria.card.uid)
	if not chk["ok"]:
		_status.text = REASON_TEXT.get(chk["reason"], chk["reason"])
		return
	var a: CardInstance = _principal.card
	var b: CardInstance = _secundaria.card
	var known := _run.grimoire_count(a.template_id, b.template_id)
	if known > 0 and _grimoire != null:
		_grimoire.warn_known(known)
	_busy = true
	_fundir(a.uid, b.uid)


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


func _fundir(uid_a: int, uid_b: int) -> void:
	# Los templates de los padres se leen ANTES: `amalgamate` los saca del mazo.
	var ta := _card_template(uid_a)
	var tb := _card_template(uid_b)
	var r := _run.amalgamate(uid_a, uid_b, Amalgam.MODE_ASCENSO)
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
	Vfx.milestone(_fx, center, SymTheme.ENERGY_YELLOW)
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
