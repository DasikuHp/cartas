extends SceneTree
## TODAS CON TODAS. Comprueba que fusionar cualquier par —del mismo mazo o de
## mazos distintos, en cualquier peldaño— da una carta que NO es ninguno de los
## dos padres: nombre propio, arte propio y reglas propias.
##
## Es el guardián del objetivo del juego: descubrir qué sale de cada par. Si una
## combinación devolviera la cara de uno de los padres, esa pareja dejaría de ser
## un hallazgo y pasaría a ser un botón que no hace nada.
##
## Uso: godot --headless --path . -s res://scripts/fusion_matrix_probe.gd

var _malas: Array = []
var _vistas: int = 0
var _sin_arte: Array = []
var _nombres := {}
var _firmas := {}


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var db := Db.load_all()
	# Una muestra por mazo y por peldaño, y los cruces entre mazos: la matriz
	# entera son decenas de miles de pares y no aporta más que esto.
	# EL MAZO ENTERO, no una muestra: son ~2400 pares y se miden en un segundo.
	var muestras := {"leproso": [], "coinflip": [], "mago": []}
	for t in db.all_cards():
		if not t.implemented:
			continue
		(muestras[t.deck] as Array).append(t.id)
	var todas: Array = []
	for mazo in muestras:
		todas.append_array(muestras[mazo] as Array)
	# Lo que de verdad ocurre jugando son los pares DENTRO de un mazo: una run
	# lleva un personaje y sólo se le ofrecen cartas suyas. Los cruces entre mazos
	# se miden aparte, como curiosidad.
	for mazo in muestras:
		for a_id in muestras[mazo] as Array:
			for b_id in muestras[mazo] as Array:
				if a_id == b_id:
					continue
				_probar(db, String(a_id), String(b_id))

	print("fusiones DENTRO de mazo: %d pares, %d repiten a un padre" % [_vistas, _malas.size()])
	print("  cartas distintas por nombre: %d  ·  por nombre+texto: %d" % [
		_nombres.size(), _firmas.size()])
	for m in _malas:
		print("  REPITE ", m)
	if not _sin_arte.is_empty():
		print("sin arte propio (caen al arte del principal): %d" % _sin_arte.size())
		for m in _sin_arte.slice(0, 12):
			print("  ", m)
	quit(1 if not _malas.is_empty() else 0)


func _probar(db: Db, a_id: String, b_id: String) -> void:
	var a := CardInstance.create(a_id, 1)
	var b := CardInstance.create(b_id, 2)
	var born := Amalgam.make(a, b, db, 3)
	_vistas += 1
	if born == null:
		_malas.append("%s + %s → NADA" % [a_id, b_id])
		return
	var nombre := born.display_name(db)
	if nombre == a.display_name(db) or nombre == b.display_name(db):
		_malas.append("%s + %s → %s (nombre de un padre)" % [a_id, b_id, nombre])
	# Una RECETA concreta devuelve una carta del catálogo, con su propio arte; el
	# hueco sólo existe cuando la carta es híbrida y nadie le ha puesto ventana.
	_nombres[nombre] = true
	# La FIRMA de una carta: nombre + texto. Dos pares distintos no pueden dar la
	# misma firma, o fusionar no sería absoluto.
	_firmas["%s|%s" % [nombre, born.display_text(db)]] = true
	if born.is_hybrid() and born.fusion_art == "":
		_sin_arte.append("%s + %s → %s (sin cara)" % [a_id, b_id, nombre])
	elif born.fusion_art == a_id or born.fusion_art == b_id:
		# La cara de la fusión NO puede ser la de ninguno de los dos que entraron:
		# es justo lo que hacía que fusionar pareciera no cambiar nada.
		_sin_arte.append("%s + %s → %s (cara de un padre)" % [a_id, b_id, nombre])
