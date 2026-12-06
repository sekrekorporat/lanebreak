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
	_line("framing: hip y (frame shows to the upper thigh)", fr.z, 0.84, 0.95, "H", "[frames] IGN @ 2:40: visible to mid-thigh (round 4 1d; round 3 band 0.95-1.08 cut the hips)")
	_line("framing: hood top to belt (level, 720p)", belt_px(p), 230.0, 250.0, "px", "[frames] IGN @ 2:40 ~235 px (spec 04 SIDE A 1d)")
	_line("framing: torso right edge x (level)", torso_edge(p), 0.0, 0.445, "W", "[spec 03 g] >= 70 px left of the crosshair at 1280")
	p.set_look(0.0, deg_to_rad(-8.0))
	await _phys(30)
	var fr8 := framing(p)
	_line("framing: hero centre x (pitch -8)", fr8.x, 0.31, 0.37, "W", "[spec 03 g]")
	_line("framing: head top y (pitch -8)", fr8.y, 0.44, 0.52, "H", "[spec 03 g]")
	_line("framing: torso right edge x (pitch -8)", torso_edge(p), 0.0, 0.445, "W", "[spec 03 g]")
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
	# --- round 4 lines, run AFTER the lone-hero line so the extra game time does not change the round-3 numbers above ---
	if not p.alive: p.respawn(start)
	await _reset(start)
	p.set_look(0.0, 0.0)
	await _phys(30)
	p.set_look(0.0, deg_to_rad(8.0))
	await _phys(30)
	var fu8 := framing(p)
	_line("framing: head top y (pitch +8)", fu8.y, 0.44, 0.52, "H", "[spec 04 SIDE A 1d] V5-V7 read 0.41-0.42 H in round 3")
	_line("framing: hero centre x (pitch +8)", fu8.x, 0.31, 0.37, "W", "[spec 03 g]")
	p.set_look(0.0, 0.0)
	# --- round 4 (spec SIDE A 1c): shots you can see. 2 s of sustained fire at a grunt 20 m ahead, sampled at 30 fps:
	# a tracer or a muzzle flash must exist in >= 80 % of the frames. Real game: a streak + flare on nearly every
	# firing frame (IGN_FhJDzbVRSgE @ 2:40, 3:00).
	await _reset(start)
	p.set_look(0.0, 0.0)
	await _phys(2)
	var fwd: Vector3 = -p.cam.global_basis.z
	fwd.y = 0.0
	var tgt := Creep.new()
	tgt.setup(Data.RED, false, Vector3(0, 0, 1))
	m.add_child(tgt)
	tgt.speed = 0.0
	tgt.global_position = Vector3(p.cam.global_position.x, p.global_position.y, p.cam.global_position.z) + fwd.normalized() * 20.0
	tgt.max_hp = 1.0e9; tgt.hp = 1.0e9
	var TR = load("res://scripts/tracer.gd")
	var PL = load("res://scripts/player.gd")
	var seen := 0
	var frames := 0
	p.want_fire = true
	for i in 120:
		p.ammo = p.gun_mag; p._reloading = false
		await get_tree().physics_frame
		if i % 2 == 1:
			frames += 1
			if TR.live > 0 or PL.flashes_live > 0: seen += 1
	p.want_fire = false
	tgt.queue_free()
	_line("tracer/flash on screen while firing at 20 m", 100.0 * seen / maxf(frames, 1), 80.0, 100.0, "%", "[frames] IGN_FhJDzbVRSgE @ 2:40/3:00: streak or flare in nearly every firing frame")
	_line("tracer core width at 60 m (720p)", TR.px_at(60.0, p.fov_base), 3.0, 8.0, "px", "[frames] IGN @ 3:00 streak ~6 px at 1080p; spec >= 3 px at any range")
	await fx_lines()
	print("[ruler] RESULT %d/%d pass" % [lines.size() - fails, lines.size()])
	return 0 if fails == 0 else 1

# --- round 5 (spec SIDE A 1b): every ability is SEEN. A caster stands 12 m in front of the play camera and casts
# sideways (across the view); per frame the screen box of the effect's parts (each part's AABB unprojected through the
# play camera, only parts at >= 20 % opacity, clipped to the frame) must cover >= 3 % of the frame for >= 0.4 s.
# Real game: casts fill 10-15 % of the frame (iter_05/visual/ability_brief.jpg). The caster is a plain node (the bot
# path: Cinderbloom flies its own visual ember; the player's real projectile does the same with hit()).
func fx_lines() -> void:
	var FX = load("res://scripts/ability_fx.gd")
	var cam: Camera3D = p.cam
	p.set_look(0.0, 0.0)
	await _phys(2)
	var fwd: Vector3 = -cam.global_basis.z; fwd.y = 0.0; fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var vs: Vector2 = cam.get_viewport().get_visible_rect().size
	for id in FX.IDS:
		var c := Node3D.new()
		m.add_child(c)
		var g := Vector3(cam.global_position.x, p.global_position.y, cam.global_position.z) + fwd * 12.0
		c.global_position = g
		c.look_at(g + right, Vector3.UP)
		var col: Color = Data.hero("sable" if id in ["arcstep", "chainspark", "capacitor", "thunderhead"] else "vess").color
		var from := g; var to := g
		match id:
			"emberdash": to = g + right * 9.0
			"cinderbloom": from = g + Vector3(0, 1.4, 0); to = g + right * 8.0
			"arcstep": from = g + Vector3(0, 1.0, 0); to = g + right * 9.0 + Vector3(0, 1.0, 0)
			"chainspark": from = g + Vector3(0, 1.4, 0); to = g + right * 8.0 + Vector3(0, 1.0, 0)
		FX.cast(id, c, from, to, col)
		var over := 0
		var over2 := 0
		var best := 0.0
		for f in 150:
			await get_tree().process_frame
			var lo := Vector2(1e9, 1e9); var hi := Vector2(-1e9, -1e9); var any := false
			for part in FX.FxPart.live_parts():
				if part.fx_id != id or not part.visible or part.cur_alpha < 0.2: continue
				var bb: AABB = part.global_transform * part.get_aabb()
				for k in 8:
					var q: Vector3 = bb.get_endpoint(k)
					if cam.is_position_behind(q): continue
					var sp: Vector2 = cam.unproject_position(q)
					lo = lo.min(sp); hi = hi.max(sp); any = true
			if not any: continue
			lo = lo.clamp(Vector2.ZERO, vs); hi = hi.clamp(Vector2.ZERO, vs)
			var frac := maxf(hi.x - lo.x, 0.0) * maxf(hi.y - lo.y, 0.0) / (vs.x * vs.y)
			best = maxf(best, frac)
			if frac >= 0.03: over += 1
			if frac >= 0.02: over2 += 1
		var secs := over / 60.0
		print("[fx] %-12s max %.1f %% of the frame, >= 3 %% for %.2f s" % [id, best * 100.0, secs])
		if id == "ashward":
			# round 7 (spec SIDE A 2 item 4): a self-shield is a rim on the hero, so its line is >= 2 % of the frame
			_line("fx %s: screen box >= 2 %% (12 m)" % id, over2 / 60.0, 0.4, 99.0, "s", "[spec 07 SIDE A 2.4] self-shield: a rim on the hero, not a 10-15 %% cast; max %.1f %% of the frame" % (best * 100.0))
		else:
			_line("fx %s: screen box >= 3 %% (12 m)" % id, secs, 0.4, 99.0, "s", "[spec 05 SIDE A 1b] max %.1f %% of the frame; reference casts 10-15 %%" % (best * 100.0))
		for part in FX.FxPart.live_parts():
			if part.fx_id == id: part.queue_free()
		c.queue_free()
		await _phys(2)

# hood top (rendered head top) to the belt (0.63 of the model height above the feet), px of a 720-line frame
func belt_px(pl: Node) -> float:
	var cam: Camera3D = pl.cam
	var inv := cam.global_transform.affine_inverse()
	var tv := tan(deg_to_rad(cam.fov) * 0.5)
	var ht: Vector3 = pl.model.head_top_w
	var gp: Vector3 = pl.global_position
	var belt := Vector3(gp.x, gp.y + (ht.y - gp.y) * 0.63, gp.z)
	var a: Vector3 = inv * ht
	var b: Vector3 = inv * belt
	return ((a.y / -a.z) - (b.y / -b.z)) / (2.0 * tv) * 720.0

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


# ---- round 4 SIDE A checks for the selftest (main.gd calls this once; returns [[name, ok], ...]) ----
func side04a(main: Node) -> Array:
	var out: Array = []
	var tree: SceneTree = main.get_tree()
	var pl: Node = main.player
	# 1b grunt models
	var specs := [[Data.BLUE, false, "blue melee"], [Data.RED, true, "red ranged"]]
	var ok_g := true
	var txt: Array = []
	var made: Array = []
	for sp in specs:
		var g := Creep.new()
		g.setup(sp[0], sp[1], Vector3(0, 0, -1))
		main.add_child(g)
		made.append(g)
		var rep: Dictionary = g._model.grunt_report()
		var has: bool = rep.parts.has("Helmet") and rep.parts.has("PlateL") and rep.parts.has("PlateR") and rep.parts.has("TeamLight")
		ok_g = ok_g and has and rep.lights == 1
		txt.append("%s: %s, lights %d" % [sp[2], ",".join(rep.parts), rep.lights])
	var j := Creep.new()
	j.setup(Data.NEUTRAL, false, Vector3(0, 0, -1))
	main.add_child(j)
	made.append(j)
	var jr: Dictionary = j._model.grunt_report()
	ok_g = ok_g and jr.parts.has("EyeL") and jr.parts.has("EyeR")
	txt.append("jungle: %s" % ",".join(jr.parts))
	out.append(["grunt models: helmet + 2 plates + ONE team light; jungle 2 eyes (%s)" % "; ".join(txt), ok_g])
	# 1b push-apart: an ally grunt dropped onto the player (speed 0) is >= 1.0 m away 0.5 s later
	var ag: Creep = made[0]
	ag.speed = 0.0
	ag.global_position = pl.global_position + Vector3(0.15, 0.3, 0.0)
	for i in 30: await tree.physics_frame
	var dd := Vector2(ag.global_position.x - pl.global_position.x, ag.global_position.z - pl.global_position.z).length()
	out.append(["an ally grunt never stands inside the player: %.2f m apart 0.5 s after landing on him (>= 1.0)" % dd, dd >= 1.0])
	for g in made:
		if is_instance_valid(g): g.queue_free()
	# 1a coat: no atlas texture on coat/hood (the salmon patch came from pale atlas islands)
	var tex_left := 0
	var coat_parts := 0
	for mi in pl.model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		if nm.ends_with("_Body") or nm.ends_with("Head_Hood"):
			coat_parts += 1
			for si in mi.mesh.get_surface_count():
				var mt = mi.get_surface_override_material(si)
				if mt is BaseMaterial3D and (mt as BaseMaterial3D).albedo_texture != null and not String(mt.resource_name).contains("Regular"):
					tex_left += 1
	out.append(["hero coat + hood are one flat colour (%d coat parts, %d textured surfaces left)" % [coat_parts, tex_left], coat_parts >= 1 and tex_left == 0])
	# 1d mouse turn: the same physical motion at a 1280x720 and a 1920x1080 window (canvas base 1920x1080)
	var PL = load("res://scripts/player.gd")
	var turns: Array = []
	for win in [Vector2(1280, 720), Vector2(1920, 1080)]:
		var e := InputEventMouseMotion.new()
		e.screen_relative = Vector2(100, 40)
		e.relative = Vector2(100, 40) * (1920.0 / win.x)    # what the stretched canvas reports
		turns.append(PL.mouse_turn(e))
	var ratio: float = turns[0].x / turns[1].x
	out.append(["mouse turn independent of window size: 100 px -> %.4f rad at 1280x720, %.4f at 1920x1080 (ratio %.3f)" % [turns[0].x, turns[1].x, ratio], absf(ratio - 1.0) <= 0.02])
	# 1c tracer width
	var TR = load("res://scripts/tracer.gd")
	var w60: float = TR.px_at(60.0, pl.fov_base)
	var w5: float = TR.px_at(5.0, pl.fov_base)
	out.append(["tracer core >= 3 px at 5 m and 60 m (%.1f / %.1f px at 720p)" % [w5, w60], w5 >= 3.0 and w60 >= 3.0])
	return out


