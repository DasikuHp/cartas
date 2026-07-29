class_name TutorialScreen
extends Control
## ¿AYUDA? — no es una pantalla: es un ÍTEM colgado en medio de la arena.
##
## La sala del tutorial es un combate DE VERDAD —tu fondo, tu grimorio, tu brazo
## de vida— pero SIN bicho y CON LA MANO VACÍA. En el hueco donde estaría el
## enemigo cuelga este ítem. Le das, y las cartas van saliendo de una en una,
## flotando a la izquierda, con lo que hacen escrito al lado.
##
## El orden es el del contrato: primero con qué pegas, con qué aguantas y con qué
## pides más; y sólo al final, quién paga todo eso. Al aceptar, las tres cartas
## caen a la mano y empieza la partida.
##
## Sale CADA VEZ que entras hasta que marques "No volver a mostrar esto"; como
## cada run se entra con una mano distinta, acabas viendo los tres mazos.
##
## Sobre la escritura letra a letra, que es donde está el truco:
##   - NO se concatena a `text`. Se asigna el texto ENTERO y se sube
##     `visible_characters`; concatenar rompe el ajuste de línea y las palabras
##     saltan de renglón a media escritura.
##   - `visible_characters_behavior = VC_CHARS_AFTER_SHAPING`, o las letras se
##     recolocan al partirse la palabra en dos líneas.
##   - El avance va en `_process` con un cursor float y no con un Tween, porque
##     hace falta callback por carácter para el sonido y para las pausas de
##     puntuación.

signal tutorial_done(no_repetir: bool)

const ICONO := "res://assets/cards/art/ayuda.png"
const ICONO_RECT := Rect2(750.0, 130.0, 420.0, 420.0)   # el hueco del enemigo
const CPS := 34.0                  # caracteres por segundo
const PAUSA := 0.35                # tras . ? ! : y salto de línea
const PAUSAS_EN := [".", "?", "!", ":", "\n"]
const TICK := "res://assets/sfx/comun/tecla.mp3"   # la máquina de escribir
## Dónde flota la carta de la que se está hablando, y cuánto se agranda.
const CARTA_POS := Vector2(250.0, 300.0)
## Las tres juntas arrancan más a la izquierda y se solapan más: en abanico ancho
## la última carta se metía debajo del texto.
const TRIO_POS := Vector2(140.0, 300.0)
const TRIO_PASO := Vector2(118.0, 22.0)
const CARTA_ZOOM := 1.45
## Adónde caen las cartas al aceptar: el centro de la mano.
const MANO_POS := Vector2(900.0, 980.0)
const VUELO := 0.6                 # segundos que dura esa caída
const AMBAR := "#d8a13c"
const ROJO := "#c04a38"

## Sonido de apertura por personaje.
const APERTURA := {
	"leproso": "lepra", "mago": "impacto_arcano", "burgues": "contrato",
}

## EL GUION. Una página por carta básica, en el orden en que se usan: pegar,
## aguantar, pedir más. Los números NO se cuentan aquí —están escritos en la
## carta que flota al lado— así que el texto habla sólo de para qué sirve.
##
## La tercera página de cada mazo remata con el verbo propio del personaje: es lo
## único que distingue una baraja de otra y lo último que se lee antes del pago.
const GUION := {
	"leproso": [
		{"carta": "card_zarpazo", "rol": "ATAQUE", "texto":
			"Esto es pegar.\n\nCuesta energía y quita vida.\nNo hay más misterio.\n\n"
			+ "Es el suelo de todo lo demás."},
		{"carta": "card_caparazon", "rol": "DEFENSA", "texto":
			"Esto es aguantar.\n\nEl bloqueo se come el golpe antes que la carne.\n\n"
			+ "Y caduca al empezar tu turno: lo que no gastas, lo pierdes."},
		{"carta": "card_secrecion", "rol": "ROBO", "texto":
			"Esto es pedir más.\n\nCinco cartas por turno es todo lo que hay.\n\n"
			+ "Y tú te pudres, y repartes: lo que dejas puesto sigue royendo cuando "
			+ "ya no miras."},
	],
	"burgues": [
		{"carta": "card_letra_cambio", "rol": "ATAQUE", "texto":
			"Esto es cobrar.\n\nCuesta energía y quita vida.\n\n"
			+ "Tú no peleas: presentas la factura."},
		{"carta": "card_aval", "rol": "DEFENSA", "texto":
			"Esto es cubrirse.\n\nEl bloqueo se come el golpe antes que la carne.\n\n"
			+ "Y caduca al empezar tu turno: lo que no gastas, lo pierdes."},
		{"carta": "card_soborno", "rol": "ROBO", "texto":
			"Esto es pedir más.\n\nCinco cartas por turno es todo lo que hay.\n\n"
			+ "Y tu deuda no se quita: se traspasa. Se la pones encima y pasa a "
			+ "comérselo a él."},
	],
	"mago": [
		{"carta": "card_chispazo", "rol": "ATAQUE", "texto":
			"Esto es pegar.\n\nCuesta energía y quita vida.\n\n"
			+ "Y lleva un elemento encima."},
		{"carta": "card_muro_escarcha", "rol": "DEFENSA", "texto":
			"Esto es aguantar.\n\nEl bloqueo se come el golpe antes que la carne.\n\n"
			+ "Y caduca al empezar tu turno: lo que no gastas, lo pierdes."},
		{"carta": "card_sifon", "rol": "ROBO", "texto":
			"Esto es pedir más.\n\nCinco cartas por turno es todo lo que hay.\n\n"
			+ "Y tú ves la grieta: cada cosa que respira teme a un elemento, y ese "
			+ "elemento no ve la coraza."},
	],
}

