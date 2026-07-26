extends TestCase
## T23-T24: spec-tests del CONTRATO de fases 2-3 (GDD §4.1 y §4.4), sobre dicts
## puros — codifican las reglas anti-degeneración ANTES de que exista el código.
## Cuando fusión/duplicadora se implementen, estas mismas reglas deben cumplirse.


## Regla de fusión del GDD: máx 1 fusión por carta (híbridas no re-fusionan),
## coste = min+1, hereda ambos efectos y el MÁXIMO de contadores.
func _try_fuse(a: Dictionary, b: Dictionary):
	if not a["lineage"].is_empty() or not b["lineage"].is_empty():
		return null  # cap duro: las híbridas no re-fusionan
	return {
		"cost": min(int(a["cost"]), int(b["cost"])) + 1,
		"effects_count": int(a["effects_count"]) + int(b["effects_count"]),
		"times_played": max(int(a["times_played"]), int(b["times_played"])),
		"lineage": [a["id"], b["id"]],
		"id": str(a["id"]) + "+" + str(b["id"]),
	}


func _fresh_card(id: String, cost: int, played: int = 0) -> Dictionary:
	return {"id": id, "cost": cost, "effects_count": 1, "times_played": played, "lineage": []}


func test_t23_fusion_chain_does_not_degenerate() -> void:
	# Intento de degeneración: encadenar 10 fusiones sobre el resultado anterior.
	var current := _fresh_card("base", 0)
	var fusions := 0
	for i in 10:
		var fused = _try_fuse(current, _fresh_card("otra%d" % i, 0))
		if fused == null:
			break
		current = fused
		fusions += 1
	assert_eq(fusions, 1, "T23: la cadena muere en la primera fusión (máx 1 por carta)")
	assert_eq(int(current["effects_count"]), 2, "una híbrida junta 2 efectos, jamás 8")
	assert_eq(int(current["cost"]), 1, "coste = min(0,0)+1")
	# Incluso fusionando siempre pares FRESCOS, ninguna carta pasa de 2 efectos
	# ni su coste baja de min+1: el valor por carta está acotado.
	var peor_caso = _try_fuse(_fresh_card("a", 3), _fresh_card("b", 2))
	assert_eq(int(peor_caso["cost"]), 3, "min(3,2)+1")
	assert_true(int(peor_caso["effects_count"]) <= 2, "acotado")


func test_t23b_fusion_inherits_max_counters_never_sum() -> void:
	var fused = _try_fuse(_fresh_card("a", 1, 4), _fresh_card("b", 1, 3))
	assert_eq(int(fused["times_played"]), 4,
		"herencia MAX: fusionar no duplica progreso de metamorfosis")


## Regla de la duplicadora del GDD §4.4: duplica UNA vez, solo contadores de
## combate (no persistentes), nunca reduce, techo = 2×cap.
func _duplicate_counter(value: int, cap: int, is_persistent: bool, already_used: bool) -> int:
	if is_persistent or already_used:
		return value
	return max(value, min(2 * value, 2 * cap))


func test_t24_duplicator_caps_and_fires_once() -> void:
	assert_eq(_duplicate_counter(6, 10, false, false), 12, "bajo el cap: duplica")
	assert_eq(_duplicate_counter(15, 10, false, false), 20, "techo 2×cap")
	assert_eq(_duplicate_counter(50, 10, false, false), 50, "jamás reduce")
	assert_eq(_duplicate_counter(6, 10, true, false), 6, "los persistentes NO se duplican (nada de 2^n entre combates)")
	assert_eq(_duplicate_counter(6, 10, false, true), 6, "solo dispara UNA vez")
