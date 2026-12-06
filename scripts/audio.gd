extends Node
# LANEBREAK — audio: Master / Music / SFX / UI buses, procedural SFX synthesized at runtime,
# a few Kenney CC0 sounds (assets/audio, see CREDITS.md) and two generated music stems.
# Round 3 (AUDIO 1, SIDE A 2):
#  - 3D pool: play_at(name, pos) on 24 AudioStreamPlayer3D (inverse distance, unit 6 m, max 45 m), steals the oldest
#    voice, at most 4 voices per sound name. Player sounds stay 2D (SFX bus, pausable). UI pool: 8 voices on the UI
#    bus that keep playing while the tree is paused (shop / pause menu).
#  - Player movement / damage events are OBSERVED here (step, jump, double jump, land, hurt, respawn, kill), so the
#    gameplay scripts need no extra calls. Enemy hero steps play positionally within 20 m.
#  - Own gun synth at 44.1 kHz (click + 110 Hz thump + noise tail), separate grunt / tower / item-active voices; every
#    synthesized voice is normalised to peak 0.9 instead of being clamped.
#  - Music: calm stem + fight stem of equal length, started together and crossfaded in 1.5 s when the player is in
#    combat or 2+ enemy heroes are within 25 m; back after 6 s calm. Music + UI keep playing while paused.
#  - Settings: Master / Music / SFX / UI volumes saved to user://settings.cfg; build_volume_rows(parent) makes sliders.

const SR := 22050
const SR_GUN := 44100
const SETTINGS := "user://settings.cfg"
# Round 6 (SOUND 5 AUDIO 3 item 1): round 4's capture read -27.3 LUFS / peak -12.1 dBFS, so SFX +8, UI +4 and
# Music +3 dB against the old numbers (start point of the package; the master limiter keeps peaks under 0 dBFS).
# Round 7 (SOUND 6 AUDIO 4 item 1): the v1.6 capture read -20.8 LUFS integrated, LRA 5.2 LU, peak -4.3 dBFS, 0 clipped,
# so SFX moves by (-18 - -20.8) = +2.8 dB -> +8.8, and because LRA < 6 LU the SFX compressor goes to 2:1 at -12 dB.
# Round 8 (SOUND 7 AUDIO 5 item 1): the v1.7 capture read -14.9 LUFS, LRA 6.2 LU, true peak -0.6 dBFS, so SFX moves by
# (-18 - -14.9) = -3.1 dB -> +5.7 and Master by the peak excess over -1 dBTP (0.4 dB); LRA >= 6, so the compressor stays.
const BUS_DEFAULT := {"Master": -0.4, "Music": -11.0, "SFX": 5.7, "UI": 0.0}   # round 9 AUDIO 6 item 5: Music -10 -> -11 dB (music 6.8 LU under the mix, target 8-12)
const SFX_COMP_RATIO := 2.0
const SFX_COMP_THRESHOLD := -12.0
const EDGE_FADE := 9.0        # round 7 AUDIO 4 item 3: linear fade over the last 9 m before the 45 m 3D cut
const LOWHP_CUT := 900.0      # round 7 AUDIO 4 item 2b: Music bus low-pass while the player's hp < 30 %
const LOWHP_RAMP := 0.4
const END_FADE := 2.0         # round 7 AUDIO 4 item 2c: play_music(false) fades both stems over 2 s
const POOL3D := 24
const MAX_PER_NAME := 4
const UNIT_SIZE := 6.0
const MAX_DIST := 45.0
const ENEMY_STEP_RANGE := 20.0

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []        # player's own 2D sounds (SFX bus, pausable)
var _idx := 0
var _audiolog := false   # -- --audiolog: print every sound that plays (QA counts events per name)
var _ui_pool: Array[AudioStreamPlayer] = []     # menus / HUD (UI bus, keeps playing while paused)
var _ui_idx := 0
var _pool3d: Array[AudioStreamPlayer3D] = []    # world sounds (SFX bus, pausable)
var _p3_t: Array[float] = []                    # start time of each 3D voice (for stealing the oldest)
var _steps: Array = []                          # footstep variants
var music: AudioStreamPlayer                    # calm stem (the old name; main.gd uses Audio.music)
var music_fight: AudioStreamPlayer              # fight stem (+ drums / arp), crossfaded
var _fight_mix := 0.0
var _calm_t := 99.0
var _t := 0.0                                   # audio clock (pausable, game-paced)
var _hurt_t := -1.0
var _vol := {}                                  # bus -> linear 0..1 (user setting)

# observed player / bot state
var _obs := {}

