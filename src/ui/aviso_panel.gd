class_name AvisoPanel
extends Control
## EL AVISO — lo que te van a hacer este turno, escrito para que APETEZCA leerlo.
##
## Antes era un párrafo corrido ("Larva ácida — ATACARÁ: 5 de daño") con todo del
## mismo tamaño: la cifra, que es lo único que decide tu turno, quedaba enterrada
## en la frase. Ahora cada enemigo tiene su TARJETA — franja de color según la
## amenaza, icono del movimiento, nombre, y el NÚMERO en grande separado del
## texto — y abajo del todo el total entrante contra tu bloqueo, que es la cuenta
## que estabas haciendo a mano.
##
## No decide nada: sólo pinta `engine.current_intents()`. La verdad sigue en el motor.

const ROW_GAP := 8
const STRIPE_W := 6.0
const ICON := 46.0

## Color de la amenaza por movimiento. El apply_power se sale de la tabla: usa el
## color del propio estado (`SymTheme.power_color`), que ya existe y es el que el
## jugador ve en su tira de estados — dos colores para lo mismo sería mentir.
const THREAT := {
	"attack": SymTheme.DMG_RED,
	"block": SymTheme.BLOCK_BLUE,
	"heal": SymTheme.BILE_GREEN,
	"steal_cards": SymTheme.CHITIN_AMBER,
	"seal_cards": SymTheme.BLOCK_BLUE,
	"ritual": SymTheme.ENERGY_YELLOW,
	"ordeal": SymTheme.FLESH_VIOLET,
}

var _rows: VBoxContainer
var _total: Label
var _panel: PanelContainer
## Última intención pintada por enemigo, para pulsar SÓLO la que cambia.
var _last: Dictionary = {}


## Colores de los cuatro elementos, para que la grieta se lea de un vistazo.
const ELEMENTO_COLOR := {
	"fuego": Color("e2762c"), "escarcha": Color("6fa8d8"),
	"hierba": Color("7ee24c"), "arcano": Color("b98fe0"),
}

## Si el que juega es el MAGO. Sólo entonces se enseñan las grietas.
var _ve_grietas: bool = false


func setup(width: float, ve_grietas: bool = false) -> AvisoPanel:
	_ve_grietas = ve_grietas
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.BG_DEEP.r, SymTheme.BG_DEEP.g, SymTheme.BG_DEEP.b, 0.86),
		SymTheme.FLESH_VIOLET, 2, 10))
	_panel.custom_minimum_size = Vector2(width, 0.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", ROW_GAP)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(col)

	var head := SymTheme.title_label("SE AVECINA", 24, SymTheme.DMG_RED)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	# Filete bajo el título: separa la cabecera de las tarjetas sin gastar un
	# segundo borde de panel.
	var rule := ColorRect.new()
	rule.color = SymTheme.CHITIN_AMBER
	rule.custom_minimum_size = Vector2(0.0, 2.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule)

	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", ROW_GAP)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_rows)

	_total = SymTheme.title_label("", 20, SymTheme.TEXT_LIGHT)
	_total.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_total)
	return self


## `entries` es tal cual `engine.current_intents()`; `block` es el bloqueo que el
## jugador tiene AHORA, para poder decir si lo que viene lo atraviesa.
func show_intents(entries: Array, block: int) -> void:
	for child in _rows.get_children():
		child.queue_free()
	var incoming := 0
	var seen: Dictionary = {}
	for entry in entries:
		var enemy = entry["enemy"]
		var it: Dictionary = entry["intent"]
		var name_s := String(enemy.display_name)
		seen[name_s] = true
		incoming += _incoming_of(it, enemy)
		var row := _build_row(name_s, it, enemy)
		_rows.add_child(row)
		# Pulsa sólo si ESTE enemigo cambió de plan: si no, el panel entero
		# latiría cada vez que muere un bicho y el aviso se vuelve ruido.
		var key := JSON.stringify(it)
		if _last.get(name_s, "") != key:
			_pulse(row)
		_last[name_s] = key
	for k in _last.keys():
		if not seen.has(k):
			_last.erase(k)
	if incoming <= 0:
		_total.text = ""
	elif incoming > block:
		_total.text = "TE ENTRAN %d" % (incoming - block)
		_total.add_theme_color_override("font_color", SymTheme.DMG_RED)
	else:
		_total.text = "AGUANTAS: %d de %d" % [incoming, block]
		_total.add_theme_color_override("font_color", SymTheme.BLOCK_BLUE)
	_panel.reset_size()
	size = _panel.size


## Daño que ese intent va a intentar meterte. Los estados no cuentan aquí: el
## total es "cuánto me van a quitar de golpe", que es lo que decide si bloqueas.
func _incoming_of(it: Dictionary, enemy) -> int:
	var move := String(it.get("move", ""))
	if move != "attack" and move != "ritual":
		return 0
	var per := int(it.get("amount", 0))
	if move == "attack":
		per += enemy.power_stacks("strength")
	return maxi(per, 0) * maxi(int(it.get("times", 1)), 1)


