extends SceneTree
## Sintetizador de efectos de sonido. Hornea los .wav de assets/sfx/ a partir de
## primitivas (ruido filtrado, barridos de seno, envolventes) en vez de tirar de
## un pack genérico: un zarpazo sonaba a `glass_003`, un tintineo de cristal.
##
## Se ejecuta una vez y los .wav quedan versionados:
##   godot --headless --path . -s res://scripts/gen_sfx.gd
##
## Todo es determinista salvo el ruido, que va con semilla fija: regenerar dos
## veces produce exactamente los mismos ficheros.

const RATE := 44100.0
const OUT_DIR := "res://assets/sfx"

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_run()


func _run() -> void:
	_rng.seed = 20260727
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	# Impactos: golpe seco de cuerpo + capa húmeda de ruido brillante.
	_save("hit_soft", _hit(0.20, 150.0, 58.0, 2600.0, 0.55))
	_save("hit_hard", _hit(0.34, 110.0, 40.0, 1900.0, 1.0))
	_save("crit", _crit())
	# Defensa: quitina. Ruido de banda media, cortísimo, con cuerpo.
	_save("block", _block())
	# Orgánicos.
	_save("pudredumbre", _bubbles(5, 620.0, 0.42))
	_save("heal", _chord([392.0, 523.25, 659.25], 0.7, 0.06))
	_save("death", _death())
	# Interfaz y cartas.
	_save("card_draw", _whoosh(0.22, 900.0, 3600.0))
	_save("card_play", _card_play())
	_save("card_pick", _click(1200.0, 0.05))
	_save("card_hover", _click(2400.0, 0.03, 0.25))
	_save("reject", _reject())
	_save("energy", _click(880.0, 0.09, 0.7))
	# Recompensa: la nota que tiene que dar gusto.
	_save("symbiosis", _bell(660.0, 1.1))
	_save("milestone", _milestone())
	print("sfx generados en ", OUT_DIR)
	quit(0)


# --- Primitivas ---------------------------------------------------------------

func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


## Envolvente exponencial: ataque instantáneo, caída con curva `power`.
func _decay(t: float, dur: float, power: float = 2.5) -> float:
	var x := clampf(1.0 - t / dur, 0.0, 1.0)
	return pow(x, power)


## Ataque suave para evitar el "click" de arranque en golpes largos.
func _attack(t: float, ms: float) -> float:
	return clampf(t / (ms * 0.001), 0.0, 1.0)


func _noise(dur: float, decay_power: float = 3.0) -> PackedFloat32Array:
	var b := _buf(dur)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = _rng.randf_range(-1.0, 1.0) * _decay(t, dur, decay_power)
	return b


## Barrido de seno de f0 a f1 con fase acumulada (sin saltos de fase).
func _sweep(dur: float, f0: float, f1: float, decay_power: float = 2.5) -> PackedFloat32Array:
	var b := _buf(dur)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var k := t / dur
		var f: float = lerpf(f0, f1, k * k)   # cae rápido al principio: eso es "peso"
		phase += TAU * f / RATE
		b[i] = sin(phase) * _decay(t, dur, decay_power)
	return b


func _tone(dur: float, freq: float, decay_power: float = 2.0,
		harmonics: Array = [1.0, 0.4, 0.16]) -> PackedFloat32Array:
	var b := _buf(dur)
	for i in b.size():
		var t := float(i) / RATE
		var v := 0.0
		for h in harmonics.size():
			v += sin(TAU * freq * float(h + 1) * t) * float(harmonics[h])
		b[i] = v * _decay(t, dur, decay_power) * _attack(t, 3.0)
	return b


