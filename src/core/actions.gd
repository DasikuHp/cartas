class_name Actions
extends RefCounted
## Acciones concretas como inner classes + fábricas estáticas. Cada resolve emite
## sus eventos en engine.bus; las reacciones de powers se encolan (R2), nunca se
## ejecutan inline.


class DamageAction:
	extends GameAction
	var amount: int = 0
	## true solo para ataques (cartas attack, moves attack de enemigos). Espinas
	## reacciona únicamente a ataques; su contraataque va con false → no rebota.
	var is_attack: bool = false
	## LA GRIETA DEL MAGO: el golpe atraviesa la coraza. Sigue siendo un ataque
	## —dispara Espinas, cuenta como golpe— pero el bloqueo no lo toca.
	var pierce: bool = false

	func _init() -> void:
		kind = "damage"

	func resolve(engine) -> void:
		var dealt: int = amount
		if pierce:
			# Se mide la vida ANTES y DESPUÉS: `lose_hp` recorta a cero, y sin esto
			# el remate anunciaba "12" sobre un bicho que sólo tenía 2 de vida.
			var antes: int = target.hp
			target.lose_hp(amount)
			dealt = antes - target.hp
		else:
			dealt = target.take_damage(amount)
		engine.bus.emit_event("damage_dealt", {
			"source": source, "target": target, "amount": amount, "hp_lost": dealt,
			"is_attack": is_attack,
		})
		if not target.is_alive():
			engine.bus.emit_event("combatant_died", {"target": target, "source": source})


class PagarVidaMaxAction:
	extends GameAction
	## PAGAR CON TECHO. Baja el máximo de vida, permanente, y arrastra la vida
	## actual si se quedaba por encima. NO emite daño: no rompe la racha de no-hit
	## y no dispara nada de lo que reacciona a que te peguen. No te han pegado —
	## te has gastado.
	var amount: int = 0

	func _init() -> void:
		kind = "pagar_vida_max"

	func resolve(engine) -> void:
		var antes: int = target.max_hp
		target.max_hp = maxi(1, target.max_hp - amount)
		target.hp = mini(target.hp, target.max_hp)
		engine.bus.emit_event("vida_max_pagada", {
			"target": target, "amount": antes - target.max_hp, "max_hp": target.max_hp,
		})


class TraspasarDeudaAction:
	extends GameAction
	## LA HIPOTECA, en UNA sola acción. Antes eran dos encoladas por separado —
	## ponerle la hipoteca a él y quitarte a ti la deuda— y si el bicho moría con
	## los golpes de la misma carta, la primera fizzlaba por objetivo muerto y la
	## segunda se ejecutaba igual: te borraba la deuda entera GRATIS. Juntas, o se
	## hacen las dos o no se hace ninguna.

	func _init() -> void:
		kind = "traspasar_deuda"

	func resolve(engine) -> void:
		var stacks: int = source.power_stacks("deuda")
		if stacks <= 0 or target == null or not target.is_alive():
			return
		target.add_power(engine, "hipoteca", stacks)
		var p = source.get_power("deuda")
		if p != null:
			source.remove_power(p)
		engine.bus.emit_event("hipoteca_firmada", {"stacks": stacks, "target": target})


class QuitarPowerAction:
	extends GameAction
	## Arranca un estado entero, sin decaerlo. Lo usa la HIPOTECA: la deuda no se
	## reduce, cambia de dueño.
	var power_id: String = ""

	func _init() -> void:
		kind = "quitar_power"

	func resolve(engine) -> void:
		var p = target.get_power(power_id)
		if p != null:
			target.remove_power(p)
			engine.bus.emit_event("power_removed", {"target": target, "power": power_id})


class LoseHpAction:
	extends GameAction
	## Daño directo que IGNORA el block (veneno). No es un ataque: no dispara Espinas.
	var amount: int = 0

	func _init() -> void:
		kind = "lose_hp"

	func resolve(engine) -> void:
		target.lose_hp(amount)
		engine.bus.emit_event("hp_lost", {"target": target, "amount": amount})
		if not target.is_alive():
			engine.bus.emit_event("combatant_died", {"target": target, "source": source})


class HealAction:
	extends GameAction
	var amount: int = 0

	func _init() -> void:
		kind = "heal"

	func resolve(engine) -> void:
		target.heal(amount)
		engine.bus.emit_event("healed", {"target": target, "amount": amount})


class BlockAction:
	extends GameAction
	var amount: int = 0

	func _init() -> void:
		kind = "block"

	func resolve(engine) -> void:
		target.gain_block(amount)
		engine.bus.emit_event("block_gained", {"target": target, "amount": amount})


class ApplyPowerAction:
	extends GameAction
	var power_id: String = ""
	var stacks: int = 0

	func _init() -> void:
		kind = "apply_power"

	func resolve(engine) -> void:
		target.add_power(engine, power_id, stacks)
		engine.bus.emit_event("power_applied", {
			"target": target, "power": power_id, "stacks": stacks, "source": source,
		})


