class_name SymTheme
extends RefCounted
## Paleta y fábrica de tema (docs/ART_DIRECTION.md): la coherencia se compra con
## paleta, outline y tipografía. El texto SIEMPRE lo renderiza la UI: título
## Cinzel, cuerpo Alegreya (D10). Todo sprite ajeno se integra con tinte de la
## paleta y outline oscuro.

## Paleta de hueso, ceniza y ámbar de vela. Se abandonó el violeta/verde
## bioluminiscente: el arte de la mano y de los enemigos es tinta y aguada sobre
## hueso, y la UI tenía que ir al mismo sitio o nada casaba. Los NOMBRES se
## conservan para no tocar los veinte sitios que los usan; cambian los valores.
const BG_DEEP := Color("12100e")        # negro de tinta, cálido
const SURFACE := Color("1f1b16")        # panel
const OUTLINE := Color("0a0806")
const FLESH_VIOLET := Color("6b3d42")   # sangre seca (salpicaduras, bordes)
const BILE_GREEN := Color("5f7a63")     # verdín
const CHITIN_AMBER := Color("9a7b45")   # quitina
const DMG_RED := Color("c04a38")        # herida
const BLOCK_BLUE := Color("7d93a3")     # acero frío
const PUDRE_GREEN := Color("8aa856")    # infección
const ENERGY_YELLOW := Color("d9a24a")  # llama de vela
const TEXT_LIGHT := Color("d9cfbc")     # hueso

## La rareza deja de ser un borde de color chillón: starter y común comparten
## hueso apagado (antes eran EL MISMO color, así que no se distinguían de nada),
## y solo rara y legendaria se permiten un acento.
const RARITY_COLOR := {
	"starter": Color("6e675c"),
	"common": Color("948b7a"),
	"rare": Color("7d93a3"),
	"legendary": Color("d9a24a"),
	"hybrid": Color("6b3d42"),
}

## Las cuatro de la carne (mazo 1) y las cuatro del oro (mazo 2, COIN-FLIP):
## lacre para el daño, oro viejo para el patrimonio, verde billete para el
## interés y acero con humo para la influencia.
const FAMILY_COLOR := {
	"fauces": Color("c04a38"),
	"caparazon": Color("9a7b45"),
	"glandulas": Color("8aa856"),
	"membranas": Color("6f8a8a"),
	"ninguna": Color("948b7a"),
	"contrato": Color("9c2f2f"),
	"patrimonio": Color("b08d3e"),
	"interes": Color("7a8a4f"),
	"influencia": Color("6f7f8f"),
	# Y las cuatro elementales del mago (mazo 3).
	"fuego": Color("e2762c"),
	"escarcha": Color("7fb8d9"),
	"hierba": Color("6fae4a"),
	"arcano": Color("8f6fd9"),
}

const FAMILY_ICON := {
	"fauces": "res://assets/game-icons/skoll/fangs.svg",
	"caparazon": "res://assets/game-icons/lorc/turtle-shell.svg",
	"glandulas": "res://assets/game-icons/lorc/acid-blob.svg",
	"membranas": "res://assets/game-icons/lorc/bat-wing.svg",
	"ninguna": "res://assets/game-icons/lorc/dna1.svg",
	"contrato": "res://assets/game-icons/lorc/crossed-swords.svg",
	"patrimonio": "res://assets/game-icons/lorc/checked-shield.svg",
	"interes": "res://assets/game-icons/lorc/hourglass.svg",
	"influencia": "res://assets/game-icons/faithtoken/card-draw.svg",
	"fuego": "res://assets/game-icons/lorc/crossed-swords.svg",
	"escarcha": "res://assets/game-icons/lorc/checked-shield.svg",
	"hierba": "res://assets/game-icons/lorc/dripping-goo.svg",
	"arcano": "res://assets/game-icons/lorc/lightning-arc.svg",
}

const INTENT_ICON := {
	"sword": "res://assets/game-icons/lorc/crossed-swords.svg",
	"sword_big": "res://assets/game-icons/lorc/crossed-swords.svg",
	"shield": "res://assets/game-icons/lorc/checked-shield.svg",
	"poison": "res://assets/game-icons/lorc/poison-gas.svg",
	"buff": "res://assets/game-icons/lorc/lightning-arc.svg",
	"heal": "res://assets/game-icons/zeromancer/heart-plus.svg",
	# Las tres armas nuevas del bestiario (28 jul). No hay glifo propio de robo,
	# candado ni ritual en el pack descargado, así que se reutilizan los que
	# mejor cuentan la idea y se distinguen por TINTE (ver assets/PENDING.md):
	# la carta para el robo, el caparazón para el sello, la colmena para el ritual.
	"steal": "res://assets/game-icons/faithtoken/card-draw.svg",
	"lock": "res://assets/game-icons/lorc/turtle-shell.svg",
	"ritual": "res://assets/game-icons/sbed/hive.svg",
	# La ordalía es una prueba CONTRARRELOJ: el reloj de arena lo dice solo.
	"ordeal": "res://assets/game-icons/lorc/hourglass.svg",
}