# ---- round 6 SIDE A checks for the selftest (main.gd calls this once through side_a_merge.py) ----
# Shop board (spec SIDE A 1 = MUST 2) with real input, the 30-item table, the spending bonus, the locked-upgrade fix.
func _right_click(main: Node, c: Control) -> void:
	var pos: Vector2 = c.get_global_transform_with_canvas() * (c.size * 0.5)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_RIGHT; e.pressed = down
		e.position = pos; e.global_position = pos
		if down: e.button_mask = MOUSE_BUTTON_MASK_RIGHT
		main.get_viewport().push_input(e, true)
		await main.get_tree().process_frame

func _tile(hud, id: String) -> Control:
	if hud.shop_ui == null or not is_instance_valid(hud.shop_ui): return null
	for t in hud.shop_ui.tiles:
		if t.it.id == id: return t
	return null

func _min_font(n: Node) -> int:
	var lo := 999
	var st: Array = [n]
	while not st.is_empty():
		var c: Node = st.pop_back()
		st.append_array(c.get_children())
		if (c is Label or c is Button) and c.is_visible_in_tree() and str(c.get("text")) != "":
			lo = mini(lo, (c as Control).get_theme_font_size("font_size"))
	return lo

func side06a(main: Node) -> Array:
	var out: Array = []
	var tree: SceneTree = main.get_tree()
	var pl: Node = main.player
	var hud = main.hud
	var keep_items: Array = pl.items_owned.duplicate()
	var keep_shards: int = pl.shards
	# 1. item table: 30 items, 10 per category = 3 / 3 / 2 / 2 per tier, tier 4 = 6400, unique names, glyphs, no banned words
	var re := RegEx.new(); re.compile(main.BANNED_WORDS)
	var names := {}; var per := {}; var t4_ok := true; var glyph_ok := true; var banned := []
	for it in Data.ITEMS:
		names[it.name] = true
		var key := "%s%d" % [it.cat, it.tier]
		per[key] = int(per.get(key, 0)) + 1
		if it.tier == 4 and it.cost != 6400: t4_ok = false
		if not HudGlyphs.has_item(it.id): glyph_ok = false
		if re.search(it.name) or re.search(it.blurb): banned.append(it.name)
	var rows_ok := true
	for cat in Data.CATS:
		for tier in [1, 2, 3, 4]:
			if int(per.get("%s%d" % [cat, tier], 0)) != [0, 3, 3, 2, 2][tier]: rows_ok = false
	out.append(["shop items: %d items, %d unique names, 3/3/2/2 per tier per category %s, tier 4 = 6400 %s, a glyph each %s, banned words %s" % [Data.ITEMS.size(), names.size(), str(rows_ok), str(t4_ok), str(glyph_ok), str(banned)],
		Data.ITEMS.size() == 30 and names.size() == 30 and rows_ok and t4_ok and glyph_ok and banned.is_empty()])
	# 2. spending bonus: +7 % weapon damage at 800 spent (round 7 table), gone after selling (player), interface for MAIN's bots
	pl.items_owned = []
	pl.apply_items()
	var dmg0: float = pl.gun_damage
	pl.shards = 800
	var bought: bool = pl.buy_item(Data.item("w2"))   # 800, no damage stat of its own
	var b1: float = pl.invest.Weapon
	var dmg1: float = pl.gun_damage
	pl.sell_item(Data.item("w2"))
	var b2: float = pl.invest.Weapon
	var dmg2: float = pl.gun_damage
	var steps_ok: bool = absf(Data.invest_bonus("Vigor", 1600) - 0.14) < 0.001 and absf(Data.invest_bonus("Arcana", 7200) - 0.38) < 0.001 and Data.invest_bonus("Weapon", 799) == 0.0
	out.append(["spending bonus: 800 spent in Weapon -> +%d %% (damage %.1f -> %.1f), sold -> +%d %% (%.1f); table steps %s" % [roundi(b1 * 100), dmg0, dmg1, roundi(b2 * 100), dmg2, str(steps_ok)],
		bought and absf(b1 - 0.07) < 0.001 and absf(dmg1 - dmg0 * 1.07) < 0.01 and b2 == 0.0 and absf(dmg2 - dmg0) < 0.01 and steps_ok])
	# 3. the board: open with real input, 4 tier rows, >= 10 tiles, owned stamp + dimmed tile, detail, bar, layout, fonts
	pl.items_owned = [Data.item("w1")]
	pl.apply_items()
	pl.shards = 5000
	hud.shop_tab = 0; hud.shop_sel = ""
	await main._sim_key(KEY_B)
	await tree.process_frame
	var ui = hud.shop_ui
	var open_ok: bool = ui != null and is_instance_valid(ui) and main.state == main.S.SHOP
	var n_tiles: int = ui.tiles.size() if open_ok else 0
	var headers := 0; var owned_n := 0; var dim_n := 0
	if open_ok:
		for c in ui.get_children():
			if c is Panel: headers += 1
		for t in ui.tiles:
			if t.owned: owned_n += 1
			elif not t.afford: dim_n += 1
	var det_ok: bool = open_ok and ui.detail.name.text != "" and ui.detail.stats.text != "" and ui.invest_bar != null
	var lay: Array = ui.layout_fails() if open_ok else ["not open"]
	var fit: String = HudCheck.shop_fits(hud) if open_ok else "not open"
	var mf: int = _min_font(hud.shop_layer) if open_ok else 0
	out.append(["shop board: %d tier rows, %d tiles, owned %d, dimmed %d, detail + spending bar %s, layout %s, fits %s, smallest text %d px (= %.1f at 1280)" % [headers, n_tiles, owned_n, dim_n, str(det_ok), "OK" if lay.is_empty() else str(lay.slice(0, 2)), "OK" if fit == "" else fit, mf, mf / 1.5],
		open_ok and headers == 4 and n_tiles >= 10 and owned_n >= 1 and dim_n >= 1 and det_ok and lay.is_empty() and fit == "" and mf >= 20])
	# 4. left click on a tile buys it, right click sells it for 50 %
	var t7: Control = _tile(hud, "w7")
	var had7: bool = t7 != null   # the board rebuilds after a buy, so t7 is freed afterwards
	var s0: int = pl.shards
	if had7: await main._sim_click(t7)
	await tree.process_frame
	var buy_ok: bool = had7 and pl.owns("w7") and pl.shards == s0 - 800
	var t7b: Control = _tile(hud, "w7")
	var had7b: bool = t7b != null
	var s1: int = pl.shards
	if had7b: await _right_click(main, t7b)
	await tree.process_frame
	var sell_ok: bool = had7b and not pl.owns("w7") and pl.shards == s1 + 400
	out.append(["shop real input: left click on a tile buys (shards %d -> %d, owned %s), right click sells (+%d)" % [s0, s1, str(buy_ok), pl.shards - s1], buy_ok and sell_ok])
	# 5. Enter buys the selected tile; the tier-4 tile stays refused at 5000 shards
	var t9: Control = _tile(hud, "w9")
	if t9: hud.shop_ui.select_tile(t9)
	await main._sim_key(KEY_ENTER)
	var refused: bool = not pl.owns("w9")
	var t8: Control = _tile(hud, "w8")
	if t8: hud.shop_ui.select_tile(t8)
	var s2: int = pl.shards
	await main._sim_key(KEY_ENTER)
	out.append(["shop keys: Enter on tier-4 (6400 > %d) refused %s, Enter on Longbarrel Rig buys (%d -> %d)" % [s2, str(refused), s2, pl.shards], refused and pl.owns("w8") and pl.shards == s2 - 1600])
	# 6. tabs switch by click and by key
	var tb: Button = hud.shop_ui.tab_buttons[1] if hud.shop_ui.tab_buttons.size() > 1 else null
	if tb: await main._sim_click(tb)
	await tree.process_frame
	var by_click: int = hud.shop_tab
	await main._sim_key(KEY_3)
	await tree.process_frame
	var by_key3: int = hud.shop_tab
	var arc_first: String = hud.shop_ui.tiles[0].it.cat if hud.shop_ui.tiles.size() > 0 else ""
	await main._sim_key(KEY_4)
	await tree.process_frame
	var by_key4: int = hud.shop_tab
	await main._sim_key(KEY_1)
	await tree.process_frame
	out.append(["shop tabs: click tab 2 -> %d, key 3 -> %d (%s tiles), key 4 -> %d (abilities), key 1 -> %d; abilities keys do not cast while open" % [by_click, by_key3, arc_first, by_key4, hud.shop_tab],
		by_click == 1 and by_key3 == 2 and arc_first == "Arcana" and by_key4 == 3 and hud.shop_tab == 0])
	await main._sim_key(KEY_B)
	await tree.process_frame
	# 7. QA 5 bug 1: no ability point on a locked ability
	var keep_all: bool = pl.unlock_all
	var keep_earned: int = pl.shards_earned
	var keep_ap: int = pl.ap
	var keep_lv: int = pl.ab_level[3]
	pl.unlock_all = false
	pl.shards_earned = Data.SHARD_START + 100
	pl.ap = 9
	var up_locked: bool = pl.upgrade_ability(3)
	var ap_after: int = pl.ap
	pl.unlock_all = keep_all; pl.shards_earned = keep_earned; pl.ap = keep_ap; pl.ab_level[3] = keep_lv
	out.append(["no upgrade while locked: ability 4 at +100 shards refused %s, AP kept %s" % [str(not up_locked), str(ap_after == 9)], not up_locked and ap_after == 9])
	pl.items_owned = keep_items
	pl.apply_items()
	pl.shards = keep_shards
	hud.shop_tab = 0; hud.shop_sel = ""
	return out

