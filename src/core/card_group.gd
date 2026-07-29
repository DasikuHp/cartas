class_name CardGroup
extends RefCounted
## Zonas de cartas del combate: draw/hand/discard/exhaust. Baraja SIEMPRE con el
## stream "combat" (determinismo T10/T20). Límite de mano 10 (robos extra se pierden).

const HAND_LIMIT: int = 10

var draw_pile: Array = []
var hand: Array = []
var discard_pile: Array = []
var exhaust_pile: Array = []
## LAS GARRAS DEL LADRÓN: quinta zona. Una carta robada por un enemigo no está en
## ninguna de tus pilas, pero SIGUE SIENDO TUYA — cuenta en `total_cards` y
## vuelve al descarte cuando el ladrón cae. Si no se contase aquí, robar sería
## destruir a plazos y la invariante del mazo dejaría de valer como red.
var stolen_pile: Array = []
var _rng: RngService


func setup(deck: Array, rng: RngService) -> void:
	_rng = rng
	draw_pile = deck.duplicate()
	hand = []
	discard_pile = []
	exhaust_pile = []
	stolen_pile = []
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


## Saca a la mano unas cartas CONCRETAS, estén donde estén en el mazo de robo.
## Lo usa la primera mano de la run: el tutorial acaba dejándote caer las tres
## fiadas, así que esas tres —y no cinco al azar— son con las que empiezas.
## Devuelve las que de verdad pudo poner.
func draw_specific(pred: Callable, tope: int) -> Array:
	var puestas: Array = []
	for ci in draw_pile.duplicate():
		if puestas.size() >= tope:
			break
		if pred.call(ci):
			draw_pile.erase(ci)
			hand.append(ci)
			puestas.append(ci)
	return puestas


func discard_card(ci) -> void:
	hand.erase(ci)
	discard_pile.append(ci)


func exhaust_card(ci) -> void:
	hand.erase(ci)
	exhaust_pile.append(ci)


func discard_hand() -> void:
	for ci in hand.duplicate():
		discard_card(ci)


## Saca N cartas del tope del mazo de robo SIN dárselas a nadie: se las lleva
## quien robe (los enemigos ladrones). Rebaraja el descarte si hace falta, igual
## que `draw`, pero nunca deja el mazo vacío del todo — quedarte sin una sola
## carta que robar no es un aprieto, es un combate perdido sin poder jugar.
func take_from_top(n: int) -> Array:
	var taken: Array = []
	for i in n:
		if draw_pile.is_empty():
			_reshuffle_discard()
		if draw_pile.size() + hand.size() <= 1:
			break
		if draw_pile.is_empty():
			break
		var ci = draw_pile.pop_front()
		stolen_pile.append(ci)
		taken.append(ci)
	return taken


## Devuelve cartas robadas al descarte. Lo llama el motor cuando el ladrón muere
## o cuando acaba el combate.
func return_cards(cards_in: Array) -> void:
	for ci in cards_in:
		stolen_pile.erase(ci)
		discard_pile.append(ci)


func total_cards() -> int:
	return draw_pile.size() + hand.size() + discard_pile.size() + exhaust_pile.size() \
		+ stolen_pile.size()


func _reshuffle_discard() -> void:
	draw_pile = discard_pile
	discard_pile = []
	_rng.shuffle("combat", draw_pile)