## Estados activos (powers.gd). Antes se pintaban como texto crudo con el id
## interno; ahora cada uno tiene icono, color y nombre legible.
const POWER_ICON := {
	"strength": "res://assets/game-icons/lorc/lightning-arc.svg",
	"pudredumbre": "res://assets/game-icons/lorc/poison-gas.svg",
	"thorns": "res://assets/game-icons/lorc/spiked-shell.svg",
	"regen": "res://assets/game-icons/sbed/regeneration.svg",
	# La escalera del oro. El reloj es el interés que corre; la carta que arde es
	# el mazo que pierdes. La mora reutiliza el reloj con el rojo de herida: es
	# la MISMA cuenta, pero ya no se puede parar.
	"deuda": "res://assets/game-icons/lorc/hourglass.svg",
	"mora": "res://assets/game-icons/lorc/hourglass.svg",
	"embargo": "res://assets/game-icons/delapouite/card-burn.svg",
	# La HIPOTECA es la misma cuenta del reloj, pero colgada del otro: mismo glifo
	# que la deuda y color de herida, porque a él sí le mata.
	"hipoteca": "res://assets/game-icons/lorc/hourglass.svg",
	# Los elementales del mago. La quemadura comparte glifo con el embargo pero
	# no contexto (una vive en el enemigo, el otro en ti) ni color.
	"quemadura": "res://assets/game-icons/delapouite/card-burn.svg",
	"enredo": "res://assets/game-icons/lorc/dripping-goo.svg",
	# Los candados del bestiario y la ordalía. Reutilizan glifos (no hay candado
	# propio en el pack) pero cada uno con su color: ver assets/PENDING.md.
	"sello_ataque": "res://assets/game-icons/skoll/fangs.svg",
	"sello_guardia": "res://assets/game-icons/lorc/turtle-shell.svg",
	"cerrojo": "res://assets/game-icons/lorc/spiked-shell.svg",
	"ordalia": "res://assets/game-icons/lorc/hourglass.svg",
}

const POWER_COLOR := {
	"strength": Color("e2c84c"),
	"pudredumbre": Color("7ee24c"),
	"thorns": Color("8f7a4b"),
	"regen": Color("4c9be2"),
	"deuda": Color("d9a24a"),
	"mora": Color("c04a38"),
	"embargo": Color("9a7b45"),
	"hipoteca": Color("b5432f"),
	"quemadura": Color("e2762c"),
	"enredo": Color("6fae4a"),
	"sello_ataque": Color("9c5a60"),
	"sello_guardia": Color("6f7f8f"),
	"cerrojo": Color("b0a892"),
	"ordalia": Color("c04a38"),
}

## Los nombres jugables viven en `Powers.LABEL` (núcleo): el núcleo también genera
## texto de reglas al nacer una carta amalgamada, así que no puede haber dos listas.

## SELLOS (seals.gd). Cada uno tiene sigilo y color propios: un sello no es un
## número, así que tampoco puede ser un icono genérico con otro tinte. Se marcan
## a fuego en el canto de la carta y se leen antes que el nombre.
const SEAL_ICON := {
	"sanguijuela": "res://assets/game-icons/lorc/mite.svg",
	"enjambre": "res://assets/game-icons/sbed/hive.svg",
	"ceniza": "res://assets/game-icons/delapouite/card-burn.svg",
	"coro": "res://assets/game-icons/faithtoken/card-draw.svg",
	"mortaja": "res://assets/game-icons/lorc/checked-shield.svg",
	"hambre": "res://assets/game-icons/skoll/fangs.svg",
	"grieta": "res://assets/game-icons/lorc/dripping-goo.svg",
}

const SEAL_COLOR := {
	"sanguijuela": DMG_RED,
	"enjambre": CHITIN_AMBER,
	"ceniza": Color("9a9285"),
	"coro": ENERGY_YELLOW,
	"mortaja": BLOCK_BLUE,
	"hambre": Color("9c5a60"),
	"grieta": PUDRE_GREEN,
}

