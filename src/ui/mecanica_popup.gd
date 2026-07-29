class_name MecanicaPopup
extends Control
## LO QUE ACABA DE HACER ESE BICHO. Cuando un enemigo estrena un arma que no has
## visto —robarte cartas, coserte la mano, un ritual— se agita y le sale un
## interrogante al lado. Se pulsa y esto lo explica en dos frases.
##
## Sale UNA VEZ por mecánica y por run: lo que ya sabes deja de dar la lata. Lo
## recuerda `RunState.mecanicas_vistas`, que va en el guardado.

signal cerrado

const TEXTOS := {
	"steal_cards": ["TE ROBA CARTAS",
		"Se lleva cartas del tope de tu mazo de robo y se las guarda.\n\n"
		+ "No las destruye: vuelven a tu descarte en cuanto lo mates o acabe el "
		+ "combate. Matarlo antes es medio motivo para ir a por él."],
	"seal_cards": ["TE COSE LA MANO",
		"Te sella un TIPO de carta: mientras dure, los ataques (o las defensas) "
		+ "no se pueden jugar.\n\nDecae solo al empezar tu turno. No es una "
		+ "condena, es un aprieto de dos o tres turnos."],
	"ritual": ["EL RITUAL",
		"Su especial. Pega fuerte y encima te clava el estado que castiga a TU "
		+ "baraja: al leproso lo pudre, al burgués lo endeuda, al mago lo quema."
		+ "\n\nNo es más daño: es daño en tu punto débil."],
	"ordeal": ["LA ORDALÍA",
		"Al empezar tu turno tendrás que superar una prueba de pulso.\n\n"
		+ "Si fallas, pierdes el turno entero. Es lo único de este juego que no "
		+ "se resuelve con cartas."],
	"cerrojo": ["EL CERROJO",
		"Te limita cuántas cartas puedes jugar por turno.\n\n"
		+ "No te quita vida: te quita opciones, que en un juego de cartas duele "
		+ "más."],
}


func abrir(mecanica: String) -> MecanicaPopup:
	var datos: Array = TEXTOS.get(mecanica, ["MECÁNICA", mecanica])
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Por encima de TODO lo de la pantalla, incluida una carta arrastrada: la mano
	# se reordena al frente sola cada vez que se reparte.
	z_index = 500

	var velo := ColorRect.new()
	velo.color = Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.78)
	# Solo anclas: sumarle un `size` fijo hacía que el rect saliera del triple de
	# grande y dejara de ser predecible en pantalla completa.
	velo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	velo.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(velo)

	var caja := PanelContainer.new()
	caja.add_theme_stylebox_override("panel", SymTheme.panel_style(
		SymTheme.SURFACE, SymTheme.DMG_RED, 2, 12))
	caja.position = Vector2(560.0, 340.0)
	caja.custom_minimum_size = Vector2(800.0, 0.0)
	add_child(caja)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	caja.add_child(col)

	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 26)
	col.add_child(margen)
	var dentro := VBoxContainer.new()
	dentro.add_theme_constant_override("separation", 16)
	margen.add_child(dentro)

	var titulo := SymTheme.title_label(String(datos[0]), 34, SymTheme.DMG_RED)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dentro.add_child(titulo)

	var cuerpo := SymTheme.grimorio_label(String(datos[1]), 24, SymTheme.TEXT_LIGHT)
	cuerpo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cuerpo.custom_minimum_size = Vector2(740.0, 0.0)
	dentro.add_child(cuerpo)

	var b := SymTheme.menu_button("ENTENDIDO", 280.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(_cerrar)
	dentro.add_child(b)
	Sfx.play("ui_click")
	return self


func _cerrar() -> void:
	cerrado.emit()
	queue_free()
