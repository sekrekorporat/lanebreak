extends Node
# Feel ruler (round 2). Run: godot --headless --path . --fixed-fps 60 -- --ruler
# Measures the player controller and camera in the running game and prints one
# PASS/FAIL line per number, each with its source:
#   [wiki]    = deadlock.wiki / liquipedia text found by web search (not measured from footage)
#   [frames]  = evaluator's framing grid of reference frames (iter_01/evaldata/crops/framing_grid.jpg)
#   [design]  = our own value, no outside source yet (listed so changes are visible round to round)
# Exit code 0 when every line passes.

var m: Node
var p: Node
var lines: Array = []
var fails := 0

func _line(name: String, val: float, lo: float, hi: float, unit: String, src: String) -> void:
	var ok := val >= lo and val <= hi
	if not ok: fails += 1
	var s := "[ruler] %s %-34s %7.2f %-4s target %.2f..%.2f  %s" % ["PASS" if ok else "FAIL", name, val, unit, lo, hi, src]
	lines.append(s)
	print(s)

func _phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _reset(at: Vector3) -> void:
	p.velocity = Vector3.ZERO
	p.global_position = at
	p.want_move = Vector3.ZERO
	p.want_dash = false; p.want_jump = false; p.want_slide = false
	p.stamina = float(p.stamina_max)
	await _phys(20)

