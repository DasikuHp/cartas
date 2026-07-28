extends TestCase
## T22 + carga de datos: Db carga el contenido real, las plantillas son estables
## y las instancias sobreviven el roundtrip JSON sin mutar su plantilla.


func test_db_loads_all_content() -> void:
	var db := Db.load_all()
	assert_eq(db.all_cards().size(), 85,
		"85 plantillas: 27 del leproso + 29 del burgués + 29 del mago")
	var por_deck := {"leproso": 0, "coinflip": 0, "mago": 0}
	for t in db.all_cards():
		por_deck[t.deck] = int(por_deck[t.deck]) + 1
	assert_eq(por_deck["coinflip"], 29,
		"las 29 del burgués llevan su campo deck — una sin él se filtraría al pool del leproso")
	assert_eq(por_deck["mago"], 29, "y las 29 del mago igual")
	assert_eq(db.all_parts().size(), 10, "10 plantillas de parte")
	assert_eq(db.enemies.size(), 8, "8 enemigos")
	assert_eq(db.encounters().size(), 6, "6 nodos en acto 1")
	assert_eq(db.fusion_blocked.size(), 0,
		"ninguna familia prohibida: todo par fusiona con todo (§4.1)")


func test_every_enemy_drops_existing_part() -> void:
	var db := Db.load_all()
	for e in db.enemies.values():
		assert_ne(e.part_drop, "", e.id + " debe soltar una parte (el bestiario es la tienda)")
		assert_true(db.parts.has(e.part_drop), e.id + " part_drop existe")


func test_card_instance_serialization() -> void:
	# T22: la instancia sobrevive to_dict → JSON → from_dict con todo su estado.
	var ci := CardInstance.create("card_zarpazo", 7)
	ci.upgrade()
	ci.times_played = 4
	var json := JSON.stringify(ci.to_dict())
	var back := CardInstance.from_dict(JSON.parse_string(json))
	assert_eq(back.uid, 7)
	assert_eq(back.template_id, "card_zarpazo")
	assert_eq(back.upgraded, true)
	assert_eq(back.times_played, 4)
	assert_eq(back.fusion_lineage, [])


func test_instance_does_not_mutate_template() -> void:
	var db := Db.load_all()
	var ci := CardInstance.create("card_zarpazo", 1)
	var effects := ci.effective_effects(db)
	effects[0]["amount"] = 999
	var again := ci.effective_effects(db)
	assert_eq(int(again[0]["amount"]), 6, "mutar el array devuelto no toca la plantilla")
	ci.upgrade()
	var up := ci.effective_effects(db)
	assert_eq(int(up[0]["amount"]), 9, "upgrade usa los efectos del bloque upgrade")
	assert_eq(int(db.card("card_zarpazo").effects[0]["amount"]), 6, "plantilla intacta")


func test_part_instance_roundtrip() -> void:
	var pi := PartInstance.create("part_garra_mantis", 3)
	var back := PartInstance.from_dict(JSON.parse_string(JSON.stringify(pi.to_dict())))
	assert_eq(back.template_id, "part_garra_mantis")
	assert_eq(back.level, 3)


func test_unimplemented_card_is_flagged() -> void:
	var db := Db.load_all()
	assert_eq(db.card("card_celula_madre").implemented, false, "la legendaria es spec (D6)")
	assert_eq(db.card("card_zarpazo").implemented, true)