func _ready() -> void:
	_audiolog = "--audiolog" in OS.get_cmdline_user_args()
	# round 11 SIDE A 3 item 1 (SOUND 10, AUDIO 8): the synth bake draws its noise from its own seeded generator, so
	# every launch bakes byte-identical voices (Data.fx_rng stays for runtime pitch jitter)
	var bake_rng := RandomNumberGenerator.new()
	bake_rng.seed = 90210
	_bake_rng = bake_rng
	_streams["shoot"] = _make(0.14, Callable(self, "_v_gun_light"), SR_GUN, SHOOT_CAP)
	_streams["shoot_heavy"] = _make(0.18, Callable(self, "_v_gun_heavy"), SR_GUN)
	_streams["music_sting"] = _make(1.5, Callable(self, "_v_sting"), SR_GUN)
	# round 10 SIDE A 3 item 2: own end stingers on the v3c horn, rendered offline by tools/sfx.py (replace the Kenney
	# win / lose jingles; the same voices in GDScript cost ~13 s of startup here)
	for n in ["end_win", "end_lose"]:
		var ep := "res://assets/audio/%s.wav" % n
		var es = load(ep) if ResourceLoader.exists(ep) else null
		if es: _streams[n] = es   # not imported yet (run --import once) -> no stinger rather than a null stream
	_streams["creep_shot"] = _make(0.06, Callable(self, "_v_creep_shot"), SR_GUN)
	_streams["tower_shot"] = _make(0.30, Callable(self, "_v_tower_shot"), SR_GUN)
	_streams["hit"]   = _make(0.06, Callable(self, "_v_hit"))
	_streams["crit"]  = _make(0.10, Callable(self, "_v_crit"))
	_streams["shard"]  = _make(0.18, Callable(self, "_v_shard"))
	_streams["ability"] = _make(0.28, Callable(self, "_v_ability"))
	_streams["ult"]   = _make(0.65, Callable(self, "_v_ult"))
	_streams["tower"] = _make(0.55, Callable(self, "_v_tower"))
	_streams["death"] = _make(0.40, Callable(self, "_v_death"))
	_streams["ui"]    = _make(0.05, Callable(self, "_v_ui"))
	_streams["reload"]= _make(0.12, Callable(self, "_v_reload"))
	_streams["kill"] = _make(0.36, Callable(self, "_v_kill"))
	_streams["hurt"] = _make(0.12, Callable(self, "_v_hurt"))
	_streams["jump"] = _make(0.12, Callable(self, "_v_jump"))
	_streams["land"] = _make(0.16, Callable(self, "_v_land"))
	_streams["respawn"] = _make(0.55, Callable(self, "_v_respawn"))
	_streams["alert"] = _make(0.70, Callable(self, "_v_alert"))
	_streams["item_active"] = _make(0.32, Callable(self, "_v_item_active"))
	# round 5 (spec SIDE A 1c, SOUND 4's AUDIO 2b item 2): one own-synth voice per ability, played by
	# scripts/ability_fx.gd (2D for the player, 3D for bots). Synthesized here at load like the other voices, so no
	# new files need an import step (a fresh clone runs without the editor's import pass).
	for ab in AB_VOICES:
		_streams["ab_" + ab] = _make(AB_VOICES[ab], Callable(self, "_v_ab_" + ab))
	# round 5 (spec SIDE A 2 item 4, AUDIO 2b item 3): objective sounds, own synth
	_streams["obj_charge"] = _make(0.25, Callable(self, "_v_obj_charge"))
	_streams["obj_fall"] = _make(1.2, Callable(self, "_v_obj_fall"))
	_streams["obj_taken"] = _make(0.9, Callable(self, "_v_obj_taken"))
	_streams["obj_lost"] = _make(1.0, Callable(self, "_v_obj_lost"))
	# round 8 (SOUND 7 AUDIO 5 item 2): late-game cues, own synth
	_streams["ks_crack"] = _make(1.2, Callable(self, "_v_ks_crack"), SR, 0.8)   # round 9 AUDIO 6 item 2: 0.8 -> 1.2 s, reads as stone on any speaker
	# round 9 den cues (spec 9 SIDE A 3, own synth): MAIN plays them with play_at(name, pos); den_wake only to 30 m
	_streams["den_wake"] = _make(0.9, Callable(self, "_v_den_wake"), SR, 0.8)
	_streams["den_clear"] = _make(0.4, Callable(self, "_v_den_clear"), SR, 0.8)
	_streams["crate_break"] = _make(0.18, Callable(self, "_v_crate_break"), SR, 0.8)
	_streams["idol_claim"] = _make(0.6, Callable(self, "_v_idol_claim"), SR, 0.8)
	_streams["heal_pickup"] = _make(0.3, Callable(self, "_v_heal_pickup"), SR, 0.8)
	_streams["ward_buzz"] = _make(0.3, Callable(self, "_v_ward_buzz"))
	_bake_rng = null   # end of the seeded bake
	_streams["dash"] = _streams["ability"]
	_streams["slide"] = _streams["reload"]
	_streams["zap"] = _streams["crit"]
	_streams["buy"] = _streams["shard"]
	_streams["upgrade"] = _streams["shard"]
	_streams["click"] = _streams["ui"]
	_streams["shop_open"] = _streams["ui"]
	_streams["shop_close"] = _streams["ui"]
	# CC0 files override the synthesized versions where present (guns stay our own synth, AUDIO 1 item 3)
	for n in ["hit","crit","shield","dash","tower","ult","zap","buy","upgrade","ui","slide","click","shop_open","shop_close"]:   # win / lose: own end stingers (round 10)
		var path := "res://assets/audio/%s.ogg" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	for i in 5:
		var sp := "res://assets/audio/step_%d.ogg" % i
		if ResourceLoader.exists(sp): _steps.append(load(sp))
	if _steps.is_empty(): _steps.append(_streams["land"])
	_streams["step"] = _steps[0]
	_setup_buses()
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	for i in 8:
		var u := AudioStreamPlayer.new()
		u.bus = "UI"
		u.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(u)
		_ui_pool.append(u)
	for i in POOL3D:
		var q := AudioStreamPlayer3D.new()
		q.bus = "SFX"
		q.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		q.unit_size = UNIT_SIZE
		q.max_distance = MAX_DIST
		q.panning_strength = 1.0
		q.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(q)
		_pool3d.append(q)
		_p3_t.append(-1.0)
	_setup_ambience()
	_far = AudioStreamPlayer3D.new()
	_far.bus = "SFX"
	_far.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_far.unit_size = 30.0        # an objective falling is heard across the map (spec: audible at 120 m)
	_far.max_distance = FAR_DIST
	_far.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	_far.panning_strength = 0.5   # round 9 AUDIO 6 item 1: stereo on (project 3d_panning_strength 1.0), far cues stay half-wide
	add_child(_far)
	music = _music_player("res://assets/audio/music_loop.ogg")
	music_fight = _music_player("res://assets/audio/music_fight.ogg")
	music_fight.volume_db = -80.0
	_load_settings()

func _music_player(path: String) -> AudioStreamPlayer:
	var m := AudioStreamPlayer.new()
	m.bus = "Music"
	m.process_mode = Node.PROCESS_MODE_ALWAYS     # music keeps playing under the shop / pause menu
	if ResourceLoader.exists(path):
		var st = load(path)
		if st is AudioStreamOggVorbis: st.loop = true
		m.stream = st
	add_child(m)
	return m

func _setup_buses() -> void:
	for b in [["Music", BUS_DEFAULT.Music], ["SFX", BUS_DEFAULT.SFX], ["UI", BUS_DEFAULT.UI]]:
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
		c.threshold = SFX_COMP_THRESHOLD
		c.ratio = SFX_COMP_RATIO
		AudioServer.add_bus_effect(sfx, c)
	# round 7 AUDIO 4 item 2b: low-pass on the Music bus, off (disabled, cutoff 20 kHz) until the player is low
	var mb := AudioServer.get_bus_index("Music")
	if mb >= 0 and _music_lp_idx() < 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(mb, lp)
		AudioServer.set_bus_effect_enabled(mb, AudioServer.get_bus_effect_count(mb) - 1, false)
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		AudioServer.add_bus_effect(0, lim)

# ---------------- settings (AUDIO 1 item 5) ----------------
func _apply_bus(bus: String) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0: return
	var lin: float = _vol.get(bus, 1.0)
	AudioServer.set_bus_volume_db(i, BUS_DEFAULT.get(bus, 0.0) + linear_to_db(maxf(lin, 0.001)))
	AudioServer.set_bus_mute(i, lin <= 0.001)

# Automated runs (--selftest, --demo, --qa, --shots) neither read nor write the player's settings file, so a test
# that clicks a slider cannot change the mix of the next demo capture.
func _persist() -> bool:
	for a in OS.get_cmdline_user_args():
		if a == "--selftest" or a.begins_with("--demo") or a.begins_with("--qa") or a.begins_with("--shots"): return false
	return true

func _load_settings() -> void:
	var cf := ConfigFile.new()
	var ok := _persist() and cf.load(SETTINGS) == OK
	for bus in BUS_DEFAULT:
		_vol[bus] = clampf(float(cf.get_value("audio", bus, 1.0)) if ok else 1.0, 0.0, 1.0)
		_apply_bus(bus)

func save_settings() -> void:
	if not _persist(): return
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	for bus in _vol: cf.set_value("audio", bus, _vol[bus])
	cf.save(SETTINGS)

func get_volume(bus: String) -> float:
	return _vol.get(bus, 1.0)

# User volume 0..1 on top of the mix default; saved at once.
func set_bus_volume(bus: String, linear: float) -> void:
	_vol[bus] = clampf(linear, 0.0, 1.0)
	_apply_bus(bus)
	save_settings()

# Slider rows for the pause panel: Audio.build_volume_rows(parent_vbox)
func build_volume_rows(parent: Node) -> Array:
	var sliders := []
	for bus in ["Master", "Music", "SFX", "UI"]:
		var hb := HBoxContainer.new()
		parent.add_child(hb)
		var l := Label.new(); l.text = bus; l.custom_minimum_size.x = 90
		l.add_theme_font_size_override("font_size", 18)
		hb.add_child(l)
		var s := HSlider.new(); s.min_value = 0.0; s.max_value = 1.0; s.step = 0.05
		s.custom_minimum_size.x = 280
		s.value = get_volume(bus)
		s.name = "vol_" + bus
		s.value_changed.connect(func(val): set_bus_volume(bus, val))
		s.drag_ended.connect(func(_c): play_ui("click", -10.0))
		hb.add_child(s)
		sliders.append(s)
	return sliders

