extends Node
# VoiceManager (autoload). Per-line voice clips by language, with volume and mute controls
# for Voice / SFX / Ambient. If a clip file is missing, a soft synthesized chime plays and the
# line is paced by text length, so dialogue and cutscenes never stall.
# To add real voice: put files at res://audio/voice/<hi|en>/<line_id>.ogg (or .mp3 / .wav).
# Nothing else needs to change.

var vol := {"voice": 1.0, "sfx": 0.8, "ambient": 0.5}
var muted := false
var _voice: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _amb: AudioStreamPlayer
var _chime: AudioStreamWAV
var _thunder: AudioStreamWAV
var _pick: AudioStreamWAV

func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_sfx = AudioStreamPlayer.new()
	_amb = AudioStreamPlayer.new()
	for p in [_voice, _sfx, _amb]:
		add_child(p)
	_chime = _tone([523.0, 659.0, 784.0], 0.7, 0.35)
	_pick = _tone([880.0, 1175.0], 0.35, 0.3)
	_thunder = _noise(1.6, 0.9, true)
	var wind := _noise(3.0, 0.25, false)
	wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wind.loop_end = wind.data.size() / 2
	_amb.stream = wind
	apply_volumes()
	_amb.play()

func apply_volumes() -> void:
	var m := 0.0 if muted else 1.0
	_voice.volume_db = linear_to_db(max(0.0001, vol.voice * m))
	_sfx.volume_db = linear_to_db(max(0.0001, vol.sfx * m))
	_amb.volume_db = linear_to_db(max(0.0001, vol.ambient * m * 0.35))

func set_muted(m: bool) -> void:
	muted = m
	apply_volumes()

# Plays the voice clip for a line. Returns the seconds the line should take to say.
func play_line(id: String, lang: String, text_len: int) -> float:
	_voice.stop()
	for ext in ["ogg", "mp3", "wav"]:
		var p := "res://audio/voice/%s/%s.%s" % [lang, id, ext]
		if ResourceLoader.exists(p):
			var s: AudioStream = load(p)
			if s != null:
				_voice.stream = s
				_voice.play()
				return s.get_length()
	# fallback: gentle chime, text-only pacing
	_voice.stream = _chime
	_voice.play()
	return clamp(text_len * 0.045, 1.8, 7.0)

func stop_voice() -> void:
	_voice.stop()

func sfx(name: String) -> void:
	if name == "thunder":
		_sfx.stream = _thunder
	elif name == "pickup":
		_sfx.stream = _pick
	else:
		_sfx.stream = _chime
	_sfx.play()

func _tone(freqs: Array, dur: float, amp: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var d := PackedByteArray()
	d.resize(n * 2)
	for i in n:
		var tt := float(i) / rate
		var ev: float = exp(-tt * 5.0) * min(1.0, tt * 80.0)
		var v := 0.0
		for k in freqs.size():
			var st: float = k * dur / freqs.size() * 0.5
			if tt >= st:
				v += sin(TAU * freqs[k] * (tt - st))
		v = v / freqs.size() * ev * amp
		d.encode_s16(i * 2, int(clamp(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = d
	return w

func _noise(dur: float, amp: float, decay: bool) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var d := PackedByteArray()
	d.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lp := 0.0
	for i in n:
		lp = lp * 0.96 + rng.randf_range(-1.0, 1.0) * 0.04
		var ev: float = exp(-float(i) / rate * 2.2) if decay else (0.6 + 0.4 * sin(float(i) / rate * 1.7))
		d.encode_s16(i * 2, int(clamp(lp * 8.0 * ev * amp, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = d
	return w
