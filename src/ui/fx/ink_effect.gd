class_name InkEffect
extends RichTextEffect
## LA TINTA. Cada letra entra CAYENDO unos píxeles, con un temblor que decae y el
## alfa subiendo — como tinta calando el papel, no como un cartel que aparece.
##
## Se aplica con la etiqueta `[tinta]`, y hace falta que se cumplan TRES cosas a
## la vez o no se ve nada Y NO HAY NINGÚN AVISO en consola:
##   1. el efecto instalado con `install_effect()`
##   2. `bbcode_enabled = true` en el label
##   3. el nombre de la etiqueta idéntico a `bbcode`
##
## Y `_process_custom_fx` DEBE devolver `true`: si devuelve false, las letras de
## dentro de la etiqueta simplemente no se dibujan, también en silencio.
##
## OJO con el índice: en Godot 4 NO hay `absolute_index` (eso era Godot 3). El
## índice absoluto del carácter dentro del texto es `char_fx.range.x`; pedir el
## nombre viejo lanza un error POR GLIFO Y POR FRAME y deja el texto en blanco.

var bbcode := "tinta"
## El label sobre el que corre. Se necesita para comparar el índice de cada
## carácter con `visible_characters` y saber cuánto lleva escrito ESE carácter.
var label: RichTextLabel = null

const CAIDA := 14.0        # píxeles que cae la letra al entrar
const RAMPA := 5.0         # cuántos caracteres dura la entrada


func _process_custom_fx(char_fx: CharFXTransform) -> bool:
	if label == null:
		return true
	# Cuánto lleva escrito este carácter, en "caracteres de antigüedad".
	var idx := float(char_fx.range.x)
	var edad := float(label.visible_characters) - idx
	if label.visible_characters < 0:
		edad = RAMPA          # texto completo: todo asentado
	var t := clampf(edad / RAMPA, 0.0, 1.0)
	if t >= 1.0:
		return true
	# Cae desde arriba, tiembla mientras cae, y el temblor muere con la entrada.
	var temblor := (1.0 - t) * 2.0
	char_fx.offset.y -= CAIDA * (1.0 - t) * (1.0 - t)
	char_fx.offset.x += sin(char_fx.elapsed_time * 34.0 + idx) * temblor
	char_fx.color.a *= t
	return true
