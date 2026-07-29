class_name DraftScreen
extends Control
## EL BOTÍN — lo que queda del bicho después de matarlo.
##
## Rediseño del 28 jul (2ª vuelta). Antes eran tres columnas de texto: título,
## párrafo de ambientación y filas con un iconito. Se leía como un formulario, y
## esta es una pantalla en la que se pasa mucho rato. Ahora se ve **la cosa**:
##
##   SELLOS    dos medallones con su arte a tamaño grande
##   CARTAS    las tres cartas DE VERDAD, con su marco, su arte y su texto
##   PLASMA    el sigilo del ADN, solo, en su altar
##
## Cero párrafos: lo que hace cada cosa se lee en la propia carta o bajo el
## medallón, en una línea. El texto largo era relleno.
##
## La regla de siempre no cambia: **una vía, y solo una**. Elegir es cerrar las
## otras dos, y las no elegidas se caen de la mesa.

signal reward_taken
signal fusion_requested

## Composición sobre 1920×1080. Las cartas mandan (son lo más grande y van al
## centro); los sellos y el plasma se apoyan a los lados a la misma altura.
const CARD_SCALE := 1.06
const CARD_GAP := 40.0
const CARDS_Y := 300.0
const SIDE_W := 320.0
## Cuánto se separan del borde las dos columnas laterales. Las cartas mandan en
## el centro, así que los lados se apartan hasta que nada se roza.
const SIDE_MARGIN := 96.0
## Donde se tumba EL TENDERO: el suelo, bajo las columnas del botín.
## Tumbado en el SUELO, abajo del todo: a media altura tapaba el precio de la
## carta central, y el precio es de lo primero que hay que poder leer.
const TENDERO_RECT := Rect2(600.0, 790.0, 500.0, 268.0)
const SEAL_ART := 132.0
const PLASMA_ART := 168.0
## Adónde vuela lo que compras: abajo al centro, que es donde vive la mano.
const MAZO_POS := Vector2(960.0, 1010.0)

const ROUTE_COLOR := {
	RunState.ROUTE_STATS: SymTheme.PUDRE_GREEN,
	RunState.ROUTE_CARDS: SymTheme.ENERGY_YELLOW,
	RunState.ROUTE_AMALGAM: SymTheme.FLESH_VIOLET,
}
## Un rótulo por vía, de una palabra. Los títulos largos y sus párrafos se
## quitaron a petición: en esta pantalla hay que ver, no leer.
const ROUTE_LABEL := {
	RunState.ROUTE_STATS: "SELLOS",
	RunState.ROUTE_CARDS: "CARTAS",
	RunState.ROUTE_AMALGAM: "AMALGAMA",
}

var _db: Db
var _run: RunState
var _routes: Dictionary = {}     # vía -> Control de la columna
var _fx: Control
var _picker: Control = null      # a qué carta se le pega el sello
var _busy: bool = false
## Lo cobrado y lo pagado en el combate que acabas de ganar.
var _recibo: Dictionary = {}
var _tendero: Shopkeeper = null
var _recibo_fila: HBoxContainer = null


func setup(db: Db, run: RunState, recibo: Dictionary = {}) -> void:
	_db = db
	_run = run
	_recibo = recibo
	_build()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var back := SymTheme.backdrop("res://assets/ai/bg_nido.png", 0.34)
	add_child(back)
	Vfx.ambient_spores(back, Vector2(1920.0, 1080.0), 24)

	_montar_mesa()
	_recibo_fila = _build_recibo()
	_build_salida()
	_build_tendero()

	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.z_index = 150
	add_child(_fx)
	_play_entrance()


## LA MESA, montada desde cero cada vez. Comprar ya no cierra la tienda: lo
## comprado desaparece del mostrador y el resto sigue a la venta mientras te
## queden dedos, así que la mesa tiene que poder volver a pintarse.
func _montar_mesa() -> void:
	for key in _routes:
		var col: Control = _routes[key]
		if is_instance_valid(col):
			col.queue_free()
	_routes.clear()
	var routes := _run.reward_routes()
	_routes[RunState.ROUTE_CARDS] = _build_cards(routes.get(RunState.ROUTE_CARDS, []))
	_routes[RunState.ROUTE_STATS] = _build_seals(routes.get(RunState.ROUTE_STATS, []))
	_routes[RunState.ROUTE_AMALGAM] = _build_plasma(routes.get(RunState.ROUTE_AMALGAM, []))


