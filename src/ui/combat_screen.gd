class_name CombatScreen
extends Control
## Pantalla de combate: arena lateral con la criatura a la izquierda y los
## enemigos a la derecha, ambos GRANDES y plantados en el suelo del fondo
## pintado; mano en abanico abajo; intent SIEMPRE visible (pilar 4).
##
## Esta pantalla ya no CONSTRUYE la UI en cada refresco, la ORQUESTA. Los nodos
## son persistentes (ActorView, HandView) y las transiciones las lleva el
## AnimDirector. La UI sólo llama a la API pública del engine y lee su
## event_bus — jamás toca los streams de RNG de la lógica (D5).

signal combat_finished(result: Dictionary)

# Composición sobre 1920x1080 (docs/superpowers/specs: arena 2.5D).
## El suelo va alto a propósito: las barras y los estados de cada actor tienen
## que quedar POR ENCIMA de la mano, o el abanico los tapa.
## Estado del jugador: ya no es un actor con cuerpo, es un bloque de chrome.
const PLAYER_CHROME := Vector2(210.0, 900.0)
const PLAYER_H := 340.0
## Sin criatura del jugador, el enemigo deja de estar a un lado: pasa al centro.
## Es lo único con cuerpo en la escena, así que manda la composición.
const ENEMY_FEET_Y := 620.0
const ENEMY_CENTER_X := 960.0
const ENEMY_H := 560.0
const BOSS_H := 720.0
const ENEMY_SPACING := 340.0
const HAND_CENTER := Vector2(960.0, 888.0)
const DECK_POINT := Vector2(60.0, 1010.0)
const DISCARD_POINT := Vector2(1800.0, 1010.0)
const ENERGY_POS := Vector2(110.0, 928.0)
const ENERGY_R := 66.0
const END_TURN_RECT := Rect2(1620.0, 860.0, 260.0, 78.0)
const PLAY_CENTER := Vector2(960.0, 560.0)
## Por encima de esta línea, soltar una carta la juega. Por debajo, la devuelve.
const PLAY_LINE_Y := 820.0
const AIM_ANCHOR := Vector2(960.0 - CardView.CARD_SIZE.x / 2.0, 660.0)
## El altar vive en el hueco izquierdo de la arena: el enemigo ocupa el centro
## (x 780..1140), el chrome del jugador empieza en y 900 y la carta más a la
## izquierda del abanico cae en x≈501. Nada se pisa.
const ALTAR_POS := Vector2(60.0, 428.0)
## Zona de suelta. Cubre también las ofrendas ya puestas: soltar la segunda carta
## "sobre la primera" cuenta como echarla al cuenco.
const ALTAR_DROP := Rect2(46.0, 392.0, 348.0, 396.0)
## La campana cuelga arriba a la derecha: el enemigo manda el centro y el log la
## esquina izquierda, y ahi arriba no se pisa nada.
const BELL_POS := Vector2(1660.0, 40.0)

var engine: CombatEngine

var _db: Db
var _bg: TextureRect
var _arena: Control              # lo que sacude el shake
var _fx: Control                 # capa de números flotantes
var _hand: HandView
var _arrow: TargetArrow
var _player_view: ActorView
var _enemy_views: Dictionary = {}   # combatant -> ActorView
var _shake: CameraShake
var _director: AnimDirector
var _energy_label: Label
var _energy_ring: Panel
var _piles_label: Label
var _end_turn_btn: Button
var _log_label: Label
var _log_lines: Array = []
var _hand_cursor: HandCursor
var _dragging: CardView = null
var _busy: bool = false          # hay una animación en curso: no aceptar input
var _altar: AltarView
var _offered: Array = []         # CardViews cedidas al altar (máx 2)
var _fork: ForkPanel = null
var _run: RunState = null        # para anotar en el grimorio; null en los harness
var _grimoire: GrimoireView = null
var _pulse: Pulse
var _bell: BellView
## Uids de lo que nace a mitad de turno. Van en NEGATIVO: los de la run empiezan
## en 1 y suben, y el combate no se serializa, así que jamás pueden chocar.
var _born_uid: int = 0


