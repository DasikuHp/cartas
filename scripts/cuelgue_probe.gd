extends SceneTree
## LOS DOS CUELGUES, reproducidos a propósito.
##
## 1. HITSTOP HUÉRFANO. El director congela el reloj (`Engine.time_scale = 0`)
##    durante un instante al encajar un golpe. Si la pantalla cambia justo ahí,
##    ese nodo muere con la corrutina a medias y el reloj se queda A CERO para
##    siempre: barrido que no avanza, animaciones repitiéndose y botones que no
##    responden. Sin un solo error en consola.
##
## 2. EL ¿AYUDA? EN COMBATE. Abrirlo para releer y poder cerrarlo, con el combate
##    vivo por debajo.
##
## Uso: godot --path . -s res://scripts/cuelgue_probe.gd

var _fallos: Array = []


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	await _test_hitstop_huerfano()
	await _test_el_sonido_sobrevive()
	await _test_ayuda_en_combate()
	await _test_popup_de_mecanica()
	if _fallos.is_empty():
		print("cuelgues: ninguno")
	for f in _fallos:
		print("FALLO: ", f)
	quit(1 if not _fallos.is_empty() else 0)


## EL REPRODUCTOR SOBREVIVE A LA PANTALLA QUE LO CREÓ. Colgaba de la pantalla de
## combate; como la sala del tutorial ES una pantalla de combate, nacía dentro de
## ella y moría con ella. El combate de verdad llamaba a `setup` en el mismo
## frame, veía el nodo aún vivo y no lo recreaba: la PRIMERA MANO de la partida
## se jugaba entera en silencio, sin un solo error en consola.
func _test_el_sonido_sobrevive() -> void:
	var pantalla := Control.new()
	root.add_child(pantalla)
	Sfx.setup(pantalla)
	await process_frame
	var repro := root.get_node_or_null("Sfx")
	if repro == null:
		_fallos.append("el reproductor no cuelga de la raíz")
		return
	if repro.get_parent() == pantalla:
		_fallos.append("el reproductor cuelga de la pantalla que lo pidió")
	pantalla.queue_free()
	for i in 3:
		await process_frame
	if not (is_instance_valid(repro) and repro.is_inside_tree()):
		_fallos.append("el reproductor se va con la pantalla que lo creó")
		return
	var otra := Control.new()
	root.add_child(otra)
	Sfx.setup(otra)
	await process_frame
	var cuantos := 0
	for c in root.get_children():
		if c is Sfx:
			cuantos += 1
	if cuantos != 1:
		_fallos.append("hay %d reproductores en la raíz, debería haber 1" % cuantos)
	otra.queue_free()
	await process_frame


## El reloj tiene que volver a 1 aunque el director se vaya a mitad de hitstop.
func _test_hitstop_huerfano() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 4242, "burgues")
	var pantalla := CombatScreen.new()
	pantalla.setup(db, run.make_combat(), "res://assets/ai/bg_cienaga.png", run)
	root.add_child(pantalla)
	# Sin esto la pantalla mide 0×0, y con ella todo lo que cuelgue: un clic por
	# coordenadas caería fuera y el probe daría un falso fallo.
	pantalla.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 20:
		await process_frame
	# Se fuerza el instante congelado y se tira la pantalla ENCIMA, que es
	# exactamente lo que pasa al salir del tutorial con un golpe en el aire.
	Engine.time_scale = 0.0
	pantalla.queue_free()
	for i in 12:
		await process_frame
	if not is_equal_approx(Engine.time_scale, 1.0):
		_fallos.append("el reloj se queda en %s tras un hitstop huérfano" % Engine.time_scale)
		Engine.time_scale = 1.0


