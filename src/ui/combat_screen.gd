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
## Rediseño 28 jul (boceto suyo): la vida es una barra horizontal ARRIBA A LA
## DERECHA, fuera del camino del abanico y del altar.
const PLAYER_CHROME := Vector2(1546.0, 44.0)
const PLAYER_H := 340.0
## EL AVISO: el panel de la izquierda que dice, en texto legible, qué va a hacer
## cada enemigo este turno. Los iconos sobre las cabezas se quedan (lectura
## rápida); esto es la lectura LARGA, con sitio para las mecánicas que vienen.
## Cabe entero encima de la zona de suelta del altar (y 392+).
const AVISO_RECT := Rect2(56.0, 128.0, 480.0, 250.0)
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
## LA ENERGÍA SON BRAZOS: los tres personajes (leproso, burgués, mago) alzados
## en columna sobre "Fin de turno". Gastar energía APAGA brazos, de derecha a
## izquierda; recuperarla los vuelve a encender. El punk queda en el banquillo
## (assets/ui/energia/brazo_punk.png) hasta que exista su mazo.
const ENERGY_ARMS := [
	"res://assets/ui/energia/brazo_leproso.png",
	"res://assets/ui/energia/brazo_burgues.png",
	"res://assets/ui/energia/brazo_mago.png",
]
const ARM_H := 250.0
const ARMS_CENTER_X := 1750.0      # centrados sobre el botón de Fin de turno
const ARMS_BOTTOM_Y := 845.0       # apoyados justo encima del botón
const ARM_GAP := 86.0
const ARM_OFF := Color(0.30, 0.27, 0.24, 0.85)   # brazo gastado: se apaga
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
## EL ATRIL: la zona a la derecha del bicho. Soltar una carta ahí no la juega —
## la pone en grande para leerla con calma, con el texto COMPLETO debajo por si
## a la carta mejorada ya no le cabe en su ventana. Vale para los dos mazos: la
## carta se dibuja con su propio marco.
const READ_RECT := Rect2(1290.0, 140.0, 580.0, 380.0)
const READ_SCALE := 1.5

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
var _arms: Array = []            # TextureRect por punto de energía (3)
var _energy_extra: Label         # "+N" cuando la energía pasa de 3
var _energy_shown: int = -1
var _piles_label: Label
var _end_turn_btn: Button
var _aviso_label: Label          # el texto del panel de aviso
var _reader: Control = null      # el atril abierto, si hay carta puesta
var _read_hint: Panel            # el contorno del atril; solo asoma al arrastrar
var _hand_cursor: HandCursor
var _dragging: CardView = null
var _busy: bool = false          # hay una animación en curso: no aceptar input
var _altar: AltarView
var _offered: Array = []         # CardViews cedidas al altar (máx 2)
var _fork: ForkPanel = null
var _run: RunState = null        # para anotar en el grimorio; null en los harness
var _grimoire: GrimoireView = null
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
	# La moneda vuela cuando la reproducción llega a la tirada, desde la mano.
	_director.on_flip = _on_coin_flip
	add_child(_director)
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
	# La atmósfera respira el mazo: esporas verdes del pantano por defecto,
	# motas de polvo de estrella violeta cuando juega el mago.
	var spore_tint := Vfx.ARCANO_COLOR if _run != null and _run.character == "mago" \
		else Color.TRANSPARENT
	Vfx.ambient_spores(_arena, Vector2(1920.0, 1080.0), 90, spore_tint)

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

	# El grimorio se apoya en la esquina inferior DERECHA (rediseño 28 jul),
	# debajo de Fin de turno. La x deja sitio a su panel (470 de ancho, abre
	# hacia arriba alineado al canto izquierdo de la pestaña): no se sale.
	if _run != null:
		_grimoire = GrimoireView.new().setup(_run, _db)
		_grimoire.position = Vector2(1450.0, 1080.0 - GrimoireView.TAB.y - 14.0)
		add_child(_grimoire)

	# La mano va ÚLTIMA: es el cursor, tiene que dibujarse encima de todo.
	# Sin run (harness de captura) se queda la mano de siempre.
	_hand_cursor = HandCursor.new().setup(_run.character if _run != null else "leproso")
	add_child(_hand_cursor)


