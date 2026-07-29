extends TestCase
## EL CEREBRO (EnemyBrain + BrainStore) y LA ESPIRAL (ciclos de RunState).
##
## Lo que hay que poder demostrar aquí es que el bicho DECIDE mirando el combate
## —no que "a veces hace cosas distintas"—, que lo aprendido entre runs mueve de
## verdad sus pesos, y que pensar no le toca ni una carta a tu mazo.

var _uid: int = 0


func _deck(n: int = 8) -> Array:
	var out: Array = []
	for i in n:
		_uid += 1
		out.append(CardInstance.create("card_zarpazo", _uid))
	return out


func _engine(enemy_id: String, seed_val: int = 11, profile: Dictionary = {},
		character: String = "leproso") -> CombatEngine:
	var e := CombatEngine.new()
	e.character = character
	e.brain = EnemyBrain.new().setup(profile)
	e.start(Db.load_all(), RngService.create(seed_val), Combatant.create("criatura", 60),
		_deck(), [enemy_id])
	return e


## Le pone al jugador una mano concreta. El cerebro le ve las cartas, así que la
## mano es una ENTRADA de sus decisiones y hay que poder fijarla para probarlas.
func _set_hand(e: CombatEngine, template_id: String, n: int) -> void:
	e.cards.hand.clear()
	for i in n:
		_uid += 1
		e.cards.hand.append(CardInstance.create(template_id, 900 + _uid))


## Cuenta qué movimientos elige el cerebro en N tiradas sobre el mismo estado.
func _tally(e: CombatEngine, tiradas: int) -> Dictionary:
	var out: Dictionary = {}
	for i in tiradas:
		var it: Dictionary = e.brain.choose(e, e.enemies[0])
		var m := String(it.get("move", ""))
		out[m] = int(out.get(m, 0)) + 1
	return out


# --- Determinismo -------------------------------------------------------------

func test_misma_semilla_misma_secuencia() -> void:
	var a := _engine("enemy_larva_acida", 4242)
	var b := _engine("enemy_larva_acida", 4242)
	for i in 30:
		assert_eq(JSON.stringify(a.brain.choose(a, a.enemies[0])),
			JSON.stringify(b.brain.choose(b, b.enemies[0])),
			"el cerebro es determinista con la misma semilla")


func test_pensar_no_toca_el_stream_del_mazo() -> void:
	# Dos motores idénticos; a uno se le hace pensar mucho. El robo tiene que
	# salir igual: el cerebro vive en el stream "ai", no en "combat".
	var a := _engine("enemy_larva_acida", 77)
	var b := _engine("enemy_larva_acida", 77)
	for i in 40:
		b.brain.choose(b, b.enemies[0])
	a.cards.draw(3)
	b.cards.draw(3)
	for i in a.cards.hand.size():
		assert_eq(a.cards.hand[i].template_id, b.cards.hand[i].template_id,
			"pensar no te cambia las cartas que robas")


# --- Contexto: el bicho MIRA ---------------------------------------------------

func test_con_bloqueo_alto_deja_de_pegar() -> void:
	var sin_block := _engine("enemy_caracol_blindado", 5)
	var con_block := _engine("enemy_caracol_blindado", 5)
	con_block.player.block = 20
	var a := int(_tally(sin_block, 200).get("attack", 0))
	var b := int(_tally(con_block, 200).get("attack", 0))
	assert_true(b < a, "contra un escudo alto pega MENOS (%d vs %d)" % [b, a])


func test_herido_se_cura_mas() -> void:
	var sano := _engine("enemy_sanguijuela", 9)
	var herido := _engine("enemy_sanguijuela", 9)
	herido.enemies[0].hp = 4
	var a := int(_tally(sano, 200).get("heal", 0))
	var b := int(_tally(herido, 200).get("heal", 0))
	assert_true(b > a, "moribundo se cura más (%d vs %d)" % [b, a])


