extends TestCase
## LAS ARMAS DEL BESTIARIO (28 jul): robo de cartas, sellos por tipo, cerrojo por
## número y el ritual anti-baraja. Todas comparten una regla: quitan OPCIONES, no
## sólo vida, así que lo que hay que probar es que prohíben exactamente lo que
## dicen prohibir — ni una carta más, ni un turno más.

var _uid: int = 0


func _deck(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		_uid += 1
		out.append(CardInstance.create(id, _uid))
	return out


## Mazo con ataques y habilidades de sobra: los sellos se prueban comprobando qué
## sobrevive a cada uno, así que hace falta de los dos tipos en mano.
func _mixed_deck() -> Array:
	return _deck([
		"card_zarpazo", "card_zarpazo", "card_zarpazo", "card_zarpazo",
		"card_caparazon", "card_caparazon", "card_caparazon", "card_caparazon",
	])


func _engine(enemy_ids: Array, seed_val: int = 11, character: String = "leproso") -> CombatEngine:
	var e := CombatEngine.new()
	e.character = character
	e.start(Db.load_all(), RngService.create(seed_val), Combatant.create("criatura", 60),
		_mixed_deck(), enemy_ids)
	return e


func _first_of_type(e: CombatEngine, want_attack: bool) -> CardInstance:
	for ci in e.cards.hand:
		if (ci.effective_type(e.db) == "attack") == want_attack:
			return ci
	return null


# --- Robo ---------------------------------------------------------------------

func test_robo_saca_del_mazo_y_conserva_el_total() -> void:
	var e := _engine(["enemy_polilla"])
	var total := e.cards.total_cards()
	var ladron = e.enemies[0]
	e.queue.enqueue(Actions.steal_cards(ladron, 2))
	e.queue.resolve_all(e)
	assert_eq(ladron.stolen_cards.size(), 2, "el ladrón se queda las dos cartas")
	assert_eq(e.cards.stolen_pile.size(), 2, "y salen contadas como robadas")
	assert_eq(e.cards.total_cards(), total, "robar NO destruye: el total no se mueve")


func test_robo_vuelve_al_descarte_al_morir_el_ladron() -> void:
	var e := _engine(["enemy_polilla"])
	var total := e.cards.total_cards()
	var ladron = e.enemies[0]
	e.queue.enqueue(Actions.steal_cards(ladron, 2))
	e.queue.resolve_all(e)
	var descarte_antes := e.cards.discard_pile.size()
	# Se le mata: sus cartas caen de vuelta a tu descarte.
	e.queue.enqueue(Actions.damage(e.player, ladron, 999, true))
	e.queue.resolve_all(e)
	e._check_combat_end()
	assert_eq(ladron.stolen_cards.size(), 0, "el cadáver no se queda nada")
	assert_eq(e.cards.discard_pile.size(), descarte_antes + 2, "vuelven a TU descarte")
	assert_eq(e.cards.total_cards(), total, "el mazo sigue entero")


func test_robo_nunca_te_deja_sin_cartas() -> void:
	var e := _engine(["enemy_polilla"])
	var ladron = e.enemies[0]
	# Un robo desmedido: la guarda tiene que dejar al menos una carta jugable.
	e.queue.enqueue(Actions.steal_cards(ladron, 99))
	e.queue.resolve_all(e)
	assert_true(e.cards.draw_pile.size() + e.cards.hand.size() >= 1,
		"siempre queda algo con lo que jugar")


# --- Sellos -------------------------------------------------------------------

func test_sello_ataque_prohibe_solo_ataques() -> void:
	var e := _engine(["enemy_escarabajo"])
	e.player.add_power(e, "sello_ataque", 1)
	var ataque := _first_of_type(e, true)
	var skill := _first_of_type(e, false)
	assert_ne(ataque, null, "hay un ataque en mano")
	assert_ne(skill, null, "y una habilidad")
	assert_true(not e.play_card(ataque, e.enemies[0]), "el ataque rebota")
	assert_eq(String(e.can_play(ataque, e.enemies[0])["reason"]), "sello_ataque",
		"y dice por qué")
	assert_true(e.play_card(skill, null), "la habilidad sí se juega")


func test_sello_guardia_prohibe_solo_habilidades() -> void:
	var e := _engine(["enemy_caracol_blindado"])
	e.player.add_power(e, "sello_guardia", 1)
	var skill := _first_of_type(e, false)
	var ataque := _first_of_type(e, true)
	assert_true(not e.play_card(skill, null), "la habilidad rebota")
	assert_true(e.play_card(ataque, e.enemies[0]), "el ataque sí sale")


func test_sello_decae_al_empezar_tu_turno() -> void:
	var e := _engine(["enemy_escarabajo"])
	e.player.add_power(e, "sello_ataque", 1)
	e.end_turn()
	assert_eq(e.player.power_stacks("sello_ataque"), 0,
		"un sello de 1 turno dura UN turno")


# --- Cerrojo ------------------------------------------------------------------

func test_cerrojo_corta_a_la_cuarta_carta() -> void:
	var e := _engine(["enemy_hongo_errante"])
	e.player.add_power(e, "cerrojo", 2)
	e.player.energy = 99      # que el corte sea del cerrojo y no de la energía
	var jugadas := 0
	for i in 5:
		var skill := _first_of_type(e, false)
		if skill == null:
			break
		if e.play_card(skill, null):
			jugadas += 1
	assert_eq(jugadas, Powers.CERROJO_LIMIT, "el cerrojo deja jugar exactamente 3")
	assert_eq(e.cards_played_this_turn, Powers.CERROJO_LIMIT, "y las cuenta bien")


func test_cerrojo_se_reinicia_cada_turno() -> void:
	var e := _engine(["enemy_hongo_errante"])
	e.player.add_power(e, "cerrojo", 3)
	e.player.energy = 99
	for i in 4:
		var skill := _first_of_type(e, false)
		if skill != null:
			e.play_card(skill, null)
	e.end_turn()
	assert_eq(e.cards_played_this_turn, 0, "el contador vuelve a cero")
	e.player.energy = 99
	var skill2 := _first_of_type(e, false)
	assert_true(e.play_card(skill2, null), "y vuelves a poder jugar")


# --- Ritual -------------------------------------------------------------------

## El MISMO ritual tiene que castigar distinto según la baraja: ese es el punto.
func _ritual_intent() -> Dictionary:
	return {"move": "ritual", "name": "Prueba", "amount": 3, "times": 2,
		"power_by_deck": {"leproso": "pudredumbre", "burgues": "deuda", "mago": "quemadura"},
		"stacks": 4, "icon": "ritual"}


func _run_ritual(character: String) -> CombatEngine:
	var e := _engine(["enemy_mantis_veterana"], 11, character)
	var bicho = e.enemies[0]
	bicho.current_intent = _ritual_intent()
	e._execute_intent(bicho)
	e.queue.resolve_all(e)
	return e


func test_ritual_castiga_al_arquetipo() -> void:
	assert_eq(_run_ritual("leproso").player.power_stacks("pudredumbre"), 4,
		"al leproso se le pudre la carne")
	assert_eq(_run_ritual("burgues").player.power_stacks("deuda"), 4,
		"al burgués se le carga la deuda")
	assert_eq(_run_ritual("mago").player.power_stacks("quemadura"), 4,
		"al mago se le quema")


func test_ritual_multigolpe_pega_una_vez_por_golpe() -> void:
	var e := _engine(["enemy_mantis_veterana"], 11, "leproso")
	var bicho = e.enemies[0]
	bicho.current_intent = _ritual_intent()
	var hp := e.player.hp
	e._execute_intent(bicho)
	e.queue.resolve_all(e)
	# 3 de daño × 2 golpes, sin bloqueo de por medio.
	assert_eq(e.player.hp, hp - 6, "dos golpes de tres, no uno de seis")


# --- Ordalía ------------------------------------------------------------------

func test_ordalia_queda_pendiente_al_empezar_tu_turno() -> void:
	var e := _engine(["enemy_mantis_veterana"])
	e.player.add_power(e, "ordalia", 1)
	e.end_turn()
	assert_true(not e.pending_ordeal.is_empty(), "el turno nuevo nace con la prueba puesta")
	assert_true(int(e.pending_ordeal["hits"]) >= 1, "y con al menos un acierto que dar")


func test_ordalia_superada_te_deja_seguir_jugando() -> void:
	var e := _engine(["enemy_mantis_veterana"])
	e.player.add_power(e, "ordalia", 1)
	e.end_turn()
	var turno := e.turn
	e.resolve_ordeal(true)
	assert_eq(e.turn, turno, "pasarla NO te quita el turno")
	assert_eq(e.player.power_stacks("ordalia"), 0, "y gasta la prueba")
	assert_eq(e.phase, CombatEngine.Phase.PLAYER_MAIN, "sigues jugando")


func test_ordalia_fallada_pierde_el_turno_entero() -> void:
	var e := _engine(["enemy_mantis_veterana"])
	e.player.add_power(e, "ordalia", 1)
	e.end_turn()
	var turno := e.turn
	e.resolve_ordeal(false)
	assert_eq(e.turn, turno + 1, "fallarla acaba tu turno: los bichos actúan")
	assert_true(e.pending_ordeal.is_empty(), "y la prueba ya no está pendiente")


func test_ordalia_gasta_stack_aunque_falles() -> void:
	var e := _engine(["enemy_mantis_veterana"])
	e.player.add_power(e, "ordalia", 2)
	e.end_turn()
	e.resolve_ordeal(false)
	assert_eq(e.player.power_stacks("ordalia"), 1,
		"cada prueba resuelta gasta una: no se quedan pegadas")


func test_ordeal_como_intent_clava_la_prueba() -> void:
	var e := _engine(["enemy_mantis_veterana"])
	var bicho = e.enemies[0]
	bicho.current_intent = {"move": "ordeal", "stacks": 2, "icon": "ordeal"}
	e._execute_intent(bicho)
	e.queue.resolve_all(e)
	assert_eq(e.player.power_stacks("ordalia"), 2, "el intent anuncia dos pruebas")


func test_seal_cards_como_intent_sella_de_verdad() -> void:
	var e := _engine(["enemy_escarabajo"])
	var bicho = e.enemies[0]
	bicho.current_intent = {"move": "seal_cards", "card_type": "attack", "stacks": 1,
		"icon": "lock"}
	e._execute_intent(bicho)
	e.queue.resolve_all(e)
	assert_eq(e.player.power_stacks("sello_ataque"), 1, "el intent cose las fauces")
