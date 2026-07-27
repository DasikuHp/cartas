extends TestCase
## LA ESCALERA (`src/core/rung.gd`). Lo que hay que blindar aquí no son los números
## sueltos, son las cuatro reglas de diseño que el usuario fijó y que es fácil
## romper sin darse cuenta al tocar la aritmética:
##
##   1. Mezclar rangos distintos da MEDIO peldaño; igual con igual da uno entero.
##   2. Una fusión nunca devuelve menos rango del que metiste.
##   3. La DIRECCIÓN cambia la carta: 1+2 y 2+1 son entradas distintas, y eso vale
##      para cualquier par, subtiers incluidos.
##   4. El lado negativo es el mismo espejo, con subtiers igual que arriba.


func test_igual_con_igual_sube_un_peldano_entero() -> void:
	assert_eq(Rung.ascenso(1.0, 1.0), 2.0, "t1+t1 sube entero")
	assert_eq(Rung.ascenso(2.0, 2.0), 3.0)
	assert_eq(Rung.ascenso(3.0, 3.0), 4.0)
	assert_true(not Rung.is_subtier(Rung.ascenso(1.0, 1.0)),
		"quedarse en tu rango deja un peldaño ENTERO, no medio")


func test_mezclar_rangos_da_medio_peldano() -> void:
	assert_eq(Rung.ascenso(1.0, 2.0), 2.5, "mezclar da medio por encima del mejor")
	assert_eq(Rung.ascenso(2.0, 3.0), 3.5)
	assert_eq(Rung.ascenso(1.0, 3.0), 3.5, "cuenta el MEJOR padre, no la distancia")
	assert_true(Rung.is_subtier(Rung.ascenso(1.0, 2.0)),
		"mezclar deja media escalera colgando: eso es un subtier")


func test_mezclar_da_mas_que_quedarse_en_tu_rango() -> void:
	# La regla que hace que mezclar merezca la pena. Si esto se invierte, nadie
	# volvería a mezclar y los subtiers serían contenido muerto.
	assert_true(Rung.ascenso(1.0, 2.0) > Rung.ascenso(1.0, 1.0),
		"mezclar hacia arriba paga más que fundir dos iguales de abajo")


func test_una_fusion_nunca_devuelve_menos_de_lo_que_metiste() -> void:
	for pair in [[1.0, 1.0], [1.0, 2.0], [2.0, 1.0], [3.0, 1.5], [2.5, 2.5]]:
		var r := Rung.ascenso(pair[0], pair[1])
		assert_true(r > maxf(pair[0], pair[1]),
			"%s+%s dio %s, que no está por encima de sus padres" % [pair[0], pair[1], r])


func test_la_direccion_cambia_la_carta() -> void:
	# El usuario fue explícito: "juntar tier 1 + tier 2 es un resultado diferente que
	# tier 2 + tier 1, y así recurrentemente".
	assert_ne(Rung.key("ascenso", 1.0, 2.0, "fauces"),
		Rung.key("ascenso", 2.0, 1.0, "fauces"),
		"1+2 y 2+1 tienen que ser entradas DISTINTAS de la tabla")
	# Y "recurrentemente" incluye los subtiers:
	assert_ne(Rung.key("ascenso", 2.5, 3.0, "fauces"),
		Rung.key("ascenso", 3.0, 2.5, "fauces"),
		"la dirección también manda entre subtiers")
	# El peldaño al que caen SÍ es el mismo: lo que cambia es qué carta sale de él.
	assert_eq(Rung.ascenso(1.0, 2.0), Rung.ascenso(2.0, 1.0),
		"la dirección elige carta, no altura")


func test_el_pelda_o_manda_y_la_familia_solo_elige_sabor() -> void:
	var a := Rung.key("ascenso", 1.0, 1.0, "fauces")
	var b := Rung.key("ascenso", 1.0, 1.0, "glandulas")
	assert_ne(a, b, "la familia elige CUÁL de las cartas del peldaño sale")
	assert_eq(Rung.rung_key("ascenso", 1.0, 1.0), "ascenso/1+1",
		"y el peldaño a secas es a lo que se cae si esa familia no tiene carta escrita")


func test_el_lado_negativo_es_el_mismo_espejo() -> void:
	assert_eq(Rung.aberracion(1.0, 1.0), -2.0, "misma altura, signo contrario")
	assert_eq(Rung.aberracion(1.0, 2.0), -2.5, "y con sus subtiers")
	assert_true(Rung.is_subtier(Rung.aberracion(1.0, 2.0)))
	# Fundir dos negativas baja peldaño, que es la puerta de entrada "a propósito".
	assert_eq(Rung.aberracion(-2.0, -2.0), -3.0, "dos negativas bajan un entero")
	assert_eq(Rung.aberracion(-2.0, -3.0), -3.5, "y mezclarlas, medio")


func test_la_magnitud_ignora_el_signo() -> void:
	# Lo que pesa es el RANGO, no de qué lado de la escalera viene. Si esto no fuera
	# así, fundir 2 con −2 se leería como "rangos distintos" y daría medio peldaño.
	assert_eq(Rung.step(2.0, -2.0), Rung.STEP_SAME)
	assert_eq(Rung.magnitude(2.0, -2.0), 3.0)


func test_las_maldiciones_son_cuatro_y_las_cobra_solo_el_lado_negro() -> void:
	assert_eq(Rung.curse_count(3.0), 0, "el lado limpio no cobra nada")
	assert_eq(Rung.curse_count(-2.0), 1)
	assert_eq(Rung.curse_count(-3.0), 2)
	assert_eq(Rung.curse_count(-4.0), 3)
	assert_eq(Rung.curse_count(-5.0), Rung.MAX_CURSES)
	assert_eq(Rung.curse_count(-9.0), Rung.MAX_CURSES, "cuatro es el tope: no hay más con qué cobrar")
	# Un subtier no cuesta una maldición entera: pasarte a medias no se paga entero.
	assert_eq(Rung.curse_count(-2.5), Rung.curse_count(-2.0),
		"−2,5 no cobra más que −2")


func test_las_etiquetas_son_estables_para_las_claves() -> void:
	# Van dentro de claves de JSON: un "2.0" o un "2,5" romperían la tabla en silencio.
	assert_eq(Rung.label(1.0), "1")
	assert_eq(Rung.label(2.5), "2.5")
	assert_eq(Rung.label(-3.0), "-3")
	assert_eq(Rung.label(-2.5), "-2.5")
	# En pantalla sí se escribe con coma, que es como se escribe en español.
	assert_eq(Rung.display(2.5), "2,5")


func test_el_vestigio_siempre_cae_al_suelo() -> void:
	# Es la salida limpia y pobre: no importa de qué altura vengas, lo que queda es
	# un rastro. Si escalara, dejaría de ser la opción humilde del tenedor.
	assert_eq(Rung.vestigio(1.0, 1.0), Rung.VESTIGIO_RUNG)
	assert_eq(Rung.vestigio(4.0, 3.5), Rung.VESTIGIO_RUNG)
	assert_eq(Rung.curse_count(Rung.vestigio(4.0, 3.5)), 0, "y nunca cobra maldición")


func test_la_escalera_no_tiene_techo() -> void:
	# El tope se quitó a propósito. Diez fusiones seguidas de igual con igual tienen
	# que seguir subiendo, no atascarse en un máximo.
	var t := 1.0
	for i in 10:
		t = Rung.ascenso(t, t)
	assert_true(t > 10.0, "la escalera se atascó en %s" % t)
