class_name CameraShake
extends Node
## Sacudida de pantalla con modelo de *trauma*: se acumula al recibir golpes y
## decae sola. El desplazamiento va con trauma² para que los golpes flojos casi
## no se noten y los fuertes sí (GDD §7: shake proporcional al daño).
##
## No hay Camera2D en el proyecto (la UI es toda Control), así que sacude el
## pivote que se le pase, normalmente el contenedor de la arena.

var target: Control = null

var _trauma: float = 0.0
var _base := Vector2.ZERO
var _noise := RandomNumberGenerator.new()


func setup(p_target: Control) -> CameraShake:
	target = p_target
	_base = p_target.position
	_noise.randomize()
	return self


## Suma trauma. Se satura en 1.0: veinte golpes seguidos no arrancan la pantalla.
func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	if _trauma <= 0.0:
		if target.position != _base:
			target.position = _base
		return
	_trauma = maxf(_trauma - TweenKit.SHAKE_DECAY * delta, 0.0)
	var mag := _trauma * _trauma * TweenKit.SHAKE_MAX_OFFSET
	target.position = _base + Vector2(
		_noise.randf_range(-mag, mag),
		_noise.randf_range(-mag, mag)
	)