# Las fuentes se cargaban con load() en CADA creación de Label. Se cachean.
static var _font_title: Font = null
static var _font_body: Font = null
static var _font_flavour: Font = null
static var _font_grimorio: Font = null
static var _font_grimorio_body: Font = null


## Títulos, nombres y números: Kreon — la fuente de Slay the Spire (slab serif,
## OFL). La Grenze Gotisch anterior no se leía: gótica de capitales ilegibles en
## los títulos ("ELIGE TU MANO" parecía otro idioma). Check-first: si el TTF de
## Kreon aún no está descargado, se cae a Grenze en vez de romper.
const KREON := "res://assets/fonts/kreon/Kreon.ttf"

static func font_title() -> Font:
	if _font_title == null:
		if ResourceLoader.exists(KREON):
			_font_title = load(KREON)
		else:
			_font_title = load("res://assets/fonts/grenze/GrenzeGotisch.ttf")
	return _font_title


## Texto de reglas: se conserva Alegreya. Es la que mejor se lee a cuerpo
## pequeño, y la legibilidad manda sobre el estilo en el texto funcional.
## LAS FUENTES DEL GRIMORIO — las del TUTORIAL y de todo lo que se lea como un
## documento antiguo. IM Fell English para los títulos (tipo de imprenta del XVII,
## tinta irregular) y Grenze Light para el cuerpo: tenebrosa pero legible en
## párrafo largo, que es justo lo que la Gotisch no aguanta.
const IM_FELL := "res://assets/fonts/imfell/IMFellEnglish-Regular.ttf"
const IM_FELL_SC := "res://assets/fonts/imfell/IMFellEnglishSC.ttf"
const GRENZE_LIGHT := "res://assets/fonts/grenzelight/Grenze-Light.ttf"


## Títulos del tutorial. Versalitas si existen — en caja alta la Regular queda
## plana y las versalitas le dan el aire de portada de libro viejo.
static func font_grimorio() -> Font:
	if _font_grimorio == null:
		if ResourceLoader.exists(IM_FELL_SC):
			_font_grimorio = load(IM_FELL_SC)
		elif ResourceLoader.exists(IM_FELL):
			_font_grimorio = load(IM_FELL)
		else:
			_font_grimorio = font_title()
	return _font_grimorio


## Cuerpo del tutorial.
static func font_grimorio_body() -> Font:
	if _font_grimorio_body == null:
		_font_grimorio_body = load(GRENZE_LIGHT) if ResourceLoader.exists(GRENZE_LIGHT) 			else font_body()
	return _font_grimorio_body


## Etiqueta del grimorio: la del tutorial y la de cualquier texto que deba leerse
## como un documento y no como interfaz.
static func grimorio_label(text: String, size: int = 20,
		color: Color = TEXT_LIGHT, titulo: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font_grimorio() if titulo else font_grimorio_body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	return l


static func font_body() -> Font:
	if _font_body == null:
		_font_body = load("res://assets/fonts/alegreya/Alegreya[wght].ttf")
	return _font_body


## Ambientación y nombres largos: Cormorant Garamond, alto contraste y espigada.
static func font_flavour() -> Font:
	if _font_flavour == null:
		_font_flavour = load("res://assets/fonts/cormorant/CormorantGaramond.ttf")
	return _font_flavour


## Los SVG de game-icons traen un rectángulo NEGRO de fondo: sobre el panel de
## una carta se veían como cuadrados negros. Con blend aditivo el negro deja de
## dibujar y sólo queda el glifo, brillando — que es justo el lenguaje visual
## bioluminiscente que buscamos. Material compartido: uno para todos los iconos.
static var _glow_mat: CanvasItemMaterial = null


static func glow_material() -> CanvasItemMaterial:
	if _glow_mat == null:
		_glow_mat = CanvasItemMaterial.new()
		_glow_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _glow_mat


## Icono listo para pegar: tamaño fijo, tintado y sin el fondo negro del SVG.
static func glow_icon(tex: Texture2D, dim: float, tint: Color) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(dim, dim)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.modulate = tint
	r.material = glow_material()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func power_icon(id: String) -> Texture2D:
	return load(POWER_ICON.get(id, INTENT_ICON["buff"]))


static func power_color(id: String) -> Color:
	return POWER_COLOR.get(id, TEXT_LIGHT)


static func power_label(id: String) -> String:
	return Powers.label_of(id)


static func family_icon(family: String) -> Texture2D:
	return load(FAMILY_ICON.get(family, FAMILY_ICON["ninguna"]))


## Arte propio de los sellos. Se prefiere sobre el SVG prestado en cuanto exista:
## el código no espera al arte y el arte entra sin tocar el código. Mismo trato
## que los recortes `ai/cut/` de los enemigos.
const SEAL_ART := "res://assets/seals/%s.png"


static func seal_icon(id: String) -> Texture2D:
	if seal_is_art(id):
		return load(SEAL_ART % id)
	return load(SEAL_ICON.get(id, FAMILY_ICON["ninguna"]))


## ¿Lo que devuelve `seal_icon` es arte propio? Importa para el blend: los SVG de
## game-icons traen un rectángulo NEGRO de fondo y hay que quemarlo con blend
## aditivo (`glow_icon`), pero un PNG ya recortado con aditivo se lavaría a blanco.
static func seal_is_art(id: String) -> bool:
	return ResourceLoader.exists(SEAL_ART % id)


static func seal_color(id: String) -> Color:
	return SEAL_COLOR.get(id, TEXT_LIGHT)


static func intent_icon(icon: String) -> Texture2D:
	return load(INTENT_ICON.get(icon, INTENT_ICON["sword"]))


## Fondo de escena: arte pintado tintado a paleta + viñeta que oscurece los
## bordes para llevar la mirada al centro. Las pantallas de draft, descanso y
## fusión flotaban sobre un ColorRect plano; con esto comparten atmósfera con
## el combate.
static func backdrop(bg_path: String, tint: float = 0.62) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var img := TextureRect.new()
	if ResourceLoader.exists(bg_path):
		img.texture = load(bg_path)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	img.modulate = Color(tint, tint * 0.94, tint * 1.1)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(img)
	var vig := TextureRect.new()
	vig.texture = vignette_texture()
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vig)
	return root