func run(main: Node) -> int:
	m = main
	p = m.player
	p.bot_mode = true
	p.want_fire = false
	var start: Vector3 = p.global_position + Vector3(0, 0.3, 0)
	var dir := Vector3(0, 0, -1)
	p.set_look(0.0, 0.0)
	# --- run speed (in combat, so no sprint) ---
	await _reset(start)
	p._combat_t = 0.0
	p.want_move = dir
	await _phys(60)
	var z0: float = p.global_position.z
	for i in 30:
		p._combat_t = 0.0
		await get_tree().physics_frame
	var run_v: float = absf(p.global_position.z - z0) / 0.5
	_line("run speed (in combat)", run_v, 6.2, 8.2, "m/s", "[wiki] hero base move speed 6.2-8.2, most 6.3-7.0")
	# --- out-of-combat sprint: delay and added speed ---
	await _reset(start)
	p._combat_t = 0.0
	p.want_move = dir
	var t_sprint := -1.0
	for i in 60 * 8:
		await get_tree().physics_frame
		if p.sprinting and t_sprint < 0.0:
			t_sprint = i / 60.0
			break
	_line("sprint starts after (out of combat)", t_sprint, 4.5, 5.5, "s", "[wiki] sprint after ~5 s out of combat")
	await _phys(40)
	var z1: float = p.global_position.z
	await _phys(30)
	var spr_v: float = absf(p.global_position.z - z1) / 0.5
	_line("sprint adds", spr_v - run_v, 1.3, 1.9, "m/s", "[wiki] sprint +1.6 m/s")
	# --- dash ---
	await _reset(start)
	p._combat_t = 0.0
	var dz0: float = p.global_position.z
	p.want_move = dir
	p.want_dash = true
	await _phys(2)
	var spent: float = float(p.stamina_max) - p.stamina
	p.want_move = Vector3.ZERO
	await _phys(40)
	var dash_d: float = absf(p.global_position.z - dz0)
	_line("dash distance (from standstill)", dash_d, 4.5, 6.5, "m", "[design] no source yet; DASH_SPEED %.0f x %.2f s + glide-out" % [p.DASH_SPEED, p.DASH_TIME])
	_line("dash costs (stamina pips)", spent, 0.95, 1.05, "pip", "[wiki] dash spends 1 stamina")
	# --- stamina ---
	_line("stamina pips", float(p.stamina_max), 3, 3, "pip", "[wiki] 3 stamina bars")
	_line("stamina regen per pip", p.STAMINA_REGEN, 4.0, 5.0, "s", "[wiki] ~4.5 s per bar")
	# --- jump / double jump ---
	await _reset(start)
	var y0: float = p.global_position.y
	p.want_jump = true
	var ymax := y0
	for i in 90:
		await get_tree().physics_frame
		ymax = maxf(ymax, p.global_position.y)
	_line("jump height", ymax - y0, 1.2, 1.8, "m", "[design] JUMP_V %.1f, gravity %.0f" % [p.JUMP_V, p.GRAVITY])
	await _reset(start)
	y0 = p.global_position.y
	p.want_jump = true
	await _phys(20)
	p.want_jump = true
	ymax = y0
	for i in 100:
		await get_tree().physics_frame
		ymax = maxf(ymax, p.global_position.y)
	_line("double jump apex", ymax - y0, 2.2, 3.4, "m", "[design] second jump 0.9x, costs 1 pip")
	# --- slide ---
	await _reset(start)
	p._combat_t = 0.0
	p.want_move = dir
	await _phys(50)
	var sz0: float = p.global_position.z
	p.want_slide = true
	p.want_move = Vector3.ZERO
	await _phys(110)
	p.want_slide = false
	_line("slide distance (from run)", absf(p.global_position.z - sz0), 4.0, 9.0, "m", "[design] boost %.0f, friction %.0f" % [p.SLIDE_BOOST, p.SLIDE_FRICTION])
	# --- camera ---
	await _reset(start)
	p.model.measure = true
	p.set_look(0.0, 0.0)
	await _phys(30)
	var vfov: float = p.cam.fov
	_line("vertical FOV at rest", vfov, 60.0, 64.0, "deg", "[design] 62 deg vertical = 90 deg horizontal at 16:9")
	var fr := framing(p)
	# round 3 (spec MAIN 2g): targets from the rendered-view check (head top 0.44-0.52 H, centre 0.31-0.37 W,
	# torso right edge >= 70 px left of the crosshair at 1280 = <= 0.445 W), level and at pitch -8 deg
	_line("framing: hero centre x (level)", fr.x, 0.31, 0.37, "W", "[frames] IGN/MikaelS/Mast grid, spec 03 g")
	_line("framing: head top y (level)", fr.y, 0.44, 0.52, "H", "[frames] IGN/MikaelS/Mast grid, spec 03 g")
	_line("framing: hip y (bottom edge cuts hips)", fr.z, 0.95, 1.08, "H", "[frames] IGN/MikaelS/Mast grid")
	_line("framing: torso right edge x (level)", torso_edge(p), 0.0, 0.445, "W", "[spec 03 g] >= 70 px left of the crosshair at 1280")
	p.set_look(0.0, deg_to_rad(-8.0))
	await _phys(30)
	var fr8 := framing(p)
	_line("framing: hero centre x (pitch -8)", fr8.x, 0.31, 0.37, "W", "[spec 03 g]")
	_line("framing: head top y (pitch -8)", fr8.y, 0.44, 0.52, "H", "[spec 03 g]")
	_line("framing: torso right edge x (pitch -8)", torso_edge(p), 0.0, 0.445, "W", "[spec 03 g]")
	p.set_look(0.0, 0.0)
	# --- recoil + bloom (round 3, spec MAIN 2e): [design] numbers until a footage count replaces them ---
	await _reset(start)
	p.set_look(0.0, 0.0)
	await _phys(30)
	var pit0: float = p.pitch
	p.ammo = p.gun_mag; p._fire_cd = 0.0; p._reloading = false
	p._try_fire()
	var kick := rad_to_deg(p.pitch - pit0)
	var up_t: float = p.RECOIL_UP_SABLE if p.hero_id == "sable" else p.RECOIL_UP_VESS
	_line("recoil kick per shot (%s)" % p.hero_id, kick, up_t - 0.01, up_t + 0.01, "deg", "[design] Vess 0.35 +-0.15 yaw, Sable 1.4")
	await _phys(30)
	_line("recoil recovered after 0.5 s", rad_to_deg(p.pitch - pit0), -0.01, 0.01, "deg", "[design] recovers 8 deg/s (Vess), 6 (Sable)")
	for i in 10:
		p.ammo = p.gun_mag; p._fire_cd = 0.0; p._reloading = false
		p._try_fire()
		await _phys(1)
	var bl: float = p.bloom_deg
	_line("bloom after 10 quick shots (%s)" % p.hero_id, bl, 2.3 if p.hero_id != "sable" else 0.0, 2.5 if p.hero_id != "sable" else 0.3, "deg", "[design] Vess 0.8 -> 2.4 over 10 shots")
	_line("crosshair gap from bloom", p.crosshair_gap_px, 0.0 if p.hero_id == "sable" else 17.0, 0.5 if p.hero_id == "sable" else 21.0, "px", "[design] 12 px per degree (HUD reads player.crosshair_gap_px)")
	await _phys(int(0.4 * 60) + 2)
	_line("bloom reset after 0.35 s without firing", p.bloom_deg, 0.0, 0.81, "deg", "[design] resets after 0.35 s")
	# --- lone hero under an enemy Bulwark with two enemy heroes (round 3 MAIN 3, QA 2 feel note: ~5 s) ---
	var eb = m.towers.get("%d:Bulwark:0" % Data.RED)
	if is_instance_valid(eb):
		var spot: Vector3 = eb.global_position + Vector3(-4.5, 0.3, 12.0)
		await _reset(spot)
		p.hp = p.max_hp
		p.set_look(0.0, 0.0)
		var foes := 0
		for b in m.bots:
			if is_instance_valid(b) and b.team == Data.RED and foes < 2:
				b.global_position = spot + Vector3(-3.0 + foes * 6.0, 0, -8.0)
				b.velocity = Vector3.ZERO
				foes += 1
		var t_die := -1.0
		for i in 60 * 30:
			await get_tree().physics_frame
			p.want_move = Vector3.ZERO; p.want_fire = false
			if not p.alive:
				t_die = i / 60.0
				break
		_line("lone hero 12 m from an enemy Bulwark + %d enemy heroes: seconds to die" % foes, t_die, 3.0, 8.0, "s", "[design] QA 2 saw about 5 s; not retuned this round")
	print("[ruler] RESULT %d/%d pass" % [lines.size() - fails, lines.size()])
	return 0 if fails == 0 else 1