# ---------------- music ----------------
# Round 7 (SOUND 6 AUDIO 4 item 2, own synth): (a) a 1.5 s intro sting (taiko hit + low brass fifth, D minor) on the
# first play_music(true) of a match; (b) a 900 Hz low-pass on the Music bus (0.4 s ramp) while the player's hp < 30 %;
# (c) play_music(false) fades both stems over 2.0 s instead of cutting. --audiolog prints [sndmusic] lines.
var _sting_done := false
var _sting_p: AudioStreamPlayer
var _end_tw: Tween
var _fading := false
var _lp_mix := 0.0
var _lp_on := false

func play_music(on := true) -> void:
	if music.stream == null: return
	if on and (not music.playing or _fading):
		_end_pending = ""
		if _end_p and _end_p.playing: _end_p.stop()
		if _end_tw and _end_tw.is_valid(): _end_tw.kill()
		_fading = false
		if not music.playing:
			music.play()
			if music_fight.stream: music_fight.play()
		_fight_mix = 0.0
		music.volume_db = 0.0
		music_fight.volume_db = -80.0
		if not _sting_done:
			_sting_done = true
			_play_sting()
	elif not on:
		_sting_done = false
		_set_lowpass(0.0)
		if not music.playing or _fading: return
		_fading = true
		if _audiolog: print("[sndmusic] t=%.2f end fade %.1f s" % [_t, END_FADE])
		if _end_tw and _end_tw.is_valid(): _end_tw.kill()
		_end_tw = create_tween().set_parallel(true)
		_end_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_end_tw.tween_property(music, "volume_db", -60.0, END_FADE)
		if music_fight.playing: _end_tw.tween_property(music_fight, "volume_db", -60.0, END_FADE)
		_end_tw.chain().tween_callback(_end_fade_done)

func _end_fade_done() -> void:
	if not _fading: return
	_fading = false
	music.stop()
	music_fight.stop()
	if _end_pending != "": _play_end_sting()

func is_fading() -> bool:
	return _fading

func _play_sting() -> void:
	if not _streams.has("music_sting"): return
	if _sting_p == null:
		_sting_p = AudioStreamPlayer.new()
		_sting_p.bus = "Music"
		_sting_p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_sting_p)
	_sting_p.stream = _streams["music_sting"]
	_sting_p.volume_db = -1.5
	_sting_p.play()
	if _audiolog: print("[sndmusic] t=%.2f intro sting 1.5 s" % _t)

func _music_lp_idx() -> int:
	var mb := AudioServer.get_bus_index("Music")
	if mb < 0: return -1
	for i in AudioServer.get_bus_effect_count(mb):
		if AudioServer.get_bus_effect(mb, i) is AudioEffectLowPassFilter: return i
	return -1

# k = 0 (off) .. 1 (900 Hz); the cutoff moves on a log scale so the ramp sounds even
func _set_lowpass(k: float) -> void:
	_lp_mix = clampf(k, 0.0, 1.0)
	var i := _music_lp_idx()
	if i < 0: return
	var mb := AudioServer.get_bus_index("Music")
	var lp := AudioServer.get_bus_effect(mb, i) as AudioEffectLowPassFilter
	lp.cutoff_hz = exp(lerpf(log(20000.0), log(LOWHP_CUT), _lp_mix))
	AudioServer.set_bus_effect_enabled(mb, i, _lp_mix > 0.001)

func lowpass_cutoff() -> float:
	var i := _music_lp_idx()
	if i < 0 or not AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("Music"), i): return 20000.0
	return (AudioServer.get_bus_effect(AudioServer.get_bus_index("Music"), i) as AudioEffectLowPassFilter).cutoff_hz

func _lowhp_tick(delta: float) -> void:
	var p = _player()
	var low := false
	if p and is_instance_valid(p) and p.get("alive") and float(p.get("max_hp")) > 0.0:
		low = float(p.hp) < 0.3 * float(p.max_hp)
	if low != _lp_on:
		_lp_on = low
		if _audiolog: print("[sndmusic] t=%.2f lowhp %s" % [_t, "on" if low else "off"])
	var tgt := 1.0 if low else 0.0
	if _lp_mix != tgt: _set_lowpass(move_toward(_lp_mix, tgt, delta / LOWHP_RAMP))

func _music_tick(delta: float) -> void:
	if not music.playing or music_fight.stream == null or _fading: return
	_lowhp_tick(delta)
	var p = _player()
	var hot := false
	if p and is_instance_valid(p) and p.alive:
		if p.has_method("in_combat") and p.in_combat(): hot = true
		else:
			var n := 0
			for hh in get_tree().get_nodes_in_group("hero"):
				if hh != p and is_instance_valid(hh) and hh.alive and hh.team != p.team \
						and hh.global_position.distance_to(p.global_position) <= 25.0:
					n += 1
			hot = n >= 2
	_calm_t = 0.0 if hot else _calm_t + delta
	var target := 1.0 if _calm_t < 6.0 else 0.0
	_fight_mix = move_toward(_fight_mix, target, delta / 1.5)
	# equal-power crossfade
	music.volume_db = linear_to_db(maxf(cos(_fight_mix * PI * 0.5), 0.0001))
	music_fight.volume_db = linear_to_db(maxf(sin(_fight_mix * PI * 0.5), 0.0001))
	_amb_duck()
	if absf(music.get_playback_position() - music_fight.get_playback_position()) > 0.08:
		music_fight.seek(music.get_playback_position())

func fight_mix() -> float:
	return _fight_mix

# AUDIO 3 item 2: the street bed ducks 6 dB while the fight layer is up (same 1.5 s fade as the music crossfade).
const AMB_DUCK_DB := -6.0
var _amb_logged := -1
func amb_target_db() -> float:
	return AMB_BUS_DB + AMB_DUCK_DB * _fight_mix

func _amb_duck() -> void:
	var ai := AudioServer.get_bus_index("Ambience")
	if ai < 0: return
	var db := amb_target_db()
	AudioServer.set_bus_volume_db(ai, db)
	var st := 1 if _fight_mix >= 0.999 else (0 if _fight_mix <= 0.001 else -1)
	if st != -1 and st != _amb_logged:
		_amb_logged = st
		if _audiolog: print("[sndamb] t=%.2f ambience bus %.1f dB (fight %d)" % [_t, db, st])

# ---------------- playing ----------------
func play(name: String, vol_db := -6.0, pitch := 1.0) -> void:
	if END_STING.has(name):   # round 10: main.gd's Audio.play("win" / "lose") -> own stinger once the 2 s end fade is over
		queue_end_sting(String(END_STING[name]))
		return
	if not _streams.has(name):
		return
	if name == "kill": kill_plays += 1
	if _audiolog: _alog("2d", name)
	var p := _pool[_idx]
	_idx = (_idx + 1) % _pool.size()
	p.stream = _streams[name]
	p.volume_db = vol_db
	p.pitch_scale = pitch * Data.fx_rng.randf_range(0.97, 1.03)
	p.play()

# Menus / HUD: UI bus, keeps playing while the tree is paused.
func play_ui(name: String, vol_db := -8.0, pitch := 1.0) -> void:
	if not _streams.has(name): return
	if _audiolog: _alog("ui", name)
	var p := _ui_pool[_ui_idx]
	_ui_idx = (_ui_idx + 1) % _ui_pool.size()
	p.stream = _streams[name]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()

func _listener_pos():
	var vp := get_viewport()
	if vp == null: return null
	var cam: Camera3D = vp.get_camera_3d()
	return cam.global_position if cam else null

func audible_at(pos: Vector3) -> bool:
	var lp = _listener_pos()
	if lp == null: return true
	return (lp as Vector3).distance_to(pos) < MAX_DIST