static func vignette_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.0))
	g.set_color(1, Color(BG_DEEP.r, BG_DEEP.g, BG_DEEP.b, 0.88))
	g.add_point(0.6, Color(0, 0, 0, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.05, 0.5)
	t.width = 512
	t.height = 288
	return t


static func panel_style(bg: Color, border: Color = OUTLINE, border_w: int = 3, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	return sb


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font_body()
	t.default_font_size = 16
	t.set_color("font_color", "Label", TEXT_LIGHT)
	t.set_font("font", "Button", font_title())
	t.set_font_size("font_size", "Button", 18)
	t.set_color("font_color", "Button", TEXT_LIGHT)
	t.set_color("font_hover_color", "Button", ENERGY_YELLOW)
	t.set_stylebox("normal", "Button", panel_style(SURFACE, FLESH_VIOLET, 2, 6))
	t.set_stylebox("hover", "Button", panel_style(SURFACE.lightened(0.08), FLESH_VIOLET, 2, 6))
	t.set_stylebox("pressed", "Button", panel_style(BG_DEEP, FLESH_VIOLET, 2, 6))
	t.set_stylebox("disabled", "Button", panel_style(SURFACE.darkened(0.3), OUTLINE, 2, 6))
	t.set_color("font_disabled_color", "Button", TEXT_LIGHT.darkened(0.5))
	t.set_stylebox("panel", "PanelContainer", panel_style(SURFACE))
	return t


## Botón de MENÚ: caja de tinta translúcida con borde ámbar y rótulo grande.
## Nació en la portada (sobre el cuadro de las peinetas, donde el texto suelto se
## perdía) y lo comparte el menú de pausa: son la misma cosa en dos sitios.
static func menu_button(label: String, width: float = 300.0) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(width, 58.0)
	b.add_theme_font_size_override("font_size", 30)
	b.add_theme_color_override("font_outline_color", OUTLINE)
	b.add_theme_constant_override("outline_size", 6)
	b.add_theme_color_override("font_hover_color", ENERGY_YELLOW)
	b.add_theme_color_override("font_pressed_color", ENERGY_YELLOW.darkened(0.25))
	var ink := BG_DEEP
	ink.a = 0.78
	b.add_theme_stylebox_override("normal", panel_style(ink, CHITIN_AMBER, 2, 10))
	b.add_theme_stylebox_override("hover", panel_style(ink.lightened(0.06), ENERGY_YELLOW, 2, 10))
	b.add_theme_stylebox_override("pressed", panel_style(OUTLINE, CHITIN_AMBER, 2, 10))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


## Etiqueta con la fuente de títulos (Cinzel) ya aplicada.
static func title_label(text: String, size: int = 20, color: Color = TEXT_LIGHT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font_title())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func body_label(text: String, size: int = 15, color: Color = TEXT_LIGHT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font_body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
