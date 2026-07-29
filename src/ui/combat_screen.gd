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
## Rediseño 28 jul (2ª vuelta): la barra horizontal se fue y la vida es TU BRAZO
## (ArmHealth), arriba a la derecha, con la cifra a su izquierda. Fuera del
## camino del abanico y del altar, y por encima de los brazos de energía.
const PLAYER_ARM := Vector2(1792.0, 34.0)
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
var _player_view: ArmHealth       # la vida del jugador: su brazo por bandas
var _player_status: StatusStrip   # sus estados, bajo el brazo
var _enemy_views: Dictionary = {}   # combatant -> ActorView
var _shake: CameraShake
var _director: AnimDirector
var _arms: Array = []            # TextureRect por punto de energía (3)
var _energy_extra: Label         # "+N" cuando la energía pasa de 3
var _energy_shown: int = -1
var _piles_label: Label
var _end_turn_btn: Button
var _aviso: AvisoPanel           # las tarjetas de "SE AVECINA"
## El contrato de la esquina y su aspa. Se agita cuando hay un arma nueva que
## nadie te ha explicado todavía.
var _ayuda_btn: TextureButton = null
var _aviso_ayuda: Label = null
var _mecanica_pendiente: String = ""
var _ayuda_t: float = 0.0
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
func setup(db: Db, p_engine: CombatEngine, background: String,
		run: RunState = null) -> void:
	_db = db
	engine = p_engine
	_run = run
	Sfx.setup(self)
	_build(background)
	_spawn_player()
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

	# El grimorio cuelga JUSTO de "Fin de turno" (28 jul, 2ª vuelta): mismo canto
	# izquierdo que el botón y pegado a su base (el botón acaba en y=938). Su
	# aviso sale hacia la izquierda (470 de ancho a x−264) y no se sale de pantalla.
	if _run != null:
		_grimoire = GrimoireView.new().setup(_run, _db)
		_grimoire.position = Vector2(END_TURN_RECT.position.x, END_TURN_RECT.end.y + 8.0)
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

	# EL AVISO: lo que viene, en tarjetas que se leen de un vistazo (rediseño 28
	# jul). Los datos son los intents del motor — siempre visibles (pilar 4).
	_montar_ayuda()
	_aviso = AvisoPanel.new().setup(AVISO_RECT.size.x, engine.character == "mago")
	_aviso.position = AVISO_RECT.position
	add_child(_aviso)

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
	# Bajo la pestaña del grimorio, que ahora ocupa la franja de 946 a 1008.
	_piles_label.position = Vector2(1600.0, 1016.0)
	_piles_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_piles_label)
	# El log de texto murió (28 jul): lo que pasaba lo cuentan los números y el
	# director, y lo que VA a pasar lo cuenta el AVISO. Dos relojes sobraban.


## El jugador ya no tiene cuerpo en la arena: su cuerpo es la MANO, que sigue al
## ratón. Su VIDA es el brazo partido en bandas (ArmHealth) arriba a la derecha,
## con la cifra al lado; sus estados van justo debajo, en su propia tira.
func _spawn_player() -> void:
	_player_view = ArmHealth.new().setup(_run.character if _run != null else "leproso")
	_player_view.position = PLAYER_ARM
	_arena.add_child(_player_view)
	_player_status = StatusStrip.new().setup()
	_player_status.position = PLAYER_ARM + Vector2(-138.0, 150.0)
	_arena.add_child(_player_status)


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


## Devuelve Control, no ActorView: el jugador ya no es un ActorView sino un
## ArmHealth. Los dos hablan el mismo idioma (sync/hit_point/react_hit), que es
## lo único que el director les pide.
func _actor_for(combatant) -> Control:
	if combatant == engine.player:
		return _player_view
	return _enemy_views.get(combatant, null)


# --- Refresco ----------------------------------------------------------------

