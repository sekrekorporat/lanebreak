extends Node3D
# LANEBREAK — game manager: builds the two-lane map, runs the match loop (waves, jungle, objectives,
# Keystone), hero select, HUD/shop/pause, kill feed, demo autopilot (--demo) and self-test (--selftest).

enum S { MENU, PLAY, PAUSE, SHOP, OVER }
var state: int = S.MENU

var player: Hero
var bots: Array = []
var hud: GameHUD
var menu: CanvasLayer
var overlay: CanvasLayer
var _panel: CanvasLayer

var wave_t := 3.0
var wave_interval := 20.0
var trickle_t := 0.0
var match_time := 0.0
var match_seed := 20261205   # round 9 NET-READY: --seed=<n>; the demo / ruler keep 20261205; Data.rng.seed = match_seed
var _ks_tick := -1
var team_kills := [0, 0]
var secured := 0
var creep_kills := 0
var towers := {}          # "team:kind:lane" -> Tower
var keystones := {}         # team -> Tower
var picked_hero := "vess"
var world: World
var obj_events: Array = []   # [match_time, "Hollow Bulwark Left", team] (round 4 MAIN 3: the lane pace line)

var demo := false
var selftest := false
var safe_gfx := false
var net_mode := ""        # "", "host", "join"
var demo_t := 0.0
var qa_view := ""
var _qa_done := false
var demo_phase := 0
var _last_log := 0.0
var _shots: Array = []        # --shots=2,5.5,9  (demo times to save PNGs, for look checks)
var _shot_dir := "/tmp/lb_shots"
var _shot_mode := false
var _clip_mode := false
var _clip_n := 0
var demo_end := 40.0
var demo_stage := ""         # round 11: --demo-stage=<mid|gates|siege|ring> starts the demo from a prepared mid-match state
var stage_def := 1           # defending team of the stage (Hollow; --stage-side=covenant mirrors it)
var demo_idle := false      # round 7 MAIN 1a item 4: --demo-idle, the hero never leaves spawn and gives no input
var demo_passive := false   # round 7 MAIN 1b item 4: --demo-passive, QA 6's newcomer harness (holds, shoots, buys)
var spawnkills := 0         # player deaths within 15 m of its own spawn while >= 1 own Colossus stands ([spawnkill])
# round 3 (MAIN 3): -- --bench runs the 60 s demo headless and prints mean / p95 ms per frame (process + physics).
# The wall-clock monitors only measure; nothing in the game reads them.
var bench := false
var _bench_ms: Array = []
var _bench_last_us := 0
var bench_nobots := false
var _perf_phys := 0.0     # sum of Performance TIME_PHYSICS_PROCESS (s) over bench frames
var _perf_proc := 0.0

const TEX := "res://assets/textures/"

func _ready() -> void:
	NetIds.reset()   # round 9 SIDE A 1 (NET-READY rule 3)
	randomize()
	_load_sens()
	get_tree().node_added.connect(_on_node_added)   # round 6 MAIN 2 item 1: characters on render layer 2 (fill light)
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	demo = "--demo" in args or "--bench" in args
	bench = "--bench" in args
	if bench:
		demo_end = 60.0
	Prof.on = "--prof" in args            # round 9 MAIN 1 item 1: per-script table at the end of the bench
	bench_nobots = "--bench-nobots" in args   # round 9 MAIN 1 item 1: bots' processing stopped (their cost = difference)
	if demo:
		seed(20261205)   # same map + same fights every demo run, so the fixed views compare round to round
		Data.rng.seed = 20261205   # gameplay draws (round 3: the merged 3D audio pool skips sounds by wall-clock timing)
	if "--ruler" in args:
		seed(20261205)   # round 4: the ruler's "lone hero ... seconds to die" read 5.28 / 5.60 s in two runs of v1.3
		Data.rng.seed = 20261205   # (bot aim error is a Data.rng draw): seeded, the line repeats
	selftest = "--selftest" in args
	safe_gfx = "--safegfx" in args   # the demo/fixed views use the shipping graphics (eval 1 SHOULD 3a); --safegfx opts out
	for a in args:
		if a.begins_with("--hero="): picked_hero = a.substr(7)
		if a.begins_with("--shots="):
			for x in a.substr(8).split(","): _shots.append(float(x))
			_shot_mode = true
		if a.begins_with("--shotdir="): _shot_dir = a.substr(10)
		if a.begins_with("--clip="):   # --clip=start,end[,fps]: save every frame in the window (ffmpeg joins them)
			var c := a.substr(7).split(",")
			var cf := 30.0 if c.size() < 3 else float(c[2])
			var ct := float(c[0])
			while ct <= float(c[1]):
				_shots.append(ct); ct += 1.0 / cf
			_shot_mode = true; _clip_mode = true
		if a.begins_with("--demo-end="): demo_end = float(a.substr(11))
		if a == "--demo-idle": demo_idle = true
		if a == "--demo-passive": demo_passive = true
		if a.begins_with("--pace="):   # round 11: --pace=key=value[,key=value] overrides Data.PACE for one take
			for kv in a.substr(7).split(","):
				var pr: PackedStringArray = kv.split("=")
				if pr.size() == 2 and Data.PACE.has(pr[0]):
					var old_v = Data.PACE[pr[0]]
					Data.PACE[pr[0]] = (pr[1] == "true") if old_v is bool else (int(pr[1]) if old_v is int else float(pr[1]))
					print("[pace] override %s=%s (was %s)" % [pr[0], str(Data.PACE[pr[0]]), str(old_v)])
		if a.begins_with("--demo-stage="): demo_stage = a.substr(13)   # round 11 MAIN 1 step 1: mid | gates | siege | ring
		if a == "--stage-side=covenant": stage_def = Data.BLUE
		if a.begins_with("--qa="): qa_view = a.substr(5)   # --qa=shop: the demo opens the shop at 1.5 s and keeps it open (fixed shop view)
	var seed_arg := ""   # round 9 SIDE A 1 item 5: --seed=<n> (tools/dettest.sh runs --seed=7)
	for a in args:
		if a.begins_with("--seed="): seed_arg = a.substr(7)
	if seed_arg != "":
		match_seed = int(seed_arg)
	elif not demo and not ("--ruler" in args):
		match_seed = randi()   # normal play: a fresh seed each match (was: Data.rng unseeded = random)
	if seed_arg != "" or not demo:
		seed(match_seed)
		Data.rng.seed = match_seed
	_build_world()
	_build_overlay()
	hud = GameHUD.new()
	add_child(hud)
	hud.process_mode = Node.PROCESS_MODE_ALWAYS   # shop buttons must work while the shop pauses the tree (QA 2 bug 1)
	hud.setup(self, player)
	hud.visible = false
	death_screen = preload("res://scripts/death_screen.gd").new()   # round 6 MAIN 3
	add_child(death_screen)
	death_screen.setup(self, world_env_res)
	var ui := preload("res://scripts/ui_input.gd").new()
	ui.name = "UIInput"
	ui.main = self
	add_child(ui)
	if "--statehash" in args:   # round 9 SIDE A 1 item 5: "[statehash] t=<s> <hash> n=<n>" every 10 s (tools/dettest.sh)
		var nsn = load("res://scripts/net_state.gd").new()
		nsn.name = "NetState"
		nsn.main = self
		add_child(nsn)
	_build_menu()
	if "--spawnscan" in args:   # round 9 MAIN 2 item 6: list what stands in front of the spawn points, then quit
		for bl in spawn_exit_blockers(): print("[spawnscan] ", bl)
		print("[spawnscan] done")
		get_tree().quit()
		return
	if selftest:
		_run_selftest()
	elif "--ruler" in args:
		_run_ruler()
	elif demo:
		_start_match()
		if demo_stage != "": _stage_setup()
	else:
		_show_menu()

# ---------------- world ----------------
func _mat(tex: String, tint := Color(1, 1, 1), uv := 0.25, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	var base := TEX + tex + "/"
	if ResourceLoader.exists(base + "albedo.jpg"):
		m.albedo_texture = load(base + "albedo.jpg")
		if ResourceLoader.exists(base + "normal.jpg") and not safe_gfx:
			m.normal_enabled = true
			m.normal_texture = load(base + "normal.jpg")
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(uv, uv, uv)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	world_env_res = e
	if safe_gfx:
		# llvmpipe/software-GL safe path (recording on this headless box).
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color8(0x4A, 0x52, 0x66)   # round 5 MAIN 3a: evening, same as the sky path below
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color8(0x8A, 0x8C, 0x94)
		e.ambient_light_energy = 0.5
		e.fog_enabled = true
		e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		e.fog_light_color = Color8(0x6E, 0x74, 0x80)
		e.fog_density = 0.012
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	else:
		var sky := Sky.new()
		var sm := ProceduralSkyMaterial.new()
		# round 5 MAIN 3a: evening light. Low warm sun, dusk sky, denser cool fog; the lamps and lit windows carry the warmth.
		sm.sky_top_color = Color8(0x2E, 0x3A, 0x52)
		sm.sky_horizon_color = Color8(0x8A, 0x8C, 0x94)
		sm.ground_bottom_color = Color(0.08, 0.075, 0.07)
		sm.ground_horizon_color = Color(0.42, 0.41, 0.42)
		sky.sky_material = sm
		e.background_mode = Environment.BG_SKY
		e.sky = sky
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		e.ambient_light_energy = 0.45
		e.fog_enabled = true
		e.fog_light_color = Color8(0x6E, 0x74, 0x80)
		e.fog_density = 0.012
		e.fog_sky_affect = 0.3
		e.tonemap_mode = Environment.TONE_MAPPER_ACES
		e.ssao_enabled = false
		e.glow_enabled = true
		e.glow_intensity = 0.35
		e.adjustment_enabled = true
		e.adjustment_saturation = 0.82   # round 4 MAIN 1b: grey stone (lookcheck sat <= 0.20), the warmth comes from light, lamps and signs
		e.adjustment_contrast = 1.05
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-26, 35, 0)       # round 5 MAIN 3a: evening sun (was -50, 1.25)
	sun.light_color = Color8(0xFF, 0xD3, 0xA8)
	sun.light_energy = 0.86   # round 6 MAIN 2 item 5: lum 67-129 -> target 68-90 (sunlit faces were the bright ones)
	sun.shadow_enabled = not safe_gfx
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, -150, 0)
	fill.light_color = Color(0.45, 0.55, 0.85)
	fill.light_energy = 0.25
	add_child(fill)

	# round 4 MAIN 1: the street (world.gd): calm grey stone, building fronts, signs, lamps, cables, props
	world = World.new()
	world.name = "World"
	add_child(world)
	world.setup(safe_gfx)
	# ground (paved plaza) + three cobbled lanes + base plazas
	# round 8 MAIN 1 item 2: the ground covers the 3-lane map (+8 m under the edge houses)
	_slab(Vector3(0, -1, 0), Vector3(Data.MAP_HALF_X * 2 + 16, 2, Data.MAP_HALF_Z * 2 + 16), _mat("cobblestone_floor_08", Color8(0x9A, 0x96, 0x8F), 0.12), true)
	# round 10 MAIN 1 item 5 (William msg 38769): the roads follow the bowed lanes (one piece per straight segment)
	world.road(self, Data.LANE_HALF_WIDTH, _mat("cobblestone_05", World.C_COBBLE, 0.3))
	var base_half_x: float = Data._outer_x(Data.GATE_Z) + Data.LANE_OUTER_WALL     # 26 m: the base between the walls
	for t in [Data.BLUE, Data.RED]:
		var bz := Data.base_z(t)
		# base plaza: spans all three lane ends, from the gate line to behind the spawn
		_slab(Vector3(0, 0.02, bz + Data.team_sign(t) * 5.0), Vector3(base_half_x * 2.0, 0.06, 28), _mat("cobblestone_05", World.C_COBBLE, 0.3), false)
		_platform(Vector3(0, 0, Data.KEYSTONE_Z * (1 if t == Data.BLUE else -1)), Data.team_color(t))
	# round 10 MAIN 1 item 5: the outer house rows follow the lozenge: inner face LANE_OUTER_WALL (8 m) outside the outer
	# lane centre, turned by the segment's angle, 8 m deep (centre 12 m out), one every ~10 m along the wall. Heights still
	# come from world.rng (fixed seed), so every match has the same map.
	for sx in [-1.0, 1.0]:
		var zz := -46.0
		while zz <= 46.5:
			var wp: Vector3 = World.wall_point(sx, zz, Data.LANE_OUTER_WALL + 4.0)
			var yaw: float = World.lane_basis(0 if sx < 0.0 else 2, zz).get_euler().y
			var fl: float = 10.6 if absf(absf(zz) - 38.0) > 4.0 else 12.0
			world.building(self, wp, world.next_height_to(7, 15, 13, 19), Vector3(8, 0, fl), yaw, true)   # round 5 MAIN 3b: 4-6 floors
			# step ~10 m along the wall: dz = 10 * cos(angle)
			var tz: Vector3 = Data.lane_tangent(0 if sx < 0.0 else 2, zz)
			zz += maxf(10.0 * absf(tz.z), 6.0)
	# map edge: a row of houses behind each base + invisible walls (eval 1: the shipping view at t=40 showed an empty
	# plain past the base, and the autopilot could walk off the map)
	var hz: float = Data.MAP_HALF_Z + 4.5
	for x in range(-60, 64, 12):
		world.building(self, Vector3(x, 0, hz), world.next_height_to(9, 16, 14, 20), Vector3(11, 0, 8))   # 3b: tall fronts close each lane
		world.building(self, Vector3(x, 0, -hz), world.next_height_to(9, 16, 14, 20), Vector3(11, 0, 8))
	# the base sides (|z| 47..78): houses on the straight wall line x = +-(26 + 4)
	for z in [-73, -63, -53, 53, 63, 73]:
		for sx in [-1.0, 1.0]:
			world.building(self, Vector3(sx * (base_half_x + 4.0), 0, z), world.next_height_to(7, 15, 13, 19), Vector3(8, 0, 10.4), 0.0, true)
	var ex: float = Data.MAP_HALF_X; var ez: float = Data.MAP_HALF_Z
	for edge in [[Vector3(0, 8, ez), Vector3(ex * 2 + 6, 16, 1)], [Vector3(0, 8, -ez), Vector3(ex * 2 + 6, 16, 1)], [Vector3(ex, 8, 0), Vector3(1, 16, ez * 2 + 4)], [Vector3(-ex, 8, 0), Vector3(1, 16, ez * 2 + 4)]]:
		var eb := StaticBody3D.new()
		eb.collision_layer = 1
		var ecs := CollisionShape3D.new()
		var ebs := BoxShape3D.new(); ebs.size = edge[1]
		ecs.shape = ebs
		eb.add_child(ecs)
		eb.position = edge[0]
		add_child(eb)
	_lozenge_walls()
	# round 8: the two jungle strips each get round 7's mid-block buildings; round 10 MAIN 1 item 6: the strip moves
	# with the lanes (x' = x * lane_x(2, z) / 30, per house corner the road is tested: a house that would touch a road
	# is made shallower, then dropped)
	for jx in Data.JUNGLE_X:
		for z in [-38, -26, 26, 38]:
			for dxs in [-Data.STRIP_HOUSE_DX, Data.STRIP_HOUSE_DX]:
				_strip_house(Vector3(Data.shear_x(jx + dxs, z), 0, z), world.next_height_to(6, 11, 13, 17), Vector3(4, 0, 8))   # 3b
		for z in [-18.5, 18.5]:
			_strip_house(Vector3(Data.shear_x(jx, z), 0, z), world.next_height_to(5, 8, 12, 15), Vector3(10, 0, 3))
	if demo:
		# round 3 drew these from the global RNG; keep the global sequence where it was (VFX + camera shake draw from it)
		seed(20261205)
		for i in world.draws: randi()
	world.dress_buildings(world)
	world.street(world, Data.LANE_HALF_WIDTH)
	world.blade_signs(world, Data.LANE_HALF_WIDTH)   # round 6 MAIN 2 item 2
	world.close_sky(world, Data.LANE_HALF_WIDTH)     # round 6 MAIN 2 item 3
	# cover in lanes: same 2.2 x 1.4 x 2.2 m collision boxes, dressed as crates / barrels / carts; round 10: 3.2 m across
	# the bowed lane (perpendicular to it)
	var ci := 0
	for l in 3:
		var side := 1
		for z in [-30, -14, -4, 4, 14, 30]:
			_cover(World.cover_spot(l, z, side), ci)   # round 11 SIDE A 1 item 5: 4.4 m in the first-meet zone
			side = -side
			ci += 1
	# jungle camps: paved rounds with a low kerb
	for d in Data.DENS:
		world.camp(world, d.pos)
	world.finish(world)

	# objectives: per team per lane Bulwark + Colossus + a Gatewarden pair; two Wardstones and the Keystone per base
	for t in [Data.BLUE, Data.RED]:
		var sgn := 1.0 if t == Data.BLUE else -1.0
		for l in Data.LANE_NAMES.size():
			# round 10 MAIN 1 item 2: shear, not rotate: the objective keeps its x offset from the (now bowed) lane centre
			towers["%d:Bulwark:%d" % [t, l]] = _make_tower(t, "Bulwark", l, Vector3(Data.lane_x(l, Data.BULWARK_Z * sgn) + Data.BULWARK_DX, 0, Data.BULWARK_Z * sgn))
			towers["%d:Colossus:%d" % [t, l]] = _make_tower(t, "Colossus", l, Vector3(Data.lane_x(l, Data.COLOSSUS_Z * sgn) + Data.COLOSSUS_DX, 0, Data.COLOSSUS_Z * sgn))
			var gp: Array = Data.GATEWARDEN_POS(t, l)
			for i in 2:
				towers["%d:Gatewarden:%d:%d" % [t, l, i]] = _make_tower(t, "Gatewarden", l, gp[i], i)
		var wp: Array = Data.WARDSTONE_POS(t)
		for i in 2:
			towers["%d:Wardstone:%d" % [t, i]] = _make_tower(t, "Wardstone", -1, wp[i], i)
			# round 10 MAIN 3 item 1 (brief visual/base.md, choice: fill lights): a warm fill light over each Wardstone
			# (#FFD9A0, energy 2.0, range 30 m, no shadow) so the base view's mean luma reaches 80
			var fl := OmniLight3D.new()
			fl.name = "BaseFill_%d_%d" % [t, i]
			fl.light_color = Color("#FFD9A0")
			fl.light_energy = 2.0
			fl.omni_range = 30.0
			fl.shadow_enabled = false
			add_child(fl)
			fl.global_position = wp[i] + Vector3(0, 7.0, 0)
		keystones[t] = _make_tower(t, "Keystone", -1, Vector3(0, 0, Data.KEYSTONE_Z * sgn))

	# heroes
	player = Hero.new()
	player.team = Data.BLUE
	player.hero_id = picked_hero
	add_child(player)
	player.global_position = spawn_point(Data.BLUE, 0)
	_add_char_fill()
	player.shards_changed.connect(func(_v): pass)
	player.died.connect(_on_player_died)
	player.ap_gained.connect(func(n): _toast("+%d Ability Point%s — Alt+1-4 or the shop to upgrade" % [n, "s" if n > 1 else ""]))
	_spawn_bots()
	_spawn_jungle()
	load("res://scripts/rail.gd").build(self)   # round 11 SIDE A 2: six lane rails (net entities "rail", look only, no collider)

# round 6 MAIN 2 item 1 (MUST 3): the hero was a black shape in the evening light (hero box 0.40-0.56 x the street,
# real game 0.70-1.15: the hero is the brightest thing in the frame, lit from the camera side even in shade).
# One soft DirectionalLight3D rides on the play camera, from behind-above it, no shadow, cull mask = layer 2 only;
# every mesh under a hero, bot or grunt joins layer 2 as it enters the tree (_on_node_added). Visual only.
const CHAR_LAYER := 4   # render layer 3 (value 4): value 2 is world.gd DETAIL_LAYER (the fill must not light the street detail)
var char_fill: DirectionalLight3D
func _add_char_fill() -> void:
	char_fill = DirectionalLight3D.new()
	char_fill.name = "CharFill"
	char_fill.light_color = Color8(0xFF, 0xE2, 0xC4)
	char_fill.light_energy = 1.4   # round 7 (spec SIDE A 1 item 5, via side_a_merge.py): hero ratio >= 0.70
	char_fill.light_indirect_energy = 0.0
	char_fill.light_specular = 0.25
	char_fill.shadow_enabled = false
	char_fill.light_cull_mask = CHAR_LAYER
	char_fill.rotation_degrees = Vector3(-32, 18, 0)   # local to the camera: shines forward-down, a little from the right
	if is_instance_valid(player.cam): player.cam.add_child(char_fill)
	else: add_child(char_fill)
	for u in get_tree().get_nodes_in_group("unit"):
		if not u.is_in_group("tower"): _char_layer_walk(u)

func _char_layer_walk(n: Node) -> void:
	if n is GeometryInstance3D: (n as GeometryInstance3D).layers |= CHAR_LAYER
	for c in n.get_children(): _char_layer_walk(c)

func _on_node_added(n: Node) -> void:
	if not (n is GeometryInstance3D): return
	var a := n.get_parent()
	var depth := 0
	while a and depth < 12:
		if a is Hero or a is BotHero or a is Creep:
			(n as GeometryInstance3D).layers |= CHAR_LAYER
			return
		if a == self: return
		a = a.get_parent(); depth += 1

func _spawn_bots() -> void:
	for b in bots:
		if is_instance_valid(b): b.queue_free()
	bots.clear()
	# round 8 MAIN 1 item 5 (3 v 3): the player in Harbor (lane 0), allied bots in Midway and Orchard, one enemy bot
	# per lane. Hero ids alternate from the player's pick so each team has both kits.
	var other := "sable" if picked_hero == "vess" else "vess"
	bots.append(_make_bot(Data.BLUE, 1, other))
	bots.append(_make_bot(Data.BLUE, 2, picked_hero))
	bots.append(_make_bot(Data.RED, 0, other))
	bots.append(_make_bot(Data.RED, 1, picked_hero))
	bots.append(_make_bot(Data.RED, 2, other))
	if bench_nobots:
		for b in bots: b.process_mode = Node.PROCESS_MODE_DISABLED

func _make_bot(t: int, lane: int, hid: String) -> BotHero:
	var b := BotHero.new()
	b.setup(t, lane, hid)
	add_child(b)
	b.home = spawn_point(t, lane)
	b.global_position = b.home
	return b

# round 8 MAIN 1 item 5: three spawn points 6 m apart behind the Keystone (the spawn ward covers all three)
func spawn_point(t: int, lane: int) -> Vector3:
	var sgn := 1.0 if t == Data.BLUE else -1.0
	return Vector3((float(lane) - float(Data.LANE_NAMES.size() - 1) * 0.5) * 6.0, 0, Data.SPAWN_Z * sgn)

# round 7 MAIN 1a (MUST 1, QA 6 bug 1: an idle player died 13 times at its own spawn point with both own Colossi up).
# Spawn zone = within SPAWN_ZONE_R of either spawn point of a team. [design, deviation from spec 7's 15 m: on this map
# the own Keystone stands 10.8 m and the own Colossi 9.1 / 13.8 m from the spawn points, so a 15 m zone would burn
# every hero sieging a Colossus and make the Keystone unreachable; 7 m covers the spawn pad and stays clear of the
# bots' Keystone siege spot (7.8 m).] Enemy heroes inside take SPAWN_WARD_DPS; bots and grunts never pick a hero
# standing inside its own zone; bots never path into an enemy zone. Real game: the spawn is safe ground and base
# defences punish divers (QA 6 feel note 2; not measured from footage).
const SPAWN_ZONE_R := 7.0
const SPAWN_WARD_DPS := 150.0
const SPAWN_WARD_TICK := 0.25
const SPAWN_SAFE := 3.0          # round 7 MAIN 1a item 3: respawn protection, ended early by the hero's own shot / cast
const SPAWNKILL_R := 15.0        # the [spawnkill] metric keeps spec 7's 15 m
func in_spawn_zone(t: int, pos: Vector3) -> bool:
	for l in Data.LANE_NAMES.size():
		var sp := spawn_point(t, l)
		if Vector2(pos.x - sp.x, pos.z - sp.z).length() < SPAWN_ZONE_R: return true
	return false

# `pos` pushed out of team t's spawn zones (to the edge + margin), unchanged when outside
func spawn_zone_clamp(t: int, pos: Vector3, margin := 0.6) -> Vector3:
	for l in Data.LANE_NAMES.size():
		var sp := spawn_point(t, l)
		var d := Vector2(pos.x - sp.x, pos.z - sp.z)
		if d.length() < SPAWN_ZONE_R + margin:
			var dir := d.normalized() if d.length() > 0.05 else Vector2(0, -signf(sp.z))   # straight out toward mid
			return Vector3(sp.x + dir.x * (SPAWN_ZONE_R + margin), pos.y, sp.z + dir.y * (SPAWN_ZONE_R + margin))
	return pos

var _ward_t := 0.0
var _ward_toast_t := -99.0
var ward_hits := 0
func _spawn_ward_tick(delta: float) -> void:
	_ward_t += delta
	if _ward_t < SPAWN_WARD_TICK: return
	_ward_t -= SPAWN_WARD_TICK
	for h in all_heroes():
		if not is_instance_valid(h) or h.get("alive") == false: continue
		var foe: int = 1 - int(h.team)
		if not in_spawn_zone(foe, h.global_position): continue
		ward_hits += 1
		h.take_damage(SPAWN_WARD_DPS * SPAWN_WARD_TICK, foe, false, h.global_position + Vector3(0, 1, 0))
		if h == player and match_time - _ward_toast_t > 3.0:
			_ward_toast_t = match_time
			if Audio.has_method("spawn_ward_warn"): Audio.spawn_ward_warn()   # round 8 SIDE A 3 item 2 (same 3 s gate as the toast)
			_toast("The spawn ward burns you — leave")

func _slab(pos: Vector3, size: Vector3, mat: Material, collide: bool) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = pos
	if collide:
		var sb := StaticBody3D.new(); sb.collision_layer = 1
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = size
		cs.shape = bs; sb.add_child(cs); sb.position = pos
		add_child(sb)
	add_child(m)

func _platform(pos: Vector3, c: Color) -> void:
	var m := MeshInstance3D.new()
	var cyl := CylinderMesh.new(); cyl.top_radius = 8; cyl.bottom_radius = 8.6; cyl.height = 0.5; cyl.radial_segments = 8
	m.mesh = cyl
	m.position = pos + Vector3(0, 0.25, 0)
	var mat := _mat("medieval_blocks_02", Color(0.8, 0.8, 0.85), 0.35)
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 0.12
	m.material_override = mat
	add_child(m)

