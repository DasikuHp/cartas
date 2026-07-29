class_name TestCase
extends RefCounted
## Base de todos los test_*.gd: asserts acumulativos (GDScript no tiene excepciones)
## y descubrimiento por reflexión de métodos test_*.

var _failures: Array = []
var _passed: int = 0
var _current: String = ""


func assert_true(cond: bool, msg: String = "") -> void:
	if cond:
		_passed += 1
	else:
		_failures.append("%s: assert_true falló. %s" % [_current, msg])


func assert_eq(got, expected, msg: String = "") -> void:
	if got == expected:
		_passed += 1
	else:
		_failures.append("%s: esperado %s, obtenido %s. %s" % [_current, str(expected), str(got), msg])


func assert_ne(got, not_expected, msg: String = "") -> void:
	if got != not_expected:
		_passed += 1
	else:
		_failures.append("%s: no debía ser %s. %s" % [_current, str(not_expected), msg])


func fail_test(msg: String) -> void:
	_failures.append("%s: %s" % [_current, msg])


func run_all() -> Dictionary:
	var test_names: Array = []
	for m in get_method_list():
		if m["name"].begins_with("test_") and not test_names.has(m["name"]):
			test_names.append(m["name"])
	test_names.sort()
	var failed_tests: Array = []
	for name in test_names:
		_current = name
		var before := _failures.size()
		var asserts_antes := _passed
		call(name)
		if _failures.size() > before:
			failed_tests.append(name)
		# UN TEST QUE NO COMPRUEBA NADA ES UN TEST ROTO. Un error de ejecución en
		# GDScript (llamar a un método que ya no existe, leer una clave que se
		# renombró) NO lanza excepción: corta la función ahí mismo y el runner lo
		# contaba como verde. Así se estaban perdiendo dos tests enteros sin que
		# nadie se enterase. Si un test no ha ejecutado ni un assert, es que se ha
		# muerto por el camino.
		elif _passed == asserts_antes:
			_failures.append("%s: NO EJECUTÓ NINGÚN ASSERT — abortado a media función" % name)
			failed_tests.append(name)
	return {
		"tests": test_names.size(),
		"failed_tests": failed_tests,
		"asserts_passed": _passed,
		"failures": _failures,
	}