## EL AVISO: una tarjeta por enemigo con la cifra en grande y el total entrante
## contra tu bloqueo. La composición vive en AvisoPanel; aquí sólo se le pasan
## los intents del motor y el bloqueo que tienes ahora mismo.
## LAS ARMAS QUE NO HAS VISTO. Si un bicho anuncia algo que esta run todavía no
## te han explicado, se agita y le sale un interrogante al lado. En cuanto lo
## lees, deja de hacerlo para siempre.
const MECANICAS_QUE_SE_EXPLICAN := ["steal_cards", "seal_cards", "ritual", "ordeal"]
## Y cada una con su voz al anunciarse: se oye venir antes de verla.
const VOZ_MECANICA := {
	"steal_cards": "robo_enemigo", "seal_cards": "sello_boca",
	"ritual": "ritual", "ordeal": "ordalia_cerco",
}


## EL CONTRATO ES EL QUE AVISA. Cuando un bicho anuncia un arma que esta run no
## te han explicado, se agita el ¿AYUDA? de la esquina y le sale un aspa. Pedir
## explicaciones es cosa tuya: si no le das, no pasa nada — el aviso se queda ahí
## mientras el arma siga sobre la mesa.
##
## Va aquí y no colgado del bicho a propósito: la ayuda del juego se pide siempre
## en el mismo sitio, y pulsar a un enemigo tiene que seguir siendo apuntarle.
func _marcar_mecanicas() -> void:
	if _run == null:
		return
	var pendiente := ""
	for entry in engine.current_intents():
		var move := String((entry["intent"] as Dictionary).get("move", ""))
		if MECANICAS_QUE_SE_EXPLICAN.has(move) and not _run.mecanicas_vistas.has(move):
			pendiente = move
			break
	if pendiente == _mecanica_pendiente:
		return
	_mecanica_pendiente = pendiente
	if pendiente != "":
		Sfx.play(String(VOZ_MECANICA.get(pendiente, "ui_click")))
	if _aviso_ayuda != null:
		_aviso_ayuda.visible = pendiente != ""
	if pendiente == "" and _ayuda_btn != null:
		_ayuda_btn.position = AYUDA_RECT.position


func _explicar_mecanica(id: String) -> void:
	if _run != null and not _run.mecanicas_vistas.has(id):
		_run.mecanicas_vistas.append(id)
	_mecanica_pendiente = ""
	if _aviso_ayuda != null:
		_aviso_ayuda.visible = false
	if _ayuda_btn != null:
		_ayuda_btn.position = AYUDA_RECT.position
	add_child(MecanicaPopup.new().abrir(id))


## EL CONTRATO, en la esquina. El tutorial no se ve una vez y se pierde: queda
## colgado abajo a la izquierda y se puede releer entero cuando quieras.
const AYUDA_RECT := Rect2(26.0, 838.0, 168.0, 168.0)


func _montar_ayuda() -> void:
	var b := TextureButton.new()
	if ResourceLoader.exists(TutorialScreen.ICONO):
		b.texture_normal = load(TutorialScreen.ICONO)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.position = AYUDA_RECT.position
	b.size = AYUDA_RECT.size
	b.modulate = Color(1.0, 1.0, 1.0, 0.62)
	b.mouse_entered.connect(func() -> void: b.modulate.a = 1.0)
	b.mouse_exited.connect(func() -> void: b.modulate.a = 0.62)
	b.pressed.connect(_abrir_ayuda)
	add_child(b)
	_ayuda_btn = b
	# El aspa: se enciende cuando hay algo que explicar y se apaga al leerlo.
	_aviso_ayuda = SymTheme.title_label("!", 40, SymTheme.DMG_RED)
	_aviso_ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso_ayuda.size = Vector2(44.0, 44.0)
	_aviso_ayuda.position = AYUDA_RECT.position + Vector2(AYUDA_RECT.size.x - 26.0, 2.0)
	_aviso_ayuda.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso_ayuda.visible = false
	add_child(_aviso_ayuda)
	var rotulo := SymTheme.grimorio_label("¿AYUDA?", 17, SymTheme.CHITIN_AMBER)
	rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rotulo.size = Vector2(AYUDA_RECT.size.x, 24.0)
	rotulo.position = AYUDA_RECT.position + Vector2(0.0, AYUDA_RECT.size.y - 6.0)
	rotulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rotulo)