## round 7 AUDIO 4 item 3: 0 dB inside 36 m, then a linear gain down to 0 at the 45 m cut (no audible step)
func edge_db(pos: Vector3) -> float:
	var lp = _listener_pos()
	if lp == null: return 0.0
	var d := (lp as Vector3).distance_to(pos)
	if d <= MAX_DIST - EDGE_FADE: return 0.0
	return linear_to_db(maxf((MAX_DIST - d) / EDGE_FADE, 0.001))

func pool3d_size() -> int:
	return _pool3d.size()

func pool3d_max_distance() -> float:
	return _pool3d[0].max_distance if _pool3d.size() > 0 else 0.0

# World sound at a position (bots, grunts, towers, projectiles). Returns false if culled (too far / voice cap).
const CUE_RANGE := {"den_wake": 30.0}   # round 9: cues heard closer than the 45 m pool range
func play_at(name: String, pos: Vector3, vol_db := -6.0, pitch := 1.0) -> bool:
	if not _streams.has(name): return false
	if not audible_at(pos): return false
	if CUE_RANGE.has(name):
		var lp = _listener_pos()
		if lp != null and (lp as Vector3).distance_to(pos) > float(CUE_RANGE[name]): return false
	var same := 0
	for q in _pool3d:
		if q.playing and q.get_meta("snd", "") == name: same += 1
	if same >= MAX_PER_NAME: return false
	var pick := -1
	var oldest := 1e20
	for i in _pool3d.size():
		if not _pool3d[i].playing:
			pick = i; break
		if _p3_t[i] < oldest:
			oldest = _p3_t[i]; pick = i
	var q := _pool3d[pick]
	q.stop()
	q.stream = _stream_for(name)
	q.global_position = pos
	q.volume_db = vol_db + edge_db(pos)
	q.pitch_scale = pitch * Data.fx_rng.randf_range(0.97, 1.03)
	q.set_meta("snd", name)
	_p3_t[pick] = _t
	q.play()
	if _audiolog: _alog("3d", name)
	return true

# ---------------- objectives (round 5, spec SIDE A 2 item 4) ----------------
const FAR_DIST := 160.0
var _far: AudioStreamPlayer3D
var obj_log: Array = []      # selftest: [name, ...] of objective sounds played

# tower.gd: the 0.25 s wind-up before an objective's shot (3D, normal range)
# AUDIO 3 item 2: only within 40 m of the player, 10 dB under round 5 (-7 -> -17), at most 2 at once
# (round 5's 60 s demo played it 49 times).
const OBJ_CHARGE_RANGE := 40.0
const OBJ_CHARGE_DB := -17.0
const OBJ_CHARGE_VOICES := 2
func objective_charge(pos: Vector3) -> void:
	var pl = _player() if get_tree() else null
	if pl != null and is_instance_valid(pl) and pl is Node3D and (pl as Node3D).global_position.distance_to(pos) > OBJ_CHARGE_RANGE:
		return
	var n := 0
	for q in _pool3d:
		if q.playing and q.get_meta("snd", "") == "obj_charge": n += 1
	if n >= OBJ_CHARGE_VOICES: return
	obj_log.append("obj_charge")
	play_at("obj_charge", pos, OBJ_CHARGE_DB)

# tower.gd _die(): a 3D crash heard up to FAR_DIST + a UI sting: taken (an enemy objective fell) or lost (ours)
func objective_fell(tower: Node3D, tower_team: int) -> void:
	var pl = _player() if get_tree() else null
	var my_team: int = Data.BLUE
	if pl != null and pl.get("team") != null: my_team = int(pl.get("team"))
	if _far and is_instance_valid(tower) and tower.is_inside_tree():
		_far.stop()
		_far.stream = _streams["obj_fall"]
		_far.global_position = tower.global_position
		_far.volume_db = -2.0
		_far.play()
		if _audiolog: _alog("3d", "obj_fall")
	obj_log.append("obj_fall")
	var sting := "obj_lost" if tower_team == my_team else "obj_taken"
	obj_log.append(sting)
	play_ui(sting, -5.0)

# ---------------- street ambience (round 5, spec SIDE A 2 item 7) ----------------
# A 30 s loop made here (own synth, 11.025 kHz is plenty for a distant bed): low traffic/wind rumble with slow swells,
# a faint mains hum, far-off metal clinks and a few bird chirps; the last 0.6 s is crossfaded into the start so the
# loop has no seam. Plays on its own Ambience bus at -20 dB (under the music, above silence).
const AMB_SR := 11025
const AMB_LEN := 30.0
const AMB_BUS_DB := -20.0
var ambience: AudioStreamPlayer

func _setup_ambience() -> void:
	if AudioServer.get_bus_index("Ambience") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Ambience")
		AudioServer.set_bus_send(i, "Master")
		AudioServer.set_bus_volume_db(i, AMB_BUS_DB)
	ambience = AudioStreamPlayer.new()
	ambience.bus = "Ambience"
	ambience.stream = _make_ambience()
	add_child(ambience)

func _make_ambience() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 51505          # fixed: same bed every run, never touches the gameplay RNG
	var n := int(AMB_LEN * AMB_SR)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	var clinks: Array = []
	for k in 9: clinks.append([rng.randf_range(0.5, AMB_LEN - 1.0), rng.randf_range(900.0, 2400.0)])
	var birds: Array = []
	for k in 5: birds.append([rng.randf_range(1.0, AMB_LEN - 1.0), rng.randf_range(2600.0, 3800.0)])
	var peak := 0.0
	for i in n:
		var t := float(i) / AMB_SR
		var w := rng.randf_range(-1.0, 1.0)
		lp1 += (w - lp1) * 0.02
		lp2 += (lp1 - lp2) * 0.05
		var swell := 0.65 + 0.35 * sin(TAU * t / 7.5) * sin(TAU * t / 3.0 + 1.3)
		var s := lp2 * 9.0 * swell + lp1 * 0.6
		s += sin(TAU * 50.0 * t) * 0.025 + sin(TAU * 100.0 * t) * 0.012
		for c in clinks:
			var dt: float = t - c[0]
			if dt >= 0.0 and dt < 0.35:
				s += sin(TAU * c[1] * dt) * 0.10 * exp(-dt * 14.0)
		for b in birds:
			var db: float = t - b[0]
			if db >= 0.0 and db < 0.5 and fmod(db, 0.12) < 0.07:
				s += sin(TAU * (b[1] + 900.0 * fmod(db, 0.12)) * db) * 0.035
		buf[i] = s
	var xf := int(0.6 * AMB_SR)
	for i in xf:
		var a := float(i) / xf
		buf[i] = buf[i] * a + buf[n - xf + i] * (1.0 - a)
	n -= xf
	for i in n: peak = maxf(peak, absf(buf[i]))
	var g := 0.8 / maxf(peak, 0.0001)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n: data.encode_s16(i * 2, int(clampf(buf[i] * g, -1.0, 1.0) * 32767.0))
	var wv := AudioStreamWAV.new()
	wv.format = AudioStreamWAV.FORMAT_16_BITS
	wv.mix_rate = AMB_SR
	wv.stereo = false
	wv.data = data
	wv.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wv.loop_begin = 0
	wv.loop_end = n
	return wv

# Kill confirm (spec SIDE A 1d): only when the player's own shot took a hero from alive to dead (player.gd).
var kill_confirms := 0
var kill_plays := 0   # every "kill" sound (selftest: the old kills observer must not play it any more)
func kill_confirm() -> void:
	kill_confirms += 1
	if _audiolog: _alog("2d", "kill_confirm")
	play("kill", -4.0)

func _stream_for(name: String) -> AudioStream:
	if name == "step" and _steps.size() > 0:
		return _steps[Data.fx_rng.randi() % _steps.size()]
	return _streams[name]

