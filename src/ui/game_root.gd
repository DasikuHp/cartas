class_name GameRoot
extends Control
## Shell del juego: título → run (combate/draft/descanso/fusión) → fin. Cambia
## pantallas según el estado de RunState, auto-guarda tras cada paso y restaura
## desde user://symbiont_save.json. La lógica vive en src/core; esto solo orquesta.

const SAVE_PATH := "user://symbiont_save.json"
const BACKGROUNDS := {
	"combat": "res://assets/ai/bg_cienaga.png",
	"elite": "res://assets/ai/bg_cueva_quitinosa.png",
	"boss": "res://assets/ai/bg_nido.png",
}
## Portada (28 jul): los cuatro personajes haciéndose la peineta bajo la luna.
## Va SIN tinte ni viñeta — el chiste es el fondo, no se apaga. El _wide es el
## reencuadre 16:9 hecho con ffmpeg: cuadrado nítido al centro (los cuatro
## enteros) y laterales rellenos con la propia imagen desenfocada.
const MENU_BG := "res://assets/ai/bg_menu_wide.png"

var db: Db
var run: RunState
var _screen: Control = null
var _pause: PauseMenu = null
var _wiping: bool = false     # hay un barrido de transición en curso
var _pendiente: Control = null  # cambio de pantalla pedido mientras barría
## Lo cobrado y lo pagado en el último combate, para que la pantalla de botín
## pueda enseñar el recibo: cuánto entró, por qué (racha incluida) y cuánto se
## fue en alquiler. Un cobro que no se ve no enseña nada.
var _recibo: Dictionary = {}


func _ready() -> void:
	theme = SymTheme.build()
	PauseMenu.apply_saved_config()
	# El reproductor se monta AQUÍ, con el shell ya en el árbol, para que cuelgue
	# de la raíz y viva toda la sesión. Montarlo desde la pantalla de combate lo
	# ataba a esa pantalla, y la primera en montarse es la sala del tutorial.
	Sfx.setup(self)
	db = Db.load_all()
	_show_title()


## ESC abre el menú de pausa desde cualquier pantalla de la run (no en el
## título: allí no hay nada que pausar). Va en `_unhandled_input` a propósito —
## el tenedor de fusión captura su ESC en `_input` y lo consume, así que
## cancelar una fusión sigue ganando a pausar.
func _unhandled_input(event: InputEvent) -> void:
	if _pause != null or _screen == null:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if (event as InputEventKey).keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	_open_pause()


## El menú de ESC. En la portada sale igual (para tocar la configuración sin
## empezar partida), pero sin la salida de "elegir otra mano": allí no hay run
## que perder y ese botón ya es "Nueva run".
func _open_pause() -> void:
	_pause = PauseMenu.new().setup(_screen is CombatScreen, run != null)
	_pause.resumed.connect(func() -> void: _pause = null)
	_pause.to_title.connect(_on_pause_title)
	_pause.to_hands.connect(_on_pause_hands)
	_pause.quit_game.connect(_on_pause_quit)
	add_child(_pause)


## Cambiar de mano es empezar de cero: la run vieja se tira (ya se confirmó en el
## menú) y se entra directo al carrusel.
func _on_pause_hands() -> void:
	_pause = null
	run = null
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	_on_new_run()


func _on_pause_title() -> void:
	_pause = null
	if run != null:
		_save()
	# La run se suelta al volver a la portada: lo guardado manda, y "Continuar"
	# la relee del disco. Además así ESC deja de pausar en el título, donde no
	# hay nada que pausar.
	run = null
	_show_title()


func _on_pause_quit() -> void:
	_pause = null
	if run != null:
		_save()
	get_tree().quit()


