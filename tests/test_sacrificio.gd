extends TestCase
## T30-T36: recetas del tenedor (4 legendarias nacidas de pares concretos) y
## SACRIFICIO — la fusión táctica dentro del turno.

var _uid: int = 0


func _deck(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		_uid += 1
		out.append(CardInstance.create(id, _uid))
	return out


func _engine(deck: Array, seed_val: int = 7) -> CombatEngine:
	var e := CombatEngine.new()
	var db := Db.load_all()
	var player := Combatant.create("leproso", 60)
	e.start(db, RngService.create(seed_val), player, deck, ["enemy_escarabajo"])
	return e


func _in_hand(e: CombatEngine, id: String) -> CardInstance:
	for ci in e.cards.hand:
		if ci.template_id == id:
			return ci
	return null


func test_t30_receta_produce_carta_real_no_hibrida() -> void:
	var db := Db.load_all()
	var d := _deck(["card_zarpazo", "card_caparazon"])
	var born := Fusion.fuse(d[0], d[1], db, 99)
	assert_eq(born.template_id, "card_santo_mutilado", "T30: el par tiene receta")
	assert_true(not born.is_hybrid(),
		"T30: una punta del tenedor es carta REAL, no hibrida — por eso no le aplica el tope")
	assert_eq(db.card(born.template_id).rarity, "legendary")


func test_t31_las_cuatro_puntas_existen_y_son_legendarias() -> void:
	var db := Db.load_all()
	assert_eq(db.fusion_recipes.size(), 8,
		"T31: cuatro pares por dos sentidos — cada direccion tiene su carta")
	for r in db.fusion_recipes:
		var t := db.card(r["into"])
		assert_ne(t, null, "T31: la receta apunta a una carta que existe: " + str(r["into"]))
		assert_eq(t.rarity, "legendary", "T31: toda punta es legendaria")
		assert_true(t.implemented, "T31: las puntas SI se pueden jugar")


func test_t32_par_sin_receta_sigue_siendo_hibrida_generica() -> void:
	var db := Db.load_all()
	var d := _deck(["card_zarpazo", "card_esporas"])   # fauces+glandulas, sin receta
	var born := Fusion.fuse(d[0], d[1], db, 99)
	assert_true(born.is_hybrid(), "T32: sin receta, fusion generica")
	assert_eq(Fusion.recipe_for(d[0], d[1], db), "")


func test_t33_todo_par_fusiona_y_la_receta_sigue_mandando() -> void:
	var db := Db.load_all()
	# Ya no hay familias prohibidas: la lista de excepciones esta vacia.
	assert_true(db.fusion_blocked.is_empty(), "T33: sin familias prohibidas")
	assert_true(Fusion.compatible("membranas", "glandulas", db.fusion_blocked),
		"T33: membranas+glandulas fusiona como cualquier otro par")
	var d := _deck(["card_secrecion", "card_nube_acida"])
	var chk := Fusion.can_fuse(d[0], d[1], d, 1, db)
	assert_true(chk["ok"], "T33: y el par fusiona: " + str(chk["reason"]))
	# Lo que este test protege de verdad: la receta autorada MANDA sobre la regla
	# generica. Ese punto no depende de que el par estuviera prohibido antes.
	assert_eq(Fusion.recipe_for(d[0], d[1], db), "card_procesion",
		"T33: el par tiene punta de tenedor y sale la carta autorada, no una hibrida")


func test_t34_sacrificio_cuesta_energia_y_consume_las_dos() -> void:
	var e := _engine(_deck(["card_zarpazo", "card_caparazon", "card_zarpazo",
		"card_caparazon", "card_zarpazo"]))
	var a := _in_hand(e, "card_zarpazo")
	var b := _in_hand(e, "card_caparazon")
	assert_ne(a, null); assert_ne(b, null)
	var energy_before: int = e.player.energy
	var hand_before: int = e.cards.hand.size()
	var born := e.sacrifice(a, b, 500)
	assert_ne(born, null, "T34: el sacrificio se resuelve")
	assert_eq(e.player.energy, energy_before - CombatEngine.SACRIFICE_COST,
		"T34: cuesta 1 de energia")
	assert_eq(e.cards.hand.size(), hand_before - 1,
		"T34: entran 2 cartas, sale 1 — la mano baja en uno")
	assert_true(not e.cards.hand.has(a) and not e.cards.hand.has(b))
	assert_true(e.cards.exhaust_pile.has(a) and e.cards.exhaust_pile.has(b),
		"T34: las sacrificadas van a exhausto, no al descarte")
	assert_true(born.ephemeral, "T34: lo nacido de un sacrificio es efimero")


func test_t35_la_efimera_se_consume_al_jugarse() -> void:
	var e := _engine(_deck(["card_zarpazo", "card_caparazon", "card_zarpazo",
		"card_caparazon", "card_zarpazo"]))
	var born := e.sacrifice(_in_hand(e, "card_zarpazo"), _in_hand(e, "card_caparazon"), 500)
	assert_ne(born, null)
	e.player.energy = 5
	var enemy = e.enemies[0]
	assert_true(e.play_card(born, enemy), "T35: la efimera se puede jugar")
	assert_true(e.cards.exhaust_pile.has(born),
		"T35: se CONSUME al jugarse, no vuelve al descarte")
	assert_true(not e.cards.discard_pile.has(born))


func test_t36_sacrificio_ilegal_sin_energia() -> void:
	var e := _engine(_deck(["card_zarpazo", "card_caparazon", "card_zarpazo",
		"card_caparazon", "card_zarpazo"]))
	e.player.energy = 0
	var chk := e.can_sacrifice(_in_hand(e, "card_zarpazo"), _in_hand(e, "card_caparazon"))
	assert_true(not chk["ok"], "T36: sin energia no hay sacrificio")
	assert_eq(chk["reason"], "sin_energia")


func test_t37_ephemeral_sobrevive_al_guardado() -> void:
	var ci := CardInstance.create("card_zarpazo", 1)
	ci.ephemeral = true
	var back := CardInstance.from_dict(ci.to_dict())
	assert_true(back.ephemeral, "T37: `ephemeral` se serializa")
