extends TestCase
## T19: el harvest deja exactamente el part_drop del enemigo derrotado.


func test_t19_harvest_drops_defeated_enemy_part() -> void:
	var db := Db.load_all()
	var e := CombatEngine.new()
	var player := Combatant.create("criatura", 60)
	var deck: Array = []
	for i in 8:
		deck.append(CardInstance.create("card_zarpazo", i + 1))
	e.start(db, RngService.create(21), player, deck, ["enemy_larva_acida"])
	var guard := 0
	while e.phase != CombatEngine.Phase.VICTORY and guard < 30:
		if e.phase == CombatEngine.Phase.PLAYER_MAIN:
			if not e.cards.hand.is_empty() and e.player.energy >= 1:
				e.play_card(e.cards.hand[0], e.enemies[0])
			else:
				e.end_turn()
		guard += 1
	assert_eq(e.phase, CombatEngine.Phase.VICTORY)
	assert_eq(e.result()["harvest_part_ids"], ["part_glandula_acida"],
		"T19: la larva suelta exactamente su glándula")


func test_harvest_empty_on_defeat() -> void:
	var db := Db.load_all()
	var e := CombatEngine.new()
	var debil := Combatant.create("debil", 1)
	var deck: Array = []
	for i in 8:
		deck.append(CardInstance.create("card_zarpazo", i + 1))
	e.start(db, RngService.create(5), debil, deck, ["enemy_larva_acida"])
	var guard := 0
	while e.phase != CombatEngine.Phase.DEFEAT and guard < 10:
		e.end_turn()
		guard += 1
	assert_eq(e.phase, CombatEngine.Phase.DEFEAT)
	assert_eq(e.result()["harvest_part_ids"], [], "sin victoria no hay cosecha")
