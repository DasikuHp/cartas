extends SceneTree
## Playtest scriptado del juice: monta un combate real, juega una carta de
## ataque contra el enemigo y captura frames DURANTE la animación. Sirve para
## comprobar en imagen que la cascada se reproduce (número flotante, destello,
## shake, vuelo de la carta) y no sólo que el layout estático encaja.
## Uso: godot --path . --resolution 1920x1080 -s res://scripts/juice_probe.gd

const OUT := "res://docs/shots/juice"


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.theme = SymTheme.build()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var db := Db.load_all()
	var run := RunState.start_new(db, 20260726)
	run.creature_parts.append(PartInstance.create("part_garra_mantis"))
	run.creature_parts.append(PartInstance.create("part_glandula_acida"))
	var engine := run.make_combat()
	var combat := CombatScreen.new()
	combat.setup(db, engine, "res://assets/ai/bg_cienaga.png", run.creature_parts)
	root.add_child(combat)
	for i in 20:
		await process_frame

	# Busca en la mano una carta que necesite objetivo (un ataque).
	var attack: CardView = null
	for cv in combat._hand.views():
		for eff in cv.card.effective_effects(db):
			if eff.get("target", "") == "enemy":
				attack = cv
				break
		if attack != null:
			break
	if attack == null:
		push_error("no hay carta de ataque en la mano inicial")
		quit(1)
		return
	var enemy = engine.enemies[0]
	print("jugando '%s' contra '%s' (hp %d)" % [
		attack.card.display_name(db), enemy.display_name, enemy.hp])

	combat._play(attack, enemy)
	# Captura a lo largo de toda la cascada: vuelo, impacto, hitstop, número.
	for i in 26:
		for j in 3:
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png("%s/f%02d.png" % [OUT, i])
	print("enemigo tras el golpe: hp %d" % enemy.hp)
	print("time_scale final: ", Engine.time_scale)
	quit(0)