# ---- round 5 SIDE A checks for the selftest (main.gd calls this once; returns [[name, ok], ...]) ----
func side05a(main: Node) -> Array:
	var out: Array = []
	var tree: SceneTree = main.get_tree()
	var pl: Node = main.player
	# SIDE A 2 item 1: ability unlocks at 0/400/900/1800 shards earned after the start grant (Interface 2)
	var keep_all: bool = pl.unlock_all
	var keep_earned: int = pl.shards_earned
	var keep_cd: float = pl.ab_cd[1]
	pl.unlock_all = false
	pl.shards_earned = Data.SHARD_START + 100
	pl.ab_cd[1] = 0.0
	var a0: bool = pl.ability_unlocked(0)
	var l1: bool = pl.ability_unlocked(1)
	var tried: bool = pl.try_ability(1)
	var cd_left: float = pl.ab_cd[1]
	pl.shards_earned = Data.SHARD_START + 400
	var u1: bool = pl.ability_unlocked(1)
	var l2: bool = pl.ability_unlocked(2)
	pl.shards_earned = Data.SHARD_START + 1800
	var u3: bool = pl.ability_unlocked(3)
	pl.unlock_all = keep_all
	pl.shards_earned = keep_earned
	pl.ab_cd[1] = keep_cd
	out.append(["ability unlocks: at +100 shards 1 open / 2 locked (cast refused %s, no cooldown %s); +400 opens 2 (%s), 3 still locked (%s); +1800 opens 4 (%s)" % [str(not tried), str(cd_left == 0.0), str(u1), str(not l2), str(u3)],
		a0 and not l1 and not tried and cd_left == 0.0 and u1 and not l2 and u3])
	# SIDE A 1d: the old "kills went up" observer is gone; kill confirm only for the player's last hit on a hero
	var k0: int = Audio.kill_plays
	pl.kills += 1
	for i in 3: await tree.process_frame
	pl.kills -= 1
	var observer_gone: bool = Audio.kill_plays == k0
	var bots := tree.get_nodes_in_group("bot")
	var c0: int = Audio.kill_confirms
	var cases: Array = []
	if bots.size() > 0:
		var b: Node = bots[0]
		var keep_alive: bool = b.alive
		b.alive = true
		cases.append(pl._confirm_kill(b, true) == false)       # hero hit but still alive
		b.alive = false
		cases.append(pl._confirm_kill(b, true) == true)        # this shot killed a hero
		cases.append(pl._confirm_kill(b, false) == false)      # already dead before the shot
		b.alive = keep_alive
	var g := Creep.new()
	g.setup(Data.RED, false, Vector3(0, 0, -1))
	main.add_child(g)
	g.alive = false
	cases.append(pl._confirm_kill(g, true) == false)           # a grunt last hit: no kill confirm
	g.queue_free()
	var n_conf: int = Audio.kill_confirms - c0
	out.append(["kill confirm only on the player's last hit on a hero (observer gone %s, %d/%d cases, %d confirm)" % [str(observer_gone), cases.count(true), cases.size(), n_conf],
		observer_gone and cases.size() == 4 and not cases.has(false) and n_conf == 1])
	# SIDE A 2 item 3 (Interface 3): a grunt between the camera and the hero fades to 25 %, and back when it leaves
	var fg := Creep.new()
	fg.setup(Data.BLUE, false, Vector3(0, 0, -1))
	main.add_child(fg)
	await tree.physics_frame
	var cp: Vector3 = pl.cam.global_position
	var chest: Vector3 = pl.global_position + Vector3(0, 1.2, 0)
	fg.global_position = cp.lerp(chest, 0.5) - Vector3(0, 0.9, 0)
	pl._fade_line(true)
	var a_in: float = fg.fade_alpha()
	fg.global_position = pl.global_position + (chest - cp).normalized() * 12.0
	pl._fade_line(true)
	var a_out: float = fg.fade_alpha()
	fg.queue_free()
	out.append(["camera-line fade: grunt between camera and hero at %.2f, 12 m past the hero at %.2f" % [a_in, a_out],
		absf(a_in - 0.25) < 0.01 and absf(a_out - 1.0) < 0.01])
	# SIDE A 2 item 4: objective sounds (tower.gd calls these after the merge) + item 7: the street ambience loop
	Audio.obj_log.clear()
	var tw := Node3D.new()
	main.add_child(tw)
	Audio.objective_charge(pl.global_position + Vector3(90, 0, 0))   # 90 m away: not played (40 m range)
	Audio.objective_charge(pl.global_position + Vector3(10, 0, 0))
	Audio.objective_fell(tw, Data.RED)     # an enemy objective fell -> taken
	Audio.objective_fell(tw, Data.BLUE)    # ours fell -> lost
	tw.queue_free()
	var ol: Array = Audio.obj_log.duplicate()
	var want := ["obj_charge", "obj_fall", "obj_taken", "obj_fall", "obj_lost"]
	var lens := []
	for nm in ["obj_charge", "obj_fall", "obj_taken", "obj_lost"]:
		var st = Audio._streams.get(nm)
		lens.append(snappedf(st.get_length(), 0.01) if st else -1.0)
	out.append(["objective sounds: %s (lengths %s s; obj_fall range %.0f m)" % [", ".join(ol), str(lens), Audio.FAR_DIST],
		ol == want and lens[0] == 0.25 and lens[1] == 1.2 and Audio.FAR_DIST >= 120.0])
	var amb: AudioStreamWAV = Audio.ambience.stream if Audio.ambience else null
	var amb_len := amb.get_length() if amb else 0.0
	var bus := AudioServer.get_bus_index("Ambience")
	out.append(["street ambience: %.1f s loop (%s) on bus Ambience at %.0f dB" % [amb_len, "loops" if amb and amb.loop_mode == AudioStreamWAV.LOOP_FORWARD else "no loop", AudioServer.get_bus_volume_db(bus) if bus >= 0 else 0.0],
		amb != null and amb_len >= 28.0 and amb.loop_mode == AudioStreamWAV.LOOP_FORWARD and bus >= 0 and absf(AudioServer.get_bus_volume_db(bus) - Audio.amb_target_db()) < 0.5 and Audio.amb_target_db() <= -19.5])
	return out

# ---- round 7 SIDE A (spec 07): hero emission floor, spending bonus table, no refill while dead, HUD under the shop ----
func side07a(main: Node) -> Array:
	var out: Array = []
	var tree: SceneTree = main.get_tree()
	var pl: Node = main.player
	var hud = main.hud
	# 1. SIDE A 1: every hero outfit / body / hood material carries the 0.45 floor; enemy heroes get the enemy look
	var n := 0; var of := 0; var enemy_ok := true; var txt: Array = []
	var heroes: Array = [pl]
	for b in main.bots: heroes.append(b)
	for hn in heroes:
		if not is_instance_valid(hn) or hn.get("model") == null: continue
		var r: Dictionary = hn.model.floor_report()
		n += int(r.n); of += int(r.of)
		if bool(r.enemy) != (int(hn.team) != int(pl.team)): enemy_ok = false
		txt.append("%s%s %d/%d" % [hn.hero_id if hn.get("hero_id") != null else "?", " (enemy)" if r.enemy else "", r.n, r.of])
	out.append(["hero materials carry the %.2f floor (%d of %d; %s)" % [CharModel.FLOOR_E, n, of, ", ".join(txt)], of >= 4 * heroes.size() and n == of and enemy_ok])
	# 2. SIDE A 2 item 1: the round-7 spending bonus table
	var w32 := Data.invest_bonus("Weapon", 3200)
	out.append(["spending bonus: +%d %% weapon at 3,200 spent (+20 %%), next step 1,600 after 800, Vigor 7,200 -> +%d %%" % [roundi(w32 * 100), roundi(Data.invest_bonus("Vigor", 7200) * 100)],
		absf(w32 - 0.20) < 0.001 and Data.INVEST_STEPS[1] == 1600 and absf(Data.invest_bonus("Vigor", 7200) - 0.44) < 0.001])
	# 3. SIDE A 2 item 2: buying while dead keeps hp at 0 (QA 6 bug 3)
	var keep_items: Array = pl.items_owned.duplicate()
	var keep_shards: int = pl.shards
	var keep_alive: bool = pl.alive
	pl.items_owned = []
	pl.apply_items()
	pl.alive = false
	pl.hp = 0.0
	pl.shards = 1600
	var bought: bool = pl.buy_item(Data.item("v1"))
	var hp_buy: float = pl.hp
	pl.sell_item(Data.item("v1"))
	var hp_sell: float = pl.hp
	pl.alive = keep_alive
	pl.items_owned = keep_items
	pl.apply_items()
	pl.hp = pl.max_hp
	pl.shards = keep_shards
	out.append(["buying while dead keeps hp at 0 (bought %s: hp %.0f, sold: hp %.0f)" % [str(bought), hp_buy, hp_sell], bought and hp_buy == 0.0 and hp_sell == 0.0])
	# 4. SIDE A 2 item 3: objective plate, toast and big shard counter hidden while the shop is open, back on close
	hud.toast("selftest toast")
	hud.open_shop()
	await tree.process_frame
	var vis_open: Array = hud.under_shop_visible()
	hud.close_shop(false)
	await tree.process_frame
	var back: bool = hud.h.obj_plate.visible and hud.h.shards_plate.visible
	out.append(["HUD hidden under the shop (visible while open: %s; objective + shards back on close: %s)" % [str(vis_open), str(back)], vis_open.is_empty() and back])
	# 5. SIDE A 3 (AUDIO 4): mix numbers, intro sting, low-hp low-pass, 2 s end fade, 9 m edge fade
	var sfx_i := AudioServer.get_bus_index("SFX")
	var comp = AudioServer.get_bus_effect(sfx_i, 0) if AudioServer.get_bus_effect_count(sfx_i) > 0 else null
	var mix_ok: bool = absf(float(Audio.BUS_DEFAULT.SFX) - 5.7) < 0.01 and absf(float(Audio.BUS_DEFAULT.Master) + 0.4) < 0.01 and comp is AudioEffectCompressor and absf(comp.ratio - 2.0) < 0.01 and absf(comp.threshold + 12.0) < 0.01
	var st = Audio._streams.get("music_sting")
	var st_len: float = st.get_length() if st else 0.0
	var was_playing: bool = Audio.music.playing
	if not was_playing: Audio.play_music(true)
	var keep_hp: float = pl.hp
	pl.hp = pl.max_hp * 0.2
	for i in 40: await tree.physics_frame
	var cut_low: float = Audio.lowpass_cutoff()
	pl.hp = pl.max_hp
	for i in 40: await tree.physics_frame
	var cut_back: float = Audio.lowpass_cutoff()
	pl.hp = keep_hp
	Audio.play_music(false)
	await tree.process_frame
	var mid_fade: bool = Audio.is_fading() and Audio.music.playing
	for i in 150: await tree.process_frame
	var stopped: bool = not Audio.music.playing and not Audio.is_fading()
	Audio.play_music(true)   # back on for the rest of the selftest
	var cam_pos = Audio._listener_pos()
	var e30 := 0.0; var e40 := 0.0
	if cam_pos != null:
		e30 = Audio.edge_db(cam_pos + Vector3(30, 0, 0)); e40 = Audio.edge_db(cam_pos + Vector3(40, 0, 0))
	out.append(["music states + mix (SFX +%.1f dB, comp %s; sting %.2f s; low hp -> %.0f Hz, back %.0f Hz; end fade keeps playing %s then stops %s; edge 30 m %.1f dB, 40 m %.1f dB)" % [Audio.BUS_DEFAULT.SFX, "2:1 @ -12" if mix_ok else "?", st_len, cut_low, cut_back, str(mid_fade), str(stopped), e30, e40],
		mix_ok and absf(st_len - 1.5) < 0.01 and cut_low < 1000.0 and cut_back > 19000.0 and mid_fade and stopped and e30 == 0.0 and e40 < -4.0 and e40 > -6.5])
	return out

# ---- round 8 SIDE A (spec 08): HUD for the whole map, Tab board, camera, ground fx, mix, late-game cues ----
# Spectral centroid (Hz) of a 16-bit mono AudioStreamWAV: magnitudes at 48 log-spaced frequencies 60 Hz - 9 kHz over
# the first 4096 samples (direct DFT sums; enough to tell two voices apart, not a lab number).
static func centroid(w: AudioStreamWAV) -> float:
	if w == null: return 0.0
	var d: PackedByteArray = w.data
	var n := mini(4096, d.size() / 2)
	var sr := float(w.mix_rate)
	var x := PackedFloat32Array(); x.resize(n)
	for i in n: x[i] = float(d.decode_s16(i * 2)) / 32768.0
	var num := 0.0; var den := 0.0
	for k in 48:
		var f := 60.0 * pow(9000.0 / 60.0, float(k) / 47.0)
		if f >= sr * 0.5: break
		var re := 0.0; var im := 0.0
		var dw := TAU * f / sr
		for i in n:
			re += x[i] * cos(dw * i); im -= x[i] * sin(dw * i)
		var m := sqrt(re * re + im * im) * f   # x f: per-octave weight for the log spacing
		num += f * m; den += m
	return num / maxf(den, 1e-9)