## `run` es opcional porque los harness de captura montan combates sueltos; sin
## él simplemente no hay grimorio que anotar.
func setup(db: Db, p_engine: CombatEngine, background: String, creature_parts: Array,
		run: RunState = null) -> void:
	_db = db
	engine = p_engine
	_run = run
	Sfx.setup(self)
	_build(background)
	_spawn_player(creature_parts)
	_sync_enemies(true)
	_director = AnimDirector.new().setup(engine.bus, _shake, _fx, _actor_for, _arena)
	# Cada impacto TUYO lo encaja la mano. Va por el director y no por el bus
	# porque el motor resuelve la cascada entera de golpe: suscribirse al bus daría
	# los cinco golpes de una ráfaga en el mismo frame, y un multigolpe se leería
	# igual que un golpe.
	_director.on_player_hit = func(i: int): _hand_cursor.jab(i)
	add_child(_director)
	# El pulso arranca con el combate y no para: el cuerpo late aunque no juegues.
	_pulse = Pulse.new()
	_pulse.beat.connect(_on_beat)
	add_child(_pulse)
	_subscribe_log()
	_refresh(true)


# --- Construcción ------------------------------------------------------------

func _build(background: String) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg = TextureRect.new()
	_bg.texture = load(background)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.modulate = Color(0.72, 0.68, 0.8)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	# Viñeta: oscurece los bordes para que la mirada caiga en los actores.
	var vignette := TextureRect.new()
	vignette.texture = SymTheme.vignette_texture()
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)

	_arena = Control.new()
	_arena.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arena.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arena)
	_shake = CameraShake.new().setup(_arena)
	add_child(_shake)

	# Esporas flotando por delante del fondo: lo que hace que la arena parezca
	# un sitio vivo y no un collage de PNGs quietos.
	Vfx.ambient_spores(_arena, Vector2(1920.0, 1080.0), 90)

	# El altar entra en la arena (lo sacude el shake con todo lo demás) pero
	# ANTES de la capa de FX, para que los números flotantes le pasen por delante.
	_altar = AltarView.new().setup(CombatEngine.SACRIFICE_COST)
	_altar.position = ALTAR_POS
	_arena.add_child(_altar)

	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arena.add_child(_fx)

	_hand = HandView.new().setup(_db, HAND_CENTER)
	_hand.deck_point = DECK_POINT
	_hand.discard_point = DISCARD_POINT
	_hand.card_clicked.connect(_on_card_clicked)
	add_child(_hand)

	_arrow = TargetArrow.new().setup()
	add_child(_arrow)

	_build_hud()

	# El grimorio se apoya en la esquina inferior izquierda, como un libro en el
	# borde de la mesa. Solo existe si hay run que anotar.
	if _run != null:
		_grimoire = GrimoireView.new().setup(_run)
		_grimoire.position = Vector2(24.0, 1080.0 - GrimoireView.TAB.y - 14.0)
		add_child(_grimoire)

	# La campana del leproso: el pulso hecho objeto. Va en la arena para que el
	# shake la mueva con todo lo demás.
	_bell = BellView.new().setup()
	_bell.position = BELL_POS
	_arena.add_child(_bell)

	# La mano va ÚLTIMA: es el cursor, tiene que dibujarse encima de todo.
	_hand_cursor = HandCursor.new().setup("leproso")
	add_child(_hand_cursor)


