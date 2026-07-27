extends SceneTree
## Corta el antebrazo y lo DESVANECE, en vez de dejarlo terminado en un canto recto.
##
## Paso 3 del pipeline de manos, después de `rembg` y `crop_alpha`. Existe porque
## rembg no puede resolver esto: el brillo ámbar del final del antebrazo no es
## fondo, es pintura DEL dibujo, así que la segmentación lo conserva —con razón— y
## queda un muñón encendido flotando bajo la mano.
##
## Dos cosas, en este orden:
##   1. CORTE. Se tira todo lo que haya por debajo de `keep` (fracción de la altura).
##      Es lo que quita el tramo pintado de amarillo.
##   2. DESVANECIDO. El último `fade` de lo que queda se va a alfa 0 con una rampa,
##      así el brazo se pierde en negro en vez de acabar en una línea.
##
## Uso: godot --headless --path . -s res://scripts/fade_forearm.gd -- <carpeta> [keep] [fade]
## Por defecto keep=1.0 (no corta) y fade=0.10.
##
## OJO: se ejecuta DESPUÉS de `crop_alpha.gd`, nunca antes — recortar al contenido
## después de desvanecer se comería justo la parte que acabamos de volver
## transparente. Y como cambia el alto, la punta normalizada de esa pose hay que
## recalcularla (ver `symbiont-manos-frames`: la punta va sobre el recorte concreto).

const DEFAULT_DIR := "res://assets/hands"


func _init() -> void:
	var argv := OS.get_cmdline_user_args()
	var dir_path: String = argv[0] if argv.size() > 0 else DEFAULT_DIR
	var keep: float = float(argv[1]) if argv.size() > 1 else 1.0
	var fade: float = float(argv[2]) if argv.size() > 2 else 0.10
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
		var w := img.get_width()
		var h0 := img.get_height()
		var h := int(round(float(h0) * clampf(keep, 0.05, 1.0)))
		var out := img.get_region(Rect2i(0, 0, w, h))
		var band := maxi(1, int(round(float(h) * clampf(fade, 0.0, 0.9))))
		for y in range(h - band, h):
			# Rampa lineal: 1 al empezar la banda, 0 en la última fila.
			var k := 1.0 - float(y - (h - band)) / float(band)
			for x in w:
				var c := out.get_pixel(x, y)
				if c.a <= 0.0:
					continue
				c.a *= k
				out.set_pixel(x, y, c)
		out.save_png(ProjectSettings.globalize_path(path))
		print("  %s  %dx%d -> %dx%d (banda %d px)" % [f, w, h0, w, h, band])
		done += 1
	print("desvanecidas: %d" % done)
	quit(0)