# cover: the collision box is unchanged since round 1 (2.2 x 1.4 x 2.2 m); the look is a prop from world.gd (round 4)
func _cover(pos: Vector3, i := 0) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(2.2, 1.4, 2.2)
	cs.shape = bs; cs.position.y = 0.7
	sb.add_child(cs)
	sb.position = pos
	sb.name = "Cover"
	sb.add_to_group("cover")
	add_child(sb)
	world.cover_prop(pos, i)

# round 10 MAIN 1 item 5: invisible walls along the lozenge (inner face LANE_OUTER_WALL outside the outer lane centre,
# then the straight base sides), one thin box per straight piece, 2 m longer at each end so no corner opens a gap
var wall_pieces := 0
func _lozenge_walls() -> void:
	for sx in [-1.0, 1.0]:
		var pts: Array = []
		for p in Data.lane_polyline(0 if sx < 0.0 else 2):
			pts.append(World.wall_point(sx, p.y, Data.LANE_OUTER_WALL + 0.5))
		pts[0] = Vector3(pts[0].x, 0, -Data.MAP_HALF_Z - 1.0)
		pts[pts.size() - 1] = Vector3(pts[pts.size() - 1].x, 0, Data.MAP_HALF_Z + 1.0)
		for i in range(pts.size() - 1):
			var a: Vector3 = pts[i]; var b: Vector3 = pts[i + 1]
			var eb := StaticBody3D.new()
			eb.collision_layer = 1
			var ecs := CollisionShape3D.new()
			var ebs := BoxShape3D.new(); ebs.size = Vector3(1.0, 16.0, a.distance_to(b) + 4.0)
			ecs.shape = ebs
			eb.add_child(ecs)
			eb.position = (a + b) * 0.5 + Vector3(0, 8, 0)
			eb.rotation.y = atan2(b.x - a.x, b.z - a.z)
			eb.name = "LozengeWall"
			eb.add_to_group("lozenge_wall")
			add_child(eb)
			wall_pieces += 1

var strip_houses_skipped := 0
func _strip_house(pos: Vector3, hgt: float, fp: Vector3) -> void:
	for f in [fp, Vector3(fp.x, 0, fp.z * 0.6), Vector3(fp.x * 0.6, 0, fp.z * 0.6)]:
		if World.road_clear(pos, f, 0.0, 0.8):
			world.building(self, pos, hgt, f)
			return
	strip_houses_skipped += 1

func _make_tower(team: int, kind: String, lane: int, pos: Vector3, idx := 0) -> Tower:
	var t := Tower.new()
	t.setup(team, kind, lane, idx)
	spawn_entity(t, "objective", pos)   # round 11 MAIN 3 item 1: objectives get net ids
	return t

# ---------------- round 9 MAIN 3: jungle v2 (dens, crates, idols, heal pickups) ----------------
var dens: Array = []         # Den nodes (den.gd), Data.DENS order
var breakables: Array = []   # Breakable nodes (breakable.gd): kind crate / heavy / idol / heal
# the one spawn path for new entities (NET-READY rule 3): add to the scene, place, register with NetIds
func spawn_entity(node: Node, kind: String, pos: Vector3) -> Node:
	add_child(node)
	if node is Node3D: (node as Node3D).global_position = pos
	NetIds.register(node, kind)
	return node

func _spawn_jungle() -> void:
	Breakable.crates_broken = 0
	for i in Data.DENS.size():
		var d := Den.new()
		d.setup(i, int(Data.DENS[i].tier))
		spawn_entity(d, "den", Data.DENS[i].pos)
		dens.append(d)
	for b in Data.BREAKABLES():
		var br := Breakable.new()
		br.setup(b[0], b[2])
		spawn_entity(br, "idol" if b[0] == "idol" else ("pickup" if b[0] == "heal" else "crate"), b[1])
		breakables.append(br)

# ---------------- queries used by bots / HUD / towers ----------------
# ---------------- round 9 MAIN 1: per-tick caches (speed) ----------------
# group_cached(name): one node list per group per physics tick (was a full get_nodes_in_group copy per unit per tick;
# bench 36 ms/frame on r8). The cache is also dropped when the number of "unit" nodes changes, so code that spawns
# and queries in the same frame (selftest) sees the new units. Callers still check is_instance_valid / alive.
var _gc := {}
var _gc_key := Vector2i(-1, -1)
var _grid := {}          # Vector2i cell -> Array of mobile units (grunts, den creatures, heroes); towers excluded
const GRID_CELL := 12.0
func _gc_check() -> void:
	var k := Vector2i(Engine.get_physics_frames(), get_tree().get_node_count_in_group("unit"))
	if k != _gc_key:
		_gc_key = k
		_gc.clear()
		_grid.clear()
func group_cached(name: String) -> Array:
	_gc_check()
	var a = _gc.get(name)
	if a == null:
		a = get_tree().get_nodes_in_group(name)
		_gc[name] = a
	return a
# mobile units whose cell is within one cell of pos (covers every unit within GRID_CELL m). Built once per tick.
func units_near(pos: Vector3) -> Array:
	_gc_check()
	if _grid.is_empty():
		_grid[Vector2i(99999, 99999)] = []   # marks "built" even when there are no units
		for u in group_cached("unit"):
			if not is_instance_valid(u) or u is Tower: continue
			var c := Vector2i(floori(u.global_position.x / GRID_CELL), floori(u.global_position.z / GRID_CELL))
			var arr = _grid.get(c)
			if arr == null:
				arr = []; _grid[c] = arr
			arr.append(u)
	var cx := floori(pos.x / GRID_CELL); var cz := floori(pos.z / GRID_CELL)
	var out: Array = []
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var arr = _grid.get(Vector2i(cx + dx, cz + dz))
			if arr != null: out.append_array(arr)
	return out
# spec 9 interface name: the units a grunt of `team` in `lane` can fight this tick (= its neighbourhood)
func lane_units(_team: int, _lane: int, pos: Vector3) -> Array:
	return units_near(pos)

func all_heroes() -> Array:
	var out: Array = [player]
	out.append_array(bots)
	return out

func player_lane() -> int:
	return Data.lane_of(player.global_position)   # round 10: bowed lanes

func _alive_tower(key: String):
	var t = towers.get(key)
	return t if t != null and is_instance_valid(t) and t.alive else null

# round 8 MAIN 1 item 6: the next objective of `team` in `lane`: Bulwark -> Colossus -> the nearer standing Gatewarden
# -> the nearest standing Wardstone (to the lane) -> Keystone
func front_objective(team: int, lane: int):
	for k in ["Bulwark", "Colossus"]:
		var t = _alive_tower("%d:%s:%d" % [team, k, lane])
		if t: return t
	var lx: float = Data.lane_x(lane, Data.GATE_Z)
	var best = null; var bd := 1e9
	for i in 2:
		var g = _alive_tower("%d:Gatewarden:%d:%d" % [team, lane, i])
		if g and absf(g.global_position.x - lx) < bd: bd = absf(g.global_position.x - lx); best = g
	if best: return best
	bd = 1e9
	for i in 2:
		var w = _alive_tower("%d:Wardstone:%d" % [team, i])
		if w and absf(w.global_position.x - lx) < bd: bd = absf(w.global_position.x - lx); best = w
	if best: return best
	var p = keystones.get(team)
	return p if p and is_instance_valid(p) and p.alive else null

# round 9 MAIN 4 item 2: where a push stalls, every 60 s per attacking team: the enemy lanes whose gate pair is down,
# the enemy Wardstones' hp, where this team's heroes are, how many of its grunts stand past the enemy gate line
var _push_next := 60.0
func hero_where(h) -> String:
	if not h.alive: return "dead"
	var p: Vector3 = h.global_position
	var own := Data.team_sign(h.team)
	if absf(p.z) > Data.GATE_Z:
		return "own-base" if signf(p.z) == own else "enemy-base"
	var best := -1; var bd := 1e9
	for l in Data.LANE_NAMES.size():
		var d := absf(Data.lane_offset(l, p))
		if d < bd: bd = d; best = l
	return Data.LANE_NAMES[best] if bd <= Data.lane_half_x(best, p.z, Data.LANE_HALF_WIDTH) + 3.0 else "jungle"
func push_line(tm: int) -> String:
	var en := 1 - tm
	var open: Array = []
	for l in Data.LANE_NAMES.size():
		if lane_gate_open(en, l): open.append(Data.LANE_NAMES[l])
	var ws: Array = []
	for i in 2:
		var w = _alive_tower("%d:Wardstone:%d" % [en, i])
		ws.append("%d" % int(w.hp) if w else "down")
	var hs: Array = []
	for h in all_heroes():
		if is_instance_valid(h) and h.team == tm: hs.append(hero_where(h))
	var past := 0
	var esgn := Data.team_sign(en)
	for c in group_cached("creep"):
		if is_instance_valid(c) and c.get("team") == tm and c.get("alive") and c.global_position.z * esgn > Data.GATE_Z: past += 1
	var ks = keystones.get(en)
	var t := int(match_time)
	return "[push] t=%d:%02d %s: gates open %s · wardstones hp %s · keystone %s · heroes at %s · grunts past gate %d" % [t / 60, t % 60, Data.team_name(tm), str(open), "/".join(ws), ("%d%s" % [int(ks.hp), " p2" if ks.phase == 2 else ""]) if ks and is_instance_valid(ks) and ks.alive else "down", ", ".join(hs), past]

# the lane's chain before the base (Bulwark, Colossus, both Gatewardens) is down
func lane_gate_open(team: int, lane: int) -> bool:
	for i in 2:
		if _alive_tower("%d:Gatewarden:%d:%d" % [team, lane, i]): return false
	return true

# Gatewardens of a lane are locked while that lane's Colossus stands
func gate_locked(team: int, lane: int) -> bool:
	return _alive_tower("%d:Colossus:%d" % [team, lane]) != null

# Wardstones are locked until both Gatewardens of at least one lane are down
func wardstone_locked(team: int) -> bool:
	for l in Data.LANE_NAMES.size():
		if lane_gate_open(team, l): return false
	return true

# the Keystone is locked until both Wardstones are down
func keystone_locked(team: int) -> bool:
	for i in 2:
		if _alive_tower("%d:Wardstone:%d" % [team, i]): return true
	return false

func lane_status(lane: int) -> String:
	var o = front_objective(Data.RED, lane)
	return ("▸ " + o.kind) if o else "▸ —"

# ---------------- match flow ----------------
func _start_match() -> void:
	state = S.PLAY
	get_tree().paused = false
	if menu: menu.visible = false
	hud.visible = true
	player.add_shards(Data.SHARD_START)
	for b in bots:
		b.grant_start(Data.SHARD_START)
	hud.refresh_items()
	Audio.play_music(true)
	if demo:
		player.bot_mode = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		set_mouse(Input.MOUSE_MODE_CAPTURED)
	_toast("Push your lane. Last-hit grunts and shoot the shard orbs. Break a lane to its gate, then both Wardstones, to expose the enemy KEYSTONE.")

func _process(delta: float) -> void:
	if state == S.PLAY or state == S.OVER:
		if Prof.on:
			var t0 := Time.get_ticks_usec(); hud.update(delta); Prof.add("hud", t0)
		else:
			hud.update(delta)
	if state == S.PLAY and demo:
		_demo_step(delta)

func _physics_process(delta: float) -> void:
	if Prof.on:
		var t0 := Time.get_ticks_usec(); _main_tick(delta); Prof.add("main", t0)
	else:
		_main_tick(delta)

var _net_told := false
func _main_tick(delta: float) -> void:
	if state != S.PLAY:
		return
	match_time += delta
	if not _net_told and match_time >= 200.0:   # round 11 MAIN 3 item 1: every kind that got a net id this match
		_net_told = true
		print("[net] kinds=%s t=%.0f" % [NetIds.seen_line(), match_time])
	if player and player.alive:
		if _last_php >= 0.0 and player.hp < _last_php - 0.01: _note_last_hit()
		_last_php = player.hp
	wave_t -= delta
	if wave_t <= 0.0:
		wave_t = wave_interval
		for l in Data.LANE_NAMES.size():
			_spawn_wave(Data.BLUE, l)
			_spawn_wave(Data.RED, l)
	trickle_t += delta
	if trickle_t >= 1.0:
		trickle_t -= 1.0
		if player.alive:
			player.add_shards(Data.SHARD_TRICKLE)
		for b in bots:
			if b.alive: b.add_shards(Data.SHARD_TRICKLE)
	# round 5 MAIN 2 item 5: [bots] lines at 5:00 / 10:00 / 15:00
	if _bots_i < BOTS_REPORT.size() and match_time >= BOTS_REPORT[_bots_i]:
		for b in bots: print(b.report_line(BOTS_REPORT[_bots_i]) + ", hero dmg x%.2f" % BotHero.hero_dmg_factor(match_time))
		_bots_i += 1
	_spawn_ward_tick(delta)
	if match_time >= _push_next:
		_push_next += 60.0
		for tm in [Data.BLUE, Data.RED]: print(push_line(tm))
	_lane_tick(delta)
	_defence_tick(delta)
	_push_tick(delta)
	_pace_tick()
	if not player.alive:
		player.respawn_timer -= delta
		if player.respawn_timer <= 0.0:
			player.respawn(spawn_point(Data.BLUE, 0))
			player.spawn_safe_t = SPAWN_SAFE
			_toast("Back in the fight.")

# round 10 MAIN 2 item 1: lane-follow evidence on the bowed lanes. Every 0.5 s: the largest |lane offset| of a live grunt
# outside the bases ([lane] max_off every 60 s, then reset) and the first time two enemy waves meet in each lane.
var _lane_t := 0.0
var _lane_next := 60.0
var _lane_max_off := 0.0
var _lane_max_fight := 0.0
var _lane_met := [false, false, false]
func _lane_tick(delta: float) -> void:
	_lane_t -= delta
	if _lane_t > 0.0: return
	_lane_t = 0.5
	var by_lane := [[[], []], [[], []], [[], []]]
	var n := 0
	for c in get_tree().get_nodes_in_group("creep"):
		if not is_instance_valid(c) or c.get("alive") == false: continue
		var l: int = int(c.lane)
		if l < 0 or l > 2 or absf(c.global_position.z) > Data.GATE_Z - 3.0: continue
		n += 1
		var lo := absf(Data.lane_offset(l, c.global_position))
		if c.get("_tgt") == null: _lane_max_off = maxf(_lane_max_off, lo)       # walking the lane (no target)
		else: _lane_max_fight = maxf(_lane_max_fight, lo)                      # chasing / fighting a target
		by_lane[l][int(c.team)].append(c.global_position)
	for l in 3:
		if _lane_met[l]: continue
		for pb in by_lane[l][0]:
			for pr in by_lane[l][1]:
				if not _lane_met[l] and (pb as Vector3).distance_to(pr) < 9.0:
					_lane_met[l] = true
					print("[lane] first_meet lane=%s z=%.1f t=%.1f" % [Data.LANE_NAMES[l], ((pb as Vector3).z + (pr as Vector3).z) * 0.5, match_time])
	if match_time >= _lane_next:
		_lane_next += 60.0
		print("[lane] max_off=%.2f grunts=%d t=%.0f fighting_max_off=%.2f" % [_lane_max_off, n, match_time, _lane_max_fight])
		_lane_max_off = 0.0
		_lane_max_fight = 0.0

# round 10 MAIN 2 item 5 lever (b) defence call: an own Bulwark / Colossus that lost >= 15 % hp to heroes within 10 s
# calls the nearest own bot from another lane; it stays until 8 s pass without hero damage on it (bot_hero.gd)
# lever (b) ready but OFF (Data.PACE.defence_call): lever (a) alone held the first Bulwark past 240 s in long demos #2/#3
var _def_t := 0.0
func _defence_tick(delta: float) -> void:
	if not bool(Data.PACE.defence_call): return
	_def_t -= delta
	if _def_t > 0.0: return
	_def_t = 0.5
	for k in towers:
		var tw = towers[k]
		if not is_instance_valid(tw) or not tw.alive or not (tw.kind == "Bulwark" or tw.kind == "Colossus"): continue
		if tw.hero_loss(10.0) < tw.max_hp * 0.15: continue
		var on := false
		for b in bots:
			if b.get("defend_tw") == tw: on = true
		if on: continue
		var best = null
		var bd := INF
		for b in bots:
			if b.team != tw.team or not b.alive or b._retreating or b.lane == tw.lane or b.get("defend_tw") != null: continue
			var d: float = b.global_position.distance_to(tw.global_position)
			if d < bd: bd = d; best = b
		if best:
			best.defend_tw = tw
			print("[bot] defence_call lane=%s hero=%s t=%.1f (%s lost %.0f hp to heroes in 10 s, bot %.0f m away)" % [Data.LANE_NAMES[tw.lane], best.hero_name, match_time, tw.kind, tw.hero_loss(10.0), bd])

# round 10 MAIN 2 item 5 pace lever (a): heroes (bots and the demo autopilot) attack an enemy Bulwark only with >= 3 own
# grunts within 12 m of it (QA 9: the first Bulwark fell at 2:46-3:03 to lone dives; band 3:45-7:00)
func bulwark_pace_ok(tw, tm: int) -> bool:
	if not is_instance_valid(tw) or tw.get("kind") != "Bulwark": return true
	var n := 0
	for c in group_cached("creep"):
		if is_instance_valid(c) and c.team == tm and c.alive and c.den == null \
				and Vector2(c.global_position.x - tw.global_position.x, c.global_position.z - tw.global_position.z).length() <= 12.0:
			n += 1
			if n >= 3: return true
	return false

# round 10 MAIN 1 item 7: lane-shape selftest group (bowed lanes, objective offsets, jungle clearances)
func _selftest_lanes(R: Array) -> void:
	var sym := true
	var mid := true
	for z in [-47.0, -25.0, 0.0, 12.0, 38.0]:
		sym = sym and is_equal_approx(Data.lane_x(0, z), -Data.lane_x(2, z))
		mid = mid and Data.lane_x(1, z) == 0.0
	_check("lane shape: outer lane x %.1f at z 0 (40), %.1f / %.1f at z +-47 (18)" % [Data.lane_x(2, 0.0), Data.lane_x(2, 47.0), Data.lane_x(2, -47.0)], is_equal_approx(Data.lane_x(2, 0.0), 40.0) and is_equal_approx(Data.lane_x(2, 47.0), 18.0) and is_equal_approx(Data.lane_x(2, -47.0), 18.0), R)
	_check("lane shape: outer lane x %.1f at z 25 (35), %.1f at z -38 (27), %.1f at z 70 (18)" % [Data.lane_x(2, 25.0), Data.lane_x(2, -38.0), Data.lane_x(2, 70.0)], is_equal_approx(Data.lane_x(2, 25.0), 35.0) and is_equal_approx(Data.lane_x(2, -38.0), 27.0) and is_equal_approx(Data.lane_x(2, 70.0), 18.0), R)
	_check("lane shape: Orchard mirrors Harbor and Midway stays on x 0 at 5 depths", sym and mid, R)
	var bad := []
	var ng := 0
	for k in towers:
		var tw = towers[k]
		if not is_instance_valid(tw): continue
		var off := Data.lane_offset(tw.lane, tw.global_position)
		if tw.kind == "Bulwark" and absf(off - Data.BULWARK_DX) > 0.1: bad.append("%s %.2f" % [k, off])
		elif tw.kind == "Colossus" and absf(off - Data.COLOSSUS_DX) > 0.1: bad.append("%s %.2f" % [k, off])
	for t in 2:
		for l in 3:
			for gp in Data.GATEWARDEN_POS(t, l):     # all 12 sites (the selftest has already destroyed some towers)
				ng += 1
				var goff := Data.lane_offset(l, gp)
				if absf(absf(goff) - Data.GATE_DX) > 0.1: bad.append("gate %d:%d %.2f" % [t, l, goff])
	_check("lane shape: Bulwarks %+.1f m, Colossi %+.1f m, %d Gatewarden sites %.1f m off the bowed lane centre (+-0.1)%s" % [Data.BULWARK_DX, Data.COLOSSUS_DX, ng, Data.GATE_DX, "" if bad.is_empty() else ": " + ", ".join(bad)], bad.is_empty() and ng == 12, R)
	var dmin := INF
	for d in Data.DENS:
		for l in 3: dmin = minf(dmin, World.lane_dist(l, d.pos))
	_check("lane shape: every den >= 9.0 m from every lane centre line (closest %.1f m, %d dens)" % [dmin, Data.DENS.size()], dmin >= 9.0, R)
	var wmin := INF
	for k in towers:
		var tw = towers[k]
		if is_instance_valid(tw) and tw.kind == "Wardstone":
			for l in 3: wmin = minf(wmin, World.lane_dist(l, tw.global_position))
	_check("lane shape: Wardstones >= 7.0 m from every lane centre line (closest %.1f m)" % wmin, wmin >= 7.0 and wmin < INF, R)
	var nw := get_tree().get_nodes_in_group("lozenge_wall").size()
	_check("lane shape: lozenge outer walls built along both outer lanes (%d boxes), road pieces %d, lane stripes %d" % [nw, world.stats.get("road_pieces", 0), world.stats.get("stripes", 0)], nw >= 20 and world.stats.get("road_pieces", 0) >= 9 and world.stats.get("stripes", 0) >= 9, R)
	var lo := Data.lane_of(Vector3(37.0, 0, 10.0)) == 2 and Data.lane_of(Vector3(-17.0, 0, 50.0)) == 0 and Data.lane_of(Vector3(3.0, 0, -20.0)) == 1
	_check("lane shape: lane_of follows the bow (x 37 z 10 -> Orchard, x -17 z 50 -> Harbor, x 3 -> Midway)", lo, R)

const BOTS_REPORT := [300.0, 600.0, 900.0]
var _bots_i := 0

# round 6 MAIN 1b: [idle] line (target 0) and the bots' newcomer ramp factor, printed at every demo end
func _print_idle() -> void:
	var parts := []
	var tot := 0.0
	for b in bots:
		var sec: float = b.idle_seconds() if b.has_method("idle_seconds") else 0.0
		tot += sec
		parts.append("%s %s %.1f s" % [Data.team_name(b.team), b.hero_id, sec])
	print("[idle] %.1f s total (bot > 60 %% hp within 6 m of its spawn for > 3 s; target 0) | %s" % [tot, ", ".join(parts)])

# round 5 MAIN 2 item 6 (QA 4 bug 1: after three Bulwarks nothing fell for 10 minutes): grunts spawn stronger with
# match time, +6 % hp and damage per minute after 8:00 (real game: lane troopers scale up over the match)
func wave_scale() -> float:
	return 1.0 + 0.06 * maxf(0.0, match_time / 60.0 - 8.0)

# round 6 MAIN 1a item 1 [design, own rule]: a lane whose enemy Colossus is down sends waves with +30 % health and
# damage (they march on to the Keystone; real game: a won lane rolls on into the base, IGN bot match 8:30-11:00)
var SNOWBALL := float(OS.get_environment("LB_SNOW")) if OS.get_environment("LB_SNOW") != "" else 1.30
# round 7 MAIN 1b item 2: from the moment a team's Keystone is unlocked, the attackers' waves in a broken lane gain
# +SIEGE_STEP hp and damage every 30 s on top of SNOWBALL, the lane total capped at x2.5 [design]
# round 8 MAIN 2 item 3: +5 % per 30 s, cap x1.75 (was +10 %, x2.5: the base fell like a switch, QA 7 S2)
var SIEGE_STEP := float(OS.get_environment("LB_SIEGE")) if OS.get_environment("LB_SIEGE") != "" else 0.05
const SIEGE_EVERY := 30.0
const SIEGE_CAP := 1.75
var ks_unlocked_at := {0: -1.0, 1: -1.0}   # team -> match time its Keystone was unlocked
func lane_mult(team: int, lane: int) -> float:
	if not lane_broken(team, lane): return 1.0
	var m := SNOWBALL
	var ua: float = float(ks_unlocked_at.get(1 - team, -1.0))
	if ua >= 0.0:
		m *= 1.0 + SIEGE_STEP * floorf(maxf(0.0, match_time - ua) / SIEGE_EVERY)
	return minf(m, SIEGE_CAP)
func lane_broken(team: int, lane: int) -> bool:
	var w = towers.get("%d:Colossus:%d" % [1 - team, lane])
	return w == null or not is_instance_valid(w) or not w.alive

func _spawn_wave(team: int, lane: int) -> void:
	var from_z := Data.BLUE_BASE_Z - 4 if team == Data.BLUE else Data.RED_BASE_Z + 4
	var lx: float = Data.lane_x(lane, from_z)       # round 10: the bowed lane's x at the spawn row
	var dir := Vector3(0, 0, -1) if team == Data.BLUE else Vector3(0, 0, 1)
	var ws := wave_scale() * lane_mult(team, lane) * float(ward_buff[team][lane])
	for i in 3 + sudden_extra():
		var c := Creep.new()
		c.setup(team, false, dir, lx)
		c.lane = lane
		c.max_hp *= ws; c.hp = c.max_hp; c.atk_dmg *= ws
		spawn_entity(c, "grunt", Vector3(lx + Data.rng.randf_range(-2.0, 2.0), 0, from_z - dir.z * i * 1.6))   # round 11 net ids
	var r := Creep.new()
	r.setup(team, true, dir, lx)
	r.lane = lane
	r.max_hp *= ws; r.hp = r.max_hp; r.atk_dmg *= ws
	spawn_entity(r, "grunt", Vector3(lx + Data.rng.randf_range(-1.5, 1.5), 0, from_z + dir.z * 2))

# ---------------- round 11 MAIN 1 (spec 11, PLATEAU: focus): a match that ends ----------------
# [pace] milestone lines (once per event and team; team = the team that reached it), the push call, the late soften
# log, sudden-death waves and the --demo-stage harness. Every number is in Data.PACE.
var pace_t := {}            # "<event>:<team>" -> match time
func pace_mark(ev: String, team: int) -> void:
	var k := "%s:%d" % [ev, team]
	if pace_t.has(k): return
	pace_t[k] = match_time
	print("[pace] %s team=%s t=%.1f" % [ev, Data.team_name(team), match_time])
	if demo_stage != "" and _stage_on and team == 1 - stage_def and ev == STAGE_NEXT.get(demo_stage, ""):
		_stage_end(ev)

var _soften_next := -1.0
func _pace_tick() -> void:
	var f0: float = float(Data.PACE.late_soften_from)
	if match_time >= f0 and match_time >= _soften_next:
		_soften_next = (floorf(match_time / 60.0) + 1.0) * 60.0   # once per match minute (a stage take starts late)
		print("[pace] soften t=%.0f factor=%.2f" % [match_time, Tower.soften_at(match_time)])
	if demo_stage != "" and _stage_on and match_time - _stage_t0 >= float(Data.PACE.stage_timeout):
		_stage_end("timeout")

func sudden_extra() -> int:
	var f0: float = float(Data.PACE.sudden_from)
	if match_time < f0: return 0
	return mini(int(Data.PACE.sudden_cap), 1 + int((match_time - f0) / float(Data.PACE.sudden_every)))

# push call: a team whose enemy has lost the Bulwark and Colossus of a lane sends push_group of its bots to that lane
# (bot.lane is set to the push lane, bot.home_lane keeps the old one); they walk in with the waves and stay on the next
# objective; a bot leaves the push when it retreats or after push_timeout s without an own wave in that lane.
var _pc_t := 0.0
var push_calls := {0: {}, 1: {}}
const PUSH_STEP := ["", "gate", "wardstone", "keystone"]
func push_step(en: int, l: int) -> int:
	if _alive_tower("%d:Colossus:%d" % [en, l]) != null or _alive_tower("%d:Bulwark:%d" % [en, l]) != null: return 0
	if not keystone_locked(en): return 3
	if lane_gate_open(en, l): return 2
	return 1
func _push_tick(delta: float) -> void:
	if not bool(Data.PACE.push_call): return
	_pc_t -= delta
	if _pc_t > 0.0: return
	var dt: float = float(Data.PACE.push_check)
	_pc_t = dt
	for tm in [Data.BLUE, Data.RED]:
		var en: int = 1 - tm
		var cur: Dictionary = push_calls[tm]
		var lane_p := -1; var step := 0
		if not cur.is_empty() and push_step(en, int(cur.lane)) > 0:
			lane_p = int(cur.lane); step = push_step(en, lane_p)
		else:
			for l in Data.LANE_NAMES.size():
				var st := push_step(en, l)
				if st > step: step = st; lane_p = l
		var mine: Array = []
		for b in bots:
			if is_instance_valid(b) and b.team == tm: mine.append(b)
		var want: int = int(Data.PACE.push_group) if mine.size() >= 3 else maxi(1, mine.size() - 1)
		if step == 3 and int(Data.PACE.get("push_group_keystone", 0)) > 0:
			want = mini(mine.size(), int(Data.PACE.push_group_keystone))
		var members: Array = []
		if lane_p >= 0:
			var fo = front_objective(en, lane_p)
			var fp: Vector3 = fo.global_position if fo else Vector3(Data.lane_x(lane_p, 0.0), 0, 0)
			var cands: Array = []
			for b in mine:
				if b.push_lane == lane_p and b.alive and not b._retreating: members.append(b)
				elif b.alive and not b._retreating and b.push_cd <= 0.0: cands.append(b)
			cands.sort_custom(func(a, c): return a.global_position.distance_squared_to(fp) < c.global_position.distance_squared_to(fp))
			while members.size() < want and not cands.is_empty(): members.append(cands.pop_front())
		for b in mine:
			if b.push_cd > 0.0: b.push_cd -= dt
			if b in members:
				if b.push_lane != lane_p:
					b.push_lane = lane_p; b.lane = lane_p; b.push_nowave = 0.0
				b.push_nowave = 0.0 if b._lane_wave else b.push_nowave + dt
				if b.push_nowave >= float(Data.PACE.push_timeout):
					b.push_lane = -1; b.lane = b.home_lane; b.push_cd = 20.0; members.erase(b)
			elif b.push_lane >= 0:
				b.push_lane = -1; b.lane = b.home_lane
				if b._retreating: b.push_cd = 10.0
		var names: Array = []
		for b in members: names.append(b.hero_id + "@" + Data.LANE_NAMES[b.home_lane])
		var key := "%d|%d|%s" % [lane_p, step, ",".join(names)]
		if members.is_empty():
			if not cur.is_empty(): print("[bot] push_end team=%s t=%.1f" % [Data.team_name(tm), match_time])
			push_calls[tm] = {}
		elif str(cur.get("key", "")) != key:
			push_calls[tm] = {"lane": lane_p, "step": step, "key": key}
			print("[bot] push_call team=%s lane=%s step=%s heroes=%s t=%.1f" % [Data.team_name(tm), Data.LANE_NAMES[lane_p], PUSH_STEP[step], ",".join(names), match_time])

# --demo-stage: a headless demo that starts from a prepared mid-match state (spec 11 MAIN 1 step 1). The defending
# team (Hollow, or Covenant with --stage-side=covenant) loses the objectives listed below, match time jumps to T, every
# hero gets the shards a hero typically has earned by T (round-10 logs: about 11 per second) and buys with them. The
# take ends at the attackers' next milestone or after Data.PACE.stage_timeout s and prints one [take] line.
const STAGE_T := {"mid": 360.0, "gates": 720.0, "siege": 1080.0, "ring": 1320.0}
const STAGE_NEXT := {"mid": "first_colossus", "gates": "gate_open", "siege": "phase2", "ring": "end"}
var _stage_on := false
var _stage_t0 := 0.0
func _stage_setup() -> void:
	if not STAGE_T.has(demo_stage):
		print("[take] unknown stage %s" % demo_stage); demo_stage = ""; return
	var D := stage_def
	var A := 1 - D
	var fell: Array = []
	match demo_stage:
		"mid": fell = ["%d:Bulwark:0" % D, "%d:Bulwark:2" % A]
		"gates": fell = ["%d:Bulwark:0" % D, "%d:Bulwark:1" % D, "%d:Bulwark:2" % D, "%d:Colossus:0" % D, "%d:Bulwark:2" % A]
		"siege": fell = ["%d:Bulwark:0" % D, "%d:Bulwark:1" % D, "%d:Bulwark:2" % D, "%d:Colossus:0" % D, "%d:Colossus:1" % D,
			"%d:Gatewarden:0:0" % D, "%d:Gatewarden:0:1" % D, "%d:Bulwark:1" % A, "%d:Bulwark:2" % A]
		"ring": fell = ["%d:Bulwark:0" % D, "%d:Bulwark:1" % D, "%d:Bulwark:2" % D, "%d:Colossus:0" % D, "%d:Colossus:1" % D,
			"%d:Gatewarden:0:0" % D, "%d:Gatewarden:0:1" % D, "%d:Wardstone:0" % D, "%d:Wardstone:1" % D, "%d:Bulwark:1" % A, "%d:Bulwark:2" % A]
	var T: float = STAGE_T[demo_stage]
	match_time = T
	_push_next = floorf(T / 60.0) * 60.0 + 60.0
	_lane_next = _push_next
	_bots_i = BOTS_REPORT.size()
	for k in fell:
		var tw = _alive_tower(k)
		if tw: tw._die(1 - tw.team)
		else: print("[take] stage %s: no tower %s" % [demo_stage, k])
	if demo_stage == "ring":
		var ks: Tower = keystones[D]
		ks.hp = ks.max_hp * Tower.PHASE2_AT
		ks.phase = 2
		ks.phase2_at = match_time
		ks._invuln_until = match_time + Tower.CRACK_INVULN
		if ks._bar: ks._bar.set_ratio(ks.hp / ks.max_hp)
		on_keystone_phase2(ks)
	var give := int(T * 11.0)
	player.add_shards(give)
	for id in Data.BOT_BUILDS.get(player.hero_id, []):   # the pilot buys its whole build now (it would wait 60 s)
		var it: Dictionary = Data.item(id)
		if not player.owns(id) and player.shards >= int(it.cost): player.buy_item(it)
	if hud: hud.refresh_items()
	for b in bots:
		b.level_t = T / 60.0                    # respawn time 8 + 2 / min as at T (it counts from the take's start)
		b.add_shards(give)
		for i in Data.MAX_ITEMS: b._try_buy()   # one item per call
	_stage_on = true
	_stage_t0 = match_time
	demo_end = 1e9
	print("[take] stage=%s side=%s start t=%.1f fell=%d shards=%d seed=%d" % [demo_stage, Data.team_name(D), T, fell.size(), give, match_seed])

func _stage_end(reached: String) -> void:
	if not _stage_on: return
	_stage_on = false
	var ri := 0
	for b in bots: ri += int(b.ring_ins)
	var ks: Tower = keystones.get(stage_def)
	var p2txt := ""
	if ks and is_instance_valid(ks) and (float(ks.p2_hero) + float(ks.p2_grunt)) > 0.0:
		p2txt = " p2_hero=%.0f%%" % (100.0 * ks.p2_hero / (ks.p2_hero + ks.p2_grunt))
	print("[take] stage=%s side=%s seed=%d hero=%s reached=%s t=%.1f dt=%.1f ring_in=%d ks_hp=%s%s" % [demo_stage, Data.team_name(stage_def), match_seed, ("idle" if demo_idle else picked_hero), reached, match_time, match_time - _stage_t0, ri, ("%d" % int(ks.hp)) if ks and is_instance_valid(ks) and ks.alive else "down", p2txt])
	demo_end = demo_t + 0.5

# ---------------- rewards / events ----------------
func award_shards(amount: int, lasthit: bool, pos: Vector3) -> void:
	if not player.alive: return
	player.add_shards(amount)
	creep_kills += 1
	if lasthit:
		secured += 1
		_floating_text(pos, "+%d" % amount, Color(0.45, 1.0, 0.9))
	else:
		_floating_text(pos, "+%d" % amount, Color(0.6, 0.7, 0.8))

func on_creep_died(c, _by: int) -> void:
	_bot_creep_income(c)

# round 5 MAIN 2 item 1: bots earn from the same events as the player. A grunt that dies: the nearest bot of the
# other side within 14 m secures its orb (SHARD_LASTHIT), the other bots of that side within 30 m get SHARD_PASSIVE.
# A jungle creature: the nearest bot within 15 m gets SHARD_JUNGLE.
func _bot_creep_income(c) -> void:
	var pos: Vector3 = c.global_position
	var best = null; var bd := 14.0 if not c.neutral else 15.0
	for b in bots:
		if not b.alive or (not c.neutral and b.team == c.team): continue
		var d := pos.distance_to(b.global_position)
		if d < bd: bd = d; best = b
	if c.neutral:
		if best: best.add_shards(int(Data.SHARD_JUNGLE * c.pay_mult))   # round 9: brute x2.5, elder x6
		return
	for b in bots:
		if not b.alive or b.team == c.team: continue
		if b == best: b.add_shards(Data.SHARD_LASTHIT)
		elif pos.distance_to(b.global_position) < 30.0: b.add_shards(Data.SHARD_PASSIVE)

func _hero_label(hh) -> String:
	return "You" if hh == player else Data.hero(hh.hero_id).name

func on_hero_killed(victim, by_team: int) -> void:
	if by_team == Data.BLUE or by_team == Data.RED:
		team_kills[by_team] += 1
	var killer = _nearest_hero_of(by_team, victim.global_position)
	if killer: killer.kills += 1
	for ah in all_heroes():   # round 8 SIDE A 1 item 5 (Tab board): assists = same-team heroes within 25 m of the victim
		if is_instance_valid(ah) and ah != killer and ah.team == by_team and ah.get("alive") != false and ah.global_position.distance_to(victim.global_position) < 25.0:
			ah.set_meta("assists", int(ah.get_meta("assists", 0)) + 1)
	if killer and killer != player and killer.has_method("add_shards"):
		killer.add_shards(Data.SHARD_HERO_KILL)
	var kname := _hero_label(killer) if killer else ("Grunts" if by_team != Data.NEUTRAL else "Jungle")
	hud.feed_kill(kname, by_team, _hero_label(victim), victim.team)
	if by_team == Data.BLUE and victim.team == Data.RED and player.alive:
		player.add_shards(Data.SHARD_HERO_KILL)
		_floating_text(victim.global_position + Vector3(0, 2, 0), "HERO KILL +%d" % Data.SHARD_HERO_KILL, Color(1, 0.85, 0.3))

func _nearest_hero_of(team: int, pos: Vector3):
	var best = null; var bd := 40.0
	for hh in all_heroes():
		if is_instance_valid(hh) and hh.team == team and hh.alive:
			var d := pos.distance_to(hh.global_position)
			if d < bd: bd = d; best = hh
	return best

var obj_taken := {}   # hero -> objectives it was nearest to when they fell (result screen, round 6 MAIN 1a item 5)
func on_tower_down(tw: Tower, by_team: int) -> void:
	var _dsum: float = maxf(tw.dmg_hero + tw.dmg_grunt, 1.0)
	print("[obj] %s %s%s down t=%.1f by %s (dmg heroes %d%% grunts %d%%)" % [Data.team_name(tw.team), tw.kind, "" if tw.lane < 0 else " " + Data.LANE_NAMES[tw.lane], match_time, Data.team_name(by_team), roundi(100.0 * tw.dmg_hero / _dsum), roundi(100.0 * tw.dmg_grunt / _dsum)])
	var att := 1 - tw.team   # round 11 [pace] milestones: team = the team that reached it
	match tw.kind:
		"Bulwark": pace_mark("first_bulwark", att)
		"Colossus": pace_mark("first_colossus", att)
		"Gatewarden":
			if tw.lane >= 0 and lane_gate_open(tw.team, tw.lane): pace_mark("gate_open", att)
		"Wardstone": pace_mark("first_wardstone", att)
	var taker = _nearest_hero_of(by_team, tw.global_position)
	if taker: obj_taken[taker] = int(obj_taken.get(taker, 0)) + 1
	obj_events.append([match_time, "%s %s%s" % [Data.team_name(tw.team), tw.kind, "" if tw.lane < 0 else " " + Data.LANE_NAMES[tw.lane]], tw.team])
	var lane_txt := "" if tw.lane < 0 else " (%s lane)" % Data.LANE_NAMES[tw.lane]
	hud.feed("%s %s destroyed%s" % [Data.team_name(tw.team), tw.kind, lane_txt], Data.team_color(by_team))
	if tw.kind == "Gatewarden":
		# round 8 MAIN 1 item 3: GATE_BOUNTY split among the attacking heroes within 30 m
		var near: Array = []
		for hh in all_heroes():
			if is_instance_valid(hh) and hh.team == by_team and hh.alive and hh.global_position.distance_to(tw.global_position) <= 30.0:
				near.append(hh)
		var share: int = GATE_BOUNTY / maxi(near.size(), 1)
		for hh in near:
			hh.add_shards(share)
			if hh == player: _toast("Enemy Gatewarden down! +%d Shards" % share)
		if lane_gate_open(tw.team, tw.lane):
			_toast("%s %s gate is open — the Wardstones can be hit" % ["Enemy" if tw.team == Data.RED else "Your", Data.LANE_NAMES[tw.lane]])
	elif tw.kind == "Wardstone":
		_wardstone_down(tw, by_team)
	elif tw.kind != "Keystone":
		for b in bots:
			if b.team == by_team: b.add_shards(Data.SHARD_COLOSSUS if tw.kind == "Colossus" else Data.SHARD_BULWARK)
	if tw.team == Data.RED and by_team == Data.BLUE and (tw.kind == "Bulwark" or tw.kind == "Colossus"):
		var reward := Data.SHARD_COLOSSUS if tw.kind == "Colossus" else Data.SHARD_BULWARK
		player.add_shards(reward)
		_toast("Enemy %s down! +%d Shards" % [tw.kind, reward])
	if tw.kind == "Keystone":
		_end(tw.team == Data.RED, tw)

# round 8 MAIN 1 item 4: a dead Wardstone gives the attackers' grunts +25 % hp and damage in two lanes (first stone:
# Midway + the lane on its side; second: the rest); the second one unlocks the Keystone.
const GATE_BOUNTY := 250
const WARD_BUFF := 0.25
var ward_buff := {0: [1.0, 1.0, 1.0], 1: [1.0, 1.0, 1.0]}   # attacking team -> per-lane grunt multiplier
func _wardstone_down(tw: Tower, by_team: int) -> void:
	var buffed: Array = ward_buff[by_team]
	var lanes_now: Array = []
	var first := true
	for v in buffed:
		if v > 1.0: first = false
	if first:
		lanes_now = [1, 0 if tw.global_position.x < 0.0 else 2]
	else:
		for l in Data.LANE_NAMES.size():
			if buffed[l] <= 1.0: lanes_now.append(l)
	var names: Array = []
	for l in lanes_now:
		buffed[l] = 1.0 + WARD_BUFF
		names.append(Data.LANE_NAMES[l])
	print("[obj] wardstone down team=%s buff_lanes=%s t=%.1f" % [Data.team_name(tw.team), ",".join(names), match_time])
	for b in bots:
		if b.team == by_team: b.add_shards(Data.SHARD_BULWARK)
	if by_team == Data.BLUE and player.alive:
		player.add_shards(Data.SHARD_BULWARK)
	_toast("%s Wardstone down — %s grunts are stronger in %s" % ["Enemy" if tw.team == Data.RED else "Your", Data.team_name(by_team), " + ".join(names)])
	if not keystone_locked(tw.team) and float(ks_unlocked_at.get(tw.team, -1.0)) < 0.0:
		ks_unlocked_at[tw.team] = match_time
		_toast("%s KEYSTONE is now vulnerable!" % ("Enemy" if tw.team == Data.RED else "Your"))
		print("[siege] %s Keystone unlocked t=%.1f" % [Data.team_name(tw.team), match_time])

# round 8 MAIN 2 item 1: the Keystone's shell breaks at 40 % hp: 4 s invulnerable, a toast for both sides, and the
# defenders' dead heroes respawn at once (one time per Keystone)
var phase2_respawned := {0: false, 1: false}
func on_keystone_phase2(tw: Tower) -> void:
	var t := int(match_time)
	print("[obj] keystone phase2 team=%s t=%d:%02d" % [Data.team_name(tw.team), t / 60, t % 60])
	pace_mark("phase2", 1 - tw.team)
	_toast("The enemy KEYSTONE's shell broke — get inside the ring!" if tw.team == Data.RED else "Your KEYSTONE's shell broke — stand in the ring to block it!")
	if Audio.has_method("keystone_crack"): Audio.keystone_crack(tw.global_position)
	elif Audio.has_method("objective_charge"): Audio.objective_charge(tw.global_position)
	if not phase2_respawned[tw.team]:
		phase2_respawned[tw.team] = true
		for hh in all_heroes():
			if not is_instance_valid(hh) or hh.team != tw.team or hh.alive: continue
			if hh == player:
				player.respawn_timer = 0.0
			elif hh.has_method("respawn"):
				hh.respawn()
		print("[obj] keystone phase2 defenders respawned team=%s" % Data.team_name(tw.team))

var _ring_told := -99.0
func on_ring_blocked(tw: Tower) -> void:
	if tw.team == Data.RED and match_time - _ring_told > 6.0:
		_ring_told = match_time
		_toast("Clear the ring — two defenders block the KEYSTONE")

# round 7 MAIN 1b item 5: a Keystone unlocked for more than 5:00 starts cracking (1 % of max hp every 2 s)
func on_keystone_cracking(tw: Tower) -> void:
	if Audio.has_method("keystone_crack"): Audio.keystone_crack(tw.global_position, tw.team == player.team)   # round 8 SIDE A 3 item 2
	_toast("The enemy KEYSTONE is cracking — it will fall" if tw.team == Data.RED else "Your KEYSTONE is cracking — defend or lose")
	print("[obj] %s Keystone cracking t=%.1f (unlocked %.0f s)" % [Data.team_name(tw.team), match_time, tw.unlocked_for()])

# round 6 MAIN 1a item 5: Keystone alarm -> one toast + the objective alarm (round 9 MAIN 2 item 5: at 20 % of the phase-2 health)
func on_keystone_half(tw: Tower) -> void:
	_toast("Enemy KEYSTONE nearly down — finish it!" if tw.team == Data.RED else "Your KEYSTONE is nearly down — defend the base!")
	if Audio.has_method("objective_charge"): Audio.objective_charge(tw.global_position)
	print("[obj] %s Keystone at %d %% (alarm, round 9: was 50 %%) t=%.1f" % [Data.team_name(tw.team), int(round(Tower.ALARM_AT * 100.0)), match_time])

# ---- round 6 MAIN 3: death screen support ----
var world_env_res: Environment
var death_screen   # death_screen.gd (preloaded: no class-cache step needed)
var last_hit_name := "Hollow grunt"
var _last_php := -1.0
func match_over() -> bool: return state == S.OVER
func shop_is_open() -> bool: return state == S.SHOP
# who most likely hit the player (player.gd is SIDE A's: no damage signal there). Order: SIDE A's player.last_hit_by if
# it exists, else the nearest enemy hero within 30 m, else an enemy objective in range, else the nearest grunt / beast.
func _note_last_hit() -> void:
	var lh = player.get("last_hit_by")
	if lh is String and lh != "":
		last_hit_name = lh; return
	var pp: Vector3 = player.global_position
	var best = null; var bd := 30.0
	for hh in all_heroes():
		if hh != player and is_instance_valid(hh) and hh.alive and hh.team != player.team:
			var d: float = hh.global_position.distance_to(pp)
			if d < bd: bd = d; best = hh
	if best:
		last_hit_name = "%s %s" % [Data.team_name(best.team), Data.hero(best.hero_id).name]; return
	for tw in towers.values() + keystones.values():
		if is_instance_valid(tw) and tw.alive and tw.team != player.team and tw.global_position.distance_to(pp) <= tw.atk_range + 1.0:
			last_hit_name = "%s %s" % [Data.team_name(tw.team), tw.kind]; return
	var bc = null; bd = 20.0
	for c in get_tree().get_nodes_in_group("creep"):
		if is_instance_valid(c) and c.get("alive") and c.get("team") != player.team:
			var d: float = c.global_position.distance_to(pp)
			if d < bd: bd = d; bc = c
	if bc:
		last_hit_name = "Jungle beast" if bc.get("neutral") else "%s grunt" % Data.team_name(bc.team)

func _on_player_died() -> void:
	player.respawn_timer = 6.0 + match_time / 60.0 * 1.5
	if player.global_position.distance_to(spawn_point(Data.BLUE, 0)) < SPAWNKILL_R and _own_colossus_up(Data.BLUE):
		spawnkills += 1
	_last_php = -1.0
	_toast("You were slain")
	var by := Data.RED
	on_hero_killed(player, by)

func _own_colossus_up(t: int) -> bool:
	for l in Data.LANE_NAMES.size():
		var w = towers.get("%d:Colossus:%d" % [t, l])
		if w != null and is_instance_valid(w) and w.alive: return true
	return false

func _print_spawnkill() -> void:
	print("[spawnkill] %d (player deaths within %d m of its own spawn while >= 1 own Colossus stands; target 0) | ward ticks on enemy heroes %d" % [spawnkills, int(SPAWNKILL_R), ward_hits])

var end_win := false
var match_over_at := -1.0
func _end(win: bool, ks: Tower = null) -> void:
	if state == S.OVER: return
	state = S.OVER
	end_win = win
	match_over_at = match_time
	Audio.play_music(false)
	Audio.play("win" if win else "lose", -2.0)
	print("[match] over win=%s t=%.1f kills=%s" % [win, match_time, str(team_kills)])
	pace_mark("end", Data.BLUE if win else Data.RED)
	if ks:
		var p2: float = maxf(float(ks.p2_hero) + float(ks.p2_grunt), 1.0)
		print("[pace] phase2_dmg team=%s hero=%.0f%% grunts=%.0f%% (hero %.0f, grunts %.0f of the phase-2 hp)" % [Data.team_name(ks.team), 100.0 * ks.p2_hero / p2, 100.0 * ks.p2_grunt / p2, ks.p2_hero, ks.p2_grunt])
		var crack: float = float(ks.get("dmg_crack")) if ks.get("dmg_crack") != null else 0.0
		var tot := maxf(ks.dmg_hero + ks.dmg_grunt + crack, 1.0)
		print("[end] winner=%s t=%d:%02d keystone_dmg hero=%.0f%% grunts=%.0f%%%s" % [Data.team_name(Data.BLUE if win else Data.RED), int(match_time) / 60, int(match_time) % 60, 100.0 * ks.dmg_hero / tot, 100.0 * ks.dmg_grunt / tot, (" cracking=%.0f%%" % (100.0 * crack / tot)) if crack > 0.0 else ""])
	if demo:
		for b in bots: print(b.report_line(match_time))
		_print_idle()
		_print_pace()
		_print_spawnkill()
		while _follow_i < FOLLOW_CHECKS.size():
			print("[follow] %d:00 match over (ended %d:%02d)" % [int(FOLLOW_CHECKS[_follow_i]) / 60, int(match_time) / 60, int(match_time) % 60])
			_follow_i += 1
		demo_end = minf(demo_end, demo_t + 8.0)   # round 6: the end-of-match demo stops 8 s after the end (nothing happens after it)
	# the end is an event: a 2.5 s slow camera pull toward the fallen Keystone, then the result layer
	# round 7 MAIN 3 item 2: QA 6's gl_e run called _end from its harness with nodes already out of the tree (3 x
	# "!is_inside_tree()" at the global_transform reads below); guarded. Its SCRIPT ERROR was in qa_probe.gd itself.
	if ks and not selftest and is_instance_valid(player.cam) and is_instance_valid(ks) and is_inside_tree() and ks.is_inside_tree() and player.cam.is_inside_tree():
		var kp := ks.global_position + Vector3(0, 4.0, 0)
		var ec := Camera3D.new()
		ec.name = "EndCam"
		add_child(ec)
		ec.global_transform = player.cam.global_transform
		ec.fov = player.cam.fov
		ec.current = true
		var p0 := ec.global_position
		var away := p0 - kp; away.y = 0.0
		var p1 := kp + (away.normalized() if away.length() > 0.5 else Vector3(0, 0, 1)) * 16.0 + Vector3(0, 5.0, 0)
		var tw := create_tween()
		tw.tween_method(func(k: float):
			if not is_instance_valid(ec): return
			var e := k * k * (3.0 - 2.0 * k)
			ec.global_position = p0.lerp(p1, e)
			ec.look_at(kp, Vector3.UP), 0.0, 1.0, 2.5)
		await tw.finished
	_show_result(win)
	if demo:
		await get_tree().create_timer(3.0).timeout
		get_tree().quit()

# ---------------- overlay ----------------
func _build_overlay() -> void:
	overlay = CanvasLayer.new()
	overlay.layer = 20
	add_child(overlay)
	Juice.register(player.cam, overlay)

func hud_hitmark(crit := false, kill := false) -> void:
	if hud: hud.hitmark(crit, kill)

var toast_log: Array = []   # every toast this match (selftest scans it for banned words)

var toast_times: Array = []   # [match_time, text] per toast (round 9 MAIN 2 item 5: no two toasts at once)