## LO QUE NO TE FÍA. Cada mazo tiene UNA cosa que no hace ningún otro, y se
## enseña con las cartas que la hacen — aunque esas cartas no entren en el trato.
## Verlas y no poder llevártelas es la mitad del enganche: sabes que existen y
## sabes dónde están.
const MECANICA := {
	"leproso": {"rol": "LO TUYO: PUDRIR", "cartas": ["card_vaho", "card_procesion"],
		"texto": "Tu veneno no es el condimento: es el daño.

"
			+ "Y lo caro no se paga con energía, se paga con TECHO: cada vez que "
			+ "tiras de esto pierdes vida máxima, para siempre.

"
			+ "Lo que se te desvanece deja una PÚSTULA: basura gratis que a veces "
			+ "pincha."},
	"burgues": {"rol": "LO TUYO: LA DEUDA", "cartas": ["card_rescate", "card_usura"],
		"texto": "Cada vez que pegas, tiras moneda. Cara y cobras doble; cruz y te "
			+ "apuntas un punto de DEUDA.

"
			+ "La deuda te come al cerrar el turno y crece sola. No se quita.

"
			+ "Se TRASPASA: se la cuelgas al bicho y pasa a comérselo a él."},
	"mago": {"rol": "LO TUYO: LA GRIETA", "cartas": ["card_piromancia", "card_invierno"],
		"texto": "Todo lo que respira teme a un elemento. Tú lo ves; nadie más.

"
			+ "Golpéale con el suyo y el golpe ATRAVIESA la coraza: no se resta "
			+ "del bloqueo, pasa entero.

"
			+ "No es más daño. Es daño en el sitio."},
}

const NO_TE_LO_FIO := "Esto no entra en el trato. Nos vemos en la tienda."

const CONTRATO := {"rol": "EL CONTRATO", "final": true, "texto":
	"No hay trato que negociar.\n\nEstas tres van fiadas.\n"
	+ "[shake rate=8 level=3]Se pagan con dedos.[/shake]\n\n"
	+ "Cada ronda. Mientras las lleves encima."}

var _icono: TextureRect
var _rotulo: Label
var _velo: ColorRect
var _texto: RichTextLabel
var _cartas: Control               # donde flotan las cartas de la página
var _tick: AudioStreamPlayer
var _no_mostrar: CheckButton
var _seguir: Button
var _pistas: Label
var _ink: InkEffect
var _mazo: String = "leproso"
var _paginas: Array = []
var _pagina: int = 0
var _cursor: float = 0.0           # carácter actual, en float
var _espera: float = 0.0           # pausa de puntuación pendiente
var _escribiendo: bool = false
var _abierto: bool = false
var _entrada: float = 0.0          # 0→1, lo que lleva entrando la carta
var _vuelo: float = -1.0           # ≥0 mientras las cartas caen a la mano
var _plano: String = ""            # el texto sin bbcode, para medir y puntuar
var _origen: Vector2 = CARTA_POS   # de dónde salen y flotan las cartas
## Abierto para releer y no para empezar: el botón cierra y ya, sin animación de
## reparto — las cartas ya las tienes.
var consulta: bool = false