## Cambiar de pantalla con TRANSICIÓN: el barrido tapa, se hace el cambio por
## debajo, y destapa. Antes la pantalla se sustituía en un frame y el juego se
## sentía a trozos. La primera pantalla entra sin barrido — no hay nada de lo que
## venir.
## Los cambios se ENCOLAN, uno detrás de otro. Antes, si llegaba un segundo
## cambio mientras el primero barría, se hacía a pelo — y entonces el barrido en
## curso terminaba y montaba SU pantalla encima de la nueva. Eso es lo que dejaba
## la partida colgada en la sala de ayuda: sin tutorial, sin cartas y sin
## enemigos, porque el combate real ya se había montado y se había vuelto a
## sustituir por la sala.
func _swap_screen(next: Control) -> void:
	if _wiping:
		if _pendiente != null and is_instance_valid(_pendiente):
			_pendiente.queue_free()
		_pendiente = next
		return
	if _screen == null:
		_do_swap(next)
		return
	_wiping = true
	var wipe: ScreenWipe = await ScreenWipe.cover(self)
	_do_swap(next)
	# El pestillo NO se suelta hasta que el barrido ha destapado del todo: si se
	# soltara aquí, un cambio pedido a mitad del destapado se haría a pelo por
	# debajo de una cortina que todavía se está abriendo.
	await wipe.reveal()
	_wiping = false
	if _pendiente != null:
		var siguiente := _pendiente
		_pendiente = null
		_swap_screen(siguiente)


func _do_swap(next: Control) -> void:
	# Red de seguridad del reloj: cualquier cambio de pantalla lo devuelve a 1.
	# El hitstop del combate lo baja a 0 durante un instante y no puede pasar que
	# una transición se lo lleve por delante.
	Engine.time_scale = 1.0
	if _screen != null:
		_screen.queue_free()
	_screen = next
	add_child(next)
	# El barrido y el menú de pausa viven por encima de cualquier pantalla.
	if _pause != null and is_instance_valid(_pause):
		move_child(_pause, get_child_count() - 1)