func side08a(main: Node) -> Array:
	var out: Array = []
	var tree: SceneTree = main.get_tree()
	var pl: Node = main.player
	var hud = main.hud
	var heroes: Array = main.all_heroes()
	# 1. SIDE A 1 item 1: minimap draws every lane and a mark per objective kind, the map fits the box
	hud.h.minimap.queue_redraw()
	await tree.process_frame
	await tree.process_frame
	var mm = hud.h.minimap
	var kinds := {}
	for t in tree.get_nodes_in_group("tower"):
		if is_instance_valid(t): kinds[t.kind] = int(kinds.get(t.kind, 0)) + 1
	var mk_ok := true
	for kd in kinds:
		if int(mm.last.kinds.get(kd, 0)) < int(kinds[kd]): mk_ok = false
	var fits: bool = 2.0 * mm.hx * mm.sc <= mm.W + 0.5 and 2.0 * mm.hz * mm.sc <= mm.H + 0.5
	out.append(["minimap r8: %d lanes of %d, marks %s for objectives %s, map %.0f x %.0f m at %.2f px/m fits %s" % [mm.last.lanes, Data.LANE_NAMES.size(), str(mm.last.kinds), str(kinds), 2.0 * mm.hx, 2.0 * mm.hz, mm.sc, str(fits)],
		mm.last.lanes == Data.LANE_NAMES.size() and mk_ok and fits])
	# 2. SIDE A 1 item 2: one top-bar disc per hero; a dead bot's disc shows its respawn countdown
	var victim = null
	for b in main.bots:
		if is_instance_valid(b) and b.alive: victim = b; break
	var dead_n := 0; var cds: Array = []
	if victim:
		victim.take_damage(victim.hp + 5000.0, 1 - int(victim.team), false, victim.global_position)
		for i in 3: await tree.process_frame
		hud.h.portraits.queue_redraw()
		await tree.process_frame
		await tree.process_frame
		dead_n = int(hud.h.portraits.last.dead); cds = hud.h.portraits.last.countdowns.duplicate()
		if not victim.alive and victim.has_method("respawn"): victim.respawn()
	var cd_ok: bool = dead_n >= 1 and cds.size() >= 1 and int(cds[0]) >= 1
	out.append(["top bar r8: %d discs for %d heroes; dead bot disc shows %s s" % [hud.h.portraits.last.discs, heroes.size(), str(cds)],
		int(hud.h.portraits.last.discs) == heroes.size() and cd_ok])
	# 3. SIDE A 1 item 3: the plate names the nearest enemy objective within 40 m in front, not one behind
	var keep_pos: Vector3 = pl.global_position; var keep_yaw: float = pl.yaw
	var tgt = null
	for t in tree.get_nodes_in_group("tower"):
		if is_instance_valid(t) and t.alive and t.team != pl.team and t.kind != "Keystone": tgt = t; break
	var front_name := ""; var behind_ok := false; var txt_ok := false
	if tgt:
		var tp: Vector3 = tgt.global_position
		pl.global_position = Vector3(tp.x, keep_pos.y, tp.z + (20.0 if tp.z < 0 else -20.0))
		var dv: Vector3 = tp - pl.global_position
		pl.yaw = atan2(-dv.x, -dv.z)
		var got = hud.near_objective()
		front_name = hud.objective_text(got) if got else "(none)"
		txt_ok = got == tgt and tgt.kind.to_upper() in front_name
		pl.yaw += PI
		var got2 = hud.near_objective()
		behind_ok = got2 != tgt
		pl.global_position = keep_pos; pl.yaw = keep_yaw
	var ks = main.keystones.get(1 - int(pl.team))
	var ks_txt: String = hud.objective_text(ks) if ks else ""
	out.append(["objective plate r8: 20 m in front -> '%s', turned away -> other %s; Keystone '%s'; 60/40 tick on the bar %s" % [front_name, str(behind_ok), ks_txt, str(hud.h.get("obj_tick") != null)],
		txt_ok and behind_ok and "KEYSTONE" in ks_txt and hud.h.get("obj_tick") != null])
	# 4. SIDE A 1 item 5: Tab opens the board through real key events, release closes it; rows = heroes, own team first
	var was_paused: bool = tree.paused
	tree.paused = false
	var e := InputEventKey.new(); e.keycode = KEY_TAB; e.physical_keycode = KEY_TAB; e.pressed = true
	Input.parse_input_event(e); Input.flush_buffered_events()
	await tree.process_frame
	await tree.process_frame
	var opened: bool = hud.board_open()
	var rows: Array = hud.h.board.rows.duplicate()
	var e2 := InputEventKey.new(); e2.keycode = KEY_TAB; e2.physical_keycode = KEY_TAB; e2.pressed = false
	Input.parse_input_event(e2); Input.flush_buffered_events()
	await tree.process_frame
	var closed: bool = not hud.board_open()
	tree.paused = was_paused
	var order_ok := rows.size() == heroes.size() and rows.size() > 0 and int(rows[0][0]) == int(pl.team)
	var seen_other := false
	for r in rows:
		if int(r[0]) != int(pl.team): seen_other = true
		elif seen_other: order_ok = false
	out.append(["Tab board r8 (real key events): opens %s, %d rows for %d heroes, own team on top %s, closes on release %s, first row %s" % [str(opened), rows.size(), heroes.size(), str(order_ok), str(closed), str(rows[0].slice(0, 9)) if rows.size() > 0 else "-"],
		opened and closed and order_ok])
	# 5. SIDE A 2: camera 1.57 m (closest value to the 1.46 trial that passes every framing ruler line) with the shoulder re-fit; ground-ability impacts x1.5
	var fr: Vector3 = framing(pl)
	var cam_ok: bool = absf(float(pl.cam_dist) - 1.57) < 0.001 and fr.x >= 0.31 and fr.x <= 0.37 and fr.y >= 0.44 and fr.y <= 0.52 and fr.z >= 0.84 and fr.z <= 0.95
	var sw := shoulder_width(pl)
	var FX = load("res://scripts/ability_fx.gd")
	FX.hit("cinderbloom", pl.global_position + Vector3(0, 0, -12), Color("#FF7A2A"), pl)
	await tree.process_frame
	var ring_max := 0.0
	for prt in FX.FxPart.live_parts():
		if is_instance_valid(prt) and prt.get("fx_id") == "cinderbloom" and prt.get("s1") != null: ring_max = maxf(ring_max, prt.s1.x)
	if ring_max == 0.0:
		for prt in FX.FxPart.live_parts():
			if is_instance_valid(prt) and prt.get("s1") != null: ring_max = maxf(ring_max, prt.s1.x)
	out.append(["camera r8: cam_dist %.2f, shoulder %.2f; framing x %.3f W, head %.3f H, hips %.3f H; shoulder joints %.1f %% W (bone estimate); Cinderbloom impact ring %.1f m (k %.1f)" % [pl.cam_dist, pl.CAM_SHOULDER, fr.x, fr.y, fr.z, sw * 100.0, ring_max, FX.GROUND_FX_K],
		cam_ok and absf(FX.GROUND_FX_K - 1.5) < 0.001 and ring_max >= 5.9])
	# 6. SIDE A 3: late-game cues log [sndobj] lines, the ward cue keeps a 3 s gate, both voices sit apart from the alarm
	var n0: int = Audio.snd_obj_log.size()
	Audio._ks_crack_t = -99.0
	var c1: bool = Audio.keystone_crack(pl.global_position + Vector3(0, 0, -20), false)
	var c2: bool = Audio.keystone_crack(pl.global_position + Vector3(0, 0, -20))   # MAIN's phase-2 call + the poll: one crack
	Audio._ward_snd_t = -99.0
	var w1: bool = Audio.spawn_ward_warn()
	var w2: bool = Audio.spawn_ward_warn()
	var got_log: Array = Audio.snd_obj_log.slice(n0)
	var c_alarm := centroid(Audio._streams.get("alert"))
	var c_crack := centroid(Audio._streams.get("ks_crack"))
	var c_ward := centroid(Audio._streams.get("ward_buzz"))
	var apart := func(a: float, b: float) -> float: return absf(a - b) / maxf(b, 1.0)
	var st_ok: bool = Audio._streams.get("ks_crack") != null and absf(Audio._streams["ks_crack"].get_length() - 1.2) < 0.01   # 0.8 s until round 8; spec 9 AUDIO 6 item 2 makes it 1.2 s
	out.append(["late-game cues r8: log %s (second ward in 3 s blocked %s, double crack blocked %s); centroid alarm %.0f Hz, crack %.0f Hz (%.0f %% apart), ward buzz %.0f Hz (%.0f %% apart)" % [str(got_log), str(w1 and not w2), str(c1 and not c2), c_alarm, c_crack, 100.0 * apart.call(c_crack, c_alarm), c_ward, 100.0 * apart.call(c_ward, c_alarm)],
		got_log == ["crack", "ward"] and c1 and not c2 and w1 and not w2 and st_ok and apart.call(c_crack, c_alarm) >= 0.15 and apart.call(c_ward, c_alarm) >= 0.15])
	return out

## shoulder width as a fraction of the 16:9 frame width: clavicle-to-upperarm joints of both sides projected like
## framing() (+ a 0.06 m deltoid margin each side). A joint estimate; the rendered number needs a frame.
func shoulder_width(pl: Node) -> float:
	var m = pl.get("model")
	if m == null or m.get("skel") == null: return 0.0
	var sk: Skeleton3D = m.skel
	var cam: Camera3D = pl.cam
	var inv := cam.global_transform.affine_inverse()
	var tv := tan(deg_to_rad(cam.fov) * 0.5)
	var xs: Array = []
	for bn in ["upperarm_l", "upperarm_r"]:
		var bi := sk.find_bone(bn)
		if bi < 0: return 0.0
		var wp: Vector3 = sk.global_transform * sk.get_bone_global_pose(bi).origin
		var right: Vector3 = cam.global_transform.basis.x * (0.06 if bn.ends_with("_r") else -0.06)
		var c: Vector3 = inv * (wp + right)
		xs.append(0.5 + (c.x / -c.z) / (2.0 * tv * 16.0 / 9.0))
	return absf(float(xs[1]) - float(xs[0]))

# ---- round 9 SIDE A checks for the selftest (main.gd calls this once through iter_09/side_a_merge.py) ----
# NET-READY core (spec SIDE A 1, William msg 38597): HeroCommand bytes, the hero replay, NetIds, silent unknown sounds.
const REPLAY_TICKS := 600

## the scripted 600-tick command list of the replay test: walk, dash, jump, slide, fire at the dummy, ability 1
static func replay_commands(yaw0: float) -> Array:
	var out: Array = []
	for t in REPLAY_TICKS:
		var c := HeroCommand.new()
		c.tick = t + 1
		c.yaw = yaw0 + 0.15 * sin(t / 90.0)
		c.pitch = -0.02
		if t < 120: c.move = Vector2(0, 1)                       # walk forward 2 s
		elif t < 200: c.move = Vector2(0.7071, 0.7071)           # diagonal
		elif t < 360: c.move = Vector2(-1, 0)                    # strafe left
		else: c.move = Vector2(0, -1) if t < 420 else Vector2.ZERO
		if t == 130 or t == 131: c.press(HeroCommand.DASH)        # one press held 2 ticks = one dash
		if t == 140: c.press(HeroCommand.JUMP)                    # dash-jump window
		if t == 170: c.press(HeroCommand.JUMP)
		if t == 178: c.press(HeroCommand.JUMP)                    # double jump
		if t >= 240 and t < 300: c.press(HeroCommand.SLIDE)
		if t >= 430 and t < 560: c.press(HeroCommand.FIRE)        # at the dummy straight ahead
		if t == 470: c.press(HeroCommand.AB1)
		if t == 520: c.press(HeroCommand.RELOAD)
		c.quantize()
		out.append(c)
	return out