func step() -> void:
	if _steps.is_empty(): return
	if _audiolog: _alog("2d", "step")
	var p: AudioStreamPlayer = _pool[_idx]   # typed differently on purpose: iter_02/sound_capture.sh patches only play()
	_idx = (_idx + 1) % _pool.size()
	p.stream = _steps[Data.fx_rng.randi() % _steps.size()]
	p.volume_db = -24.0
	p.pitch_scale = Data.fx_rng.randf_range(0.92, 1.08)
	p.play()

# Hurt thud: at most one per 0.25 s, -14 .. -6 dB scaled with damage / 160.
# ---------------- round 8 (SOUND 7 AUDIO 5 item 2): late-game cues ----------------
# keystone_crack(pos, own): a 0.8 s low cracking rumble (crackle bursts of mid-band noise + 45 Hz sine + dark rumble),
# -8 dB, 2D for our own Keystone, 3D for the enemy's. main.gd calls it from on_keystone_cracking (merge script); the
# phase-2 break (Tower.phase 1 -> 2, MAIN 2) is caught here by _poll_keystones as well as by MAIN's on_keystone_phase2;
# a 1.5 s gap keeps it to one crack.
# spawn_ward_warn(): the hurt voice at pitch 0.7 + a 0.3 s 600 Hz buzz, at most once per 3 s (the toast's gate).
# Both print a [sndobj] line (rare events, so always, not only under --audiolog) and append to snd_obj_log.
const KS_CRACK_DB := -8.0
const WARD_GATE := 3.0
var snd_obj_log: Array = []
var _ward_snd_t := -99.0
var _ks_phase := {}
const KS_CRACK_GAP := 1.5   # MAIN's on_keystone_phase2 calls keystone_crack and _poll_keystones sees the same break
var _ks_crack_t := -99.0
## own: true = our Keystone (2D), false = enemy (3D at pos); null = work it out from the Keystone nearest to pos.
func keystone_crack(pos: Vector3, own = null) -> bool:
	if _t - _ks_crack_t < KS_CRACK_GAP: return false
	_ks_crack_t = _t
	if own == null: own = _ks_is_own(pos)
	snd_obj_log.append("crack")
	print("[sndobj] t=%.2f crack %s" % [_t, "own 2d" if own else "enemy 3d"])
	if own: play("ks_crack", KS_CRACK_DB)
	else: play_at("ks_crack", pos, KS_CRACK_DB)
	return true

func _ks_is_own(pos: Vector3) -> bool:
	var m = get_tree().current_scene if get_tree() else null
	if m == null or not ("keystones" in m) or m.get("player") == null: return false
	var best = null; var bd := 1e9
	for tw in m.keystones.values():
		if tw == null or not is_instance_valid(tw): continue
		var d: float = tw.global_position.distance_to(pos)
		if d < bd: bd = d; best = tw
	return best != null and bd < 6.0 and best.team == m.player.team

func spawn_ward_warn() -> bool:
	if _t - _ward_snd_t < WARD_GATE: return false
	_ward_snd_t = _t
	snd_obj_log.append("ward")
	print("[sndobj] t=%.2f ward" % _t)
	play("hurt", -8.0, 0.7)
	play("ward_buzz", -14.0)
	return true

func _poll_keystones() -> void:
	var m = get_tree().current_scene if get_tree() else null
	if m == null or not ("keystones" in m): return
	for tw in m.keystones.values():
		if tw == null or not is_instance_valid(tw): continue
		var ph = tw.get("phase")
		if ph == null: continue
		var id: int = tw.get_instance_id()
		var was: int = int(_ks_phase.get(id, 1))
		_ks_phase[id] = int(ph)
		if int(ph) >= 2 and was < 2:
			var own: bool = m.player != null and is_instance_valid(m.player) and tw.team == m.player.team
			keystone_crack(tw.global_position, own)

var _kc_lp := 0.0
var _kc_lp2 := 0.0
var _kc_hp := 0.0
var _kc_bp := 0.0
var _kc_bp2 := 0.0
# round 9 AUDIO 6 item 2: the round-8 crack was 87 % sub-80 Hz (a laptop speaker played nothing). Now: sub 45 Hz x 0.35
# plus a 90 + 135 Hz pair under the same envelope, the crackle through a 1.5-5 kHz band-pass at x 2.0, three 20 ms
# 2.4 kHz shard pings at 0.10 / 0.32 / 0.55 s, 1.2 s long.
func _v_ks_crack(t: float, dur: float) -> float:
	if t == 0.0: _kc_lp = 0.0; _kc_lp2 = 0.0; _kc_hp = 0.0; _kc_bp = 0.0; _kc_bp2 = 0.0
	var n := _noise()
	_kc_hp += (n - _kc_hp) * 0.348          # one-pole at 1.5 kHz (22.05 kHz SR) -> n - lp = high-pass
	var hp := n - _kc_hp
	_kc_bp += (hp - _kc_bp) * 0.723         # two one-pole low-passes at 4.5 kHz (one at 5 kHz leaked 24 % above 4 kHz)
	_kc_bp2 += (_kc_bp - _kc_bp2) * 0.723
	_kc_lp2 += (n - _kc_lp2) * 0.04
	var cr := 0.0
	for tb in [0.0, 0.06, 0.17, 0.30, 0.46, 0.60, 0.78]:
		if t >= tb: cr += exp(-(t - tb) * 26.0)
	var crack := _kc_bp2 * cr * 2.0
	var e := _env(t, dur, 0.02, 0.8)
	var low := sin(TAU * 45.0 * t) * 0.35 + sin(TAU * 90.0 * t) * 0.25 + sin(TAU * 135.0 * t) * 0.25
	var ping := 0.0
	for tp in [0.10, 0.32, 0.55]:
		if t >= tp and t < tp + 0.02:
			ping += sin(TAU * 2400.0 * (t - tp)) * (1.0 - (t - tp) / 0.02) * 1.2
	var rumble := _kc_lp2 * 0.5 * _env(t, dur, 0.05, 1.0)
	return crack + low * e + ping + rumble

func _v_ward_buzz(t: float, dur: float) -> float:
	var sq := signf(sin(TAU * 600.0 * t)) * 0.35 + sin(TAU * 1200.0 * t) * 0.2
	return sq * _env(t, dur, 0.005, 0.6) * (0.7 + 0.3 * sin(TAU * 30.0 * t))

func _alog(kind: String, name: String) -> void:
	print("[audio] t=%.2f %s %s" % [_t, kind, name])

func hurt(amount: float) -> void:
	if _t - _hurt_t < 0.25: return
	_hurt_t = _t
	play("hurt", lerpf(-14.0, -6.0, clampf(amount / 160.0, 0.0, 1.0)), Data.fx_rng.randf_range(0.9, 1.05))

# ---------------- observed events ----------------
func _player():
	var m = get_tree().current_scene
	if m and "player" in m: return m.player
	return null

func _physics_process(delta: float) -> void:
	_t += delta
	if ambience and ambience.stream and not ambience.playing and music and music.playing:
		ambience.play()      # the street bed starts with the match music
	_music_tick(delta)
	_poll_keystones()
	var p = _player()
	if p == null or not is_instance_valid(p) or not p.is_inside_tree(): return
	_observe_player(p, delta)
	_observe_bots(p, delta)