func _build_hud() -> void:
	# LA ENERGÍA SON BRAZOS. Tres alzados en fila sobre "Fin de turno"; cada
	# punto gastado apaga uno. Se colocan por el PIE (misma base) porque cada
	# recorte tiene su alto: alinearlos por arriba los dejaba levitando.
	for i in ENERGY_ARMS.size():
		var arm := TextureRect.new()
		if ResourceLoader.exists(ENERGY_ARMS[i]):
			arm.texture = load(ENERGY_ARMS[i])
		arm.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arm.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var w := ARM_H * 0.32
		if arm.texture != null:
			w = ARM_H * float(arm.texture.get_width()) / float(arm.texture.get_height())
		arm.size = Vector2(w, ARM_H)
		arm.position = Vector2(
			ARMS_CENTER_X + (float(i) - 1.0) * ARM_GAP - w / 2.0,
			ARMS_BOTTOM_Y - ARM_H)
		arm.pivot_offset = Vector2(w / 2.0, ARM_H)   # pivota desde la muñeca
		arm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(arm)
		_arms.append(arm)
	_energy_extra = SymTheme.title_label("", 30, SymTheme.ENERGY_YELLOW)
	_energy_extra.position = Vector2(ARMS_CENTER_X + ARM_GAP * 1.6, ARMS_BOTTOM_Y - 60.0)
	_energy_extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_energy_extra)

	# EL AVISO: lo que viene, en texto que se lee. Los datos son los intents del
	# motor — siempre visibles (pilar 4), aquí además EXPLICADOS.
	var aviso := Panel.new()
	aviso.add_theme_stylebox_override("panel",
		SymTheme.panel_style(Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.82),
			SymTheme.FLESH_VIOLET, 2, 10))
	aviso.position = AVISO_RECT.position
	aviso.size = AVISO_RECT.size
	aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(aviso)
	var aviso_title := SymTheme.title_label("SE AVECINA", 24, SymTheme.DMG_RED)
	aviso_title.position = Vector2(18.0, 10.0)
	aviso_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aviso.add_child(aviso_title)
	_aviso_label = SymTheme.body_label("", 18)
	_aviso_label.position = Vector2(18.0, 52.0)
	_aviso_label.size = AVISO_RECT.size - Vector2(36.0, 66.0)
	_aviso_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_aviso_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aviso.add_child(_aviso_label)

	# El contorno del ATRIL: invisible hasta que arrastras una carta.
	_read_hint = Panel.new()
	_read_hint.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.BLOCK_BLUE.r, SymTheme.BLOCK_BLUE.g, SymTheme.BLOCK_BLUE.b, 0.06),
		SymTheme.BLOCK_BLUE, 2, 12))
	_read_hint.position = READ_RECT.position
	_read_hint.size = READ_RECT.size
	_read_hint.modulate.a = 0.0
	_read_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_read_hint)
	var hint_l := SymTheme.title_label("EL ATRIL — suelta aquí para leerla", 18,
		SymTheme.BLOCK_BLUE.lightened(0.3))
	hint_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_l.size = Vector2(READ_RECT.size.x, 30.0)
	hint_l.position = Vector2(0.0, READ_RECT.size.y - 40.0)
	hint_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_read_hint.add_child(hint_l)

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
	# El log de texto murió (28 jul): lo que pasaba lo cuentan los números y el
	# director, y lo que VA a pasar lo cuenta el AVISO. Dos relojes sobraban.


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
	_update_aviso()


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

