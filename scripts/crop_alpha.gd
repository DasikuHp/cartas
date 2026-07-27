extends SceneTree
## Recorta al BOUNDING BOX DE CONTENIDO cada PNG con alfa de una carpeta.
##
## Es el paso 2 del pipeline de arte, y no es opcional: si una pieza queda con
## aire dentro de su cuadrado, quien la coloca la coloca por la CAJA y no por el
## cuerpo, y el resultado flota. Les pasó a los enemigos antes de existir esto.
##
## Uso: godot --headless --path . -s res://scripts/crop_alpha.gd -- <carpeta>
## Sin argumento recorre `res://assets/seals`.

const DEFAULT_DIR := "res://assets/seals"


func _init() -> void:
	var dir_path := DEFAULT_DIR
	var argv := OS.get_cmdline_user_args()
	if argv.size() > 0:
		dir_path = argv[0]
	var d := DirAccess.open(dir_path)
	if d == null:
		push_error("no se puede abrir " + dir_path)
		quit(1)
		return
	var done := 0
	for f in d.get_files():
		if not f.ends_with(".png"):
			continue
		var path := dir_path + "/" + f
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img == null:
			print("  ilegible: ", f)
			continue
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		var used := img.get_used_rect()
		if used.size.x <= 0 or used.size.y <= 0:
			print("  VACÍA (¿rembg se la comió entera?): ", f)
			continue
		# Verificación honesta: si el recorte es el cuadro entero, o el fondo no se
		# quitó o la pieza toca los cuatro bordes. Se dice, no se da por bueno.
		if used.position == Vector2i.ZERO and used.size == img.get_size():
			print("  SIN ALFA (esquinas opacas): ", f)
			continue
		var out := img.get_region(used)
		out.save_png(ProjectSettings.globalize_path(path))
		print("  %s  %dx%d -> %dx%d" % [f, img.get_width(), img.get_height(),
			out.get_width(), out.get_height()])
		done += 1
	print("recortadas: %d" % done)
	quit(0)
