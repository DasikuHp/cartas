extends TestCase
## LA PRUEBA DE HUMO: partidas ENTERAS de los tres personajes, jugadas de verdad
## por un mono determinista. No comprueba que se juegue bien —comprueba que el
## juego LLEGA AL FINAL sin atascarse, sin números imposibles y sin perder cartas
## por el camino.
##
## Es la red que ninguna prueba de unidad da: cada mecánica por separado puede
## estar bien y aun así el bucle completo colgarse en el turno 40 porque un
## estado no decae, una carta no vuelve al mazo o el motor se queda esperando.
##
## Todo sale del RNG con semilla, así que un fallo aquí se reproduce siempre.

const TURNOS_MAX := 60          # un combate que pase de aquí está atascado


func test_los_tres_personajes_terminan_su_acto() -> void:
	for quien in ["leproso", "burgues", "mago"]:
		_jugar_acto(String(quien), 20260729)


func test_la_espiral_da_otra_vuelta_sin_romperse() -> void:
	# Ganar no acaba nada: la vuelta 2 arranca con las reglas encima. Que el mazo
	# y la vida sobrevivan al cambio de vuelta es lo que se comprueba aquí.
	var db := Db.load_all()
	var run := RunState.start_new(db, 555, "mago")
	run.player_hp = run.player_max_hp
	_correr_hasta_el_final(run, db)
	assert_true(run.is_complete() or run.defeated, "el acto se cierra de un modo u otro")
	if run.defeated:
		return
	var cartas_antes := run.deck.size()
	run.advance_cycle()
	assert_eq(run.cycle, 2, "la espiral avanza")
	assert_eq(run.deck.size(), cartas_antes, "y el mazo cruza entero")
	assert_true(run.player_hp > 0, "y sigues vivo al otro lado")


## Juega el acto entero de un personaje: combates, botín y descansos.
func _jugar_acto(quien: String, semilla: int) -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, semilla, quien)
	var cartas_iniciales := run.deck.size()
	assert_eq(run.alquiler(), 30, "%s: arranca con tres cartas fiadas" % quien)
	_correr_hasta_el_final(run, db)
	assert_true(run.is_complete() or run.defeated,
		"%s: el acto termina (ganado o muerto), no se queda a medias" % quien)
	assert_true(run.deck.size() >= cartas_iniciales - 3,
		"%s: el mazo no se evapora por el camino" % quien)
	assert_true(run.player_max_hp > 0, "%s: el techo de vida nunca llega a cero" % quien)
	assert_true(run.dedos >= 0, "%s: los dedos no se van a negativo" % quien)


func _correr_hasta_el_final(run: RunState, db: Db) -> void:
	var guardia := 0
	while not run.is_complete() and not run.defeated and guardia < 40:
		guardia += 1
		var nodo := run.current_encounter()
		match String(nodo.get("type", "")):
			"rest":
				run.resolve_rest()
			_:
				var r := _pelear(run, db)
				if r.get("defeat", false):
					run.defeated = true
					return
				run.cobrar_botin(String(nodo.get("type", "combat")),
					bool(r.get("no_hit", false)))
				run.correr_interes()
				run.pagar_alquiler()
				run.apply_combat_result(r)
				_gastar_el_botin(run)
	assert_true(guardia < 40, "el acto no se queda dando vueltas")


## Un combate de verdad, jugado a lo bruto: se tira todo lo que se pueda pagar,
## contra el primer bicho vivo, y se cierra el turno. Sin estrategia: lo que se
## prueba es el motor, no al jugador.
func _pelear(run: RunState, db: Db) -> Dictionary:
	var e := run.make_combat()
	var turnos := 0
	while e.phase == CombatEngine.Phase.PLAYER_MAIN and turnos < TURNOS_MAX:
		var jugo := false
		for ci in e.cards.hand.duplicate():
			var objetivo = null
			for enemigo in e.enemies:
				if enemigo.is_alive():
					objetivo = enemigo
					break
			if objetivo == null:
				break
			if e.play_card(ci, objetivo):
				jugo = true
				# La tirada diferida bloquea el turno hasta que se cobra.
				if not e.pending_double.is_empty():
					e.double_collect()
				break
		if not jugo:
			e.end_turn()
			turnos += 1
	assert_true(turnos < TURNOS_MAX, "el combate no se atasca")
	assert_true(e.phase == CombatEngine.Phase.VICTORY
		or e.phase == CombatEngine.Phase.DEFEAT, "el combate se resuelve")
	# Y las cartas robadas por el bestiario vuelven SIEMPRE: el mazo que sale del
	# combate tiene que tener las mismas cartas que entró.
	assert_eq(e.cards.total_cards(), run.deck.size(),
		"ninguna carta se queda dentro del combate")
	return e.result()


## Se compra lo que se pueda y, si toca amalgama, se fusiona: así el bucle prueba
## también la tienda y la cámara, que es donde vive la mitad de las decisiones.
func _gastar_el_botin(run: RunState) -> void:
	var vueltas := 0
	while run.has_rewards() and vueltas < 6:
		vueltas += 1
		var rutas := run.reward_routes()
		var cartas: Array = rutas.get(RunState.ROUTE_CARDS, [])
		if not cartas.is_empty():
			var precio := run.precio_carta(
				run.db.card(String((cartas[0] as Dictionary)["id"])).tier)
			if run.dedos >= precio:
				run.dedos -= precio
				run.take_reward(RunState.ROUTE_CARDS, 0)
				continue
		if run.plasma > 0 and run.deck.size() >= 2:
			var a: CardInstance = run.deck[0]
			var b: CardInstance = run.deck[1]
			var antes := run.deck.size()
			var r := run.amalgamate(a.uid, b.uid)
			if r["ok"]:
				assert_eq(run.deck.size(), antes - 1, "fusionar deja el mazo más corto")
		break
	run.pending_routes = {}