## EL AVISO, escrito para leerse: una línea por enemigo diciendo qué hará este
## turno. Cuando lleguen mecánicas largas, aquí hay sitio y autowrap.
func _update_aviso() -> void:
	var lines: Array = []
	for entry in engine.current_intents():
		var enemy = entry["enemy"]
		var it: Dictionary = entry["intent"]
		var accion := ""
		match it.get("move", ""):
			"attack":
				var amount: int = int(it["amount"]) + enemy.power_stacks("strength")
				accion = "ATACARÁ: %d de daño" % amount
			"block":
				accion = "se protegerá: %d de bloqueo" % int(it["amount"])
			"heal":
				accion = "se curará %d" % int(it["amount"])
			"apply_power":
				var sobre := "sobre TI" if it.get("target", "player") == "player" else "sobre sí"
				accion = "lanzará %d de %s %s" % [int(it["stacks"]),
					SymTheme.power_label(String(it["power"])), sobre]
			_:
				accion = "trama algo que aún no sabe decir"
		lines.append("%s — %s" % [enemy.display_name, accion])
	if _aviso_label != null:
		_aviso_label.text = "\n\n".join(lines)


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


## Gastar energía APAGA brazos de derecha a izquierda; recuperarla los enciende.
## El que cambia da un golpe de escala — el gesto se siente hecho, no fundido.
func _set_energy(value: int) -> void:
	if value == _energy_shown:
		return
	_energy_shown = value
	for i in _arms.size():
		var arm: TextureRect = _arms[i]
		var lit := i < mini(value, _arms.size())
		var target := Color.WHITE if lit else ARM_OFF
		if arm.modulate != target:
			var tw := TweenKit.scale_tween(arm)
			tw.set_parallel(true)
			tw.tween_property(arm, "modulate", target, 0.22)
			tw.tween_property(arm, "scale", Vector2.ONE * (1.06 if lit else 0.94), 0.10)
			tw.chain().tween_property(arm, "scale", Vector2.ONE, 0.16)
	_energy_extra.text = "+%d" % (value - _arms.size()) if value > _arms.size() else ""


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
	_close_reader()   # agarrar otra carta retira la que estaba en el atril
	# Agarrar una carta cierra la mano en pinza.
	_hand_cursor.set_pose("pinch")


func _process(_delta: float) -> void:
	# El atril asoma solo cuando llevas una carta en la mano.
	if _read_hint != null:
		_read_hint.modulate.a = TweenKit.damp(_read_hint.modulate.a,
			1.0 if _dragging != null and is_instance_valid(_dragging) else 0.0,
			10.0, _delta)
	if _dragging == null or not is_instance_valid(_dragging):
		return
	# El altar se enciende en cuanto arrastras algo que puede tragar. Ese tirón es
	# lo que hace que el sacrificio se descubra solo.
	_altar.set_hungry(_offer_block(_dragging) == "")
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


func _cancel_drag() -> void:
	_arrow.hide_arrow()
	_set_targetable(false)
	_altar.set_hungry(false)
	if _dragging != null and is_instance_valid(_dragging):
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
	# El ATRIL también gana a la línea de juego: soltar ahí es leer, no jugar.
	if READ_RECT.has_point(mouse):
		var card := cv.card
		_cancel_drag()
		_open_reader(card)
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


## EL ATRIL abierto: la carta en grande (marco del mazo que sea) y, debajo, el
## texto COMPLETO en placa — la carta mejorada de peldaño alto ya no se sale de
## ningún canvas: aquí siempre cabe. Clic encima lo cierra.
func _open_reader(ci: CardInstance) -> void:
	_close_reader()
	_reader = Control.new()
	_reader.position = READ_RECT.position + Vector2(20.0, -10.0)
	_reader.z_index = 230
	add_child(_reader)
	var cv := CardView.new().setup(_db, ci)
	cv.selectable = false
	cv.scale = Vector2.ONE * READ_SCALE
	cv.position = CardView.CARD_SIZE * (READ_SCALE - 1.0) / 2.0
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reader.add_child(cv)
	var plaque := Panel.new()
	plaque.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.94),
		SymTheme.CHITIN_AMBER, 2, 10))
	plaque.position = Vector2(0.0, CardView.CARD_SIZE.y * READ_SCALE + 14.0)
	plaque.size = Vector2(CardView.CARD_SIZE.x * READ_SCALE + 50.0, 150.0)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reader.add_child(plaque)
	var name_l := SymTheme.title_label(ci.display_name(_db), 24, SymTheme.ENERGY_YELLOW)
	name_l.position = Vector2(18.0, 10.0)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(name_l)
	var text_l := SymTheme.body_label(ci.display_text(_db), 19)
	text_l.position = Vector2(18.0, 48.0)
	text_l.size = plaque.size - Vector2(36.0, 60.0)
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(text_l)
	# Cerrar: cualquier clic sobre el atril.
	var catcher := Control.new()
	catcher.size = Vector2(CardView.CARD_SIZE.x * READ_SCALE + 50.0,
		CardView.CARD_SIZE.y * READ_SCALE + 180.0)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			_close_reader())
	_reader.add_child(catcher)
	_reader.modulate.a = 0.0
	var tw := _reader.create_tween()
	tw.tween_property(_reader, "modulate:a", 1.0, 0.14)
	Sfx.play("card_hover")


