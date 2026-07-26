extends SceneTree
## Runner headless propio (sin gdUnit4, D11). Descubre tests/test_*.gd, ejecuta todo
## método test_* y termina con exit code 0 (verde) o 1 (algún fallo).
## Uso: godot --headless --path . -s res://tests/run_tests.gd


func _init() -> void:
	var dir := DirAccess.open("res://tests")
	if dir == null:
		push_error("no se pudo abrir res://tests")
		quit(1)
		return
	var files := dir.get_files()
	files.sort()
	var total_tests := 0
	var total_asserts := 0
	var all_failures: Array = []
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")):
			continue
		if f == "test_helper.gd":
			continue
		var script = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			# Un test que no parsea es un fallo, no un cuelgue: el runner debe terminar.
			all_failures.append(f + ": el script no parsea o no es instanciable")
			continue
		var case = script.new()
		if not (case is TestCase):
			continue
		var r: Dictionary = case.run_all()
		total_tests += r["tests"]
		total_asserts += r["asserts_passed"]
		for name in r["failed_tests"]:
			print("FAIL  %s :: %s" % [f, name])
		var ok: int = r["tests"] - r["failed_tests"].size()
		print("%s: %d/%d tests OK" % [f, ok, r["tests"]])
		all_failures.append_array(r["failures"])
	print("")
	if all_failures.is_empty():
		print("VERDE: %d tests, %d asserts." % [total_tests, total_asserts])
		quit(0)
	else:
		for msg in all_failures:
			print("  " + msg)
		print("ROJO: %d fallos en %d tests." % [all_failures.size(), total_tests])
		quit(1)
