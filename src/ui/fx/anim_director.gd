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
	"healed", "combatant_died", "symbiosis_triggered", "flip_resolved",
	# El robo del bestiario: las cartas se van al bicho y vuelven cuando cae.
	"card_stolen", "cards_returned",
	# Las tres mecánicas propias de mazo. Cada una tiene su voz: si el traspaso
	# de una deuda o un golpe que atraviesa la coraza suenan igual que cualquier
	# otra cosa, la mecánica no se siente aunque funcione.
	"hipoteca_firmada", "vida_max_pagada", "grieta_abierta",
	"pustula_pincha", "pustula_se_pudre",
]
## De dónde salen y a dónde vuelven las cartas robadas: el mazo de robo, abajo a
## la izquierda (CombatScreen.DECK_POINT). Aquí es constante porque el director
## no conoce la composición de la pantalla.
const DECK_POINT := Vector2(60.0, 1010.0)
## Cuánto vuela la moneda antes de que el resto de la cascada aterrice. Tiene
## que cubrir el COIN_AIR del VFX: el daño de la tirada no puede caer antes que
## la propia moneda — la anticipación es el pago del mazo entero.
const COIN_WAIT := 1.0

var playing: bool = false

var _bus: EventBus
var _shake: CameraShake
var _layer: Control
var _arena: Control                 # pivote que rebota al encajar un golpe
var _resolve_actor: Callable        # (combatant) -> ActorView
## Se llama con el ÍNDICE del impacto dentro de la cascada actual, para que la mano
## pueda encajar cada golpe. Va aquí y no en una suscripción directa al bus porque
## el bus emite mientras el motor resuelve a toda velocidad: suscribirse allí daría
## los cinco golpes de una ráfaga en el mismo frame.
var on_player_hit: Callable = Callable()
## Se llama con (won: bool) cuando la cascada llega a una tirada de moneda. Va
## aquí por la misma razón que on_player_hit: el bus emite mientras el motor
## resuelve a toda velocidad, y la moneda tiene que volar EN SU TURNO de la
## reproducción, no en el frame del click.
var on_flip: Callable = Callable()
var _hits: int = 0
var _steps: Array = []
var _recording: bool = false
var _chain: int = 0                 # eslabón actual, para el pitch ascendente


func setup(bus: EventBus, shake: CameraShake, layer: Control, resolve_actor: Callable,
		arena: Control = null) -> AnimDirector:
	_bus = bus
	_shake = shake
	_layer = layer
	_arena = arena if arena != null else layer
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
	_hits = 0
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
		"card_stolen":
			await _cards_fly(p, true)
		"cards_returned":
			await _cards_fly(p, false)
		"hipoteca_firmada":
			Sfx.play("hipoteca")
		"vida_max_pagada":
			Sfx.play("vida_max")
		"grieta_abierta":
			Sfx.play("grieta")
		"pustula_pincha":
			Sfx.play("pustula")
		"pustula_se_pudre":
			Sfx.play("pustula", 0.7)
		"flip_resolved":
			if on_flip.is_valid():
				on_flip.call(bool(p.get("won", false)))
				await TweenKit.wait(self, COIN_WAIT)
	await TweenKit.wait(self, TweenKit.STEP_GAP)


func _damage(p: Dictionary, is_hit: bool) -> void:
	# Golpe TUYO: la mano lo encaja. El que recibes ya lo cuenta el velo de sangre.
	if is_hit and on_player_hit.is_valid() and _is_player_source(p):
		on_player_hit.call(_hits)
		_hits += 1
	var view := _actor(p.get("target"))
	var amount := int(p.get("hp_lost", p.get("amount", 0)))
	if amount <= 0:
		# Todo absorbido por el bloqueo: sigue mereciendo un golpe seco, sin shake.
		if view != null:
			view.react_block()
			Vfx.ring(_layer, view.hit_point(), SymTheme.BLOCK_BLUE, 150.0, 0.3)
			DamageNumber.spawn(_layer, view.hit_point(), int(p.get("amount", 0)), "block")
		Sfx.play("block")
		return
	# "Peso" del golpe 0..1: manda en partículas, sonido, shake y destello.
	var weight := clampf(float(amount) / 18.0, 0.15, 1.0)
	var color := SymTheme.DMG_RED if is_hit else SymTheme.PUDRE_GREEN
	if view != null:
		var at: Vector2 = view.hit_point()
		view.react_hit()
		Vfx.impact(_layer, at, color, weight)
		Vfx.splatter(_layer, at, SymTheme.FLESH_VIOLET.lightened(0.15), weight)
		DamageNumber.spawn(_layer, at, amount, "damage" if is_hit else "poison")
	# Recibir NO se siente igual que pegar. Si el golpeado eres tú, la pantalla
	# se llena de sangre por los bordes y la escena rebota: es la señal
	# inequívoca de a quién le ha pasado.
	var on_player: bool = view != null and view.kind == "player"
	if not is_hit:
		Sfx.play("pudredumbre")
	elif weight > 0.85:
		Sfx.play("crit")
		Vfx.screen_flash(_layer, color, 0.22, 0.25)
	elif weight > 0.5:
		Sfx.play("hit_hard")
	else:
		Sfx.play("hit")
	if on_player:
		# RECIBIR tiene que doler en pantalla (28 jul: "que se vea mucho más"):
		# velo de sangre denso, destello rojo de borde a borde y la arena
		# encajando el golpe entero.
		Vfx.blood_veil(_layer, 0.55 + 0.45 * weight)
		Vfx.screen_flash(_layer, SymTheme.DMG_RED, 0.22 + 0.3 * weight, 0.3)
		Vfx.punch(_arena, 0.06 + 0.08 * weight)
	if _shake != null:
		# Encajar un golpe sacude MUCHO más que darlo.
		_shake.add_trauma(TweenKit.trauma_for(amount) * (2.6 if on_player else 1.0))
	# Hitstop: congela el juego un instante para que el golpe pese. Los timers
	# del director ignoran time_scale, así que la reproducción no se cuelga.
	#
	# `Engine.time_scale` es GLOBAL y esto es una corrutina: si la pantalla cambia
	# mientras dura el instante congelado, este nodo muere, la corrutina se corta
	# y el reloj del juego SE QUEDA A CERO para siempre. Eso es lo que dejaba la
	# partida colgada al salir del tutorial —barrido que no avanza, animaciones
	# repitiéndose, botones que no responden— y no había ningún error en consola.
	# Por eso se restaura también en `_exit_tree`.
	var stop := TweenKit.hitstop_for(amount)
	Engine.time_scale = 0.0
	await TweenKit.wait(self, stop)
	if is_instance_valid(self):
		Engine.time_scale = 1.0


## EL RELOJ VUELVE SIEMPRE. Da igual por dónde se haya ido este nodo: si se lo
## llevó un cambio de pantalla a mitad de hitstop, el mundo no se queda parado.
func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _block(p: Dictionary) -> void:
	var view := _actor(p.get("target"))
	var amount := int(p.get("amount", 0))
	if view != null and amount > 0:
		view.react_block()
		Vfx.ring(_layer, view.hit_point(), SymTheme.BLOCK_BLUE, 170.0, 0.32)
		DamageNumber.spawn(_layer, view.hit_point(), amount, "block")
	Sfx.play("block")


func _heal(p: Dictionary) -> void:
	var view := _actor(p.get("target"))
	var amount := int(p.get("amount", 0))
	if view != null and amount > 0:
		Vfx.ring(_layer, view.hit_point(), SymTheme.PUDRE_GREEN, 140.0, 0.45)
		DamageNumber.spawn(_layer, view.hit_point(), amount, "heal")
	Sfx.play("heal")


func _power(p: Dictionary) -> void:
	var view := _actor(p.get("target"))
	var id := String(p.get("power", ""))
	if view != null:
		var at: Vector2 = view.hit_point() - Vector2(0.0, 40.0)
		Vfx.impact(_layer, at, SymTheme.power_color(id), 0.3)
		DamageNumber.spawn(_layer, at, int(p.get("stacks", 0)), "power")
		# Estados del mago con sello dibujado: la estampa se clava sobre el
		# bicho, como el sello de deuda — el estado entra dibujado, no tintado.
		Vfx.seal_stamp(_layer, view.hit_point(), id)
	Sfx.play("pudredumbre")