func _build_hud() -> void:
	# Orbe de energía: círculo, no la píldora recortada por el borde de antes.
	_energy_ring = Panel.new()
	var ring := SymTheme.panel_style(SymTheme.BG_DEEP, SymTheme.ENERGY_YELLOW, 5, int(ENERGY_R))
	_energy_ring.add_theme_stylebox_override("panel", ring)
	_energy_ring.size = Vector2(ENERGY_R * 2.0, ENERGY_R * 2.0)
	_energy_ring.position = ENERGY_POS - Vector2(ENERGY_R, ENERGY_R)
	_energy_ring.pivot_offset = Vector2(ENERGY_R, ENERGY_R)
	_energy_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_energy_ring)
	_energy_label = SymTheme.title_label("3/3", 34, SymTheme.ENERGY_YELLOW)
	_energy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_energy_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_energy_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_energy_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_energy_ring.add_child(_energy_label)

	_end_turn_btn = Button.new()
	_end_turn_btn.text = "Fin de turno"
	_end_turn_btn.position = END_TURN_RECT.position
	_end_turn_btn.size = END_TURN_RECT.size
	_end_turn_btn.custom_minimum_size = END_TURN_RECT.size
	_end_turn_btn.pressed.connect(_on_end_turn)
	add_child(_end_turn_btn)

	_piles_label = SymTheme.body_label("", 16)
	_piles_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_piles_label.size = Vector2(300.0, 26.0)
	_piles_label.position = Vector2(1600.0, 956.0)
	_piles_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_piles_label)

	# El log baja a discreto: ahora la información la dan barras y números.
	_log_label = SymTheme.body_label("", 14, SymTheme.TEXT_LIGHT.darkened(0.3))
	_log_label.position = Vector2(48.0, 40.0)
	_log_label.size = Vector2(460.0, 120.0)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_log_label)


## El jugador ya no tiene cuerpo en la arena: su cuerpo es la MANO, que sigue al
## ratón. Aquí sólo vive su estado — barra de integridad y estados — en la
## esquina inferior izquierda, junto al orbe de energía.
func _spawn_player(_creature_parts: Array) -> void:
	_player_view = ActorView.new().setup("player", "", PLAYER_H, 340.0, true)
	_player_view.position = PLAYER_CHROME
	_arena.add_child(_player_view)


# --- Enemigos ----------------------------------------------------------------

func _sync_enemies(first: bool = false) -> void:
	var alive: Array = []
	for entry in engine.current_intents():
		alive.append(entry["enemy"])
	# Alta de los que aún no tienen vista.
	for enemy in alive:
		if _enemy_views.has(enemy):
			continue
		var h := BOSS_H if enemy.max_hp >= 80 else ENEMY_H
		var view := ActorView.new().setup("enemy", enemy.display_name, h, 360.0)
		view.set_sprite(_sprite_for(enemy), _tint_for(enemy))
		view.clicked.connect(_on_enemy_clicked)
		_arena.add_child(view)
		_arena.move_child(view, 0)
		_enemy_views[enemy] = view
	# Baja de los muertos: la animación de muerte ya la lanzó el director.
	for enemy in _enemy_views.keys():
		if not alive.has(enemy):
			_enemy_views.erase(enemy)
	_place_enemies(alive)
	for entry in engine.current_intents():
		var v: ActorView = _enemy_views.get(entry["enemy"], null)
		if v != null:
			v.sync(entry["enemy"], not first)
			v.show_intent(entry["intent"])


func _place_enemies(alive: Array) -> void:
	var n := alive.size()
	if n == 0:
		return
	var total := ENEMY_SPACING * float(n - 1)
	for i in n:
		var v: ActorView = _enemy_views.get(alive[i], null)
		if v == null:
			continue
		var x := ENEMY_CENTER_X - total / 2.0 + ENEMY_SPACING * float(i)
		v.set_feet(Vector2(x, ENEMY_FEET_Y))


## Prefiere el recorte sin fondo si existe; si no, el PNG original.
func _sprite_for(enemy) -> String:
	var path: String = enemy.template.sprite
	var cut := path.replace("res://assets/ai/", "res://assets/ai/cut/")
	if cut != path and ResourceLoader.exists(cut):
		return cut
	return path


## Ya no hay sprites ajenos entre los enemigos: los tres que usaban cuerpos
## planos de Kenney tienen arte propio. El tinte que los "integraba" los dejaba
## además invisibles — `body_darkC` ya era casi negro y encima se oscurecía.
func _tint_for(_enemy) -> Color:
	return Color.WHITE


func _actor_for(combatant) -> ActorView:
	if combatant == engine.player:
		return _player_view
	return _enemy_views.get(combatant, null)


# --- Refresco ----------------------------------------------------------------

