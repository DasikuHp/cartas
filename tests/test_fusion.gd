extends TestCase
## Fusión (GDD §4.1, D7): familias abiertas, cap duro, herencia, bloqueo de huésped,
## plasma y save round-trip de la híbrida.

var _uid: int = 100


func _ci(id: String) -> CardInstance:
	_uid += 1
	return CardInstance.create(id, _uid)


func test_fuse_inherits_effects_cost_and_max_counters() -> void:
	var db := Db.load_all()
	var a := _ci("card_zarpazo")   # fauces, attack, 1 energía, 1 efecto
	var b := _ci("card_esporas")   # glandulas, attack, 1 energía, 2 efectos
	a.times_played = 4
	b.times_played = 3
	var h := Fusion.fuse(a, b, db, 999)
	assert_eq(h.fusion_lineage, ["card_zarpazo", "card_esporas"])
	assert_eq(h.effective_cost(db), 2, "coste = min(1,1)+1")
	assert_eq(h.effective_effects(db).size(), 3, "hereda AMBOS arrays de efectos")
	assert_eq(h.times_played, 4, "herencia MAX de contadores, jamás suma")
	assert_eq(h.effective_type(db), "attack")
	assert_eq(h.effective_families(db), ["fauces", "glandulas"])
	assert_true(h.is_hybrid())
	assert_true(h.is_implemented(db))


func test_fuse_uses_upgraded_parent_effects() -> void:
	var db := Db.load_all()
	var a := _ci("card_zarpazo")
	a.upgrade()
	var h := Fusion.fuse(a, _ci("card_esporas"), db, 999)
	assert_eq(int(h.effective_effects(db)[0]["amount"]), 9,
		"hereda el efecto EFECTIVO (mejorado) del padre")


func test_can_fuse_rejects_every_illegal_branch() -> void:
	var db := Db.load_all()
	var a := _ci("card_zarpazo")
	var b := _ci("card_esporas")
	var deck: Array = [a, b]
	assert_eq(Fusion.can_fuse(a, b, deck, 0, db)["reason"], "sin_plasma")
	assert_eq(Fusion.can_fuse(a, a, deck, 1, db)["reason"], "misma_instancia")
	# Y lo que ANTES era ilegal ahora es el caso normal: todo par de familias fusiona,
	# incluida una familia consigo misma.
	var c := _ci("card_secrecion")        # membranas, contra fauces
	assert_true(Fusion.can_fuse(a, c, [a, c], 1, db)["ok"],
		"fauces+membranas fusiona: mas opciones que restricciones")
	var mismo := _ci("card_mordisco_doble")   # fauces, contra fauces
	assert_true(Fusion.can_fuse(a, mismo, [a, mismo], 1, db)["ok"],
		"una familia fusiona consigo misma")
	# Y una híbrida SÍ vuelve a fusionar: es como se sube de peldaño. El tope viejo
	# existía contra la degeneración de `_merge`; hoy lo que sale es una carta
	# autorada de su peldaño y quien vigila es el contrato de test_fusion_floor.
	var h := Fusion.fuse(a, b, db, 999)
	var muda := _ci("card_muda")
	assert_true(Fusion.can_fuse(h, muda, [h, muda], 1, db)["ok"],
		"una híbrida vuelve a fusionar: sin esto la escalera no pasa del peldaño 2")
	assert_true(Fusion.can_fuse(a, b, deck, 1, db)["ok"], "el caso legal fusiona")
	# La única plantilla que se niega es la que no tiene efectos que heredar.
	assert_eq(Fusion.can_fuse(a, _ci("card_celula_madre"), deck, 1, db)["reason"],
		"carta_spec", "una carta sin implementar daría una fusión vacía")


## Con la lista de excepciones vacía, la rama `familias_incompatibles` no la alcanza
## ningún dato, así que nadie volvería a tocar la perilla. Estas cinco líneas la
## mantienen viva para el día que haya que cerrar un par en balanceo.
func test_compatible_solo_bloquea_lo_que_diga_el_json() -> void:
	assert_true(Fusion.compatible("fauces", "membranas", []), "sin excepciones, todo vale")
	assert_true(Fusion.compatible("fauces", "fauces", []), "y una familia consigo misma")
	assert_true(not Fusion.compatible("fauces", "membranas", [["membranas", "fauces"]]),
		"la excepción sigue sin ser direccional: bloquea en los dos sentidos")