## Un polo. Suficiente para dar color sin montar un filtro biquad.
func _lowpass(src: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var out := src.duplicate()
	var dt := 1.0 / RATE
	var rc := 1.0 / (TAU * maxf(cutoff, 1.0))
	var a := dt / (rc + dt)
	var y := 0.0
	for i in out.size():
		y += a * (out[i] - y)
		out[i] = y
	return out


func _highpass(src: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var out := src.duplicate()
	var dt := 1.0 / RATE
	var rc := 1.0 / (TAU * maxf(cutoff, 1.0))
	var a := rc / (rc + dt)
	var y := 0.0
	var prev := 0.0
	for i in out.size():
		var x := out[i]
		y = a * (y + x - prev)
		prev = x
		out[i] = y
	return out


func _mix(layers: Array) -> PackedFloat32Array:
	var n := 0
	for l in layers:
		n = maxi(n, (l[0] as PackedFloat32Array).size())
	var out := PackedFloat32Array()
	out.resize(n)
	for l in layers:
		var src: PackedFloat32Array = l[0]
		var gain: float = l[1]
		for i in src.size():
			out[i] += src[i] * gain
	return out


## Normaliza a -1..1 con un margen, y aplica un fade de salida de 6 ms para que
## ningún sonido corte en seco (eso es lo que hace que un SFX suene barato).
func _normalize(src: PackedFloat32Array, peak: float = 0.92) -> PackedFloat32Array:
	var mx := 0.0
	for v in src:
		mx = maxf(mx, absf(v))
	if mx < 0.0001:
		return src
	var g := peak / mx
	var fade := int(0.006 * RATE)
	var n := src.size()
	for i in n:
		var f := 1.0
		if i > n - fade:
			f = float(n - i) / float(fade)
		src[i] = clampf(src[i] * g * f, -1.0, 1.0)
	return src


# --- Sonidos concretos --------------------------------------------------------

## Impacto: cuerpo (barrido grave) + carne (ruido brillante filtrado).
func _hit(dur: float, f0: float, f1: float, bright: float, weight: float) -> PackedFloat32Array:
	var body := _sweep(dur, f0, f1, 2.2)
	var flesh := _lowpass(_noise(dur * 0.55, 4.0), bright)
	var snap := _highpass(_noise(0.035, 6.0), 3000.0)
	return _normalize(_mix([[body, 0.9 * weight], [flesh, 0.55], [snap, 0.35]]))


## Crítico: el impacto fuerte más una cola metálica que lo hace destacar.
func _crit() -> PackedFloat32Array:
	var base := _hit(0.42, 130.0, 38.0, 2200.0, 1.0)
	var shine := _tone(0.5, 1320.0, 3.0, [1.0, 0.5, 0.3, 0.2])
	return _normalize(_mix([[base, 1.0], [shine, 0.28]]))


## Bloqueo: quitina. Banda media seca, sin cola.
func _block() -> PackedFloat32Array:
	var shell := _highpass(_lowpass(_noise(0.14, 5.0), 1400.0), 300.0)
	var thud := _sweep(0.12, 220.0, 120.0, 3.0)
	return _normalize(_mix([[shell, 1.0], [thud, 0.5]]), 0.8)


## Pudredumbre: burbujas descendentes.
func _bubbles(count: int, top: float, dur: float) -> PackedFloat32Array:
	var out := _buf(dur)
	for k in count:
		var f: float = top * pow(0.78, float(k))
		var start := int((dur * 0.14 * float(k)) * RATE)
		var blip := _sweep(0.09, f, f * 0.55, 3.0)
		for i in blip.size():
			var idx := start + i
			if idx < out.size():
				out[idx] += blip[i] * 0.55
	return _normalize(_lowpass(out, 2200.0), 0.75)


## Acorde ascendente, para curación: notas escalonadas.
func _chord(freqs: Array, dur: float, stagger: float) -> PackedFloat32Array:
	var out := _buf(dur)
	for k in freqs.size():
		var start := int(stagger * float(k) * RATE)
		var note := _tone(dur - stagger * float(k), float(freqs[k]), 2.2, [1.0, 0.3, 0.12])
		for i in note.size():
			var idx := start + i
			if idx < out.size():
				out[idx] += note[i] * 0.5
	return _normalize(out, 0.7)


## Muerte: colapso. Ruido largo que se apaga + caída de tono.
func _death() -> PackedFloat32Array:
	var collapse := _lowpass(_noise(0.9, 2.0), 1500.0)
	var fall := _sweep(0.8, 300.0, 32.0, 1.6)
	var wet := _lowpass(_noise(0.25, 5.0), 700.0)
	return _normalize(_mix([[collapse, 0.7], [fall, 0.9], [wet, 0.5]]))


func _whoosh(dur: float, f0: float, f1: float) -> PackedFloat32Array:
	var n := _noise(dur, 2.0)
	# Barrido de filtro: el corte sube, y eso "mueve" el ruido.
	var out := _buf(dur)
	var y := 0.0
	var dt := 1.0 / RATE
	for i in n.size():
		var k := float(i) / float(maxi(n.size(), 1))
		var fc: float = lerpf(f0, f1, k)
		var rc := 1.0 / (TAU * fc)
		var a := dt / (rc + dt)
		y += a * (n[i] - y)
		out[i] = y
	return _normalize(_highpass(out, 400.0), 0.55)


## Jugar carta: whoosh + golpe seco al posarse.
func _card_play() -> PackedFloat32Array:
	var w := _whoosh(0.26, 700.0, 4200.0)
	var land := _mix([[_sweep(0.1, 260.0, 90.0, 3.0), 0.8],
		[_highpass(_noise(0.05, 6.0), 2000.0), 0.4]])
	var out := _buf(0.36)
	for i in w.size():
		out[i] += w[i] * 0.7
	var off := int(0.18 * RATE)
	for i in land.size():
		var idx := off + i
		if idx < out.size():
			out[idx] += land[i] * 0.9
	return _normalize(out, 0.8)


func _click(freq: float, dur: float, gain: float = 1.0) -> PackedFloat32Array:
	var t := _tone(dur, freq, 4.0, [1.0, 0.25])
	var tick := _highpass(_noise(dur * 0.4, 8.0), 2500.0)
	return _normalize(_mix([[t, 0.8 * gain], [tick, 0.3 * gain]]), 0.55 * gain)


## Rechazo: dos tonos graves descendentes. Sin estridencia, solo "no".
func _reject() -> PackedFloat32Array:
	var a := _tone(0.11, 220.0, 3.0, [1.0, 0.5, 0.3])
	var b := _tone(0.16, 165.0, 3.0, [1.0, 0.5, 0.3])
	var out := _buf(0.3)
	for i in a.size():
		out[i] += a[i] * 0.8
	var off := int(0.1 * RATE)
	for i in b.size():
		var idx := off + i
		if idx < out.size():
			out[idx] += b[i] * 0.8
	return _normalize(out, 0.6)


## Campana: base de la cadena de simbiosis (el pitch lo sube el reproductor).
func _bell(freq: float, dur: float) -> PackedFloat32Array:
	var b := _buf(dur)
	# Parciales inarmónicos: es lo que separa una campana de un pitido.
	var partials := [[1.0, 1.0], [2.76, 0.5], [5.4, 0.28], [8.93, 0.14]]
	for i in b.size():
		var t := float(i) / RATE
		var v := 0.0
		for p in partials:
			var f: float = freq * float(p[0])
			var amp: float = float(p[1])
			v += sin(TAU * f * t) * amp * _decay(t, dur, 1.6 + float(p[0]) * 0.35)
		b[i] = v * _attack(t, 2.0)
	return _normalize(b, 0.75)


## Hito: arpegio ascendente con brillo. Es LA recompensa; tiene que dar gusto.
func _milestone() -> PackedFloat32Array:
	var notes := [523.25, 659.25, 783.99, 1046.5]
	var out := _buf(1.5)
	for k in notes.size():
		var start := int(0.075 * float(k) * RATE)
		var bell := _bell(float(notes[k]), 1.4 - 0.075 * float(k))
		for i in bell.size():
			var idx := start + i
			if idx < out.size():
				out[idx] += bell[i] * (0.42 + 0.12 * float(k))
	var shimmer := _highpass(_noise(0.5, 2.0), 5000.0)
	for i in shimmer.size():
		out[i] += shimmer[i] * 0.12
	return _normalize(out, 0.95)


# --- Escritura ----------------------------------------------------------------

func _save(name: String, samples: PackedFloat32Array) -> void:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(RATE)
	w.stereo = false
	w.data = bytes
	var path := ProjectSettings.globalize_path("%s/%s.wav" % [OUT_DIR, name])
	var err := w.save_to_wav(path)
	if err != OK:
		push_error("no se pudo escribir %s (err %d)" % [path, err])
		return
	print("  %-12s %5.2f s" % [name, float(samples.size()) / RATE])
