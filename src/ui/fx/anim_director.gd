class_name AnimDirector
extends Node
## Reproduce la cascada de resolución paso a paso SIN tocar el motor.
##
## El problema: ActionQueue.resolve_all() (action_queue.gd:33) drena toda la
## cadena de forma síncrona dentro de play_card(), así que la UI sólo veía el
## estado final — el número saltaba de 61 a 47 y ya. El GDD §7 pide justo lo
## contrario: "la cola se anima trigger a trigger".
##
## La solución sin reescribir src/core/ (que tiene 66 tests en verde): GRABAR y
## REPRODUCIR. Se graban los eventos del EventBus mientras el motor resuelve a
## toda velocidad, y después se reproducen con await, uno a uno, con su hitstop,
## su shake, su número y su sonido. Al terminar se reconcilia con el estado real
## del motor, que es siempre la verdad.

signal finished

## Eventos que producen un paso visible. El orden de emisión ya es determinista
## (event_bus.gd:21-29), así que la grabación conserva el orden causal.
const WATCHED := [
	"damage_dealt", "hp_lost", "block_gained", "power_applied",
	"healed", "combatant_died", "symbiosis_triggered",
]

var playing: bool = false

var _bus: EventBus
var _shake: CameraShake
var _layer: Control
var _resolve_actor: Callable        # (combatant) -> ActorView
var _steps: Array = []
var _recording: bool = false
var _chain: int = 0                 # eslabón actual, para el pitch ascendente


func setup(bus: EventBus, shake: CameraShake, layer: Control, resolve_actor: Callable) -> AnimDirector:
	_bus = bus
	_shake = shake
	_layer = layer
	_resolve_actor = resolve_actor
	for ev in WATCHED:
		# bind conserva el nombre del evento en el payload grabado.
		bus.subscribe(ev, _record.bind(ev))
	return self


func _record(payload: Dictionary, event: String) -> void:
	if not _recording:
		return
	_steps.append({"event": event, "payload": payload})


## Ejecuta `action` grabando todo lo que emita, y después lo reproduce.
## Devuelve lo que devolviera `action` (p.ej. el bool de play_card).
func run(action: Callable) -> Variant:
	_steps.clear()
	_recording = true
	var result: Variant = action.call()
	_recording = false
	return result


## Reproduce lo grabado. Es una corrutina: hay que await-earla.
func playback() -> void:
	playing = true
	_chain = 0
	for step in _steps:
		await _play_step(step["event"], step["payload"])
	_steps.clear()
	playing = false
	finished.emit()


func _play_step(event: String, p: Dictionary) -> void:
	match event:
		"damage_dealt":
			await _damage(p, true)
		"hp_lost":
			await _damage(p, false)
		"block_gained":
			_block(p)
		"healed":
			_heal(p)
		"power_applied":
			_power(p)
		"combatant_died":
			_died(p)
		"symbiosis_triggered":
			_symbiosis()
	await TweenKit.wait(self, TweenKit.STEP_GAP)


func _damage(p: Dictionary, is_hit: bool) -> void:
	var view := _actor(p.get("target"))
	var amount := int(p.get("hp_lost", p.get("amount", 0)))
	if amount <= 0:
		# Todo absorbido por el bloqueo: sigue mereciendo un golpe seco, sin shake.
		if view != null:
			view.react_block()
			DamageNumber.spawn(_layer, view.hit_point(), int(p.get("amount", 0)), "block")
		Sfx.play("block")
		return
	if view != null:
		view.react_hit()
		DamageNumber.spawn(_layer, view.hit_point(), amount,
			"damage" if is_hit else "poison")
	Sfx.play("hit" if is_hit else "power", 1.0, 0.0)
	if _shake != null:
		_shake.add_trauma(TweenKit.trauma_for(amount))
	# Hitstop: congela el juego un instante para que el golpe pese. Los timers
	# del director ignoran time_scale, así que la reproducción no se cuelga.
	var stop := TweenKit.hitstop_for(amount)
	Engine.time_scale = 0.0
	await TweenKit.wait(self, stop)
	Engine.time_scale = 1.0


func _block(p: Dictionary) -> void:
	var view := _actor(p.get("target"))
	var amount := int(p.get("amount", 0))
	if view != null and amount > 0:
		view.react_block()
		DamageNumber.spawn(_layer, view.hit_point(), amount, "block")
	Sfx.play("block")


func _heal(p: Dictionary) -> void:
	var view := _actor(p.get("target"))
	var amount := int(p.get("amount", 0))
	if view != null and amount > 0:
		DamageNumber.spawn(_layer, view.hit_point(), amount, "heal")
	Sfx.play("heal")


func _power(p: Dictionary) -> void:
	var view := _actor(p.get("target"))
	if view != null:
		DamageNumber.spawn(_layer, view.hit_point() - Vector2(0.0, 40.0),
			int(p.get("stacks", 0)), "power")
	Sfx.play("power")


func _died(p: Dictionary) -> void:
	var view := _actor(p.get("target"))
	if view != null:
		view.die()
	Sfx.play("death")
	if _shake != null:
		_shake.add_trauma(0.45)


## GDD §7: cada eslabón de la cadena sube un semitono.
func _symbiosis() -> void:
	_chain += 1
	Sfx.play("symbiosis", pow(TweenKit.SEMITONE, float(_chain)), 2.0)
	if _shake != null:
		_shake.add_trauma(0.25)


func _actor(combatant) -> ActorView:
	if combatant == null or not _resolve_actor.is_valid():
		return null
	var v = _resolve_actor.call(combatant)
	return v if v is ActorView and is_instance_valid(v) else null