func test_el_especial_no_abre_la_partida() -> void:
	var e := _engine("enemy_mantis_veterana", 3)
	e.turn = 1
	var t := _tally(e, 150)
	assert_eq(int(t.get("ritual", 0)), 0, "el ritual no sale en el turno 1")
	assert_eq(int(t.get("ordeal", 0)), 0, "la ordalía tampoco")
	e.turn = 6
	var t2 := _tally(e, 150)
	assert_true(int(t2.get("ritual", 0)) > 0, "más tarde sí sale")


func test_sella_lo_que_tienes_en_la_mano() -> void:
	# El escarabajo sella ATAQUES. Con la mano llena de ataques ese sello vale oro;
	# con la mano llena de habilidades, casi nada — y el cerebro TE VE LA MANO, así
	# que la diferencia tiene que salir en las tiradas.
	var con_ataques := _engine("enemy_escarabajo", 21)
	var con_skills := _engine("enemy_escarabajo", 21)
	_set_hand(con_ataques, "card_zarpazo", 5)
	_set_hand(con_skills, "card_caparazon", 5)
	var a := int(_tally(con_ataques, 300).get("seal_cards", 0))
	var b := int(_tally(con_skills, 300).get("seal_cards", 0))
	assert_true(a > b, "sella los ataques cuando LOS TIENES en mano (%d vs %d)" % [a, b])


func test_se_cubre_cuando_vienes_cargado() -> void:
	var flojo := _engine("enemy_caracol_blindado", 8)
	var cargado := _engine("enemy_caracol_blindado", 8)
	_set_hand(flojo, "card_caparazon", 5)      # sin daño en la mano
	_set_hand(cargado, "card_zarpazo", 5)      # cinco dentelladas
	var a := int(_tally(flojo, 250).get("block", 0))
	var b := int(_tally(cargado, 250).get("block", 0))
	assert_true(b > a, "se cubre más si tu mano pega (%d vs %d)" % [b, a])


func test_el_cerrojo_no_se_gasta_en_una_mano_corta() -> void:
	var mano_corta := _engine("enemy_hongo_errante", 12)
	var mano_larga := _engine("enemy_hongo_errante", 12)
	_set_hand(mano_corta, "card_zarpazo", 2)
	_set_hand(mano_larga, "card_zarpazo", 7)
	var a := int(_tally(mano_corta, 250).get("apply_power", 0))
	var b := int(_tally(mano_larga, 250).get("apply_power", 0))
	assert_true(b > a, "limitar a tres cartas al que sólo tiene dos no sirve (%d vs %d)" % [b, a])


## La intención se decide con la mano YA repartida. Antes se elegía al acabar el
## turno enemigo, con tu mano descartada: el bicho decidía a ciegas y todo el
## "te ve las cartas" era mentira. Este test lo sujeta.
func test_decide_con_la_mano_repartida_no_a_ciegas() -> void:
	var e := _engine("enemy_escarabajo", 66)
	assert_true(e.cards.hand.size() > 0, "el turno arranca con mano")
	# Se cierra el turno con una mano de puros ataques: al empezar el siguiente el
	# bicho tiene que haber elegido MIRÁNDOLA, no con la mano vacía del descarte.
	var vistas: Dictionary = {}
	for i in 12:
		_set_hand(e, "card_zarpazo", 6)
		e.end_turn()
		if e.phase != CombatEngine.Phase.PLAYER_MAIN:
			break
		var m := String(e.enemies[0].current_intent.get("move", ""))
		vistas[m] = int(vistas.get(m, 0)) + 1
	assert_true(int(vistas.get("seal_cards", 0)) > 0,
		"contra una mano de ataques acaba sellando los ataques")


func test_lo_sellado_no_cuenta_como_carta_usable() -> void:
	var libre := _engine("enemy_escarabajo", 71)
	var sellado := _engine("enemy_escarabajo", 71)
	_set_hand(libre, "card_zarpazo", 5)
	_set_hand(sellado, "card_zarpazo", 5)
	sellado.player.add_power(sellado, "sello_ataque", 2)
	var a := int(_tally(libre, 250).get("seal_cards", 0))
	var b := int(_tally(sellado, 250).get("seal_cards", 0))
	assert_true(b < a, "no vuelve a sellar lo que ya está sellado (%d vs %d)" % [b, a])


