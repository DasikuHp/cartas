class_name Shopkeeper
extends Control
## EL TENDERO — tumbado en el suelo del botín, pequeño, mirándote comprar.
##
## No es una pantalla: es un tipo echado abajo que REACCIONA. Frames encadenados
## por lo que hagas con el ratón —quieto, te ve venir, te ve tocarle— y dos
## brazos que hacen cosas distintas:
##
##   EL CARTEL (brazo derecho)   te recuerda que lo que compras es TUYO.
##   LA BOLSA  (brazo izquierdo) te ENSEÑA lo que te fiaría. Y solo si te las
##                               quedas, contraes la deuda.
##
## El trato es de una sola vez por ronda: cuando cierras, cierras.
##
## Todo lo que se dibuja —el bocadillo, los botones y las cartas que te enseña—
## vive A LA DERECHA del retrato, en la franja vacía de abajo. Encima tapaba las
## cartas del botín; debajo se salía de pantalla, porque el tendero está tumbado
## en el borde inferior.

signal fiado_hecho
signal dijo(texto: String)

const ART := "res://assets/cards/art/%s.png"
const F_IDLE := "tendero-idle-frame1"
const F_MIRA := "tendero-idle-frame2"
const F_OFRECE := "tendero-idle-frame3"
const F_BOLSA := "tendero-idle-frame4"
const F_ELIGE := ["tendero-idle-frame5-elecion1cartas",
	"tendero-idle-frame5-ellecion2cartas", "tendero-idle-frame5-ellecion3cartas"]
const F_ADIOS := "tendero-idle-framefinal"

## Zonas de los dos brazos, en coordenadas normalizadas de la ilustración.
const ZONA_CARTEL := Rect2(0.02, 0.05, 0.26, 0.62)
const ZONA_BOLSA := Rect2(0.60, 0.20, 0.38, 0.64)
## Cuánto se agranda el retrato al mirarte: los frames de origen no miden todos
## igual y el salto de tamaño cantaba. Se compensa fijando SIEMPRE el mismo rect
## y dejando que el aspecto lo resuelva el propio TextureRect.
const POP := 1.03
## Lo que mide el costado donde habla y enseña, y hasta dónde llega por abajo.
## El bloque crece HACIA ARRIBA desde esa base: sin cartas queda pegado al suelo
## —que es donde se mira— y al enseñarlas se estira sin descolgarse.
const PANEL_ANCHO := 700.0
const PANEL_ALTO := 380.0
const PANEL_BASE_Y := 1062.0
## Lo que encoge una carta al enseñarla en el costado del tendero.
const MINIATURA := 0.68

var _db: Db
var _run: RunState
var _retrato: TextureRect
var _panel: VBoxContainer          # bocadillo + botones, SIEMPRE bajo el retrato
var _bocadillo: Label
var _acciones: HBoxContainer
var _muestra: HBoxContainer        # las cartas que te enseña antes de fiarlas
var _frame_actual: String = ""
var _estado := "idle"              # idle · bolsa · muestra · cerrado
var _ofrecidas: Array = []         # ids de plantilla que te está enseñando