func _subscribe_log() -> void:
	engine.bus.subscribe("damage_dealt", func(p): _log("%s recibe %d de daño" % [p["target"].display_name, p["amount"]]))
	engine.bus.subscribe("block_gained", func(p): _log("%s gana %d de bloqueo" % [p["target"].display_name, p["amount"]]))
	engine.bus.subscribe("power_applied", func(p): _log("%s: +%d %s" % [p["target"].display_name, p["stacks"], SymTheme.power_label(p["power"])]))
	engine.bus.subscribe("healed", func(p): _log("%s se cura %d" % [p["target"].display_name, p["amount"]]))
	engine.bus.subscribe("symbiosis_triggered", func(p): _log("¡SIMBIOSIS! %s" % p["card"].display_name(_db)))


func _log(line: String) -> void:
	_log_lines.append(line)
	if _log_lines.size() > 4:
		_log_lines.pop_front()
	if _log_label != null:
		_log_label.text = "\n".join(_log_lines)


func _refresh(first: bool = false) -> void:
	if engine.phase == CombatEngine.Phase.VICTORY or engine.phase == CombatEngine.Phase.DEFEAT:
		Sfx.play("victory" if engine.phase == CombatEngine.Phase.VICTORY else "defeat")
		combat_finished.emit(engine.result())
		return
	_set_energy(engine.player.energy)
	_player_view.sync(engine.player, not first)
	_piles_label.text = "Robo %d  ·  Descarte %d" % [
		engine.cards.draw_pile.size(), engine.cards.discard_pile.size()]
	_sync_enemies(first)
	_hand.sync(engine.cards.hand, first)
	_hand.refresh_playable(engine.player.energy)


func _set_energy(value: int) -> void:
	var txt := "%d/%d" % [value, CombatEngine.BASE_ENERGY]
	if _energy_label.text == txt:
		return
	_energy_label.text = txt
	var tw := TweenKit.scale_tween(_energy_ring)
	tw.tween_property(_energy_ring, "scale", Vector2.ONE * 1.18, 0.08)
	tw.tween_property(_energy_ring, "scale", Vector2.ONE, 0.16)


# --- Interacción -------------------------------------------------------------

## Acceso a la mano-cursor para los harness de captura.
func hand_cursor() -> HandCursor:
	return _hand_cursor


## Ofrenda dirigida, SOLO para los harness de captura: echa al altar las `n`
## primeras cartas de la mano sin pasar por el ratón. Mismo motivo que
## `hand_cursor().override_target` — un script de SceneTree no tiene foco de
## ventana y no puede arrastrar nada, así que el altar cebado no se podría ver.
func harness_offer(n: int) -> void:
	for cv in _hand.views():
		if _offered.size() >= n:
			return
		_offer(cv)


func _needs_target(cv: CardView) -> bool:
	for eff in cv.card.effective_effects(_db):
		if eff.get("target", "") == "enemy":
			return true
	return false


func _on_card_clicked(cv: CardView) -> void:
	if _busy or engine.phase != CombatEngine.Phase.PLAYER_MAIN:
		return
	_dragging = cv
	# Agarrar una carta cierra la mano en pinza.
	_hand_cursor.set_pose("pinch")


func _process(_delta: float) -> void:
	# La campana se arma con el compás aunque no estés tocando nada: el ritmo
	# existe antes de que decidas jugar.
	if _bell != null:
		_bell.set_phase(_pulse.phase())
	if _dragging == null or not is_instance_valid(_dragging):
		return
	# El altar se enciende en cuanto arrastras algo que puede tragar. Ese tirón es
	# lo que hace que el sacrificio se descubra solo.
	_altar.set_hungry(_offer_block(_dragging) == "")
	# El borde de la carta que arrastras se calienta según se acerca el latido.
	_dragging.set_beat_heat(_pulse.heat())
	var aiming := _needs_target(_dragging) and get_global_mouse_position().y < PLAY_LINE_Y
	if aiming:
		_dragging.aim_anchor = AIM_ANCHOR
		if not _arrow.visible:
			_arrow.show_from(AIM_ANCHOR + Vector2(CardView.CARD_SIZE.x / 2.0, 0.0))
		_set_targetable(true)
	else:
		_dragging.aim_anchor = null
		_arrow.hide_arrow()
		_set_targetable(false)


func _set_targetable(on: bool) -> void:
	for v in _enemy_views.values():
		v.set_targetable(on)


