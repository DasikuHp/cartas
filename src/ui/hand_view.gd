class_name HandView
extends Control
## La mano como abanico, con nodos PERSISTENTES.
##
## Antes era un HBoxContainer que se vaciaba con queue_free() en cada refresco:
## las cartas aparecían y desaparecían de golpe y ningún tween sobrevivía. Aquí
## se reconcilia por uid: sólo se crean las cartas nuevas (animación de robo),
## sólo se van las que ya no están, y las supervivientes se deslizan a su nuevo
## sitio del arco.

signal card_clicked(view: CardView)
signal card_drag_started(view: CardView)
signal card_drag_released(view: CardView)

const FAN_MAX_DEG := 9.0        # inclinación en los extremos del abanico
const FAN_ARC_PX := 24.0        # cuánto baja el arco en los extremos
const CARD_GAP := 196.0         # separación horizontal (< ancho de carta = solapan)
const GAP_MIN := 112.0          # con la mano llena se aprietan

var deck_point: Vector2 = Vector2.ZERO      # de dónde salen las cartas robadas
var discard_point: Vector2 = Vector2.ZERO   # a dónde se van
## Cartas que SIGUEN en la mano del motor pero ya no viven en el abanico: las
## ofrendas puestas en el altar. `CombatEngine.can_sacrifice()` exige que estén en
## la mano, así que no se pueden sacar del motor; solo se las salta el abanico.
var ignored: Dictionary = {}                # uid -> true

var _views: Dictionary = {}     # uid -> CardView
var _order: Array = []          # uids en orden de mano
var _db: Db
var _center: Vector2 = Vector2.ZERO


func setup(db: Db, center: Vector2) -> HandView:
	_db = db
	_center = center
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	return self


func get_view(uid) -> CardView:
	return _views.get(uid, null)


func views() -> Array:
	var out: Array = []
	for uid in _order:
		if _views.has(uid):
			out.append(_views[uid])
	return out


## Reconcilia la mano con el estado del motor.
## `first` evita la animación de robo en el primer pintado del combate.
func sync(hand: Array, first: bool = false) -> void:
	var seen := {}
	var fresh: Array = []
	_order.clear()
	for ci in hand:
		if ignored.has(ci.uid):
			continue
		_order.append(ci.uid)
		seen[ci.uid] = true
		if not _views.has(ci.uid):
			var cv := CardView.new().setup(_db, ci)
			cv.card_clicked.connect(func(v): card_clicked.emit(v))
			cv.drag_started.connect(func(v): card_drag_started.emit(v))
			cv.drag_released.connect(func(v): card_drag_released.emit(v))
			add_child(cv)
			_views[ci.uid] = cv
			fresh.append(cv)
	# Las que ya no están en la mano se van a la pila de descarte.
	var leaving: Array = []
	for uid in _views.keys():
		if not seen.has(uid):
			leaving.append(uid)
	for i in leaving.size():
		var cv: CardView = _views[leaving[i]]
		_views.erase(leaving[i])
		if is_instance_valid(cv):
			cv.animate_discard(discard_point, float(i) * 0.05)
	_layout(fresh, first)


## Recalcula el arco y manda a cada carta a su sitio.
func _layout(fresh: Array, first: bool) -> void:
	var n := _order.size()
	if n == 0:
		return
	var gap := CARD_GAP if n <= 5 else maxf(GAP_MIN, CARD_GAP - float(n - 5) * 14.0)
	var span := gap * float(n - 1)
	var delay := 0.0
	for i in n:
		var uid = _order[i]
		var cv: CardView = _views.get(uid, null)
		if cv == null:
			continue
		# t va de -1 (izquierda) a +1 (derecha); 0 si sólo hay una carta.
		var t := 0.0 if n == 1 else (float(i) / float(n - 1)) * 2.0 - 1.0
		var pos := _center + Vector2(
			-span / 2.0 + gap * float(i) - CardView.CARD_SIZE.x / 2.0,
			-CardView.CARD_SIZE.y / 2.0 + t * t * FAN_ARC_PX)
		var rot := deg_to_rad(t * FAN_MAX_DEG)
		# Las de la derecha van por delante: el abanico se lee de izq. a der.
		cv.z_index = i
		if fresh.has(cv) and not first:
			cv.set_home(pos, rot)
			cv.animate_draw(deck_point, delay)
			Sfx.play("card_draw")
			delay += TweenKit.CARD_DRAW_STAGGER
		else:
			cv.set_home(pos, rot, first)


## Marca qué cartas se pueden jugar AHORA. Ya no basta con mirar la energía: los
## sellos y el cerrojo del bestiario prohíben por tipo y por número, así que se
## le pregunta al motor (`engine.can_play`) mediante un Callable — la UI no
## reimplementa ninguna regla, sólo la pinta.
func refresh_playable(gate: Callable) -> void:
	for uid in _order:
		var cv: CardView = _views.get(uid, null)
		if cv == null:
			continue
		var verdict: Dictionary = gate.call(cv.card)
		cv.set_playable(bool(verdict.get("ok", false)), String(verdict.get("reason", "")))


## Saca una carta de la mano sin animación de descarte: la jugada la anima ella.
func detach(uid) -> CardView:
	var cv: CardView = _views.get(uid, null)
	if cv != null:
		_views.erase(uid)
		_order.erase(uid)
	return cv


## Cede una carta al altar: sale del abanico pero sigue viva y sigue en la mano
## del motor. `sync` la ignorará hasta que se la devuelvan.
func lend(uid) -> CardView:
	var cv := detach(uid)
	if cv != null:
		ignored[uid] = true
	return cv


## Devuelve al abanico una carta cedida. No vuela desde el mazo porque no se ha
## robado: ha vuelto. Quien llama debe hacer `sync` después para recolocar el arco.
func reattach(cv: CardView) -> void:
	if cv == null or not is_instance_valid(cv):
		return
	ignored.erase(cv.card.uid)
	_views[cv.card.uid] = cv
	cv.release_from_slot()


func clear_selection() -> void:
	for cv in views():
		cv.set_selected(false)