func _observe_player(p, delta: float) -> void:
	var o: Dictionary = _obs.get("player", {})
	var on_floor: bool = p.is_on_floor()
	var vy: float = p.velocity.y
	var hsp := Vector2(p.velocity.x, p.velocity.z).length()
	var alive: bool = p.alive
	var hp: float = p.hp
	var kills: int = p.kills
	if not o.is_empty() and o.get("node_id", 0) == p.get_instance_id():
		if alive and not o.alive:
			play("respawn", -8.0)
		elif alive:
			# jump / double jump: vertical speed jumps up
			if vy > 4.0 and vy - o.vy > 4.0:
				play("jump", -14.0, 1.0 if o.on_floor else 1.15)
			# landing after a fall faster than 6 m/s
			if on_floor and not o.on_floor and o.vy < -6.0:
				play("land", lerpf(-16.0, -8.0, clampf((-o.vy - 6.0) / 12.0, 0.0, 1.0)))
			# own steps: every 0.38 s running, 0.30 s sprinting
			var sliding = p.get("_sliding")
			if on_floor and hsp > 1.5 and not (sliding == true):
				o.step_t = o.get("step_t", 0.0) + delta
				var iv := 0.30 if p.get("sprinting") == true else 0.38
				if o.step_t >= iv:
					o.step_t = 0.0
					step()
			else:
				o.step_t = 0.2
			if hp < o.hp - 0.5:
				hurt(o.hp - hp)
		# round 5 (spec SIDE A 1d): the kill sound is no longer observed from p.kills (main.gd credits the nearest
		# hero, so it also rang for kills the player never touched); player.gd calls kill_confirm() when its own shot
		# was the last hit on a hero.
	o.node_id = p.get_instance_id(); o.on_floor = on_floor; o.vy = vy; o.alive = alive; o.hp = hp; o.kills = kills
	_obs["player"] = o

func _observe_bots(p, delta: float) -> void:
	for b in get_tree().get_nodes_in_group("bot"):
		if not is_instance_valid(b) or not b.alive or b.team == p.team: continue
		if b.global_position.distance_to(p.global_position) > ENEMY_STEP_RANGE: continue
		var v: Vector3 = b.velocity if "velocity" in b else Vector3.ZERO
		if Vector2(v.x, v.z).length() < 1.5 or not b.is_on_floor(): continue
		var key := "b%d" % b.get_instance_id()
		var st: float = _obs.get(key, 0.0) + delta
		if st >= 0.36:
			st = 0.0
			play_at("step", b.global_position, -16.0)
		_obs[key] = st

# ---------------- synthesis ----------------
# Synthesizes a voice and normalises it to peak 0.9 (no clamping).
func _make(seconds: float, voice: Callable, sr := SR, cap := 0.9) -> AudioStreamWAV:   # cap: peak normalise target (round 9 cues 0.8 = -1.9 dBFS, true peak <= -1)
	var n := int(seconds * sr)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var peak := 0.0
	for i in n:
		var t := float(i) / sr
		var s: float = voice.call(t, seconds)
		buf[i] = s
		peak = maxf(peak, absf(s))
	var g := cap / peak if peak > cap else 1.0
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(buf[i] * g * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = sr
	w.stereo = false
	w.data = data
	return w

func _env(t: float, dur: float, a := 0.005, d := 0.5) -> float:
	if t < a:
		return t / a
	return pow(max(0.0, 1.0 - (t - a) / (dur - a)), d)

# Round 7 intro sting (own synth, 1.5 s, D minor): a taiko hit (pitch-dropping sine + skin noise) under a low brass
# fifth D2 + A2 (+ D3) with a 0.06 s swell and a long fall. Peak-normalised to 0.9 by _make; played at -1.5 dB.
var _st_ph := [0.0, 0.0, 0.0, 0.0]
var _st_lp := 0.0
func _v_sting(t: float, dur: float) -> float:
	if t == 0.0: _st_ph = [0.0, 0.0, 0.0, 0.0]; _st_lp = 0.0
	var sr := float(SR_GUN)
	# taiko: 110 -> 52 Hz body over 0.25 s, skin = low-passed noise burst
	var fb := lerpf(110.0, 52.0, minf(t / 0.25, 1.0))
	_st_ph[0] += TAU * fb / sr
	var drum := sin(_st_ph[0]) * exp(-t * 6.0) * 1.1
	_st_lp += (_noise() - _st_lp) * 0.12
	drum += _st_lp * exp(-t * 28.0) * 1.6
	# brass fifth: band-limited saw (6 partials) on D2 73.42, A2 110.0, D3 146.83
	var br := 0.0
	var fr := [73.42, 110.0, 146.83]
	var gains := [1.0, 0.8, 0.45]
	for v in 3:
		_st_ph[v + 1] += TAU * fr[v] / sr
		var sw := 0.0
		for h in range(1, 7):
			sw += sin(_st_ph[v + 1] * h) / h * (1.0 if h < 4 else 0.5)
		br += sw * gains[v]
	var env := minf(t / 0.06, 1.0) * (1.0 - smoothstep(0.35, dur, t)) * (0.85 + 0.15 * sin(TAU * 5.0 * t))
	return drum + br * env * 0.32

# Round 10 SIDE A 3 item 2 (AUDIO 7, carried AUDIO 5 item 3): own 3 s end stingers on the v3c horn (assets/audio/
# end_win.wav, end_lose.wav from tools/sfx.py: win D minor -> D major resolve, lose a falling low-passed D minor line).
# main.gd's Audio.play("win" / "lose") lands here; the stinger waits for the 2 s end fade and plays on the Music bus at
# -1.5 dB like the intro sting. A music restart cancels it.
const END_STING := {"win": "end_win", "lose": "end_lose"}
const END_STING_DB := -1.5
var _end_pending := ""
var _end_p: AudioStreamPlayer = null

func queue_end_sting(n: String) -> void:
	if not _streams.has(n): return
	_end_pending = n
	if not _fading: _play_end_sting()

func end_sting_pending() -> String:
	return _end_pending

func end_sting_playing() -> String:
	if _end_p and _end_p.playing and _end_p.stream:
		for k in END_STING.values():
			if _streams.get(k) == _end_p.stream: return k
	return ""

func _play_end_sting() -> void:
	var n := _end_pending
	_end_pending = ""
	if n == "" or not _streams.has(n): return
	if _end_p == null:
		_end_p = AudioStreamPlayer.new()
		_end_p.bus = "Music"
		_end_p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_end_p)
	_end_p.stream = _streams[n]
	_end_p.volume_db = END_STING_DB
	_end_p.play()
	print("[audio] t=%.2f music %s" % [_t, n])

# round 11 SIDE A 3 item 1: with the seeded bake (90210) the light gun's burst measured max-M -19.4 (round-10 runs
# -21.3 .. -19.5, mean -20.0); its peak cap 0.9 -> 0.84 (-0.6 dB) puts it back on the round-10 mean, so the jungle-cue
# targets SOUND 10 set against that mean still hold (iter_10/sound_work/gun_only.py)
const SHOOT_CAP := 0.84
var _bake_rng: RandomNumberGenerator = null   # set only while _ready bakes the voices (round 11 SIDE A 3 item 1)
func _noise() -> float:
	if _bake_rng != null: return _bake_rng.randf_range(-1.0, 1.0)   # seeded bake: same voices every launch
	return Data.fx_rng.randf_range(-1.0, 1.0)   # cosmetic (synth noise), not the gameplay Data.rng

var _lp := 0.0
func _lpn(k: float) -> float:   # one-pole low-passed noise (k = 0..1, smaller = darker)
	_lp += (_noise() - _lp) * k
	return _lp

# Gun: 3 ms click + 110 Hz thump (40 ms) + noise tail.
func _v_gun_light(t: float, dur: float) -> float:
	var click := (_noise() * 0.9 + sin(TAU * 3200.0 * t) * 0.4) * (1.0 - t / 0.003) if t < 0.003 else 0.0
	var thump := sin(TAU * lerpf(140.0, 95.0, minf(t / 0.04, 1.0)) * t) * exp(-t * 55.0) * 0.9 if t < 0.05 else 0.0
	var tail := _lpn(0.55) * exp(-t * 30.0) * 0.6
	var crack := _noise() * exp(-t * 120.0) * 0.35
	return click + thump + tail + crack