## Portada nueva (28 jul): fuera el nido y fuera el panel de caja. El menú ocupa
## el mismo hueco central de siempre, pero es texto puro con contorno de tinta
## flotando sobre el arte — se lee por el outline, no por apagar el fondo.
func _show_title() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = load(MENU_BG)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	center.add_child(vbox)
	# El título es el chiste del cuadro: los cuatro se hacen la peineta. Va en
	# Grenze Gotisch — la gótica señorial que se retiró de la UI por ilegible
	# sirve aquí: dos palabras que se leen solas.
	var title := SymTheme.title_label("FUCK YOU", 148, SymTheme.ENERGY_YELLOW)
	title.add_theme_font_override("font", load("res://assets/fonts/grenze/GrenzeGotisch.ttf"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	title.add_theme_constant_override("outline_size", 16)
	vbox.add_child(title)
	var tag := SymTheme.body_label("El mazo ES el cuerpo.", 20)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	tag.add_theme_constant_override("outline_size", 8)
	vbox.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, 26.0)
	vbox.add_child(gap)
	var new_btn := SymTheme.menu_button("Nueva run")
	new_btn.pressed.connect(_on_new_run)
	vbox.add_child(new_btn)
	if FileAccess.file_exists(SAVE_PATH):
		var cont := SymTheme.menu_button("Continuar")
		cont.pressed.connect(_on_continue)
		vbox.add_child(cont)
	_swap_screen(root)


## "Nueva run" ya no arranca nada: primero se elige la mano (boceto 27 jul).
func _on_new_run() -> void:
	var screen := HandSelectScreen.new().setup()
	screen.hand_chosen.connect(_start_run)
	_swap_screen(screen)


## La run nace aquí, con la mano elegida en el carrusel.
##
## Antes del primer nodo se cuela el tutorial: sala sin enemigos, el contrato
## delante y SOLO el mazo que llevas. Sale CADA VEZ hasta que marques la casilla;
## como se entra con una mano distinta cada vez, acabas viendo los tres.
func _start_run(character: String) -> void:
	run = RunState.start_new(db, int(Time.get_unix_time_from_system()), character)
	_save()
	if bool(PauseMenu.load_config().get("tutorial_visto", false)):
		_next_node()
		return
	_show_tutorial(character)


## LA SALA DE AYUDA. Es la pantalla de combate entera —fondo, mano, grimorio,
## brazo de vida— con el hueco del enemigo VACÍO y el ítem ¿AYUDA? colgado ahí.
## Se explica el juego en el sitio donde se juega, con las cartas ya delante, no
## en una pantalla de texto aparte.
func _show_tutorial(character: String) -> void:
	var screen := CombatScreen.new()
	screen.setup(db, run.make_tutorial(), BACKGROUNDS["combat"], run)
	# Va el PERSONAJE, no el mazo: el burgués juega el mazo "coinflip" y el
	# tutorial habla por personaje.
	var tuto := TutorialScreen.montar_en(screen, character)
	tuto.tutorial_done.connect(_on_tutorial_done)
	_swap_screen(screen)


## Hay DOS salidas de la sala (el botón del ítem y cerrar turno sin bichos) y las
## dos llegan aquí: sin el pestillo, salir por una tras la otra encadenaría dos
## nodos de golpe.
var _tutorial_cerrado: bool = false


func _on_tutorial_done(no_repetir: bool) -> void:
	if _tutorial_cerrado:
		return
	_tutorial_cerrado = true
	if no_repetir:
		var cfg := PauseMenu.load_config()
		cfg["tutorial_visto"] = true
		PauseMenu.save_config(cfg)
	_next_node()


func _on_continue() -> void:
	run = SaveIo.load_run(SAVE_PATH, db)
	if run.has_rewards():
		_show_draft()   # el save cayó a mitad de botín: no se pierde
	else:
		_next_node()


func _save() -> void:
	SaveIo.save_run(run, SAVE_PATH)


## Decide la pantalla del nodo actual de la run.
func _next_node() -> void:
	_save()
	if run.defeated:
		_show_end("LA CRIATURA HA CAÍDO", SymTheme.DMG_RED)
		return
	if run.is_complete():
		# Ganar no acaba nada: LA ESPIRAL da otra vuelta, con una regla más en
		# contra. La run sólo se termina muriendo.
		_show_cycle_gate()
		return
	var node := run.current_encounter()
	match node.get("type", ""):
		"rest":
			_show_rest()
		_:
			_show_combat(node.get("type", "combat"))


func _show_combat(node_type: String) -> void:
	var engine := run.make_combat()
	var screen := CombatScreen.new()
	screen.setup(db, engine, BACKGROUNDS.get(node_type, BACKGROUNDS["combat"]), run)
	screen.combat_finished.connect(_on_combat_finished)
	_swap_screen(screen)


func _on_combat_finished(result: Dictionary) -> void:
	# EL COBRO va ANTES de aplicar el resultado, porque `apply_combat_result`
	# avanza el índice y el tipo de nodo se pierde. Y el ALQUILER va después de
	# cobrar: primero te pagan, luego te reclaman.
	var tipo := String(run.current_encounter().get("type", "combat"))
	_recibo = {}
	if result.get("victory", false):
		_recibo["botin"] = run.cobrar_botin(tipo, bool(result.get("sin_dano", false)))
		run.correr_interes()
		_recibo["alquiler"] = run.pagar_alquiler()
	run.apply_combat_result(result)
	# El bestiario se lleva su lección a un fichero PROPIO: el save de la run se
	# borra al morir, y lo que aprenden los bichos tiene que sobrevivirte.
	var brain_data := BrainStore.load_all()
	BrainStore.digest(brain_data, run.character, result.get("brain", {}))
	BrainStore.save_all(brain_data)
	_save()
	if result.get("victory", false) and run.has_rewards():
		_show_draft()
	else:
		_next_node()


func _show_draft() -> void:
	var screen := DraftScreen.new()
	screen.setup(db, run, _recibo)
	screen.reward_taken.connect(_on_reward_taken)
	screen.fusion_requested.connect(_show_fusion.bind("draft"))
	_swap_screen(screen)


## El TENDERO ya no es una pantalla: vive tumbado en el suelo del propio botín.
func _on_reward_taken() -> void:
	_next_node()


func _show_rest() -> void:
	var screen := RestScreen.new()
	screen.setup(db, run)
	screen.rest_done.connect(_next_node)
	screen.fusion_requested.connect(_show_fusion.bind("rest"))
	_swap_screen(screen)


func _show_fusion(origin: String) -> void:
	var screen := FusionScreen.new()
	screen.setup(db, run)
	screen.fusion_done.connect(_on_fusion_done.bind(origin))
	_swap_screen(screen)


func _on_fusion_done(origin: String) -> void:
	_save()
	# Desde el botín, elegir la vía AMALGAMA ya gastó la recompensa: al salir de la
	# cámara se avanza, no se vuelve a ofrecer el botín.
	if origin == "draft":
		_next_node()
	else:
		_show_rest()


## EL BRAZO Y LAS CUENTAS. Lo que se enseña al cerrar una vuelta o al morir ya no
## es la criatura —el bicho de partes que no aparece por ningún lado desde que el
## jugador dejó de tener cuerpo en la arena—, sino TU BRAZO flotando, que es lo
## que has estado mirando toda la partida, y los números de la run al lado.
func _arm_and_stats() -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(620.0, 400.0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var arm := ArmHealth.new().setup(run.character)
	arm.position = Vector2(200.0, 10.0)
	arm.set_values(run.player_hp, run.player_max_hp, 0, false)
	holder.add_child(arm)
	# Flotando: sube y baja despacio, sin más. Que se vea vivo aunque no haya
	# combate — es lo único tuyo que queda en pantalla.
	var tw := arm.create_tween()
	tw.set_loops()
	tw.tween_property(arm, "position:y", 26.0, 1.9) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_property(arm, "position:y", 10.0, 1.9) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)

	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 6)
	stats.position = Vector2(330.0, 60.0)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(stats)
	var sellos := 0
	for ci in run.deck:
		sellos += ci.seals.size()
	for entry in [
		["Vuelta", str(run.cycle)],
		["Mazo", "%d cartas" % run.deck.size()],
		["Sellos", str(sellos)],
		["Plasma", str(run.plasma)],
		["Grimorio", "%d fusiones" % run.grimoire.keys().size()],
	]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var k := SymTheme.body_label(String(entry[0]), 18,
			SymTheme.TEXT_LIGHT.darkened(0.3))
		k.custom_minimum_size = Vector2(110.0, 0.0)
		row.add_child(k)
		row.add_child(SymTheme.title_label(String(entry[1]), 22, SymTheme.CHITIN_AMBER))
		stats.add_child(row)
	return holder


