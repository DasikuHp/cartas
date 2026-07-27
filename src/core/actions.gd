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

	func _init() -> void:
		kind = "damage"

	func resolve(engine) -> void:
		var dealt: int = target.take_damage(amount)
		engine.bus.emit_event("damage_dealt", {
			"source": source, "target": target, "amount": amount, "hp_lost": dealt,
			"is_attack": is_attack,
		})
		if not target.is_alive():
			engine.bus.emit_event("combatant_died", {"target": target, "source": source})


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


static func damage(p_source, p_target, p_amount: int, p_is_attack: bool = false) -> DamageAction:
	var a := DamageAction.new()
	a.source = p_source
	a.target = p_target
	a.amount = p_amount
	a.is_attack = p_is_attack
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