class PayDebtAction:
	extends GameAction
	## Paga DEUDA del objetivo. La MORA bloquea el pago (espejo de cómo la
	## Gangrena congela la Pudredumbre) salvo `force` — EL RESCATE paga a pesar de
	## la mora, que se queda puesta. Pagar a 0 QUITA el power: nada de deudas
	## fantasma de 0 stacks resucitando con el interés del turno.
	var amount: int = 0
	var force: bool = false

	func _init() -> void:
		kind = "pay_debt"

	func resolve(engine) -> void:
		var deuda: Power = target.get_power("deuda")
		if deuda == null:
			return
		if target.power_stacks("mora") > 0 and not force:
			engine.bus.emit_event("debt_pay_blocked", {"target": target, "amount": amount})
			return
		var paid: int = mini(amount, deuda.stacks)
		deuda.stacks -= paid
		if deuda.stacks <= 0:
			target.remove_power(deuda)
		engine.bus.emit_event("debt_paid", {"target": target, "amount": paid})


class DrawAction:
	extends GameAction
	var amount: int = 0

	func _init() -> void:
		kind = "draw"

	func is_valid(_engine) -> bool:
		return true

	func resolve(engine) -> void:
		engine.draw_cards(amount)


class GainEnergyAction:
	extends GameAction
	var amount: int = 0

	func _init() -> void:
		kind = "energy"

	func is_valid(_engine) -> bool:
		return true

	func resolve(engine) -> void:
		engine.gain_energy(amount)


class StealCardsAction:
	extends GameAction
	## ROBAR NO ES DESTRUIR. El bicho se lleva cartas del TOPE del mazo de robo
	## (en su turno tu mano ya está descartada) y se las guarda encima. Vuelven a
	## tu descarte cuando muere o cuando acaba el combate — el mazo se conserva
	## siempre, y esa es la invariante que lo hace justo: te retrasa, no te mutila.
	var amount: int = 0

	func _init() -> void:
		kind = "steal_cards"

	func is_valid(_engine) -> bool:
		return source != null and source.is_alive()

	func resolve(engine) -> void:
		var taken: Array = engine.cards.take_from_top(amount)
		if taken.is_empty():
			return
		source.stolen_cards.append_array(taken)
		engine.bus.emit_event("card_stolen", {"source": source, "target": engine.player,
			"cards": taken, "amount": taken.size()})


static func damage(p_source, p_target, p_amount: int, p_is_attack: bool = false,
		p_pierce: bool = false) -> DamageAction:
	var a := DamageAction.new()
	a.source = p_source
	a.target = p_target
	a.amount = p_amount
	a.is_attack = p_is_attack
	a.pierce = p_pierce
	return a


static func pagar_vida_max(p_target, p_amount: int) -> PagarVidaMaxAction:
	var a := PagarVidaMaxAction.new()
	a.target = p_target
	a.amount = p_amount
	return a


static func traspasar_deuda(p_source, p_target) -> TraspasarDeudaAction:
	var a := TraspasarDeudaAction.new()
	a.source = p_source
	a.target = p_target
	return a


static func quitar_power(p_target, p_power_id: String) -> QuitarPowerAction:
	var a := QuitarPowerAction.new()
	a.target = p_target
	a.power_id = p_power_id
	return a


static func lose_hp(p_source, p_target, p_amount: int) -> LoseHpAction:
	var a := LoseHpAction.new()
	a.source = p_source
	a.target = p_target
	a.amount = p_amount
	return a


static func heal(p_target, p_amount: int) -> HealAction:
	var a := HealAction.new()
	a.target = p_target
	a.amount = p_amount
	return a


static func block(p_target, p_amount: int) -> BlockAction:
	var a := BlockAction.new()
	a.target = p_target
	a.amount = p_amount
	return a


static func apply_power(p_source, p_target, p_power_id: String, p_stacks: int) -> ApplyPowerAction:
	var a := ApplyPowerAction.new()
	a.source = p_source
	a.target = p_target
	a.power_id = p_power_id
	a.stacks = p_stacks
	return a


static func pay_debt(p_target, p_amount: int, p_force: bool = false) -> PayDebtAction:
	var a := PayDebtAction.new()
	a.target = p_target
	a.amount = p_amount
	a.force = p_force
	return a


static func draw(p_amount: int) -> DrawAction:
	var a := DrawAction.new()
	a.amount = p_amount
	return a


static func gain_energy(p_amount: int) -> GainEnergyAction:
	var a := GainEnergyAction.new()
	a.amount = p_amount
	return a


static func steal_cards(p_source, p_amount: int) -> StealCardsAction:
	var a := StealCardsAction.new()
	a.source = p_source
	a.amount = p_amount
	return a
