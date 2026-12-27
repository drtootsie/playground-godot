extends Node

const SAMPLE_RATE := 22050
const POOL_SIZE := 10

var _players: Array[AudioStreamPlayer] = []
var _next_idx: int = 0
var _sounds: Dictionary = {}
var muted: bool = false


func _ready() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)

	_sounds["hover"] = _make_tone(520.0, 660.0, 0.06, 0.18, "sine")
	_sounds["select"] = _make_tone(440.0, 880.0, 0.11, 0.28, "sine")
	_sounds["slice"] = _make_noise_sweep(900.0, 260.0, 0.11, 0.32)
	_sounds["boop"] = _make_tone(290.0, 560.0, 0.12, 0.30, "sine")
	_sounds["star"] = _make_tone(660.0, 1180.0, 0.14, 0.26, "triangle")
	_sounds["bomb"] = _make_noise_sweep(190.0, 55.0, 0.32, 0.42)
	_sounds["miss"] = _make_tone(240.0, 130.0, 0.20, 0.28, "saw")
	_sounds["fanfare"] = _make_chord([523.25, 659.25, 783.99, 1046.5], 0.42, 0.26)
	_sounds["jump"] = _make_tone(260.0, 680.0, 0.14, 0.28, "sine")
	_sounds["splash"] = _make_noise_sweep(1200.0, 420.0, 0.12, 0.26)
	_sounds["siren"] = _make_tone(640.0, 920.0, 0.18, 0.22, "triangle")
	_sounds["lava"] = _make_noise_sweep(140.0, 70.0, 0.26, 0.30)


func play_sfx(name: String, pitch_scale: float = 1.0) -> void:
	if muted or not _sounds.has(name):
		return
	var p := _players[_next_idx]
	_next_idx = (_next_idx + 1) % POOL_SIZE
	p.stream = _sounds[name]
	p.pitch_scale = pitch_scale
	p.play()


func play_combo(combo: int) -> void:
	var scale := clampf(1.0 + float(combo - 1) * 0.09, 1.0, 1.9)
	play_sfx("star", scale)


func _make_tone(f0: float, f1: float, duration: float, volume: float, wave: String) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := sin(t * PI)
		var sample := 0.0
		match wave:
			"triangle":
				sample = 2.0 * absf(2.0 * (phase / TAU - floorf(phase / TAU + 0.5))) - 1.0
			"saw":
				sample = 2.0 * (phase / TAU - floorf(phase / TAU + 0.5))
			_:
				sample = sin(phase)
		var pcm := clampi(int(sample * env * volume * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, pcm)
	return _wrap_wav(data)


func _make_noise_sweep(f0: float, f1: float, duration: float, volume: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := (1.0 - t) * (1.0 - t)
		var noise := randf_range(-0.6, 0.6)
		var sample := 0.65 * sin(phase) + 0.35 * noise
		var pcm := clampi(int(sample * env * volume * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, pcm)
	return _wrap_wav(data)


func _make_chord(freqs: Array, duration: float, volume: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var inv_n := 1.0 / float(maxi(1, freqs.size()))
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var env := minf(1.0, t * 12.0) * (1.0 - t * 0.65)
		var sample := 0.0
		for f in freqs:
			sample += sin(TAU * float(f) * (float(i) / float(SAMPLE_RATE)))
		sample *= inv_n
		var pcm := clampi(int(sample * env * volume * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, pcm)
	return _wrap_wav(data)


func _wrap_wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav
