class_name FusionScreen
extends Control
## Pantalla de fusión (GDD §4.1): elige 2 cartas del mazo, la UI muestra POR QUÉ
## una fusión se bloquea (incluido el huésped de un simbionte, §4.2) y una vista
## previa de la híbrida antes de gastar el plasma.

signal fusion_done

const REASON_TEXT := {
	"sin_plasma": "No queda plasma.",
	"misma_instancia": "Elige dos cartas distintas.",
	"hibrida_no_refusiona": "Una híbrida no puede volver a fusionarse (máx 1 fusión por carta).",
	"carta_spec": "Esa carta aún no está implementada.",
	"familias_incompatibles": "Esas familias no son compatibles (whitelist de fusión).",
	"huesped_de_simbionte": "Un simbionte de tu mazo depende de esa carta: no puede consumirse.",
}

var _db: Db
var _run: RunState
var _selected: Array = []          # CardViews seleccionadas (máx 2)
var _grid: GridContainer
var _status: Label
var _preview_box: VBoxContainer
var _fuse_btn: Button
var _plasma_label: Label


func setup(db: Db, run: RunState) -> void:
	_db = db
	_run = run
	_build()
	_refresh()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(SymTheme.backdrop("res://assets/ai/bg_cueva_quitinosa.png", 0.42))
	var main := HBoxContainer.new()
	main.set_anchors_preset(Control.PRESET_FULL_RECT)
	main.add_theme_constant_override("separation", 24)
	add_child(main)
	# Izquierda: el mazo en rejilla.
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	main.add_child(left)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	left.add_child(head)
	head.add_child(SymTheme.title_label("CÁMARA DE FUSIÓN", 26, SymTheme.FLESH_VIOLET.lightened(0.3)))
	_plasma_label = SymTheme.title_label("", 20, SymTheme.ENERGY_YELLOW)
	head.add_child(_plasma_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)
	# Derecha: estado + preview + acciones.
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(320, 0)
	right.add_theme_constant_override("separation", 14)
	main.add_child(right)
	_status = SymTheme.body_label("Elige dos cartas del mazo.", 15)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)
	_preview_box = VBoxContainer.new()
	_preview_box.add_theme_constant_override("separation", 8)
	right.add_child(_preview_box)
	_fuse_btn = Button.new()
	_fuse_btn.text = "Fusionar"
	_fuse_btn.disabled = true
	_fuse_btn.pressed.connect(_on_fuse)
	right.add_child(_fuse_btn)
	var back := Button.new()
	back.text = "Volver"
	back.pressed.connect(func(): fusion_done.emit())
	right.add_child(back)


func _refresh() -> void:
	_selected = []
	_plasma_label.text = "Plasma: %d" % _run.plasma
	for c in _grid.get_children():
		c.queue_free()
	for ci in _run.deck:
		var cv := CardView.new().setup(_db, ci)
		cv.card_clicked.connect(_on_card_clicked)
		_grid.add_child(cv)
	_update_preview()


func _on_card_clicked(cv: CardView) -> void:
	if cv in _selected:
		cv.set_selected(false)
		_selected.erase(cv)
	else:
		if _selected.size() == 2:
			_selected[0].set_selected(false)
			_selected.pop_front()
		cv.set_selected(true)
		_selected.append(cv)
	_update_preview()


func _update_preview() -> void:
	for c in _preview_box.get_children():
		c.queue_free()
	_fuse_btn.disabled = true
	if _selected.size() < 2:
		_status.text = "Elige dos cartas del mazo." if _run.plasma > 0 else REASON_TEXT["sin_plasma"]
		return
	var a: CardInstance = _selected[0].card
	var b: CardInstance = _selected[1].card
	var chk := Fusion.can_fuse(a, b, _run.deck, _run.plasma, _db)
	if not chk["ok"]:
		_status.text = REASON_TEXT.get(chk["reason"], chk["reason"])
		return
	_status.text = "La fusión es viable. Vista previa:"
	# Vista previa: híbrida construida en seco, sin tocar el mazo ni el plasma.
	var preview := Fusion.fuse(a, b, _db, 0)
	_preview_box.add_child(CardView.new().setup(_db, preview))
	_fuse_btn.disabled = false


func _on_fuse() -> void:
	if _selected.size() < 2:
		return
	var r := _run.fuse_cards(_selected[0].card.uid, _selected[1].card.uid)
	if r["ok"]:
		_refresh()
	else:
		_status.text = REASON_TEXT.get(r["reason"], r["reason"])