func _toast(txt: String) -> void:
	toast_log.append(txt)
	toast_times.append([match_time, txt])
	if hud: hud.toast(txt)

func _floating_text(world: Vector3, txt: String, col: Color) -> void:
	if not is_instance_valid(player.cam): return
	if player.cam.is_position_behind(world): return
	var l := GameHUD.label(overlay, txt, 20, col)
	l.position = player.cam.unproject_position(world)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position", l.position + Vector2(0, -50), 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)

# ---------------- menu / hero select ----------------
func _build_menu() -> void:
	menu = CanvasLayer.new()
	menu.layer = 30
	add_child(menu)
	var r := Control.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.theme = GameHUD.make_theme()
	menu.add_child(r)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.07, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.add_child(bg)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.position = Vector2(-560, -380)
	v.custom_minimum_size.x = 1120
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	r.add_child(v)
	var title := GameHUD.label(v, "LANEBREAK", 96, Color(0.55, 0.9, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := GameHUD.label(v, "third-person lane shooter · 3 lanes · 3v3 with bots · v" + Data.VERSION, 20, Color(0.7, 0.72, 0.8))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pick := GameHUD.label(v, "CHOOSE YOUR HERO", 24, Color(1, 0.85, 0.5))
	pick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_CENTER; row.add_theme_constant_override("separation", 30)
	v.add_child(row)
	for id in Data.HERO_ORDER:
		row.add_child(_hero_card(id))
	var controls := GameHUD.label(v, "WASD move · Mouse aim · LMB fire · R reload · Shift dash (stamina) · Ctrl slide · Space jump / double jump\n1-3 abilities · 4 ultimate · Alt+1-4 upgrade · Z/X/V item actives · B shop · Esc pause", 15, Color(0.6, 0.65, 0.75))
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _hero_card(id: String) -> Control:
	var k := Data.hero(id)
	var p := PanelContainer.new(); p.custom_minimum_size = Vector2(500, 0)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.07, 0.08, 0.12, 0.95)
	sb.border_color = k.color; sb.set_border_width_all(3); sb.set_corner_radius_all(8)
	sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 14; sb.content_margin_bottom = 14
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 6); p.add_child(v)
	GameHUD.label(v, k.name.to_upper(), 40, k.color)
	GameHUD.label(v, k.title, 18, Color(0.8, 0.8, 0.85))
	GameHUD.label(v, k.blurb, 15, Color(0.75, 0.78, 0.85)).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameHUD.label(v, "%d HP · %.1f m/s · %s (%d dmg × %.1f/s, %d mag)" % [int(k.max_health), k.move_speed, k.gun_name, int(k.gun_damage), k.gun_fire_rate, k.gun_mag], 14, Color(0.65, 0.9, 0.85))
	for ab in k.abilities:
		GameHUD.label(v, "%s  %s — %s" % [ab.key, ab.name, ab.desc], 14, Color(0.85, 0.85, 0.9)).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var b := Button.new(); b.text = "PLAY AS %s" % k.name.to_upper(); b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(func(): choose_hero(id))
	v.add_child(b)
	return p

func choose_hero(id: String) -> void:
	picked_hero = id
	player.set_hero(id)
	_spawn_bots()
	_start_match()

func _show_menu() -> void:
	state = S.MENU
	menu.visible = true
	hud.visible = false
	set_mouse(Input.MOUSE_MODE_VISIBLE)

# B / Esc come from scripts/ui_input.gd, which processes while the tree is paused (QA 2 bugs 1-2).
var mouse_wanted: int = Input.MOUSE_MODE_VISIBLE   # what we asked for (headless display servers ignore mouse modes)

func set_mouse(m: int) -> void:
	mouse_wanted = m
	Input.set_mouse_mode(m)

func on_pause_key() -> void:
	match state:
		S.SHOP: close_panel()
		S.PLAY, S.PAUSE: _toggle_pause()
		S.OVER: play_again()

func on_restart_key() -> void:
	if state == S.OVER and is_instance_valid(_result_layer):
		play_again()

func on_shop_key() -> void:
	if state == S.PLAY:
		open_shop_panel()
	elif state == S.SHOP:
		close_panel()

func open_shop_panel() -> void:
	if state != S.PLAY: return
	state = S.SHOP
	get_tree().paused = true
	set_mouse(Input.MOUSE_MODE_VISIBLE)
	hud.open_shop()

# round 11 MAIN 3 item 5 (QA 10: no --qa=pause frame in round 10, LEAD 9's GL ticket "still rendering"): the pause stops
# the tree, so demo_t (and the --shots clock) never reached the shot time and the demo never ended. A timer that runs
# while paused draws two frames, writes the pending shot(s) and quits.
func _qa_pause_frame() -> void:
	await get_tree().create_timer(0.8, true).timeout
	if DisplayServer.get_name() != "headless":   # the dummy renderer of a headless run draws nothing (no post-draw signal)
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	var img: Image = null if DisplayServer.get_name() == "headless" else get_viewport().get_texture().get_image()
	var times: Array = _shots.duplicate() if not _shots.is_empty() else [demo_t]
	for t in times:
		if img: img.save_jpg("%s/shot_%05.1f.jpg" % [_shot_dir, float(t)], 0.9)
		print("[demo] shot t=%.1f (pause view, written while paused)" % float(t))
	_shots.clear()
	print("[qa] pause frame written, quitting")
	get_tree().quit()

func _toggle_pause() -> void:
	if state == S.PLAY:
		state = S.PAUSE
		get_tree().paused = true
		set_mouse(Input.MOUSE_MODE_VISIBLE)
		_panel = CanvasLayer.new(); _panel.layer = 28; _panel.process_mode = Node.PROCESS_MODE_ALWAYS; add_child(_panel)
		var r := Control.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.theme = hud.theme_; _panel.add_child(r)
		var bg := ColorRect.new(); bg.color = Color(0.02, 0.03, 0.06, 0.8); bg.set_anchors_preset(Control.PRESET_FULL_RECT); r.add_child(bg)
		# round 9 MAIN 2 item 1 (REGRESSION r8: a manual position after add_child put the box at the top-left corner, only
		# its bottom-right showed): a full-rect CenterContainer centres the 480 px box at any window size (Godot docs,
		# "Using Containers": CenterContainer keeps children at their minimum size in the centre)
		var cc := CenterContainer.new(); cc.name = "PauseCenter"; cc.set_anchors_preset(Control.PRESET_FULL_RECT); r.add_child(cc)
		var v := VBoxContainer.new(); v.name = "PauseBox"; v.custom_minimum_size.x = 480
		v.add_theme_constant_override("separation", 12); cc.add_child(v)
		GameHUD.label(v, "PAUSED", 48, Color(0.8, 0.9, 1.0)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Audio.build_volume_rows(v)   # Master / Music / SFX / UI, saved to user://settings.cfg (SIDE A 3)
		_build_sens_row(v)
		var b := Button.new(); b.text = "Resume (Esc)"; b.pressed.connect(close_panel); v.add_child(b)
		var q := Button.new(); q.text = "Quit"; q.pressed.connect(quit_game); v.add_child(q)
		for pb in [b, q]: pb.pressed.connect(func(): Audio.play_ui("click", -10.0))
		_min_font(v, PAUSE_FONT)   # round 8 MAIN 4 item 6: pause text >= 20 px on the 1280x720 canvas (was 12 / 9.3 px)
	elif state == S.PAUSE:
		close_panel()

const PAUSE_FONT := 20
func _min_font(root: Node, px: int) -> void:
	for n in root.find_children("*", "Control", true, false):
		if n is Label or n is Button or n is LineEdit or n is CheckBox or n is OptionButton:
			if n.get_theme_font_size("font_size") < px: n.add_theme_font_size_override("font_size", px)

# round 9 MAIN 2 item 6 (ref_compare V1 "first frame is a wall"): everything taller than 1.2 m whose footprint comes
# within 8 m in front of a spawn point (front = toward the map centre, inside a 50 degree half-angle cone)
const SPAWN_CLEAR_R := 8.0
const SPAWN_CLEAR_H := 1.2
func _front_hit(sp: Vector3, fwd: Vector3, c: Vector3, half: Vector2) -> bool:
	# nearest point of the footprint box (axis-aligned, centre c, half size) to the spawn point
	var q := Vector3(clampf(sp.x, c.x - half.x, c.x + half.x), 0, clampf(sp.z, c.z - half.y, c.z + half.y))
	var d := Vector3(q.x - sp.x, 0, q.z - sp.z)
	if d.length() > SPAWN_CLEAR_R: return false
	if d.length() < 0.01: return true
	var ahead := d.dot(fwd)
	return ahead > 0.0 and ahead >= d.length() * cos(deg_to_rad(50.0))
func spawn_exit_blockers() -> Array:
	var out: Array = []
	for t in [Data.BLUE, Data.RED]:
		for ln in Data.LANE_NAMES.size():
			var sp := spawn_point(t, ln)
			var fwd := Vector3(0, 0, -signf(sp.z))
			for part in world._parts.keys():
				for xf in world._parts[part]:
					var tr: Transform3D = xf
					var sx := tr.basis.x.length(); var sy := tr.basis.y.length(); var sz := tr.basis.z.length()
					var hy := absf(tr.basis.y.y) * 0.5 + absf(tr.basis.x.y) * 0.5 + absf(tr.basis.z.y) * 0.5
					var top := tr.origin.y + hy
					if top <= SPAWN_CLEAR_H: continue
					var hx := maxf(sx, sz) * 0.5
					if _front_hit(sp, fwd, tr.origin, Vector2(hx, hx)): out.append("t%d ln%d part %s at %s top %.1f m" % [t, ln, part, str(tr.origin.snapped(Vector3.ONE * 0.1)), top])
			for b in world.buildings:
				if _front_hit(sp, fwd, b.pos, Vector2(b.size.x, b.size.z) * 0.5): out.append("t%d ln%d building at %s" % [t, ln, str(b.pos)])
			for n in get_tree().get_nodes_in_group("cover"):
				if _front_hit(sp, fwd, n.global_position, Vector2(1.1, 1.1)): out.append("t%d ln%d cover at %s" % [t, ln, str(n.global_position)])
			for n in get_tree().get_nodes_in_group("tower"):
				if _front_hit(sp, fwd, n.global_position, Vector2(1.3, 1.3)): out.append("t%d ln%d %s at %s" % [t, ln, n.kind, str(n.global_position)])
	return out

# round 9 MAIN 2 item 1: the pause box's rect and the viewport rect (selftest: box inside the viewport, centred)
func pause_box_rect() -> Rect2:
	if _panel == null or not is_instance_valid(_panel): return Rect2()
	var v = _panel.find_child("PauseBox", true, false)
	return v.get_global_rect() if v else Rect2()

# smallest font size of the visible text in the pause panel (selftest)
func pause_min_font() -> int:
	if _panel == null or not is_instance_valid(_panel): return 0
	var mn := 999
	for n in _panel.find_children("*", "Control", true, false):
		if (n is Label or n is Button) and n.is_visible_in_tree() and str(n.text) != "":
			mn = mini(mn, n.get_theme_font_size("font_size"))
	return mn

# round 7 (William msg 38348): mouse sensitivity on the reference game's scale (0.044 deg per count per unit, default 1.25),
# saved to user://settings.cfg [mouse] sens
const SENS_MIN := 0.2
const SENS_MAX := 5.0
func _load_sens() -> void:
	var cf := ConfigFile.new()
	if Audio._persist() and cf.load("user://settings.cfg") == OK:
		Hero.sens = clampf(float(cf.get_value("mouse", "sens", Hero.DEFAULT_SENS)), SENS_MIN, SENS_MAX)

func _set_sens(val: float) -> void:
	Hero.sens = clampf(val, SENS_MIN, SENS_MAX)
	if not Audio._persist(): return
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("mouse", "sens", Hero.sens)
	cf.save("user://settings.cfg")

func _build_sens_row(parent: Node) -> HSlider:
	var hb := HBoxContainer.new(); parent.add_child(hb)
	var l := Label.new(); l.text = "Mouse"; l.custom_minimum_size.x = 90
	l.add_theme_font_size_override("font_size", 20); hb.add_child(l)
	var s := HSlider.new(); s.min_value = SENS_MIN; s.max_value = SENS_MAX; s.step = 0.05
	s.custom_minimum_size.x = 210; s.value = Hero.sens; s.name = "mouse_sens"; hb.add_child(s)
	var n := Label.new(); n.text = "%.2f" % Hero.sens; n.custom_minimum_size.x = 70
	n.add_theme_font_size_override("font_size", 20); hb.add_child(n)
	s.value_changed.connect(func(val): _set_sens(val); n.text = "%.2f" % Hero.sens)
	var hint := Label.new(); hint.text = "Mouse scale (default 1.25)"; hint.add_theme_font_size_override("font_size", 20)
	hint.modulate = Color(0.7, 0.75, 0.85); parent.add_child(hint)
	return s

func close_panel() -> void:
	if _panel and is_instance_valid(_panel):
		_panel.queue_free()
		_panel = null
	hud.close_shop()
	if state in [S.PAUSE, S.SHOP]:
		state = S.PLAY
		get_tree().paused = false
		hud.refresh_items()
		if not demo:
			set_mouse(Input.MOUSE_MODE_CAPTURED)

var _result_layer: CanvasLayer
var result_rows := 0
var quit_requested := false       # selftest: Quit is recorded instead of ending the test run
var restart_requested := false    # selftest: the scene reload is recorded instead of restarting the test run

const RESULT_HEAD_PX := 22
const RESULT_ROW_PX := 24
const RESULT_STATS_PX := 24
const RESULT_KEY_PX := 22
func _show_result(win: bool) -> void:
	set_mouse(Input.MOUSE_MODE_VISIBLE)
	var cl := CanvasLayer.new(); cl.layer = 35; cl.process_mode = Node.PROCESS_MODE_ALWAYS; add_child(cl)
	_result_layer = cl
	var bg := ColorRect.new(); bg.color = Color(0.02, 0.03, 0.06, 0.88); bg.set_anchors_preset(Control.PRESET_FULL_RECT); cl.add_child(bg)
	# round 7 MAIN 3 item 1 (brief iter_07/visual/result_brief.jpg): text 22-24 px on the 1080 canvas (>= 14.6 px at
	# 720p; v1.6 had 15 / 18 px = 10 / 12 px at 720p), the box 800 px wide and centred, the HUD hidden behind it
	if hud: hud.visible = false
	var v := VBoxContainer.new(); v.name = "ResultBox"; v.set_anchors_preset(Control.PRESET_CENTER); v.position = Vector2(-400, -170); v.custom_minimum_size.x = 800
	v.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_theme_constant_override("separation", 10); cl.add_child(v)
	var t := GameHUD.label(v, "VICTORY" if win else "DEFEAT", 80, Color(0.5, 0.9, 0.6) if win else Color(1, 0.4, 0.4))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var st := GameHUD.label(v, "Match time %d:%02d · Team kills %d–%d · Orbs secured %d" % [int(match_time) / 60, int(match_time) % 60, team_kills[0], team_kills[1], secured], RESULT_STATS_PX, Color(0.8, 0.8, 0.85))
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# round 6 MAIN 1a item 5: one row per hero: K / D / shards earned / objectives taken
	var grid := GridContainer.new(); grid.name = "HeroRows"; grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 36); grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for htxt in ["HERO", "K", "D", "SHARDS", "OBJECTIVES"]:
		GameHUD.label(grid, htxt, RESULT_HEAD_PX, Color(0.6, 0.65, 0.72))
	result_rows = 0
	for hh in all_heroes():
		if not is_instance_valid(hh): continue
		var tc: Color = Data.team_color(hh.team)
		GameHUD.label(grid, ("You (%s)" % Data.hero(hh.hero_id).name) if hh == player else "%s %s" % [Data.team_name(hh.team), Data.hero(hh.hero_id).name], RESULT_ROW_PX, tc.lightened(0.25))
		for val in [hh.kills, hh.deaths, hh.shards_earned, int(obj_taken.get(hh, 0))]:
			GameHUD.label(grid, str(val), RESULT_ROW_PX, Color(0.9, 0.9, 0.92))
		result_rows += 1
	var rk := GameHUD.label(v, "R — play again", RESULT_KEY_PX, Color(0.7, 0.75, 0.8))
	rk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# QA 2 bug 4: the result screen was a dead end (no button, no key)
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_CENTER; row.add_theme_constant_override("separation", 24)
	v.add_child(row)
	var again := Button.new(); again.name = "PlayAgain"; again.text = "Play again (Esc)"; again.custom_minimum_size = Vector2(240, 52)
	again.add_theme_font_size_override("font_size", 22); again.pressed.connect(play_again); row.add_child(again)
	var qb := Button.new(); qb.name = "Quit"; qb.text = "Quit"; qb.custom_minimum_size = Vector2(160, 52)
	qb.add_theme_font_size_override("font_size", 22); qb.pressed.connect(quit_game); row.add_child(qb)

# Back to hero select with a fresh match: reload the scene (every tower, unit, timer and score starts clean).
func play_again() -> void:
	if state != S.OVER: return
	get_tree().paused = false
	state = S.MENU
	if is_instance_valid(_result_layer): _result_layer.queue_free()
	if selftest:
		restart_requested = true
		return
	get_tree().call_deferred("reload_current_scene")

func quit_game() -> void:
	if selftest:
		quit_requested = true
		return
	get_tree().quit()

# ---------------- demo autopilot (clip recording + smoke test) ----------------
var _demo_retreat := false
var _dbg_from := float(OS.get_environment("LB_DEMO_DBG")) if OS.get_environment("LB_DEMO_DBG") != "" else -1.0   # autopilot trace from this match time
var _demo_retreat_until := -99.0
var _demo_retreat_z := 20.0
var _demo_wall0 := -1