## EL BOTÓN DE SALIR. Antes no hacía falta —coger una cosa te echaba— pero ahora
## la tienda se queda abierta, así que hay que poder decir "ya está".
func _build_salida() -> void:
	var b := SymTheme.menu_button("ADELANTE", 300.0)
	b.position = Vector2(1920.0 - SIDE_MARGIN - 300.0, 60.0)
	b.pressed.connect(_on_salir)
	add_child(b)


func _on_salir() -> void:
	if _busy:
		return
	_busy = true
	# Lo que no te has llevado se queda en el suelo: la ronda se cierra aquí.
	_run.pending_routes = {}
	reward_taken.emit()


## Vuelve a pintar los dedos que te quedan: si el contador no baja al comprar, la
## compra no se siente.
func _refrescar_recibo() -> void:
	if _recibo_fila != null and is_instance_valid(_recibo_fila):
		_recibo_fila.queue_free()
	_recibo_fila = _build_recibo()


## EL RECIBO. Cuánto has cobrado, por qué, y cuánto se ha ido en alquilar tu
## propio mazo. Va arriba y en grande porque es la mecánica que decide la ronda:
## un cobro que no se ve no enseña a jugar mejor.
func _build_recibo() -> HBoxContainer:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 26)
	fila.position = Vector2(SIDE_MARGIN, 74.0)
	fila.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fila)

	var bolsa := SymTheme.title_label("%d DEDOS" % _run.dedos, 34, SymTheme.ENERGY_YELLOW)
	bolsa.add_theme_constant_override("outline_size", 7)
	bolsa.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	fila.add_child(bolsa)

	var botin: Dictionary = _recibo.get("botin", {})
	if not botin.is_empty():
		var texto := "+%d" % int(botin["total"])
		if bool(botin.get("sin_dano", false)):
			texto += "   SIN UN RASGUÑO ×%.1f" % float(botin["mult"])
			if int(botin.get("racha", 0)) > 1:
				texto += "   racha %d" % int(botin["racha"])
		var ganado := SymTheme.title_label(texto, 22,
			SymTheme.PUDRE_GREEN if bool(botin.get("sin_dano", false))
				else SymTheme.TEXT_LIGHT)
		ganado.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fila.add_child(ganado)

	var alq: Dictionary = _recibo.get("alquiler", {})
	if not alq.is_empty():
		var t := "ALQUILER DEL MAZO −%d" % int(alq["debido"])
		var color := SymTheme.TEXT_LIGHT.darkened(0.2)
		if int(alq.get("impagado", 0)) > 0:
			t += "   IMPAGADO %d · DEUDA %d" % [int(alq["impagado"]), int(alq["deuda"])]
			color = SymTheme.DMG_RED
		var pago := SymTheme.title_label(t, 22, color)
		pago.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fila.add_child(pago)
	return fila