func _input(event: InputEvent) -> void:
	if _dragging == null or not is_instance_valid(_dragging):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_cancel_drag()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_resolve_drop()
		get_viewport().set_input_as_handled()


func _on_beat(_index: int) -> void:
	# El latido lo da la CAMPANA. La mano acusa el golpe, no lo anuncia.
	_bell.toll()
	_hand_cursor.beat(0.5)


func _cancel_drag() -> void:
	_arrow.hide_arrow()
	_set_targetable(false)
	_altar.set_hungry(false)
	if _dragging != null and is_instance_valid(_dragging):
		_dragging.set_beat_heat(0.0)
		_dragging.end_drag()
	_dragging = null
	# Sin carta en la mano, vuelve a señalar. `set_pose` respeta la pose reactiva
	# de una jugada si acaba de dispararse, porque esa entra con hold.
	if _hand_cursor.pose == "pinch":
		_hand_cursor.set_pose("point")


func _resolve_drop() -> void:
	var cv := _dragging
	var mouse := get_global_mouse_position()
	# El altar se pregunta ANTES que la línea de juego: está por encima de ella,
	# y soltar ahí es ofrendar, no jugar.
	if ALTAR_DROP.has_point(mouse):
		var block := _offer_block(cv)
		_cancel_drag()
		if block == "":
			_offer(cv)
		else:
			_altar.refuse(block)
		return
	var aiming := _needs_target(cv) and mouse.y < PLAY_LINE_Y
	if aiming:
		var enemy = _enemy_under(mouse)
		if enemy != null:
			_cancel_drag()
			_play(cv, enemy)
			return
	elif not _needs_target(cv) and mouse.y < PLAY_LINE_Y:
		_cancel_drag()
		_play(cv, null)
		return
	_cancel_drag()


func _enemy_under(point: Vector2):
	for enemy in _enemy_views.keys():
		var v: ActorView = _enemy_views[enemy]
		if is_instance_valid(v) and v.get_global_rect().has_point(point):
			return enemy
	return null


func _on_enemy_clicked(_view: ActorView) -> void:
	pass   # El objetivo se decide al soltar; el clic sólo mantiene el arrastre.


## Juega la carta y reproduce la cascada paso a paso antes de refrescar.
func _play(cv: CardView, target) -> void:
	if _busy or engine.phase != CombatEngine.Phase.PLAYER_MAIN:
		return
	var uid = cv.card.uid
	# La nota del latido se juzga en el instante del soltar, no al resolver.
	var offset := _pulse.offset_ms()
	var grade := Rhythm.judge(offset, engine.tremble)
	var chain_before := engine.chain
	var played: bool = _director.run(func(): return engine.play_card(cv.card, target, grade))
	if not played:
		cv.animate_reject()
		return
	_busy = true
	Sfx.play("card_play")
	_show_beat(grade, offset, chain_before)
	# El gesto lo elige la carta: atacar saca la peineta, defender el OK.
	_hand_cursor.react_to_card(_db, cv.card)
	# La carta sale de la mano YA: la mano se recoloca mientras vuela.
	var detached := _hand.detach(uid)
	if detached != null:
		detached.animate_play(PLAY_CENTER, DISCARD_POINT)
		Vfx.trail(_fx, PLAY_CENTER, SymTheme.VENOM_GREEN)
	_hand.sync(engine.cards.hand)
	_hand.refresh_playable(engine.player.energy)
	_set_energy(engine.player.energy)
	await TweenKit.wait(self, TweenKit.CARD_PLAY_RISE_TIME)
	await _director.playback()
	_busy = false
	_refresh()