# --- Contras escritas por personaje --------------------------------------------

func test_cada_mano_tiene_su_contra_escrita() -> void:
	# Al mago se le rompe la cadena con el cerrojo; al leproso no tanto. Misma
	# criatura, mismo estado de combate: sólo cambia con quién juegas.
	var vs_mago := _engine("enemy_hongo_errante", 33, {}, "mago")
	var vs_leproso := _engine("enemy_hongo_errante", 33, {}, "leproso")
	_set_hand(vs_mago, "card_zarpazo", 6)
	_set_hand(vs_leproso, "card_zarpazo", 6)
	var a := int(_tally(vs_mago, 300).get("apply_power", 0))
	var b := int(_tally(vs_leproso, 300).get("apply_power", 0))
	assert_true(a > b, "el cerrojo es la contra del mago, no la del leproso (%d vs %d)" % [a, b])


# --- Memoria entre runs --------------------------------------------------------

func test_lo_que_dolio_se_repite_mas() -> void:
	var base := _tally(_engine("enemy_larva_acida", 31), 300)
	# Memoria donde pegar dolió mucho más que envenenar.
	var perfil := {"tacticas": {"attack": 30.0, "apply_power:pudredumbre": 2.0,
		"ritual": 2.0}}
	var con_memoria := _tally(_engine("enemy_larva_acida", 31, perfil), 300)
	assert_true(int(con_memoria.get("attack", 0)) > int(base.get("attack", 0)),
		"lo que funcionó se repite más (%d vs %d)"
			% [int(con_memoria.get("attack", 0)), int(base.get("attack", 0))])


## EL CEREBRO ES UNO: lo que aprende contra un bicho lo hereda otro distinto que
## sepa usar la misma táctica. Este es el test que sostiene todo el diseño.
func test_la_leccion_se_hereda_entre_bichos() -> void:
	# El caracol nunca ha aparecido en la memoria, pero SABE sellar. Si sellar te
	# hizo daño (lo aprendió el escarabajo), el caracol también lo prioriza.
	var sin_memoria := _engine("enemy_caracol_blindado", 44)
	var perfil := {"tacticas": {"seal_cards:skill": 40.0, "attack": 2.0,
		"block": 2.0, "apply_power:thorns": 2.0}}
	var con_memoria := _engine("enemy_caracol_blindado", 44, perfil)
	_set_hand(sin_memoria, "card_caparazon", 5)
	_set_hand(con_memoria, "card_caparazon", 5)
	var a := int(_tally(sin_memoria, 300).get("seal_cards", 0))
	var b := int(_tally(con_memoria, 300).get("seal_cards", 0))
	assert_true(b > a, "la lección de un bicho la usa otro (%d vs %d)" % [b, a])


func test_lo_que_te_mato_pesa_mas() -> void:
	var normal := _engine("enemy_larva_acida", 55)
	var rencoroso := _engine("enemy_larva_acida", 55, {"muertes": {"attack": 3}})
	var a := int(_tally(normal, 300).get("attack", 0))
	var b := int(_tally(rencoroso, 300).get("attack", 0))
	assert_true(b > a, "lo que ya te remató se repite más (%d vs %d)" % [b, a])


func test_el_store_digiere_y_promedia_lento() -> void:
	var data := BrainStore.empty()
	BrainStore.digest(data, "leproso", {"tacticas": {"attack": 10.0},
		"ataques": 5, "skills": 2, "bloqueo_medio": 4.0})
	var prof := BrainStore.profile_for(data, "leproso")
	assert_eq(int(prof["combates"]), 1, "cuenta el combate")
	assert_eq(int(prof["cartas_ataque"]), 5, "y qué jugaste")
	assert_eq(int(float(prof["tacticas"]["attack"])), 10, "el primer dato entra tal cual")
	# Un combate en el que esa misma táctica no dolió NADA: la media apenas se
	# mueve. Ese es el "aprende lento" pedido.
	BrainStore.digest(data, "leproso", {"tacticas": {"attack": 0.0},
		"ataques": 0, "skills": 0, "bloqueo_medio": 0.0})
	var d2 := float(BrainStore.profile_for(data, "leproso")["tacticas"]["attack"])
	assert_true(d2 > 8.0 and d2 < 10.0, "media móvil lenta (α=0.08): %f" % d2)