## EL PRECIO, en grande. Es lo primero que hay que poder leer de cada cosa: sin
## esto el botín parecía gratis y la economía entera era invisible. Verde si te
## llega, rojo si no. `dedos < 0` = no se paga con dedos (la amalgama).
func _precio_label(padre: Control, dedos: int, centro: Vector2) -> void:
	var texto := "CIERRA LA TIENDA" if dedos < 0 else "%d DEDOS" % dedos
	var color := SymTheme.CHITIN_AMBER
	if dedos >= 0:
		color = SymTheme.ENERGY_YELLOW if _run.dedos >= dedos else SymTheme.DMG_RED
	var l := SymTheme.title_label(texto, 30 if dedos >= 0 else 20, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	l.size = Vector2(320.0, 40.0)
	l.position = centro - Vector2(160.0, 0.0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	padre.add_child(l)


## EL TENDERO, tumbado en el suelo del botín. Pequeño y al fondo: está ahí
## mirándote comprar, no ocupando la pantalla.
func _build_tendero() -> void:
	_tendero = Shopkeeper.new().setup(_db, _run, TENDERO_RECT)
	add_child(_tendero)




## El rótulo de una vía: una palabra, con su color y un filete debajo. Nada más.
func _label(route: String, center: Vector2) -> Control:
	var color: Color = ROUTE_COLOR[route]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := SymTheme.title_label(ROUTE_LABEL[route], 24, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 7)
	l.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	l.custom_minimum_size = Vector2(SIDE_W, 32.0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(l)
	var rule := ColorRect.new()
	rule.color = Color(color.r, color.g, color.b, 0.55)
	rule.custom_minimum_size = Vector2(SIDE_W * 0.55, 2.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)
	box.position = center
	add_child(box)
	return box


# --- Las tres cartas, de verdad -----------------------------------------------

## Las cartas se dibujan con su propio marco (CardView), grandes y en fila. Es lo
## que vas a llevar en el mazo: verlo como una fila de iconos era mentir sobre
## qué estás eligiendo.
func _build_cards(opts: Array) -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var w := CardView.CARD_SIZE.x * CARD_SCALE
	var total := w * float(opts.size()) + CARD_GAP * float(maxi(opts.size() - 1, 0))
	var left := (1920.0 - total) * 0.5
	for i in opts.size():
		var opt: Dictionary = opts[i]
		var ci := CardInstance.create(String(opt.get("id", "")), -100 - i)
		if bool(opt.get("upgraded", false)):
			ci.upgraded = true
		var cv := CardView.new().setup(_db, ci)
		cv.scale = Vector2.ONE * CARD_SCALE
		cv.position = Vector2(left + float(i) * (w + CARD_GAP), CARDS_Y)
		cv.pivot_offset = CardView.CARD_SIZE * 0.5
		cv.card_clicked.connect(func(_v: CardView) -> void:
			_on_option(RunState.ROUTE_CARDS, i, opt))
		holder.add_child(cv)
		_precio_label(holder, _run.precio_carta(_db.card(String(opt.get("id", ""))).tier),
			cv.position + Vector2(w * 0.5, CardView.CARD_SIZE.y * CARD_SCALE + 10.0))
	_label(RunState.ROUTE_CARDS,
		Vector2((1920.0 - SIDE_W) * 0.5, CARDS_Y - 74.0))
	return holder


# --- Los dos sellos ------------------------------------------------------------

## Un sello es un medallón: su arte a tamaño grande, el nombre debajo y su regla
## en una línea. Se pega a una carta, así que al pulsarlo se abre el mazo.
func _build_seals(opts: Array) -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var x := SIDE_MARGIN
	var y := CARDS_Y
	for i in opts.size():
		var opt: Dictionary = opts[i]
		var tile := _medallion(String(opt.get("id", "")),
			Seals.name_of(String(opt.get("id", ""))),
			Seals.text_of(String(opt.get("id", ""))),
			SymTheme.seal_color(String(opt.get("id", ""))), SEAL_ART)
		# 296 y no 250: con la etiqueta de precio debajo, a 250 el importe del primer
		# sello se metía encima del segundo medallón.
		tile.position = Vector2(x, y + float(i) * 296.0)
		tile.pressed.connect(_on_option.bind(RunState.ROUTE_STATS, i, opt))
		holder.add_child(tile)
		_precio_label(holder, _run.precio_sello(),
			tile.position + Vector2(SIDE_W * 0.5, tile.custom_minimum_size.y + 6.0))
	_label(RunState.ROUTE_STATS, Vector2(x, y - 74.0))
	return holder


# --- El plasma -----------------------------------------------------------------

func _build_plasma(opts: Array) -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	if opts.is_empty():
		return holder
	var tile := _medallion("", "Plasma",
		"Abre la cámara: dos cartas entran, sale una.",
		SymTheme.FLESH_VIOLET.lightened(0.25), PLASMA_ART)
	tile.position = Vector2(1920.0 - SIDE_MARGIN - SIDE_W, CARDS_Y + 60.0)
	tile.pressed.connect(_on_option.bind(RunState.ROUTE_AMALGAM, 0, opts[0]))
	holder.add_child(tile)
	# La amalgama NO cuesta dedos: cuesta la tienda. Ese es su precio.
	_precio_label(holder, -1, tile.position
		+ Vector2(SIDE_W * 0.5, tile.custom_minimum_size.y + 6.0))
	_label(RunState.ROUTE_AMALGAM, Vector2(1920.0 - SIDE_MARGIN - SIDE_W, CARDS_Y - 74.0))
	return holder


## Ficha grande y clicable: arte arriba, nombre, y una línea de regla. La usan
## los sellos y el plasma — las dos cosas que no son cartas.
func _medallion(seal_id: String, title: String, text: String, color: Color,
		art: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(SIDE_W, art + 96.0)
	b.size = b.custom_minimum_size
	b.pivot_offset = b.size * 0.5
	b.add_theme_stylebox_override("normal", SymTheme.panel_style(
		Color(SymTheme.SURFACE.r, SymTheme.SURFACE.g, SymTheme.SURFACE.b, 0.82),
		Color(color.r, color.g, color.b, 0.5), 2, 12))
	b.add_theme_stylebox_override("hover", SymTheme.panel_style(
		SymTheme.SURFACE.lightened(0.08), color, 3, 12))
	b.add_theme_stylebox_override("pressed", SymTheme.panel_style(
		SymTheme.BG_DEEP, color, 3, 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.mouse_entered.connect(func() -> void: _pop(b, 1.04))
	b.mouse_exited.connect(func() -> void: _pop(b, 1.0))

	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)

	# El arte del sello si existe; si no, su sigilo prestado en aditivo. Para el
	# plasma, el signo del ADN — que es lo que es una amalgama.
	var icon: Control
	if seal_id != "" and SymTheme.seal_is_art(seal_id):
		var tr := TextureRect.new()
		tr.texture = SymTheme.seal_icon(seal_id)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(SIDE_W - 24.0, art)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon = tr
	elif seal_id != "":
		icon = SymTheme.glow_icon(SymTheme.seal_icon(seal_id), art, color)
	else:
		icon = SymTheme.glow_icon(SymTheme.family_icon("ninguna"), art, color)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(icon)

	var name_l := SymTheme.title_label(title, 22, SymTheme.TEXT_LIGHT)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_l)
	var text_l := SymTheme.body_label(text, 14, SymTheme.TEXT_LIGHT.darkened(0.22))
	text_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.custom_minimum_size = Vector2(SIDE_W - 26.0, 0.0)
	text_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(text_l)
	return b


func _pop(node: Control, to: float) -> void:
	if _busy:
		return
	var tw := TweenKit.scale_tween(node)
	tw.tween_property(node, "scale", Vector2.ONE * to, 0.13)


# --- Interacción --------------------------------------------------------------

func _on_option(route: String, idx: int, opt: Dictionary) -> void:
	if _busy:
		return
	# SE PAGA. El botín dejó de ser un regalo: cada cosa tiene su precio en dedos
	# y si no te llega, el tendero está ahí abajo para fiarte — con su factura.
	var precio := _precio_de(route, opt)
	if precio > 0 and _run.dedos < precio:
		Sfx.play("sin_dedos")
		return
	# Un sello no existe suelto: hay que decir a qué carta se pega.
	if String(opt.get("type", "")) == "seal":
		_open_seal_picker(route, idx, String(opt["id"]), precio)
		return
	_commit(route, idx, -1, precio)


## Cuánto cuesta cada cosa del botín. La amalgama no cuesta dedos: cuesta cerrar
## la tienda, y eso se cobra aparte.
func _precio_de(route: String, opt: Dictionary) -> int:
	match route:
		RunState.ROUTE_CARDS:
			return _run.precio_carta(_db.card(String(opt.get("id", ""))).tier)
		RunState.ROUTE_STATS:
			return _run.precio_sello()
	return 0


## El precio se pasa YA CALCULADO: `take_reward` vacía las rutas al cobrar, así
## que preguntarle después cuánto valía lo elegido devolvía cero.
func _commit(route: String, idx: int, target_uid: int, precio: int = 0) -> void:
	# La carta se lee ANTES de cobrarla: `take_reward` la saca del mostrador.
	var comprada := ""
	var opts: Array = _run.reward_routes().get(route, [])
	if idx >= 0 and idx < opts.size():
		comprada = String((opts[idx] as Dictionary).get("id", ""))
	var upgraded := idx >= 0 and idx < opts.size() 		and bool((opts[idx] as Dictionary).get("upgraded", false))
	var r := _run.take_reward(route, idx, target_uid)
	if not r["ok"]:
		# Con deuda encima o con la tienda cerrada por haber amalgamado, la compra
		# se rechaza. Antes fallaba en SILENCIO: pulsabas y no pasaba nada.
		Sfx.play("card_reject")
		_busy = false
		return
	if precio > 0:
		_run.dedos -= precio
		Sfx.play("compra")
	elif route == RunState.ROUTE_AMALGAM:
		# Amalgamar cierra la tienda hasta la ronda siguiente: ese es su precio.
		_run.tienda_cerrada = true
	_busy = true
	# LA AMALGAMA sigue cerrando: se paga con la tienda entera y te manda a la
	# cámara. Todo lo demás se compra y te quedas dentro.
	if route == RunState.ROUTE_AMALGAM:
		Sfx.play("milestone")
		Vfx.screen_flash(_fx, ROUTE_COLOR[route], 0.24, 0.3)
		for key in _routes:
			var col: Control = _routes[key]
			var tw := TweenKit.move_tween(col)
			tw.set_parallel(true)
			tw.tween_property(col, "position:y", col.position.y + 110.0, 0.32)
			tw.tween_property(col, "modulate:a", 0.0, 0.26)
		await TweenKit.wait(self, 0.36)
		# Se suelta el pestillo ANTES de avisar: si por lo que fuera el cambio de
		# pantalla no llegara a producirse, la pantalla se quedaría viva pero sorda
		# a todos los clics, sin ninguna forma de salir.
		_busy = false
		fusion_requested.emit()
		return
	if route == RunState.ROUTE_CARDS and comprada != "":
		await _volar_al_mazo(comprada, upgraded)
	else:
		await TweenKit.wait(self, 0.12)
	_montar_mesa()
	_refrescar_recibo()
	_busy = false


## LO COMPRADO SE VA AL MAZO, y se ve irse. Sin esto, pagar era ver desaparecer
## una carta del mostrador y tener que fiarse de que había entrado en algún sitio.
func _volar_al_mazo(template_id: String, upgraded: bool) -> void:
	var ci := CardInstance.create(template_id, -500)
	ci.upgraded = upgraded
	var cv := CardView.new().setup(_db, ci)
	cv.selectable = false
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.pivot_offset = CardView.CARD_SIZE * 0.5
	cv.scale = Vector2.ONE * CARD_SCALE
	cv.position = Vector2((1920.0 - CardView.CARD_SIZE.x * CARD_SCALE) * 0.5, CARDS_Y)
	_fx.add_child(cv)
	var rotulo := SymTheme.title_label("AL MAZO", 26, SymTheme.ENERGY_YELLOW)
	rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rotulo.size = Vector2(400.0, 34.0)
	rotulo.position = MAZO_POS - Vector2(200.0, 60.0)
	rotulo.modulate.a = 0.0
	_fx.add_child(rotulo)
	var tw := TweenKit.move_tween(cv)
	tw.set_parallel(true)
	tw.tween_property(cv, "position", MAZO_POS - CardView.CARD_SIZE * 0.5 * 0.35, 0.42)
	tw.tween_property(cv, "scale", Vector2.ONE * 0.35, 0.42)
	tw.tween_property(cv, "rotation", deg_to_rad(-12.0), 0.42)
	tw.tween_property(rotulo, "modulate:a", 1.0, 0.2)
	tw.chain().set_parallel(true)
	tw.tween_property(cv, "modulate:a", 0.0, 0.18)
	tw.tween_property(rotulo, "modulate:a", 0.0, 0.24)
	tw.chain().tween_callback(cv.queue_free)
	tw.chain().tween_callback(rotulo.queue_free)
	Sfx.play("card_pick")
	await TweenKit.wait(self, 0.68)


## Selector de carta para el sello: el mazo entero en rejilla, y la carta ya
## marcada con ese sello no se puede volver a marcar.
func _open_seal_picker(route: String, idx: int, seal_id: String, precio: int) -> void:
	_busy = true
	_picker = Control.new()
	_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picker.mouse_filter = Control.MOUSE_FILTER_STOP
	_picker.z_index = 200
	add_child(_picker)

	var veil := ColorRect.new()
	veil.color = Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.9)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.add_child(veil)

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 60)
	pad.add_theme_constant_override("margin_right", 60)
	pad.add_theme_constant_override("margin_top", 30)
	pad.add_theme_constant_override("margin_bottom", 30)
	_picker.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	pad.add_child(box)

	var title := SymTheme.title_label(
		"%s — ¿a qué carta?" % Seals.name_of(seal_id), 30, SymTheme.seal_color(seal_id))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := SymTheme.body_label(
		"%s  ·  el sello es para siempre: sobrevive a cualquier fusión." % Seals.text_of(seal_id),
		16, SymTheme.TEXT_LIGHT.darkened(0.2))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	for ci in _run.deck:
		var cv := CardView.new().setup(_db, ci)
		if ci.seals.has(seal_id):
			cv.set_playable(false)      # ya la lleva: marcarla otra vez no hace nada
		else:
			cv.card_clicked.connect(func(v: CardView): _close_picker(); _commit(route, idx, v.card.uid, precio))
		grid.add_child(cv)


func _close_picker() -> void:
	if _picker != null and is_instance_valid(_picker):
		_picker.queue_free()
	_picker = null
	_busy = false


func _play_entrance() -> void:
	var i := 0
	for key in _routes:
		var col: Control = _routes[key]
		var home := col.position
		col.position = home + Vector2(0.0, 60.0)
		col.modulate.a = 0.0
		var tw := TweenKit.scale_tween(col)
		tw.tween_interval(0.06 + float(i) * 0.09)
		tw.set_parallel(true)
		tw.tween_property(col, "position", home, 0.32)
		tw.tween_property(col, "modulate:a", 1.0, 0.26)
		i += 1