func _replay_reset(pl: Node, at: Vector3, yaw0: float) -> void:
	pl.global_position = at
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw0; pl.pitch = -0.02
	pl.stamina = float(pl.stamina_max)
	pl.ammo = pl.gun_mag
	pl._reloading = false; pl._reload_t = 0.0
	pl.ab_cd = [0.0, 0.0, 0.0, 0.0]
	pl._dash_t = 0.0; pl._since_dash = 9.0; pl._dash_dir = Vector3.ZERO
	pl._sliding = false; pl._slide_t = 0.0
	pl._fire_cd = 0.0; pl._recoil = 0.0; pl._burst = 0; pl._since_shot = 9.0
	pl._combat_t = 0.0; pl._air_jumps = 0
	pl.hp = pl.max_hp; pl.shield = 0.0
	pl._prev_buttons = 0
	pl._cam_low = 0.0; pl.cam.fov = pl.fov_base
	pl.damage_dealt = 0.0
	pl._speed_buff_t = 0.0; pl._speed_buff = 1.0; pl._overclock_t = 0.0; pl._capacitor_t = 0.0; pl._heal_t = 0.0
	for k in pl.item_cd.keys(): pl.item_cd[k] = 0.0
	pl.sprinting = false; pl.spawn_safe_t = 0.0; pl.alive = true
	Data.rng.seed = 909

func _replay_run(pl: Node, tree: SceneTree, at: Vector3, yaw0: float, cmds: Array) -> Dictionary:
	_replay_reset(pl, at, yaw0)
	await tree.physics_frame
	_replay_reset(pl, at, yaw0)
	_cp = []
	pl.command_source = func(h, t):
		var k := clampi(t - _t0, 0, cmds.size() - 1)
		if k == 425 and _dummy:   # the dummy goes 7 m in front of the hero (same spot in both runs if the runs agree)
			_dummy.global_position = h.global_position + Vector3(-sin(h.yaw), 0.0, -cos(h.yaw)) * 7.0 + Vector3(0, -0.2, 0)
		if k % 100 == 0: _cp.append("%d:%.3f,%.3f,%.3f" % [k, h.global_position.x, h.global_position.y, h.global_position.z])
		return cmds[k].duplicate_cmd()
	_t0 = pl.cmd_tick + 1
	for i in REPLAY_TICKS:
		await tree.physics_frame
	pl.command_source = Callable()
	print("[replay] checkpoints ", " ".join(_cp))
	return {"pos": pl.global_position, "ammo": pl.ammo, "cd": pl.ab_cd.duplicate(), "dmg": pl.damage_dealt,
		"stam": pl.stamina, "yaw": pl.yaw, "pitch": pl.pitch}
var _t0 := 0
var _cp: Array = []
var _dummy: Node3D = null

func side09a(main: Node) -> Array:
	var out: Array = []
	var tree: SceneTree = main.get_tree()
	var pl: Node = main.player
	# 1. HeroCommand round trip through 16 bytes
	var c := HeroCommand.new()
	c.tick = 123456; c.move = Vector2(0.7071, -0.25); c.yaw = 1.2345678; c.pitch = -0.3125
	c.buttons = HeroCommand.FIRE | HeroCommand.DASH | HeroCommand.AB3 | HeroCommand.ALT | HeroCommand.ITEM2
	c.quantize()
	var bytes := c.to_bytes()
	var back := HeroCommand.from_bytes(bytes)
	out.append(["HeroCommand round-trips through to_bytes (%d bytes, buttons %d -> %d, move %s -> %s)" % [bytes.size(), c.buttons, back.buttons, str(c.move), str(back.move)],
		bytes.size() <= 16 and c.equals(back)])
	# 2. hero replay: the same 600 commands twice from the same start -> same end (rivals frozen, a dummy ahead)
	var frozen: Array = []
	for g in ["bot", "creep", "tower", "orb"]:
		for n in tree.get_nodes_in_group(g):
			if is_instance_valid(n) and n.process_mode != Node.PROCESS_MODE_DISABLED:
				frozen.append([n, n.process_mode]); n.process_mode = Node.PROCESS_MODE_DISABLED
	var was_bot: bool = pl.bot_mode
	pl.bot_mode = false
	# a test arena of its own far off the map (a fresh floor box each run): physics queries in the shared map depend on
	# the broadphase history (first try on the Midway lane: same inputs, landing one tick apart between runs)
	var at: Vector3 = Vector3(600.0, 40.3, 600.0)
	var yaw0 := 0.0
	var dummy := StaticBody3D.new()
	var gs := GDScript.new()
	gs.source_code = "extends StaticBody3D\nvar team := %d\nvar alive := true\nvar taken := 0.0\nfunc take_damage(a: float, _ft: int, _c := false, _hp := Vector3.ZERO) -> void:\n\ttaken += a\n" % (1 - int(pl.team))
	gs.reload()
	dummy.set_script(gs)
	dummy.collision_layer = 2
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(6, 3, 1); cs.shape = bx; cs.position.y = 1.5
	dummy.add_child(cs)
	main.add_child(dummy)
	dummy.add_to_group("unit")
	var cmds := replay_commands(yaw0)
	var runs: Array = []
	_dummy = dummy
	var home: Vector3 = pl.global_position
	for k in 3:   # run 0 = warm-up (lets anything fired before the freeze land), runs 1 and 2 are compared
		dummy.global_position = at + Vector3(0, -50.0, 0)
		var fl := StaticBody3D.new()
		fl.collision_layer = 1
		var fcs := CollisionShape3D.new(); var fbx := BoxShape3D.new(); fbx.size = Vector3(240, 2, 240); fcs.shape = fbx
		fl.add_child(fcs)
		main.add_child(fl)
		fl.global_position = at + Vector3(0, -1.3, 0)
		var r: Dictionary = await _replay_run(pl, tree, at, yaw0, cmds)
		if k > 0: runs.append(r)
		main.remove_child(fl)
		fl.free()
	pl.global_position = home
	pl.velocity = Vector3.ZERO
	_dummy = null
	dummy.queue_free()
	for f in frozen:
		if is_instance_valid(f[0]): f[0].process_mode = f[1]
	pl.bot_mode = was_bot
	var a: Dictionary = runs[0]; var b: Dictionary = runs[1]
	var dpos: float = (a.pos as Vector3).distance_to(b.pos)
	var cd_same := true
	for i in 4: cd_same = cd_same and absf(float(a.cd[i]) - float(b.cd[i])) < 0.0001
	var moved: float = (a.pos as Vector3).distance_to(at)
	out.append(["hero replay: 600 scripted commands twice -> end %.4f m apart (moved %.1f m), ammo %d/%d, cooldowns same %s, damage %.1f/%.1f" % [dpos, moved, a.ammo, b.ammo, str(cd_same), a.dmg, b.dmg],
		dpos <= 0.001 and moved > 3.0 and a.ammo == b.ammo and cd_same and absf(float(a.dmg) - float(b.dmg)) < 0.01 and float(a.dmg) > 0.0 and is_equal_approx(float(a.stam), float(b.stam))])
	# 3. NetIds: every hero has its own id, the player first; node_of() is null once a grunt is gone
	var hs: Array = main.all_heroes()
	var ids: Array = []
	for h in hs: ids.append(NetIds.id_of(h))
	var uniq := {}
	for i in ids: uniq[i] = true
	var g = null
	for n in tree.get_nodes_in_group("creep"):
		if is_instance_valid(n) and NetIds.id_of(n) > 0: g = n; break
	var made_tmp := false
	if g == null:
		g = Node3D.new(); main.add_child(g); NetIds.register(g, "grunt"); made_tmp = true
	var gid := NetIds.id_of(g)
	var found_before: bool = NetIds.node_of(gid) == g
	g.get_parent().remove_child(g)
	g.free()
	await tree.process_frame
	var sorted_ids := ids.duplicate(); sorted_ids.sort()
	var one_to_n := true
	for i in sorted_ids.size(): one_to_n = one_to_n and int(sorted_ids[i]) == i + 1
	var hero_ids_ok: bool = hs.size() >= 2 and uniq.size() == ids.size() and one_to_n and int(ids[0]) == 1
	out.append(["NetIds: %d heroes ids %s (1..n, player = 1: %s); grunt id %d found %s, null after it is gone %s (%s)" % [hs.size(), str(ids), str(hero_ids_ok), gid, str(found_before), str(NetIds.node_of(gid) == null), "temp node" if made_tmp else "real grunt"],
		hero_ids_ok and gid > 0 and found_before and NetIds.node_of(gid) == null and NetIds.count("hero") == hs.size()])
	# 5. hero.lane on the player (QA 8 bug 4), set in the fixed tick
	var lanes_got: Array = []
	var keep_pos: Vector3 = pl.global_position
	for x in [-28.0, 3.0, 31.0]:
		pl.global_position = Vector3(x, keep_pos.y, keep_pos.z)
		await tree.physics_frame
		await tree.physics_frame
		lanes_got.append(pl.lane)
	pl.global_position = keep_pos
	out.append(["hero.lane: player at x -28 / 3 / 31 -> lanes %s (want [0, 1, 2])" % str(lanes_got), lanes_got == [0, 1, 2]])
	# 6. Tab board (QA 8 bug 2) with real key events: Tab held -> Esc (pause) -> hidden; shop open -> Tab -> stays hidden
	var hud = main.hud
	if hud and hud.has_method("board_allowed") and InputMap.has_action("scoreboard"):
		var st0: int = main.state
		var tab := InputEventKey.new(); tab.physical_keycode = KEY_TAB; tab.keycode = KEY_TAB; tab.pressed = true
		main.state = 1
		Input.parse_input_event(tab); Input.flush_buffered_events()
		await tree.process_frame
		await tree.process_frame
		var opened: bool = hud.board_open()
		var esc := InputEventKey.new(); esc.physical_keycode = KEY_ESCAPE; esc.keycode = KEY_ESCAPE; esc.pressed = true
		Input.parse_input_event(esc); Input.flush_buffered_events()
		await tree.process_frame
		await tree.process_frame
		var paused_state: int = main.state
		if paused_state == 1: main.state = 2   # Esc did not pause in this harness: put PAUSE in by hand, the HUD rule is what is tested
		await tree.process_frame
		await tree.process_frame
		var hidden_on_pause: bool = not hud.board_open()
		var tab_up := tab.duplicate(); tab_up.pressed = false
		Input.parse_input_event(tab_up); Input.flush_buffered_events()
		var esc_up := esc.duplicate(); esc_up.pressed = false
		Input.parse_input_event(esc_up); Input.flush_buffered_events()
		await tree.process_frame
		if paused_state == 2 and main.has_method("on_pause_key"):
			main.on_pause_key()   # Esc again: resume
			await tree.process_frame
		main.state = 3   # SHOP
		Input.parse_input_event(tab); Input.flush_buffered_events()
		await tree.process_frame
		await tree.process_frame
		var hidden_in_shop: bool = not hud.board_open()
		Input.parse_input_event(tab_up); Input.flush_buffered_events()
		await tree.process_frame
		main.state = st0
		tree.paused = false
		out.append(["Tab board: Tab in PLAY opens %s; Esc (state %d) -> hidden %s; Tab in the shop -> stays hidden %s" % [str(opened), paused_state, str(hidden_on_pause), str(hidden_in_shop)],
			opened and hidden_on_pause and hidden_in_shop])
	# 4. unknown sound names (MAIN's den/crate/idol calls before the merge) are silent no-ops
	var ok_unknown: bool = not Audio.play_at("no_such_sound_r9", pl.global_position)
	Audio.play("no_such_sound_r9"); Audio.play_ui("no_such_sound_r9")
	out.append(["unknown sound names are silent no-ops (play_at -> %s)" % str(not ok_unknown), ok_unknown])
	return out

