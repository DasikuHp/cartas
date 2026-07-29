extends TestCase
## LOS DEDOS — la economía. Lo que hay que sostener aquí es que el mazo CUESTA
## dinero cada ronda (y por eso amalgamar, que lo encoge, es la única mejora que
## además abarata), que salir sin un rasguño paga de verdad, y que la deuda es
## una deuda: crece y te cierra la tienda.


func _run(cycle: int = 1) -> RunState:
	var r := RunState.start_new(Db.load_all(), 4242, "leproso")
	r.cycle = cycle
	return r


# --- El alquiler --------------------------------------------------------------

func test_el_alquiler_lo_pagan_SOLO_las_fiadas() -> void:
	var r := _run()
	assert_eq(r.cartas_prestadas(), 3, "empiezas con tres cartas fiadas")
	assert_eq(r.alquiler(), RunState.ALQUILER_POR_CARTA * 3,
		"treinta dedos: diez por cada carta prestada")
	# Una carta COMPRADA es tuya y no paga nada.
	r.dedos = 500
	r.comprar_carta("card_zarpazo", 1)
	assert_eq(r.alquiler(), RunState.ALQUILER_POR_CARTA * 3,
		"lo que compras no engorda el alquiler")
	# Una FIADA sí.
	r.pedir_fiado(["card_zarpazo"])
	assert_eq(r.alquiler(), RunState.ALQUILER_POR_CARTA * 4,
		"cada carta fiada es un coste RECURRENTE")


func test_el_tendero_fia_como_mucho_tres() -> void:
	var r := _run()
	assert_true(not r.pedir_fiado(["card_zarpazo", "card_zarpazo", "card_zarpazo",
		"card_zarpazo"])["ok"], "cuatro no")
	assert_true(r.pedir_fiado(["card_zarpazo", "card_zarpazo", "card_zarpazo"])["ok"],
		"tres sí")
	assert_eq(r.cartas_prestadas(), 6, "y se suman a las tres del principio")


func test_el_alquiler_sube_con_la_vuelta() -> void:
	var uno := _run(1)
	var dos := _run(2)
	assert_eq(dos.alquiler(), uno.alquiler() * 2, "la vuelta 2 cuesta el doble")
	assert_true(uno.alquiler() > 0, "y hay algo que pagar")


func test_lo_que_no_pagas_se_convierte_en_deuda() -> void:
	var r := _run()
	r.dedos = 10
	var recibo := r.pagar_alquiler()
	assert_eq(int(recibo["pagado"]), 10, "paga lo que puede")
	assert_eq(r.dedos, 0, "y se queda sin nada")
	assert_eq(r.deuda, int(recibo["impagado"]), "el resto queda a deber")
	assert_true(r.deuda > 0, "y la deuda existe de verdad")


func test_la_deuda_crece_y_cierra_la_tienda() -> void:
	var r := _run()
	r.deuda = 100
	assert_true(not r.puede_comprar(), "con deuda encima no te venden nada")
	r.correr_interes()
	assert_eq(r.deuda, 150, "y encima corre el interés")


# --- El botín y la racha ------------------------------------------------------

func test_sin_que_te_toquen_pagan_el_doble() -> void:
	var tocado := _run()
	var limpio := _run()
	var a := tocado.cobrar_botin("combat", false)
	var b := limpio.cobrar_botin("combat", true)
	assert_eq(int(a["total"]), RunState.BOTIN["combat"], "que te peguen paga la base")
	assert_eq(int(b["total"]), RunState.BOTIN["combat"] * 2, "salir limpio paga el doble")


func test_la_racha_sube_y_un_solo_golpe_la_rompe() -> void:
	var r := _run()
	var totales: Array = []
	for i in 4:
		totales.append(int(r.cobrar_botin("combat", true)["total"]))
	assert_true(totales[1] > totales[0], "encadenar limpio sube la paga")
	assert_true(totales[3] >= totales[2], "y sigue subiendo hasta el tope")
	assert_eq(r.no_hit_streak, 4, "la racha cuenta los combates")
	var tocado := int(r.cobrar_botin("combat", false)["total"])
	assert_eq(tocado, RunState.BOTIN["combat"], "un golpe y vuelves a la base")
	assert_eq(r.no_hit_streak, 0, "la racha se rompe entera")


func test_la_racha_tiene_tope() -> void:
	var r := _run()
	for i in 20:
		r.cobrar_botin("combat", true)
	var ultimo := r.cobrar_botin("combat", true)
	assert_eq(float(ultimo["mult"]), RunState.NO_HIT_TOPE, "no se dispara sin fin")


func test_el_jefe_paga_mas_que_un_bicho() -> void:
	var r := _run()
	assert_true(RunState.BOTIN["boss"] > RunState.BOTIN["elite"], "jefe > élite")
	assert_true(RunState.BOTIN["elite"] > RunState.BOTIN["combat"], "élite > normal")


# --- La tienda ----------------------------------------------------------------