## NEAR-MISS HONESTO: se dice lo que pasó de verdad, con sus milisegundos. Nunca
## se amaña nada para fabricar un "casi" — el casi ya ocurrió, esto solo lo saca a
## la superficie. Y el Temblor no se lee en un contador: se ve en la mano.
func _show_beat(grade: String, offset: float, chain_before: int) -> void:
	_hand_cursor.set_tremble(engine.tremble)
	_bell.set_tremble(engine.tremble)
	var color := SymTheme.DMG_RED.lightened(0.3)
	if grade == Rhythm.GRADE_MISS:
		Sfx.play("card_reject", 0.8)
		_shake.add_trauma(0.2)
	elif grade == Rhythm.GRADE_PERFECT:
		Sfx.play("crit", 1.0, -4.0)
		Vfx.ring(_fx, PLAY_CENTER, SymTheme.ENERGY_YELLOW, 200.0, 0.34)
		color = SymTheme.ENERGY_YELLOW.lightened(0.25)
	elif grade == Rhythm.GRADE_SYNC:
		color = SymTheme.TEXT_LIGHT
	var txt := Rhythm.near_miss(grade, offset, chain_before)
	if engine.chain >= 2:
		txt += "   CADENA ×%d" % engine.chain
	var l := SymTheme.title_label(txt, 30, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	l.size = Vector2(900.0, 40.0)
	l.position = PLAY_CENTER - Vector2(450.0, 190.0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.add_child(l)
	var tw := TweenKit.move_tween(l)
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 46.0, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(l.queue_free)


# --- Altar: sacrificio en combate --------------------------------------------

## Por qué el altar NO puede aceptar esta carta ahora, o "" si puede. Con el
## cuenco vacío solo se comprueba lo barato; la legalidad del PAR se pregunta al
## motor cuando ya hay dos, porque hasta entonces no hay par que preguntar.
func _offer_block(cv: CardView) -> String:
	if _busy or _fork != null or _offered.size() >= 2:
		return "fuera_de_turno"
	if engine.phase != CombatEngine.Phase.PLAYER_MAIN:
		return "fuera_de_turno"
	if engine.player.energy < CombatEngine.SACRIFICE_COST:
		return "sin_energia"
	if cv.card.is_hybrid():
		return "hibrida_no_refusiona"
	if not cv.card.is_implemented(_db):
		return "carta_spec"
	return ""


## La carta cae al cuenco. Sigue en la mano del MOTOR —`can_sacrifice` lo exige—,
## solo deja de vivir en el abanico.
func _offer(cv: CardView) -> void:
	var idx := _offered.size()
	var lent := _hand.lend(cv.card.uid)
	if lent == null:
		return
	_offered.append(lent)
	lent.animate_to_slot(ALTAR_POS + _altar.slot_center(idx),
		_altar.slot_tilt(idx), AltarView.SLOT_SCALE)
	Sfx.play("card_play", 0.84)
	Vfx.trail(_fx, ALTAR_POS + _altar.bowl_center(), SymTheme.ENERGY_YELLOW)
	_altar.set_fed(_offered.size())
	_hand.sync(engine.cards.hand)
	_hand.refresh_playable(engine.player.energy)
	if _offered.size() == 2:
		_open_sacrifice_fork()


## Con las dos dentro se abre el tenedor. A+B y B+A dan cartas distintas, y la
## legalidad TAMBIÉN es direccional: una receta autorada existe en un sentido, la
## compatibilidad de familias en los dos. Solo se ofrecen los sentidos legales.
func _open_sacrifice_fork() -> void:
	var a: CardInstance = _offered[0].card
	var b: CardInstance = _offered[1].card
	var paths: Array = []
	var orders: Array = []
	var tints := [SymTheme.CHITIN_AMBER, SymTheme.BLOCK_BLUE]
	for pair in [[a, b], [b, a]]:
		if not engine.can_sacrifice(pair[0], pair[1])["ok"]:
			continue
		var born := Fusion.fuse(pair[0], pair[1], _db, 0)
		# Lo que ya has forjado se dice ANTES de forjarlo otra vez. Repetir es
		# legal; hacerlo sin enterarte, no.
		var known := 0 if _run == null else _run.grimoire_count(
			pair[0].template_id, pair[1].template_id)
		var warn := "Nace efímera: se consume al jugarla."
		if known > 0:
			warn = "YA FORJADA ×%d  ·  %s" % [known, warn]
		paths.append({
			"title": born.display_name(_db),
			"flavour": "%s manda · %s se disuelve dentro" % [
				pair[0].display_name(_db), pair[1].display_name(_db)],
			"card": born,
			# Las reglas ya están escritas en la carta: repetirlas debajo solo
			# hace ruido. Aquí abajo va lo que la carta NO puede decir.
			"note": "",
			"warn": warn,
			"color": tints[orders.size() % tints.size()],
		})
		orders.append(pair)
	if orders.is_empty():
		_altar.refuse(engine.can_sacrifice(a, b)["reason"])
		_return_offered()
		return
	_busy = true
	_hand_cursor.set_pose("point")
	_fork = ForkPanel.new().setup(_db, "EL TENEDOR",
		"El primero manda: su identidad es la que sobrevive. Cuesta %d de energía."
			% CombatEngine.SACRIFICE_COST,
		paths, "RETIRAR LA OFRENDA")
	_fork.chosen.connect(_on_sacrifice_chosen.bind(orders))
	_fork.cancelled.connect(_on_fork_cancelled)
	add_child(_fork)


func _on_sacrifice_chosen(index: int, orders: Array) -> void:
	_close_fork()
	var pair: Array = orders[index]
	_born_uid -= 1
	var born := engine.sacrifice(pair[0], pair[1], _born_uid)
	if born == null:
		# No debería pasar: se validó al abrir el tenedor. Si pasa, se devuelve
		# todo y se dice, en vez de tragarse el fallo.
		_altar.refuse(engine.can_sacrifice(pair[0], pair[1])["reason"])
		_return_offered()
		_busy = false
		return
	# Al grimorio: el sacrificio usa la misma tabla de recetas que la amalgama, así
	# que descubrir un par aquí es descubrirlo de verdad.
	if _run != null:
		_run.record_fusion(pair[0].template_id, pair[1].template_id,
			born.display_name(_db), "sacrificio")
		if _grimoire != null:
			_grimoire.announce(born.display_name(_db),
				_run.grimoire_count(pair[0].template_id, pair[1].template_id))
	# Las dos ofrendas se hunden en el cuenco y arde.
	for i in _offered.size():
		var cv: CardView = _offered[i]
		_hand.ignored.erase(cv.card.uid)
		cv.animate_devoured(ALTAR_POS + _altar.bowl_center(), float(i) * 0.06)
	_offered.clear()
	_altar.set_fed(0)
	await TweenKit.wait(self, 0.3)
	_altar.flare()
	Vfx.milestone(_fx, ALTAR_POS + _altar.bowl_center(), SymTheme.ENERGY_YELLOW)
	_shake.add_trauma(0.45)
	Sfx.play("symbiosis")
	_hand_cursor.beat(1.0)
	await TweenKit.wait(self, 0.22)
	# Lo nacido sale DEL ALTAR, no del mazo: es hijo del fuego, no del robo.
	var deck_home := _hand.deck_point
	_hand.deck_point = ALTAR_POS + _altar.bowl_center()
	_hand.sync(engine.cards.hand)
	_hand.deck_point = deck_home
	_hand.refresh_playable(engine.player.energy)
	_set_energy(engine.player.energy)
	_busy = false


func _on_fork_cancelled() -> void:
	_close_fork()
	_return_offered()
	_busy = false


func _close_fork() -> void:
	if _fork != null and is_instance_valid(_fork):
		_fork.queue_free()
	_fork = null


## Devuelve las ofrendas al abanico. Retirar siempre es legal y siempre es gratis:
## el altar no cobra hasta que arde.
func _return_offered() -> void:
	if _offered.is_empty():
		return
	for cv in _offered:
		_hand.reattach(cv)
	_offered.clear()
	_altar.set_fed(0)
	_hand.sync(engine.cards.hand)
	_hand.refresh_playable(engine.player.energy)


func _on_end_turn() -> void:
	if _busy or engine.phase != CombatEngine.Phase.PLAYER_MAIN:
		return
	_busy = true
	Sfx.play("turn_end")
	_cancel_drag()
	# Lo que quede en el altar vuelve a la mano antes de que la mano se descarte.
	_return_offered()
	_director.run(func(): engine.end_turn())
	await _director.playback()
	_hand_cursor.set_tremble(engine.tremble)
	_bell.set_tremble(engine.tremble)
	_busy = false
	_refresh()