# ---------------- round 10 SIDE A 1 ----------------
# Spec 10 MAIN 2 acceptance cases A-E, played through the real fire paths: the player's gun (HeroCommand FIRE on its
# own physics tick, the same _try_fire -> _fire -> deal_hit path a mouse click takes) and a bot hero's own _shoot()
# projectile. Called from main._selftest_phase2 (side_a_merge.py) while `pr` is the attackers' target Keystone in
# phase 2 and every hero is frozen. Everything touched is put back.
func _aim_cmd(pl: Node, target: Vector3) -> HeroCommand:
	var c := HeroCommand.new()
	var from: Vector3 = pl.cam.global_position
	var d := target - from
	c.yaw = atan2(-d.x, -d.z)
	c.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	return c

func _gun_once(main: Node, pl: Node, pr: Node, at: Vector3) -> float:
	var tree: SceneTree = main.get_tree()
	pl.global_position = at
	pl.velocity = Vector3.ZERO
	var aim: Vector3 = pr.global_position + Vector3(0, 2.0, 0)
	for i in 6:   # land, and let the camera take the look
		pl.apply_command(_aim_cmd(pl, aim))
		await tree.physics_frame
	pl.global_position = at
	pl.ammo = pl.gun_mag; pl._reloading = false; pl._reload_t = 0.0; pl._fire_cd = 0.0
	pl._burst = 0; pl._capacitor_t = 0.0; pl._sliding = false; pl.alive = true
	var c := _aim_cmd(pl, aim)
	c.press(HeroCommand.FIRE)
	var hp0: float = pr.hp
	pl.apply_command(c)
	await tree.physics_frame
	var nf := HeroCommand.new(); nf.yaw = c.yaw; nf.pitch = c.pitch
	pl.apply_command(nf)   # release FIRE: exactly one shot
	await tree.physics_frame
	return hp0 - pr.hp

func ring_cases(main: Node, pr: Node) -> Array:
	var out: Array = []
	var tree: SceneTree = main.get_tree()
	var pl: Node = main.player
	var away := signf(pr.global_position.z)       # +1: the Keystone is at +z, attackers come from -z
	var kp: Vector3 = pr.global_position
	var heroes: Array = main.all_heroes()
	var saved: Array = []
	for h in heroes: saved.append([h, h.global_position, h.alive, h.process_mode])
	var hp_save: float = pr.hp
	var mt_save: float = main.match_time
	var gd_save: float = pl.gun_damage
	var bot_save: bool = pl.bot_mode
	var cap_save: float = pl._capacitor_t
	pl.bot_mode = false
	pl.process_mode = Node.PROCESS_MODE_INHERIT
	pl.gun_damage = 100.0
	pr.hp = pr.max_hp * 0.35
	pr._invuln_until = -1.0
	main.match_time = pr.phase2_at + Tower.CRACK_INVULN + 1.0
	var reds: Array = heroes.filter(func(h): return h.team != pl.team and h != pl)
	var blues: Array = heroes.filter(func(h): return h.team == pl.team and h != pl)
	for h in heroes:
		if h != pl: h.global_position = Vector3(kp.x + 60.0, 0, kp.z - away * 30.0)
	var full: float = 100.0 * pr.hero_mult()
	var inside := kp + Vector3(0, 0.5, -away * 5.0)
	var outside := kp + Vector3(0, 0.5, -away * 15.0)
	# A: shooter 5 m inside, team mate 20 m outside, 0 defenders -> full
	blues[0].global_position = kp + Vector3(16.0, 0, -away * 12.0)
	var a: float = await _gun_once(main, pl, pr, inside)
	# B: shooter 15 m outside, team mate inside -> 0
	blues[0].global_position = kp + Vector3(5.0, 0, -away * 3.0)
	var b: float = await _gun_once(main, pl, pr, outside)
	blues[0].global_position = kp + Vector3(16.0, 0, -away * 12.0)
	# C: shooter inside, 1 defender in the ring (behind the Keystone, off the line of fire) -> x0.5
	reds[0].alive = true; reds[0].global_position = kp + Vector3(-4.0, 0, away * 4.0)
	var c: float = await _gun_once(main, pl, pr, inside)
	# D: shooter inside, 2 defenders -> 0, and x0.25 after the fray when MAIN 2 item 4 is in (KS_FRAY_AFTER)
	reds[1].alive = true; reds[1].global_position = kp + Vector3(4.0, 0, away * 4.0)
	var d: float = await _gun_once(main, pl, pr, inside)
	var consts: Dictionary = pr.get_script().get_script_constant_map()
	var fray_in: bool = consts.has("KS_FRAY_AFTER")
	var d_fray := -1.0
	if fray_in:
		main.match_time = pr.phase2_at + float(consts["KS_FRAY_AFTER"]) + 1.0
		await tree.physics_frame
		d_fray = await _gun_once(main, pl, pr, inside)
		main.match_time = pr.phase2_at + Tower.CRACK_INVULN + 1.0
		if pr.get("_frayed") != null: pr.set("_frayed", false)
	reds[0].global_position = Vector3(kp.x + 60.0, 0, kp.z - away * 30.0)
	reds[1].global_position = Vector3(kp.x + 60.0, 0, kp.z - away * 30.0)
	pl.global_position = kp + Vector3(30.0, 0.5, -away * 25.0)
	# E: a bot hero's own shot fired from 5 m inside; the bot steps out to 20 m before it lands -> full
	var sb = blues[0]
	sb.global_position = kp + Vector3(0, 0, -away * 5.0)
	sb._capacitor_t = 0.0
	var e_hp0: float = pr.hp
	var pdmg: float = sb.atk_dmg * (1.0 + sb.gun_pct)
	sb._shoot(pr)
	sb.global_position = kp + Vector3(0, 0, -away * 20.0)
	for i in 30: await tree.physics_frame
	var e: float = e_hp0 - pr.hp
	var e_full: float = pdmg * pr.hero_mult()
	# put everything back
	for s in saved:
		s[0].global_position = s[1]; s[0].alive = s[2]; s[0].process_mode = s[3]
	pl.gun_damage = gd_save; pl.bot_mode = bot_save; pl._capacitor_t = cap_save
	pr.hp = hp_save
	main.match_time = mt_save
	var near := func(x: float, want: float) -> bool: return absf(x - want) <= maxf(0.5, want * 0.01)
	out.append(["ring A (player's gun, real FIRE command): shooter 5 m inside, team mate 20 m outside, 0 defenders -> %.1f (full %.1f)" % [a, full], near.call(a, full)])
	out.append(["ring B (player's gun): shooter 15 m outside, team mate inside -> %.1f (want 0)" % b, near.call(b, 0.0)])
	out.append(["ring C (player's gun): shooter inside, 1 defender -> %.1f (want %.1f)" % [c, full * 0.5], near.call(c, full * 0.5)])
	if fray_in:
		out.append(["ring D (player's gun): shooter inside, 2 defenders -> %.1f (want 0); after the fray -> %.1f (want %.1f)" % [d, d_fray, full * 0.25], near.call(d, 0.0) and near.call(d_fray, full * 0.25)])
	else:
		out.append(["ring D (player's gun): shooter inside, 2 defenders -> %.1f (want 0); fray: KS_FRAY_AFTER not in tower.gd yet (MAIN 2 item 4)" % d, near.call(d, 0.0)])
	out.append(["ring E (bot hero's own _shoot projectile): fired 5 m inside, shooter at 20 m when it lands -> %.1f (full %.1f)" % [e, e_full], e_full > 0.0 and near.call(e, e_full)])
	return out