func _demo_step(delta: float) -> void:
	if bench:
		var now_us := Time.get_ticks_usec()
		if demo_t > 1.0 and _bench_last_us > 0:
			_bench_ms.append((now_us - _bench_last_us) / 1000.0)
			_perf_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			_perf_proc += Performance.get_monitor(Performance.TIME_PROCESS)
		_bench_last_us = now_us
	if _demo_wall0 < 0:
		_demo_wall0 = Time.get_ticks_msec()
	demo_t += delta
	if qa_view == "death" and not _qa_done and demo_t > 2.0:   # round 6 MAIN 3: --qa=death kills the player at 2 s (frame at 3 s)
		_qa_done = true
		last_hit_name = "Hollow Sable"
		player.take_damage(player.hp + 1000.0, Data.RED, false, player.global_position)
	if qa_view == "board" and demo_t > 1.5 and hud.has_method("show_board") and not hud.board_open():   # round 8 SIDE A 1 item 5
		hud.show_board(true)
	if qa_view == "pause" and not _qa_done and demo_t > 2.0 and state == S.PLAY:   # round 9 MAIN 2 item 1: fixed pause view
		_qa_done = true
		_toggle_pause()
		_qa_pause_frame()
	if qa_view == "shop" and not _qa_done and demo_t > 1.5:
		_qa_done = true
		if hud.has_method("qa_shop_setup"): hud.qa_shop_setup()   # round 6 SIDE A 1 item 5
		hud.open_shop()
	if _shot_mode:
		# software GL under xvfb renders ~0.3 fps: only draw the few frames right before each shot
		RenderingServer.render_loop_enabled = not _shots.is_empty() and demo_t >= float(_shots[0]) - 0.15
	if not _shots.is_empty() and demo_t >= _shots[0]:
		var t: float = _shots.pop_front()
		DirAccess.make_dir_recursive_absolute(_shot_dir)
		var img := get_viewport().get_texture().get_image()
		if img:
			if _clip_mode:
				_clip_n += 1
				img.save_jpg("%s/frame_%05d.jpg" % [_shot_dir, _clip_n], 0.88)
			else:
				img.save_jpg("%s/shot_%05.1f.jpg" % [_shot_dir, t], 0.9)
		print("[demo] shot t=%.1f" % t)
	if demo_t > demo_end:
		var wall := (Time.get_ticks_msec() - _demo_wall0) / 1000.0
		print("[demo] avg fps %.1f (frames drawn %d, process frames %d, %.1f s wall for %.1f s demo%s)" % [Engine.get_frames_drawn() / maxf(wall, 0.001), Engine.get_frames_drawn(), Engine.get_process_frames(), wall, demo_t, ", shot mode renders only near shots" if _shot_mode else ""])
		if bench and not _bench_ms.is_empty():
			var srt := _bench_ms.duplicate(); srt.sort()
			var tot := 0.0
			for x in srt: tot += x
			print("[bench] %d frames, mean %.2f ms, p95 %.2f ms, max %.2f ms per frame (wall time between frames = process + physics, headless, %d cores)" % [srt.size(), tot / srt.size(), srt[int(srt.size() * 0.95)], srt[-1], OS.get_processor_count()])
			print("[bench] engine monitors: physics step %.2f ms, process step %.2f ms per frame%s" % [_perf_phys * 1000.0 / srt.size(), _perf_proc * 1000.0 / srt.size(), " (bots stopped: --bench-nobots)" if bench_nobots else ""])
			if Prof.on: print(Prof.line(Engine.get_physics_frames()))
		_print_idle()
		_print_pace()
		_print_spawnkill()
		print("[demo] reached end, quitting")
		get_tree().quit()
		return
	if qa_view == "objectives":
		_qa_objectives()
		return
	if qa_view == "den" and not _qa_done:   # round 9: the match clock jumps to 4:58 so the large den opens at t = 2
		_qa_done = true
		match_time = 298.0
	if qa_view in ["d1", "d2", "d3", "d4"] and not _qa_done:   # round 9: districts at 3:00 (crates and idols up)
		_qa_done = true
		match_time = 179.0
	if qa_view in ["map", "base", "den", "d1", "d2", "d3", "d4"]:
		_qa_cam_view()
		player.want_fire = false; player.want_move = Vector3.ZERO
		return
	if demo_idle:   # round 7 MAIN 1a item 4: never leaves spawn, no input at all
		player.want_fire = false; player.want_move = Vector3.ZERO
		return
	_follow_tick()
	if demo_passive:
		_demo_passive_step(delta)
		return
	var p := player
	if not p.alive:
		p.want_fire = false; p.want_move = Vector3.ZERO
		return
	var lx: float = Data.lane_x(0, 0.0)   # round 10: lanes bow; uses below go through Data.lane_*(0, z)
	var eb = towers.get("%d:Bulwark:0" % Data.RED)
	# round 4 MAIN 3: once the enemy left Bulwark has fallen (after the fixed views), the autopilot walks with its wave
	# to the next objective and only fights grunts and heroes; the objectives are left to the wave and the bots, so the
	# lane pace stays the game's own (spec: first enemy Bulwark 3:30-7:00, do not retune). Until then: round 3's demo.
	# round 5 MAIN 2 item 6: follow mode starts right after the fixed views (58 s), not only once the enemy Bulwark has
	# fallen: v1.5's bots defend with their full kit, and holding at z -2 behind a Bulwark that only the wave may hurt put
	# the first enemy Bulwark at 12:00 (band 3:30-7:00). The Bulwark's 10 % floor before 3:30 keeps the early bound.
	var late: bool = demo_t > 58.0
	# round 5 MAIN 2 item 6: in follow mode (after the first enemy Bulwark, so the [pace] check is untouched) the hero also
	# shoots an open lane objective with its wave, like a player would; v1.4's demo never took a Colossus in 15 min
	var tgt = _nearest_enemy(true)
	var orb = _nearest_orb()
	var aim_pos := Vector3.ZERO
	var has_aim := false
	if orb:
		aim_pos = orb.global_position; has_aim = true
	elif tgt:
		aim_pos = tgt.global_position + Vector3(0, 1.0 if not tgt.is_in_group("tower") else 3.0, 0); has_aim = true
	# V7 (objective): from 50 s look at the enemy left Bulwark and shoot it (its shield rule shows as BLOCKED hits)
	# round 3 (spec MAIN 2h): while our wave stands at the enemy Bulwark (its shield is down), the demo pours its
	# fire into it instead of the grunts, so the objective loses >= 300 hp by 0:55 and V7 shows the push
	# (stops at 80% so the Bulwark still stands, exposed-below-50% never triggers, in V7 at 0:55)
	var eb_open: bool = demo_t > 34.0 and is_instance_valid(eb) and eb.alive and eb.hp > eb.max_hp * 0.80 and not eb._protected_from_hero() and p.global_position.distance_to(eb.global_position) < p.gun_range and bulwark_pace_ok(eb, Data.BLUE)
	var eb_look := false
	if ((demo_t > 50.0 and not late) or eb_open) and is_instance_valid(eb) and eb.alive and not orb:
		aim_pos = eb.global_position + Vector3(0, 3.0, 0); has_aim = true; eb_look = true
	if has_aim:
		var pivot := p.cam.global_position
		var dir := (aim_pos - pivot)
		var horiz := Vector2(dir.x, dir.z).length()
		var yaw := atan2(-dir.x, -dir.z)
		var pitch := atan2(dir.y, max(0.1, horiz))
		p.set_look(lerp_angle(p.yaw, yaw, 0.25), lerpf(p.pitch, clampf(pitch, -0.35, 0.35), 0.25))   # demo camera: never stare at the floor
		p.want_fire = p.global_position.distance_to(aim_pos) < p.gun_range
		if (eb_look or tgt == eb) and not eb_open and not late and is_instance_valid(eb) and not eb._protected_from_hero():
			p.want_fire = false    # V7 looks at the objective; only its shield-blocked hits show, it is not finished off
	else:
		p.want_fire = false
		p.set_look(lerp_angle(p.yaw, 0.0, 0.1), lerpf(p.pitch, -0.05, 0.1))
	# push past mid-lane with the wave and reach the enemy Bulwark (z -22) by ~40 s so V6/V7 show a push and an
	# objective (eval 1 SHOULD 3b: the old clamp at z -6 never left mid-lane, not even in 15 min)
	var push_z: float = clampf(36.0 - demo_t * 1.4, -16.5, 36.0)
	# round 3 (spec MAIN 2h, V4 at 0:18 needs a fight in front): after the buy at 0:13 walk to mid quicker, where the
	# enemy hero holds the lane, and wait there for the next wave
	if demo_t > 13.0 and demo_t <= 28.0:
		push_z = maxf(minf(push_z, 18.0 - (demo_t - 13.0) * 4.2), -3.0)
	# push behind the own wave (grunts tank the Bulwark, and the Bulwark only takes hero damage with grunts near)
	var ks_open = _demo_keystone_open() if late else null
	# round 8 MAIN 3 item 1: the demo hero walks with its wave from 0:30 (the fight at reference size: units 12-15 m away)
	if late or demo_t > 30.0:
		push_z = _demo_follow_z(lx)
	elif demo_t > 44.0:
		var nb = towers.get("%d:Bulwark:0" % Data.RED)
		if is_instance_valid(nb) and nb.alive:
			push_z = -2.0    # hold just outside the enemy Bulwark's 18 m reach (heroes can't dive it without grunts)
		else:
			push_z = _demo_follow_z(lx)   # round 7 MAIN 2 item 4: the near enemy Bulwark fell -> follow the wave
	elif demo_t > 28.0:
		var front := 99.0
		for c in group_cached("creep"):
			if is_instance_valid(c) and c.alive and c.team == Data.BLUE and absf(Data.lane_offset(0, c.global_position)) < 7.0:
				front = minf(front, c.global_position.z)
		push_z = maxf(push_z, (front + 3.5) if front < 98.0 else -3.0)
	var dest := Data.lane_pos(0, push_z)
	# round 6 MAIN 1a item 3: with both lane objectives down and the Keystone open, follow the wave to 16 m from the
	# Keystone and shoot it (v1.5 held at z -28 and never finished a match)
	if ks_open:
		var kp: Vector3 = ks_open.global_position
		var kdir := Vector3(Data.lane_x(0, kp.z + 16.0) - kp.x, 0, 16.0).normalized()
		var stand := kp + kdir * (7.0 if ks_open.phase == 2 else 16.0)   # round 8: phase 2 counts only from inside the ring
		var wf := 99.0
		for c in group_cached("creep"):
			if is_instance_valid(c) and c.alive and c.team == Data.BLUE and c.global_position.z < -20.0 and absf(c.global_position.x - Data.lane_x(0, c.global_position.z) * 0.5) < 14.0:
				wf = minf(wf, c.global_position.z)
		# no wave in front: hold in the lane just outside the beam (23.5 m) where the Keystone is in sight past the
		# inner block at z -38 (from z -28 the block hid it: 533 hero damage in 4 minutes in run expB)
		var hold_z: float = kp.z + signf(-kp.z) * sqrt(maxf(23.5 * 23.5 - (Data.lane_x(0, kp.z + 15.0) - kp.x) * (Data.lane_x(0, kp.z + 15.0) - kp.x), 1.0))
		var dz: float = maxf(stand.z, wf + 9.0) if wf < 98.0 else hold_z
		dest = Vector3(Data.lane_x(0, dz) if dz > -36.0 else lerpf(Data.lane_x(0, dz), stand.x, clampf((-36.0 - dz) / maxf(-36.0 - stand.z, 0.1), 0.0, 1.0)), 0, dz)
		var hero_close: bool = tgt != null and tgt.is_in_group("hero") and p.global_position.distance_to(tgt.global_position) < 15.0
		hero_close = hero_close or (tgt != null and tgt.is_in_group("creep") and p.global_position.distance_to(tgt.global_position) < 12.0)   # clear grunts at arm's length first
		if not hero_close and not orb and p.global_position.distance_to(kp) < p.gun_range and not ks_open._protected_from_hero():
			var dirk := (kp + Vector3(0, 4.0, 0)) - p.cam.global_position
			p.set_look(lerp_angle(p.yaw, atan2(-dirk.x, -dirk.z), 0.25), lerpf(p.pitch, clampf(atan2(dirk.y, maxf(0.1, Vector2(dirk.x, dirk.z).length())), -0.35, 0.35), 0.25))
			p.want_fire = true
	# round 8 MAIN 3 item 1: shooting a grunt or hero, hold 12-15 m from it (was up to 30 m)
	if demo_t > 30.0 and not ks_open and tgt and is_instance_valid(tgt) and not tgt.is_in_group("tower") and p.want_fire:
		var off: Vector3 = p.global_position - tgt.global_position; off.y = 0
		if off.length() > DEMO_HOLD_MAX:
			dest = tgt.global_position + off.normalized() * DEMO_HOLD
	if tgt and tgt.is_in_group("hero") and p.global_position.distance_to(tgt.global_position) < 8.0:
		dest = p.global_position + (p.global_position - tgt.global_position).normalized() * 5.0
	# retreat toward the own base when low, come back once healed
	# (one fixed fall-back point per retreat, at most 9 s, then 10 s before the next one unless nearly dead,
	# so the hero comes back to the lane instead of walking home and staying there)
	if not _demo_retreat and p.hp < p.max_hp * 0.3 and (demo_t > _demo_retreat_until + 10.0 or p.hp < p.max_hp * 0.15):
		_demo_retreat = true
		_demo_retreat_until = demo_t + 9.0
		_demo_retreat_z = minf(p.global_position.z + 12.0, 22.0)
	if _demo_retreat and (demo_t > _demo_retreat_until or p.hp > p.max_hp * (0.45 if late else 0.55)):   # follow mode: back to the wave once healed to 45 %
		_demo_retreat = false
	if _demo_retreat:
		dest = Data.lane_pos(0, _demo_retreat_z)
	# round 5 MAIN 2 item 6 (QA 4: the demo hero ended with 27,678 unspent shards): from follow mode on (never before
	# 60 s, so the fixed views do not change) it buys with its hero's bot build order
	if late and demo_t > 60.0:
		for id in Data.BOT_BUILDS.get(p.hero_id, []):
			if p.owns(id): continue
			var it: Dictionary = Data.item(id)
			if p.shards >= int(it.cost) and p.buy_item(it): hud.refresh_items()
			break
	# follow mode: casts its two damage abilities like a player at a grunt or hero within 22 m, at most every 4 s
	# (ult + 1.5 s gaps made the 2-bot Hollow side lose 11 and 13 deaths in 15 min; no casts at all: same pace)
	if late and tgt and is_instance_valid(tgt) and not tgt.is_in_group("tower") and p.global_position.distance_to(tgt.global_position) < 22.0:
		_demo_cast_t -= delta
		if _demo_cast_t <= 0.0:
			for i in [1, 2]:
				if p.ab_cd[i] <= 0.0 and p.try_ability(i):
					_demo_cast_t = 4.0
					break
	if p.hp < p.max_hp * 0.45:
		var acts := p.actives()
		for i in acts.size():
			if acts[i].active.kind == "heal":
				p.use_active(i)
	# spend ability points as they come (cheapest upgrade first)
	if p.ap > 0:
		var best := -1
		for i in 4:
			if p.ab_level[i] < 3 and Data.AP_COST[p.ab_level[i]] <= p.ap and (best < 0 or p.ab_level[i] < p.ab_level[best]):
				best = i
		if best >= 0:
			p.upgrade_ability(best)
	var mv := dest - p.global_position
	mv.y = 0
	p.want_move = mv.normalized() if mv.length() > 0.6 else Vector3.ZERO
	if _dbg_from >= 0.0 and demo_t >= _dbg_from and Engine.get_physics_frames() % 30 == 0:
		print("[dbg] t=%.1f z=%.1f push=%.1f dest=%.1f retreat=%s hp=%d late=%s tgt=%s" % [demo_t, p.global_position.z, push_z, dest.z, _demo_retreat, p.hp, late, tgt.name if tgt else "-"])
	p.want_slide = demo_t > 3.0 and demo_t < 3.9
	if demo_t > 1.6 and demo_phase == 0:
		demo_phase = 1; p.want_dash = true                       # stamina dash
	elif demo_t > 1.75 and demo_phase == 1:
		demo_phase = 2; p.want_jump = true                       # dash-jump
	elif demo_t > 6 and demo_phase == 2:
		demo_phase = 3; p.try_ability(0)
	elif demo_t > 10 and demo_phase == 3:
		demo_phase = 4; p.try_ability(1)
	elif demo_t > 13 and demo_phase == 4:
		demo_phase = 5
		p.add_shards(6000)
		for id in ["w1", "v2", "s1", "v5"]:
			p.buy_item(Data.item(id))
		p.upgrade_ability(1); p.upgrade_ability(0)
		hud.refresh_items()
		_toast("Bought Scrapshot + Mending Draught + Hexfocus + Ironroot Heart · upgraded abilities")
	elif demo_t > 17 and demo_phase == 5:
		demo_phase = 6; p.try_ability(2)
	elif demo_t > 24 and demo_phase == 6:
		demo_phase = 7; p.try_ability(3)
	elif demo_t > 30 and demo_phase == 7:
		demo_phase = 8; p.try_ability(1)
	if p.ammo == 0 and not p._reloading:
		p.start_reload()
	_last_log += delta
	if _last_log > 2.0:
		_last_log = 0.0
		var ebl = towers.get("%d:Bulwark:0" % Data.RED)
		var fwd := -p.cam.global_basis.z
		var front_n := 0
		for u in group_cached("unit"):
			if is_instance_valid(u) and u != p and u.get("team") == Data.RED and u.get("alive") and not u.is_in_group("tower"):
				var dv: Vector3 = u.global_position - p.global_position
				if dv.length() < 25.0 and dv.normalized().dot(fwd) > 0.5:
					front_n += 1
		var eh := []
		for h in all_heroes():
			if h.team == Data.RED: eh.append("(%.0f,%.0f,%s)" % [h.global_position.x, h.global_position.z, h.alive])
		var rc := []
		for c in group_cached("creep"):
			if is_instance_valid(c) and c.alive and c.team == Data.RED and absf(Data.lane_offset(0, c.global_position)) < 8: rc.append("%.0f" % c.global_position.z)
		print("[demo] t=%.1f front_enemies_25m=%d enemy_heroes=%s red_grunts_lane_z=%s" % [demo_t, front_n, " ".join(eh), ",".join(rc)])
		print("[demo] t=%.1f phase=%d shards=%d hp=%.0f/%.0f ap=%d lvl=%s kills=%d pos=(%.1f,%.1f) heroes_alive=%d creeps=%d enemyBulwarkL=%s" % [demo_t, demo_phase, p.shards, p.hp, p.max_hp, p.ap, str(p.ab_level), creep_kills, p.global_position.x, p.global_position.z, all_heroes().filter(func(x): return x.alive).size(), group_cached("creep").size(), ("%.0f/%.0f" % [ebl.hp, ebl.max_hp]) if is_instance_valid(ebl) and ebl.alive else "down"])
		var rks = keystones.get(Data.RED)
		if is_instance_valid(rks) and rks.alive and not keystone_locked(Data.RED) and int(demo_t / 30.0) != _ks_tick:
			_ks_tick = int(demo_t / 30.0)
			var near := 0
			var best_z := 99.0
			for c in group_cached("creep"):
				if is_instance_valid(c) and c.get("team") == Data.BLUE and c.get("alive"):
					if c.global_position.distance_to(rks.global_position) < 25.0: near += 1
					best_z = minf(best_z, c.global_position.z)
			print("[ks] t=%.1f red Keystone %.0f/%.0f dmg hero %.0f grunt %.0f | blue grunts within 25 m %d, lead blue grunt z=%.1f | demo hero d=%.1f" % [match_time, rks.hp, rks.max_hp, rks.dmg_hero, rks.dmg_grunt, near, best_z, p.global_position.distance_to(rks.global_position)])

# round 4 MAIN 3 (QA 3: the demo hero stood at (-15, -2) from 4:30 to the end while its wave fought 30 m ahead):
# walk with the own wave, 11 m behind the lead grunt (8-14 m band, never past it); with no wave in the lane, wait just
# outside the reach of the next enemy objective that still stands.
# [pace] line at the end of every demo: when each objective fell (round 4 MAIN 3; reference bot match: the first lane
# objective fell between 4:40 and 5:50, IGN_FhJDzbVRSgE @ 4:40 / 5:50). Band for the first enemy Bulwark: 3:30-7:00.
# round 4 MAIN 3 acceptance: at 6:00, 9:00 and 12:00 the demo hero stands within 20 m of the blue wave's front in its lane
const FOLLOW_CHECKS := [360.0, 540.0, 720.0]
var _follow_i := 0
var _demo_cast_t := 0.0
# round 5 (LEAD 4 question, spec "Last"): when the lane is empty at the check second (both waves dead), use the nearest
# second within +-20 s that has a grunt in the lane and say which second was used.
var _follow_samples := {}     # whole second -> [hero z, alive, blue front z (99 = none), red front z (-99 = none)]
var _follow_sec := -1
var _follow_wait := -1.0      # check time waiting for a later second with a grunt
func _follow_sample() -> Array:
	var lx: float = Data.lane_x(0, 0.0)   # round 10: lanes bow; uses below go through Data.lane_*(0, z)
	var blue := 99.0; var red := -99.0
	for c in group_cached("creep"):
		if is_instance_valid(c) and c.alive and absf(Data.lane_offset(0, c.global_position)) < 7.0:
			if c.team == Data.BLUE: blue = minf(blue, c.global_position.z)
			elif c.team == Data.RED: red = maxf(red, c.global_position.z)
	return [player.global_position.z, player.alive, blue, red]

func _follow_has(smp: Array) -> bool:
	return float(smp[2]) < 98.0 or float(smp[3]) > -98.0

func _follow_tick() -> void:
	var sec := int(demo_t)
	if sec != _follow_sec:
		_follow_sec = sec
		for ft in FOLLOW_CHECKS:
			if absf(float(sec) - ft) <= 20.0:
				_follow_samples[sec] = _follow_sample()
				break
		if _follow_wait >= 0.0:
			var t := _follow_wait
			var back := -1
			for b in range(int(t), int(t) - 21, -1):
				if _follow_samples.has(b) and _follow_has(_follow_samples[b]): back = b; break
			var db := (t - float(back)) if back >= 0 else 99.0
			if _follow_samples.has(sec) and _follow_has(_follow_samples[sec]) and float(sec) - t < db:
				_print_follow(t, sec); _follow_wait = -1.0
			elif float(sec) - t >= db:
				_print_follow(t, back); _follow_wait = -1.0
			elif float(sec) - t >= 20.0:
				_print_follow(t, -1); _follow_wait = -1.0
	if _follow_i < FOLLOW_CHECKS.size() and demo_t >= FOLLOW_CHECKS[_follow_i]:
		var t: float = FOLLOW_CHECKS[_follow_i]
		_follow_i += 1
		var now := _follow_sample()
		_follow_samples[int(t)] = now
		if _follow_has(now): _print_follow(t, int(t))
		else: _follow_wait = t

func _print_follow(t: float, used: int) -> void:
	var tag := "%d:%02d" % [int(t) / 60, int(t) % 60]
	if used < 0:
		print("[follow] t=%s no grunt in the lane within +-20 s n/a" % tag)
		return
	var smp: Array = _follow_samples[used]
	var hz: float = smp[0]
	var note := "" if used == int(t) else " (lane empty at %s: used %d:%02d, the nearest second with a grunt)" % [tag, used / 60, used % 60]
	if float(smp[2]) > 98.0:
		var red: float = smp[3]
		print("[follow] t=%s hero z=%.1f alive=%s, no blue grunt in the lane, lane front (lead red grunt) z=%.1f, gap %.1f m %s (<= 20 m)%s" % [tag, hz, smp[1], red, absf(hz - red), "PASS" if absf(hz - red) <= 20.0 else "FAIL", note])
	else:
		var front: float = smp[2]
		print("[follow] t=%s hero z=%.1f alive=%s, blue front z=%.1f, gap %.1f m %s (<= 20 m)%s" % [tag, hz, smp[1], front, absf(hz - front), "PASS" if absf(hz - front) <= 20.0 else "FAIL", note])

func _print_pace() -> void:
	var parts := []
	var first := -1.0
	var first_col := -1.0
	var col_gap := -1.0
	var bw := {}
	for e in obj_events:
		parts.append("%s %d:%02d" % [e[1], int(e[0]) / 60, int(e[0]) % 60])
		var nm := String(e[1])
		var ln := nm.get_slice(" ", nm.get_slice_count(" ") - 1)
		if e[2] == Data.RED and nm.contains("Bulwark"):
			bw[ln] = e[0]
			if first < 0.0: first = e[0]
		if e[2] == Data.RED and nm.contains("Colossus") and first_col < 0.0:
			first_col = e[0]
			col_gap = first_col - float(bw.get(ln, first_col))
	# round 6 MAIN 1a acceptance: first enemy Bulwark 3:45-7:00 (no floor), first Colossus >= 7:00 and >= 2:30 after its Bulwark
	var verdict := "n/a (demo shorter than 7:00)" if first < 0.0 and demo_t < 420.0 else ("PASS" if first >= 225.0 and first <= 420.0 else "FAIL")
	var cverdict := "none" if first_col < 0.0 else "%d:%02d, %d:%02d after its Bulwark (band >= 7:00, >= 2:30) %s" % [int(first_col) / 60, int(first_col) % 60, int(col_gap) / 60, int(col_gap) % 60, "PASS" if first_col >= 420.0 and col_gap >= 150.0 else "FAIL"]
	print("[pace] first enemy Bulwark %s (band 3:45-7:00) %s | first enemy Colossus %s | %s" % ["%d:%02d" % [int(first) / 60, int(first) % 60] if first >= 0.0 else "none", verdict, cverdict, "; ".join(parts) if not parts.is_empty() else "no objective fell"])

# --qa=objectives (round 4 MAIN 2, for the judges): the camera 14 m in front of our left Bulwark (0.5-2 s), our left
# Colossus (2-3.5 s) and our Keystone (3.5-5 s). Shoot it with --shots=1.8,3.3,4.8 --demo-end=5.2.
func _qa_objectives() -> void:
	var p := player
	var targets := [towers.get("%d:Bulwark:0" % Data.BLUE), towers.get("%d:Colossus:0" % Data.BLUE), keystones[Data.BLUE]]
	var i := clampi(int((demo_t - 0.5) / 1.5), 0, 2)
	var tw = targets[i]
	p.want_move = Vector3.ZERO; p.want_fire = false
	if not is_instance_valid(tw): return
	var tp: Vector3 = tw.global_position
	p.global_position = Vector3(tp.x - 2.0, 0, tp.z - 14.0)
	p.velocity = Vector3.ZERO
	var aim := tp + Vector3(0, tw._height() * 0.55, 0)
	var dir := aim - p.cam.global_position
	p.set_look(atan2(-dir.x, -dir.z), clampf(atan2(dir.y, maxf(0.1, Vector2(dir.x, dir.z).length())), -0.35, 0.35))

# round 8 MAIN 1 item 7: fixed views of the new map. --qa=map = orthographic top-down view of the whole map (lanes
# run left-right in the frame), --qa=base = 20 m in front of the red base looking at its Gatewardens, Wardstones and
# Keystone. HUD hidden in both.
var _qa_cam: Camera3D
func _qa_cam_view() -> void:
	if hud: hud.visible = false
	if _qa_cam and is_instance_valid(_qa_cam): return
	_qa_cam = Camera3D.new()
	_qa_cam.name = "QACam"
	add_child(_qa_cam)
	if qa_view == "map":
		_qa_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_qa_cam.keep_aspect = Camera3D.KEEP_WIDTH
		_qa_cam.size = Data.MAP_HALF_Z * 2.0 + 12.0
		_qa_cam.far = 400.0
		_qa_cam.global_position = Vector3(0, 150, 0)
		_qa_cam.look_at(Vector3(0, 0, 0), Vector3(1, 0, 0))   # screen up = +x: z runs left-right
		# the 150 m of fog washed the first render grey (blue domes hardly visible): no fog for the map view only
		for we in find_children("*", "WorldEnvironment", true, false):
			if we.environment:
				we.environment.fog_enabled = false
				we.environment.ambient_light_energy *= 3.0   # round 9 MAIN 2 item 7: map frame luma 36 -> >= 70
		for dl in find_children("*", "DirectionalLight3D", true, false):
			(dl as DirectionalLight3D).shadow_enabled = false   # shadows of the tall fronts hid one team's marks
		# round 9: the first render with ambient x3 measured luma 23 (the evening ambient is small): one straight-down
		# light without shadows for this view only
		var top := DirectionalLight3D.new()
		top.name = "QAMapTop"; top.light_energy = 1.6; top.shadow_enabled = false
		top.rotation_degrees = Vector3(-90, 0, 0)
		add_child(top)
	elif qa_view == "den":
		# round 9 MAIN 3: 9 m from a large den (Playhouse side, z 12), at eye height of a hero, after it opened at 5:00
		_qa_cam.fov = 70.0
		var dp: Vector3 = Data.DENS[2].pos
		_qa_cam.global_position = dp + Vector3(0, 2.6, -9.0)
		_qa_cam.look_at(dp + Vector3(0, 0.6, 0), Vector3.UP)
	elif qa_view.length() == 2 and qa_view.begins_with("d"):
		# round 9 MAIN 3: one frame per district (d1 Playhouse, d2 Lantern Row, d3 Hollow Lot, d4 Sunken Court): from the
		# strip's middle crossing toward the quadrant's dens, crates and idol
		var q := clampi(int(qa_view.substr(1)) - 1, 0, 3)
		var mx := -1.0 if q < 2 else 1.0
		var mz := 1.0 if q == 0 or q == 2 else -1.0
		_qa_cam.fov = 70.0
		_qa_cam.global_position = Vector3(15.0 * mx, 3.2, 3.0 * mz)
		_qa_cam.look_at(Vector3(15.0 * mx, 0.8, 22.0 * mz), Vector3.UP)
	else:
		_qa_cam.fov = 70.0
		_qa_cam.global_position = Vector3(0, 11.0, Data.RED_BASE_Z + 24.0)
		_qa_cam.look_at(Vector3(0, 3.0, Data.RED_BASE_Z - 2.0), Vector3.UP)
	_qa_cam.current = true

# round 7 MAIN 1b item 4: --demo-passive = QA 6's newcomer harness. The hero holds 6 m on its own side of the left
# lane's middle (z +6), aims at the nearest enemy (orbs first, as the demo) and fires when it is within gun range,
# casts its two damage abilities at a grunt / hero within 22 m at most every 4 s, buys its bot build order from 1:00
# (as the demo does; no scripted 6000-shard grant), spends ability points, uses a heal active below 45 % and reloads.
# It never follows a wave and never retreats.
var _pas_cast_t := 0.0
func _demo_passive_step(delta: float) -> void:
	var p := player
	if not p.alive:
		p.want_fire = false; p.want_move = Vector3.ZERO
		return
	var lx: float = Data.lane_x(0, 0.0)   # round 10: lanes bow; uses below go through Data.lane_*(0, z)
	var tgt = _nearest_enemy(true)
	var orb = _nearest_orb()
	var aim_pos := Vector3.ZERO
	var has_aim := false
	if orb:
		aim_pos = orb.global_position; has_aim = true
	elif tgt:
		aim_pos = tgt.global_position + Vector3(0, 1.0 if not tgt.is_in_group("tower") else 3.0, 0); has_aim = true
	if has_aim and p.global_position.distance_to(aim_pos) < p.gun_range:
		var dir := aim_pos - p.cam.global_position
		p.set_look(lerp_angle(p.yaw, atan2(-dir.x, -dir.z), 0.25), lerpf(p.pitch, clampf(atan2(dir.y, maxf(0.1, Vector2(dir.x, dir.z).length())), -0.35, 0.35), 0.25))
		p.want_fire = true
	else:
		p.want_fire = false
		p.set_look(lerp_angle(p.yaw, 0.0, 0.1), lerpf(p.pitch, -0.05, 0.1))
	if demo_t > 60.0:
		for id in Data.BOT_BUILDS.get(p.hero_id, []):
			if p.owns(id): continue
			var it: Dictionary = Data.item(id)
			if p.shards >= int(it.cost) and p.buy_item(it): hud.refresh_items()
			break
	if tgt and is_instance_valid(tgt) and not tgt.is_in_group("tower") and p.global_position.distance_to(tgt.global_position) < 22.0:
		_pas_cast_t -= delta
		if _pas_cast_t <= 0.0:
			for i in [1, 2]:
				if p.ab_cd[i] <= 0.0 and p.try_ability(i):
					_pas_cast_t = 4.0
					break
	if p.hp < p.max_hp * 0.45:
		var acts := p.actives()
		for i in acts.size():
			if acts[i].active.kind == "heal":
				p.use_active(i)
	if p.ap > 0:
		var best := -1
		for i in 4:
			if p.ab_level[i] < 3 and Data.AP_COST[p.ab_level[i]] <= p.ap and (best < 0 or p.ab_level[i] < p.ab_level[best]):
				best = i
		if best >= 0:
			p.upgrade_ability(best)
	if p.ammo == 0 and not p._reloading:
		p.start_reload()
	var mv := Data.lane_pos(0, 6.0) - p.global_position
	mv.y = 0
	p.want_move = mv.normalized() if mv.length() > 0.6 else Vector3.ZERO

func _demo_keystone_open():
	var ks = keystones.get(Data.RED)
	if ks == null or not is_instance_valid(ks) or not ks.alive or ks.locked(): return null
	for k in ["Bulwark", "Colossus"]:
		var tw = towers.get("%d:%s:0" % [Data.RED, k])
		if is_instance_valid(tw) and tw.alive: return null
	return ks

const DEMO_HOLD := 13.5
const DEMO_HOLD_MAX := 15.0
func _demo_follow_z(lx: float) -> float:
	var front := 99.0
	for c in group_cached("creep"):
		if is_instance_valid(c) and c.alive and c.team == Data.BLUE and absf(Data.lane_offset(0, c.global_position)) < 7.0 + (16.0 if c.global_position.z < -Data.GATE_Z + 3.0 else 0.0):
			front = minf(front, c.global_position.z)
	# round 8: the lane's next enemy objective (Bulwark -> Colossus -> Gatewardens -> Wardstones); hold outside its reach
	var hold := 20.0
	var fo = front_objective(Data.RED, 0)
	if fo and is_instance_valid(fo) and fo.kind != "Keystone":
		hold = fo.global_position.z + maxf(fo.atk_range, 6.0) + 2.0
	else:
		hold = Data.RED_BASE_Z + 22.0   # the Keystone's beam reaches 22 m
	if front < 98.0:
		return minf(front + 7.0, 36.0)   # round 8 MAIN 3 item 1: 7 m behind the front grunt (was 11)
	return hold

func _nearest_enemy(towers_too := true):
	var best = null; var bd := 50.0
	for g in (["creep", "hero", "tower"] if towers_too else ["creep", "hero"]):
		for u in group_cached(g):
			if not is_instance_valid(u) or u.get("team") != Data.RED or u.get("alive") == false: continue
			if g == "tower" and u._protected_from_hero(): continue
			if g == "tower" and not bulwark_pace_ok(u, Data.BLUE): continue   # round 10 MAIN 2 item 5 lever (a), autopilot too
			var d := player.global_position.distance_to(u.global_position)
			if d < bd: bd = d; best = u
	return best

