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
	var engine := run.make_combat()
	var combat := CombatScreen.new()
	combat.setup(db, engine, "res://assets/ai/bg_cienaga.png")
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

	# Y ahora el camino contrario: que el bicho te pegue A TI. Es el que rompió al
	# cambiar la vida del jugador de barra a brazo (ArmHealth ya no es un
	# ActorView), así que se comprueba SIEMPRE: el director tiene que poder pedirle
	# hit_point/react_hit/kind al jugador sin saber de qué clase es.
	var hp_before: int = engine.player.hp
	combat._on_end_turn()
	for i in 40:
		for j in 2:
			await process_frame
		root.get_texture().get_image().save_png("%s/enemy_turn_%02d.png" % [OUT, i])
	print("jugador tras el turno enemigo: hp %d (antes %d)" % [engine.player.hp, hp_before])
	print("time_scale final: ", Engine.time_scale)
	quit(0)
