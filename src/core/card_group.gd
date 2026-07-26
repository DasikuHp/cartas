class_name CardGroup
extends RefCounted
## Zonas de cartas del combate: draw/hand/discard/exhaust. Baraja SIEMPRE con el
## stream "combat" (determinismo T10/T20). Límite de mano 10 (robos extra se pierden).

const HAND_LIMIT: int = 10

var draw_pile: Array = []
var hand: Array = []
var discard_pile: Array = []
var exhaust_pile: Array = []
var _rng: RngService


func setup(deck: Array, rng: RngService) -> void:
	_rng = rng
	draw_pile = deck.duplicate()
	hand = []
	discard_pile = []
	exhaust_pile = []
	_rng.shuffle("combat", draw_pile)


func draw(n: int) -> Array:
	var drawn: Array = []
	for i in n:
		if hand.size() >= HAND_LIMIT:
			break
		if draw_pile.is_empty():
			_reshuffle_discard()
			if draw_pile.is_empty():
				break
		var ci = draw_pile.pop_front()
		hand.append(ci)
		drawn.append(ci)
	return drawn


func discard_card(ci) -> void:
	hand.erase(ci)
	discard_pile.append(ci)


func exhaust_card(ci) -> void:
	hand.erase(ci)
	exhaust_pile.append(ci)


func discard_hand() -> void:
	for ci in hand.duplicate():
		discard_card(ci)


func total_cards() -> int:
	return draw_pile.size() + hand.size() + discard_pile.size() + exhaust_pile.size()


func _reshuffle_discard() -> void:
	draw_pile = discard_pile
	discard_pile = []
	_rng.shuffle("combat", draw_pile)
