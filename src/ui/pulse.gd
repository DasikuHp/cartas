class_name Pulse
extends Node
## EL PULSO — el latido del leproso durante el combate.
##
## No es un metrónomo de interfaz. No hay barra, ni aguja, ni círculo que se
## encoge: el pulso se VE en la mano (que da un tirón en cada latido) y en el
## borde de la carta que arrastras (que se pone al rojo según se acerca), y se
## OYE como un golpe grave. Ese es el invariante: nada de widgets pegados, todo
## efecto se integra en la ficción.
##
## Este nodo solo lleva el tiempo. Quién juzga es `Rhythm`, y quién reacciona es
## la pantalla de combate.

signal beat(index: int)

var period: float = Rhythm.PERIOD
var running: bool = true

var _t: float = 0.0
var _beats: int = 0


## Distancia AL LATIDO más cercano, en milisegundos y con signo: negativo = te
## has adelantado, positivo = has llegado tarde.
func offset_ms() -> float:
	var half := period / 2.0
	var d := fposmod(_t, period)
	if d > half:
		d -= period
	return d * 1000.0


## 0 lejos del latido, 1 justo encima. Es lo que calienta el borde de la carta.
func heat() -> float:
	var half := period / 2.0
	return clampf(1.0 - absf(offset_ms() / 1000.0) / half, 0.0, 1.0)


## Cuánto queda para el próximo golpe, de 0 (acaba de sonar) a 1 (está a punto).
## Es lo que arma la campana. Se saca de aquí y no de un reloj propio de la
## campana para que no puedan desincronizarse entre ellos.
func phase() -> float:
	return clampf(fposmod(_t, period) / period, 0.0, 1.0)


func _process(delta: float) -> void:
	if not running:
		return
	_t += delta
	var n := int(_t / period)
	if n > _beats:
		_beats = n
		beat.emit(n)