# Idol buffs survive the shop (QA 9 S2): one idol of each kind through Breakable.give_idol (the claim path), then a
# purchase and a sale; weapon / health / arcane / move speed equal before and after both.
func side10a(main: Node) -> Array:
	var out: Array = []
	var pl: Node = main.player
	var keep_items: Array = pl.items_owned.duplicate()
	var keep_shards: int = pl.shards
	var keep_meta: Dictionary = pl.get_meta("idol_buffs", {}).duplicate()
	var keep_hp: float = pl.hp
	pl.items_owned.clear()
	pl.set_meta("idol_buffs", {})
	pl.apply_items()
	for ik in ["weapon", "health", "arcane", "move", "weapon"]:
		Breakable.give_idol(pl, ik, null)
	var before := [pl.gun_damage, pl.max_hp, pl.arcane, pl.move_speed]
	var item: Dictionary = {}
	for it in Data.ITEMS:
		if it.cost <= 2000 and not it.has("active"): item = it; break
	pl.shards = 99999
	var bought: bool = pl.buy_item(item)
	var with_item := [pl.gun_damage, pl.max_hp, pl.arcane, pl.move_speed]
	pl.sell_item(item)
	var after := [pl.gun_damage, pl.max_hp, pl.arcane, pl.move_speed]
	var same := true
	for i in 4: same = same and is_equal_approx(float(before[i]), float(after[i]))
	# with the item on, each idol stat is still above the plain item build (the buff is not dropped by the purchase)
	pl.set_meta("idol_buffs", {})
	if not pl.owns(item.id): pl.buy_item(item)
	pl.apply_items()
	var plain := [pl.gun_damage, pl.max_hp, pl.arcane, pl.move_speed]
	var kept_with_item := true
	for i in 4: kept_with_item = kept_with_item and float(with_item[i]) > float(plain[i]) + 0.0001
	pl.sell_item(item)
	# restore
	pl.items_owned = keep_items
	pl.set_meta("idol_buffs", keep_meta)
	pl.apply_items()
	pl.shards = keep_shards
	pl.hp = keep_hp
	out.append(["idol buffs after purchase and after sale (2 weapon, 1 health, 1 arcane, 1 move; item %s bought %s): before %s / after sale %s, idols kept with the item on %s" % [str(item.get("id", "?")), str(bought), _fmt4(before), _fmt4(after), str(kept_with_item)],
		bought and same and kept_with_item])
	# SIDE A 2 items 1 + 3: minimap lanes from Data.lane_polyline (3, distinct colours, outer lanes bow) and den marks
	var tree: SceneTree = main.get_tree()
	var mm = main.hud.h.minimap
	var dens: Array = tree.get_nodes_in_group("den").filter(func(d): return is_instance_valid(d))
	var cd = null
	var cd_keep := []
	for d in dens:
		if not d.alive: cd = d; break
	if cd == null and dens.size() > 0: cd = dens[0]
	if cd: cd_keep = [cd.alive, cd.cleared_n]; cd.alive = false; cd.cleared_n = maxi(1, int(cd.cleared_n))
	var ld = null
	for d in dens:
		if d != cd: ld = d; break
	var ld_keep: bool = ld.alive if ld else false
	if ld: ld.alive = true
	mm.queue_redraw()
	await tree.process_frame
	await tree.process_frame
	var bow: Dictionary = HudCheck.minimap_bow(mm)
	var dn: Dictionary = mm.last.get("dens", {})
	var dpx: Dictionary = mm.last.get("den_px", {})
	if cd: cd.alive = cd_keep[0]; cd.cleared_n = cd_keep[1]
	if ld: ld.alive = ld_keep
	var px_ok := true
	for tr in dpx: px_ok = px_ok and is_equal_approx(float(dpx[tr]), {1: 4.0, 2: 6.0, 3: 8.0}.get(int(tr), -1.0))
	var fits: bool = 2.0 * mm.hx * mm.sc <= mm.W + 0.5 and 2.0 * mm.hz * mm.sc <= mm.H + 0.5
	out.append(["minimap r10: %d lane polylines, colours distinct %s, outer lanes %.1f px apart at z 0 vs %.1f px at the gates (ratio %.2f, want >= 2.0); map %.0f x %.0f m fits %s" % [bow.polylines, str(bow.distinct), bow.mid_px, bow.gate_px, bow.ratio, 2.0 * mm.hx, 2.0 * mm.hz, str(fits)],
		bow.polylines == 3 and bow.distinct and bow.ratio >= 2.0 and fits and is_equal_approx(mm.hx, 54.0)])
	out.append(["minimap den marks by tier: %d dens drawn of %d (live %d / cleared %d / not open %d), px by tier %s (want 4 / 6 / 8)" % [int(dn.get("live", 0)) + int(dn.get("cleared", 0)) + int(dn.get("dormant", 0)), dens.size(), int(dn.get("live", 0)), int(dn.get("cleared", 0)), int(dn.get("dormant", 0)), str(dpx)],
		dens.size() > 0 and int(dn.get("live", 0)) + int(dn.get("cleared", 0)) + int(dn.get("dormant", 0)) == dens.size() and int(dn.get("cleared", 0)) >= 1 and int(dn.get("live", 0)) >= 1 and px_ok and dpx.size() >= 2])
	# SIDE A 2 item 4: damage numbers only at the hit point on screen, never for a (0,0,0) hit, at most 12 at once
	var ov: Node = Juice.overlay
	var patched: bool = Juice.get_script().source_code.contains("GameHUD.dmg_number_ok(")
	var n_zero := -1; var n_behind := -1; var n_cap := -1
	if patched and is_instance_valid(ov) and is_instance_valid(Juice.cam):
		var bp: bool = Juice.by_player
		Juice.by_player = true
		var cnt := func() -> int: return ov.get_children().filter(func(c): return c.is_in_group("dmg_number") and not c.is_queued_for_deletion()).size()
		for c in ov.get_children():
			if c.is_in_group("dmg_number"): c.remove_from_group("dmg_number"); c.queue_free()
		Juice.damage_number(Vector3.ZERO, 50.0)
		n_zero = cnt.call()
		var cam3: Camera3D = Juice.cam
		Juice.damage_number(cam3.global_position + cam3.global_basis.z * 10.0, 50.0)   # behind the camera
		Juice.damage_number(cam3.global_position - cam3.global_basis.z * 10.0 + cam3.global_basis.x * 400.0, 50.0)   # far off to the side
		n_behind = cnt.call()
		for i in 20:
			Juice.damage_number(cam3.global_position - cam3.global_basis.z * 12.0 + cam3.global_basis.x * (i - 10) * 0.25 + cam3.global_basis.y * (i % 3) * 0.4, 10.0 + i)
		n_cap = cnt.call()
		Juice.by_player = bp
		for c in ov.get_children():
			if c.is_in_group("dmg_number"): c.remove_from_group("dmg_number"); c.queue_free()
	out.append(["damage numbers: juice.gd patch in %s; a (0,0,0) hit -> %d numbers (want 0), behind / off the frame -> %d (want 0), 20 hits in view -> %d on screen (want 12)" % [str(patched), n_zero, n_behind, n_cap],
		patched and n_zero == 0 and n_behind == 0 and n_cap == 12])
	# SIDE A 3 item 2: Audio.play("win") during the end fade waits, then the own 3 s stinger plays on the Music bus
	var au = main.get_node_or_null("/root/Audio")
	var pend := "?"; var playing := "?"; var lw := 0.0; var ll := 0.0
	if au and au.has_method("queue_end_sting"):
		var was_f: bool = au._fading
		au._fading = true
		au.play("win", -2.0)
		pend = au.end_sting_pending()
		au._fading = false
		au._play_end_sting()   # what _end_fade_done does once the fade is over
		playing = au.end_sting_playing()
		var bus: String = au._end_p.bus if au._end_p else "?"
		if au._end_p: au._end_p.stop()
		au._fading = was_f
		var sw = au._streams.get("end_win"); var sl = au._streams.get("end_lose")
		lw = sw.get_length() if sw else 0.0
		ll = sl.get_length() if sl else 0.0
		pend += " / bus " + bus
	out.append(["end stingers: play(\"win\") during the end fade -> pending %s, after the fade -> playing %s; end_win %.2f s, end_lose %.2f s (want >= 2.5)" % [pend, playing, lw, ll],
		pend.begins_with("end_win / bus Music") and playing == "end_win" and lw >= 2.5 and ll >= 2.5])
	return out

func _fmt4(a: Array) -> String:
	return "[%.2f, %.0f, %.2f, %.3f]" % [float(a[0]), float(a[1]), float(a[2]), float(a[3])]

# ---------------- round 11 SIDE A (spec 11 SIDE A 1-2): map remark finished + lane rails ----------------
# Colliders (StaticBody3D boxes on layer 1) per zone, objectives (group "tower") and the ground (top <= min_top) left out.
# Returns [[label, centre, half size, top, footprint points]] for every box collider.
func _boxes11(main: Node, min_top: float) -> Array:
	var out: Array = []
	for sb in main.find_children("*", "StaticBody3D", true, false):
		if not (sb.collision_layer & 1): continue
		var a: Node = sb
		var objective := false
		while a and a != main:
			if a.is_in_group("tower"): objective = true; break
			a = a.get_parent()
		if objective: continue
		for cs in sb.get_children():
			if not (cs is CollisionShape3D) or not (cs.shape is BoxShape3D) or cs.disabled: continue
			var gt: Transform3D = cs.global_transform
			var hs: Vector3 = (cs.shape as BoxShape3D).size * 0.5
			var top := -INF
			var pts: Array = []
			for ix in 5:
				for iz in 5:
					for iy in [-1.0, 1.0]:
						var p: Vector3 = gt * Vector3((float(ix) / 2.0 - 1.0) * hs.x, iy * hs.y, (float(iz) / 2.0 - 1.0) * hs.z)
						top = maxf(top, p.y)
						if iy > 0.0: pts.append(p)
			if top <= min_top: continue
			out.append(["%s/%s" % [sb.name, cs.name], gt.origin, hs, top, pts])
	return out

func side11a(main: Node) -> Array:
	var out: Array = []
	var w: Node = main.world
	# 1. plaza clear 16 m: no collider (objectives aside) within 16 m of either Keystone centre
	var plaza: Array = []
	for b in _boxes11(main, 0.3):
		for p in b[4]:
			if World.in_plaza(p):
				plaza.append("%s at %s" % [b[0], str((b[1] as Vector3).snapped(Vector3.ONE * 0.1))]); break
	out.append(["round 11 SIDE A 1 plaza clear 16 m: colliders within 16 m of a Keystone centre = %d (target 0) %s; houses left out %s" % [plaza.size(), str(plaza.slice(0, 3)), str(w.skipped_houses)], plaza.is_empty()])
	# 2. spawn clear 6 m: no collider taller than 1.2 m within 6 m in front of any of the six spawn points (50 degree cone)
	var spawn: Array = []
	for b in _boxes11(main, 1.2):
		var hit := false
		for p in b[4]:
			for sgn in [1.0, -1.0]:
				for ln in 3:
					var sp := Vector3((float(ln) - 1.0) * 6.0, 0, Data.SPAWN_Z * sgn)
					var d := Vector2(p.x - sp.x, p.z - sp.z)
					if d.length() >= World.SPAWN_VIEW_R: continue
					var ahead: float = -d.y * sgn
					if d.length() < 0.01 or (ahead > 0.0 and ahead >= d.length() * cos(deg_to_rad(50.0))): hit = true
		if hit: spawn.append("%s at %s" % [b[0], str((b[1] as Vector3).snapped(Vector3.ONE * 0.1))])
	out.append(["round 11 SIDE A 1 spawn clear 6 m: colliders > 1.2 m within 6 m in front of a spawn point = %d (target 0) %s" % [spawn.size(), str(spawn.slice(0, 3))], spawn.is_empty()])
	# 3. first-meet zone clear 3 m: no collider within 3 m of a lane centre line for |z| <= 8 (heroes and grunts are
	#    CharacterBody3D, not counted)
	var meet: Array = []
	for b in _boxes11(main, 0.3):
		var hit := false
		for p in b[4]:
			if absf(p.z) > World.MEET_Z: continue
			for l in 3:
				if absf(p.x - Data.lane_x(l, p.z)) < World.MEET_CLEAR: hit = true
		if hit: meet.append("%s at %s" % [b[0], str((b[1] as Vector3).snapped(Vector3.ONE * 0.1))])
	out.append(["round 11 SIDE A 1 first-meet zone clear 3 m: colliders within 3 m of a lane centre for |z| <= 8 = %d (target 0) %s" % [meet.size(), str(meet.slice(0, 3))], meet.is_empty()])
	# 4. lane stripes: unshaded, albedo = the lane colour, no emission, 1.0 m wide
	var st_ok := true
	var st_txt: Array = []
	for l in 3:
		var m: StandardMaterial3D = w._part_mat.get("stripe_%d" % l)
		var xs: Array = w._parts.get("stripe_%d" % l, [])
		var wid: float = (xs[0] as Transform3D).basis.x.length() if not xs.is_empty() else 0.0
		var ok: bool = m != null and m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and not m.emission_enabled and m.albedo_color.is_equal_approx(Data.LANE_COLORS[l]) and absf(wid - 1.0) < 0.01
		st_ok = st_ok and ok
		st_txt.append("%d:%s w %.2f" % [l, "ok" if ok else "BAD", wid])
	out.append(["round 11 SIDE A 1 lane stripes unshaded, lane colour, no emission, 1.0 m (%s)" % ", ".join(st_txt), st_ok])
	# 5. outside the lozenge: flat dark ground mesh
	var om: MeshInstance3D = w.outside_mesh
	var o_ok: bool = om != null and is_instance_valid(om) and (om.material_override as StandardMaterial3D).albedo_color.is_equal_approx(World.C_OUTSIDE) and int(w.stats.get("outside_tris", 0)) >= 20
	out.append(["round 11 SIDE A 1 ground outside the lozenge #15171C (%d triangles), look-only parts left out of plaza / sight line / spawn view %d" % [int(w.stats.get("outside_tris", 0)), int(w.skipped_parts)], o_ok])
	# 6. rails (SIDE A 2)
	if has_method("rails11a"):
		for c in await call("rails11a", main): out.append(c)
	return out

# ---------------- round 11 SIDE A 2: lane rails (rail.gd + player.gd riding) ----------------
func _rail11(tree: SceneTree, t: int, l: int) -> Node:
	for r in tree.get_nodes_in_group("rail"):
		if int(r.team) == t and int(r.lane) == l: return r
	return null

func _cmd11(pl: Node, buttons: int) -> HeroCommand:
	var c := HeroCommand.new()
	c.yaw = pl.yaw; c.pitch = pl.pitch; c.buttons = buttons
	return c

# stand on the road at flat distance d to the team's right of the cable at arc s, on the ground, nothing pressed
func _stand11(pl: Node, r: Node, s: float, d: float) -> void:
	var c: Vector3 = r.point_at(s)
	var dir: Vector3 = r.dir_at(s); dir.y = 0.0; dir = dir.normalized()
	var right := dir.cross(Vector3.UP).normalized()
	pl.velocity = Vector3.ZERO
	pl.global_position = Vector3(c.x + right.x * d, 0.05, c.z + right.z * d)
	for i in 6:
		pl.apply_command(_cmd11(pl, 0))
		await pl.get_tree().physics_frame

func _press11(pl: Node, b: int) -> void:
	pl.apply_command(_cmd11(pl, b))
	await pl.get_tree().physics_frame
	pl.apply_command(_cmd11(pl, 0))
	await pl.get_tree().physics_frame

