extends TestCase
## T9-T15: FSM de combate, energía, robo/rebarajado, exhaust, block, intents.

var _uid: int = 0


func _deck(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		_uid += 1
		out.append(CardInstance.create(id, _uid))
	return out


func _starter_deck() -> Array:
	return _deck([
		"card_zarpazo", "card_zarpazo", "card_zarpazo", "card_zarpazo",
		"card_caparazon", "card_caparazon", "card_caparazon", "card_secrecion",
	])


func _engine(enemy_ids: Array, deck: Array = [], seed_val: int = 11) -> CombatEngine:
	var e := CombatEngine.new()
	var db := Db.load_all()
	var player := Combatant.create("criatura", 60)
	if deck.is_empty():
		deck = _starter_deck()
	e.start(db, RngService.create(seed_val), player, deck, enemy_ids)
	return e


func _find_in_hand(e: CombatEngine, template_id: String) -> CardInstance:
	for ci in e.cards.hand:
		if ci.template_id == template_id:
			return ci
	return null


func test_t9_energy_resets_each_turn() -> void:
	var e := _engine(["enemy_escarabajo"])
	assert_eq(e.player.energy, 3, "energía inicial")
	var z := _find_in_hand(e, "card_zarpazo")
	if z != null:
		e.play_card(z, e.enemies[0])
		assert_eq(e.player.energy, 2)
	e.end_turn()
	assert_eq(e.player.energy, 3, "T9: energía al máximo al empezar el turno")
	assert_eq(e.turn, 2)


func test_t10_draw_reshuffles_discard_and_conserves_cards() -> void:
	var e := _engine(["enemy_escarabajo"])
	assert_eq(e.cards.hand.size(), 5, "roba 5")
	assert_eq(e.cards.total_cards(), 8, "8 cartas en total")
	e.end_turn()
	assert_eq(e.cards.hand.size(), 5, "T10: rebaraja el descarte para robar")
	assert_eq(e.cards.total_cards(), 8, "nada se pierde al rebarajar")


func test_t10b_shuffle_deterministic_by_seed() -> void:
	var a := _engine(["enemy_escarabajo"], [], 77)
	var b := _engine(["enemy_escarabajo"], [], 77)
	var ids_a: Array = []
	var ids_b: Array = []
	for ci in a.cards.hand:
		ids_a.append(ci.template_id)
	for ci in b.cards.hand:
		ids_b.append(ci.template_id)
	assert_eq(ids_a, ids_b, "misma semilla, misma mano inicial")


func test_t11_exhaust_never_returns() -> void:
	var deck := _deck([
		"card_regeneracion", "card_zarpazo", "card_zarpazo", "card_zarpazo",
		"card_caparazon", "card_caparazon", "card_caparazon", "card_secrecion",
	])
	var e := _engine(["enemy_colmena_alfa"], deck)
	# fuerza el robo hasta tener la regeneración en mano
	var r := _find_in_hand(e, "card_regeneracion")
	var vueltas := 0
	while r == null and vueltas < 6:
		e.end_turn()
		r = _find_in_hand(e, "card_regeneracion")
		vueltas += 1
	assert_ne(r, null, "la regeneración acaba robándose")
	e.play_card(r, null)
	assert_eq(e.cards.exhaust_pile.size(), 1, "T11: consumida al exhaust")
	for i in 4:
		e.end_turn()
	assert_eq(e.cards.exhaust_pile.size(), 1, "T11: jamás vuelve al mazo")
	# 8 de partida + LA PÚSTULA que dejó la carta consumida: desvanecerse ya no
	# quita una carta del mundo, deja su residuo.
	assert_eq(e.cards.total_cards(), 9, "queda su pústula en el descarte")
	# Se busca en TODAS las zonas: tras cuatro turnos la pústula ya se ha robado
	# o rebarajado, así que mirar solo el descarte no vale.
	var pustulas := 0
	for zona in [e.cards.draw_pile, e.cards.hand, e.cards.discard_pile, e.cards.exhaust_pile]:
		for ci in zona:
			if ci.pustula:
				pustulas += 1
	assert_eq(pustulas, 1, "una pústula, ni más ni menos")


func test_t12_block_expires_on_turn_start() -> void:
	var e := _engine(["enemy_escarabajo"])
	var c := _find_in_hand(e, "card_caparazon")
	assert_ne(c, null, "hay caparazón en mano (semilla 11)")
	e.play_card(c, null)
	assert_eq(e.player.block, 5)
	e.end_turn()
	assert_eq(e.player.block, 0, "T12: el block expira al empezar tu turno")


func test_t13_damage_hits_block_first() -> void:
	# El bloqueo come el golpe antes que la carne. Se fija la intención a mano: los
	# bichos ya no van a ciclo (piensan por pesos), y lo que se prueba aquí es la
	# resta, no qué decide el bicho.
	var e := _engine(["enemy_larva_acida"])
	var c := _find_in_hand(e, "card_caparazon")
	assert_ne(c, null)
	e.play_card(c, null)
	var block := e.player.block
	assert_true(block > 0, "el caparazón da bloqueo")
	e.enemies[0].current_intent = {"move": "attack", "amount": block, "icon": "sword"}
	var hp_antes := e.player.hp
	e.end_turn()
	assert_eq(e.player.hp, hp_antes, "T13: el block absorbe el ataque entero")


func test_t14_intent_cycle_deterministic_and_visible() -> void:
	var e := _engine(["enemy_larva_acida"])
	var seen: Array = []
	for i in 4:
		var intents := e.current_intents()
		assert_eq(intents.size(), 1, "intent siempre visible")
		seen.append(intents[0]["intent"]["move"])
		e.end_turn()
	assert_eq(seen, ["attack", "attack", "apply_power", "attack"],
		"T14: el ciclo attack/attack/veneno se repite determinista")


func test_t15_victory_defeat_and_illegal_play() -> void:
	# Victoria: 4 zarpazos (24 dmg) matan a la larva (22 HP) en dos turnos.
	var e := _engine(["enemy_larva_acida"])
	var muertes: Array = []
	e.bus.subscribe("combatant_died", func(p): muertes.append(p["target"].display_name))
	while e.phase == CombatEngine.Phase.PLAYER_MAIN:
		var z := _find_in_hand(e, "card_zarpazo")
		if z != null and e.player.energy >= 1:
			e.play_card(z, e.enemies[0])
		else:
			e.end_turn()
		if e.phase == CombatEngine.Phase.VICTORY:
			break
	assert_eq(e.phase, CombatEngine.Phase.VICTORY, "T15: victoria")
	assert_eq(muertes, ["Larva ácida"])
	var z2 := CardInstance.create("card_zarpazo", 999)
	assert_eq(e.play_card(z2, e.enemies[0]), false, "T15: jugar fuera de PLAYER_MAIN falla")
	# Derrota: jugador de 1 HP contra la mantis (random pero siempre daña o buffea; 2 turnos bastan)
	var e2 := CombatEngine.new()
	var db := Db.load_all()
	var debil := Combatant.create("debil", 1)
	e2.start(db, RngService.create(5), debil, _starter_deck(), ["enemy_mantis_veterana"])
	var guard := 0
	while e2.phase != CombatEngine.Phase.DEFEAT and guard < 10:
		e2.end_turn()
		guard += 1
	assert_eq(e2.phase, CombatEngine.Phase.DEFEAT, "T15: derrota")


func test_unimplemented_card_cannot_be_played() -> void:
	var deck := _deck([
		"card_celula_madre", "card_celula_madre", "card_celula_madre", "card_celula_madre",
		"card_celula_madre", "card_celula_madre", "card_celula_madre", "card_celula_madre",
	])
	var e := _engine(["enemy_escarabajo"], deck)
	var c: CardInstance = e.cards.hand[0]
	assert_eq(e.play_card(c, e.enemies[0]), false, "la legendaria-spec es injugable (D6)")
	assert_eq(e.player.energy, 3, "sin gasto de energía")


func test_sala_de_ayuda_no_se_gana_sola() -> void:
	# La sala del tutorial nace SIN bichos, y "todos los enemigos muertos" es cierto
	# desde el primer robo. Sin el pestillo `sala_ayuda` el motor la daba por ganada
	# y se desmontaba entero: sin mano, sin vida y sin nada que enseñar.
	var e := CombatEngine.new()
	e.sala_ayuda = true
	e.start(Db.load_all(), RngService.create(3), Combatant.create("Simbionte", 60),
		_starter_deck(), [])
	assert_eq(e.phase, CombatEngine.Phase.PLAYER_MAIN, "la sala arranca jugable")
	assert_eq(e.cards.hand.size(), 0, "y con la mano VACÍA: las cartas las da el tutorial")
	assert_eq(e.player.hp, 60, "y con la vida puesta")
	for i in 3:
		e.end_turn()
	assert_eq(e.phase, CombatEngine.Phase.PLAYER_MAIN, "y no se gana por pasar turnos")
	# Sin el pestillo, el MISMO combate sí se cierra: es lo que distingue la sala.
	var f := CombatEngine.new()
	f.start(Db.load_all(), RngService.create(3), Combatant.create("Simbionte", 60),
		_starter_deck(), [])
	assert_eq(f.phase, CombatEngine.Phase.VICTORY, "un combate normal sin bichos sí acaba")


func test_t18_un_multigolpe_emite_un_evento_POR_IMPACTO() -> void:
	# Contrato del que depende el encaje de la mano: dos daños son DOS eventos con
	# el jugador como origen, no uno con el importe sumado. Si esto colapsara en un
	# solo evento, un multigolpe se leería en pantalla igual que un golpe.
	var deck := _deck(["card_mordisco_doble", "card_mordisco_doble",
		"card_caparazon", "card_caparazon", "card_caparazon", "card_caparazon"])
	var e := _engine(["enemy_escarabajo"], deck)
	# El acumulador va en un Array porque los lambdas de GDScript capturan por
	# VALOR: un `var mios := 0` se quedaria a cero por mucho que el evento entre.
	var mios := [0]
	e.bus.subscribe("damage_dealt", func(p):
		if p.get("source") == e.player:
			mios[0] += 1)
	var ci := _find_in_hand(e, "card_mordisco_doble")
	assert_ne(ci, null, "T18: el multigolpe tiene que estar en la mano")
	assert_true(e.play_card(ci, e.enemies[0]))
	assert_eq(mios[0], 2, "T18: Munnones pega DOS veces y lo dice dos veces")