func setup(db: Db, run: RunState, rect: Rect2) -> Shopkeeper:
	_db = db
	_run = run
	position = rect.position
	size = rect.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_retrato = TextureRect.new()
	_retrato.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_retrato.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_retrato.size = rect.size
	_retrato.pivot_offset = rect.size * 0.5
	_retrato.mouse_filter = Control.MOUSE_FILTER_STOP
	_retrato.gui_input.connect(_on_input)
	_retrato.mouse_entered.connect(_on_hover_in)
	_retrato.mouse_exited.connect(_on_hover_out)
	add_child(_retrato)
	# Si ya cerró el trato esta ronda, vuelve a montarse DESPEDIDO: las dos
	# peinetas y nada más. Aunque salgas al menú y entres otra vez.
	_estado = "cerrado" if run.tendero_cerrado else "idle"
	_set_frame(F_ADIOS if run.tendero_cerrado else F_IDLE)
	if run.tendero_cerrado:
		_retrato.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Al costado, nunca encima: aquí no hay nada que tapar.
	_panel = VBoxContainer.new()
	_panel.add_theme_constant_override("separation", 10)
	_panel.position = Vector2(rect.size.x + 16.0,
		PANEL_BASE_Y - PANEL_ALTO - rect.position.y)
	# Alto REAL, no cero: un VBox de alto 0 con alineación centrada apila a sus
	# hijos sobre el mismo punto, y los botones acababan dibujados encima de las
	# cartas que estaba enseñando. Y alineado al FINAL, para que lo que diga y lo
	# que ofrezca queden abajo, a la altura del tipo tumbado.
	_panel.custom_minimum_size = Vector2(PANEL_ANCHO, PANEL_ALTO)
	_panel.size = _panel.custom_minimum_size
	_panel.alignment = BoxContainer.ALIGNMENT_END
	add_child(_panel)

	# GRANDE Y EN ROJO: lo que dice el tendero es lo que te va a costar dinero, y
	# en gris pequeño se leía como una nota al pie.
	_bocadillo = SymTheme.grimorio_label("", 30, SymTheme.DMG_RED)
	_bocadillo.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	_bocadillo.add_theme_constant_override("outline_size", 6)
	_bocadillo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bocadillo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bocadillo.custom_minimum_size = Vector2(PANEL_ANCHO, 40.0)
	_bocadillo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_bocadillo)

	# Las cartas VAN ANTES que los botones: puestas al final se salían por debajo
	# del borde de pantalla y se decidía a ciegas.
	_muestra = HBoxContainer.new()
	_muestra.add_theme_constant_override("separation", 12)
	_muestra.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(_muestra)

	_acciones = HBoxContainer.new()
	_acciones.add_theme_constant_override("separation", 14)
	_acciones.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(_acciones)
	return self


# --- Reacción -----------------------------------------------------------------

func _on_hover_in() -> void:
	if _estado != "idle":
		return
	_set_frame(F_MIRA)
	_pop(POP)


func _on_hover_out() -> void:
	if _estado != "idle":
		return
	_set_frame(F_IDLE)
	_pop(1.0)


func _pop(a: float) -> void:
	var tw := TweenKit.scale_tween(_retrato)
	tw.tween_property(_retrato, "scale", Vector2.ONE * a, 0.16)


func _set_frame(nombre: String) -> void:
	if nombre == _frame_actual:
		return
	_frame_actual = nombre
	var ruta := ART % nombre
	if not ResourceLoader.exists(ruta):
		return
	_retrato.texture = load(ruta)
	# Cada cambio de frame entra con un fundido corto: sin esto el salto entre
	# ilustraciones de distinto encuadre se ve como un parpadeo.
	_retrato.modulate.a = 0.55
	var tw := _retrato.create_tween()
	tw.tween_property(_retrato, "modulate:a", 1.0, 0.12)


func _decir(texto: String) -> void:
	_bocadillo.text = texto
	_bocadillo.modulate.a = 0.0
	var tw := _bocadillo.create_tween()
	tw.tween_property(_bocadillo, "modulate:a", 1.0, 0.2)
	dijo.emit(texto)


## Dónde ha caído el ratón, en coordenadas de la ilustración: hay que descontar
## las bandas del encuadre o los brazos no coincidirían con lo que se ve.
func _zona_de(pos: Vector2) -> String:
	var tex := _retrato.texture
	if tex == null:
		return ""
	var escala := minf(_retrato.size.x / float(tex.get_width()),
		_retrato.size.y / float(tex.get_height()))
	var dibujado := Vector2(tex.get_width(), tex.get_height()) * escala
	var uv := (pos - (_retrato.size - dibujado) * 0.5) / dibujado
	if ZONA_BOLSA.has_point(uv):
		return "bolsa"
	if ZONA_CARTEL.has_point(uv):
		return "cartel"
	return ""


