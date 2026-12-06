extends CharacterBody3D
class_name Hero
# LANEBREAK — third-person hero controller: movement (stamina dash / slide / double jump / out-of-combat sprint),
# over-shoulder camera, hitscan gun, two original kits (Vess, Sable), ability upgrades, item actives.

const WORLD := 1
const UNIT := 2
const ORB := 4    # shard_orb.gd collision layer

var hero_id := "vess"
var kit: Dictionary = {}
var team := 0
var hp := 620.0
var max_hp := 620.0
var shield := 0.0
var regen := 4.0
var alive := true
var spawn_safe_t := 0.0   # round 7 MAIN 1a item 3 (MAIN's one edit in this file): respawn protection, set by main.gd

# tuning (recomputed by apply_items)
var base_speed := 6.8
var move_speed := 6.8
var gun_damage := 26.0
var gun_fire_rate := 7.5
var gun_mag := 24
var gun_reload := 1.6
var gun_range := 60.0
var gun_spread := 0.012
# round 3 (spec MAIN 2e): recoil kicks the view up and recovers; Vess blooms 0.8 -> 2.4 deg over 10 shots
const RECOIL_UP_VESS := 0.35        # deg per shot (+- 0.15 deg yaw)
const RECOIL_YAW_VESS := 0.15
const RECOIL_UP_SABLE := 1.4
const RECOIL_RECOVER_VESS := 8.0    # deg/s
const RECOIL_RECOVER_SABLE := 6.0
const BLOOM_MAX_MULT := 3.0         # Vess: 0.8 deg (gun_spread 0.014 rad) x3 = 2.4 deg after 10 shots
const BLOOM_SHOTS := 10
const BLOOM_RESET := 0.35           # s without firing
const GAP_PX_PER_DEG := 12.0        # crosshair gap widens 12 px per degree of bloom (for the HUD)
var _recoil := 0.0
var _burst := 0
var _since_shot := 9.0
var bloom_deg := 0.0                # current spread half-angle in degrees (HUD/ruler read it)
var crosshair_gap_px := 0.0         # extra crosshair gap from bloom (HUD reads it; SIDE A owns hud.gd)
var arcane := 1.0        # ability power multiplier
var lifesteal := 0.0
var arcane_lifesteal := 0.0
var cdr := 0.0
var crit_mult := 1.6
var dmg_reduction := 0.0
var stamina_max := 3

var shards := 0
var shards_earned := 0
var ap := 0               # unspent ability points
var ap_earned := 0
var ab_level := [0, 0, 0, 0]
var ammo := 24
var _fire_cd := 0.0
var _reloading := false
var _reload_t := 0.0
var _speed_buff_t := 0.0
var _speed_buff := 1.0
var _overclock_t := 0.0
var _capacitor_t := 0.0
var _heal_t := 0.0
var kills := 0
var deaths := 0

# movement feel (tuned against the reference footage, see FEEL.md)
const ACCEL := 60.0
const DECEL := 45.0
const AIR_CONTROL := 0.35
const GRAVITY := 24.0
const JUMP_V := 8.6
const OOC_SPRINT_DELAY := 5.0     # seconds out of combat before the free sprint kicks in ([wiki] ~5 s; was 4.0)
const OOC_SPRINT_ADD := 1.6       # [wiki] +1.6 m/s (was 2.2)
const DASH_SPEED := 16.0
const DASH_TIME := 0.18
const DASHJUMP_WINDOW := 0.28
const SLIDE_MIN_SPEED := 5.0
const SLIDE_BOOST := 3.0
const SLIDE_FRICTION := 5.0
const STAMINA_REGEN := 4.5        # seconds per pip
var stamina := 3.0
var _dash_t := 0.0
var _dash_dir := Vector3.ZERO
var _since_dash := 9.0
var _sliding := false
var _slide_t := 0.0
var _combat_t := 9.0              # seconds since last shot / damage
var _air_jumps := 0
var sprinting := false

# abilities cooldown timers
var ab_cd := [0.0, 0.0, 0.0, 0.0]
var ab_max := [6.0, 9.0, 14.0, 70.0]
# item actives
var item_cd := {}                 # item id -> remaining
var items_owned: Array = []

# camera — measured against the match footage: hero sits left of centre, head just under the crosshair
var yaw := 0.0
var pitch := -0.06
const CAM_PIVOT_Y := 1.62
# round 4 (spec SIDE A 1d): the hero was ~1.25x the reference size (hood top to belt ~300 px at 720p vs ~235 px,
# IGN_FhJDzbVRSgE @ 2:40) and cut at the waist; the camera now stands 1.62 m back (was 1.30) so hood-to-belt is
# 230-250 px and the frame shows down to the upper thigh; the shoulder offset grows 0.50 -> 0.55 to keep the hero
# centre at 0.31-0.37 W.
const CAM_SHOULDER := 0.533     # round 8 (SIDE A 2): 0.55 x 1.57/1.62 so the hero centre stays at 0.34 W; round 3: 0.50 (torso edge >= 70 px left of the crosshair, hero centre 0.31-0.37 W)
const CAM_UP := 0.08            # round 3: rendered head top (Head bone after the aim pose) 0.47 H; 0.20 put the hood at 0.55 H in look render 2 (round 2: 0.12)
const CAM_UP_PER_RAD := 0.0     # extra camera height per radian of upward pitch (round 4 1d: head top stays 0.44-0.52 H at +8 deg)
const CAM_MIN_HEAD := 1.0       # round 4 (QA 2/3 S2): near walls the camera keeps >= 1.0 m from the head ...
const CAM_FADE_HEAD := 1.2      # ... and the hero fades to 30 % when the camera is closer than 1.2 m
var cam_dist := 1.57              # round 8 SIDE A 2 (reference shoulders ~15 % W vs our 12 %): trial 1.46 (-10 %) failed the ruler line "hood top to belt" (267 px > 250); 1.57 is the closest passing value (1.56 read 250.2); round 4 1.62 (was 1.30; round 2 was 2.45)
var _faded := false
var _fade_meshes: Array = []
var fov_base := 62.0              # vertical FOV (≈ 90° horizontal at 16:9)
var _cam_low := 0.0

# nodes
var cam_yaw: Node3D
var cam_pitch: Node3D
var cam: Camera3D
var muzzle: Marker3D
var model: CharModel
var muzzle_light: OmniLight3D
var _col: CollisionShape3D

# round 9 (SIDE A 1, NET-READY rule 1, William msg 38597): the hero consumes ONE HeroCommand per physics tick and reads
# no Input itself. Sources, first match wins: a command handed in with apply_command() (selftest, later the network),
# the demo autopilot (bot_mode: the want_* fields + set_look below are turned into a command), command_source (a
# Callable(hero, tick) -> HeroCommand, e.g. the replay test), else the local InputSampler (keyboard + mouse).
var bot_mode := false
var want_move := Vector3.ZERO   # world-space desired horizontal dir (autopilot command source)
var want_fire := false
var want_dash := false
var want_jump := false
var want_slide := false
var sampler: InputSampler = null
var command_source: Callable = Callable()
var last_cmd: HeroCommand = null
var _pending_cmd: HeroCommand = null
var _prev_buttons := 0
var cmd_tick := 0
var damage_dealt := 0.0          # gun + ability damage this hero dealt (replay test, scoreboard later)
var lane := 0                     # round 9 SIDE A 2 item 5 (QA 8 bug 4): index of the nearest lane centre, set each fixed tick

