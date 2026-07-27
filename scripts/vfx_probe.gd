extends SceneTree
## Sonda aislada de partículas: fondo plano y un solo burst en el centro.
## Sirve para saber si GPUParticles2D emite, sin el ruido del combate entero.

func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots/vfx"))
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.05, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(bg)
	root.add_child(host)
	await process_frame

	Vfx.impact(host, Vector2(480, 300), SymTheme.DMG_RED, 1.0)
	Vfx.splatter(host, Vector2(480, 300), SymTheme.PUDRE_GREEN, 1.0)
	var kids := 0
	for c in host.get_children():
		if c is GPUParticles2D:
			kids += 1
			var p := c as GPUParticles2D
			print("particles: emitting=%s amount=%d lifetime=%.2f tex=%s mat=%s pos=%s" % [
				p.emitting, p.amount, p.lifetime,
				("ok" if p.texture != null else "NULL"),
				("ok" if p.process_material != null else "NULL"), p.position])
	print("emisores creados: ", kids)
	var t0 := Time.get_ticks_msec()
	for i in 8:
		# Esperar por TIEMPO REAL, no contando frames: un script de SceneTree
		# corre el bucle a tope y cada frame puede valer 2 ms, así que "4 frames"
		# no son 66 ms sino 8, y las partículas parecen no moverse.
		await create_timer(0.09).timeout
		root.get_texture().get_image().save_png("res://docs/shots/vfx/p%02d.png" % i)
		print("  p%02d  t=%d ms  fps=%d" % [i, Time.get_ticks_msec() - t0,
			Engine.get_frames_per_second()])
	print("listo")
	quit(0)
