extends Node
# LANEBREAK — audio: Music / SFX / UI buses, procedural SFX synthesized at runtime,
# plus a few Kenney CC0 sounds (assets/audio, see CREDITS.md) and a generated music loop.

const SR := 22050
var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _idx := 0

func _ready() -> void:
	_streams["shoot"] = _make(0.09, Callable(self, "_v_shoot"))
	_streams["hit"]   = _make(0.06, Callable(self, "_v_hit"))
	_streams["crit"]  = _make(0.10, Callable(self, "_v_crit"))
	_streams["shard"]  = _make(0.18, Callable(self, "_v_shard"))
	_streams["ability"] = _make(0.28, Callable(self, "_v_ability"))
	_streams["ult"]   = _make(0.65, Callable(self, "_v_ult"))
	_streams["tower"] = _make(0.55, Callable(self, "_v_tower"))
	_streams["death"] = _make(0.40, Callable(self, "_v_death"))
	_streams["ui"]    = _make(0.05, Callable(self, "_v_ui"))
	_streams["reload"]= _make(0.12, Callable(self, "_v_reload"))
	_streams["dash"] = _streams["ability"]
	_streams["slide"] = _streams["reload"]
	_streams["zap"] = _streams["crit"]
	_streams["shoot_heavy"] = _streams["shoot"]
	_streams["buy"] = _streams["shard"]
	_streams["upgrade"] = _streams["shard"]
	# CC0 files override the synthesized versions where present
	for n in ["hit","crit","shield","dash","tower","ult","zap","shoot_heavy","buy","upgrade","ui","slide","win","lose"]:
		var path := "res://assets/audio/%s.ogg" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	_setup_buses()
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	if ResourceLoader.exists("res://assets/audio/music_loop.ogg"):
		var st = load("res://assets/audio/music_loop.ogg")
		if st is AudioStreamOggVorbis: st.loop = true
		music.stream = st
	add_child(music)

var music: AudioStreamPlayer

func _setup_buses() -> void:
	for b in [["Music", -13.0], ["SFX", -2.0], ["UI", -4.0]]:
		if AudioServer.get_bus_index(b[0]) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b[0])
			AudioServer.set_bus_send(i, "Master")
			AudioServer.set_bus_volume_db(i, b[1])
	# gentle glue on the SFX bus so dense fights don't clip
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var c := AudioEffectCompressor.new()
		c.threshold = -14.0
		c.ratio = 3.0
		AudioServer.add_bus_effect(sfx, c)
	var lim := AudioEffectHardLimiter.new()
	AudioServer.add_bus_effect(0, lim)

func play_music(on := true) -> void:
	if music.stream == null: return
	if on and not music.playing: music.play()
	elif not on: music.stop()

func set_bus_volume(bus: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0: AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.001)))

func play(name: String, vol_db := -6.0, pitch := 1.0) -> void:
	if not _streams.has(name):
		return
	var p := _pool[_idx]
	_idx = (_idx + 1) % _pool.size()
	p.stream = _streams[name]
	p.volume_db = vol_db
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()

func _make(seconds: float, voice: Callable) -> AudioStreamWAV:
	var n := int(seconds * SR)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / SR
		var s: float = clampf(voice.call(t, seconds), -1.0, 1.0)
		var v := int(s * 32000.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = data
	return w

func _env(t: float, dur: float, a := 0.005, d := 0.5) -> float:
	if t < a:
		return t / a
	return pow(max(0.0, 1.0 - (t - a) / (dur - a)), d)

func _noise() -> float:
	return randf_range(-1.0, 1.0)

func _v_shoot(t: float, dur: float) -> float:
	var tone := sin(TAU * lerpf(260.0, 90.0, t/dur) * t)
	return (tone * 0.5 + _noise() * 0.6) * _env(t, dur, 0.002, 1.4)

func _v_hit(t: float, dur: float) -> float:
	return (_noise() * 0.7 + sin(TAU * 500.0 * t) * 0.3) * _env(t, dur, 0.001, 2.2)

func _v_crit(t: float, dur: float) -> float:
	return (sin(TAU * lerpf(900.0, 1500.0, t/dur) * t) * 0.6 + _noise()*0.4) * _env(t, dur, 0.001, 1.6)

func _v_shard(t: float, dur: float) -> float:
	return sin(TAU * lerpf(540.0, 1080.0, t/dur) * t) * _env(t, dur, 0.01, 1.0)

func _v_ability(t: float, dur: float) -> float:
	var f := lerpf(180.0, 620.0, t/dur)
	return (sin(TAU*f*t)*0.4 + _noise()*0.5) * _env(t, dur, 0.02, 1.1)

func _v_ult(t: float, dur: float) -> float:
	var boom := sin(TAU * lerpf(120.0, 48.0, t/dur) * t)
	return (boom * 0.7 + _noise() * 0.5) * _env(t, dur, 0.005, 0.7)

func _v_tower(t: float, dur: float) -> float:
	return (_noise() * 0.8 + sin(TAU*70.0*t)*0.4) * _env(t, dur, 0.003, 0.9)

func _v_death(t: float, dur: float) -> float:
	return sin(TAU * lerpf(300.0, 70.0, t/dur) * t) * _env(t, dur, 0.01, 0.8)

func _v_ui(t: float, dur: float) -> float:
	return sin(TAU * 760.0 * t) * _env(t, dur, 0.002, 1.5)

func _v_reload(t: float, dur: float) -> float:
	return (_noise()*0.6) * _env(t, dur, 0.001, 3.0) * (1.0 if fmod(t, 0.05) < 0.02 else 0.3)