func _nearest_orb():
	var best = null; var bd := 30.0
	for o in group_cached("orb"):
		if not is_instance_valid(o): continue
		var d := player.global_position.distance_to(o.global_position)
		if d < bd: bd = d; best = o
	return best

# ---------------- self-test (headless, prints PASS/FAIL) ----------------
# round 8 MAIN 4 item 2: + the reference title and its other map words
const BANNED_WORDS := "(?i)\\b(patron|walkers?|guardians?|souls?|vitality|spirit|troopers?|urn|shrines?|deadlock|base guardians?|mid ?boss|rejuvenator|rift|ziplines?|haunts?|boons?)\\b"

# every file name under res:// (the build's own files) for the banned-words scan
func _res_file_names(dir := "res://", out: Array = []) -> Array:
	var d := DirAccess.open(dir)
	if d == null: return out
	for f in d.get_files(): out.append(f)
	for sub in d.get_directories():
		if not sub.begins_with("."): _res_file_names(dir.path_join(sub), out)
	return out

func _banned_words_on_screen() -> Array:
	var re := RegEx.new()
	re.compile(BANNED_WORDS)
	if re.search("the enemy Guardian") == null:
		return ["regex broken"]
	var texts: Array = toast_log.duplicate()
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children(true))
		if n is Label or n is Button or n is RichTextLabel or n is LineEdit:
			texts.append(n.text)
	texts.append(var_to_str(Data.HEROES))
	texts.append(var_to_str(Data.ITEMS))
	texts.append(var_to_str(Data.CATS))
	texts.append_array(_res_file_names())
	var hits: Array = []
	for t in texts:
		var m := re.search(str(t))
		if m and not hits.has(m.get_string()):
			hits.append(m.get_string())
	return hits
func _check(name: String, ok: bool, results: Array) -> void:
	results.append(ok)
	print("[selftest] %s %s" % ["PASS" if ok else "FAIL", name])

# ---- real input for the selftest (QA 2: the old tests called hud.open_shop() directly and missed the soft-lock) ----
func _sim_key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code; e.physical_keycode = code; e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await get_tree().process_frame

func _sim_click(c: Control, frac := Vector2(0.5, 0.5)) -> void:
	# A real mouse event through the viewport's GUI input path (hit test, focus, Button press/release).
	# push_input with in_local_coords: the headless display server has a 0x0 window, so the window->canvas
	# stretch transform is degenerate there; canvas coordinates avoid it. Same dispatch as a player's click.
	var pos: Vector2 = c.get_global_transform_with_canvas() * (c.size * frac)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down
		e.position = pos; e.global_position = pos
		if down: e.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(e, true)
		await get_tree().process_frame

func _find_button(root: Node, prefix: String, enabled_only := false) -> Button:
	if root == null: return null
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_front()
		stack.append_array(n.get_children())
		if n is Button and n.text.begins_with(prefix) and n.is_visible_in_tree() and (not enabled_only or not n.disabled):
			return n
	return null

func _find_slider(root: Node) -> HSlider:
	if root == null: return null
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_front()
		stack.append_array(n.get_children())
		if n is HSlider: return n
	return null

func _selftest_ui(R: Array) -> void:
	var p := player
	var cap := Input.MOUSE_MODE_CAPTURED
	# round 11 MAIN 0: counted in process frames from the key event, not wall-clock ms (the ms limit failed under load)
	var f0 := Engine.get_process_frames()
	await _sim_key(KEY_B)
	var nf := 0
	while not (state == S.SHOP and get_tree().paused) and nf < 8:
		await get_tree().process_frame; nf += 1
	var open_f := Engine.get_process_frames() - f0
	var opened := state == S.SHOP and get_tree().paused
	var f1 := Engine.get_process_frames()
	await _sim_key(KEY_B)
	nf = 0
	while not (state == S.PLAY and not get_tree().paused) and nf < 8:
		await get_tree().process_frame; nf += 1
	var close_f := Engine.get_process_frames() - f1
	_check("real input: B opens the shop (%d frames), B closes it (%d frames) (<= 6 each)" % [open_f, close_f], opened and open_f <= 6 and close_f <= 6 and state == S.PLAY and not get_tree().paused and mouse_wanted == cap, R)
	await _sim_key(KEY_B)
	await _sim_key(KEY_ESCAPE)
	_check("real input: B, Esc -> back in play", state == S.PLAY and not get_tree().paused and mouse_wanted == cap, R)
	await _sim_key(KEY_B)
	await get_tree().process_frame
	var cb := _find_button(hud.shop_layer, "Close")
	var has_cb := cb != null
	if has_cb: await _sim_click(cb)
	_check("real input: B, click Close -> back in play", has_cb and state == S.PLAY and not get_tree().paused and mouse_wanted == cap, R)
	p.shards = 2000
	var n0: int = p.items_owned.size()
	await _sim_key(KEY_B)
	await get_tree().process_frame
	var bb := _find_button(hud.shop_layer, "◆ 800", true)
	var has_bb := bb != null
	if has_bb: await _sim_click(bb)
	await get_tree().process_frame
	_check("real input: shop buy click with 2000 shards (shards %d, items %d -> %d)" % [p.shards, n0, p.items_owned.size()], has_bb and p.shards == 1200 and p.items_owned.size() == n0 + 1 and state == S.SHOP, R)
	_check("music keeps playing with the shop open (tree paused: %s, music %s, ui voices ALWAYS)" % [get_tree().paused, Audio.music.playing], get_tree().paused and Audio.music.playing and not Audio.music.stream_paused, R)
	var shop_fit := HudCheck.shop_fits(hud)
	_check("shop fits the 1920x1080 canvas%s" % ("" if shop_fit == "" else ": " + shop_fit), shop_fit == "", R)
	await _sim_key(KEY_B)
	await _sim_key(KEY_ESCAPE)
	var paused_ok := state == S.PAUSE and get_tree().paused
	var pfont := pause_min_font()
	_check("pause menu text >= %d px on the canvas (smallest %d px)" % [PAUSE_FONT, pfont], pfont >= PAUSE_FONT and pfont < 999, R)
	# round 9 MAIN 2 item 1 (REGRESSION r8: box off screen): the box lies inside the viewport and is centred
	var win0: Vector2i = get_tree().root.size
	var pbad: Array = []
	var pinfo: Array = []
	for wsz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_tree().root.size = wsz
		await get_tree().process_frame
		await get_tree().process_frame
		var vr := get_viewport().get_visible_rect()
		var pbr := pause_box_rect()
		var pc := pbr.get_center() - vr.get_center()
		pinfo.append("%dx%d: box %.0fx%.0f at %.0f,%.0f, centre off %.0f,%.0f" % [wsz.x, wsz.y, pbr.size.x, pbr.size.y, pbr.position.x, pbr.position.y, pc.x, pc.y])
		if not (pbr.size.x > 100.0 and vr.encloses(pbr) and absf(pc.x) <= 20.0 and absf(pc.y) <= 20.0): pbad.append(str(wsz))
	get_tree().root.size = win0
	await get_tree().process_frame
	_check("pause box inside the viewport at 1280x720 and 1920x1080 (%s)" % "; ".join(pinfo), pbad.is_empty(), R)
	await _sim_key(KEY_ESCAPE)
	_check("real input: Esc pauses, Esc resumes", paused_ok and state == S.PLAY and not get_tree().paused and mouse_wanted == cap, R)
	await _sim_key(KEY_ESCAPE)
	await get_tree().process_frame
	var sl: HSlider = (_panel.find_child("vol_Music", true, false) as HSlider) if _panel else null
	var bus := AudioServer.get_bus_index("Music")
	var v0 := AudioServer.get_bus_volume_db(bus)
	if sl: await _sim_click(sl, Vector2(0.85, 0.5))
	var v1 := AudioServer.get_bus_volume_db(bus)
	_check("real input: pause slider click changes the Music bus (%.1f -> %.1f dB)" % [v0, v1], sl != null and absf(v1 - v0) > 1.0, R)
	if sl: Audio.set_bus_volume("Music", db_to_linear(v0))
	var rb := _find_button(_panel, "Resume")
	var has_rb := rb != null
	if has_rb: await _sim_click(rb)
	_check("real input: Esc, click Resume -> back in play", has_rb and state == S.PLAY and not get_tree().paused and mouse_wanted == cap, R)
	p.shards = 0

# MAIN 1 (round 3): the gun points where the camera looks, and the dash pose keeps the wrists near the body
func _gun_cam_angle(p) -> float:
	var m = p.model
	if m.gun == null: return 180.0
	return rad_to_deg((-m.gun.global_basis.z).angle_to(-p.cam.global_basis.z))

func _selftest_pose(R: Array) -> void:
	var p := player
	p.bot_mode = true
	p.want_move = Vector3.ZERO; p.want_fire = false
	var ang := {}
	for pitch_deg in [0.0, 20.0, -20.0]:
		p.set_look(p.yaw, deg_to_rad(pitch_deg))
		for i in 30: await get_tree().physics_frame
		ang["stand %+d" % int(pitch_deg)] = _gun_cam_angle(p)
	p.set_look(p.yaw, 0.0)
	p.want_move = -p.global_basis.z
	for i in 30: await get_tree().physics_frame
	ang["jog"] = _gun_cam_angle(p)
	var worst := 0.0
	var txt := []
	for k in ang:
		worst = maxf(worst, ang[k]); txt.append("%s %.1f" % [k, ang[k]])
	_check("gun follows aim: muzzle vs camera forward %s deg (<= 12)" % ", ".join(txt), worst <= 12.0, R)
	p.want_move = -p.global_basis.z
	p.stamina = maxf(p.stamina, 1.0)
	p.model.measure = true
	p.want_dash = true
	for i in 6: await get_tree().physics_frame
	await get_tree().process_frame
	var wd: float = p.model.wrist_axis     # the rendered pose (after the aim modifier), not the clip's
	p.model.measure = false
	_check("dash pose: wrists %.2f m from the torso axis at dash frame 6 (<= 0.45)" % wd, wd <= 0.45, R)
	p.want_move = Vector3.ZERO
	for i in 20: await get_tree().physics_frame
	# reload on the upper body (spec MAIN 2f): the right hand leaves the aim pose mid-reload, the gun is not aimed then
	p.model.measure = true
	for i in 3: await get_tree().physics_frame
	var h0: Vector3 = p.model.hand_r_local
	p.ammo = 1
	p.start_reload()
	var half := int(p.gun_reload * 0.5 * Engine.physics_ticks_per_second)
	for i in half: await get_tree().physics_frame
	var moved: float = (p.model.hand_r_local - h0).length()
	var prog: float = p.reload_progress()
	for i in half + 10: await get_tree().physics_frame
	p.model.measure = false
	_check("reload clip on the upper body: right hand moved %.2f m at %.0f%% of the reload, ammo refilled %s" % [moved, prog * 100.0, p.ammo == p.gun_mag], moved > 0.08 and p.ammo == p.gun_mag, R)
	p.bot_mode = false

