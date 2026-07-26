class_name EventBus
extends RefCounted
## Pub/sub puro con Callables. Orden de emisión = orden de suscripción (regla R4:
## los powers reaccionan en orden determinista de adquisición). Sin nodos, sin señales
## de escena: la lógica corre headless.

var _subs: Dictionary = {}


func subscribe(event: String, cb: Callable) -> void:
	if not _subs.has(event):
		_subs[event] = []
	_subs[event].append(cb)


func unsubscribe(event: String, cb: Callable) -> void:
	if _subs.has(event):
		_subs[event].erase(cb)


func emit_event(event: String, payload: Dictionary) -> void:
	if not _subs.has(event):
		return
	# Copia defensiva: un callback puede suscribir/desuscribir durante la emisión
	# sin alterar la tanda en curso.
	var listeners: Array = _subs[event].duplicate()
	for cb in listeners:
		if cb.is_valid():
			cb.call(payload)


func listener_count(event: String) -> int:
	return _subs.get(event, []).size()