# round 11 SIDE A 2 (MUST 1, row M7): lane rails ([design] numbers, see rail.gd). Mount = jump pressed on the ground
# within 4.0 m (flat) of an own rail with no damage taken for 3 s; rise 0.4 s; ride 14.0 m/s toward the enemy along the
# bends; can shoot, no dash / slide; off by jump (keeps 8 m/s forward), at the ride end (10 m before the nearest living
# enemy objective of the lane) or knocked off by any damage >= 1; 3 s before the next mount. Fixed tick only.
const RAIL_MOUNT_R := 4.0
const RAIL_SPEED := 14.0
const RAIL_RISE := 0.4
const RAIL_HANG := 2.15           # feet below the cable (hands on it)
const RAIL_JUMP_KEEP := 8.0       # jump off: forward speed kept
const RAIL_KNOCK_KEEP := 4.0      # knocked off: forward speed kept [design]
const RAIL_LOCK := 3.0            # after any dismount
const RAIL_CLEAN := 3.0           # no damage taken for this long before a mount
var riding := false
var rail: Node = null             # the Rail ridden
var rail_s := 0.0                 # arc length along it
var rail_hint := false            # an own rail is within 4 m (HUD "SPACE — ride the rail")
var rail_lock_t := 0.0
var rail_hurt_t := 9.0            # seconds since damage taken
var rail_rides := 0
var rail_last_off := ""           # "jump" / "end" / "hit" / "death"
var _rail_rise_t := 0.0
var _rail_from := Vector3.ZERO
var _qa_rail := false             # --qa=rail: fixed view, the hero mounts the Harbor rail 1 s into the demo
var _qa_rail_t := 0.0

signal died
signal shards_changed(v)
signal stats_changed
signal ap_gained(n)

func _ready() -> void:
	_qa_rail = OS.get_cmdline_user_args().has("--qa=rail")
	for flag in ["--demo", "--selftest", "--ruler", "--bench", "--hudcheck"]:
		if flag in OS.get_cmdline_user_args(): unlock_all = true
	add_to_group("unit")
	add_to_group("hero")
	collision_layer = UNIT
	collision_mask = WORLD
	_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.85
	_col.shape = cap
	_col.position.y = 0.925
	add_child(_col)
	_build_visual()
	_build_camera()
	_apply_hero()
	sampler = InputSampler.new()
	sampler.name = "InputSampler"
	sampler.hero = self
	add_child(sampler)
	NetIds.register(self, "hero")

## Hand the hero the command for its next physics tick (selftest today, the network later).
func apply_command(cmd: HeroCommand) -> void:
	_pending_cmd = cmd

func _next_command() -> HeroCommand:
	cmd_tick += 1
	var c: HeroCommand = null
	if _pending_cmd != null:
		c = _pending_cmd
		_pending_cmd = null
	elif bot_mode:
		c = _autopilot_command()
	elif command_source.is_valid():
		c = command_source.call(self, cmd_tick)
	elif sampler != null:
		c = sampler.sample(cmd_tick)
	if c == null:
		c = HeroCommand.new()
		c.yaw = yaw; c.pitch = pitch
	return c

# the demo autopilot / ruler / old selftest steps as a command source: want_* + set_look -> HeroCommand
func _autopilot_command() -> HeroCommand:
	var c := HeroCommand.new()
	c.tick = cmd_tick
	c.yaw = yaw
	c.pitch = pitch
	var w := want_move
	if w.length() > 0.01: w = w.normalized()
	c.set_move_world(w)
	if want_fire: c.press(HeroCommand.FIRE)
	if want_dash: c.press(HeroCommand.DASH)
	if want_jump: c.press(HeroCommand.JUMP)
	if want_slide: c.press(HeroCommand.SLIDE)
	want_dash = false; want_jump = false
	return c

func set_hero(id: String) -> void:
	hero_id = id
	if is_inside_tree():
		if model: model.queue_free()
		_build_visual()
		_apply_hero()

func _apply_hero() -> void:
	kit = Data.hero(hero_id)
	max_hp = kit.max_health
	hp = max_hp
	for i in 4:
		ab_max[i] = kit.abilities[i].cd
	ammo = kit.gun_mag
	apply_items()
	ammo = gun_mag

func hero_name() -> String:
	return "%s, %s" % [Data.hero(hero_id).name, Data.hero(hero_id).title]

func _build_visual() -> void:
	var k := Data.hero(hero_id)
	model = CharModel.new()
	add_child(model)
	# round 3: clothed CC0 body + code-built gun held forward (char_model.gd build_hero)
	model.build_hero(hero_id, Data.team_color(team), Color("#4FB3FF") if team == Data.BLUE else Color("#FF6658"))
	if muzzle == null:
		muzzle = Marker3D.new()
		muzzle.position = Vector3(0.35, 1.35, -0.8)
		add_child(muzzle)
		muzzle_light = OmniLight3D.new()
		muzzle_light.light_color = Color(1.0, 0.75, 0.35)
		muzzle_light.omni_range = 3.0
		muzzle_light.light_energy = 0.0
		muzzle_light.position = Vector3(0.35, 1.35, -0.8)
		add_child(muzzle_light)

func _build_camera() -> void:
	cam_yaw = Node3D.new()
	cam_yaw.position = Vector3(0, CAM_PIVOT_Y, 0)
	add_child(cam_yaw)
	cam_pitch = Node3D.new()
	cam_yaw.add_child(cam_pitch)
	cam = Camera3D.new()
	cam.position = cam_offset()  # over the right shoulder, behind (local +Z = back)
	cam.fov = fov_base
	cam.near = 0.08
	cam.current = true
	cam_pitch.add_child(cam)

func set_look(y: float, p: float) -> void:
	yaw = y
	pitch = clampf(p, -1.25, 0.9)

# (round 9: mouse look moved to input_sampler.gd; it sums mouse_turn() between ticks and the hero takes the
# result as the command's absolute yaw / pitch at the start of its tick)

# round 4 (spec SIDE A 1d, QA 2/3 S2): turn from the mouse's physical motion (screen_relative), not the
# stretched canvas delta (relative), so the same hand movement turns the same angle in any window size.
# round 7 (William msg 38348, "keep, make it very similar to original deadlock"): the window-size fix stays; the rate is
# now Deadlock's: 0.044 deg per mouse count per sensitivity unit (a player's measurement on forums.playdeadlock.com:
# Deadlock 0.315 = Source 0.63 at 0.022 deg, 47.12 cm/360 at 1400 dpi; mouse-sensitivity.com and skin.club agree) at
# Deadlock's default sensitivity 1.25 (win.gg / esports.net, third party) = 0.055 deg per count, same on both axes, no
# smoothing, no acceleration. One count = one physical screen pixel at the default OS pointer speed. The pause menu
# slider uses the same scale, so a Deadlock player's number gives the same cm/360 (was 0.126 deg = Deadlock 2.86).
const DEADLOCK_YAW_DEG := 0.044
const DEFAULT_SENS := 1.25
static var sens := DEFAULT_SENS
static func mouse_turn(e: InputEventMouseMotion) -> Vector2:
	return e.screen_relative * deg_to_rad(DEADLOCK_YAW_DEG * sens)

func in_combat() -> bool:
	return _combat_t < OOC_SPRINT_DELAY

# round 10 SIDE A 2 item 2: lanes bow (Data.lane_x(lane, z)), so the lane needs the hero's z too. Kept for callers
# that pass x only (z = 0, mid map).
static func lane_of_x(x: float, z := 0.0) -> int:
	return Data.lane_of(Vector3(x, 0.0, z))