func _v_gun_heavy(t: float, dur: float) -> float:
	var click := (_noise() + sin(TAU * 2400.0 * t) * 0.5) * (1.0 - t / 0.003) if t < 0.003 else 0.0
	var thump := sin(TAU * lerpf(120.0, 70.0, minf(t / 0.05, 1.0)) * t) * exp(-t * 38.0) if t < 0.07 else 0.0
	var tail := _lpn(0.35) * exp(-t * 18.0) * 0.75
	var crack := _noise() * exp(-t * 70.0) * 0.5
	return click + thump + tail + crack

func _v_creep_shot(t: float, dur: float) -> float:
	return (sin(TAU * lerpf(1800.0, 900.0, t / dur) * t) * 0.5 + _noise() * 0.35) * _env(t, dur, 0.001, 1.6)

func _v_tower_shot(t: float, dur: float) -> float:
	var boom := sin(TAU * lerpf(90.0, 45.0, t / dur) * t) * exp(-t * 9.0)
	return boom * 0.9 + _lpn(0.25) * exp(-t * 10.0) * 0.8 + (_noise() * 0.6 if t < 0.004 else 0.0)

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

# Hero kill: two rising tones (0.36 s).
func _v_kill(t: float, dur: float) -> float:
	var f := 660.0 if t < 0.14 else 990.0
	var lt := t if t < 0.14 else t - 0.14
	var e := _env(lt, 0.14 if t < 0.14 else dur - 0.14, 0.004, 0.8)
	return (sin(TAU * f * t) * 0.6 + sin(TAU * f * 2.0 * t) * 0.15) * e

func _v_hurt(t: float, dur: float) -> float:
	return (sin(TAU * lerpf(110.0, 60.0, t / dur) * t) * 0.8 + _lpn(0.3) * 0.5) * _env(t, dur, 0.002, 1.4)

func _v_jump(t: float, dur: float) -> float:
	return (_lpn(lerpf(0.15, 0.6, t / dur)) * 0.8 + sin(TAU * lerpf(220.0, 420.0, t / dur) * t) * 0.15) * _env(t, dur, 0.01, 1.2)

func _v_land(t: float, dur: float) -> float:
	return (sin(TAU * lerpf(90.0, 50.0, t / dur) * t) * 0.8 + _lpn(0.4) * 0.6) * _env(t, dur, 0.002, 1.8)

func _v_respawn(t: float, dur: float) -> float:
	var f := lerpf(330.0, 880.0, t / dur)
	return (sin(TAU * f * t) * 0.4 + sin(TAU * f * 1.5 * t) * 0.25) * _env(t, dur, 0.05, 1.0)

# Objective alert: two-tone horn, 0.7 s, distinct from win / lose.
func _v_alert(t: float, dur: float) -> float:
	var f := 523.25 if fmod(t, 0.35) < 0.175 else 392.0
	var s := 0.0
	for k in [1.0, 2.0, 3.0]:
		s += sin(TAU * f * k * t) / k
	return s * 0.45 * _env(t, dur, 0.01, 0.6)

func _v_item_active(t: float, dur: float) -> float:
	var f := lerpf(440.0, 660.0, t / dur)
	return (sin(TAU * f * t) * 0.4 + sin(TAU * f * 1.25 * t) * 0.3 + _noise() * 0.15) * _env(t, dur, 0.01, 1.1)

# ---------------- ability voices (round 5, own synth) ----------------
const AB_VOICES := {"emberdash": 0.45, "cinderbloom": 0.72, "ashward": 0.6, "pyreclaim": 0.95, "arcstep": 0.36,
	"chainspark": 0.42, "capacitor": 0.6, "thunderhead": 1.45}
var _ph := 0.0
var _ph2 := 0.0
func _sweep(t: float, f: float, sr := float(SR)) -> float:
	if t == 0.0: _ph = 0.0
	_ph += TAU * f / sr
	return sin(_ph)
func _sweep2(t: float, f: float, sr := float(SR)) -> float:
	if t == 0.0: _ph2 = 0.0
	_ph2 += TAU * f / sr
	return sin(_ph2)

# Emberdash: a fiery whoosh (filtered noise swelling and falling) over a low thump.
func _v_ab_emberdash(t: float, dur: float) -> float:
	var k := lerpf(0.05, 0.5, sin(PI * clampf(t / dur, 0.0, 1.0)))
	var wh := _lpn(k) * sin(PI * clampf(t / dur, 0.0, 1.0)) * 1.4
	var th := _sweep(t, lerpf(140.0, 55.0, minf(t / 0.12, 1.0))) * _env(t, 0.16, 0.003, 2.0) if t < 0.16 else 0.0
	return wh + th * 0.8 + _noise() * 0.08 * _env(t, dur, 0.01, 3.0)

# Cinderbloom: a hollow launch "thoonk" (300 -> 110 Hz) with ember crackle.
# Round 6 (AUDIO 3 item 3): a lobbed whump, lower and longer (0.72 s) so it sits apart from Ember Dash; the
# crackle is low-passed noise now (white crackle put the centroid above 3 kHz).
func _v_ab_cinderbloom(t: float, dur: float) -> float:
	var f := lerpf(240.0, 70.0, minf(t / 0.22, 1.0))
	var body := _sweep(t, f) * _env(t, dur, 0.006, 1.8)
	var crk := (_lpn(0.25) * 2.2 if fmod(t * 31.0, 1.0) < 0.22 else 0.0) * _env(t, dur, 0.06, 0.8)
	return body * 0.9 + crk * 0.5

# Ashward: a shimmering shield chord (520/780/1040 Hz) with tremolo, swelling in.
func _v_ab_ashward(t: float, dur: float) -> float:
	var trem := 0.7 + 0.3 * sin(TAU * 11.0 * t)
	var ch := sin(TAU * 520.0 * t) + 0.6 * sin(TAU * 780.0 * t) + 0.4 * sin(TAU * 1040.0 * t)
	return ch * 0.35 * trem * _env(t, dur, 0.06, 1.2) + _lpn(0.2) * 0.3 * _env(t, dur, 0.02, 2.0)

# Pyreclaim: an eruption (70 -> 38 Hz boom + noise burst + a roaring tail).
func _v_ab_pyreclaim(t: float, dur: float) -> float:
	var boom := _sweep(t, lerpf(70.0, 38.0, minf(t / 0.4, 1.0))) * _env(t, dur, 0.004, 1.3)
	var burst := _noise() * _env(t, 0.25, 0.002, 2.5) if t < 0.25 else 0.0
	var roar := _lpn(0.12) * 1.6 * _env(t, dur, 0.05, 0.9)
	return boom * 0.9 + burst * 0.5 + roar

# Arc Step: a blink zap (FM chirp 1800 -> 400 Hz) with a buzz.
func _v_ab_arcstep(t: float, dur: float) -> float:
	var f := lerpf(1800.0, 400.0, minf(t / dur, 1.0))
	var fm := _sweep(t, f + 300.0 * sin(TAU * 90.0 * t))
	var bz := (1.0 if fmod(t * 120.0, 1.0) < 0.5 else -1.0) * 0.25
	return (fm * 0.7 + bz) * _env(t, dur, 0.002, 1.5)