## Abrir el contrato de la esquina, pasar sus páginas y salir.
func _test_ayuda_en_combate() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 77, "burgues")
	var pantalla := CombatScreen.new()
	pantalla.setup(db, run.make_combat(), "res://assets/ai/bg_cienaga.png", run)
	root.add_child(pantalla)
	# Sin esto la pantalla mide 0×0, y con ella todo lo que cuelgue: un clic por
	# coordenadas caería fuera y el probe daría un falso fallo.
	pantalla.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 20:
		await process_frame
	pantalla._abrir_ayuda()
	for i in 6:
		await process_frame
	var tuto: TutorialScreen = _buscar(pantalla)
	if tuto == null:
		_fallos.append("el ¿AYUDA? de la esquina no abre nada")
		pantalla.queue_free()
		return
	# SE PASAN LAS PÁGINAS A CLIC LIMPIO, no llamando a los métodos por dentro: el
	# fallo era justo que el clic no llegaba. El velo tiene que parar el ratón
	# (para que no caiga sobre el combate) y aun así pasar página.
	var paginas := tuto._paginas.size()
	# DOS clics por página: el primero termina de escribirla, el segundo pasa. Con
	# una vuelta por página el bucle se quedaba corto y el probe cantaba un fallo
	# que no existía.
	for i in paginas * 3:
		if tuto._pagina >= paginas - 1 and not tuto._escribiendo:
			break
		_clic_en(tuto)
		await process_frame
	if tuto._pagina < paginas - 1:
		_fallos.append("el tutorial en consulta no pasa de la página %d de %d a clics"
			% [tuto._pagina + 1, paginas])
		pantalla.queue_free()
		return
	tuto._aceptar()
	for i in 10:
		await process_frame
	if is_instance_valid(tuto):
		_fallos.append("el ¿AYUDA? en consulta no se cierra")
	if not is_equal_approx(Engine.time_scale, 1.0):
		_fallos.append("el reloj se queda en %s tras consultar la ayuda" % Engine.time_scale)
	pantalla.queue_free()
	await process_frame


## El cartel que explica el arma nueva del bicho: tiene que abrirse y CERRARSE.
## Su velo también para el ratón, que es lo que dejaba clavado al tutorial.
func _test_popup_de_mecanica() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 99, "leproso")
	var pantalla := CombatScreen.new()
	pantalla.setup(db, run.make_combat(), "res://assets/ai/bg_cienaga.png", run)
	root.add_child(pantalla)
	# Sin esto la pantalla mide 0×0, y con ella todo lo que cuelgue: un clic por
	# coordenadas caería fuera y el probe daría un falso fallo.
	pantalla.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 20:
		await process_frame
	pantalla._explicar_mecanica("steal_cards")
	for i in 6:
		await process_frame
	var popup: MecanicaPopup = null
	for c in pantalla.get_children():
		if c is MecanicaPopup:
			popup = c
			break
	if popup == null:
		_fallos.append("el cartel de la mecánica no se abre")
		pantalla.queue_free()
		return
	# Y se cierra por su botón, que es la única salida que tiene.
	var boton: Button = null
	for n in _todos(popup):
		if n is Button:
			boton = n
			break
	if boton == null:
		_fallos.append("el cartel de la mecánica no tiene botón de salida")
	else:
		boton.pressed.emit()
		for i in 4:
			await process_frame
		if is_instance_valid(popup):
			_fallos.append("el cartel de la mecánica no se cierra")
	if not run.mecanicas_vistas.has("steal_cards"):
		_fallos.append("la mecánica explicada no queda marcada como vista")
	pantalla.queue_free()
	await process_frame


func _todos(n: Node) -> Array:
	var out: Array = [n]
	for c in n.get_children():
		out.append_array(_todos(c))
	return out


## UN CLIC DE VERDAD, empujado por el viewport. Emitir `gui_input` a mano sobre
## el nodo era un falso positivo: se saltaba justo la parte que fallaba —la
## propagación, o sea QUIÉN se come el evento antes de llegar ahí.
func _clic_en(nodo: Control) -> void:
	var punto := nodo.get_global_rect().get_center()
	# EL RATÓN SE MUEVE PRIMERO. Sin un movimiento previo, el viewport no tiene
	# ningún control "bajo el cursor" y el botón no encuentra destino: el probe
	# daba un fallo que en el juego no existe.
	var mm := InputEventMouseMotion.new()
	mm.position = punto
	mm.global_position = punto
	root.push_input(mm)
	for pulsado in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pulsado
		ev.position = punto
		ev.global_position = punto
		root.push_input(ev)


func _buscar(n: Node) -> TutorialScreen:
	if n is TutorialScreen:
		return n
	for c in n.get_children():
		var r := _buscar(c)
		if r != null:
			return r
	return null