## EL ROBO, y su vuelta. Se ve como lo que es: algo que sale de tu mazo y viaja
## hasta el bicho (o al revés cuando cae). Sin esto el jugador vería aparecer
## "Robo 4" donde ponía "Robo 6" y no sabría qué le ha pasado.
func _cards_fly(p: Dictionary, stolen: bool) -> void:
	var thief := _actor(p.get("source"))
	var amount := int(p.get("amount", 0))
	if amount <= 0:
		return
	var at_enemy: Vector2 = thief.hit_point() if thief != null else _layer.size * 0.5
	var color := SymTheme.CHITIN_AMBER if stolen else SymTheme.BLOCK_BLUE
	for i in amount:
		_fly_card(DECK_POINT if stolen else at_enemy,
			at_enemy if stolen else DECK_POINT, color)
		await TweenKit.wait(self, 0.09)
	DamageNumber.spawn(_layer, at_enemy, amount, "power")
	Sfx.play("card_hover" if stolen else "card_draw")
	if _shake != null and stolen:
		_shake.add_trauma(0.2)
	await TweenKit.wait(self, 0.32)


## Una carta boca abajo volando. No se reutiliza `Vfx.projectile` porque eso
## lanza BOLAS elementales (el arte del mago): lo que aquí tiene que leerse es
## una carta, no un hechizo.
func _fly_card(from: Vector2, to: Vector2, color: Color) -> void:
	var card := Panel.new()
	card.add_theme_stylebox_override("panel",
		SymTheme.panel_style(SymTheme.SURFACE, color, 3, 5))
	card.size = Vector2(46.0, 64.0)
	card.pivot_offset = card.size / 2.0
	card.position = from - card.size / 2.0
	card.z_index = 260
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(card)
	var tw := card.create_tween()
	tw.set_parallel(true)
	tw.tween_property(card, "position", to - card.size / 2.0, 0.4) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(card, "rotation", TAU * 0.75, 0.4)
	tw.tween_property(card, "scale", Vector2(0.4, 0.4), 0.4).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(card.queue_free)


func _died(p: Dictionary) -> void:
	var view := _actor(p.get("target"))
	if view != null:
		Vfx.death_cloud(_layer, view.hit_point(), SymTheme.FLESH_VIOLET.lightened(0.2))
		view.die()
	Sfx.play("death")
	Vfx.screen_flash(_layer, SymTheme.BG_DEEP, 0.4, 0.5)
	if _shake != null:
		_shake.add_trauma(0.45)


## GDD §7: cada eslabón de la cadena sube un semitono. Y cada eslabón pega más
## fuerte que el anterior — la cadena tiene que sentirse como una bola de nieve.
func _symbiosis() -> void:
	_chain += 1
	Sfx.play("symbiosis", pow(TweenKit.SEMITONE, float(_chain)), 2.0)
	var center := _layer.size / 2.0
	Vfx.milestone(_layer, center, SymTheme.PUDRE_GREEN)
	if _shake != null:
		_shake.add_trauma(0.25 + 0.06 * float(_chain))


## El jugador es quien NO es un enemigo con vista propia; se resuelve por el mismo
## mapa que ya usa el director para colocar los efectos.
func _is_player_source(p: Dictionary) -> bool:
	var v := _actor(p.get("source"))
	return v != null and v.kind == "player"


## Duck-typing a propósito (28 jul): el jugador dejó de ser un ActorView — su
## vida es un ArmHealth — pero el director no necesita saber de qué clase es,
## sólo que sepa decir dónde le duele y reaccionar al golpe.
func _actor(combatant) -> Control:
	if combatant == null or not _resolve_actor.is_valid():
		return null
	var v = _resolve_actor.call(combatant)
	if v is Control and is_instance_valid(v) and (v as Control).has_method("hit_point"):
		return v
	return null
