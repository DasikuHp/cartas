class_name Power
extends RefCounted
## Base de power/status: stacks + hooks suscritos al EventBus del combate en el
## momento de adquisición (eso fija el orden R4). Los hooks NUNCA resuelven efectos
## inline: encolan acciones (R2).

var id: String = ""
var stacks: int = 0
var owner = null        # Combatant
var engine = null       # CombatEngine (duck-typed en tests)
var _listens: Array = []


func attach(p_engine, p_owner) -> void:
	engine = p_engine
	owner = p_owner
	_on_attach()


func _on_attach() -> void:
	pass  # las subclases registran aquí sus _listen()


func _listen(event: String, cb: Callable) -> void:
	engine.bus.subscribe(event, cb)
	_listens.append([event, cb])


func detach() -> void:
	for pair in _listens:
		engine.bus.unsubscribe(pair[0], pair[1])
	_listens.clear()
	owner = null
	engine = null