## Ser huésped de un simbionte YA NO BLOQUEA. Era un gate anti-feel-bad que disparaba
## en un par de toda la baraja, y a cambio cerraba una puerta: aquí mandan las
## opciones. Comerte al huésped no rompe nada — la condición de simbiosis
## simplemente no se cumple, igual que si no lo tuvieras en la mano.
func test_el_huesped_de_un_simbionte_ya_no_bloquea_la_fusion() -> void:
	var db := Db.load_all()
	# Néctar simbiótico referencia a card_secrecion POR ID.
	var nectar := _ci("card_nectar_simbiotico")
	var secrecion := _ci("card_secrecion")
	var muda := _ci("card_muda")
	var deck: Array = [nectar, secrecion, muda]
	assert_true(Fusion.can_fuse(muda, secrecion, deck, 1, db)["ok"],
		"el huésped se puede fundir: todo fusiona con todo")
	var zarpazo := _ci("card_zarpazo")
	deck = [nectar, secrecion, zarpazo]
	assert_true(Fusion.can_fuse(nectar, zarpazo, deck, 1, db)["ok"],
		"y fundir al propio simbionte tampoco fue nunca un problema")


func test_run_fuse_cards_consumes_plasma_and_cards() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 7)
	var a: CardInstance = run.deck[0]   # zarpazo
	var esporas := CardInstance.create("card_esporas", run.next_uid)
	run.next_uid += 1
	run.deck.append(esporas)
	var before := run.deck.size()
	assert_eq(run.fuse_cards(a.uid, esporas.uid)["reason"], "sin_plasma",
		"sin plasma no hay fusión (el recurso es raro)")
	run.plasma = 1
	var r := run.fuse_cards(a.uid, esporas.uid)
	assert_true(r["ok"])
	assert_eq(run.plasma, 0, "gasta 1 plasma")
	assert_eq(run.deck.size(), before - 1, "2 cartas fuera, 1 híbrida dentro")
	assert_true((r["card"] as CardInstance).is_hybrid())


func test_engine_reports_plasma_only_from_droppers() -> void:
	var db := Db.load_all()
	# La élite (mantis, drops_plasma) paga 1; un normal (larva) paga 0.
	assert_eq(_win_against(db, "enemy_mantis_veterana")["plasma_dropped"], 1,
		"la élite suelta plasma")
	assert_eq(_win_against(db, "enemy_larva_acida")["plasma_dropped"], 0,
		"un combate normal jamás paga plasma")
	# Y la run lo acumula:
	var run := RunState.start_new(db, 7)
	run.apply_combat_result({"victory": true, "player_hp": 50, "plasma_dropped": 1})
	assert_eq(run.plasma, 1)


func test_hybrid_survives_save_roundtrip_and_plays() -> void:
	var db := Db.load_all()
	var run := RunState.start_new(db, 21)
	run.plasma = 1
	var esporas := CardInstance.create("card_esporas", run.next_uid)
	run.next_uid += 1
	run.deck.append(esporas)
	run.fuse_cards(run.deck[0].uid, esporas.uid)
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())), db)
	assert_eq(back.plasma, 0)
	var h: CardInstance = null
	for ci in back.deck:
		if ci.is_hybrid():
			h = ci
	assert_ne(h, null, "la híbrida sobrevive el save")
	assert_eq(h.effective_cost(db), 2)
	assert_eq(h.effective_effects(db).size(), 3)
	assert_eq(h.display_name(db), "Dentellada-Miasma")
	# …y es jugable en un combate real tras cargar:
	var e := CombatEngine.new()
	e.start(db, RngService.create(3), Combatant.create("c", 60), [h], ["enemy_escarabajo"])
	var enemy_hp: int = e.enemies[0].hp
	assert_true(e.play_card(e.cards.hand[0], e.enemies[0]), "la híbrida cargada se juega")
	assert_eq(e.enemies[0].hp, enemy_hp - 9, "6 del zarpazo + 3 de esporas")
	assert_eq(e.enemies[0].power_stacks("pudredumbre"), 3, "y aplica el veneno heredado")