# Chain Spark: crackling electricity: a gated 220 Hz buzz + bright noise snaps.
func _v_ab_chainspark(t: float, dur: float) -> float:
	var gate := 1.0 if fmod(t * 37.0 + sin(t * 61.0), 1.0) < 0.55 else 0.15
	var bz := (1.0 if fmod(t * 220.0, 1.0) < 0.5 else -1.0) * 0.4 * gate
	var sn := _noise() * 0.5 * (1.0 if fmod(t * 53.0, 1.0) < 0.12 else 0.2)
	return (bz + sn) * _env(t, dur, 0.002, 1.1)

# Capacitor: a charge-up whine (200 -> 1200 Hz) with a buzz underneath.
func _v_ab_capacitor(t: float, dur: float) -> float:
	var f := lerpf(200.0, 1200.0, pow(minf(t / dur, 1.0), 0.7))
	var wh := _sweep(t, f) * 0.6
	var bz := _sweep2(t, 110.0) * 0.3 * (0.6 + 0.4 * sin(TAU * 30.0 * t))
	return (wh + bz) * _env(t, dur, 0.03, 0.6)

# Thunderhead: a thunder crack (bright noise burst) rolling into a low rumble.
# Round 6 (AUDIO 3 item 3): 1.45 s with a rolling tail (slowing swells) so the two ults read apart.
func _v_ab_thunderhead(t: float, dur: float) -> float:
	var crack := _noise() * _env(t, 0.18, 0.001, 2.0) if t < 0.18 else 0.0
	var roll := 0.6 + 0.4 * sin(TAU * lerpf(7.0, 2.5, t / dur) * t)
	var rumble := _lpn(0.04) * 3.0 * _env(t, dur, 0.05, 0.55) * roll
	return crack * 0.8 + rumble

# --- objectives (round 5) ---
# obj_charge: a rising electric whine (300 -> 900 Hz) with a hum, 0.25 s, ends right as the shot fires.
func _v_obj_charge(t: float, dur: float) -> float:
	var f := lerpf(300.0, 900.0, t / dur)
	return (_sweep(t, f) * 0.6 + _sweep2(t, f * 0.5) * 0.3) * minf(t / 0.2, 1.0) * (1.0 if t < dur - 0.01 else 0.0)

# obj_fall: a stone tower collapsing: a deep boom (55 -> 30 Hz), a crack, then tumbling rubble noise.
func _v_obj_fall(t: float, dur: float) -> float:
	var boom := _sweep(t, lerpf(55.0, 30.0, minf(t / 0.6, 1.0))) * _env(t, dur, 0.005, 1.1)
	var crack := _noise() * _env(t, 0.12, 0.001, 2.0) if t < 0.12 else 0.0
	var rub := _lpn(0.08) * 2.2 * _env(t, dur, 0.08, 0.8) * (0.6 + 0.4 * (1.0 if fmod(t * 13.0, 1.0) < 0.35 else 0.0))
	return boom * 0.9 + crack * 0.6 + rub

# obj_taken: a bright rising two-note brass-like sting (D5 -> A5), saw + square.
func _v_obj_taken(t: float, dur: float) -> float:
	var f := 587.33 if t < 0.22 else 880.0
	var saw := 2.0 * fmod(t * f, 1.0) - 1.0
	var sq := 1.0 if fmod(t * f * 0.5, 1.0) < 0.5 else -1.0
	var e := _env(t, dur, 0.01, 1.2) * (0.6 if t < 0.22 else 1.0)
	return (saw * 0.35 + sq * 0.15) * e

# obj_lost: a low falling minor sting (A3 -> F3 -> D3).
func _v_obj_lost(t: float, dur: float) -> float:
	var f := 220.0 if t < 0.25 else (174.61 if t < 0.5 else 146.83)
	var saw := 2.0 * fmod(t * f, 1.0) - 1.0
	return (saw * 0.4 + sin(TAU * f * 0.5 * t) * 0.3) * _env(t, dur, 0.01, 1.0)


# ---- round 9 den cues (spec 9 SIDE A 3), own synth, 22.05 kHz, peaks kept near 0.5 so they sit under the gun ----
# den_wake: a low swell (55 + 82.4 Hz) and two soft bell notes (A4, E5) at 0.25 / 0.5 s, 0.9 s
func _v_den_wake(t: float, dur: float) -> float:
	var sw := (sin(TAU * 55.0 * t) * 0.5 + sin(TAU * 82.41 * t) * 0.3) * sin(PI * minf(t / dur, 1.0)) * 0.6
	var bell := 0.0
	for b in [[0.25, 440.0], [0.5, 659.25]]:
		if t >= b[0]:
			var u: float = t - b[0]
			bell += (sin(TAU * b[1] * u) + 0.4 * sin(TAU * b[1] * 2.76 * u)) * exp(-u * 7.0) * 0.28
	return sw + bell

# den_clear: a short falling minor third (E5 -> C#5), 0.4 s
func _v_den_clear(t: float, dur: float) -> float:
	var f := 659.25 if t < 0.16 else 554.37
	var u := t if t < 0.16 else t - 0.16
	return (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * exp(-u * 9.0) * minf(t / 0.004, 1.0) * 0.4 * _env(t, dur, 0.004, 0.6)

# crate_break: a wood crack, noise burst band-passed 0.8-3 kHz, 0.18 s (two splinter hits)
var _cb_a := 0.0
var _cb_b := 0.0
var _cb_c := 0.0
func _v_crate_break(t: float, dur: float) -> float:
	if t == 0.0: _cb_a = 0.0; _cb_b = 0.0; _cb_c = 0.0
	var n := _noise()
	_cb_a += (n - _cb_a) * 0.204                # one-pole at 800 Hz -> high-pass
	var hp := n - _cb_a
	_cb_b += (hp - _cb_b) * 0.575               # two one-pole low-passes at 3 kHz
	_cb_c += (_cb_b - _cb_c) * 0.575
	var e := exp(-t * 30.0) + (exp(-(t - 0.05) * 45.0) * 0.7 if t >= 0.05 else 0.0)
	return _cb_c * e * 1.6 * _env(t, dur, 0.001, 0.5)

# idol_claim: a bright three-note chime (A5, C#6, E6), 0.6 s; Audio.idol_claimed() plays it 2D for the claimer
func _v_idol_claim(t: float, dur: float) -> float:
	var s := 0.0
	for c in [[0.0, 880.0], [0.1, 1108.73], [0.2, 1318.51]]:
		if t >= c[0]:
			var u: float = t - c[0]
			s += (sin(TAU * c[1] * u) + 0.25 * sin(TAU * c[1] * 3.0 * u)) * exp(-u * 6.0) * minf(u / 0.003, 1.0) * 0.22
	return s * _env(t, dur, 0.003, 0.4)

# heal_pickup: a soft rise (C5 -> G5 glide with a fifth), 0.3 s
var _hp_ph := 0.0
func _v_heal_pickup(t: float, dur: float) -> float:
	if t == 0.0: _hp_ph = 0.0
	var f := lerpf(523.25, 783.99, t / dur)
	_hp_ph += TAU * f / SR
	return (sin(_hp_ph) * 0.35 + sin(_hp_ph * 1.5) * 0.12) * sin(PI * minf(t / dur, 1.0))

## round 9: an idol claimed at pos. The claimer hears it as a UI sound, everyone else in 3D.
func idol_claimed(pos: Vector3, by_player: bool) -> void:
	# round 10 SIDE A 3 item 1 (AUDIO 7, SOUND 9 cue_vs_gun): the claimer hears it on the UI bus at -9 dB, everyone
	# else in 3D at -16 dB (was -8 / -8: 3-7 LU over the player's own sustained fire at 5 m)
	if by_player:
		play_ui("idol_claim", -10.5)   # round 11 SIDE A 3 item 2 (AUDIO 8): jungle cues -1.5 dB (was -9 / -16)
	else:
		play_at("idol_claim", pos, -17.5)
