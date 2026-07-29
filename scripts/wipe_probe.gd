extends SceneTree
## Captura el BARRIDO a medio camino: es lo único que no se ve en una captura
## estática de pantalla, porque dura menos de medio segundo.

func _init() -> void:
	_run()

func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	var fondo := SymTheme.backdrop("res://assets/ai/bg_cienaga.png", 0.6)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(fondo)
	var w := ScreenWipe.new()
	w.color = Color.WHITE
	w.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.size = Vector2(1920.0, 1080.0)
	var mat := ShaderMaterial.new()
	mat.shader = load(ScreenWipe.SHADER)
	mat.set_shader_parameter("base_color", SymTheme.BG_DEEP)
	mat.set_shader_parameter("node_resolution", Vector2(1920.0, 1080.0))
	mat.set_shader_parameter("gradient_texture", ScreenWipe._gradient_texture())
	mat.set_shader_parameter("shape_texture", ScreenWipe._shape_texture())
	mat.set_shader_parameter("shape_tiling", 7.0)
	mat.set_shader_parameter("shape_feathering", 0.5)
	mat.set_shader_parameter("shape_treshold", 1.0)
	mat.set_shader_parameter("width", 0.9)
	w.material = mat
	root.add_child(w)
	for f in [0.25, 0.5, 0.75]:
		mat.set_shader_parameter("factor", f)
		for i in 6:
			await process_frame
		root.get_texture().get_image().save_png(
			"res://docs/shots/wipe_%d.png" % int(f * 100.0))
		print("wipe ", f)
	quit(0)