## Un solo botón para todo lo que se puede preguntar: si hay un arma nueva sobre
## la mesa, explica ESA; si no, abre el tutorial del mazo para releerlo entero.
func _abrir_ayuda() -> void:
	if _mecanica_pendiente != "":
		_explicar_mecanica(_mecanica_pendiente)
		return
	TutorialScreen.consultar_en(self, engine.character)


func _update_aviso() -> void:
	if _aviso == null:
		return
	# En la SALA DE AYUDA no hay nadie enfrente: un panel de amenazas vacío no
	# informa de nada y encima ocupa la esquina.
	_aviso.visible = not engine.enemies.is_empty()
	_aviso.show_intents(engine.current_intents(), engine.player.block)
	_marcar_mecanicas()


func _refresh(first: bool = false) -> void:
	if engine.phase == CombatEngine.Phase.VICTORY or engine.phase == CombatEngine.Phase.DEFEAT:
		Sfx.play("victory" if engine.phase == CombatEngine.Phase.VICTORY else "defeat")
		combat_finished.emit(engine.result())
		return
	_set_energy(engine.player.energy)
	_player_view.sync(engine.player, not first)
	_player_status.sync(engine.player.powers)
	_piles_label.text = "Robo %d  ·  Descarte %d" % [
		engine.cards.draw_pile.size(), engine.cards.discard_pile.size()]
	_sync_enemies(first)
	_hand.sync(engine.cards.hand, first)
	_refresh_playable()


## Gastar energía APAGA brazos de derecha a izquierda; recuperarla los enciende.
## El que cambia da un golpe de escala — el gesto se siente hecho, no fundido.
## Por qué rebotó la carta, en palabras. Sólo los motivos que el jugador no puede
## deducir mirando: quedarse sin energía ya se ve en los brazos.
const BLOCK_REASON := {
	"sello_ataque": "FAUCES COSIDAS — no puedes atacar",
	"sello_guardia": "CAPARAZÓN ROTO — no puedes defenderte",
	"cerrojo": "CERROJO — ya has jugado tus cartas este turno",
	"maldicion": "La maldición del mazo te prohíbe atacar",
}


