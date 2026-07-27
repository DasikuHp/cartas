extends SceneTree
## Harness de PUNTAS: monta el HandCursor de un personaje con el objetivo fijado
## (override_target, como ui_shots) y captura cada pose con una cruz roja en el
## punto exacto del "ratón". Si la punta está bien medida, la yema cae sobre la
## cruz en todas las capturas; si se despega, el número de POSES está mal.
## Correr SIN --headless. Uso:
##   godot --path . -s res://scripts/hand_poses_shots.gd [-- personaje]


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var character := "burgues"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		character = args[0]
	root.theme = SymTheme.build()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots/hands"))
	# Fondo gris cálido, NO negro: la tinta de la mano es negra y sobre negro no
	# se vería dónde acaba el recorte.
	var bg := ColorRect.new()
	bg.color = Color("3a352c")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var target := Vector2(960.0, 380.0)
	var hand := HandCursor.new().setup(character)
	hand.override_target = target
	root.add_child(hand)
	# La cruz del "ratón", por encima de la mano (su z es 250).
	for dim in [Vector2(2.0, 30.0), Vector2(30.0, 2.0)]:
		var line := ColorRect.new()
		line.color = SymTheme.DMG_RED
		line.size = dim
		line.position = target - dim * 0.5
		line.z_index = 300
		root.add_child(line)
	for pose in HandCursor.POSES[character]:
		hand.set_pose(pose)
		for i in 14:
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png("res://docs/shots/hands/%s_%s.png" % [character, pose])
		print("shot: %s_%s" % [character, pose])
	quit(0)
