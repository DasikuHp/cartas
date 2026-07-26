class_name SaveIo
extends RefCounted
## Persistencia de la run: dict ↔ JSON ↔ disco. Ruta inyectable (tests usan
## user:// del entorno headless).


static func run_to_json(run: RunState) -> String:
	return JSON.stringify(run.to_dict(), "\t")


static func save_run(run: RunState, path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	assert(f != null, "no se pudo escribir " + path)
	f.store_string(run_to_json(run))


static func load_run(path: String, db: Db) -> RunState:
	var f := FileAccess.open(path, FileAccess.READ)
	assert(f != null, "no se pudo leer " + path)
	var parsed = JSON.parse_string(f.get_as_text())
	assert(parsed is Dictionary, "save corrupto en " + path)
	return RunState.from_dict(parsed, db)