# screen x (16:9 fraction) of the torso's right edge: chest height, 0.24 m right of the body centre
func torso_edge(pl: Node) -> float:
	var cam: Camera3D = pl.cam
	var inv := cam.global_transform.affine_inverse()
	var tv := tan(deg_to_rad(cam.fov) * 0.5)
	var w: Vector3 = pl.global_position + Vector3(0, 1.35, 0) + cam.global_basis.x.normalized() * 0.24
	var c: Vector3 = inv * w
	return 0.5 + (c.x / -c.z) / (2.0 * tv * 16.0 / 9.0)

# framing at level aim, 16:9: returns (hero centre x, head top y, hip y) as screen fractions
func framing(pl: Node) -> Vector3:
	p = pl
	var cam: Camera3D = p.cam
	var top := -INF
	for mi in p.model.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible: continue
		var ab: AABB = mi.global_transform * mi.get_aabb()
		top = maxf(top, ab.end.y)
	var feet: float = p.global_position.y
	var height := top - feet
	# exact projection for the 16:9 shipping aspect (Camera3D keeps the vertical FOV), so the
	# result does not depend on the headless window size
	var inv := cam.global_transform.affine_inverse()
	var tv := tan(deg_to_rad(cam.fov) * 0.5)
	var proj := func(w: Vector3) -> Vector2:
		var c: Vector3 = inv * w
		return Vector2(0.5 + (c.x / -c.z) / (2.0 * tv * 16.0 / 9.0), 0.5 - (c.y / -c.z) / (2.0 * tv))
	var gp: Vector3 = p.global_position
	var head_f: Vector2 = proj.call(Vector3(gp.x, top, gp.z))
	# round 3: the clothed heroes lean into the aim pose, so the rendered head top is the Head bone after the aim
	# modifier (+0.24 m), not the rest-pose mesh AABB (that read 0.47 H while look render 2 showed the hood at 0.55 H)
	var ht: Vector3 = p.model.get("head_top_w") if p.model.get("head_top_w") != null else Vector3.ZERO
	if ht != Vector3.ZERO:
		head_f = proj.call(ht)
	var hip_f: Vector2 = proj.call(Vector3(gp.x, feet + height * 0.53, gp.z))
	var mid_f: Vector2 = proj.call(Vector3(gp.x, feet + height * 0.75, gp.z))
	print("[ruler] info model height %.2f m, cam local %s, pitch %.2f, 16:9, head top %.2f m above the feet" % [height, str(cam.position), p.pitch, (ht - gp).y])
	return Vector3(mid_f.x, head_f.y, hip_f.y)
