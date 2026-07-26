extends TestCase
## EventBus: orden de suscripción (base de R4), unsubscribe, payload.

var _log: Array = []


func _listener_a(payload: Dictionary) -> void:
	_log.append("a:" + str(payload.get("n", "")))


func _listener_b(payload: Dictionary) -> void:
	_log.append("b:" + str(payload.get("n", "")))


func test_emission_order_is_subscription_order() -> void:
	_log.clear()
	var bus := EventBus.new()
	bus.subscribe("evt", _listener_a)
	bus.subscribe("evt", _listener_b)
	bus.emit_event("evt", {"n": 1})
	assert_eq(_log, ["a:1", "b:1"], "orden de emisión = orden de suscripción")
	_log.clear()
	var bus2 := EventBus.new()
	bus2.subscribe("evt", _listener_b)
	bus2.subscribe("evt", _listener_a)
	bus2.emit_event("evt", {"n": 2})
	assert_eq(_log, ["b:2", "a:2"], "orden inverso produce el otro resultado")


func test_unsubscribe() -> void:
	_log.clear()
	var bus := EventBus.new()
	bus.subscribe("evt", _listener_a)
	bus.subscribe("evt", _listener_b)
	bus.unsubscribe("evt", _listener_a)
	bus.emit_event("evt", {"n": 3})
	assert_eq(_log, ["b:3"], "el desuscrito no recibe")


func test_emit_without_listeners_is_noop() -> void:
	var bus := EventBus.new()
	bus.emit_event("nadie", {})
	assert_true(true, "no debe petar")
	assert_eq(bus.listener_count("nadie"), 0)
