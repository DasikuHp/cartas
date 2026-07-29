extends SceneTree
## ARRANCA EL JUEGO DE VERDAD: monta `scenes/main.tscn`, la escena que se abre al
## dar a jugar, y comprueba que llega a la portada sin quejarse. Es la prueba más
## tonta y la que más falta hace: todo lo demás monta pantallas sueltas a mano.
func _init() -> void: _run()
func _run() -> void:
	await process_frame
	var escena: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(escena)
	for i in 40:
		await process_frame
	var raiz := escena as GameRoot
	var ok := raiz != null and raiz._screen != null and raiz.db != null
	print("arranque: ", "OK" if ok else "FALLO", " — pantalla=", raiz._screen if raiz else "?")
	quit(0 if ok else 1)
