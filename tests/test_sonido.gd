extends TestCase
## EL JUEGO NO PUEDE QUEDARSE MUDO. Dos invariantes que fallaban en silencio:
##
##   1. Toda clave que el código PIDE tiene que existir en el banco. Un
##      `Sfx.play("clave_que_no_existe")` no lanza ningún error: simplemente no
##      suena, y eso no se descubre jugando salvo por ausencia.
##   2. Toda clave del banco tiene que resolver a un fichero que EXISTE en disco.
##      El banco lista candidatos por orden y se queda con el primero presente;
##      si ninguno está, la clave está muerta.
##
## Las claves se sacan leyendo el propio código fuente, así que añadir un
## `Sfx.play(...)` nuevo sin sonido rompe este test al momento.

const FUENTES := ["res://src", "res://scripts"]


func test_toda_clave_pedida_existe_en_el_banco() -> void:
	var pedidas := _claves_en_codigo()
	assert_true(pedidas.size() > 20, "se han encontrado las llamadas del código")
	var huerfanas: Array = []
	for k in pedidas:
		if not Sfx.BANK.has(k):
			huerfanas.append(k)
	assert_eq(huerfanas, [], "hay claves que el código pide y el banco no tiene")


func test_toda_clave_del_banco_suena() -> void:
	var mudas: Array = []
	for k in Sfx.BANK:
		var suena := false
		for cand in Sfx.BANK[k] as Array:
			if ResourceLoader.exists(String(cand)):
				suena = true
				break
		if not suena:
			mudas.append(k)
	assert_eq(mudas, [], "hay claves del banco sin un solo fichero en disco")


func test_el_tono_fijo_solo_apunta_a_claves_reales() -> void:
	var sueltas: Array = []
	for k in Sfx.PITCH:
		if not Sfx.BANK.has(k):
			sueltas.append(k)
	assert_eq(sueltas, [], "PITCH apunta a claves que no existen")
	for k in Sfx.GAIN:
		if not Sfx.BANK.has(k):
			sueltas.append(k)
	assert_eq(sueltas, [], "GAIN apunta a claves que no existen")


## Rasca los `Sfx.play("...")` literales del código. Las claves compuestas en
## tiempo de ejecución (`"cast_" + familia`) se comprueban aparte, abajo.
func _claves_en_codigo() -> Array:
	var out: Array = []
	for raiz in FUENTES:
		_rascar(raiz, out)
	return out


func _rascar(ruta: String, out: Array) -> void:
	var dir := DirAccess.open(ruta)
	if dir == null:
		return
	dir.list_dir_begin()
	var nombre := dir.get_next()
	while nombre != "":
		var completa := ruta + "/" + nombre
		if dir.current_is_dir():
			_rascar(completa, out)
		elif nombre.ends_with(".gd"):
			var f := FileAccess.open(completa, FileAccess.READ)
			if f != null:
				_extraer(f.get_as_text(), out)
		nombre = dir.get_next()
	dir.list_dir_end()


func _extraer(texto: String, out: Array) -> void:
	var marca := "Sfx.play(\""
	var i := texto.find(marca)
	while i >= 0:
		var desde := i + marca.length()
		var hasta := texto.find("\"", desde)
		if hasta > desde:
			var clave := texto.substr(desde, hasta - desde)
			# Las que se componen en ejecución acaban en "_" en el literal.
			if not clave.ends_with("_") and not out.has(clave):
				out.append(clave)
		i = texto.find(marca, desde)


func test_las_claves_compuestas_en_ejecucion_tambien_suenan() -> void:
	# `combat_screen` monta "cast_" + el elemento de la carta, y el director hace
	# lo mismo con los impactos. Como no son literales, el rascado no las ve.
	var mudas: Array = []
	for elem in CombatEngine.ELEMENTOS:
		for prefijo in ["cast_", "impacto_"]:
			var k: String = prefijo + String(elem)
			if not Sfx.BANK.has(k):
				mudas.append(k)
	for fam in ["fauces", "caparazon", "glandulas", "membranas",
			"contrato", "patrimonio", "interes", "influencia"]:
		if not Sfx.BANK.has("fam_" + fam):
			mudas.append("fam_" + fam)
	assert_eq(mudas, [], "faltan claves compuestas en el banco")