func _physics_process(delta: float) -> void:
	lane = Data.lane_of(global_position)
	if not alive:
		return
	# --- this tick's command (look first: the mouse used to turn the camera before the tick) ---
	var cmd := _next_command()
	last_cmd = cmd
	var pressed: int = cmd.buttons & ~_prev_buttons
	_prev_buttons = cmd.buttons
	yaw = cmd.yaw
	pitch = clampf(cmd.pitch, -1.25, 0.9)
	if spawn_safe_t > 0.0: spawn_safe_t = maxf(0.0, spawn_safe_t - delta)
	# --- regen / buffs ---
	if hp < max_hp:
		hp = min(max_hp, hp + regen * delta * (0.5 if in_combat() else 1.0))
	if _heal_t > 0.0:
		_heal_t -= delta
		heal(260.0 / 3.0 * delta)
	if _speed_buff_t > 0.0:
		_speed_buff_t -= delta
		if _speed_buff_t <= 0.0:
			_speed_buff = 1.0
	if _overclock_t > 0.0: _overclock_t -= delta
	if _capacitor_t > 0.0: _capacitor_t -= delta
	_combat_t += delta
	_since_dash += delta
	if stamina < stamina_max:
		stamina = min(float(stamina_max), stamina + delta / STAMINA_REGEN)
	# --- cooldowns ---
	for i in 4:
		if ab_cd[i] > 0.0:
			ab_cd[i] = max(0.0, ab_cd[i] - delta)
	for k in item_cd.keys():
		item_cd[k] = max(0.0, item_cd[k] - delta)
	# round 3 (spec MAIN 2e) recoil recovery + bloom reset ([design] numbers, ruler lines; no footage count yet)
	_since_shot += delta
	if _since_shot > BLOOM_RESET and _burst > 0:
		_burst = 0
		bloom_deg = rad_to_deg(gun_spread); crosshair_gap_px = 0.0
	if _recoil > 0.0:
		var r := minf(_recoil, deg_to_rad(RECOIL_RECOVER_SABLE if hero_id == "sable" else RECOIL_RECOVER_VESS) * delta)
		pitch = clampf(pitch - r, -1.25, 0.9)
		_recoil -= r
	if _fire_cd > 0.0:
		_fire_cd -= delta
	# --- camera rig ---
	# round 3 fix: the body below already turns by yaw and cam_yaw is its child, so the old cam_yaw.rotation.y = yaw
	# turned the camera by 2x yaw (the body faced half-way to where you aimed; demo/bot aim landed 0.25 rad off)
	cam_yaw.rotation.y = 0.0
	cam_pitch.rotation.x = pitch
	_cam_low = lerp(_cam_low, -0.55 if _sliding else 0.0, delta * 10.0)
	cam_yaw.position.y = CAM_PIVOT_Y + _cam_low
	_resolve_cam_collision()
	rotation.y = yaw          # body faces camera yaw (strafe controller)
	cam.h_offset = Juice.shake_offset().x
	cam.v_offset = Juice.shake_offset().y

	# --- input ---
	var wish := Vector3.ZERO
	var do_dash := false
	var do_jump := false
	var hold_slide := false
	var fwd_in := 0.0
	var fwd := -cam_yaw.global_basis.z
	fwd.y = 0; fwd = fwd.normalized()
	var right := cam_yaw.global_basis.x
	right.y = 0; right = right.normalized()
	wish = (right * cmd.move.x + fwd * cmd.move.y)
	if wish.length() > 1.0: wish = wish.normalized()
	fwd_in = cmd.move.y
	do_dash = (pressed & HeroCommand.DASH) != 0
	do_jump = (pressed & HeroCommand.JUMP) != 0
	hold_slide = cmd.held(HeroCommand.SLIDE)
	var on_floor := is_on_floor()
	if on_floor: _air_jumps = 0
	# --- round 11 SIDE A 2: lane rails ---
	rail_hurt_t += delta
	if rail_lock_t > 0.0: rail_lock_t = maxf(0.0, rail_lock_t - delta)
	if _qa_rail:   # fixed view only (the demo autopilot never rides in play)
		do_jump = false
		_qa_rail_t += delta
		if not riding and rail_rides == 0 and _qa_rail_t > 1.0: _qa_rail_mount()
	if riding and do_jump:
		rail_off("jump")
		do_jump = false
	elif not riding and do_jump and on_floor:
		var near := rail_near()
		if near.size() > 0 and rail_can_mount() and rail_on(near[0], near[1]):
			do_jump = false
	rail_hint = not riding and alive and not bot_mode and rail_near().size() > 0
	if riding:
		do_dash = false; hold_slide = false; wish = Vector3.ZERO; _sliding = false

	# --- dash (stamina) ---
	if do_dash and _dash_t <= 0.0 and stamina >= 1.0:
		stamina -= 1.0
		_dash_t = DASH_TIME
		_since_dash = 0.0
		_dash_dir = wish if wish.length() > 0.1 else -global_basis.z
		_dash_dir.y = 0; _dash_dir = _dash_dir.normalized()
		Audio.play("dash", -10.0)
		Juice.shake(0.05)
	# --- slide (Ctrl while moving fast on the ground) ---
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if hold_slide and on_floor and not _sliding and hspeed > SLIDE_MIN_SPEED:
		_sliding = true
		_slide_t = 0.0
		var hv := Vector3(velocity.x, 0, velocity.z).normalized()
		velocity.x += hv.x * SLIDE_BOOST
		velocity.z += hv.z * SLIDE_BOOST
		Audio.play("slide", -12.0)
	if _sliding:
		_slide_t += delta
		if not hold_slide or hspeed < 2.5 or _slide_t > 1.6 or not on_floor:
			_sliding = false
	_col.shape.height = 1.1 if _sliding else 1.85
	_col.position.y = 0.55 if _sliding else 0.925

	# --- ground speed ---
	sprinting = not in_combat() and fwd_in > 0.1 and not _sliding
	var spd := move_speed * _speed_buff
	if sprinting: spd += OOC_SPRINT_ADD
	var target := wish * spd
	if _dash_t > 0.0:
		_dash_t -= delta
		velocity.x = _dash_dir.x * DASH_SPEED
		velocity.z = _dash_dir.z * DASH_SPEED
	elif _sliding:
		velocity.x = move_toward(velocity.x, 0, SLIDE_FRICTION * delta)
		velocity.z = move_toward(velocity.z, 0, SLIDE_FRICTION * delta)
		# a little steering while sliding
		velocity.x += wish.x * 4.0 * delta
		velocity.z += wish.z * 4.0 * delta
	else:
		var a := (ACCEL if wish.length() > 0.01 else DECEL) * (1.0 if on_floor else AIR_CONTROL)
		# keep momentum above walk speed in the air (dash-jumps carry)
		if not on_floor and hspeed > spd and wish.length() > 0.01:
			a *= 0.15
		velocity.x = move_toward(velocity.x, target.x, a * delta)
		velocity.z = move_toward(velocity.z, target.z, a * delta)
	# --- jump / double jump / dash-jump ---
	if do_jump:
		if on_floor or _sliding:
			velocity.y = JUMP_V
			if _since_dash < DASHJUMP_WINDOW:
				# dash-jump: long, low leap that keeps the dash speed
				var d := _dash_dir if _dash_dir.length() > 0.1 else -global_basis.z
				velocity.x = d.x * DASH_SPEED * 0.95
				velocity.z = d.z * DASH_SPEED * 0.95
				velocity.y = JUMP_V * 0.8
				_dash_t = 0.0
			_sliding = false
			pass  # jump sound: audio.gd observes jumps (round 3)
		elif _air_jumps < 1 and stamina >= 1.0:
			stamina -= 1.0
			_air_jumps += 1
			velocity.y = JUMP_V * 0.9
			pass  # double-jump sound: audio.gd (jump at pitch 1.15)
	if not on_floor:
		velocity.y -= GRAVITY * delta
	# fov kick on sprint / dash
	var tfov := fov_base + (5.0 if sprinting else 0.0) + (6.0 if _dash_t > 0.0 else 0.0)
	cam.fov = lerp(cam.fov, tfov, delta * 8.0)
	if riding:
		_rail_step(delta)          # on the cable: position from the rail, no slide (the cable has no collider)
		sprinting = false
	else:
		move_and_slide()
	if model:
		model.aim_pitch = pitch
		model.aim_target = aim_point(60.0)
		model.aim_on = alive and not sprinting     # out-of-combat sprint lowers the gun
		model.reload_p = reload_progress()
		model.low_ready = alive and (_dash_t > 0.0 or (sprinting and not is_on_floor()))   # dash / sprint-jump: gun down, arms in
		model.locomotion(Vector2(velocity.x, velocity.z).length(), is_on_floor(), _sliding, move_speed + 0.8, _fire_cd > 0.0, _dash_t > 0.0)

	# --- firing / reload ---
	if _reloading:
		_reload_t -= delta
		if _reload_t <= 0.0:
			_reloading = false
			ammo = gun_mag
			emit_signal("stats_changed")
	# round 5 (spec SIDE A 2 item 2, QA 4 bug 2): an empty magazine reloads by itself, fire held or not
	if alive and ammo <= 0 and not _reloading:
		start_reload()
	var firing := cmd.held(HeroCommand.FIRE)
	if firing and alive and not _sliding:
		_try_fire()
	if (pressed & HeroCommand.RELOAD) != 0:
		start_reload()
	var alt := cmd.held(HeroCommand.ALT)
	for i in 4:
		if (pressed & HeroCommand.AB[i]) != 0:
			if alt: upgrade_ability(i)
			else: try_ability(i)
	for k in 3:
		if (pressed & HeroCommand.ITEM[k]) != 0:
			use_active(k)