## LA ESPIRAL: cerraste una vuelta. Se te enseña qué regla nueva entra en vigor
## —porque cada vuelta cambia una regla, no sube un número— y se baja otra vez
## con el mismo mazo y la misma criatura.
func _show_cycle_gate() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(SymTheme.backdrop("res://assets/ai/bg_nido.png", 0.35))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	center.add_child(vbox)

	var title := SymTheme.title_label("VUELTA %d SUPERADA" % run.cycle, 52,
		SymTheme.ENERGY_YELLOW)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
	vbox.add_child(title)

	# Qué te espera abajo. Se dice ANTES de bajar: el juego avisa siempre.
	var siguiente := run.cycle       # índice de la regla que estrena la vuelta que viene
	var linea: String
	if siguiente <= RunState.CYCLE_RULES.size():
		var regla: Dictionary = RunState.CYCLE_RULES[siguiente - 1]
		linea = "%s — %s" % [regla["name"], regla["desc"]]
	else:
		linea = "LA HOSTILIDAD — el bestiario entero crece otra vez."
	var sub := SymTheme.body_label("Abajo espera: " + linea, 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub)
	if not run.cycle_rules().is_empty():
		var ya := PackedStringArray()
		for r in run.cycle_rules():
			ya.append(String(r["name"]))
		var activas := SymTheme.body_label("Ya en vigor: " + ", ".join(ya), 16,
			SymTheme.TEXT_LIGHT.darkened(0.25))
		activas.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(activas)

	vbox.add_child(_arm_and_stats())

	var bajar := SymTheme.menu_button("Bajar otra vuelta", 340.0)
	bajar.pressed.connect(func() -> void:
		run.advance_cycle()
		_next_node())
	vbox.add_child(bajar)
	var salir := SymTheme.menu_button("Dejarlo aquí", 340.0)
	salir.pressed.connect(func() -> void:
		if FileAccess.file_exists(SAVE_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
		run = null
		_show_title())
	vbox.add_child(salir)
	_swap_screen(root)


func _show_end(msg: String, color: Color) -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(SymTheme.backdrop("res://assets/ai/bg_nido.png", 0.4))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)
	vbox.add_child(SymTheme.title_label(msg, 36, color))
	vbox.add_child(_arm_and_stats())
	var again := Button.new()
	again.text = "Nueva run"
	again.pressed.connect(_on_new_run)
	vbox.add_child(again)
	_swap_screen(root)