func _close_reader() -> void:
	if _reader != null and is_instance_valid(_reader):
		_reader.queue_free()
	_reader = null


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
	var played: bool = _director.run(func(): return engine.play_card(cv.card, target))
	if not played:
		cv.animate_reject()
		return
	_busy = true
	Sfx.play("card_play")
	# El gesto lo elige la carta: atacar saca la peineta, defender el OK. Si trae
	# tirada, la actitud la pondrá la moneda al caer — se guarda cuál toca.
	_flip_attitude = "flip" if cv.card.effective_type(_db) == "attack" else "ok"
	_hand_cursor.react_to_card(_db, cv.card)
	# La carta sale de la mano YA: la mano se recoloca mientras vuela.
	var detached := _hand.detach(uid)
	if detached != null:
		detached.animate_play(PLAY_CENTER, DISCARD_POINT)
		Vfx.trail(_fx, PLAY_CENTER, SymTheme.PUDRE_GREEN)
	_hand.sync(engine.cards.hand)
	_hand.refresh_playable(engine.player.energy)
	_set_energy(engine.player.energy)
	await TweenKit.wait(self, TweenKit.CARD_PLAY_RISE_TIME)
	# EL MAGO: la animación ES el ataque, y va ANTES de que caigan los números.
	# Elemental con objetivo: el proyectil vuela de la mano al enemigo. Sin
	# objetivo: el impacto revienta sobre TU barra. Arcano: no viaja — el glifo
	# gira sobre la mano y estalla ahí. En los tres casos la ACTITUD (peineta/OK)
	# llega AL IMPACTAR, no antes — como la moneda pone la suya al caer.
	if _run != null and _run.character == "mago":
		# La familia del hechizo: la de la carta, o el PAR canónico si es una
		# fusión — las fusiones con arte de bola VUELAN igual que un elemento.
		var fam: String = _db.card(cv.card.template_id).family
		if cv.card.is_hybrid():
			var fams: Array = cv.card.effective_families(_db).duplicate()
			fams.sort_custom(func(a, b):
				return HandCursor.FAM_ORDER.find(String(a)) < HandCursor.FAM_ORDER.find(String(b)))
			fam = String(fams[0])
			if fams.size() > 1 and fams[1] != fams[0]:
				fam += "_" + String(fams[1])
		var hand_at: Vector2 = _hand_cursor.position + Vector2(20.0, -60.0)
		if fam == "arcano":
			var glyph := Vfx.arcane_glyph(_fx, hand_at)
			await glyph.finished
			# El glifo estalla: el puñetazo del slime (cast_arcano_3) remata y
			# cae en la actitud — el estallido ES el impacto del arcano.
			if is_instance_valid(_hand_cursor):
				_hand_cursor.set_pose("cast_arcano_3", true, _flip_attitude)
				_hand_cursor.jab(1)
				Vfx.hand_flash(_fx, hand_at)
			Vfx.screen_flash(_fx, Vfx.ARCANO_COLOR, 0.10, 0.5)
		elif Vfx.ELEMENT_COLOR.has(fam):
			var color: Color = Vfx.ELEMENT_COLOR[fam]
			var tv: ActorView = _enemy_views.get(target, null) if target != null else null
			if tv != null and is_instance_valid(tv):
				# EL DISPARO: puñetazo (cast_X_3), flash blanco de la mano y
				# tinte ambiental del elemento, en el MISMO instante en que la
				# bola nace — sincronía por código, no por timers.
				# set_pose es check-first: sin PNG del _3, la pose aguanta.
				_hand_cursor.set_pose("cast_" + fam + "_3", true)
				_hand_cursor.jab(1)
				Vfx.hand_flash(_fx, hand_at)
				Vfx.screen_flash(_fx, color, 0.10, 0.5)
				var flight := Vfx.projectile(_fx, hand_at, tv.hit_point(), fam)
				await flight.finished
			else:
				# Que se vea la cadena cast_X → cast_X_2 antes del estallido.
				await TweenKit.wait(self, 0.35)
				_hand_cursor.set_pose("cast_" + fam + "_3", true)
				_hand_cursor.jab(1)
				Vfx.hand_flash(_fx, hand_at)
				Vfx.screen_flash(_fx, color, 0.10, 0.5)
				Vfx.impact_burst(_fx, _player_view.hit_point(), fam)
			if is_instance_valid(_hand_cursor):
				_hand_cursor.set_pose(_flip_attitude, true)
				_hand_cursor.punch(0.8)
	await _director.playback()
	# DOBLE O NADA: si la tirada dejó bote, el tenedor decide. El bucle aguanta
	# los relances encadenados; perder o cobrar siempre lo cierra.
	while not engine.pending_double.is_empty():
		await _double_choice()
	_busy = false
	_refresh()


