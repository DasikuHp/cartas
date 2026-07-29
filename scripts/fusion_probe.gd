extends SceneTree
## Comprueba EN IMAGEN que una fusión da una CARTA NUEVA en los tres mazos: ni el
## nombre ni la ilustración de un padre. Monta el tenedor con los tres brazos.
## Uso: godot --path . -s res://scripts/fusion_probe.gd

func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	var db := Db.load_all()
	var pares := {
		"mago": ["card_chispazo", "card_muro_escarcha"],
		"coinflip": ["card_letra_cambio", "card_aval"],
		"leproso": ["card_zarpazo", "card_caparazon"],
	}
	for mazo in pares:
		var a := CardInstance.create(pares[mazo][0], 900)
		var b := CardInstance.create(pares[mazo][1], 901)
		var paths: Array = []
		for modo in [Amalgam.MODE_ASCENSO, Amalgam.MODE_ABERRACION, Amalgam.MODE_VESTIGIO]:
			var nace := Amalgam.make(a, b, db, 0, modo)
			print("%s · %s → %s  [%s]" % [mazo, modo, nace.display_name(db),
				nace.display_text(db)])
			paths.append(FusionScreen.mode_path(db, modo, nace))
		var fork := ForkPanel.new().setup(db, "AMALGAMA — " + mazo.to_upper(),
			"%s manda · %s se disuelve dentro." % [a.display_name(db), b.display_name(db)],
			paths, "NO TOCAR NADA")
		root.add_child(fork)
		for i in 26:
			await process_frame
		root.get_texture().get_image().save_png("res://docs/shots/fusion_%s.png" % mazo)
		fork.queue_free()
		await process_frame
	quit(0)
