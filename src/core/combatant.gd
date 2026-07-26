class_name Combatant
extends RefCounted
## HP, block, energía y powers en orden de adquisición (R4). Sin nodos.

var display_name: String = ""
var max_hp: int = 1
var hp: int = 1
var block: int = 0
var energy: int = 0
var powers: Array = []   # orden de adquisición


static func create(p_name: String, p_max_hp: int) -> Combatant:
	var c := Combatant.new()
	c.display_name = p_name
	c.max_hp = p_max_hp
	c.hp = p_max_hp
	return c


func is_alive() -> bool:
	return hp > 0


## Daño de combate: primero al block. Devuelve el HP realmente perdido.
func take_damage(n: int) -> int:
	var absorbed: int = min(block, n)
	block -= absorbed
	var lost: int = min(hp, n - absorbed)
	hp -= lost
	return lost


## Pérdida directa (veneno): ignora block.
func lose_hp(n: int) -> void:
	hp = max(0, hp - n)


func heal(n: int) -> void:
	hp = min(max_hp, hp + n)


func gain_block(n: int) -> void:
	block += n


func reset_block() -> void:
	block = 0


func add_power(engine, power_id: String, stacks: int) -> void:
	var existing := get_power(power_id)
	if existing != null:
		existing.stacks += stacks
		return
	var p := Powers.make(power_id)
	p.stacks = stacks
	powers.append(p)
	p.attach(engine, self)


func get_power(power_id: String) -> Power:
	for p in powers:
		if p.id == power_id:
			return p
	return null


func power_stacks(power_id: String) -> int:
	var p := get_power(power_id)
	return 0 if p == null else p.stacks


func remove_power(power: Power) -> void:
	powers.erase(power)
	power.detach()


## Al terminar el combate: rompe los ciclos power↔combatant↔engine (RefCounted no
## recoge ciclos).
func clear_powers() -> void:
	for p in powers.duplicate():
		remove_power(p)
