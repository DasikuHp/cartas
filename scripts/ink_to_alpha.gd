extends SceneTree
## Convierte un fondo CLARO en alfa, quedándose con la tinta.
##
## `rembg` no sirve para esto y no es culpa suya: segmenta por CONTENIDO, así que en
## un sello de tinta roja sobre papel blanco te devuelve el papel entero recortado —
## el objeto es la hoja, no la marca. Aquí el criterio es otro: **lo oscuro y lo
## saturado es tinta, lo claro y desvaído es fondo**.
##
## Alfa = 1 - luminancia, con un suelo y un techo para que el papel se vaya del todo
## y la tinta no se quede translúcida. El color se conserva tal cual, así que un
## sello rojo sigue siendo rojo.
##
## Uso: godot --headless --path . -s res://scripts/ink_to_alpha.gd -- <carpeta> [suelo] [techo]
##   suelo  luminancia por debajo de la cual el píxel es tinta OPACA  (def. 0.35)
##   techo  luminancia por encima de la cual el píxel es fondo TOTAL  (def. 0.88)
##
## Después toca `crop_alpha.gd`, que ya recorta al contenido real.

const DEFAULT_DIR := "res://assets/cards/art"


func _init() -> void:
	var argv := OS.get_cmdline_user_args()
	var dir_path: String = argv[0] if argv.size() > 0 else DEFAULT_DIR
	var suelo: float = float(argv[1]) if argv.size() > 1 else 0.35
	var techo: float = float(argv[2]) if argv.size() > 2 else 0.88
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
		var vivos := 0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				# Luminancia perceptual: el rojo de un sello es OSCURO para el ojo
				# aunque su canal rojo esté a tope, y con una media plana se quedaba
				# medio transparente.
				var lum := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
				var a := 1.0 - inverse_lerp(suelo, techo, clampf(lum, suelo, techo))
				c.a *= a
				if c.a > 0.05:
					vivos += 1
				img.set_pixel(x, y, c)
		if vivos == 0:
			print("  VACÍA (¿el umbral se la comió entera?): ", f)
			continue
		img.save_png(ProjectSettings.globalize_path(path))
		print("  %s  %d px de tinta" % [f, vivos])
		done += 1
	print("pasadas a alfa: %d" % done)
	quit(0)