func test_la_muerte_se_cuenta_no_se_promedia() -> void:
	var data := BrainStore.empty()
	for i in 2:
		BrainStore.digest(data, "mago", {"tacticas": {}, "muerto_por": "ritual"})
	assert_eq(int(BrainStore.profile_for(data, "mago")["muertes"]["ritual"]), 2,
		"cada muerte suma; el rencor no se diluye")


func test_perfiles_separados_por_personaje() -> void:
	var data := BrainStore.empty()
	BrainStore.digest(data, "mago", {"tacticas": {}, "ataques": 7, "skills": 1})
	assert_eq(int(BrainStore.profile_for(data, "mago")["cartas_ataque"]), 7)
	assert_eq(int(BrainStore.profile_for(data, "burgues")["cartas_ataque"]), 0,
		"el bestiario aprende a cazar a CADA mano por separado")


# --- La espiral ---------------------------------------------------------------

func _run() -> RunState:
	return RunState.start_new(Db.load_all(), 20260728, "leproso")


func test_ganar_no_acaba_la_run_da_otra_vuelta() -> void:
	var r := _run()
	r.encounter_index = r.db.encounters().size()
	assert_true(r.is_complete(), "el acto está cerrado")
	assert_true(not r.defeated, "pero no has muerto")
	var mazo := r.deck.size()
	r.advance_cycle()
	assert_eq(r.cycle, 2, "otra vuelta")
	assert_eq(r.encounter_index, 0, "el mapa vuelve a empezar")
	assert_eq(r.deck.size(), mazo, "con TU mazo, no con uno nuevo")
	assert_true(not r.is_complete(), "y hay camino por delante")


func test_cada_vuelta_estrena_una_regla() -> void:
	var r := _run()
	assert_eq(r.cycle_rules().size(), 0, "la primera vuelta va limpia")
	for i in RunState.CYCLE_RULES.size():
		r.advance_cycle()
		assert_eq(r.cycle_rules().size(), i + 1, "una regla nueva por vuelta")
	assert_eq(r.hostility(), 0, "mientras haya reglas, los bichos no inflan")
	r.advance_cycle()
	assert_eq(r.hostility(), 1, "agotadas las reglas, empieza la hostilidad")


func test_las_reglas_llegan_al_combate() -> void:
	var r := _run()
	for i in 4:
		r.advance_cycle()          # vuelta 5: las cuatro reglas puestas
	var e := r.make_combat()
	assert_true(e.player.power_stacks("ordalia") > 0, "LA VIGILIA: entras con la prueba")
	assert_true(e.player.power_stacks("sello_ataque")
		+ e.player.power_stacks("sello_guardia") > 0, "LA MORDAZA: entras sellado")
	assert_eq(int(e.modifiers["robo_menos"]), 1, "LA USURA: robas una menos")


func test_la_primera_vuelta_perdona() -> void:
	var r := _run()
	var e1 := r.make_combat()
	var plena: int = e1.enemies[0].template.max_hp
	assert_true(e1.enemies[0].max_hp < plena, "en la vuelta 1 los bichos vienen tocados")
	r.advance_cycle()
	var e2 := r.make_combat()
	assert_eq(e2.enemies[0].max_hp, e2.enemies[0].template.max_hp,
		"de la vuelta 2 en adelante, vida completa")


func test_la_vuelta_se_guarda() -> void:
	var r := _run()
	r.advance_cycle()
	r.advance_cycle()
	var vuelta := RunState.from_dict(r.to_dict(), r.db)
	assert_eq(vuelta.cycle, 3, "la espiral sobrevive al guardado")