## Cuelga de la pantalla de combate como un hijo más, pero con `z_index` por
## encima de todo lo suyo: la mano se reordena al frente sola cada vez que se
## reparte, y sin esto las cartas se dibujaban encima del velo.
##
## NO va en un CanvasLayer propio, aunque eso también resolvía el orden: una capa
## aparte NO recibe la transformada de estiramiento de la ventana, así que en
## pantalla completa el tutorial entero se dibujaba a 1920×1080 dentro de una
## pantalla más grande — un recuadro pequeño en una esquina.
static func montar_en(padre: Node, mazo: String) -> TutorialScreen:
	var t := TutorialScreen.new().iniciar(mazo)
	t.z_index = 400
	padre.add_child(t)
	return t


## Abrirlo para RELEER, desde la esquina de la pantalla de combate. En consulta
## no hay contrato que aceptar ni cartas que caer: se lee y se cierra.
static func consultar_en(padre: Node, mazo: String) -> TutorialScreen:
	var t := TutorialScreen.new()
	t.consulta = true
	t.iniciar(mazo)
	t.z_index = 400
	padre.add_child(t)
	t.abrir()
	return t


func iniciar(mazo: String) -> TutorialScreen:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gui_input.connect(_on_velo_input)
	# IGNORE, no STOP: por debajo hay un combate vivo y el ítem no puede secuestrar
	# el ratón de toda la pantalla. Solo el icono y el velo paran clics.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mazo = mazo
	_paginas = _paginas_de(mazo)
	_montar_icono()
	_montar_lectura()

	_tick = AudioStreamPlayer.new()
	if ResourceLoader.exists(TICK):
		_tick.stream = load(TICK)
	_tick.volume_db = -14.0
	_tick.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	add_child(_tick)
	return self


func _montar_icono() -> void:
	_icono = TextureRect.new()
	if ResourceLoader.exists(ICONO):
		_icono.texture = load(ICONO)
	_icono.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icono.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icono.position = ICONO_RECT.position
	_icono.size = ICONO_RECT.size
	_icono.pivot_offset = ICONO_RECT.size * 0.5
	_icono.mouse_filter = Control.MOUSE_FILTER_STOP
	_icono.gui_input.connect(_on_icono_input)
	_icono.mouse_entered.connect(func() -> void: _resaltar(1.06))
	_icono.mouse_exited.connect(func() -> void: _resaltar(1.0))
	add_child(_icono)

	_rotulo = SymTheme.grimorio_label("¿AYUDA?", 40, SymTheme.CHITIN_AMBER)
	_rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rotulo.size = Vector2(ICONO_RECT.size.x, 52.0)
	# ENCIMA del ítem, no debajo: abajo lo tapa la mano-cursor, que descansa justo
	# en el centro de la arena.
	_rotulo.position = ICONO_RECT.position + Vector2(0.0, -58.0)
	_rotulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rotulo)


func _resaltar(a: float) -> void:
	if _abierto:
		return
	var tw := TweenKit.scale_tween(_icono)
	tw.tween_property(_icono, "scale", Vector2.ONE * a, 0.14)