func cam_offset() -> Vector3:
	return Vector3(CAM_SHOULDER, CAM_UP + CAM_UP_PER_RAD * maxf(pitch, 0.0), cam_dist)

func _resolve_cam_collision() -> void:
	var from := cam_pitch.global_position
	var off := cam_offset()
	var desired := cam_pitch.to_global(off)
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, desired, WORLD)
	var hit := sp.intersect_ray(q)
	if hit:
		var d := from.distance_to(hit.position) - 0.25
		# round 4 (QA 2/3 S2): never closer than CAM_MIN_HEAD to the head (round 3 allowed 0.2 x = 0.33 m: the
		# camera sat on the hood); a wall nearer than that is seen from inside (its back faces are culled)
		var t_min := clampf(CAM_MIN_HEAD / off.length(), 0.2, 1.0)
		var t := clampf(d / from.distance_to(desired), t_min, 1.0)
		cam.position = Vector3(off.x * t, off.y, off.z * t)
	else:
		cam.position = off
	_set_hero_fade(cam.global_position.distance_to(from) < CAM_FADE_HEAD)
	_fade_line()

# hero at 30 % when the camera is very close (per-instance transparency works for every material incl. shaders)
func _set_hero_fade(on: bool) -> void:
	if on == _faded or model == null:
		return
	_faded = on
	if _fade_meshes.is_empty() or not is_instance_valid(_fade_meshes[0]):
		_fade_meshes = model.find_children("*", "GeometryInstance3D", true, false)
	for g in _fade_meshes:
		if is_instance_valid(g):
			(g as GeometryInstance3D).transparency = 0.7 if on else 0.0

