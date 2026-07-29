extends TestCase
## LAS TRES MECÁNICAS PROPIAS (29 jul). Una por mazo, y cada una hace algo que
## las otras dos no pueden hacer — no son el mismo golpe con otro número.
##
##   LEPROSO   paga con TECHO de vida. No es daño: no rompe la racha de no-hit.
##   MAGO      marca sus golpes con un elemento; el que coincide con la grieta
##             del bicho ATRAVIESA el bloqueo.
##   BURGUÉS   tira moneda al pegar y al pagar, y TRASPASA su deuda al enemigo.

var _uid: int = 0


func _deck(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		_uid += 1
		out.append(CardInstance.create(String(id), _uid))
	return out


func _engine(ids: Array, quien: String = "leproso", enemigo: String = "enemy_escarabajo",
		semilla: int = 4) -> CombatEngine:
	var e := CombatEngine.new()
	e.character = quien
	e.start(Db.load_all(), RngService.create(semilla),
		Combatant.create("Simbionte", 60), _deck(ids), [enemigo])
	return e


func _en_mano(e: CombatEngine, tid: String) -> CardInstance:
	for ci in e.cards.hand:
		if ci.template_id == tid:
			return ci
	return null


# --- LEPROSO ------------------------------------------------------------------

func test_pagar_con_techo_no_es_daño_y_no_rompe_la_racha() -> void:
	var e := _engine(["card_vaho", "card_caparazon", "card_caparazon",
		"card_caparazon", "card_caparazon"])
	var c := _en_mano(e, "card_vaho")
	assert_ne(c, null, "el Vaho entra en la mano de salida")
	var techo: int = e.player.max_hp
	var golpes := [0]
	e.bus.subscribe("damage_dealt", func(p):
		if p.get("target") == e.player:
			golpes[0] += 1)
	e.bus.subscribe("hp_lost", func(p):
		if p.get("target") == e.player:
			golpes[0] += 1)
	assert_true(e.play_card(c, e.enemies[0]))
	assert_eq(e.player.max_hp, techo - 3, "el techo baja, y baja permanente")
	assert_eq(golpes[0], 0, "pagar con techo NO cuenta como recibir daño")
	assert_true(e.result()["sin_dano"], "así que la racha de no-hit sigue viva")


func test_el_techo_arrastra_la_vida_si_se_queda_por_encima() -> void:
	var e := _engine(["card_vaho", "card_caparazon", "card_caparazon",
		"card_caparazon", "card_caparazon"])
	e.player.max_hp = 10
	e.player.hp = 10
	assert_true(e.play_card(_en_mano(e, "card_vaho"), e.enemies[0]))
	assert_eq(e.player.max_hp, 7)
	assert_eq(e.player.hp, 7, "la vida actual no puede quedar por encima del techo")


# --- MAGO ---------------------------------------------------------------------

func test_el_elemento_de_la_grieta_atraviesa_el_bloqueo() -> void:
	var e := _engine(["card_chispazo", "card_muro_escarcha", "card_muro_escarcha",
		"card_muro_escarcha", "card_muro_escarcha"], "mago")
	var bicho: CombatEngine.EnemyUnit = e.enemies[0]
	bicho.elemento = "fuego"                    # Chispazo es fuego
	bicho.gain_block(50)
	var hp: int = bicho.hp
	assert_true(e.play_card(_en_mano(e, "card_chispazo"), bicho))
	assert_eq(bicho.hp, hp - 6, "el fuego pasa por la coraza como si no estuviera")
	assert_eq(bicho.block, 50, "y el bloqueo ni se entera: no se gasta")


func test_el_elemento_equivocado_se_come_el_bloqueo() -> void:
	var e := _engine(["card_chispazo", "card_muro_escarcha", "card_muro_escarcha",
		"card_muro_escarcha", "card_muro_escarcha"], "mago")
	var bicho: CombatEngine.EnemyUnit = e.enemies[0]
	bicho.elemento = "escarcha"                 # su grieta NO es el fuego
	bicho.gain_block(50)
	var hp: int = bicho.hp
	assert_true(e.play_card(_en_mano(e, "card_chispazo"), bicho))
	assert_eq(bicho.hp, hp, "sin la grieta, el golpe muere en la coraza")
	assert_eq(bicho.block, 44, "y se lo come del bloqueo")


func test_cada_bicho_nace_con_una_grieta() -> void:
	var e := _engine(["card_chispazo"], "mago")
	assert_true(CombatEngine.ELEMENTOS.has(e.enemies[0].elemento),
		"todo lo que respira teme a UN elemento de los cuatro")


# --- BURGUÉS ------------------------------------------------------------------

func test_la_moneda_salta_en_cada_ataque_y_la_cruz_endeuda() -> void:
	# La moneda es el idioma del mazo: no hace falta fusionar nada ni llevar una
	# carta concreta — se tira al pegar, desde el turno 1.
	var e := _engine(["card_letra_cambio", "card_letra_cambio", "card_aval",
		"card_aval", "card_aval"], "burgues")
	var tiradas := [0]
	e.bus.subscribe("flip_resolved", func(_p): tiradas[0] += 1)
	var hp: int = e.enemies[0].hp
	assert_true(e.play_card(_en_mano(e, "card_letra_cambio"), e.enemies[0]))
	assert_eq(tiradas[0], 1, "cada ataque tira")
	var pegado: int = hp - e.enemies[0].hp
	# Cara dobla el golpe; cruz lo deja igual y te apunta un punto de deuda.
	if pegado == 12:
		assert_eq(e.player.power_stacks("deuda"), 0, "cara: doble y sin factura")
	else:
		assert_eq(pegado, 6, "cruz: el golpe de siempre")
		assert_eq(e.player.power_stacks("deuda"), 1, "cruz: y un punto de deuda")


func test_los_otros_dos_mazos_no_tiran_moneda() -> void:
	var e := _engine(["card_zarpazo", "card_caparazon", "card_caparazon",
		"card_caparazon", "card_caparazon"])
	var tiradas := [0]
	e.bus.subscribe("flip_resolved", func(_p): tiradas[0] += 1)
	assert_true(e.play_card(_en_mano(e, "card_zarpazo"), e.enemies[0]))
	assert_eq(tiradas[0], 0, "la moneda es SUYA: el leproso no la lleva encima")


func test_la_hipoteca_traspasa_la_deuda_y_le_come_a_el() -> void:
	var e := _engine(["card_rescate", "card_aval", "card_aval", "card_aval",
		"card_aval"], "burgues")
	e.player.add_power(e, "deuda", 5)
	var bicho: CombatEngine.EnemyUnit = e.enemies[0]
	var hp: int = bicho.hp
	assert_true(e.play_card(_en_mano(e, "card_rescate"), bicho))
	assert_eq(e.player.power_stacks("deuda"), 0, "la deuda deja de ser tuya")
	assert_eq(bicho.power_stacks("hipoteca"), 5, "y pasa a ser suya, entera")
	# Y muerde al cerrar SU turno, como la deuda mordía al cerrar el tuyo.
	e.end_turn()
	assert_true(bicho.hp < hp, "la hipoteca le come al acabar su turno")


func test_sin_deuda_no_hay_nada_que_traspasar() -> void:
	var e := _engine(["card_rescate", "card_aval", "card_aval", "card_aval",
		"card_aval"], "burgues")
	assert_true(e.play_card(_en_mano(e, "card_rescate"), e.enemies[0]))
	assert_eq(e.enemies[0].power_stacks("hipoteca"), 0,
		"traspasar cero es no traspasar: la carta sigue dando su bloqueo")
	assert_eq(e.player.block, 14)


func test_el_techo_pagado_sale_del_combate_y_se_queda_pagado() -> void:
	# Lo que se paga con TECHO es permanente, y el Combatant del combate muere al
	# acabar: si el máximo no viajara de vuelta a la run, la carta más cara del
	# leproso saldría gratis en cuanto empezara el combate siguiente.
	var db := Db.load_all()
	var run := RunState.start_new(db, 31, "leproso")
	var techo := run.player_max_hp
	var e := run.make_combat()
	e.player.max_hp = techo - 6          # como si hubieras pagado dos cartas caras
	e.player.hp = mini(e.player.hp, e.player.max_hp)
	run.apply_combat_result(e.result())
	assert_eq(run.player_max_hp, techo - 6, "la run se queda con el techo pagado")
	assert_true(run.player_hp <= run.player_max_hp, "y la vida no se sale del techo")
	# Y el combate siguiente arranca ya con el techo bajado, no con el de fábrica.
	assert_eq(run.make_combat().player.max_hp, techo - 6,
		"el combate siguiente hereda lo pagado")


func test_si_el_bicho_muere_la_hipoteca_no_te_borra_la_deuda() -> void:
	# Antes eran dos acciones sueltas: ponerle la hipoteca y quitarte la deuda. Si
	# el bicho moría con los golpes de la misma carta, la primera fizzlaba por
	# objetivo muerto y la segunda se ejecutaba igual — te borraba la deuda entera
	# GRATIS. Ahora es una sola acción: o las dos cosas, o ninguna.
	var e := _engine(["card_rescate", "card_aval", "card_aval", "card_aval",
		"card_aval"], "burgues")
	e.player.add_power(e, "deuda", 7)
	var bicho: CombatEngine.EnemyUnit = e.enemies[0]
	# Se prueba la ACCIÓN directamente: la puerta de objetivo de `play_card` no
	# deja apuntar a un muerto, pero un multigolpe SÍ puede matarlo entre el
	# primer impacto y el traspaso, que es el caso real que rompía.
	bicho.hp = 0
	e.queue.enqueue(Actions.traspasar_deuda(e.player, bicho))
	e.queue.resolve_all(e)
	assert_eq(e.player.power_stacks("deuda"), 7,
		"la deuda sigue siendo tuya: no hay a quién colgársela")
	assert_eq(bicho.power_stacks("hipoteca"), 0, "y el cadáver no la lleva")
	# Y con el bicho vivo, el traspaso sí ocurre entero.
	bicho.hp = 20
	e.queue.enqueue(Actions.traspasar_deuda(e.player, bicho))
	e.queue.resolve_all(e)
	assert_eq(e.player.power_stacks("deuda"), 0, "vivo: te la quitas")
	assert_eq(bicho.power_stacks("hipoteca"), 7, "y la lleva él entera")


func test_la_moneda_tambien_dobla_el_bote_diferido() -> void:
	# El bote de DOBLE O NADA se cobra DESPUÉS, cuando el multiplicador de la
	# carta ya se restauró: sin llevárselo dentro, el burgués pagaba el castigo de
	# la cruz pero no cobraba nunca el premio de la cara en sus cartas de tirada.
	var e := _engine(["card_a_doble_o_nada", "card_aval", "card_aval", "card_aval",
		"card_aval"], "burgues")
	var c := _en_mano(e, "card_a_doble_o_nada")
	assert_ne(c, null, "la carta de tirada entra en la mano")
	assert_true(e.play_card(c, e.enemies[0]))
	if e.pending_double.is_empty():
		return                       # la tirada salió cruz: no hay bote que cobrar
	var guardado := float(e.pending_double.get("moneda", -1.0))
	assert_true(guardado > 0.0, "el bote guarda el multiplicador de la moneda")
	var hp: int = e.enemies[0].hp
	e.double_collect()
	var pegado: int = hp - e.enemies[0].hp
	assert_true(pegado > 0, "el bote pega")
	# Con cara en la moneda pega el doble; con cruz, lo de siempre.
	assert_eq(pegado % 6, 0, "y pega un múltiplo del golpe base")