func test_los_precios_de_la_vuelta_dos_son_el_doble() -> void:
	var uno := _run(1)
	var dos := _run(2)
	assert_eq(uno.precio_carta(1), 50)
	assert_eq(uno.precio_carta(2), 100)
	assert_eq(uno.precio_carta(3), 150)
	assert_eq(dos.precio_carta(1), 100, "vuelta 2: 100")
	assert_eq(dos.precio_carta(2), 200, "vuelta 2: 200")
	assert_eq(dos.precio_carta(3), 300, "vuelta 2: 300")


func test_el_sello_cuesta_menos_que_un_pelda_o_dos() -> void:
	var r := _run()
	assert_true(r.precio_sello() < r.precio_carta(2), "el sello va por debajo del tier 2")
	assert_true(r.precio_sello() > r.precio_carta(1), "pero por encima del tier 1")


func test_comprar_cobra_y_mete_la_carta_en_el_mazo() -> void:
	var r := _run()
	r.dedos = 200
	var antes := r.deck.size()
	var c := r.comprar_carta("card_zarpazo", 1)
	assert_true(c["ok"], "se puede comprar")
	assert_eq(r.dedos, 150, "cobra el precio")
	assert_eq(r.deck.size(), antes + 1, "y la carta entra en el mazo")


func test_sin_dedos_no_hay_carta_salvo_prestamo() -> void:
	var r := _run()
	r.dedos = 10
	assert_eq(String(r.comprar_carta("card_zarpazo", 1)["reason"]), "sin_dedos",
		"un tier 1 no se fía")
	assert_true(r.comprar_carta("card_acometida", 2, true)["ok"],
		"un tier 2 sí: te lo llevas a deber")
	assert_eq(r.dedos, 0, "te deja seco")
	assert_eq(r.deuda, RunState.PRESTAMO[2], "y con la deuda encima")


func test_amalgamar_cierra_la_tienda() -> void:
	var r := _run()
	r.dedos = 500
	r.tienda_cerrada = true
	assert_eq(String(r.comprar_carta("card_zarpazo", 1)["reason"]), "tienda_cerrada",
		"o forjas, o compras: nunca las dos")


func test_el_sello_se_pega_a_una_carta_y_no_se_repite() -> void:
	var r := _run()
	r.dedos = 500
	var uid: int = r.deck[0].uid
	assert_true(r.comprar_sello("ceniza", uid)["ok"])
	assert_true(r.deck[0].seals.has("ceniza"), "la carta queda marcada")
	assert_eq(String(r.comprar_sello("ceniza", uid)["reason"]), "sello_repetido",
		"la misma carta no lo lleva dos veces")


func test_la_economia_sobrevive_al_guardado() -> void:
	var r := _run()
	r.dedos = 123
	r.deuda = 45
	r.no_hit_streak = 3
	var back := RunState.from_dict(r.to_dict(), r.db)
	assert_eq(back.dedos, 123)
	assert_eq(back.deuda, 45)
	assert_eq(back.no_hit_streak, 3)


func test_con_deuda_la_tienda_no_te_vende() -> void:
	# La promesa estaba escrita en `puede_comprar()` desde el principio, pero la
	# única puerta de compra que usa el juego —`take_reward`— no la consultaba: se
	# podía comprar con 40 de deuda encima. La AMALGAMA sigue abierta: no cuesta
	# dedos, cuesta la tienda.
	var db := Db.load_all()
	var run := RunState.start_new(db, 12)
	run.apply_combat_result({"victory": true, "player_hp": 50})
	run.dedos = 999
	run.deuda = 40
	var r := run.take_reward(RunState.ROUTE_CARDS, 0)
	assert_true(not r["ok"], "con deuda no se compra")
	assert_eq(r["reason"], "deuda")
	assert_true(run.take_reward(RunState.ROUTE_AMALGAM, 0)["ok"],
		"pero amalgamar sí: se paga con la tienda, no con dedos")


func test_amalgamar_cierra_la_tienda_de_verdad() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 13)
	run.apply_combat_result({"victory": true, "player_hp": 50})
	run.dedos = 999
	run.tienda_cerrada = true
	var r := run.take_reward(RunState.ROUTE_CARDS, 0)
	assert_true(not r["ok"], "con la tienda cerrada no se compra")
	assert_eq(r["reason"], "tienda_cerrada")


func test_el_embargo_no_puede_llevarse_dos_veces_la_misma_carta() -> void:
	# Tres tiradas independientes sobre el mazo entero podían repetir instancia, y
	# el segundo `erase` no encontraba nada: perdías menos cartas de las debidas.
	var db := Db.load_all()
	var run := RunState.start_new(db, 909)
	for i in 12:
		run.deck.append(CardInstance.create("card_zarpazo", 500 + i))
	var antes := run.deck.size()
	run.apply_combat_result({"victory": true, "player_hp": 40, "embargo_stacks": 3})
	assert_eq(run.deck.size(), antes - 3, "tres stacks, tres cartas menos")
	var uids := {}
	for ci in run.deck:
		assert_true(not uids.has(ci.uid), "y ninguna carta se ha duplicado")
		uids[ci.uid] = true