# round 5 (spec SIDE A 2 item 3, Interface 3; V7: an allied grunt covered the lower left of the frame): every unit
# nearer to the camera than the hero fades to 25 % when it stands within 1 m of the camera->chest line or, judged by
# its size on screen, would cover more than 2 % of the frame. Checked 20 times a second; restored as soon as it leaves.
# Real game: allies and minions between the over-shoulder camera and the hero go see-through (IGN_FhJDzbVRSgE lane
# fights: minions crossing in front of the camera are drawn faint).
const LINE_FADE_A := 0.25
const LINE_FADE_R := 1.0
const LINE_FADE_COVER := 0.02
var _line_faded := {}      # instance id -> faded node (has set_fade)
var _line_t := 0.0
func _fade_line(force := false) -> void:
	_line_t -= get_physics_process_delta_time()
	if _line_t > 0.0 and not force: return
	_line_t = 0.05
	if cam == null or not cam.is_inside_tree(): return
	var now := {}
	if cam.current:
		var cp := cam.global_position
		var chest := global_position + Vector3(0, 1.2, 0)
		var fwd := -cam.global_basis.z
		var hero_d := (chest - cp).dot(fwd)
		var seg := chest - cp
		var th := tan(deg_to_rad(cam.fov) * 0.5)
		var vs := get_viewport().get_visible_rect().size
		var aspect := vs.x / maxf(vs.y, 1.0)
		var wide := Rect2(-vs * 0.2, vs * 1.4)
		for u in get_tree().get_nodes_in_group("unit"):
			if u == self or not is_instance_valid(u) or not (u is Node3D): continue
			var tgt = u if u.has_method("set_fade") else u.get("model")
			if tgt == null or not (tgt is Object) or not tgt.has_method("set_fade"): continue
			var up: Vector3 = (u as Node3D).global_position + Vector3(0, 0.9, 0)
			var d := (up - cp).dot(fwd)
			if d <= 0.05 or d >= hero_d - 0.3: continue
			var k := clampf((up - cp).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
			var fade := (cp + seg * k).distance_to(up) < LINE_FADE_R
			if not fade:
				var hh := 1.8 / (2.0 * d * th)
				var ww := 0.7 / (2.0 * d * th * aspect)
				fade = hh * ww > LINE_FADE_COVER and wide.has_point(cam.unproject_position(up))
			if fade: now[tgt.get_instance_id()] = tgt
	for id in _line_faded:
		if not now.has(id) and is_instance_valid(_line_faded[id]): _line_faded[id].set_fade(1.0)
	for id in now: now[id].set_fade(LINE_FADE_A)
	_line_faded = now

func line_faded_count() -> int:
	return _line_faded.size()

func hero_faded() -> bool:
	return _faded

func start_reload() -> void:
	if _reloading or ammo == gun_mag:
		return
	_reloading = true
	_reload_t = gun_reload
	Audio.play("reload", -8.0)
	# round 3 (spec MAIN 2f): the reload clip now plays on the upper body through the aim modifier (char_model.reload_p)

func reload_progress() -> float:
	return 1.0 - clampf(_reload_t / gun_reload, 0.0, 1.0) if _reloading else -1.0

func _try_fire() -> void:
	if _reloading or _fire_cd > 0.0 or not alive:
		return
	if ammo <= 0:
		start_reload()
		return
	var rate := gun_fire_rate * (1.6 if _overclock_t > 0.0 else 1.0) * (1.4 if _capacitor_t > 0.0 else 1.0)
	_fire_cd = 1.0 / rate
	ammo -= 1
	spawn_safe_t = 0.0   # round 7: the first shot ends respawn protection
	if ammo <= 0:
		start_reload.call_deferred()   # after this last shot is fired (spec SIDE A 2 item 2)
	_combat_t = 0.0
	emit_signal("stats_changed")
	Audio.play("shoot_heavy" if hero_id == "sable" else "shoot", -8.0, Data.fx_rng.randf_range(0.95, 1.05))
	# round 3 (spec MAIN 2b): 0.05 s flash at the muzzle, light 2.2 -> 0.9 energy and 5 -> 3 m range (V2 bleached)
	if model and model.muzzle_tip:
		muzzle_light.global_position = model.muzzle_tip.global_position
	muzzle_light.light_energy = 0.9
	var tw := create_tween()
	tw.tween_property(muzzle_light, "light_energy", 0.0, 0.05)
	Juice.shake(0.10 if hero_id == "sable" else 0.05)
	var bloom_mult := 1.0
	if hero_id != "sable":
		bloom_mult = 1.0 + (BLOOM_MAX_MULT - 1.0) * float(mini(_burst, BLOOM_SHOTS - 1)) / float(BLOOM_SHOTS - 1)   # shot 1 = 0.8, shot 10 = 2.4 deg
	var spread := gun_spread * bloom_mult
	bloom_deg = rad_to_deg(spread)
	crosshair_gap_px = GAP_PX_PER_DEG * rad_to_deg(spread - gun_spread)
	_burst += 1
	_since_shot = 0.0
	var origin := cam.global_position
	var dir := -cam.global_basis.z
	dir = dir.rotated(Vector3.UP, Data.rng.randf_range(-spread, spread))
	dir = dir.rotated(cam.global_basis.x, Data.rng.randf_range(-spread, spread))
	# the kick lands after this shot's ray (the first shot goes where you aimed)
	var kick := deg_to_rad(RECOIL_UP_SABLE if hero_id == "sable" else RECOIL_UP_VESS)
	pitch = clampf(pitch + kick, -1.25, 0.9)
	_recoil += kick
	if hero_id != "sable":
		yaw += deg_to_rad(Data.rng.randf_range(-RECOIL_YAW_VESS, RECOIL_YAW_VESS))
	var to := origin + dir * gun_range
	var hit := _ray(origin, to)
	var endp := to
	if hit:
		endp = hit.position
		var col = hit.collider
		if col and col.is_in_group("orb"):
			col.secure(self)
			_hitmark(false)
		elif col and col.is_in_group("unit") and col.has_method("take_damage"):
			if col.get("team") != team:
				var was_alive: bool = col.get("alive") != false
				var crit: bool = col.is_in_group("hero") or col.is_in_group("creep")
				crit = crit and hit.position.y > (col.global_position.y + (1.45 if col.is_in_group("hero") else 1.0))
				var dmg := gun_damage * (crit_mult if crit else 1.0)
				Juice.by_player = true
				# round 10 SIDE A 1: an objective learns where the shooter stands (phase-2 Keystone ring tests the shooter)
				deal_hit(col, dmg, crit, hit.position, global_position)
				damage_dealt += dmg
				if _capacitor_t > 0.0:
					var bonus := 22.0 * arcane * ab_power(2)
					deal_hit(col, bonus, false, hit.position, global_position)
					damage_dealt += bonus
					_spark(hit.position)
				Juice.by_player = false
				if lifesteal > 0.0:
					heal(dmg * lifesteal)
				# MAIN 2c: kill marker when this shot (or its Capacitor bonus) took the target from alive to dead
				_hitmark(crit, was_alive and is_instance_valid(col) and col.get("alive") == false)
				# round 5 (spec SIDE A 1d): kill confirm only when this shot was the last hit on a hero
				_confirm_kill(col, was_alive)
	var from := model.muzzle_tip.global_position if model and model.muzzle_tip else muzzle.global_position
	_tracer(from, endp, Color(0.6, 0.95, 1.0) if hero_id == "sable" else Color(1.0, 0.85, 0.5))

func _ray(origin: Vector3, to: Vector3) -> Dictionary:
	var sp := get_world_3d().direct_space_state
	var exclude := [get_rid()]
	for u in get_tree().get_nodes_in_group("unit"):
		if is_instance_valid(u) and u != self and u.get("team") == team and u.has_method("get_rid"):
			exclude.append(u.get_rid())
	var q := PhysicsRayQueryParameters3D.create(origin, to, WORLD | UNIT | ORB)
	q.collide_with_areas = true   # shard orbs are Area3Ds on their own layer ORB (QA 2 bug 3: shots went through them);
	q.exclude = exclude           # no other Area3D exists in the game, and the mask only takes WORLD | UNIT | ORB
	return sp.intersect_ray(q)

func _hitmark(crit: bool, kill := false) -> void:
	var m = get_node_or_null("/root/Main")
	if m: m.hud_hitmark(crit, kill)

func _tracer(a: Vector3, b: Vector3, _c: Color) -> void:
	# round 3 (spec MAIN 2a): a 6 m streak flying at 180 m/s (scripts/tracer.gd), hero colours core -> tail
	var tr = preload("res://scripts/tracer.gd").new()
	get_tree().current_scene.add_child(tr)
	if hero_id == "sable" and _capacitor_t > 0.0:
		# Capacitor (spec SIDE A 1b): charged shots draw a deeper electric-blue streak, 40 % wider
		tr.setup(a, b, Color("#9FE0FF"), Color("#2F6BFF"), cam, tr.LEN, 1.4)
	elif hero_id == "sable":
		tr.setup(a, b, Color("#BFF3FF"), Color("#3FA9FF"), cam)
	else:
		tr.setup(a, b, Color("#FFB04A"), Color("#FF5A1E"), cam)
	_muzzle_flash(a, Color("#3FA9FF") if hero_id == "sable" else Color("#FF8A2A"))

static var _flash_tex: ImageTexture = null

# round 4 (spec SIDE A 1c): a 4-point star 0.35 m, hero colour at HDR energy 4 (blooms), 0.07 s.
# Real game: a muzzle flare on nearly every firing frame (IGN_FhJDzbVRSgE @ 2:40). The light stays as in round 3.
const FLASH_SIZE := 0.35
const FLASH_TIME := 0.07
const FLASH_ENERGY := 4.0
static var flashes_live := 0

static func _star_tex() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			# two crossed thin rays + a round core, fading to 0 at the edge
			var ray := maxf(exp(-absf(v) * 22.0) * (1.0 - absf(u)), exp(-absf(u) * 22.0) * (1.0 - absf(v)))
			var core := clampf(1.0 - r / 0.38, 0.0, 1.0)
			var a := clampf(maxf(ray, core * core), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)

func _muzzle_flash(at: Vector3, c: Color) -> void:
	if _flash_tex == null:
		_flash_tex = _star_tex()
	var fl := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(FLASH_SIZE, FLASH_SIZE)
	fl.mesh = q
	fl.name = "MuzzleFlash"
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _flash_tex
	var hc := c.lerp(Color(1, 1, 1), 0.25)
	m.albedo_color = Color(hc.r * FLASH_ENERGY, hc.g * FLASH_ENERGY, hc.b * FLASH_ENERGY, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = false
	fl.material_override = m
	get_tree().current_scene.add_child(fl)
	fl.global_position = at
	fl.rotation.z = fposmod(at.x * 7.13 + at.z * 3.71, TAU)   # no RNG draw: Data.rng stays as in round 3 (demo repeats)
	flashes_live += 1
	fl.tree_exiting.connect(func(): flashes_live = maxi(flashes_live - 1, 0))
	var tw := fl.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, FLASH_TIME).set_ease(Tween.EASE_IN)
	tw.tween_callback(fl.queue_free)

func _spark(_p: Vector3) -> void:
	pass   # was a "0" damage number used as a spark; the bonus damage number already shows the hit

# ---------- ability upgrades ----------
func ab_power(i: int) -> float:
	var l: int = ab_level[i]
	return 1.0 + (0.3 if l >= 1 else 0.0) + (0.6 if l >= 3 else 0.0)

func ab_cd_mult(i: int) -> float:
	return 0.75 if ab_level[i] >= 2 else 1.0

func upgrade_cost(i: int) -> int:
	return Data.AP_COST[ab_level[i]] if ab_level[i] < 3 else 999

func upgrade_ability(i: int) -> bool:
	# round 6 (QA 5 bug 1, S3): no ability point on a locked ability (the quiet "locked" tick, as a refused cast)
	if not ability_unlocked(i):
		Audio.play_ui("ui", -14.0, 0.7)
		return false
	if ab_level[i] >= 3 or ap < upgrade_cost(i):
		return false
	ap -= upgrade_cost(i)
	ab_level[i] += 1
	Audio.play("upgrade", -6.0)
	emit_signal("stats_changed")
	return true

func _check_ap() -> void:
	var got := 0
	while ap_earned < Data.AP_THRESHOLDS.size() and shards_earned >= Data.AP_THRESHOLDS[ap_earned]:
		ap_earned += 1
		ap += 1
		got += 1
	if got > 0:
		emit_signal("ap_gained", got)

# ---------- abilities ----------
# round 5 (spec SIDE A 2 item 1, QA 4 bug 5; Interface 2 for MAIN's HUD lock): ability i unlocks after this many
# shards earned AFTER the start grant. Real game: a hero starts with one ability and unlocks the rest from souls
# (deadlock.wiki: abilities unlock at soul thresholds). --demo / --selftest / --ruler / --bench / --hudcheck: all open.
const UNLOCK_AT := [0, 400, 900, 1800]
var unlock_all := false

func ability_unlocked(i: int) -> bool:
	if unlock_all: return true
	return maxi(0, shards_earned - Data.SHARD_START) >= UNLOCK_AT[clampi(i, 0, 3)]

var ability_unlock_at: Array = UNLOCK_AT   # hud.gd reads this for the "unlocks at N" label

# spec SIDE A 1d: called where the player's shot is credited; true (and the sound) only for a last hit on a hero
func _confirm_kill(col: Object, was_alive: bool) -> bool:
	if was_alive and is_instance_valid(col) and col.get("alive") == false and col.is_in_group("hero"):
		Audio.kill_confirm()
		return true
	return false

func try_ability(i: int) -> bool:
	if not alive or ab_cd[i] > 0.0:
		return false
	if not ability_unlocked(i):
		Audio.play_ui("ui", -14.0, 0.7)
		return false
	ab_cd[i] = ab_max[i] * (1.0 - cdr) * ab_cd_mult(i)
	_combat_t = 0.0
	spawn_safe_t = 0.0   # round 7: the first cast ends respawn protection
	if model: model.one_shot("Spell_Simple_Shoot", 0.35)
	if hero_id == "sable":
		match i:
			0: _ab_arcstep()
			1: _ab_chain()
			2: _ab_capacitor()
			3: _ab_thunder()
	else:
		match i:
			0: _ab_dash()
			1: _ab_bloom()
			2: _ab_ward()
			3: _ab_ult()
	emit_signal("stats_changed")
	return true

func aim_point(dist: float) -> Vector3:
	var origin := cam.global_position
	var dir := -cam.global_basis.z
	var to := origin + dir * dist
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, to, WORLD | UNIT)
	q.exclude = [get_rid()]
	var hit := sp.intersect_ray(q)
	return hit.position if hit else to

