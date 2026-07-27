extends TestCase
## Simbionte(X) (GDD §4.2, D8): zona de evaluación declarada POR CARTA
## (played_this_combat | in_hand), condición evaluada al jugar, efectos extra en
## la misma FIFO. Sin zona "en juego" — no hay permanentes.

var _uid: int = 0


func _deck(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		_uid += 1
		out.append(CardInstance.create(id, _uid))
	return out


## Deck de exactamente 5 cartas → la mano inicial ES el deck (orden aparte).
func _engine(deck: Array, seed_val: int = 11) -> CombatEngine:
	var e := CombatEngine.new()
	e.start(Db.load_all(), RngService.create(seed_val), Combatant.create("c", 60), deck, ["enemy_escarabajo"])
	return e


func _find(e: CombatEngine, template_id: String) -> CardInstance:
	for ci in e.cards.hand:
		if ci.template_id == template_id:
			return ci
	return null


func test_played_this_combat_inactive_without_host() -> void:
	var e := _engine(_deck(["card_vaina_espinosa", "card_caparazon", "card_caparazon", "card_secrecion", "card_secrecion"]))
	e.play_card(_find(e, "card_vaina_espinosa"), null)
	assert_eq(e.player.block, 4, "efecto base")
	assert_eq(e.player.power_stacks("thorns"), 0,
		"sin fauces jugada este combate, la simbiosis NO dispara")


func test_played_this_combat_active_after_host() -> void:
	var e := _engine(_deck(["card_vaina_espinosa", "card_zarpazo", "card_caparazon", "card_secrecion", "card_secrecion"]))
	var triggers: Array = []
	e.bus.subscribe("symbiosis_triggered", func(p): triggers.append(p["card"].template_id))
	e.play_card(_find(e, "card_zarpazo"), e.enemies[0])
	e.play_card(_find(e, "card_vaina_espinosa"), null)
	assert_eq(e.player.power_stacks("thorns"), 2,
		"fauces jugada este combate → +2 Espinas")
	assert_eq(triggers, ["card_vaina_espinosa"], "el bus anuncia la simbiosis (juice fase 2)")


func test_in_hand_by_card_id() -> void:
	# Con Secreción en mano: Néctar roba 1 (la mano se rellena tras jugarlo).
	var e := _engine(_deck(["card_nectar_simbiotico", "card_secrecion", "card_zarpazo", "card_zarpazo", "card_caparazon"]))
	e.play_card(_find(e, "card_nectar_simbiotico"), e.enemies[0])
	assert_eq(e.cards.hand.size(), 5, "4 restantes + 1 robada por simbiosis")
	assert_eq(e.enemies[0].power_stacks("pudredumbre"), 2, "el efecto base también resuelve")
	# Sin Secreción en mano: no roba.
	var e2 := _engine(_deck(["card_nectar_simbiotico", "card_zarpazo", "card_zarpazo", "card_caparazon", "card_caparazon"]))
	e2.play_card(_find(e2, "card_nectar_simbiotico"), e2.enemies[0])
	assert_eq(e2.cards.hand.size(), 4, "sin huésped en mano no hay robo")


func test_in_hand_by_family() -> void:
	var e := _engine(_deck(["card_ala_portadora", "card_esporas", "card_zarpazo", "card_zarpazo", "card_caparazon"]))
	e.play_card(_find(e, "card_ala_portadora"), null)
	assert_eq(e.cards.hand.size(), 5, "glándulas en mano → roba 1")
	var e2 := _engine(_deck(["card_ala_portadora", "card_zarpazo", "card_zarpazo", "card_caparazon", "card_caparazon"]))
	e2.play_card(_find(e2, "card_ala_portadora"), null)
	assert_eq(e2.cards.hand.size(), 4, "sin glándulas en mano no roba")


func test_own_instance_does_not_satisfy_its_condition() -> void:
	# Dos Néctares y ninguna Secreción: jugar uno no se cuenta a sí mismo, y el
	# OTRO Néctar en mano tampoco es Secreción → no roba.
	var e := _engine(_deck(["card_nectar_simbiotico", "card_nectar_simbiotico", "card_zarpazo", "card_zarpazo", "card_caparazon"]))
	e.play_card(_find(e, "card_nectar_simbiotico"), e.enemies[0])
	assert_eq(e.cards.hand.size(), 4, "la propia carta no es su huésped")


func test_hybrid_inherits_symbiosis_blocks() -> void:
	var db := Db.load_all()
	# Vaina espinosa (caparazon) + Secreción (membranas): par compatible; la
	# híbrida hereda el bloque symbiosis de la Vaina.
	var h := Fusion.fuse(CardInstance.create("card_vaina_espinosa", 1),
		CardInstance.create("card_secrecion", 2), db, 3)
	assert_eq(h.effective_symbiosis(db).size(), 1, "hereda el bloque symbiosis del padre")
	var deck: Array = [h]
	deck.append_array(_deck(["card_zarpazo", "card_caparazon", "card_caparazon", "card_secrecion"]))
	var e := _engine(deck)
	e.play_card(_find(e, "card_zarpazo"), e.enemies[0])
	var hybrid: CardInstance = null
	for ci in e.cards.hand:
		if ci.is_hybrid():
			hybrid = ci
	assert_ne(hybrid, null)
	e.play_card(hybrid, null)
	assert_eq(e.player.power_stacks("thorns"), 2,
		"la simbiosis heredada dispara en la híbrida")
	assert_eq(e.player.block, 4, "y sus efectos base combinados resuelven (block de la Vaina)")
