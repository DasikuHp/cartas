extends TestCase
## T1-T6: un test por regla de resolución de la cola (GDD §5).

var _log: Array = []


class StubFighter:
	extends RefCounted
	var hp: int = 20

	func is_alive() -> bool:
		return hp > 0

	func take_damage(n: int) -> int:
		var lost: int = min(hp, n)
		hp -= lost
		return lost

	func heal(n: int) -> void:
		hp += n


class StubEngine:
	extends RefCounted
	var bus := EventBus.new()
	var queue := ActionQueue.new()


class LogAction:
	extends GameAction
	var tag: String
	var sink: Array

	func _init(p_tag: String, p_sink: Array) -> void:
		tag = p_tag
		sink = p_sink

	func resolve(_engine) -> void:
		sink.append(tag)


class ReactingAction:
	extends GameAction
	## Al resolverse encola otra acción — simula una reacción mid-drenado (R2).
	var tag: String
	var sink: Array

	func _init(p_tag: String, p_sink: Array) -> void:
		tag = p_tag
		sink = p_sink

	func resolve(engine) -> void:
		sink.append(tag)
		engine.queue.enqueue(LogAction.new(tag + "_reaccion", sink))


func test_r1_fifo_order() -> void:
	_log.clear()
	var e := StubEngine.new()
	e.queue.enqueue(LogAction.new("a", _log))
	e.queue.enqueue(LogAction.new("b", _log))
	e.queue.enqueue(LogAction.new("c", _log))
	e.queue.resolve_all(e)
	assert_eq(_log, ["a", "b", "c"], "R1: orden FIFO estricto")


func test_r2_reaction_goes_to_back() -> void:
	_log.clear()
	var e := StubEngine.new()
	e.queue.enqueue(ReactingAction.new("golpe", _log))
	e.queue.enqueue(LogAction.new("ya_encolada", _log))
	e.queue.resolve_all(e)
	assert_eq(_log, ["golpe", "ya_encolada", "golpe_reaccion"],
		"R2: la reacción se resuelve DESPUÉS de lo ya encolado")


func test_r3_dead_target_fizzles() -> void:
	var e := StubEngine.new()
	var victima := StubFighter.new()
	victima.hp = 5
	var fizzles: Array = []
	e.bus.subscribe("action_fizzled", func(p): fizzles.append(p["action"].kind))
	e.queue.enqueue(Actions.damage(null, victima, 10))   # la mata
	e.queue.enqueue(Actions.damage(null, victima, 10))   # llega tarde → R3
	e.queue.resolve_all(e)
	assert_eq(victima.hp, 0)
	assert_eq(fizzles, ["damage"], "R3: la segunda acción se anula con action_fizzled")


func test_r4_reaction_order_is_subscription_order() -> void:
	_log.clear()
	var e := StubEngine.new()
	# Dos "powers" (listeners) reaccionan al mismo evento encolando acciones:
	# el orden de llegada a la cola = orden de suscripción, determinista.
	e.bus.subscribe("evento", func(_p): e.queue.enqueue(LogAction.new("power_A", _log)))
	e.bus.subscribe("evento", func(_p): e.queue.enqueue(LogAction.new("power_B", _log)))
	e.bus.emit_event("evento", {})
	e.queue.resolve_all(e)
	assert_eq(_log, ["power_A", "power_B"], "R4: orden de adquisición")


func test_r5_queue_fully_drained() -> void:
	_log.clear()
	var e := StubEngine.new()
	# Cadena de reacciones anidadas: resolve_all no devuelve el control hasta vaciar.
	e.queue.enqueue(ReactingAction.new("uno", _log))
	e.queue.enqueue(ReactingAction.new("dos", _log))
	e.queue.resolve_all(e)
	assert_eq(e.queue.size(), 0, "R5: cola vacía al devolver el control (la FSM puede cambiar de fase)")
	assert_eq(_log.size(), 4)


func test_r6_fizzled_emits_no_resolution_events() -> void:
	var e := StubEngine.new()
	var muerto := StubFighter.new()
	muerto.hp = 0
	var reacciones: Array = []
	# Un power que reaccionaría al daño si el evento llegara a emitirse:
	e.bus.subscribe("damage_dealt", func(_p): reacciones.append("espinas"))
	e.queue.enqueue(Actions.damage(null, muerto, 5))
	e.queue.resolve_all(e)
	assert_eq(reacciones, [], "R6: la acción anulada no emite damage_dealt ni genera reacciones")