func enemies_near(p: Vector3, r: float) -> Array:
	var out := []
	for u in get_tree().get_nodes_in_group("unit"):
		if u == self or not is_instance_valid(u): continue
		if u.get("team") == team or u.get("alive") == false: continue
		if u.is_in_group("tower"): continue
		if p.distance_to(u.global_position) < r and u.has_method("take_damage"):
			out.append(u)
	return out

# round 10 SIDE A 1: every hit this hero lands goes through here. A target with hero_damage() (objectives) gets the
# shooter's position: the hero's own for the gun and melee-range abilities, the owner's position at fire time for a
# projectile (projectile.gd src_pos), the owner's current position for a fire patch (fire_patch.gd).
func deal_hit(u, amount: float, crit: bool, hit_pos: Vector3, src: Vector3) -> void:
	if u.has_method("hero_damage"):
		u.hero_damage(amount, team, src, crit, hit_pos)
	else:
		u.take_damage(amount, team, crit, hit_pos)

func arcane_hit(u, amount: float, crit := false, src := Vector3.INF) -> void:
	Juice.by_player = true
	deal_hit(u, amount, crit, u.global_position + Vector3(0, 1, 0), global_position if src == Vector3.INF else src)
	damage_dealt += amount
	Juice.by_player = false
	if arcane_lifesteal > 0.0: heal(amount * arcane_lifesteal)

# round 5 (spec SIDE A 1b/1c): every cast goes through scripts/ability_fx.gd (effect + the ability's own voice), the
# same path the bot heroes use; the old shared "zap"/"ability"/"ult" sounds are gone from here.
const FX := preload("res://scripts/ability_fx.gd")

func _fx_col() -> Color:
	return Data.hero(hero_id).color

# --- Vess ---
func _ab_dash() -> void:
	var fwd := -global_basis.z
	fwd.y = 0; fwd = fwd.normalized()
	var far := 1.35 if ab_level[0] >= 3 else 1.0
	FX.cast("emberdash", self, global_position, global_position + fwd * 10.0 * far, _fx_col())
	velocity = fwd * 26.0 * far
	velocity.y = 4.0
	Juice.shake(0.12)
	var life := 5.0 if ab_level[0] >= 3 else 2.5
	for k in 5:
		var pos := global_position + fwd * (2.0 + k * 2.0) * far
		get_tree().create_timer(k * 0.05).timeout.connect(func():
			_spawn_fire_patch(pos, 2.2, 22.0 * arcane * ab_power(0), life))

func _ab_bloom() -> void:
	var tgt := aim_point(45.0)
	var proj = preload("res://scripts/projectile.gd").new()
	proj.trail = true
	get_tree().current_scene.add_child(proj)
	var from := muzzle.global_position
	proj.setup(from, (tgt - from).normalized(), team, 0.0, 34.0, Color(1.0,0.5,0.2), true)
	proj.by_player = true
	proj.src_pos = global_position   # round 10 SIDE A 1: the owner's position at fire time
	FX.cast("cinderbloom", self, from, tgt, _fx_col())
	var r := 3.4 * (1.6 if ab_level[1] >= 3 else 1.0)
	var dmg := 90.0 * arcane * ab_power(1)
	proj.on_impact = func(pos):
		for u in enemies_near(pos, r):
			arcane_hit(u, dmg, true)
		_spawn_fire_patch(pos, r, dmg * 0.25, 2.0)   # burn: 25% of the burst per second for 2 s
		Juice.shake(0.1)
		FX.hit("cinderbloom", pos, _fx_col(), self)
		Audio.play("ab_pyreclaim", -12.0, 1.6)

func _ab_ward() -> void:
	FX.cast("ashward", self, global_position, global_position, _fx_col())
	var s := 220.0 * arcane * ab_power(2)
	shield += s
	if ab_level[2] >= 3: heal(s * 0.4)
	_speed_buff = 1.4
	_speed_buff_t = 4.0
	Juice.flash(Color(0.4,0.8,1.0), 0.25)
	emit_signal("stats_changed")

func _ab_ult() -> void:
	FX.cast("pyreclaim", self, global_position, global_position, _fx_col())
	Juice.shake(0.7)
	Juice.flash(Color(1.0,0.55,0.2), 0.5)
	Juice.hitstop(0.08)
	var dmg := 260.0 * arcane * ab_power(3)
	if ab_level[3] >= 3: _spawn_fire_patch(global_position, 7.5, dmg * 0.2, 4.0)
	else: _spawn_fire_patch(global_position, 6.0, 0.0, 2.5)   # round 3 (MAIN 3): the eruption stays visible ~2.5 s (scorch ring, no damage)
	for u in enemies_near(global_position, 8.0):
		arcane_hit(u, dmg, true)
		if u is CharacterBody3D:
			var away = (u.global_position - global_position).normalized()
			u.velocity += away * 14.0 + Vector3.UP * 5.0

# --- Sable ---
func _ab_arcstep() -> void:
	var dist := 18.0 if ab_level[0] >= 3 else 9.0
	var fwd := -cam.global_basis.z
	fwd.y = clampf(fwd.y, -0.2, 0.35)
	fwd = fwd.normalized()
	var from := global_position + Vector3(0, 1.0, 0)
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * dist, WORLD)
	var hit := sp.intersect_ray(q)
	var dest: Vector3 = (hit.position - fwd * 0.8) if hit else (from + fwd * dist)
	FX.cast("arcstep", self, from, dest, _fx_col())
	global_position = dest - Vector3(0, 1.0, 0)
	velocity = Vector3(fwd.x, 0.15, fwd.z) * 6.0
	Juice.flash(Color(0.5, 0.9, 1.0), 0.15)
	for u in enemies_near(global_position, 4.0):
		arcane_hit(u, 70.0 * arcane * ab_power(0))

func _ab_chain() -> void:
	var jumps := 7 if ab_level[1] >= 3 else 4
	var dmg := 85.0 * arcane * ab_power(1)
	var origin := cam.global_position
	var hit := _ray(origin, origin - cam.global_basis.z * 50.0)
	var first = null
	if hit and hit.collider and hit.collider.is_in_group("unit") and hit.collider.get("team") != team:
		first = hit.collider
	else:
		# nearest enemy to the aim line within 6 m of the aim point
		var ap3 := aim_point(40.0)
		var best := 6.0
		for u in enemies_near(ap3, 6.0):
			var d := ap3.distance_to(u.global_position)
			if d < best: best = d; first = u
	var src := muzzle.global_position
	if first == null:
		FX.cast("chainspark", self, src, aim_point(40.0), _fx_col())
		return
	var done := []
	var cur = first
	for k in jumps:
		if cur == null: break
		var dst: Vector3 = cur.global_position + Vector3(0, 1.0, 0)
		if k == 0:
			FX.cast("chainspark", self, src, dst, _fx_col())
		else:
			FX.bolt(self, "chainspark", src, dst, _fx_col(), 1.3, 0.0, 0.25)
			FX.hit("chainspark", dst, _fx_col(), self)
		arcane_hit(cur, dmg * pow(0.9, k))
		done.append(cur)
		src = cur.global_position + Vector3(0, 1.0, 0)
		var nxt = null
		var bd := 7.0
		for u in enemies_near(cur.global_position, 7.0):
			if u in done: continue
			var d: float = cur.global_position.distance_to(u.global_position)
			if d < bd: bd = d; nxt = u
		cur = nxt