## Un aviso corto que sale bajo el panel de "SE AVECINA" y se apaga solo.
func _toast(text: String) -> void:
	if text == "":
		return
	var l := SymTheme.title_label(text, 22, SymTheme.DMG_RED.lightened(0.25))
	l.add_theme_constant_override("outline_size", 7)
	l.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	l.position = Vector2(AVISO_RECT.position.x, AVISO_RECT.position.y - 46.0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 14.0, 1.1)
	tw.parallel().tween_interval(0.75)
	tw.chain().tween_property(l, "modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)


## Qué cartas quedan jugables AHORA. La legalidad la dicta el MOTOR, no la
## energía: los sellos y el cerrojo del bestiario también apagan cartas, y con su
## motivo, para que la carta pueda decir por qué está muerta.
func _refresh_playable() -> void:
	_hand.refresh_playable(func(ci: CardInstance) -> Dictionary:
		var v := engine.can_play(ci,
			engine.enemies[0] if not engine.enemies.is_empty() else null)
		# "sin_objetivo" no es estar sellada: esas cartas se juegan arrastrándolas
		# sobre el bicho, así que aquí no cuentan como impedimento.
		if not bool(v["ok"]) and String(v["reason"]) == "sin_objetivo":
			return {"ok": true, "reason": ""}
		return v)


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
	# EL TEMBLOR DEL CONTRATO cuando hay un arma nueva sin explicar. Va aquí y no
	# en un Tween en bucle porque tiene que poder pararse en seco al pulsarlo, sin
	# dejar el nodo desplazado a medio camino.
	if _ayuda_btn != null and _mecanica_pendiente != "":
		_ayuda_t += _delta
		_ayuda_btn.position = AYUDA_RECT.position + Vector2(
			sin(_ayuda_t * 16.0) * 4.0, sin(_ayuda_t * 3.0) * 5.0)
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
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reader.add_child(plaque)
	var name_l := SymTheme.title_label(ci.display_name(_db), 24, SymTheme.ENERGY_YELLOW)
	name_l.position = Vector2(18.0, 10.0)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(name_l)
	# AQUÍ el texto va ENTERO, sin recortar y sin resumir: la carta enseña lo justo
	# y el atril enseña la letra pequeña. Por eso la placa CRECE con el texto en
	# vez de tener alto fijo — antes eran 150 px clavados y una carta larga se
	# salía también aquí, que era el único sitio donde no podía pasar.
	var ancho := CardView.CARD_SIZE.x * READ_SCALE + 50.0
	var text_l := SymTheme.body_label(ci.display_text(_db), 19)
	text_l.position = Vector2(18.0, 48.0)
	text_l.size = Vector2(ancho - 36.0, 0.0)
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(text_l)
	var alto: float = text_l.get_theme_font("font").get_multiline_string_size(
		text_l.text, HORIZONTAL_ALIGNMENT_LEFT, ancho - 36.0, 19, -1,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND).y
	text_l.size.y = alto
	plaque.size = Vector2(ancho, maxf(alto + 70.0, 110.0))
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
	var gate := engine.can_play(cv.card, target)
	var played: bool = _director.run(func(): return engine.play_card(cv.card, target))
	if not played:
		cv.animate_reject()
		Sfx.play("card_reject")
		# Una carta sellada rebotaba en silencio y parecía un bug. Ahora dice por qué.
		_toast(BLOCK_REASON.get(String(gate.get("reason", "")), ""))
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
	_refresh_playable()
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
		# EL SONIDO DEL HECHIZO, en el instante en que sale de la mano. Va por
		# familia BASE (una fusión fuego_escarcha suena a fuego, que es quien
		# manda): son grabaciones suyas, una por elemento.
		Sfx.play("cast_" + fam.split("_")[0])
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
## La reproducción del director es una corrutina larga: para cuando llega la
## moneda, la pantalla puede haberse ido (victoria, salir al menú). Sin esta
## guarda se le pediría un gesto a una mano ya liberada.
func _on_coin_flip(won: bool) -> void:
	if not is_instance_valid(_hand_cursor) or not is_instance_valid(_fx):
		return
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
	_refresh_playable()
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
	_refresh_playable()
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
	_refresh_playable()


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
	await _run_ordeal()


## LA ORDALÍA: si el turno nuevo nace con una prueba pendiente, se planta encima
## de todo antes de que puedas tocar una carta. Fallarla pierde el turno — y eso
## lo ejecuta el motor, aquí sólo se le dice si la pasaste. Puede encadenarse
## (fallar la prueba acaba el turno y el siguiente puede traer otra).
func _run_ordeal() -> void:
	while not engine.pending_ordeal.is_empty() \
			and engine.phase == CombatEngine.Phase.PLAYER_MAIN:
		_busy = true
		var spec: Dictionary = engine.pending_ordeal.duplicate()
		var overlay := OrdealOverlay.new().setup(spec, engine.turn * 7919)
		add_child(overlay)
		var passed: bool = await overlay.finished
		_toast("" if passed else "ORDALÍA FALLADA — pierdes el turno")
		_director.run(func(): engine.resolve_ordeal(passed))
		await _director.playback()
		_busy = false
		_refresh()