func _montar_lectura() -> void:
	_velo = ColorRect.new()
	_velo.color = Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.9)
	# SOLO ANCLAS. Poner además un `size` fijo no "asegura" nada: las anclas lo
	# recalculan y los dos se suman, así que el velo acababa midiendo 5760×3240.
	# Con un rect impredecible, en pantalla completa podía no cubrir el punto donde
	# se clicaba y el clic se iba al combate de debajo.
	_velo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# EL VELO NO TOCA EL RATÓN. Quien lo para —y quien pasa página— es el nodo
	# RAÍZ, que ocupa el rect entero por anclas. Si lo parase el velo, el clic
	# moriría ahí: un Control que consume un evento no lo deja subir al padre, así
	# que el raíz no se enteraba y el tutorial se quedaba clavado en la primera
	# página. Sólo se notaba con ratón; una tecla no la come un Control.
	_velo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_velo.visible = false
	add_child(_velo)

	# LAS CARTAS DE LAS QUE SE HABLA, flotando a la izquierda.
	_cartas = Control.new()
	_cartas.position = CARTA_POS
	_cartas.size = CardView.CARD_SIZE * CARTA_ZOOM
	_cartas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cartas.visible = false
	add_child(_cartas)

	_texto = RichTextLabel.new()
	_texto.bbcode_enabled = true
	# AFTER_SHAPING: el layout se resuelve antes de revelar, así que ninguna letra
	# se mueve nunca. Es lo que separa un typewriter que se ve barato de uno que no.
	_texto.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	# `fit_content` NO se usa: no reajusta el tamaño al mover visible_characters.
	_texto.custom_minimum_size = Vector2(1000.0, 560.0)
	_texto.size = _texto.custom_minimum_size
	_texto.position = Vector2(790.0, 270.0)
	_texto.scroll_active = false
	_texto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texto.visible = false
	_texto.add_theme_font_override("normal_font", SymTheme.font_grimorio_body())
	_texto.add_theme_font_override("bold_font", SymTheme.font_grimorio())
	_texto.add_theme_font_size_override("normal_font_size", 30)
	_texto.add_theme_color_override("default_color", SymTheme.TEXT_LIGHT)
	_ink = InkEffect.new()
	_ink.label = _texto
	_texto.install_effect(_ink)
	add_child(_texto)

	_pistas = SymTheme.grimorio_label("clic o espacio", 18,
		SymTheme.TEXT_LIGHT.darkened(0.4))
	_pistas.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pistas.size = Vector2(1920.0, 30.0)
	_pistas.position = Vector2(0.0, 900.0)
	_pistas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pistas.visible = false
	add_child(_pistas)

	# CheckButton y no CheckBox: el cuadradito del CheckBox se pierde sobre el
	# fondo oscuro y no se veía si estaba marcado. El interruptor sí.
	_no_mostrar = CheckButton.new()
	_no_mostrar.text = "No volver a mostrar esto"
	_no_mostrar.visible = false
	_no_mostrar.add_theme_font_override("font", SymTheme.font_grimorio_body())
	_no_mostrar.add_theme_font_size_override("font_size", 22)
	_no_mostrar.position = Vector2(800.0, 856.0)
	_no_mostrar.visible = false
	add_child(_no_mostrar)

	_seguir = SymTheme.menu_button("CERRAR" if consulta else "EMPEZAR", 300.0)
	_seguir.position = Vector2(1330.0, 848.0)
	_seguir.visible = false
	_seguir.pressed.connect(_aceptar)
	add_child(_seguir)


func _paginas_de(mazo: String) -> Array:
	var out: Array = []
	out.append_array(GUION.get(mazo, GUION["leproso"]))
	var mec: Dictionary = MECANICA.get(mazo, MECANICA["leproso"])
	out.append({"rol": mec["rol"], "texto": mec["texto"], "cartas": mec["cartas"],
		"ajeno": true})
	out.append(CONTRATO)
	return out


# --- Abrir el ítem ------------------------------------------------------------

func _on_icono_input(event: InputEvent) -> void:
	if _abierto:
		return
	if event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		abrir()


func abrir() -> void:
	if _abierto:
		return
	_abierto = true
	Sfx.play(String(APERTURA.get(_mazo, "ui_click")))
	_icono.scale = Vector2.ONE
	# El ítem no desaparece: se queda detrás del velo, apagado, para que se vea de
	# dónde salen las letras.
	#
	# Los dos alfas se fijan A PELO, sin Tween. No hace falta un fundido de dos
	# décimas para entrar en una pantalla de lectura, y así el velo no depende de
	# que haya reloj: quien abre esto puede tener el árbol a medio arrancar.
	_icono.modulate.a = 0.22
	# Y DEJA DE TRAGARSE EL RATÓN. El pergamino se queda detrás del velo, apagado,
	# pero seguía siendo un botón: cualquier clic que cayera encima —y está en
	# mitad de la pantalla— moría ahí sin hacer nada, así que el tutorial no pasaba
	# de la primera página. Se notaba sólo al abrirlo desde la esquina, porque en
	# la sala se clica más abajo.
	_icono.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rotulo.visible = false
	_velo.visible = true
	_velo.modulate.a = 1.0
	# Mientras se lee, el nodo entero traga el ratón y pasa página.
	mouse_filter = Control.MOUSE_FILTER_STOP
	_texto.visible = true
	_cartas.visible = true
	_pistas.visible = true
	_mostrar_pagina(0)