## Actitud que la moneda pondrá al caer (peineta si la carta era de ataque).
var _flip_attitude: String = "ok"


## La tirada, en pantalla: la moneda REAL sale de la punta de la mano (que está
## en `catch`, esperándola) y al aterrizar la mano opina — peineta u OK si cara,
## y si cruz la mano se queda vacía: el sello de deuda ya dice lo demás.
func _on_coin_flip(won: bool) -> void:
	var from: Vector2 = _hand_cursor.position + Vector2(24.0, -70.0)
	Sfx.play("card_play", 1.4)
	Vfx.coin_toss(_fx, from, won, func(w: bool) -> void:
		if not is_instance_valid(_hand_cursor):
			return
		if w:
			_hand_cursor.set_pose(_flip_attitude, true)
			_hand_cursor.punch(0.8)
		else:
			_hand_cursor.set_pose("point"))


## EL BOTE del doble o nada, con el tenedor de siempre: la MISMA pregunta que el
## altar —esto o aquello, léelo antes—, así que el mismo panel. Cancelar (ESC)
## COBRA: salirse del tenedor jamás deja el bote colgado ni el turno secuestrado.
func _double_choice() -> void:
	var pd: Dictionary = engine.pending_double
	var ci: CardInstance = pd["card"]
	var mult: int = int(pd["mult"])
	var paths: Array = [
		{"title": "COBRAR", "flavour": "trato hecho", "card": ci,
			"note": "El bote se aplica ×%d, ahora." % mult,
			"color": SymTheme.ENERGY_YELLOW},
		{"title": "RELANZAR", "flavour": "doble o nada", "card": ci,
			"note": "Cara: el bote pasa a ×%d." % (mult * 2),
			"warn": "Cruz: pierdes el bote entero y la DEUDA se cobra.",
			"color": SymTheme.DMG_RED},
	]
	var fork := ForkPanel.new().setup(_db, "DOBLE O NADA",
		"la moneda sigue en la mesa · bote ×%d" % mult, paths, "COBRAR Y CERRAR")
	add_child(fork)
	var done := [false, 0]
	fork.chosen.connect(func(i: int) -> void:
		done[1] = i
		done[0] = true)
	fork.cancelled.connect(func() -> void:
		done[1] = 0
		done[0] = true)
	while not done[0]:
		await get_tree().process_frame
	fork.queue_free()
	if done[1] == 0:
		_director.run(func(): engine.double_collect())
		await _director.playback()
		if is_instance_valid(_hand_cursor):
			_hand_cursor.set_pose(_flip_attitude, true)
	else:
		_director.run(func(): engine.double_relaunch())
		if is_instance_valid(_hand_cursor):
			_hand_cursor.set_pose_chain(["coin", "catch"])
		await _director.playback()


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
	_hand_cursor.punch(1.0)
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
	_busy = false
	_refresh()
