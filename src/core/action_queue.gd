class_name ActionQueue
extends RefCounted
## Cola central de resolución (D4). REGLAS — contrato del GDD §5, un test por regla:
## R1 — Las acciones se resuelven en orden FIFO estricto de encolado.
## R2 — Las reacciones (powers que responden a un evento) se encolan al FINAL;
##      nada interrumpe la acción en curso.
## R3 — Toda acción re-valida su objetivo al resolverse; objetivo muerto/inexistente
##      → se anula y emite `action_fizzled`.
## R4 — Varios powers ante el mismo evento reaccionan en orden determinista de
##      adquisición (orden de suscripción al EventBus), nunca orden de escena.
## R5 — La cola se drena por completo antes de cualquier cambio de fase de la FSM.
## R6 — Una acción anulada por R3 no emite eventos de resolución (no genera reacciones).
##
## Sin prioridades ni interrupciones: YAGNI hasta que una carta las pida (D4).

var _queue: Array = []
var _resolving: bool = false


func enqueue(action: GameAction) -> void:
	# R2: append al final SIEMPRE — también para reacciones encoladas mid-drenado.
	_queue.append(action)


func size() -> int:
	return _queue.size()


func clear() -> void:
	_queue.clear()


func resolve_all(engine) -> void:
	# Reentrada: si ya estamos drenando, lo recién encolado lo procesará el drenado
	# en curso (R1+R2); no se abre un segundo bucle.
	if _resolving:
		return
	_resolving = true
	while not _queue.is_empty():
		var action: GameAction = _queue.pop_front()
		if action.is_valid(engine):
			action.resolve(engine)
		else:
			# R3+R6: anulada — solo se señala el fizzle, jamás eventos de resolución.
			engine.bus.emit_event("action_fizzled", {"action": action})
	_resolving = false