func _ab_capacitor() -> void:
	_capacitor_t = 8.0 if ab_level[2] >= 3 else 5.0
	FX.cast("capacitor", self, global_position, global_position, _fx_col())
	Juice.flash(Color(0.5, 0.9, 1.0), 0.2)

func _ab_thunder() -> void:
	Juice.flash(Color(0.6, 0.85, 1.0), 0.4)
	var center := aim_point(60.0)
	FX.cast("thunderhead", self, global_position, center, _fx_col())
	var r := 14.0 * (1.5 if ab_level[3] >= 3 else 1.0)
	var dmg := 70.0 * arcane * ab_power(3)
	for k in 6:
		get_tree().create_timer(0.6 + k * 0.35).timeout.connect(func():
			if not is_instance_valid(self): return
			Juice.shake(0.25)
			Audio.play("ab_arcstep", -9.0, Data.fx_rng.randf_range(0.6, 0.8))
			for u in enemies_near(center, r):
				_zap_line(u.global_position + Vector3(0, 12, 0), u.global_position)
				arcane_hit(u, dmg))

func _zap_line(a: Vector3, b: Vector3) -> void:
	# round 3 (spec MAIN 3): Sable's bolts were a 1 px line strip for 0.25 s (gone from every capture). Now a jagged
	# camera-facing ribbon: halo #3FA9FF 16 cm at 45 %, core #BFF3FF 5 cm, 0.35 s fade, a short blue light where it strikes
	var im := MeshInstance3D.new()
	var st := ImmediateMesh.new()
	im.mesh = st
	im.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var n := clampi(int(a.distance_to(b) / 1.2), 4, 24)
	var pts: Array[Vector3] = []
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		if i > 0 and i < n:
			p += Vector3(Data.fx_rng.randf_range(-0.3, 0.3), Data.fx_rng.randf_range(-0.3, 0.3), Data.fx_rng.randf_range(-0.3, 0.3))
		pts.append(p)
	var eye: Vector3 = cam.global_position if cam else a + Vector3(0, 0, 5)
	st.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for layer in [[0.08, Color(0.247, 0.663, 1.0, 0.45)], [0.025, Color(0.749, 0.953, 1.0, 1.0)]]:
		var hw: float = layer[0]
		var c: Color = layer[1]
		for i in n:
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[i + 1]
			var side := (p1 - p0).cross(eye - p0)
			side = side.normalized() * hw if side.length() > 0.0001 else Vector3.UP * hw
			for v in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
				st.surface_set_color(c)
				st.surface_add_vertex(v)
	st.surface_end()
	get_tree().current_scene.add_child(im)
	var lt := OmniLight3D.new()
	lt.light_color = Color("#8FD8FF")
	lt.light_energy = 1.2
	lt.omni_range = 4.0
	im.add_child(lt)
	lt.global_position = b
	var tw := im.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.tween_property(lt, "light_energy", 0.0, 0.2)
	tw.chain().tween_callback(im.queue_free)

func _spawn_fire_patch(pos: Vector3, radius: float, dps: float, life: float) -> void:
	var patch = preload("res://scripts/fire_patch.gd").new()
	get_tree().current_scene.add_child(patch)
	patch.setup(pos, radius, dps, life, team)
	patch.by_player = true
	patch.owner_hero = self   # round 10 SIDE A 1: an objective in the patch learns where its owner stands

# ---------- item actives ----------
func actives() -> Array:
	var out := []
	for it in items_owned:
		if it.has("active"): out.append(it)
	return out

func use_active(slot: int) -> bool:
	var acts := actives()
	if slot >= acts.size() or not alive: return false
	var it: Dictionary = acts[slot]
	if item_cd.get(it.id, 0.0) > 0.0: return false
	item_cd[it.id] = it.active.cd
	match it.active.kind:
		"heal":
			_heal_t = 3.0
			Audio.play("item_active", -6.0, 0.9)
		"blink":
			var fwd := -global_basis.z
			var from := global_position + Vector3(0, 1, 0)
			var sp := get_world_3d().direct_space_state
			var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + fwd * 10.0, WORLD))
			global_position = ((hit.position - fwd * 0.8) if hit else (from + fwd * 10.0)) - Vector3(0, 1, 0)
			Audio.play("item_active", -6.0, 1.2)
		"pulse":
			Juice.flash(Color(0.75, 0.55, 1.0), 0.2)
			Audio.play("item_active", -5.0, 0.8)
			for u in enemies_near(global_position, 6.0):
				arcane_hit(u, 160.0 * arcane)
		"overclock":
			_overclock_t = 5.0
			Audio.play("item_active", -6.0, 1.05)
	emit_signal("stats_changed")
	return true

# ---------- damage ----------
func take_damage(amount: float, from_team: int, crit := false, hit_pos := Vector3.ZERO) -> void:
	if not alive or from_team == team:
		return
	if spawn_safe_t > 0.0:   # round 7 MAIN 1a item 3: 3 s after a respawn
		return
	if amount > 0.0: rail_hurt_t = 0.0
	if riding and amount >= 1.0:   # round 11 SIDE A 2: any damage >= 1 knocks the rider off
		rail_off("hit")
	amount *= (1.0 - dmg_reduction)
	_combat_t = 0.0
	if shield > 0.0:
		var absorbed = min(shield, amount)
		shield -= absorbed
		amount -= absorbed
	hp -= amount
	if bot_mode or not is_multiplayer_authority_view():
		Juice.damage_number(global_position + Vector3(0,1.9,0), amount, Color(1,0.4,0.4), crit)
	if not bot_mode:
		Juice.flash(Color(0.6,0,0), clampf(amount/160.0, 0.08, 0.4))
	emit_signal("stats_changed")
	if hp <= 0.0:
		_die(from_team)

func is_multiplayer_authority_view() -> bool:
	return cam != null and cam.current

func heal(a: float) -> void:
	hp = min(max_hp, hp + a)
	emit_signal("stats_changed")

func add_shards(v: int) -> void:
	shards += v
	shards_earned += v
	_check_ap()
	emit_signal("shards_changed", shards)

func _die(from_team: int) -> void:
	alive = false
	if riding: rail_off("death")
	deaths += 1
	Audio.play("death", -4.0)
	visible = false
	_sliding = false
	_death_cam()
	emit_signal("died")

var _death_tw: Tween
func _death_cam() -> void:
	# round 2: while dead the camera rises and pulls back to look down at where you fell, instead of
	# freezing on whatever the last aim was (often the floor). Shortened if a wall is behind.
	var back := 7.0
	var tilt := -0.75
	var from := cam_yaw.global_position
	var basis_t := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
	var desired := from + basis_t * Vector3(0, 0.6, back)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, desired, WORLD))
	if hit: back = maxf(1.5, back * (from.distance_to(hit.position) - 0.4) / from.distance_to(desired))
	if _death_tw: _death_tw.kill()
	_death_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_death_tw.tween_property(cam_pitch, "rotation:x", tilt, 0.9)
	_death_tw.tween_property(cam, "position", Vector3(0, 0.6, back), 0.9)

func respawn(at: Vector3) -> void:
	if _death_tw: _death_tw.kill()
	alive = true
	visible = true
	hp = max_hp
	shield = 0.0
	ammo = gun_mag
	stamina = stamina_max
	global_position = at
	velocity = Vector3.ZERO
	emit_signal("stats_changed")

var invest := {"Weapon": 0.0, "Vigor": 0.0, "Arcana": 0.0}   # round 6: current spending bonus per category