func _mostrar_pagina(i: int) -> void:
	_pagina = i
	var pag: Dictionary = _paginas[i]
	var cuerpo := String(pag.get("texto", ""))
	# Lo que se enseña pero no se fía lo dice la propia página, en rojo y al final:
	# ver una carta que no puedes llevarte sin que nadie te lo explique se lee
	# como un fallo, no como un escaparate.
	if bool(pag.get("ajeno", false)):
		cuerpo += "\n\n[color=%s]%s[/color]" % [ROJO, NO_TE_LO_FIO]
	_texto.text = "[font_size=46][color=%s]%s[/color][/font_size]\n\n[tinta]%s[/tinta]" % [
		AMBAR, String(pag.get("rol", "")), cuerpo]
	_plano = _texto.get_parsed_text()
	_texto.visible_characters = 0
	_cursor = 0.0
	_espera = 0.0
	_escribiendo = true
	_entrada = 0.0
	_poner_cartas(pag)
	# La última es la del contrato: ahí aparecen la casilla y el botón de entrar.
	var final := bool(pag.get("final", false))
	_no_mostrar.visible = final and not consulta
	_seguir.visible = final
	_pistas.visible = not final
	if final:
		Sfx.play("deuda")


## Lo que flota a la izquierda: la carta de esta página, o LAS TRES a la vez en
## la del contrato — que es exactamente de lo que habla ese texto.
func _poner_cartas(pag: Dictionary) -> void:
	for c in _cartas.get_children():
		c.queue_free()
	var ids: Array = []
	if pag.has("cartas"):
		ids = (pag["cartas"] as Array).duplicate()
	elif pag.has("carta"):
		ids.append(String(pag["carta"]))
	else:
		for p in _paginas:
			if p.has("carta"):
				ids.append(String(p["carta"]))
	_origen = TRIO_POS if ids.size() > 1 else CARTA_POS
	var db := Db.load_all()
	for k in ids.size():
		# La carta va dentro de una LUPA: el CardView se reescala él solo (reposo,
		# hover, arrastre) y cualquier escala puesta desde fuera se la come su
		# primer tween.
		var lupa := Control.new()
		lupa.size = CardView.CARD_SIZE
		lupa.scale = Vector2.ONE * CARTA_ZOOM
		lupa.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# En abanico cuando son las tres, sola y de frente cuando es una.
		lupa.position = TRIO_PASO * float(k) if ids.size() > 1 else Vector2.ZERO
		lupa.rotation = deg_to_rad(float(k - 1) * 5.0) if ids.size() > 1 else 0.0
		var cv := CardView.new().setup(db, CardInstance.create(String(ids[k]), -800 - k))
		cv.selectable = false
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Lo que no te fía se ve en frío: son cartas de escaparate, no tuyas.
		if bool(pag.get("ajeno", false)):
			cv.modulate = Color(0.72, 0.76, 0.86)
		lupa.add_child(cv)
		_cartas.add_child(lupa)


func _process(delta: float) -> void:
	_animar(delta)
	if not _escribiendo:
		return
	if _espera > 0.0:
		_espera -= delta
		return
	var antes := int(_cursor)
	_cursor += delta * CPS
	var ahora := mini(int(_cursor), _plano.length())
	if ahora == antes:
		return
	_texto.visible_characters = ahora
	# Un tic de cada dos: en todos suena a ametralladora.
	if ahora % 2 == 0 and _tick.stream != null:
		_tick.pitch_scale = randf_range(0.94, 1.06)
		_tick.play()
	# Pausa de respiración tras los signos que cierran una idea.
	var ultimo := _plano.substr(maxi(ahora - 1, 0), 1)
	if ultimo in PAUSAS_EN:
		_espera = PAUSA
	if ahora >= _plano.length():
		_terminar_pagina()