func rails11a(main: Node) -> Array:
	var out: Array = []
	var tree := main.get_tree()
	var pl: Node = main.player
	var rails := tree.get_nodes_in_group("rail")
	var r := _rail11(tree, Data.BLUE, 0)    # Harbor, Covenant
	if rails.size() != 6 or r == null or pl == null or pl.get("riding") == null:
		out.append(["round 11 SIDE A 2 rails built: %d (target 6), player riding code %s" % [rails.size(), str(pl != null and pl.get("riding") != null)], false])
		return out
	var tps: float = float(Engine.physics_ticks_per_second)
	# 0. geometry: 6.0 m up, 1.5 m to the team's right, no collision object under any rail, posts >= 3 m off centre
	var geo_ok := true
	var geo: Array = []
	for rr in rails:
		var cols := 0
		for n in rr.find_children("*", "CollisionObject3D", true, false): cols += 1
		var side_err := 0.0
		var hy := 0.0
		for i in rr.path.size():
			var p: Vector3 = rr.path[i]
			hy = maxf(hy, absf(p.y - 6.0))
			var o: float = absf(p.x - Data.lane_x(int(rr.lane), p.z))
			if i > 0 and i < rr.path.size() - 1: continue
			side_err = maxf(side_err, absf(o - 1.5) if int(rr.lane) == 1 else 0.0)
		var post_min := INF
		for n in rr.get_children():
			if str(n.name).begins_with("Post"):
				var q: Vector3 = (n as Node3D).global_position
				post_min = minf(post_min, absf(q.x - Data.lane_x(int(rr.lane), q.z)))
		var nid: int = NetIds.id_of(rr)
		geo_ok = geo_ok and cols == 0 and hy < 0.01 and side_err < 0.05 and post_min >= 3.0 and nid > 0
		geo.append("%s %.1f m, %d posts (min %.1f m off), %d colliders, net id %d" % [rr.name, rr.length, rr.posts, post_min, cols, nid])
	out.append(["round 11 SIDE A 2 rails: 6 cables 6.0 m up, 1.5 m right of centre, posts >= 3 m off, no collider, spawned as entities: %s" % "; ".join(geo), geo_ok])
	# keep and isolate the player (no bot shot may knock the rider off during the timing lines)
	var keep_pos: Vector3 = pl.global_position
	var keep_hp: float = pl.hp
	var keep_bot: bool = pl.bot_mode
	var keep_src: Callable = pl.command_source
	pl.bot_mode = false
	pl.command_source = Callable()
	pl.spawn_safe_t = 60.0
	pl.rail_lock_t = 0.0; pl.rail_hurt_t = 9.0
	# round 11 MAIN (merge): in the full selftest enemy units are alive by now and the ride's FIRE ends the spawn
	# protection, so a stray hit knocked the rider off (ride 10.2 m/s, "still riding false"). Freeze every other unit,
	# hero, projectile, patch and orb for the timing lines (restored at the end), as the MAIN 0 beam probe does.
	var frozen11: Array = []
	for g in ["unit", "hero", "projectile", "fire_patch", "orb", "tower"]:
		for nd in tree.get_nodes_in_group(g):
			if is_instance_valid(nd) and nd != pl and nd.process_mode != Node.PROCESS_MODE_DISABLED:
				frozen11.append([nd, nd.process_mode]); nd.process_mode = Node.PROCESS_MODE_DISABLED
	# 1. mount within 4 m: 4.5 m -> no mount (a plain jump), 3.6 m -> mount
	await _stand11(pl, r, 6.0, 4.5)
	var hint_far: bool = pl.rail_hint
	await _press11(pl, HeroCommand.JUMP)
	var far_rides: bool = pl.riding
	for i in int(tps * 1.2):
		pl.apply_command(_cmd11(pl, 0)); await tree.physics_frame
	await _stand11(pl, r, 6.0, 3.6)
	var hint_near: bool = pl.rail_hint
	var floor_ok: bool = pl.is_on_floor()
	await _press11(pl, HeroCommand.JUMP)
	var near_rides: bool = pl.riding
	out.append(["round 11 SIDE A 2 mount within 4 m: at 3.6 m jump -> riding %s (on floor %s, hint %s); at 4.5 m -> riding %s (hint %s)" % [str(near_rides), str(floor_ok), str(hint_near), str(far_rides), str(hint_far)],
		near_rides and not far_rides and hint_near and not hint_far])
	# 2. speed over 2 s on a bent segment (after the 0.4 s rise)
	var rise_frames := 0
	while pl.riding and pl._rail_rise_t < 0.4 and rise_frames < 60:
		pl.apply_command(_cmd11(pl, 0)); await tree.physics_frame
		rise_frames += 1
	var s0: float = pl.rail_s
	var d0: Vector3 = r.dir_at(s0 + 0.01)
	var prev: Vector3 = pl.global_position
	var dist := 0.0
	var n := int(round(tps * 2.0))
	for i in n:
		pl.apply_command(_cmd11(pl, HeroCommand.FIRE if i % 20 < 10 else 0)); await tree.physics_frame
		dist += pl.global_position.distance_to(prev)
		prev = pl.global_position
	var d1: Vector3 = r.dir_at(pl.rail_s - 0.01)
	var bend: float = rad_to_deg(Vector2(d0.x, d0.z).angle_to(Vector2(d1.x, d1.z)))
	var spd: float = dist / 2.0
	out.append(["round 11 SIDE A 2 ride speed %.2f m/s over 2 s (target 14.0 +- 0.5; run 6.8), s %.1f -> %.1f m, bend %.1f deg (> 10), rise %.2f s, still riding %s, shooting allowed" % [spd, s0, pl.rail_s, absf(bend), rise_frames / tps, str(pl.riding)],
		absf(spd - 14.0) <= 0.5 and absf(bend) > 10.0 and pl.riding and absf(rise_frames / tps - 0.4) < 0.05])
	# 3. knock-off on 1 damage
	pl.spawn_safe_t = 0.0
	var hp0: float = pl.hp
	pl.take_damage(1.0, Data.RED)
	var knocked: bool = not pl.riding and pl.rail_last_off == "hit"
	pl.spawn_safe_t = 60.0
	out.append(["round 11 SIDE A 2 knock-off on 1 damage: riding %s, off by '%s', hp %.1f -> %.1f, lock %.1f s" % [str(pl.riding), pl.rail_last_off, hp0, pl.hp, pl.rail_lock_t], knocked and pl.rail_lock_t >= 2.99])
	# 4. remount lock 3 s (the hurt rule is cleared so only the lock is measured): count ticks until a mount is allowed,
	#    a press at 1.5 s does not mount, a press after the lock does
	pl.hp = keep_hp
	for i in int(tps * 0.6):
		pl.apply_command(_cmd11(pl, 0)); await tree.physics_frame
	await _stand11(pl, r, 6.0, 2.0)
	pl.rail_hurt_t = 9.0
	await _press11(pl, HeroCommand.JUMP)
	var early_rides: bool = pl.riding
	var lock_ticks := int(round((3.0 - pl.rail_lock_t) * tps))
	while pl.rail_lock_t > 0.0 and lock_ticks < int(tps * 5):
		pl.apply_command(_cmd11(pl, 0)); await tree.physics_frame
		lock_ticks += 1
	await _stand11(pl, r, 6.0, 2.0)
	pl.rail_hurt_t = 9.0
	await _press11(pl, HeroCommand.JUMP)
	var late_rides: bool = pl.riding
	out.append(["round 11 SIDE A 2 remount lock %.2f s (target 3.0): press inside the lock -> riding %s, after it -> riding %s" % [lock_ticks / tps, str(early_rides), str(late_rides)],
		absf(lock_ticks / tps - 3.0) <= 0.05 and not early_rides and late_rides])
	if pl.riding: pl.rail_off("jump")
	# 4b. no mount within 3 s of damage taken
	for i in int(tps * 1.0):
		pl.apply_command(_cmd11(pl, 0)); await tree.physics_frame
	await _stand11(pl, r, 6.0, 2.0)
	pl.rail_lock_t = 0.0
	pl.spawn_safe_t = 0.0
	pl.take_damage(1.0, Data.RED)
	pl.spawn_safe_t = 60.0
	await _press11(pl, HeroCommand.JUMP)
	var hurt_rides: bool = pl.riding
	out.append(["round 11 SIDE A 2 no mount within 3 s of damage: jump 2 ticks after a hit -> riding %s" % str(hurt_rides), not hurt_rides])
	if pl.riding: pl.rail_off("jump")
	pl.hp = keep_hp
	for i in int(tps * 1.0):
		pl.apply_command(_cmd11(pl, 0)); await tree.physics_frame
	# 5. real input (Space through the InputSampler) at the Harbor gate: time to mid map (z <= 0), then the ride end
	await _stand11(pl, r, 2.0, 2.0)
	pl.rail_lock_t = 0.0; pl.rail_hurt_t = 9.0
	var rides0: int = pl.rail_rides
	var ev := InputEventKey.new(); ev.keycode = KEY_SPACE; ev.physical_keycode = KEY_SPACE; ev.pressed = true
	Input.parse_input_event(ev); Input.flush_buffered_events()
	var t_mid := -1.0
	var ticks := 0
	var released := false
	var end_pos := Vector3.ZERO
	var was_riding := false
	while ticks < int(tps * 12.0):
		await tree.physics_frame
		ticks += 1
		if ticks == 2 and not released:
			var up := InputEventKey.new(); up.keycode = KEY_SPACE; up.physical_keycode = KEY_SPACE; up.pressed = false
			Input.parse_input_event(up); Input.flush_buffered_events()
			released = true
		if pl.riding: was_riding = true
		if t_mid < 0.0 and pl.global_position.z <= 0.0: t_mid = ticks / tps
		if was_riding and not pl.riding:
			end_pos = pl.global_position
			break
	var real_mount: bool = pl.rail_rides > rides0
	out.append(["round 11 SIDE A 2 real input: Space at the Harbor gate mounts (%s), gate -> mid map (z <= 0) in %.2f s (target <= 5.5)" % [str(real_mount), t_mid], real_mount and t_mid > 0.0 and t_mid <= 5.5])
	# 6. ride end >= 10 m before the nearest living enemy objective of the lane
	var near_obj := INF
	var near_name := "-"
	for o in tree.get_nodes_in_group("tower"):
		if not o.alive or int(o.team) == Data.BLUE or int(o.lane) != 0: continue
		if not (str(o.kind) in ["Bulwark", "Colossus", "Gatewarden"]): continue
		var fd: float = Vector2(end_pos.x, end_pos.z).distance_to(Vector2(o.global_position.x, o.global_position.z))
		if fd < near_obj:
			near_obj = fd
			near_name = "%s at z %.0f" % [o.kind, o.global_position.z]
	out.append(["round 11 SIDE A 2 ride end: off by '%s' at z %.1f, %.1f m before the nearest living enemy objective (%s; target >= 10)" % [pl.rail_last_off, end_pos.z, near_obj, near_name],
		pl.rail_last_off == "end" and near_obj >= 10.0 and near_obj < INF])
	# restore
	for i in int(tps * 1.0):
		pl.apply_command(_cmd11(pl, 0)); await tree.physics_frame
	pl.velocity = Vector3.ZERO
	pl.global_position = keep_pos
	pl.hp = keep_hp
	pl.bot_mode = keep_bot
	pl.command_source = keep_src
	for f in frozen11:
		if is_instance_valid(f[0]): f[0].process_mode = f[1]
	pl.spawn_safe_t = 0.0
	pl.rail_lock_t = 0.0
	print("[rails11a] ", " | ".join(out.map(func(c): return ("PASS " if c[1] else "FAIL ") + str(c[0]))))
	return out
