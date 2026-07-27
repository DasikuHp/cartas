extends TestCase
## T16-T18: niveles apilables, umbral 3 (keyword plana), umbral 5 (exponencial
## que sustituye), y stats de partes aplicados en combate real.


func _creature() -> Creature:
	return Creature.create_creature(Db.load_all(), "criatura", 60)


func test_t16_part_levels_stack() -> void:
	var c := _creature()
	for i in 5:
		c.add_part(PartInstance.create("part_fauces_basicas", 1))
	assert_eq(c.part_level("part_fauces_basicas"), 5, "T16: 5 partes nivel 1 = rasgo 5")
	assert_eq(c.parts.size(), 5)


func test_t17_keyword_unlocks_at_3() -> void:
	var c := _creature()
	c.add_part(PartInstance.create("part_fauces_basicas", 2))
	assert_eq(c.active_keywords(), [], "rasgo 2: sin keyword")
	assert_eq(c.stat_bonus("damage_bonus"), 2, "solo el pasivo per_level")
	c.add_part(PartInstance.create("part_fauces_basicas", 1))
	assert_true(c.has_keyword("colmillos"), "T17: rasgo 3 activa la keyword plana")
	assert_eq(c.stat_bonus("damage_bonus"), 4, "3 pasivo + 1 colmillos")


func test_t18_exponential_replaces_at_5() -> void:
	var c := _creature()
	c.add_part(PartInstance.create("part_fauces_basicas", 5))
	assert_true(c.has_keyword("colmillos_por_nivel"), "T18: rasgo 5 activa la exponencial")
	assert_eq(c.has_keyword("colmillos"), false, "y RETIRA la plana")
	assert_eq(c.stat_bonus("damage_bonus"), 10, "5 pasivo + 5 exponencial (escala con nivel)")


func test_max_hp_bonus_applies_on_graft() -> void:
	var c := _creature()
	c.add_part(PartInstance.create("part_membrana_alar", 2))
	assert_eq(c.max_hp, 62, "membrana alar: +1 HP máx por nivel")
	assert_eq(c.hp, 62, "el injerto también cura el delta")


func test_parts_affect_combat_damage() -> void:
	var db := Db.load_all()
	var c := Creature.create_creature(db, "criatura", 60)
	c.add_part(PartInstance.create("part_garra_mantis", 2))   # +2 daño/nivel = +4
	var e := CombatEngine.new()
	var deck: Array = []
	for i in 8:
		deck.append(CardInstance.create("card_zarpazo", i + 1))
	e.start(db, RngService.create(3), c, deck, ["enemy_escarabajo"])
	e.play_card(e.cards.hand[0], e.enemies[0])
	assert_eq(e.enemies[0].hp, 30 - 10, "zarpazo 6 + garra 4 = 10")


func test_espinas_keyword_gives_thorns_at_setup() -> void:
	var db := Db.load_all()
	var c := Creature.create_creature(db, "criatura", 60)
	c.add_part(PartInstance.create("part_placa_basica", 3))   # rasgo 3 → espinas_1
	var e := CombatEngine.new()
	var deck: Array = []
	for i in 8:
		deck.append(CardInstance.create("card_caparazon", i + 1))
	e.start(db, RngService.create(3), c, deck, ["enemy_larva_acida"])
	assert_eq(c.power_stacks("thorns"), 1, "espinas_1 aplicada en el SETUP")
	var hp_larva: int = e.enemies[0].hp
	e.end_turn()   # la larva ataca 5 → espinas devuelve 1
	assert_eq(e.enemies[0].hp, hp_larva - 1, "el atacante recibe el contraataque")


func test_pudredumbre_bonus_from_digestion() -> void:
	var db := Db.load_all()
	var c := Creature.create_creature(db, "criatura", 60)
	c.add_part(PartInstance.create("part_glandula_acida", 5))  # digestion_por_nivel
	assert_eq(c.stat_bonus("pudredumbre_bonus"), 5 + 5, "5 pasivo + 5 exponencial")
	var e := CombatEngine.new()
	var deck: Array = []
	for i in 8:
		deck.append(CardInstance.create("card_esporas", i + 1))
	e.start(db, RngService.create(3), c, deck, ["enemy_colmena_alfa"])
	e.play_card(e.cards.hand[0], e.enemies[0])
	assert_eq(e.enemies[0].power_stacks("pudredumbre"), 3 + 10, "esporas 3 + digestión 10")