func _selftest_orbs(R: Array) -> void:
	var p := player
	p.set_look(p.yaw, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var fwd := -p.cam.global_basis.z
	var orb = preload("res://scripts/shard_orb.gd").new()
	add_child(orb)
	orb.global_position = p.cam.global_position + fwd * 10.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	var sec0 := secured
	var sh0 := p.shards
	p.ammo = p.gun_mag; p._fire_cd = 0.0; p._reloading = false
	var spread := p.gun_spread
	p.gun_spread = 0.0
	p._try_fire()
	await get_tree().physics_frame
	_check("a real shot secures a shard orb 10 m ahead (secured +%d, shards +%d)" % [secured - sec0, p.shards - sh0], secured == sec0 + 1 and p.shards - sh0 == Data.SHARD_LASTHIT, R)
	if is_instance_valid(orb): orb.queue_free()
	# a shot through a fire patch still hits the grunt behind it (orbs got collide_with_areas; nothing else may block)
	# (round 5: towers hit at once now, so they hold fire during this test; else a Bulwark kills the test grunt first)
	var hold_towers: Array = towers.values() + [keystones[Data.BLUE], keystones[Data.RED]]
	for tw in hold_towers: tw._atk_t = 999.0
	var g := Creep.new()
	g.setup(Data.RED, false, Vector3(0, 0, 1), p.global_position.x)
	add_child(g)
	g.global_position = p.global_position + Vector3(fwd.x, 0, fwd.z).normalized() * 12.0
	g.set_physics_process(false)
	var fp = preload("res://scripts/fire_patch.gd").new()
	add_child(fp)
	fp.setup(p.global_position + Vector3(fwd.x, 0, fwd.z).normalized() * 6.0, 3.0, 0.0, 2.0, Data.BLUE)
	await get_tree().physics_frame
	await get_tree().physics_frame
	p.set_look(atan2(-(g.global_position - p.cam.global_position).x, -(g.global_position - p.cam.global_position).z), -0.06)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hp0: float = g.hp
	p.ammo = p.gun_mag; p._fire_cd = 0.0; p._reloading = false
	p._try_fire()
	await get_tree().physics_frame
	_check("a shot through a fire patch still hits the grunt (hp %.0f -> %.0f)" % [hp0, g.hp], g.hp < hp0, R)
	# MAIN 2c: the shot that kills the grunt shows the kill marker (hud.hitmark(crit, kill): 0.25 s, 1.5x)
	if is_instance_valid(g) and g.alive:
		g.hp = 1.0
		p._fire_cd = 0.0
		p._try_fire()
		await get_tree().physics_frame
		_check("kill hit marker: the killing shot sets the kill tick (grunt dead %s, marker %.2f s left)" % [str(not is_instance_valid(g) or not g.alive), hud._hitmark_t], hud.get("_hit_kill") == true and hud._hitmark_t > 0.15, R)
	p.gun_spread = spread
	if is_instance_valid(g): g.queue_free()
	if is_instance_valid(fp): fp.queue_free()
	for tw in hold_towers: if is_instance_valid(tw): tw._atk_t = 0.0

func _selftest_result(R: Array) -> void:
	await get_tree().process_frame
	var min_px := 999
	var nlab := 0
	for n in _result_layer.find_children("*", "Label", true, false):
		var fs: int = (n as Label).get_theme_font_size("font_size")
		if n.has_theme_font_size_override("font_size"): fs = (n as Label).get_theme_font_size("font_size")
		min_px = mini(min_px, fs); nlab += 1
	_check("result screen text >= 20 px (smallest of %d labels: %d px on the 1080 canvas)" % [nlab, min_px], nlab >= 10 and min_px >= 20, R)
	var pa := _find_button(_result_layer, "Play again")
	var qb := _find_button(_result_layer, "Quit")
	var has_both := pa != null and qb != null
	if qb: await _sim_click(qb)
	var quit_ok := quit_requested
	if pa: await _sim_click(pa)
	_check("result screen: Quit and Play again buttons work (quit %s, restart %s, paused %s)" % [quit_ok, restart_requested, get_tree().paused], has_both and quit_ok and restart_requested and state == S.MENU and not get_tree().paused, R)

func _run_ruler() -> void:
	# feel ruler (tools/feel_ruler.gd): movement + camera numbers with PASS/FAIL and their source
	_start_match()
	await get_tree().create_timer(0.3).timeout
	var r: Node = load("res://tools/feel_ruler.gd").new()
	add_child(r)
	var code: int = await r.run(self)
	# round 5 (MAIN, QA 4 feel note 2): tower beam to damage, after the feel ruler so its seeded numbers do not move
	var bdt: float = await _beam_probe()
	print("[ruler] %s tower beam to damage %.2f s  [0.00, 0.10]  (QA 4: 0.40-0.66 s with the old 30 m/s bolt)" % ["PASS" if bdt >= 0.0 and bdt <= 0.10 else "FAIL", bdt])
	get_tree().quit(code)

# a blue grunt (made unkillable) 8 m in front of the red left Colossus: physics frames from the beam to the damage
func _beam_probe() -> float:
	var tw: Tower = towers["%d:Colossus:0" % Data.RED]
	var g := Creep.new()
	g.setup(Data.BLUE, false, Vector3(0, 0, -1), tw.global_position.x)
	add_child(g)
	g.global_position = tw.global_position + Vector3(0, 0, 8)
	g.max_hp = 99999.0; g.hp = 99999.0
	# round 11 MAIN 0: the probe failed at -0.08 s since the bowed lanes (round 10): the grunt 8 m in front of the Colossus
	# also stands inside other red attackers' range, which hit it before the Colossus beam. Name them, then freeze every
	# other unit / projectile / patch for the probe's frames so it measures the Colossus alone (a test issue, not a game one).
	var others := []
	for u in get_tree().get_nodes_in_group("unit"):
		if u == tw or u == g or not is_instance_valid(u) or not (u is Node3D): continue
		if u.get("team") == Data.RED and u.get("alive") != false:
			var rng_u: float = float(u.get("atk_range")) if u.get("atk_range") != null else 12.0
			var d: float = (u as Node3D).global_position.distance_to(g.global_position)
			if d <= rng_u + 1.0: others.append("%s %s %.1f m (range %.0f)" % [u.get_class() if u.get("kind") == null else str(u.get("kind")), u.name, d, rng_u])
	print("[selftest] info beam probe: other red attackers in range of the probe grunt: %s" % (", ".join(others) if not others.is_empty() else "none"))
	var frozen := []
	for grp in ["unit", "projectile", "fire_patch", "orb"]:
		for u in get_tree().get_nodes_in_group(grp):
			if u == tw or u == g or not is_instance_valid(u): continue
			if u.process_mode != Node.PROCESS_MODE_DISABLED:
				frozen.append(u); u.process_mode = Node.PROCESS_MODE_DISABLED
	tw.beam_frame = -1
	tw._atk_t = 0.0
	var hp0: float = g.hp
	var f_beam := -1; var f_dmg := -1
	for f in 120:
		await get_tree().physics_frame
		if f_beam < 0 and tw.beam_frame >= 0: f_beam = tw.beam_frame
		if f_dmg < 0 and g.hp < hp0: f_dmg = Engine.get_physics_frames() - 1   # physics_frame fires before this frame's step
		if f_beam >= 0 and f_dmg >= 0: break
	for u in frozen:
		if is_instance_valid(u): u.process_mode = Node.PROCESS_MODE_INHERIT
	g.queue_free()
	if f_beam < 0 or f_dmg < 0: return -1.0
	return float(f_dmg - f_beam) / float(Engine.physics_ticks_per_second)

# melee grunt max hp of a wave spawned now for (team, lane); the wave is removed again (selftest only)
func _wave_hp(team: int, lane: int) -> float:
	var before := get_tree().get_nodes_in_group("creep")
	_spawn_wave(team, lane)
	var mx := 0.0
	for c in get_tree().get_nodes_in_group("creep"):
		if c in before: continue
		if not c.ranged: mx = maxf(mx, c.max_hp)
		c.remove_from_group("creep"); c.remove_from_group("unit"); c.queue_free()
	return mx

# round 6 MAIN 1b acceptance: seconds until a 640 hp player with no items, standing still in the open 15 m from one
# enemy bot (everything else frozen), has taken 640 damage. The real player is used with its items' stats zeroed.
func _newcomer_duel(at_time: float) -> float:
	var p := player
	var bot: BotHero = null
	for b in bots:
		if b.team == Data.RED and b.lane == 0: bot = b
	if bot == null: return -1.0
	var frozen := []
	for u in get_tree().get_nodes_in_group("unit"):
		if u != p and u != bot and u.process_mode != Node.PROCESS_MODE_DISABLED:
			frozen.append(u); u.process_mode = Node.PROCESS_MODE_DISABLED
	var keep := [p.max_hp, p.hp, p.dmg_reduction, p.shield, p.global_position, bot.global_position, bot.hp, match_time, bot._retreating]
	var mt_keep := match_time
	p.max_hp = 99999.0; p.hp = 99999.0; p.dmg_reduction = 0.0; p.shield = 0.0
	p.global_position = Vector3(-6, 0, 0); p.velocity = Vector3.ZERO
	bot.global_position = Vector3(9, 0, 0); bot.velocity = Vector3.ZERO; bot.hp = bot.max_hp; bot._retreating = false
	var t := 0.0
	var dead_at := -1.0
	while t < 20.0:
		match_time = at_time + t
		p.want_move = Vector3.ZERO; p.want_fire = false
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if 99999.0 - p.hp >= 640.0:
			dead_at = t; break
	for pr in get_tree().get_nodes_in_group("projectile"): pr.queue_free()
	p.max_hp = keep[0]; p.hp = keep[1]; p.dmg_reduction = keep[2]; p.shield = keep[3]; p.global_position = keep[4]
	bot.global_position = keep[5]; bot.hp = keep[6]; bot._retreating = keep[8]
	match_time = mt_keep
	for u in frozen:
		if is_instance_valid(u): u.process_mode = Node.PROCESS_MODE_INHERIT
	print("[selftest] info newcomer duel at %d:%02d: %s" % [int(at_time) / 60, int(at_time) % 60, ("%.1f s to take 640 damage" % dead_at) if dead_at >= 0.0 else "alive after 20 s"])
	return dead_at if dead_at >= 0.0 else 20.0

func _death_screen_check() -> Array:
	var p := player
	var keep_pos: Vector3 = p.global_position
	p.take_damage(p.hp + 1000.0, Data.RED, false, p.global_position)
	await get_tree().physics_frame
	var dead_ok := not p.alive
	death_screen.step(1.0)
	var sat_dead: float = death_screen.world_saturation()
	var px: int = death_screen.count.get_theme_font_size("font_size")
	var plate_ok: bool = death_screen.plate.visible
	var who := last_hit_name
	await _sim_key(KEY_B)
	var shop_ok := state == S.SHOP
	if state == S.SHOP: await _sim_key(KEY_B)
	if state == S.SHOP: close_panel()
	p.respawn_timer = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	death_screen.step(1.0)
	var sat_back: float = death_screen.world_saturation()
	var alive_ok: bool = p.alive
	p.global_position = keep_pos
	return [dead_ok, sat_dead, px, plate_ok, shop_ok, alive_ok, who, sat_back]

# round 7 MAIN 1a selftests: spawn zone, spawn ward, respawn protection
func _selftest_spawn(R: Array) -> void:
	var p := player
	var b: BotHero = null
	for x in bots:
		if x.team == Data.RED and x.lane == 0: b = x
	var p_pos0 := p.global_position
	var b_pos0 := b.global_position
	var sp := spawn_point(Data.BLUE, 0)
	b.process_mode = Node.PROCESS_MODE_DISABLED   # frozen: only the calls below act on it
	p.global_position = sp
	b.global_position = sp + Vector3(0, 0, -12.0)
	var t_in = b._find_target()
	b._scan()
	var scan_in = b._hero_tgt
	p.global_position = sp + Vector3(0, 0, -10.0)
	var t_out = b._find_target()
	_check("bot ignores a hero inside its own spawn zone (in: target %s, scan %s; 2 m outside the zone: %s)" % [t_in.name if t_in else "-", scan_in.name if scan_in else "-", t_out.name if t_out else "-"], t_in != p and scan_in != p and t_out == p, R)
	var rc := Creep.new(); rc.setup(Data.RED, false, Vector3(0, 0, 1), Data.lane_x(0, 0.0)); add_child(rc)
	rc.global_position = sp + Vector3(0, 0, -3.0)
	p.global_position = sp
	var rc_t = rc._find_target()
	_check("grunt ignores a hero inside its own spawn zone (target %s)" % (rc_t.name if rc_t else "-"), rc_t != p, R)
	rc.queue_free()
	var clamp_d := Vector2(spawn_zone_clamp(Data.BLUE, sp + Vector3(1, 0, -2)).x - sp.x, spawn_zone_clamp(Data.BLUE, sp + Vector3(1, 0, -2)).z - sp.z).length()
	_check("bot destinations are pushed out of an enemy spawn zone (%.1f m from the spawn point, zone %.0f m)" % [clamp_d, SPAWN_ZONE_R], clamp_d >= SPAWN_ZONE_R, R)
	# ward: 4 ticks = 1 s
	b.global_position = sp + Vector3(1, 0, 0)
	b.hp = b.max_hp; b.shield = 0.0; b.spawn_safe_t = 0.0
	var bh0 := b.hp
	p.global_position = spawn_point(Data.RED, 0) + Vector3(-1, 0, 0)
	p.hp = p.max_hp; p.shield = 0.0; p.spawn_safe_t = 0.0
	var ph0 := p.hp
	var toasts0 := toast_log.size()
	for k in 4: _spawn_ward_tick(SPAWN_WARD_TICK)
	var bdrop := bh0 - b.hp
	var pdrop := ph0 - p.hp
	var told := toast_log.slice(toasts0).any(func(x): return String(x).contains("spawn ward"))
	_check("enemy hero in the spawn zone takes 150 hp/s (bot %.1f, player %.1f in 1 s, toast %s)" % [bdrop, pdrop, told], absf(bdrop - SPAWN_WARD_DPS * (1.0 - minf(b.dmg_red, 0.6))) < 0.6 and absf(pdrop - SPAWN_WARD_DPS * (1.0 - p.dmg_reduction)) < 0.6 and told, R)
	# respawn protection
	p.global_position = sp + Vector3(0, 0, -20.0)
	p.hp = p.max_hp
	p.spawn_safe_t = SPAWN_SAFE
	var h1 := p.hp
	p.take_damage(100.0, Data.RED, false, p.global_position)
	var blocked := p.hp == h1
	p._fire_cd = 0.0; p._reloading = false; p.ammo = maxi(p.ammo, 1)
	p._try_fire()
	var ended := p.spawn_safe_t == 0.0
	p.take_damage(100.0, Data.RED, false, p.global_position)
	var hurt := p.hp < h1
	b.respawn()
	var bsafe := b.spawn_safe_t
	var bh1 := b.hp
	b.take_damage(100.0, Data.BLUE, false, b.global_position)
	var bblock := b.hp == bh1
	_check("3 s respawn protection ends on the first shot (player blocked %s, ended %s, hurt after %s; bot %.1f s blocked %s)" % [blocked, ended, hurt, bsafe, bblock], blocked and ended and hurt and is_equal_approx(bsafe, SPAWN_SAFE) and bblock, R)
	b.spawn_safe_t = 0.0
	p.hp = p.max_hp
	p.global_position = p_pos0
	b.global_position = b_pos0
	b.process_mode = Node.PROCESS_MODE_INHERIT
	await get_tree().physics_frame

# round 7 MAIN 1b selftests (enemy Keystone just unlocked): gate grace, siege waves, late beam on grunts
func _selftest_siege(R: Array, pr: Tower) -> void:
	var mt0 := match_time
	var ua: float = float(ks_unlocked_at.get(Data.RED, -1.0))
	var m0 := lane_mult(Data.BLUE, 0)
	match_time = ua + 30.5   # float: (ua + 30) - ua can floor to 0 steps
	var m1 := lane_mult(Data.BLUE, 0)
	match_time = ua + 300.0
	var m2 := lane_mult(Data.BLUE, 0)
	var m3 := lane_mult(Data.BLUE, 1)
	_check("siege waves +5 %% per 30 s, cap x1.75 (unlocked at %.1f: x%.2f, +30 s x%.2f, +5:00 x%.2f, unbroken lane x%.2f)" % [ua, m0, m1, m2, m3], ua >= 0.0 and is_equal_approx(m0, SNOWBALL) and is_equal_approx(m1, SNOWBALL * (1.0 + SIEGE_STEP)) and is_equal_approx(m2, SIEGE_CAP) and is_equal_approx(m3, 1.0), R)
	var tg := Creep.new(); tg.setup(Data.BLUE, false, Vector3(0, 0, -1), 0.0); add_child(tg)
	match_time = ua + 10.0
	var b_early := pr.beam_damage_to(tg)
	match_time = ua + 181.0
	var b_late := pr.beam_damage_to(tg)
	_check("Keystone beam on grunts x%.2f -> x%.2f after 3:00 unlocked (%.1f -> %.1f)" % [pr.KEYSTONE_GRUNT_BEAM, pr.KEYSTONE_GRUNT_BEAM_LATE, b_early, b_late], is_equal_approx(b_early, pr.atk_dmg * pr.KEYSTONE_GRUNT_BEAM) and is_equal_approx(b_late, pr.atk_dmg * pr.KEYSTONE_GRUNT_BEAM_LATE), R)
	match_time = mt0
	tg.max_hp = 1000000.0; tg.hp = tg.max_hp   # the beam must not kill it inside the two frames
	tg.global_position = pr.global_position + Vector3(0, 0, 12.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var open_with := not pr._protected_from_hero()
	if is_instance_valid(tg): tg.alive = false
	await get_tree().physics_frame
	var open_after := not pr._protected_from_hero()
	var t_gone := match_time
	match_time = t_gone + pr.GATE_GRACE - 0.2
	var open_59 := not pr._protected_from_hero()
	match_time = t_gone + pr.GATE_GRACE + 0.2
	var shut_61 := pr._protected_from_hero()
	_check("Keystone gate stays open 6 s after the last grunt (with grunt %s, right after %s, 5.8 s %s, shut at 6.2 s %s)" % [open_with, open_after, open_59, shut_61], open_with and open_after and open_59 and shut_61, R)
	match_time = mt0
	pr._gate_open_until = -1.0
	if is_instance_valid(tg): tg.queue_free()
	await get_tree().physics_frame
	# round 7 MAIN 1b item 5: the cracking fallback is off by default; switched on, an unlocked Keystone loses 1 % / 2 s
	var hp0 := pr.hp
	var on0: bool = pr.CRACK_ON
	pr.CRACK_ON = true
	match_time = ua + 301.0
	pr._crack_t = 0.0
	pr._crack_tick(2.0)
	var lost := hp0 - pr.hp
	_check("Keystone cracking fallback off by default (%s); on: unlocked > 5:00 loses 1 %% of max hp per 2 s (%.0f of %.0f)" % [not on0, lost, pr.max_hp], (not on0) and is_equal_approx(lost, pr.max_hp * 0.01), R)
	pr.hp = hp0; pr.dmg_crack = 0.0; pr._crack_told = false; pr._half_told = false; pr.CRACK_ON = on0
	if pr._bar: pr._bar.set_ratio(pr.hp / pr.max_hp)
	match_time = mt0
	await _selftest_rejoin(R)

# round 8 MAIN 2 item 5: Keystone phases. The shell breaks at 40 % hp (phase 2, 4 s invulnerable, defenders' dead
# heroes respawn once); in phase 2 damage from outside the 10 m ring is 0, one defender in the ring halves it, two block it.
func _selftest_phase2(R: Array, pr: Tower) -> void:
	var mt0 := match_time
	var frozen: Array = []
	for h in all_heroes():
		frozen.append([h, h.process_mode, h.global_position])
		h.process_mode = Node.PROCESS_MODE_DISABLED
		h.global_position = Vector3(40, 0, 0)            # everyone far from the Keystone
	var dead_bot = null
	for b in bots:
		if b.team == Data.RED: dead_bot = b; break
	dead_bot.alive = false; dead_bot._respawn_t = 30.0
	var src_in := pr.global_position + Vector3(4, 0, 4)
	var src_out := pr.global_position + Vector3(0, 0, 14)
	# round 9 MAIN 2 item 5 (QA 8 bug 3): the QA case: 52 % -> 49 % (the old 50 % alarm), the shell breaks 1.5 s later
	var nt0 := toast_times.size()
	pr._half_told = false
	pr.hp = pr.max_hp * 0.52
	pr.grunt_damage(pr.max_hp * 0.03 / pr.grunt_mult(), Data.BLUE, pr.global_position, src_out)
	match_time += 1.5
	pr.hp = pr.max_hp * 0.45
	pr.grunt_damage(pr.max_hp * 0.10 / pr.grunt_mult(), Data.BLUE, pr.global_position, src_out)
	var t_p2: float = pr.phase2_at
	var near_p2: Array = []
	for tt in toast_times.slice(nt0):
		if absf(float(tt[0]) - t_p2) <= 3.0 and not String(tt[1]).contains("shell broke"):
			near_p2.append(tt[1])
	# the alarm still fires: below 20 % of the phase-2 health (8 % of max)
	var mt_a := match_time
	match_time = t_p2 + Tower.CRACK_INVULN + 10.0
	var hp_a := pr.hp
	var na := toast_times.size()
	pr.hp = pr.max_hp * (Tower.ALARM_AT + 0.01)
	pr.grunt_damage(pr.max_hp * 0.02 / pr.grunt_mult(), Data.BLUE, pr.global_position, src_in)
	var alarm_ok := false
	for tt in toast_times.slice(na):
		if String(tt[1]).contains("nearly down"): alarm_ok = true
	pr.hp = hp_a; match_time = mt_a
	_check("no second toast within 3.0 s of the phase-2 toast (%d: %s); the Keystone alarm moved to 20 %% of the phase-2 health (fires: %s)" % [near_p2.size(), ", ".join(near_p2), alarm_ok], near_p2.is_empty() and alarm_ok, R)
	var flipped: bool = pr.phase == 2 and is_equal_approx(pr.hp, pr.max_hp * Tower.PHASE2_AT)
	var respawned: bool = dead_bot.alive
	var hpb := pr.hp
	pr.grunt_damage(200.0, Data.BLUE, pr.global_position, src_in)
	var invuln: bool = pr.hp == hpb
	match_time = pr.phase2_at + Tower.CRACK_INVULN + 0.5
	pr.grunt_damage(200.0, Data.BLUE, pr.global_position, src_out)
	var out0: float = hpb - pr.hp
	pr.grunt_damage(200.0, Data.BLUE, pr.global_position, src_in)
	var in_full: float = hpb - pr.hp
	hpb = pr.hp
	var reds: Array = bots.filter(func(b): return b.team == Data.RED)
	reds[0].global_position = pr.global_position + Vector3(-3, 0, 2)
	pr.grunt_damage(200.0, Data.BLUE, pr.global_position, src_in)
	var one_def: float = hpb - pr.hp
	hpb = pr.hp
	reds[1].global_position = pr.global_position + Vector3(3, 0, 2)
	reds[1].alive = true
	pr.grunt_damage(200.0, Data.BLUE, pr.global_position, src_in)
	var two_def: float = hpb - pr.hp
	# hero hit: counts only with an attacking hero inside the ring
	reds[0].global_position = Vector3(40, 0, 0); reds[1].global_position = Vector3(40, 0, 0)
	hpb = pr.hp
	pr._gate_open_until = match_time + 100.0
	pr.take_damage(100.0, Data.BLUE, false, pr.global_position + Vector3(0, 4, 0))
	var hero_out: float = hpb - pr.hp
	player.global_position = pr.global_position + Vector3(0, 0, 6)
	pr.take_damage(100.0, Data.BLUE, false, pr.global_position + Vector3(0, 4, 0))
	var hero_in: float = hpb - pr.hp
	# round 9 MAIN 2 item 2 (QA 8 S2 ring leak): the shooter's own position decides, not an ally's
	var blues: Array = bots.filter(func(b): return b.team == Data.BLUE)
	var hfull: float = 100.0 * pr.hero_mult()
	blues[0].global_position = pr.global_position + Vector3(2, 0, 3)           # ally bot inside the ring
	player.global_position = pr.global_position + Vector3(0, 0, 18)            # shooter at 18 m
	var h0 := pr.hp
	pr.hero_damage(100.0, Data.BLUE, player.global_position, false, pr.global_position + Vector3(0, 4, 0))
	var leak_src: float = h0 - pr.hp
	h0 = pr.hp
	pr.take_damage(100.0, Data.BLUE, false, pr.global_position + Vector3(0, 4, 0))   # caller without a shooter position
	var leak_nosrc: float = h0 - pr.hp
	blues[0].global_position = Vector3(40, 0, 0)
	player.global_position = pr.global_position + Vector3(0, 0, 6)
	h0 = pr.hp
	pr.hero_damage(100.0, Data.BLUE, player.global_position, false, pr.global_position + Vector3(0, 4, 0))
	var s_full: float = h0 - pr.hp
	reds[0].global_position = pr.global_position + Vector3(-3, 0, 2)
	h0 = pr.hp
	pr.hero_damage(100.0, Data.BLUE, player.global_position, false, pr.global_position + Vector3(0, 4, 0))
	var s_one: float = h0 - pr.hp
	reds[1].global_position = pr.global_position + Vector3(3, 0, 2)
	h0 = pr.hp
	pr.hero_damage(100.0, Data.BLUE, player.global_position, false, pr.global_position + Vector3(0, 4, 0))
	var s_two: float = h0 - pr.hp
	# round 10 MAIN 2 item 4: the fray valve (KS_FRAY_AFTER s after the break: 2 defenders x0.25, 1 defender x0.75)
	var mt_f := match_time
	match_time = pr.phase2_at + Tower.KS_FRAY_AFTER + 1.0
	h0 = pr.hp
	pr.hero_damage(100.0, Data.BLUE, player.global_position, false, pr.global_position + Vector3(0, 4, 0))
	var f_two: float = h0 - pr.hp
	reds[1].global_position = Vector3(40, 0, 0)
	h0 = pr.hp
	pr.hero_damage(100.0, Data.BLUE, player.global_position, false, pr.global_position + Vector3(0, 4, 0))
	var f_one: float = h0 - pr.hp
	match_time = mt_f
	reds[0].global_position = Vector3(40, 0, 0); reds[1].global_position = Vector3(40, 0, 0)
	_check("phase 2 ring frays %.0f s after the break: 2 defenders -> %.0f (x0.25), 1 defender -> %.0f (x0.75)" % [Tower.KS_FRAY_AFTER, f_two, f_one], is_equal_approx(f_two, hfull * 0.25) and is_equal_approx(f_one, hfull * 0.75), R)
	# round 10 MAIN 2 item 1 (QA 9 S1): the fallback without a shooter position tests only "an attacker in the ring"
	_check("phase 2 ring: shooter at 18 m with its position -> %.0f (blocked); a hit without a shooter position while an ally is in the ring -> %.0f (counts, round 10)" % [leak_src, leak_nosrc], is_equal_approx(leak_src, 0.0) and is_equal_approx(leak_nosrc, hfull), R)
	_check("phase 2 hero shooter inside, 0 defenders -> %.0f (full %.0f)" % [s_full, hfull], is_equal_approx(s_full, hfull), R)
	_check("phase 2 hero shooter inside, 1 defender -> %.0f (x0.5)" % s_one, is_equal_approx(s_one, hfull * 0.5), R)
	_check("phase 2 hero shooter inside, 2 defenders -> %.0f (blocked)" % s_two, is_equal_approx(s_two, 0.0), R)
	# round 10 SIDE A 1 (spec 10 MAIN 2 accept A-E): played through the player's gun (HeroCommand FIRE) and a bot's
	# own _shoot() projectile, not by calling hero_damage by hand (tools/feel_ruler.gd ring_cases)
	var fr10r = load("res://tools/feel_ruler.gd").new()
	if fr10r.has_method("ring_cases"):
		for c in await fr10r.ring_cases(self, pr): _check(c[0], c[1], R)
	fr10r.free()
	# a second break does not respawn again
	dead_bot.alive = false; dead_bot._respawn_t = 30.0
	on_keystone_phase2(pr)
	var once: bool = not dead_bot.alive
	dead_bot.alive = true
	var full: float = 200.0 * pr.grunt_mult()
	_check("Keystone phase 2 at 40 %% hp (%s), defenders' dead heroes respawn at the break (%s), 4 s invulnerable (%s)" % [flipped, respawned, invuln], flipped and respawned and invuln, R)
	_check("phase 2 ring: grunt outside 10 m -> %.0f, inside -> %.0f, 1 defender -> %.0f (x0.5), 2 defenders -> %.0f (blocked)" % [out0, in_full, one_def, two_def], is_equal_approx(out0, 0.0) and is_equal_approx(in_full, full) and is_equal_approx(one_def, full * 0.5) and is_equal_approx(two_def, 0.0), R)
	_check("phase 2: a hero hit counts only with an attacking hero in the ring (out %.0f, in %.0f); the break respawn fires once (%s)" % [hero_out, hero_in, once], is_equal_approx(hero_out, 0.0) and hero_in > 0.0 and once, R)
	pr._gate_open_until = -1.0
	match_time = mt0
	pr._invuln_until = -1.0
	for f in frozen:
		f[0].global_position = f[2]
		f[0].process_mode = f[1]
	await get_tree().physics_frame

func _den_creatures() -> Array:
	return get_tree().get_nodes_in_group("creep").filter(func(c): return is_instance_valid(c) and c.alive and c.den != null)

func _selftest_jungle(R: Array, p) -> void:
	var mt0 := match_time
	# the bots wait at their spawn points (far from every den) so only the player wakes / leashes / breaks things here
	var frozen: Array = []
	for b in bots:
		frozen.append([b, b.process_mode, b.global_position])
		b.process_mode = Node.PROCESS_MODE_DISABLED
		b.global_position = spawn_point(b.team, 1)
	var pa0: bool = p.alive
	# 14 dens, 8 / 4 / 2, every den has a mirror (-x, -z) of the same tier
	var tiers := {1: 0, 2: 0, 3: 0}
	var unpaired := 0
	for d in dens:
		tiers[d.tier] += 1
		var ok := false
		for e in dens:
			if e != d and e.tier == d.tier and e.global_position.is_equal_approx(Vector3(-d.global_position.x, d.global_position.y, -d.global_position.z)): ok = true
		if not ok: unpaired += 1
	var mind := 1e9
	for d in dens:
		for e in dens:
			if e != d: mind = minf(mind, d.global_position.distance_to(e.global_position))
	_check("14 dens (small %d / large %d / elder %d), mirrored pairs (unpaired %d), centres >= 12 m apart (min %.1f m), NetIds.count(\"den\") %d" % [tiers[1], tiers[2], tiers[3], unpaired, mind, NetIds.count("den")], dens.size() == 14 and tiers[1] == 8 and tiers[2] == 4 and tiers[3] == 2 and unpaired == 0 and mind >= 12.0 and NetIds.count("den") == 14, R)
	# opening times: 0 creatures at 119 s, 16 at 121 s, +12 at 301 s, +6 at 481 s
	var counts: Array = []
	for tt in [119.0, 121.0, 301.0, 481.0]:
		match_time = tt
		await get_tree().physics_frame
		await get_tree().physics_frame
		counts.append(_den_creatures().size())
	_check("dens open on time: creatures at 119 / 121 / 301 / 481 s = %s (want 0 / 16 / 28 / 34)" % str(counts), counts == [0, 16, 28, 34], R)
	# a clear -> the den comes back after 90 / 180 / 360 s (+- 1 s)
	var resp: Array = []
	var resp_ok := true
	for tier in [1, 2, 3]:
		var d = null
		for e in dens:
			if e.tier == tier and e.alive: d = e; break
		if d == null: resp_ok = false; continue
		for c in d.creatures:
			if is_instance_valid(c) and c.alive: c.take_damage(1e6, Data.BLUE, false, c.global_position)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var tc := match_time
		var left: float = d.respawn_left()
		match_time = tc + Den.RESPAWN[tier] - 1.0
		await get_tree().physics_frame
		var early: bool = d.alive
		match_time = tc + Den.RESPAWN[tier] + 1.0
		await get_tree().physics_frame
		await get_tree().physics_frame
		resp.append("tier %d: %.0f s left, back at +%.0f s %s" % [tier, left, Den.RESPAWN[tier], d.alive and not early])
		resp_ok = resp_ok and not early and d.alive and absf(left - Den.RESPAWN[tier]) <= 1.0
		match_time = 481.0
	_check("den respawn after a clear: %s" % "; ".join(resp), resp_ok, R)
	# asleep until a hero comes within 14 m; leash at 20 m heals to full and puts them to sleep again
	var sd = null
	for e in dens:
		if e.tier == 1 and e.alive and e.global_position.z > 0: sd = e; break
	var leash_ok := false
	var slept0 := false
	var woke := false
	if sd:
		var pp0: Vector3 = p.global_position
		var pm0: int = p.process_mode
		p.process_mode = Node.PROCESS_MODE_DISABLED
		slept0 = sd.creatures.all(func(c): return c.asleep)
		p.hp = 1e6   # the woken creatures hit the parked player; it must not die here
		p.global_position = sd.global_position + Vector3(0, 0, -10)
		for k in 20: await get_tree().physics_frame
		woke = sd.awake and sd.creatures.all(func(c): return not c.asleep)
		var c0 = sd.creatures[0]
		c0.hp = c0.max_hp * 0.5
		p.global_position = sd.global_position + Vector3(0, 0, -30)
		for k in 240:
			await get_tree().physics_frame
			if c0.asleep and is_equal_approx(c0.hp, c0.max_hp): break
		leash_ok = not sd.awake and c0.asleep and is_equal_approx(c0.hp, c0.max_hp)
		p.hp = p.max_hp
		p.global_position = pp0
		p.process_mode = pm0
	_check("den creatures asleep at the start (%s), wake when a hero is within 14 m (%s), leash at 20 m heals to full and sleeps again (%s)" % [slept0, woke, leash_ok], slept0 and woke and leash_ok, R)
	# breakables at 181 s
	match_time = 181.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	var kinds := {"crate": 0, "heavy": 0, "idol": 0, "heal": 0}
	var up := 0
	for b in breakables:
		if is_instance_valid(b) and b.respawns:
			kinds[b.kind] += 1
			if b.alive: up += 1
	_check("jungle at 181 s: %d crates, %d heavy crates, %d idols, %d heal spots (want 24 / 8 / 8 / 4), %d of them up; NetIds crates+heavy %d idols %d (player alive at the start %s)" % [kinds.crate, kinds.heavy, kinds.idol, kinds.heal, up, NetIds.count("crate"), NetIds.count("idol"), pa0], kinds.crate == 24 and kinds.heavy == 8 and kinds.idol == 8 and kinds.heal == 4 and up >= 40, R)
	# round 11 MAIN 3 item 1: objectives and lane grunts get net ids through spawn_entity
	var live_obj := 0
	for k in towers: if is_instance_valid(towers[k]): live_obj += 1
	for t in [Data.BLUE, Data.RED]: if is_instance_valid(keystones[t]): live_obj += 1
	_check("net ids: %d objectives with an id (live objectives %d), kinds seen %s" % [NetIds.count("objective"), live_obj, NetIds.seen_line()], live_obj > 0 and NetIds.count("objective") == live_obj, R)   # grunts: the selftest runs no waves; demos print [net] kinds= at 200 s
	# a crate breaks when a hero slides through it (and pays 12-18 shards)
	var cr = null
	for b in breakables:
		if b.kind == "crate" and b.alive: cr = b; break
	var pm1: int = p.process_mode
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var pp1: Vector3 = p.global_position
	var sh0: int = p.shards
	p.global_position = cr.global_position + Vector3(0.3, 0, 0)
	p._sliding = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	var slid: bool = not cr.alive
	var paid: int = p.shards - sh0
	p._sliding = false
	_check("a crate breaks when a hero slides through it (%s), pays %d shards (12-18) [player alive %s, in hero group %s]" % [slid, paid, p.alive, p.is_in_group("hero")], slid and paid >= 12 and paid <= 18, R)
	# round 11 MAIN 3 item 4 (QA 10 S3 3): a dash breaks one too — the hero stopped 1.3 m from the centre 0.3 s after a dash
	var cr2 = null
	for b in breakables:
		if b.kind == "crate" and b.alive: cr2 = b; break
	var dashed_ok := false
	if cr2:
		p.global_position = cr2.global_position + Vector3(1.3, 0, 0)
		p._since_dash = 0.3
		await get_tree().physics_frame
		await get_tree().physics_frame
		dashed_ok = not cr2.alive
		p._since_dash = 9.0
	_check("a crate breaks when a hero dashed into it (stopped 1.3 m from its centre 0.3 s after the dash): %s" % dashed_ok, dashed_ok, R)
	# two weapon idols -> idol_buffs weapon 2, still 2 after a death
	var idols: Array = breakables.filter(func(b): return b.kind == "idol" and b.idol_kind == "weapon" and b.alive)
	for idl in idols.slice(0, 2):
		p.global_position = idl.global_position + Vector3(2, 0, 0)
		idl.take_damage(500.0, Data.BLUE, false, idl.global_position)
	var ib: Dictionary = p.get_meta("idol_buffs", {})
	var two := int(ib.get("weapon", 0))
	p.process_mode = pm1
	p.take_damage(p.hp + 5000.0, Data.RED, false, p.global_position)
	await get_tree().physics_frame
	var after := int(p.get_meta("idol_buffs", {}).get("weapon", 0))
	p.respawn_timer = 0.0
	for k in 30:
		await get_tree().physics_frame
		if p.alive: break
	_check("idol buff counted twice after two weapon idols (%d), still there after a death (%d, dead then %s)" % [two, after, not p.alive], two == 2 and after == 2, R)
	p.apply_items()
	# round 11 MAIN 3 (QA 10 S2 1): a bot gets all four idol kinds and keeps them through a purchase (_apply_items)
	if bots.size() > 0:
		var bb = bots[0]
		var ib0: Dictionary = (bb.get_meta("idol_buffs", {}) as Dictionary).duplicate()
		var g0: float = bb.gun_pct; var s0: float = bb.speed; var a0: float = bb.arcane; var m0: float = bb.max_hp
		for ik in ["weapon", "health", "arcane", "move"]: Breakable.give_idol(bb, ik, null)
		bb._apply_items()
		var bok: bool = bb.gun_pct > g0 + 0.02 and bb.speed > s0 * 1.01 and bb.arcane > a0 + 0.03 and bb.max_hp >= m0 + 29.0
		var btxt := "gun %+.3f speed x%.3f arcane %+.2f max hp %+.0f" % [bb.gun_pct - g0, bb.speed / maxf(s0, 0.01), bb.arcane - a0, bb.max_hp - m0]
		bb.set_meta("idol_buffs", ib0); bb._apply_items()
		_check("a bot keeps 4 idol buffs through a purchase (%s)" % btxt, bok, R)
	# a heal pickup ignores a hero at full health, heals 25 % over 3 s otherwise
	var hp_spot = null
	for b in breakables:
		if b.kind == "heal" and b.alive and b.respawns: hp_spot = b; break
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.global_position = hp_spot.global_position
	p.hp = p.max_hp
	for k in 3: await get_tree().physics_frame
	var ignored: bool = hp_spot.alive
	p.hp = p.max_hp * 0.5
	for k in 3: await get_tree().physics_frame
	var taken: bool = not hp_spot.alive
	for k in int(3.3 * Engine.physics_ticks_per_second): await get_tree().physics_frame
	var healed: float = (p.hp - p.max_hp * 0.5) / p.max_hp
	p.hp = p.max_hp
	p.global_position = pp1
	p.process_mode = pm1
	_check("heal pickup ignored at full health (%s), taken below (%s), heals %.0f %% over 3 s (25 %%)" % [ignored, taken, healed * 100.0], ignored and taken and absf(healed - 0.25) < 0.02, R)
	match_time = mt0
	for f in frozen:
		f[0].global_position = f[2]
		f[0].process_mode = f[1]

# round 7 MAIN 2 item 1: a bot back from a retreat / respawn fights again only with support and >= 85 % hp
func _selftest_rejoin(R: Array) -> void:
	var b = null
	for x in bots:
		if is_instance_valid(x) and x.alive: b = x; break
	if b == null:
		_check("bot rejoin rule (no live bot to test)", false, R); return
	var pm: int = b.process_mode
	var pos0: Vector3 = b.global_position
	var hp0: float = b.hp
	b.process_mode = Node.PROCESS_MODE_DISABLED
	b.global_position = Vector3(0, 60, 0)       # far from every grunt and objective
	var alone: bool = b._supported()
	var cr := Creep.new(); cr.setup(b.team, false, Vector3(0, 0, -1), 0.0); add_child(cr)
	cr.global_position = b.global_position + Vector3(4, 0, 0)
	var with_grunt: bool = b._supported()
	cr.queue_free()
	await get_tree().physics_frame
	b._rejoin = true; b._retreating = false; b.hp = b.max_hp * 0.80
	b.process_mode = pm
	await get_tree().physics_frame
	var went_heal: bool = b._retreating
	b.process_mode = Node.PROCESS_MODE_DISABLED
	b._retreating = false; b._rejoin = false; b.hp = hp0
	b.global_position = pos0; b.velocity = Vector3.ZERO
	b.process_mode = pm
	_check("bot rejoin rule: no support alone (%s), own grunt at 4 m is support (%s), back from a retreat at 80 %% hp it goes to heal (%s)" % [not alone, with_grunt, went_heal], (not alone) and with_grunt and went_heal, R)
	# round 7 (William msg 38348): mouse turning on Deadlock's scale, pause-menu slider changes it
	var e := InputEventMouseMotion.new(); e.screen_relative = Vector2(100, 0)
	var dpc := rad_to_deg(Hero.mouse_turn(e).x) / 100.0
	var box := VBoxContainer.new(); add_child(box)
	var sl := _build_sens_row(box)
	sl.value = 2.5
	var dpc2 := rad_to_deg(Hero.mouse_turn(e).x) / 100.0
	sl.value = Hero.DEFAULT_SENS
	box.queue_free()
	_check("mouse turn on the reference scale: %.4f deg per count at the default 1.25 (0.044 x 1.25), slider 2.50 -> %.4f" % [dpc, dpc2], absf(dpc - 0.055) < 0.0001 and absf(dpc2 - 0.11) < 0.0001 and is_equal_approx(Hero.sens, Hero.DEFAULT_SENS), R)

func _run_selftest() -> void:
	_start_match()
	await get_tree().create_timer(0.5).timeout
	var R: Array = []
	var p := player
	# heroes + abilities
	for id in Data.HERO_ORDER:
		p.set_hero(id)
		await get_tree().physics_frame
		var ok := true
		for i in 4:
			p.ab_cd[i] = 0.0
			ok = ok and p.try_ability(i) and p.ab_cd[i] > 0.0
		_check("hero %s: 4 abilities fire + go on cooldown" % id, ok, R)
	p.set_hero("vess")
	await get_tree().physics_frame
	# items
	p.shards = 20000
	var d0 := p.gun_damage
	_check("buy tier-3 weapon item raises gun damage", p.buy_item(Data.item("w5")) and p.gun_damage > d0 * 1.3, R)
	var hp0 := p.max_hp
	_check("buy vigor item raises max health", p.buy_item(Data.item("v1")) and p.max_hp > hp0, R)
	# SIDE A 3 (round 3): HUD parity + AUDIO 1
	await get_tree().process_frame
	var hud_fails := HudCheck.run(hud)
	_check("HUD check (stats plate, 18 glyphs, minimap 255x375 with lanes + diamonds, pictograms, no overlap)%s" % ("" if hud_fails.is_empty() else ": " + " | ".join(hud_fails)), hud_fails.is_empty(), R)
	_check("3D audio pool: 24 voices, max distance 45 m", Audio.pool3d_size() == 24 and is_equal_approx(Audio.pool3d_max_distance(), 45.0), R)
	_check("play_at 60 m from the listener is culled (inaudible)", not Audio.play_at("hit", p.cam.global_position + Vector3(60, 0, 0)), R)
	_check("music + UI sounds keep playing while paused", Audio.music.process_mode == Node.PROCESS_MODE_ALWAYS and Audio._ui_pool[0].process_mode == Node.PROCESS_MODE_ALWAYS, R)
	_check("buy active item + use it (Z)", p.buy_item(Data.item("v2")) and p.use_active(0), R)
	_check("item cost tiers are 800/1600/3200/6400", Data.ITEMS.all(func(it): return it.cost == [0, 800, 1600, 3200, 6400][it.tier]), R)
	# ability points
	p.add_shards(1000)
	var ap0 := p.ap
	_check("earning shards grants ability points", ap0 >= 2, R)
	_check("spend AP to upgrade ability 1", p.upgrade_ability(0) and p.ab_level[0] == 1 and p.ap == ap0 - 1, R)
	# movement: dash costs stamina
	p.stamina = 3.0
	p.want_dash = true; p.bot_mode = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check("dash spends one stamina pip", p.stamina < 2.2, R)
	p.bot_mode = false
	# jungle (round 9 MAIN 3: dens in three tiers, crates, idols, heal pickups)
	await _selftest_jungle(R, p)
	var neutrals := get_tree().get_nodes_in_group("creep").filter(func(c): return c.neutral and c.alive and c.role == 0)
	var shards0 := p.shards
	if neutrals.size() > 0:
		neutrals[0].take_damage(9999, Data.BLUE, false, neutrals[0].global_position)
		await get_tree().physics_frame
		var orbs := get_tree().get_nodes_in_group("orb")
		if orbs.size() > 0: orbs[0].secure(p)
		_check("killing a jungle creature drops a %d-shard orb" % Data.SHARD_JUNGLE, p.shards - shards0 == Data.SHARD_JUNGLE, R)
	# originality: no Valve-specific word in anything the player can read (PLAN.md ADDENDUM, eval 1 MUST)
	hud.open_shop()
	await get_tree().process_frame
	var bad := _banned_words_on_screen()
	hud.close_shop()
	_check("no Valve-specific word in HUD/shop/menu/toasts/data%s" % ("" if bad.is_empty() else ": " + ", ".join(bad.slice(0, 4))), bad.is_empty(), R)
	var bre := RegEx.new(); bre.compile(BANNED_WORDS)
	var missed: Array = []
	for wd in ["Deadlock", "the base guardian", "Midboss", "mid boss", "Rejuvenator", "rift", "Ziplines", "haunt", "boons"]:
		if bre.search(wd) == null: missed.append(wd)
	_check("banned list covers the reference title and its map words, scan includes %d res:// file names%s" % [_res_file_names().size(), "" if missed.is_empty() else " (missed " + ", ".join(missed) + ")"], missed.is_empty() and _res_file_names().size() > 20, R)
	var sh0: int = p.shards
	var far_orb = preload("res://scripts/shard_orb.gd").new(); add_child(far_orb)
	far_orb.global_position = p.global_position + Vector3(40, 1, 0)
	far_orb._grant(far_orb.amount_passive, false)
	var sh1: int = p.shards
	var near_orb = preload("res://scripts/shard_orb.gd").new(); add_child(near_orb)
	near_orb.global_position = p.global_position + Vector3(6, 1, 0)
	near_orb._grant(near_orb.amount_passive, false)
	_check("an expiring orb pays only within 30 m (40 m: +%d, 6 m: +%d)" % [sh1 - sh0, p.shards - sh1], sh1 == sh0 and p.shards - sh1 == Data.SHARD_PASSIVE, R)
	# camera framing from the reference frames (round 2 ruler, tools/feel_ruler.gd)
	p.model.measure = true
	p.set_look(p.yaw, 0.0)
	# 2 s so the idle clip and the aim pose settle after the shop/orb tests (at 0.5 s the Head bone still read the old pose)
	for i in 120: await get_tree().physics_frame
	var fr: Vector3 = load("res://tools/feel_ruler.gd").new().framing(p)
	print("[selftest] info framing: cam local %s, head top %.2f m above the feet" % [str(p.cam.position), (p.model.head_top_w - p.global_position).y])
	p.model.measure = false
	_check("camera framing (round 4 targets x 0.31-0.37 W, head top 0.44-0.52 H, hips 0.84-0.95 H): hero x %.2f W, head %.2f H, hips %.2f H" % [fr.x, fr.y, fr.z], fr.x >= 0.31 and fr.x <= 0.37 and fr.y >= 0.44 and fr.y <= 0.52 and fr.z >= 0.84 and fr.z <= 0.95, R)
	# MAIN 0 (round 3): shop / pause / orbs through real input
	await _selftest_ui(R)
	await _selftest_orbs(R)
	await _selftest_pose(R)
	# SIDE A (round 4): grunt models + push-apart, flat hero coat, mouse turn, tracer width (tools/feel_ruler.gd side04a)
	var fr4 = load("res://tools/feel_ruler.gd").new()
	for c in await fr4.side04a(self): _check(c[0], c[1], R)
	fr4.free()
	# SIDE A (round 5): ability unlocks (Interface 2), kill confirm on the player's last hit, objective sounds
	var fr5 = load("res://tools/feel_ruler.gd").new()
	for c in await fr5.side05a(self): _check(c[0], c[1], R)
	fr5.free()
	# SIDE A (round 6): shop board with real input, 30 items, spending bonus, no upgrade while locked
	var fr6 = load("res://tools/feel_ruler.gd").new()
	for c in await fr6.side06a(self): _check(c[0], c[1], R)
	fr6.free()
	# SIDE A (round 7): hero emission floor, spending bonus table, no refill while dead, HUD hidden under the shop
	var fr7 = load("res://tools/feel_ruler.gd").new()
	if fr7.has_method("side07a"):
		for c in await fr7.side07a(self): _check(c[0], c[1], R)
	fr7.free()
	# SIDE A (round 8): HUD for the whole map (minimap marks, top bar discs, objective plate, Tab board through
	# real key events), camera distance, ground-ability size, mix numbers, late-game cues
	var fr8 = load("res://tools/feel_ruler.gd").new()
	if fr8.has_method("side08a"):
		for c in await fr8.side08a(self): _check(c[0], c[1], R)
	fr8.free()
	# SIDE A (round 9): NET-READY core: HeroCommand round trip, the 600-tick hero replay, NetIds ids / node_of,
	# unknown sound names silent
	var fr9 = load("res://tools/feel_ruler.gd").new()
	if fr9.has_method("side09a"):
		for c in await fr9.side09a(self): _check(c[0], c[1], R)
	fr9.free()
	# SIDE A (round 10): idol buffs survive the shop, minimap from the lane shape, den marks, rails
	var fr10 = load("res://tools/feel_ruler.gd").new()
	if fr10.has_method("side10a"):
		for c in await fr10.side10a(self): _check(c[0], c[1], R)
	fr10.free()
	# SIDE A (round 11): plaza clear 16 m, spawn clear 6 m, first-meet zone clear 3 m, lane stripes, rails
	var fr11 = load("res://tools/feel_ruler.gd").new()
	if fr11.has_method("side11a"):
		for c in await fr11.side11a(self): _check(c[0], c[1], R)
	fr11.free()
	# round 4 MAIN 2: objective models, beam, rubble, unchanged numbers
	var tw_ok := true
	var tw_bad := []
	for key in towers.keys():
		var tw: Tower = towers[key]
		if tw.parts < 8: tw_ok = false; tw_bad.append("%s parts %d" % [key, tw.parts])
	for t in [Data.BLUE, Data.RED]:
		if keystones[t].parts < 8: tw_ok = false; tw_bad.append("keystone %d parts %d" % [t, keystones[t].parts])
	_check("every objective has >= 8 visual parts%s" % ("" if tw_bad.is_empty() else ": " + ", ".join(tw_bad)), tw_ok, R)
	var nums_ok := true
	for key in towers.keys():
		var tw: Tower = towers[key]
		var cs: CollisionShape3D = null
		for ch in tw.get_children():
			if ch is CollisionShape3D: cs = ch
		var bx: Vector3 = (cs.shape as BoxShape3D).size if cs else Vector3.ZERO
		# round 8: Bulwark / Colossus hit boxes follow the x1.35 model (MAIN 3), Colossus 6000 hp (MAIN 2 item 3)
		if tw.kind == "Bulwark": nums_ok = nums_ok and tw.max_hp == 1500.0 and tw.atk_range == 18.0 and tw.atk_dmg == 48.0 and bx.is_equal_approx(Vector3(Tower.BW_HIT_W, 5 * Tower.BW_Y, Tower.BW_HIT_W))
		elif tw.kind == "Colossus": nums_ok = nums_ok and tw.max_hp == 6000.0 and tw.atk_range == 20.0 and tw.atk_dmg == 70.0 and bx.is_equal_approx(Vector3(2.6, 7 * Tower.VIS_Y, 2.6))
		elif tw.kind == "Gatewarden": nums_ok = nums_ok and tw.max_hp == 1400.0 and tw.atk_range == 14.0 and tw.atk_dmg == 40.0
		elif tw.kind == "Wardstone": nums_ok = nums_ok and tw.max_hp == 2600.0 and tw.atk_dmg == 0.0
	var ksn: Tower = keystones[Data.BLUE]
	nums_ok = nums_ok and ksn.max_hp == 6000.0 and ksn.atk_range == 22.0 and ksn.atk_dmg == 95.0
	var sblk := spawn_exit_blockers()
	_check("spawn exits clear: nothing taller than %.1f m within %.0f m in front of the 6 spawn points (%d%s)" % [SPAWN_CLEAR_H, SPAWN_CLEAR_R, sblk.size(), "" if sblk.is_empty() else ": " + ", ".join(sblk.slice(0, 3))], sblk.is_empty(), R)
	_check("objective hp / range / damage / hit box (round 8: Colossus 6000, hit boxes x1.35, round 9: Bulwark box follows its x1.75 model, Gatewarden 1400/14 m/40, Wardstone 2600 no attack)", nums_ok, R)
	var bt: Tower = keystones[Data.RED]
	bt._fire_beam(bt.global_position + Vector3(0, 1, 15))
	var beam_on: bool = bt._beam.visible
	for i in 18: await get_tree().physics_frame
	_check("objective beam shows on attack and is gone 0.3 s later", beam_on and not bt._beam.visible, R)
	# round 5: tower damage lands with the beam (QA 4 feel note 2) and a Bulwark holds at 10 % before 3:30 (feel note 1)
	var bdt: float = await _beam_probe()
	_check("tower beam to damage %.2f s (<= 0.10)" % bdt, bdt >= 0.0 and bdt <= 0.10, R)
	var ebw: Tower = towers["%d:Bulwark:1" % Data.RED]
	var mt0 := match_time
	var ehp0 := ebw.hp
	ebw.hp = ebw.max_hp * 0.49
	var drops := []
	for mt in [60.0, 210.0, 300.0]:
		match_time = mt
		var h0 := ebw.hp
		ebw.grunt_damage(100.0, Data.BLUE, ebw.global_position)
		drops.append(h0 - ebw.hp)
	var hm := []
	for mt in [60.0, 210.0, 300.0]:
		match_time = mt
		hm.append(ebw.hero_mult())
	match_time = 300.0
	var hh0 := ebw.hp
	ebw.take_damage(100.0, Data.BLUE, false, ebw.global_position + Vector3(0, 30, 0))
	var hero_drop := hh0 - ebw.hp
	_check("Bulwark fortification: grunts x0.40 at 1:00, x0.70 at 3:30, x1.0 at 5:00 (100 dmg -> %s); heroes x%.2f / x%.2f / x%.2f; exposed below 50 %% from 5:00 (lone hero 100 -> %.0f); no floor" % [str(drops), hm[0], hm[1], hm[2], hero_drop], is_equal_approx(drops[0], 40.0) and is_equal_approx(drops[1], 70.0) and is_equal_approx(drops[2], 100.0) and is_equal_approx(hm[0], ebw.HERO_RAMP_MIN) and is_equal_approx(hm[2], 1.0) and is_equal_approx(hero_drop, 100.0), R)
	ebw.hp = ehp0; match_time = mt0
	ebw._bar.set_ratio(ebw.hp / ebw.max_hp)
	# round 6 MAIN 1a: Keystone beam halves on grunts only
	var ksr: Tower = keystones[Data.RED]
	var tg := Creep.new(); tg.setup(Data.BLUE, false, Vector3(0, 0, -1), 0.0); add_child(tg)
	var bg_ok: bool = is_equal_approx(ksr.beam_damage_to(tg), 95.0 * ksr.KEYSTONE_GRUNT_BEAM) and is_equal_approx(ksr.beam_damage_to(p), 95.0) and is_equal_approx(towers["%d:Colossus:1" % Data.RED].beam_damage_to(tg), 70.0)
	_check("Keystone beam cut on grunts only (grunt %.1f, hero %.1f, Colossus on grunt %.1f)" % [ksr.beam_damage_to(tg), ksr.beam_damage_to(p), towers["%d:Colossus:1" % Data.RED].beam_damage_to(tg)], bg_ok, R)
	tg.queue_free()
	var wave_before := [_wave_hp(Data.BLUE, 0), _wave_hp(Data.BLUE, 1)]
	# round 6 MAIN 1b: newcomer duel (640 hp, no items, 15 m from one enemy bot, no grunts)
	var duel1: float = await _newcomer_duel(60.0)
	var duel6: float = await _newcomer_duel(360.0)
	_check("newcomer duel: 640 hp, no items, 15 m from one enemy bot survives %.1f s at 1:00 (>= 8) and %.1f s at 6:00 (>= 5)" % [duel1, duel6], duel1 >= 8.0 and duel6 >= 5.0, R)
	# round 6 MAIN 3: death screen (grey world, plate, shop while dead, colour back after respawn)
	var dsr: Array = await _death_screen_check()
	_check("death screen: world saturation %.2f while down (<= 0.16), plate shown, count digits %d px (>= 28), last hit '%s'" % [dsr[1], dsr[2], dsr[6]], dsr[0] and dsr[1] <= 0.16 and dsr[3] and dsr[2] >= 28, R)
	_check("shop opens while dead (B key)", dsr[4], R)
	_check("world saturation back to normal after respawn (%.2f, normal %.2f)" % [dsr[7], death_screen.base_sat], dsr[5] and is_equal_approx(dsr[7], death_screen.base_sat), R)
	await _selftest_spawn(R)
	# round 8 MAIN 1: the map and the objective chain
	var cnt := {}
	for key in towers.keys():
		var tw0: Tower = towers[key]
		var ck := "%d:%s" % [tw0.team, tw0.kind]
		cnt[ck] = int(cnt.get(ck, 0)) + 1
	var chain_ok := true
	for t in [Data.BLUE, Data.RED]:
		chain_ok = chain_ok and cnt.get("%d:Bulwark" % t, 0) == 3 and cnt.get("%d:Colossus" % t, 0) == 3 and cnt.get("%d:Gatewarden" % t, 0) == 6 and cnt.get("%d:Wardstone" % t, 0) == 2 and is_instance_valid(keystones[t])
	_check("3 lanes (%s); per team 3 Bulwarks, 3 Colossi, 6 Gatewardens, 2 Wardstones, 1 Keystone (%s)" % [", ".join(Data.LANE_NAMES), str(cnt)], Data.LANE_NAMES.size() == 3 and chain_ok, R)
	var lanes_ok := true
	for b in bots:
		if b.team == Data.BLUE and b.lane == 0: lanes_ok = false
	var per_lane := {}
	for b in bots: per_lane["%d:%d" % [b.team, b.lane]] = true
	_check("3 v 3: player in Harbor, allied bots in Midway + Orchard, one enemy bot per lane (%s)" % str(per_lane.keys()), lanes_ok and per_lane.size() == 5 and all_heroes().size() == 6, R)
	var sp_ok := true
	for t in [Data.BLUE, Data.RED]:
		for l in 3:
			var sp3 := spawn_point(t, l)
			sp_ok = sp_ok and in_spawn_zone(t, sp3) and Vector2(sp3.x, sp3.z - keystones[t].global_position.z).length() > Tower.RING_R + 1.0
	_check("three spawn points per team 6 m apart (%s), each in the spawn ward and outside the Keystone ring" % str([spawn_point(Data.BLUE, 0), spawn_point(Data.BLUE, 2)]), sp_ok and is_equal_approx(spawn_point(Data.BLUE, 1).x - spawn_point(Data.BLUE, 0).x, 6.0), R)
	var pr: Tower = keystones[Data.RED]
	var g00: Tower = towers["%d:Gatewarden:0:0" % Data.RED]
	var g01: Tower = towers["%d:Gatewarden:0:1" % Data.RED]
	var ws0: Tower = towers["%d:Wardstone:0" % Data.RED]
	var ws1: Tower = towers["%d:Wardstone:1" % Data.RED]
	var ghp := g00.hp
	g00.take_damage(300, Data.BLUE, false, g00.global_position)
	g00.grunt_damage(300, Data.BLUE, g00.global_position)
	_check("Gatewardens of a lane are locked while its Colossus stands (no damage from heroes or grunts: %.0f -> %.0f)" % [ghp, g00.hp], g00.locked() and g00.hp == ghp, R)
	var wphp := ws0.hp
	ws0.grunt_damage(300, Data.BLUE, ws0.global_position)
	_check("Wardstones locked while every lane's Gatewardens stand (%.0f -> %.0f)" % [wphp, ws0.hp], ws0.locked() and wardstone_locked(Data.RED) and ws0.hp == wphp, R)
	_check("enemy Keystone locked while both Wardstones stand", keystone_locked(Data.RED) and pr.locked(), R)
	var php := pr.hp
	pr.take_damage(500, Data.BLUE, false, pr.global_position)
	_check("locked Keystone takes no damage", pr.hp == php, R)
	var w: Tower = towers["%d:Colossus:0" % Data.RED]
	w.hp = 1.0
	w.take_damage(10, Data.BLUE, false, w.global_position)
	await get_tree().physics_frame
	var wave_after := [_wave_hp(Data.BLUE, 0), _wave_hp(Data.BLUE, 1)]
	_check("Colossus down unlocks its lane's Gatewardens only (Harbor %s, Midway %s); Wardstones + Keystone stay locked" % [not g00.locked(), towers["%d:Gatewarden:1:0" % Data.RED].locked()], not g00.locked() and not g01.locked() and towers["%d:Gatewarden:1:0" % Data.RED].locked() and wardstone_locked(Data.RED) and keystone_locked(Data.RED), R)
	_check("waves buffed +30 %% only after their lane's Colossus fell (lane 0 %.0f -> %.0f, lane 1 %.0f -> %.0f)" % [wave_before[0], wave_after[0], wave_before[1], wave_after[1]], is_equal_approx(wave_after[0], wave_before[0] * SNOWBALL) and is_equal_approx(wave_after[1], wave_before[1]), R)
	g00.hp = 1.0; g00.grunt_damage(50, Data.BLUE, g00.global_position)
	await get_tree().physics_frame
	var one_down_locked := wardstone_locked(Data.RED)
	g01.hp = 1.0; g01.grunt_damage(50, Data.BLUE, g01.global_position)
	await get_tree().physics_frame
	_check("Wardstones open once both Gatewardens of one lane are down (after one: locked %s; after both: locked %s)" % [one_down_locked, wardstone_locked(Data.RED)], one_down_locked and not wardstone_locked(Data.RED) and not ws0.locked() and keystone_locked(Data.RED), R)
	var bw0: Tower = towers["%d:Bulwark:0" % Data.RED]
	if bw0.alive: bw0.hp = 1.0; bw0.grunt_damage(50, Data.BLUE, bw0.global_position)
	await get_tree().physics_frame
	var fo = front_objective(Data.RED, 0)
	var fo_kind: String = fo.kind if fo else "none"
	_check("a bot retargets when its lane is open: Harbor's next enemy objective is a Wardstone (%s), Midway still on its lane towers (%s)" % [fo_kind, front_objective(Data.RED, 1).kind], fo_kind == "Wardstone" and front_objective(Data.RED, 1).kind in ["Bulwark", "Colossus"], R)
	var ub = bots[0]
	for b in bots:
		if b.alive and b.global_position.distance_to(b.home) > 12.0: ub = b; break
	ub._cast_t = 0.0
	var ub_alive: bool = ub.alive
	ub.alive = true
	var u0: int = ub.unsticks
	ub._un_pos = ub.global_position; ub._un_t = 3.99
	ub._unstick_check(0.02, false, false, ub.global_position + Vector3(0, 0, 20), 6.0)
	var rp: Vector3 = ub._retreat_point()
	ub.alive = ub_alive
	_check("bots: a blocked bot (moved 0 m in 4 s, 20 m to go) side-steps (unsticks %d -> %d, step %.1f s); retreat goes to an own objective first (%s)" % [u0, ub.unsticks, ub._move_t, str(Vector2(rp.x, rp.z))], ub.unsticks == u0 + 1 and ub._move_t > 0.0, R)
	var mb0 := _wave_hp(Data.BLUE, 1)
	var ob0 := _wave_hp(Data.BLUE, 2)
	ws0.hp = 1.0; ws0.grunt_damage(50, Data.BLUE, ws0.global_position)
	await get_tree().physics_frame
	var mb1 := _wave_hp(Data.BLUE, 1)
	var ob1 := _wave_hp(Data.BLUE, 2)
	_check("first Wardstone down: Covenant grunts +25 %% in Midway (%.0f -> %.0f) and Harbor, not Orchard (%.0f -> %.0f); Keystone still locked" % [mb0, mb1, ob0, ob1], is_equal_approx(mb1, mb0 * (1.0 + WARD_BUFF)) and is_equal_approx(ob1, ob0) and float(ward_buff[Data.BLUE][0]) > 1.0 and keystone_locked(Data.RED), R)
	ws1.hp = 1.0; ws1.grunt_damage(50, Data.BLUE, ws1.global_position)
	await get_tree().physics_frame
	_check("second Wardstone down unlocks the Keystone and buffs Orchard (%s)" % str(ward_buff[Data.BLUE]), not keystone_locked(Data.RED) and float(ward_buff[Data.BLUE][2]) > 1.0 and float(ks_unlocked_at[Data.RED]) >= 0.0, R)
	await _selftest_siege(R, pr)
	_selftest_lanes(R)
	_check("a destroyed objective leaves a rubble pile", get_tree().get_nodes_in_group("rubble").size() >= 1, R)
	_check("street dressing: >= 12 signs, lamps, <= 16 lamp lights, >= 300 windows, 18 cover props (%s)" % str({"signs": world.stats.get("signs", 0), "lamps": world.stats.get("lamps", 0), "lights": world.lights, "windows": world.stats.get("windows", 0), "props": world.stats.get("props", 0), "mm": world.stats.get("multimeshes", 0)}), world.stats.get("signs", 0) >= 12 and world.stats.get("lamps", 0) >= 16 and world.lights <= 16 and world.stats.get("windows", 0) >= 300 and world.stats.get("props", 0) == 6 * Data.LANE_NAMES.size(), R)
	_check("blade signs: >= 24 light boxes on brackets, two faces each (%d)" % world.stats.get("blade_signs", 0), world.stats.get("blade_signs", 0) >= 24 and get_tree().get_nodes_in_group("blade_sign").size() == 2 * world.stats.get("blade_signs", 0), R)
	var php2 := pr.hp
	pr.take_damage(500, Data.BLUE, false, pr.global_position + Vector3(0, 4, 0))
	_check("unlocked Keystone ignores a lone hero (no attacking grunt within 22 m): %.0f -> %.0f" % [php2, pr.hp], pr.hp == php2 and pr._protected_from_hero(), R)
	await _selftest_phase2(R, pr)
	var ks_def := pr.heroes_in_ring(Data.RED)
	for h in all_heroes():
		if h.team == Data.RED and pr.in_ring(h.global_position): h.global_position = Vector3(40, 0, 0)   # an empty ring for the final grunt hit
	pr.grunt_damage(pr.max_hp + 10, Data.BLUE, pr.global_position, pr.global_position + Vector3(3, 0, 3))
	await get_tree().physics_frame
	_check("destroying the Keystone wins the match (defenders in the ring before the last hit: %d)" % ks_def, state == S.OVER, R)
	await get_tree().process_frame
	_check("result layer lists every hero with K / D / shards / objectives (%d rows, >= 3)" % result_rows, result_rows >= 3 and result_rows == all_heroes().size() and is_instance_valid(_result_layer) and _result_layer.find_child("HeroRows", true, false) != null, R)
	_check("6 heroes in match (player + 5 bots)", all_heroes().size() == 6, R)
	await _selftest_result(R)
	var passed := R.filter(func(x): return x).size()
	print("[selftest] RESULT %d/%d passed" % [passed, R.size()])
	get_tree().quit(0 if passed == R.size() else 1)