func _on_input(event: InputEvent) -> void:
	if _estado != "idle":
		return
	if event is InputEventMouseMotion:
		_set_frame(F_OFRECE if _zona_de(event.position) != "" else F_MIRA)
		return
	if not (event is InputEventMouseButton and event.pressed
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		return
	match _zona_de(event.position):
		"bolsa":
			_abrir_bolsa()
		"cartel":
			Sfx.play("ui_click")
			_decir("Lo que compras con dedos es TUYO. Lo que te fío, me lo pagas cada ronda.")


# --- LA BOLSA -----------------------------------------------------------------

func _abrir_bolsa() -> void:
	_estado = "bolsa"
	_set_frame(F_BOLSA)
	Sfx.play("dedos")
	_decir("Te enseño lo que tengo. ¿Cuántas quieres ver?")
	_limpiar()
	for n in [1, 2, 3]:
		var b := SymTheme.menu_button(str(n), 110.0)
		b.mouse_entered.connect(func() -> void:
			_set_frame(F_ELIGE[n - 1])
			_decir("%d carta%s. Si te las quedas, %d dedos MÁS cada ronda." % [
				n, "" if n == 1 else "s",
				n * RunState.ALQUILER_POR_CARTA * _run.cycle]))
		b.pressed.connect(_ensenar.bind(n))
		_acciones.add_child(b)
	var no := SymTheme.menu_button("Nada", 170.0)
	no.pressed.connect(_cerrar)
	_acciones.add_child(no)


## SE VE LO QUE TE FÍA ANTES DE ACEPTARLO. Las cartas salen a la vista y solo
## contraes deuda si te las quedas: enseñar no cuesta nada, quedárselas sí.
func _ensenar(cuantas: int) -> void:
	_estado = "muestra"
	_limpiar()
	_ofrecidas.clear()
	for i in cuantas:
		_ofrecidas.append(_carta_fiable())
	for tid in _ofrecidas:
		# La carta va DENTRO de un hueco del tamaño ya reducido, y se encoge con
		# `scale`. Encogerla tocándole el `size` descolocaba su interior: el marco
		# menguaba y el texto se quedaba con el cuerpo de letra de siempre.
		var hueco := Control.new()
		hueco.custom_minimum_size = CardView.CARD_SIZE * MINIATURA
		hueco.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# La reducción va en una LUPA intermedia y no en la propia carta: la carta
		# se reescala ella sola (reposo, hover, arrastre), así que cualquier escala
		# que se le ponga desde fuera se la come su primer tween y vuelve a salir a
		# tamaño natural, pisando los botones de abajo.
		var lupa := Control.new()
		lupa.scale = Vector2.ONE * MINIATURA
		lupa.size = CardView.CARD_SIZE
		lupa.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cv := CardView.new().setup(_db, CardInstance.create(String(tid), -900))
		cv.selectable = false
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lupa.add_child(cv)
		hueco.add_child(lupa)
		_muestra.add_child(hueco)
	var coste := cuantas * RunState.ALQUILER_POR_CARTA * _run.cycle
	_decir("Quedártelas: %d dedos cada ronda. Para siempre." % coste)
	var si := SymTheme.menu_button("Me las quedo", 260.0)
	si.pressed.connect(_aceptar)
	_acciones.add_child(si)
	var no := SymTheme.menu_button("No las quiero", 260.0)
	no.pressed.connect(func() -> void:
		_decir("Tú te lo pierdes.")
		_cerrar())
	_acciones.add_child(no)


func _aceptar() -> void:
	var r := _run.pedir_fiado(_ofrecidas)
	if not r["ok"]:
		Sfx.play("sin_dedos")
		return
	Sfx.play("compra")
	_decir("Anotado. %d de alquiler cada ronda." % int(r["alquiler_nuevo"]))
	fiado_hecho.emit()
	_cerrar()


## Cerrar es cerrar: se despide con las dos peinetas y SE QUEDA ASÍ. No vuelve al
## frame de reposo ni al salir y entrar del menú —el estado vive en la run— y no
## vuelve a fiar hasta la ronda siguiente. Antes se podía reabrir la bolsa y pedir
## cartas sin fin, y encima el retrato se rebobinaba solo al segundo y pico.
func _cerrar() -> void:
	_estado = "cerrado"
	_run.tendero_cerrado = true
	_limpiar()
	_set_frame(F_ADIOS)
	_retrato.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop(1.0)


func _limpiar() -> void:
	for zona in [_acciones, _muestra]:
		for c in zona.get_children():
			c.queue_free()


## Lo que te fía: peldaño 1 de TU mazo. Lo caro se compra, no se fía.
func _carta_fiable() -> String:
	var pool: Array = []
	var mazo: String = RunState.CHARACTER_DECK.get(_run.character, "leproso")
	for t in _db.all_cards():
		if t.deck == mazo and t.tier <= 1 and t.implemented:
			pool.append(t.id)
	if pool.is_empty():
		return "card_zarpazo"
	return String(_run.rng.pick("rewards", pool))
