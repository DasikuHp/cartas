extends TestCase
## Powers: veneno decae, espinas reacciona vía cola sin rebote infinito, fuerza
## apila, regen cura con tope, y el orden de powers es el de adquisición (R4).


class StubEngine:
	extends RefCounted
	var bus := EventBus.new()
	var queue := ActionQueue.new()


func test_pudredumbre_ticks_and_decays() -> void:
	var e := StubEngine.new()
	var c := Combatant.create("victima", 20)
	c.add_power(e, "pudredumbre", 3)
	for i in 3:
		e.bus.emit_event("turn_ended", {"who": c})
		e.queue.resolve_all(e)
	assert_eq(c.hp, 20 - 3 - 2 - 1, "veneno hace 3,2,1")
	assert_eq(c.get_power("pudredumbre"), null, "el veneno agotado se retira")
	e.bus.emit_event("turn_ended", {"who": c})
	e.queue.resolve_all(e)
	assert_eq(c.hp, 14, "sin veneno ya no hay tick")


func test_pudredumbre_ignores_block() -> void:
	var e := StubEngine.new()
	var c := Combatant.create("victima", 20)
	c.gain_block(10)
	c.add_power(e, "pudredumbre", 4)
	e.bus.emit_event("turn_ended", {"who": c})
	e.queue.resolve_all(e)
	assert_eq(c.hp, 16, "el veneno ignora el block")
	assert_eq(c.block, 10, "el block queda intacto")


func test_thorns_reacts_through_queue() -> void:
	var e := StubEngine.new()
	var erizo := Combatant.create("erizo", 20)
	var atacante := Combatant.create("atacante", 20)
	erizo.add_power(e, "thorns", 3)
	e.queue.enqueue(Actions.damage(atacante, erizo, 5, true))
	e.queue.resolve_all(e)
	assert_eq(erizo.hp, 15)
	assert_eq(atacante.hp, 17, "espinas devuelve 3 al atacante")


func test_two_thorns_do_not_bounce_forever() -> void:
	var e := StubEngine.new()
	var a := Combatant.create("a", 30)
	var b := Combatant.create("b", 30)
	a.add_power(e, "thorns", 2)
	b.add_power(e, "thorns", 2)
	e.queue.enqueue(Actions.damage(a, b, 5, true))
	e.queue.resolve_all(e)
	assert_eq(b.hp, 25, "b recibe el ataque")
	assert_eq(a.hp, 28, "a recibe SOLO el contraataque de espinas")
	assert_eq(e.queue.size(), 0, "sin rebote infinito: el contraataque no es ataque")


func test_strength_stacks_accumulate() -> void:
	var e := StubEngine.new()
	var c := Combatant.create("bicho", 20)
	c.add_power(e, "strength", 2)
	c.add_power(e, "strength", 3)
	assert_eq(c.power_stacks("strength"), 5, "mismos powers apilan stacks")
	assert_eq(c.powers.size(), 1)


func test_regen_heals_capped_and_decays() -> void:
	var e := StubEngine.new()
	var c := Combatant.create("bicho", 20)
	c.hp = 16
	c.add_power(e, "regen", 3)
	e.bus.emit_event("turn_started", {"who": c})
	e.queue.resolve_all(e)
	assert_eq(c.hp, 19, "cura 3")
	e.bus.emit_event("turn_started", {"who": c})
	e.queue.resolve_all(e)
	assert_eq(c.hp, 20, "cura 2 pero el tope es max_hp")
	assert_eq(c.power_stacks("regen"), 1)


func test_power_order_is_acquisition_order() -> void:
	var e := StubEngine.new()
	var c := Combatant.create("bicho", 20)
	c.add_power(e, "strength", 1)
	c.add_power(e, "pudredumbre", 1)
	c.add_power(e, "thorns", 1)
	var ids: Array = []
	for p in c.powers:
		ids.append(p.id)
	assert_eq(ids, ["strength", "pudredumbre", "thorns"], "R4: orden de adquisición estable")


func test_clear_powers_detaches_listeners() -> void:
	var e := StubEngine.new()
	var c := Combatant.create("bicho", 20)
	c.add_power(e, "pudredumbre", 5)
	c.clear_powers()
	assert_eq(c.powers, [])
	e.bus.emit_event("turn_ended", {"who": c})
	e.queue.resolve_all(e)
	assert_eq(c.hp, 20, "sin listeners tras clear_powers")
