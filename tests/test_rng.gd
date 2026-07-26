extends TestCase
## T7-T8: independencia de streams y roundtrip de estado.


func test_rng_streams_independent() -> void:
	# T7: consumir el stream combat no altera la secuencia de rewards.
	var a := RngService.create(42)
	var b := RngService.create(42)
	for i in 100:
		a.randi_range("combat", 0, 1000)
	var seq_a: Array = []
	var seq_b: Array = []
	for i in 10:
		seq_a.append(a.randi_range("rewards", 0, 1000))
		seq_b.append(b.randi_range("rewards", 0, 1000))
	assert_eq(seq_a, seq_b, "rewards debe ser inmune al consumo de combat")


func test_rng_same_seed_same_sequence() -> void:
	var a := RngService.create(7)
	var b := RngService.create(7)
	var c := RngService.create(8)
	var seq_a: Array = []
	var seq_b: Array = []
	var seq_c: Array = []
	for i in 20:
		seq_a.append(a.randi_range("combat", 0, 9999))
		seq_b.append(b.randi_range("combat", 0, 9999))
		seq_c.append(c.randi_range("combat", 0, 9999))
	assert_eq(seq_a, seq_b, "misma semilla, misma secuencia")
	assert_ne(seq_c, seq_a, "semilla distinta, secuencia distinta")


func test_rng_state_roundtrip() -> void:
	# T8: to_dict/from_dict reproduce exactamente la secuencia siguiente,
	# incluso pasando por JSON (strings de 64 bits, no floats).
	var a := RngService.create(123)
	for i in 33:
		a.randi_range("combat", 0, 100)
		a.randi_range("rewards", 0, 100)
	var json := JSON.stringify(a.to_dict())
	var b := RngService.from_dict(JSON.parse_string(json))
	for stream in RngService.STREAMS:
		var seq_a: Array = []
		var seq_b: Array = []
		for i in 10:
			seq_a.append(a.randi_range(stream, 0, 100000))
			seq_b.append(b.randi_range(stream, 0, 100000))
		assert_eq(seq_b, seq_a, "roundtrip del stream " + stream)


func test_rng_shuffle_deterministic() -> void:
	var a := RngService.create(99)
	var b := RngService.create(99)
	var arr_a := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
	var arr_b := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
	a.shuffle("combat", arr_a)
	b.shuffle("combat", arr_b)
	assert_eq(arr_a, arr_b, "shuffle determinista con misma semilla")
	assert_ne(arr_a, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "el shuffle debe mover algo (semilla 99)")