## El ítem respira mientras no lo abras; la carta ENTRA deslizándose y luego
## flota. Todo va aquí y no en Tweens: el movimiento tiene que poder cortarse al
## cambiar de página sin dejar tweens sueltos peleándose por el mismo nodo.
func _animar(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	if _icono != null and not _abierto:
		var p := 1.0 + sin(t * 2.2) * 0.02
		_icono.scale = Vector2(p, p)
		_rotulo.modulate.a = 0.72 + sin(t * 2.2) * 0.22
	if _cartas == null or not _cartas.visible:
		return
	if _vuelo >= 0.0:
		_caer(delta)
		return
	_entrada = minf(_entrada + delta * 2.6, 1.0)
	var e := 1.0 - pow(1.0 - _entrada, 3.0)          # frenada suave
	_cartas.position = _origen + Vector2(-120.0 * (1.0 - e), sin(t * 1.6) * 6.0)
	_cartas.modulate.a = e


## LAS CARTAS SE QUEDAN. Al aceptar el contrato caen a la mano encogiéndose, y el
## tutorial no se da por cerrado hasta que llegan: así la partida no arranca
## antes de que se vea adónde han ido las tres.
func _caer(delta: float) -> void:
	if _vuelo > 1.0:
		return
	_vuelo = minf(_vuelo + delta / VUELO, 1.0)
	var e := _vuelo * _vuelo * (3.0 - 2.0 * _vuelo)   # suave en los dos extremos
	_cartas.position = _origen.lerp(MANO_POS, e)
	_cartas.scale = Vector2.ONE * lerpf(1.0, 0.42, e)
	_cartas.modulate.a = 1.0 - e * 0.4
	_velo.modulate.a = 1.0 - e
	_texto.modulate.a = maxf(1.0 - e * 2.0, 0.0)
	if _vuelo >= 1.0:
		_cerrar()


## Para el harness visual: abre el ítem y planta la página `i` con `n` caracteres
## ya escritos. Sin esto, capturar una página costaría los cientos de frames que
## tarda la máquina en escribirla. Con `n` negativo la deja entera y asentada.
func harness_pagina(i: int, n: int = -1) -> void:
	abrir()
	_mostrar_pagina(i)
	_entrada = 1.0
	if n < 0:
		_terminar_pagina()
		return
	_cursor = float(n)
	_texto.visible_characters = mini(n, _plano.length())


func _terminar_pagina() -> void:
	_escribiendo = false
	_texto.visible_characters = -1      # todo visible, y el efecto se asienta


## Clic en cualquier parte de la pantalla de lectura: pasa página. Escucha el
## nodo RAÍZ, que ocupa el rect entero por anclas, y no el velo: parar el ratón
## implica consumirlo, así que si el que lo consume no es el mismo que lo
## escucha, el evento se pierde y el tutorial se queda clavado en la primera
## página. Sólo se notaba con ratón — una tecla no la come un Control.
func _on_velo_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed 			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_avanzar()


func _unhandled_input(event: InputEvent) -> void:
	if not _abierto or _vuelo >= 0.0:
		return
	# ESC cierra la consulta: quien abrió el contrato para releer tiene que poder
	# soltarlo sin llegar hasta la última página.
	if consulta and event is InputEventKey and event.pressed and not event.echo 			and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_aceptar()
		return
	var avanza: bool = (event is InputEventMouseButton and event.pressed
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventKey and event.pressed and not event.echo
		and (event as InputEventKey).keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])
	if not avanza:
		return
	get_viewport().set_input_as_handled()
	_avanzar()


func _avanzar() -> void:
	if not _abierto or _vuelo >= 0.0:
		return
	if _escribiendo:
		# Completa la página de golpe: quien ya sabe leer no espera.
		_terminar_pagina()
		return
	if _pagina + 1 < _paginas.size():
		_mostrar_pagina(_pagina + 1)
	# En la última NO se avanza solo: hay que decidir la casilla y darle al botón.
	# Cerrar sin querer la única pantalla que explica el juego sería cruel.


## Aceptar el contrato: se apagan los mandos y arranca la caída de las cartas.
func _aceptar() -> void:
	if _vuelo >= 0.0:
		return
	if consulta:
		# Releer no reparte nada: se cierra y se sigue jugando.
		_cerrar()
		queue_free()
		return
	Sfx.play("compra")
	_escribiendo = false
	_texto.visible_characters = -1
	_no_mostrar.visible = false
	_seguir.visible = false
	_pistas.visible = false
	_vuelo = 0.0


func _cerrar() -> void:
	# Mientras haya un efecto instalado el label se reprocesa CADA FRAME. Se quita
	# al salir o el tutorial sigue costando aunque ya no se vea.
	#
	# Se hace vaciando `custom_effects` y NO con `uninstall_effect()`: ese método
	# no existe en Godot 4.3 y la llamada abortaba la función entera, así que la
	# señal no se emitía nunca y el botón EMPEZAR no llevaba a ninguna parte.
	if _texto != null:
		_texto.custom_effects = []
	_escribiendo = false
	_vuelo = 2.0            # cerrado: ni cae más ni se reabre
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# NO se libera aquí: quien lo abrió cambia de pantalla y ese cambio lleva
	# barrido. Liberarse antes dejaría un fogonazo a mitad del barrido.
	hide()
	tutorial_done.emit(_no_mostrar.button_pressed)