func _win_against(db: Db, enemy_id: String) -> Dictionary:
	var e := CombatEngine.new()
	var deck: Array = []
	for i in 8:
		deck.append(CardInstance.create("card_zarpazo", 900 + i))
	e.start(db, RngService.create(21), Combatant.create("tanque", 999), deck, [enemy_id])
	var guard := 0
	while e.phase != CombatEngine.Phase.VICTORY and guard < 60:
		if e.phase == CombatEngine.Phase.PLAYER_MAIN:
			if not e.cards.hand.is_empty() and e.player.energy >= 1 and e.enemies[0].is_alive():
				e.play_card(e.cards.hand[0], e.enemies[0])
			else:
				e.end_turn()
		guard += 1
	return e.result()


func test_toda_fusion_tiene_cara_propia() -> void:
	# LA FOTO TAMBIÉN CAMBIA. Cada peldaño lleva escrito un `_art` con el id de
	# una carta que YA existe en ese mazo (no se generó ninguna ilustración), y
	# ese arte nunca puede ser el de ninguno de los dos que entraron: enseñar la
	# cara de un padre era lo que hacía sentir que fusionar no cambiaba nada.
	#
	# Se recorre el mazo del MAGO entero —29 cartas, 812 pares ordenados— porque
	# es el que más familias mezcla.
	var db := Db.load_all()
	var ids: Array = []
	for t in db.all_cards():
		if t.deck == "mago" and t.implemented:
			ids.append(t.id)
	assert_true(ids.size() > 20, "el mazo del mago está entero")
	var sin_cara := 0
	var cara_de_padre := 0
	for a_id in ids:
		for b_id in ids:
			if a_id == b_id:
				continue
			var born := Amalgam.make(CardInstance.create(String(a_id), 1),
				CardInstance.create(String(b_id), 2), db, 3)
			if born == null:
				continue
			if born.is_hybrid() and born.fusion_art == "":
				sin_cara += 1
			elif born.fusion_art == a_id or born.fusion_art == b_id:
				cara_de_padre += 1
	assert_eq(sin_cara, 0, "ninguna fusión se queda sin ilustración")
	assert_eq(cara_de_padre, 0, "y ninguna enseña la cara de uno de sus padres")


func test_fusionar_el_mismo_par_dos_veces_da_lo_mismo() -> void:
	# La firma de la absorbida se INJERTA en los efectos de la carta que nace. Si
	# esa lista viniera por referencia del JSON cargado (`data/rungs.json`), cada
	# fusión iría engordando la del peldaño y la segunda vez saldría una carta más
	# fuerte que la primera — un desbalance que se acumula durante toda la run y
	# que no salta por ningún sitio.
	var db := Db.load_all()
	var pares := [["card_zarpazo", "card_caparazon"], ["card_chispazo", "card_zarza"],
		["card_letra_cambio", "card_aval"], ["card_muda", "card_esporas"]]
	for par in pares:
		var primera := Amalgam.make(CardInstance.create(String(par[0]), 1),
			CardInstance.create(String(par[1]), 2), db, 3)
		var segunda := Amalgam.make(CardInstance.create(String(par[0]), 4),
			CardInstance.create(String(par[1]), 5), db, 6)
		var tercera := Amalgam.make(CardInstance.create(String(par[0]), 7),
			CardInstance.create(String(par[1]), 8), db, 9)
		assert_eq(segunda.display_name(db), primera.display_name(db),
			"%s: el nombre no cambia al repetir" % String(par[0]))
		assert_eq(segunda.display_text(db), primera.display_text(db),
			"%s: ni las reglas" % String(par[0]))
		assert_eq(tercera.display_text(db), primera.display_text(db),
			"%s: ni a la tercera" % String(par[0]))
		assert_eq(segunda.effective_effects(db).size(),
			primera.effective_effects(db).size(),
			"%s: ni el número de efectos crece" % String(par[0]))