func _build_row(name_s: String, it: Dictionary, enemy) -> Control:
	var move := String(it.get("move", ""))
	var tint: Color = THREAT.get(move, SymTheme.TEXT_LIGHT)
	if move == "apply_power":
		tint = SymTheme.power_color(String(it.get("power", "")))

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", SymTheme.panel_style(
		Color(SymTheme.SURFACE.r, SymTheme.SURFACE.g, SymTheme.SURFACE.b, 0.7),
		Color(tint.r, tint.g, tint.b, 0.55), 1, 8))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.pivot_offset = Vector2(10.0, 24.0)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)

	# La franja: se lee el peligro antes de leer una sola letra.
	var stripe := ColorRect.new()
	stripe.color = tint
	stripe.custom_minimum_size = Vector2(STRIPE_W, 0.0)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(stripe)

	row.add_child(SymTheme.glow_icon(SymTheme.intent_icon(String(it.get("icon", "sword"))),
		ICON, tint))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var cabecera := HBoxContainer.new()
	cabecera.add_theme_constant_override("separation", 10)
	cabecera.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(cabecera)
	var title := SymTheme.title_label(name_s, 18, SymTheme.CHITIN_AMBER)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cabecera.add_child(title)
	# LA GRIETA, sólo para el mago. Todo bicho teme a un elemento y él es el único
	# que lo ve: esa es su información privilegiada, y sin decirla en pantalla la
	# mecánica entera es invisible.
	if _ve_grietas and String(enemy.get("elemento")) != "":
		var elem := String(enemy.get("elemento"))
		var g := SymTheme.title_label("TEME " + elem.to_upper(), 16,
			ELEMENTO_COLOR.get(elem, SymTheme.TEXT_LIGHT))
		g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cabecera.add_child(g)

	# La frase, partida en tres: verbo · CIFRA grande · cola. La cifra es lo que
	# el jugador busca, así que no comparte tamaño con el resto.
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 7)
	line.alignment = BoxContainer.ALIGNMENT_BEGIN
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(line)
	var parts := _phrase(it, enemy)
	if String(parts["verb"]) != "":
		var v := SymTheme.body_label(String(parts["verb"]), 16)
		v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(v)
	if String(parts["num"]) != "":
		var n := SymTheme.title_label(String(parts["num"]), 30, tint)
		n.add_theme_constant_override("outline_size", 5)
		n.add_theme_color_override("font_outline_color", SymTheme.OUTLINE)
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(n)
	if String(parts["tail"]) != "":
		var t := SymTheme.body_label(String(parts["tail"]), 16)
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(t)
	return card


## Verbo / cifra / cola de cada movimiento. Los cuatro de siempre más los tres
## nuevos (robo, sello y ritual): un movimiento sin frase aquí sale como "trama
## algo", que es honesto y no rompe la pantalla.
func _phrase(it: Dictionary, enemy) -> Dictionary:
	var times := maxi(int(it.get("times", 1)), 1)
	match String(it.get("move", "")):
		"attack":
			var amount: int = int(it.get("amount", 0)) + int(enemy.power_stacks("strength"))
			if times > 1:
				return {"verb": "GOLPEA", "num": "%d×%d" % [amount, times], "tail": "de daño"}
			return {"verb": "ATACA:", "num": str(amount), "tail": "de daño"}
		"block":
			return {"verb": "se cubre con", "num": str(int(it.get("amount", 0))),
				"tail": "de bloqueo"}
		"heal":
			return {"verb": "se cura", "num": str(int(it.get("amount", 0))), "tail": ""}
		"apply_power":
			var sobre := "sobre TI" if it.get("target", "player") == "player" else "sobre sí"
			return {"verb": "lanza", "num": str(int(it.get("stacks", 0))),
				"tail": "de %s %s" % [SymTheme.power_label(String(it.get("power", ""))), sobre]}
		"steal_cards":
			var n := int(it.get("amount", 1))
			return {"verb": "TE ROBA", "num": str(n),
				"tail": "carta de tu mazo" if n == 1 else "cartas de tu mazo"}
		"seal_cards":
			var que := "tus ATAQUES" if String(it.get("card_type", "attack")) == "attack" \
				else "tus HABILIDADES"
			return {"verb": "SELLA %s durante" % que, "num": str(int(it.get("stacks", 1))),
				"tail": "turno" if int(it.get("stacks", 1)) == 1 else "turnos"}
		"ordeal":
			var n := int(it.get("stacks", 1))
			return {"verb": "TE SOMETE A", "num": str(n),
				"tail": "ORDALÍA — fállala y pierdes el turno" if n == 1
					else "ORDALÍAS — fállalas y pierdes el turno"}
		"ritual":
			var amount: int = int(it.get("amount", 0))
			var golpe: String = "%d×%d" % [amount, times] if times > 1 else str(amount)
			return {"verb": "¡%s!" % String(it.get("name", "RITUAL")).to_upper(),
				"num": golpe, "tail": "y algo peor"}
	return {"verb": "trama algo que aún no sabe decir", "num": "", "tail": ""}


## El mismo golpecito que el badge de intención: la tarjeta que cambia se hace
## notar sin animación larga, porque esto se lee entre turno y turno.
func _pulse(node: Control) -> void:
	node.scale = Vector2(1.06, 1.06)
	var tw := TweenKit.scale_tween(node)
	tw.tween_property(node, "scale", Vector2.ONE, 0.22)