func apply_items() -> void:
	var h := Data.hero(hero_id)
	max_hp = h.max_health
	regen = h.health_regen
	move_speed = h.move_speed
	base_speed = h.move_speed
	gun_damage = h.gun_damage
	gun_fire_rate = h.gun_fire_rate
	gun_mag = h.gun_mag
	gun_reload = h.gun_reload
	gun_range = h.gun_range
	gun_spread = h.gun_spread
	stamina_max = h.stamina
	arcane = 1.0
	lifesteal = 0.0
	arcane_lifesteal = 0.0
	cdr = 0.0
	crit_mult = 1.6
	dmg_reduction = 0.0
	var dmg_pct := 0.0
	var fr_pct := 0.0
	var mag_pct := 0.0
	var rl_pct := 0.0
	for it in items_owned:
		var e = it.effect
		if e.has("gun_damage_pct"): dmg_pct += e.gun_damage_pct
		if e.has("fire_rate_pct"): fr_pct += e.fire_rate_pct
		if e.has("mag_pct"): mag_pct += e.mag_pct
		if e.has("reload_pct"): rl_pct += e.reload_pct
		if e.has("max_health_add"): max_hp += e.max_health_add
		if e.has("regen_add"): regen += e.regen_add
		if e.has("move_speed_add"): move_speed += e.move_speed_add
		if e.has("stamina_add"): stamina_max += int(e.stamina_add)
		if e.has("arcane_pct"): arcane += e.arcane_pct
		if e.has("lifesteal"): lifesteal += e.lifesteal
		if e.has("arcane_lifesteal"): arcane_lifesteal += e.arcane_lifesteal
		if e.has("cdr"): cdr += e.cdr
		if e.has("crit_add"): crit_mult += e.crit_add
		if e.has("damage_reduction"): dmg_reduction += e.damage_reduction
	# round 6 (spec SIDE A 1 item 4): spending bonus per category (Data.invest_bonus), gone at once when sold
	var spent: Dictionary = Data.spent_by_cat(items_owned)
	invest = {"Weapon": Data.invest_bonus("Weapon", spent.Weapon), "Vigor": Data.invest_bonus("Vigor", spent.Vigor),
		"Arcana": Data.invest_bonus("Arcana", spent.Arcana)}
	dmg_pct += invest.Weapon
	max_hp *= 1.0 + invest.Vigor
	arcane += invest.Arcana
	gun_damage *= (1.0 + dmg_pct)
	gun_fire_rate *= (1.0 + fr_pct)
	gun_mag = int(round(gun_mag * (1.0 + mag_pct)))
	gun_reload *= (1.0 + rl_pct)
	# round 10 SIDE A 1 item 3 (QA 9 S2): idol buffs survive a shop rebuild. Same numbers and order as
	# Breakable.give_idol (weapon x1.03 and move x1.015 per idol on the built stats, health +30, arcane +0.04), so the
	# four stats are equal before and after a purchase or a sale for any idol count.
	var ib: Dictionary = get_meta("idol_buffs", {})
	gun_damage *= pow(1.03, int(ib.get("weapon", 0)))
	max_hp += 30.0 * int(ib.get("health", 0))
	arcane += 0.04 * int(ib.get("arcane", 0))
	move_speed *= pow(1.015, int(ib.get("move", 0)))
	cdr = min(cdr, 0.6)
	dmg_reduction = min(dmg_reduction, 0.6)
	if alive:   # round 7 (QA 6 bug 3): buying or selling while dead no longer refills hp before the respawn
		hp = min(hp if hp > 0 else max_hp, max_hp)
	emit_signal("stats_changed")

func owns(id: String) -> bool:
	for it in items_owned:
		if it.id == id: return true
	return false

func buy_item(item: Dictionary) -> bool:
	if shards < item.cost or owns(item.id) or items_owned.size() >= Data.MAX_ITEMS:
		return false
	if item.has("active") and actives().size() >= Data.ACTIVE_KEYS.size():
		return false
	shards -= item.cost
	items_owned.append(item)
	apply_items()
	ammo = min(ammo, gun_mag)
	Audio.play("buy", -4.0, 1.0)
	emit_signal("shards_changed", shards)
	return true

func sell_item(item: Dictionary) -> void:
	if not owns(item.id): return
	for i in items_owned.size():
		if items_owned[i].id == item.id:
			items_owned.remove_at(i); break
	shards += int(item.cost * 0.5)
	apply_items()
	Audio.play("buy", -8.0, 0.8)   # round 7 AUDIO 4 item 3: selling sounds like buying, lower and quieter
	emit_signal("shards_changed", shards)

var respawn_timer := 0.0
func respawn_left() -> float:
	return max(0.0, respawn_timer)


# ---------------- round 11 SIDE A 2: lane rails (fixed tick only; HeroCommand only) ----------------
## [rail, arc length] of the closest own rail within RAIL_MOUNT_R (flat), or [].
func rail_near() -> Array:
	if not is_inside_tree(): return []
	var best: Array = []
	var bd := RAIL_MOUNT_R
	for r in get_tree().get_nodes_in_group("rail"):
		if not is_instance_valid(r) or int(r.team) != team: continue
		var c: Array = r.closest_flat(global_position)
		if float(c[1]) <= bd:
			bd = float(c[1])
			best = [r, float(c[0])]
	return best

## Everything but the distance: on the ground, alive, a player (the demo autopilot and bots do not ride this round),
## no damage taken for 3 s, the 3 s lock over.
func rail_can_mount() -> bool:
	return alive and not riding and not bot_mode and is_on_floor() and rail_lock_t <= 0.0 and rail_hurt_t >= RAIL_CLEAN

func rail_on(r: Node, s: float) -> bool:
	if s >= float(r.end_s(get_tree())) - 1.0: return false    # nothing left to ride before the enemy objective
	riding = true
	rail = r
	rail_s = s
	rail_rides += 1
	_rail_rise_t = 0.0
	_rail_from = global_position
	_sliding = false
	_dash_t = 0.0
	velocity = Vector3.ZERO
	return true

func rail_off(why: String) -> void:
	if not riding: return
	var d: Vector3 = rail.dir_at(rail_s) if is_instance_valid(rail) else -global_basis.z
	d.y = 0.0; d = d.normalized()
	var keep := RAIL_JUMP_KEEP if why == "jump" or why == "end" else RAIL_KNOCK_KEEP
	if why == "death": keep = 0.0
	velocity = Vector3(d.x * keep, 0.0, d.z * keep)
	riding = false
	rail = null
	rail_lock_t = RAIL_LOCK
	rail_last_off = why

## Where the rider's feet hang at arc length s.
func rail_hang_at(s: float) -> Vector3:
	return rail.point_at(s) - Vector3(0.0, RAIL_HANG, 0.0)

func _rail_step(delta: float) -> void:
	if not is_instance_valid(rail):
		riding = false
		return
	var prev := global_position
	if _rail_rise_t < RAIL_RISE:
		_rail_rise_t = minf(RAIL_RISE, _rail_rise_t + delta)
		var k := _rail_rise_t / RAIL_RISE
		global_position = _rail_from.lerp(rail_hang_at(rail_s), k * k * (3.0 - 2.0 * k))
	else:
		var lim: float = rail.end_s(get_tree())
		rail_s = minf(rail_s + RAIL_SPEED * delta, lim)
		global_position = rail_hang_at(rail_s)
		if rail_s >= lim - 0.001:
			velocity = (global_position - prev) / maxf(delta, 0.0001)
			rail_off("end")
			return
	velocity = (global_position - prev) / maxf(delta, 0.0001)

func _qa_rail_mount() -> void:
	for r in get_tree().get_nodes_in_group("rail"):
		if int(r.team) != team or int(r.lane) != 0: continue
		var c: Vector3 = r.point_at(6.0)
		var d: Vector3 = r.dir_at(6.0); d.y = 0.0
		var rt := d.normalized().cross(Vector3.UP)
		global_position = Vector3(c.x + rt.x * 2.0, 0.05, c.z + rt.z * 2.0)
		rail_on(r, 6.0)
		return
