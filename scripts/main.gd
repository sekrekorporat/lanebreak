extends Node3D
# LANEBREAK — game manager: builds the world + HUD, runs the core loop, menu/pause/shop, demo autopilot.

enum S { MENU, PLAY, PAUSE, SHOP, OVER }
var state: int = S.MENU

var player: Hero
var bot: BotHero
var hud: CanvasLayer
var menu: CanvasLayer
var overlay: CanvasLayer
var h := {}            # hud node refs

var wave_t := 3.0
var wave_interval := 14.0
var trickle_t := 0.0
var _hitmark_t := 0.0
var secured := 0
var red_guardian: Tower
var red_walker: Tower
var creep_kills := 0

# demo
var demo := false
var safe_gfx := false
var demo_t := 0.0
var demo_phase := 0
var _last_log := 0.0

func _ready() -> void:
	randomize()
	for a in OS.get_cmdline_user_args():
		if a == "--demo": demo = true
	if "--demo" in OS.get_cmdline_args():
		demo = true
	if "--safegfx" in OS.get_cmdline_args() or "--safegfx" in OS.get_cmdline_user_args():
		safe_gfx = true
	if demo:
		safe_gfx = true
	_build_world()
	_build_overlay()
	_build_hud()
	_build_menu()
	if demo:
		_start_match(true)
	else:
		_show_menu()

# ---------------- world ----------------
func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	if safe_gfx:
		# llvmpipe/software-GL safe path (recording on this headless box).
		# Avoids ProceduralSky radiance + glow/adjustment post passes that
		# crash the render thread under llvmpipe. The exported game (real GPU)
		# uses the full path below.
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.07, 0.08, 0.13)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.42, 0.46, 0.62)
		e.ambient_light_energy = 0.7
		e.fog_enabled = true
		e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		e.fog_light_color = Color(0.09, 0.10, 0.17)
		e.fog_density = 0.010
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	else:
		var sky := Sky.new()
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.05, 0.07, 0.13)
		sm.sky_horizon_color = Color(0.14, 0.12, 0.18)
		sm.ground_bottom_color = Color(0.03, 0.03, 0.05)
		sm.ground_horizon_color = Color(0.12, 0.10, 0.15)
		sm.sun_angle_max = 30.0
		sky.sky_material = sm
		e.background_mode = Environment.BG_SKY
		e.sky = sky
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		e.ambient_light_energy = 0.5
		e.fog_enabled = true
		e.fog_light_color = Color(0.1, 0.11, 0.18)
		e.fog_density = 0.012
		e.fog_sky_affect = 0.4
		e.tonemap_mode = Environment.TONE_MAPPER_ACES
		e.glow_enabled = true
		e.glow_intensity = 0.5
		e.glow_bloom = 0.15
		e.adjustment_enabled = true
		e.adjustment_saturation = 1.12
		e.adjustment_contrast = 1.06
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 40, 0)
	sun.light_color = Color(1.0, 0.86, 0.72)
	sun.light_energy = 1.1
	sun.shadow_enabled = not safe_gfx
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, -150, 0)
	fill.light_color = Color(0.4, 0.5, 0.8)
	fill.light_energy = 0.3
	add_child(fill)

	# ground
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new(); gshape.size = Vector3(60, 2, 120)
	gcs.shape = gshape; gcs.position.y = -1
	ground.add_child(gcs)
	var gm := MeshInstance3D.new()
	var gp := PlaneMesh.new(); gp.size = Vector2(60, 120)
	gm.mesh = gp
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.09, 0.10, 0.13)
	gmat.roughness = 0.95
	gm.material_override = gmat
	ground.add_child(gm)
	add_child(ground)

	# lane strip
	var lane := MeshInstance3D.new()
	var lp := PlaneMesh.new(); lp.size = Vector2(Data.LANE_HALF_WIDTH*2, 100)
	lane.mesh = lp
	lane.position.y = 0.02
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.17, 0.16, 0.20)
	lmat.roughness = 0.8
	lane.material_override = lmat
	add_child(lane)

	# bases
	_platform(Vector3(0,0,Data.BLUE_BASE_Z), Data.team_color(Data.BLUE))
	_platform(Vector3(0,0,Data.RED_BASE_Z), Data.team_color(Data.RED))

	# flanking "buildings" blockout + cover
	for z in range(-38, 40, 11):
		var hgt := randf_range(6, 16)
		_building(Vector3(-11, 0, z), hgt)
		_building(Vector3(11, 0, z), randf_range(6,16))
	var side := 1
	for z in [-16, -5, 5, 16]:
		_cover(Vector3(4.2*side, 0, z))
		side = -side

	# towers: blue defends high +Z, red defends high -Z. Order from mid outward.
	var t_blue_g := _make_tower(Data.BLUE, "Guardian", Vector3(0,0,24))
	var t_blue_w := _make_tower(Data.BLUE, "Walker", Vector3(0,0,38))
	red_guardian = _make_tower(Data.RED, "Guardian", Vector3(0,0,-24))
	red_walker = _make_tower(Data.RED, "Walker", Vector3(0,0,-38))
	if demo:
		# demo pacing: Guardian falls within clip length for a visible climax
		red_guardian.max_hp = 950.0; red_guardian.hp = 950.0

	# player + bot
	player = Hero.new()
	player.team = Data.BLUE
	add_child(player)
	player.global_position = Vector3(0, 0, 40)
	player.add_souls(Data.SOUL_START)
	player.souls_changed.connect(_on_souls)
	player.stats_changed.connect(_refresh_hud)
	player.died.connect(_on_player_died)

	bot = BotHero.new()
	add_child(bot)
	bot.global_position = Vector3(0,0,-40)
	bot.home = Vector3(0,0,-40)
	bot.push_target = Vector3(0,0,40)

func _platform(pos: Vector3, c: Color) -> void:
	var m := MeshInstance3D.new()
	var cyl := CylinderMesh.new(); cyl.top_radius = 7; cyl.bottom_radius = 7.5; cyl.height = 0.6
	m.mesh = cyl
	m.position = pos + Vector3(0,0.3,0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1,0.1,0.13)
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 0.25
	m.material_override = mat
	add_child(m)

func _building(pos: Vector3, hgt: float) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(6, hgt, 8)
	cs.shape = bs; cs.position.y = hgt/2
	sb.add_child(cs)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(6, hgt, 8)
	m.mesh = bm; m.position.y = hgt/2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11,0.11,0.14).lightened(randf_range(0,0.08))
	mat.roughness = 0.85
	mat.emission_enabled = true
	mat.emission = Color(0.9,0.75,0.4)
	mat.emission_energy_multiplier = randf_range(0.02,0.06)
	m.material_override = mat
	sb.add_child(m)
	sb.position = pos
	add_child(sb)

func _cover(pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(2.4, 1.6, 2.4)
	cs.shape = bs; cs.position.y = 0.8
	sb.add_child(cs)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(2.4,1.6,2.4)
	m.mesh = bm; m.position.y = 0.8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15,0.14,0.16)
	mat.roughness = 0.9
	m.material_override = mat
	sb.add_child(m)
	sb.position = pos
	add_child(sb)

func _make_tower(team: int, kind: String, pos: Vector3) -> Tower:
	var t := Tower.new()
	t.setup(team, kind)
	add_child(t)
	t.global_position = pos
	return t

# ---------------- match flow ----------------
func _start_match(from_demo := false) -> void:
	state = S.PLAY
	get_tree().paused = false
	if menu: menu.visible = false
	hud.visible = true
	if demo:
		player.bot_mode = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_refresh_hud()
	_toast("Destroy the enemy WALKER. Last-hit troopers for Souls.")

func _process(delta: float) -> void:
	if _hitmark_t > 0.0:
		_hitmark_t -= delta
		h.hitmark.visible = _hitmark_t > 0.0
	if state == S.PLAY:
		_update_hud_dynamic()
		if demo:
			_demo_step(delta)

func _physics_process(delta: float) -> void:
	if state != S.PLAY:
		return
	wave_t -= delta
	if wave_t <= 0.0:
		wave_t = wave_interval
		_spawn_wave(Data.BLUE)
		_spawn_wave(Data.RED)
	trickle_t += delta
	if trickle_t >= 1.0:
		trickle_t -= 1.0
		if player.alive:
			player.add_souls(Data.SOUL_TRICKLE)

func _spawn_wave(team: int) -> void:
	var from_z := Data.BLUE_BASE_Z - 6 if team == Data.BLUE else Data.RED_BASE_Z + 6
	var dir := Vector3(0,0,-1) if team == Data.BLUE else Vector3(0,0,1)
	for i in 4:
		var c := Creep.new()
		c.setup(team, false, dir)
		add_child(c)
		c.global_position = Vector3(randf_range(-2.5,2.5), 0, from_z - dir.z*i*1.6)
	var r := Creep.new()
	r.setup(team, true, dir)
	add_child(r)
	r.global_position = Vector3(randf_range(-2,2), 0, from_z + dir.z*2)

# ---------------- rewards / objectives ----------------
func award_souls(amount: int, lasthit: bool, pos: Vector3) -> void:
	if not player.alive: return
	player.add_souls(amount)
	creep_kills += 1
	if lasthit:
		secured += 1
		_floating_text(pos, "+%d SECURED" % amount, Color(0.6,0.9,1.0))
	else:
		_floating_text(pos, "+%d" % amount, Color(0.6,0.7,0.8))

func on_bot_killed(by_team: int, pos: Vector3) -> void:
	if by_team == Data.BLUE:
		player.add_souls(Data.SOUL_HERO_KILL)
		_toast("You killed %s  (+%d Souls)" % [bot.hero_name, Data.SOUL_HERO_KILL])
		_floating_text(pos + Vector3(0,2,0), "HERO KILL +%d" % Data.SOUL_HERO_KILL, Color(1,0.85,0.3))

func on_tower_down(tw: Tower, by_team: int) -> void:
	var reward := Data.SOUL_WALKER if tw.kind == "Walker" else Data.SOUL_GUARDIAN
	if tw.team == Data.RED and by_team == Data.BLUE:
		player.add_souls(reward)
		_toast("Enemy %s destroyed!  (+%d Souls)" % [tw.kind, reward])
	if tw.team == Data.RED and tw.kind == "Walker":
		_end(true)
	elif tw.team == Data.BLUE and tw.kind == "Walker":
		_end(false)

func _on_player_died() -> void:
	_toast("You were slain — respawning...")
	await get_tree().create_timer(5.0).timeout
	if state == S.PLAY:
		player.respawn(Vector3(0,0,40))
		_toast("Respawned at base.")

func _on_souls(_v) -> void:
	_refresh_hud()

func _end(win: bool) -> void:
	if state == S.OVER: return
	state = S.OVER
	_show_result(win)
	if demo:
		await get_tree().create_timer(3.0).timeout
		get_tree().quit()

# ---------------- overlay / hud ----------------
func _build_overlay() -> void:
	overlay = CanvasLayer.new()
	overlay.layer = 20
	add_child(overlay)
	Juice.register(player.cam, overlay)

func _label(parent: Control, txt: String, size := 20, col := Color(1,1,1)) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0,0,0,0.9))
	l.add_theme_constant_override("outline_size", 5)
	parent.add_child(l)
	return l

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 10
	hud.visible = false
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)

	# crosshair
	var ch := Control.new()
	ch.set_anchors_preset(Control.PRESET_CENTER)
	root.add_child(ch)
	for d in [Vector2(-10,0),Vector2(10,0),Vector2(0,-10),Vector2(0,10)]:
		var r := ColorRect.new()
		r.color = Color(0.9,1.0,1.0,0.85)
		if d.x != 0:
			r.size = Vector2(8,2); r.position = Vector2(d.x + (-8 if d.x<0 else 0), -1)
		else:
			r.size = Vector2(2,8); r.position = Vector2(-1, d.y + (-8 if d.y<0 else 0))
		ch.add_child(r)
	var dot := ColorRect.new(); dot.color = Color(1,1,1,0.9); dot.size = Vector2(3,3); dot.position = Vector2(-1.5,-1.5)
	ch.add_child(dot)
	h.hitmark = Label.new()
	h.hitmark.text = "✕"
	h.hitmark.add_theme_color_override("font_color", Color(1,0.3,0.3))
	h.hitmark.add_theme_font_size_override("font_size", 30)
	h.hitmark.position = Vector2(-10,-22)
	h.hitmark.visible = false
	ch.add_child(h.hitmark)

	# top-center souls + score banner
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-120, 14)
	top.custom_minimum_size.x = 240
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(top)
	h.souls = _label(top, "✦ 0 Souls", 30, Color(0.7,0.9,1.0))
	h.souls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.objective = _label(top, "Enemy Guardian ▸ Walker", 16, Color(0.8,0.8,0.85))
	h.objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# toast top-right
	h.toast = _label(root, "", 18, Color(1,0.95,0.8))
	h.toast.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	h.toast.position = Vector2(-460, 18)
	h.toast.custom_minimum_size = Vector2(440, 0)
	h.toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# bottom-left health
	var hl := Control.new()
	hl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hl.position = Vector2(26, -96)
	root.add_child(hl)
	h.hero_name = _label(hl, Data.HERO.name, 18, Color(0.7,0.9,1.0))
	h.hero_name.position = Vector2(0,-26)
	h.hpbar = _bar(hl, Vector2(360,26), Color(0.35,0.8,0.4))
	h.hpbar.position = Vector2(0, 2)
	h.shieldbar = _bar(hl, Vector2(360,26), Color(0.5,0.8,1.0))
	h.shieldbar.position = Vector2(0, 2)
	h.shieldbar.z_index = 1
	h.hptext = _label(hl, "", 15); h.hptext.position = Vector2(8, 4)
	h.hptext.z_index = 2

	# bottom-center abilities
	var ab := HBoxContainer.new()
	ab.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	ab.position = Vector2(-220, -96)
	ab.add_theme_constant_override("separation", 10)
	root.add_child(ab)
	h.abil = []
	for i in 4:
		var p := Panel.new()
		p.custom_minimum_size = Vector2(84, 84)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08,0.09,0.13,0.9)
		sb.border_color = Color(0.9,0.6,0.25) if i<3 else Color(1.0,0.4,0.2)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		p.add_theme_stylebox_override("panel", sb)
		ab.add_child(p)
		var key := _label(p, Data.ABILITIES[i].key, 16, Color(1,1,1)); key.position = Vector2(6,2)
		var nm := _label(p, Data.ABILITIES[i].name.split(" ")[0], 11, Color(0.85,0.85,0.9))
		nm.position = Vector2(4, 64); nm.custom_minimum_size.x = 80
		var cdl := _label(p, "", 26, Color(1,1,1)); cdl.position = Vector2(26, 26)
		h.abil.append({"panel":p, "cd":cdl, "sb":sb})

	# bottom-right ammo
	var ar := Control.new()
	ar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ar.position = Vector2(-180, -80)
	root.add_child(ar)
	h.ammo = _label(ar, "24 / 24", 30, Color(0.95,0.9,0.7))
	h.ammolabel = _label(ar, "Cinder Repeater", 13, Color(0.7,0.7,0.75))
	h.ammolabel.position = Vector2(0, 36)

	# placeholder watermark
	var wm := _label(root, "LANEBREAK — v0 prototype · PLACEHOLDER ART", 13, Color(1,1,1,0.4))
	wm.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	wm.position = Vector2(26, -20)

	# floating text layer uses overlay (Juice)

func _bar(parent: Control, size: Vector2, col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.custom_minimum_size = size
	pb.size = size
	pb.show_percentage = false
	pb.max_value = 1.0
	pb.value = 1.0
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0,0,0,0.6); bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new(); fg.bg_color = col; fg.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	parent.add_child(pb)
	return pb

func hud_hitmark() -> void:
	_hitmark_t = 0.12
	if h.has("hitmark"): h.hitmark.visible = true

func _refresh_hud() -> void:
	if not hud or not is_instance_valid(player): return
	h.souls.text = "✦ %d Souls" % player.souls
	h.hpbar.value = clampf(player.hp/player.max_hp, 0, 1)
	h.hptext.text = "%d / %d" % [int(player.hp), int(player.max_hp)]
	var sh := clampf(player.shield/player.max_hp, 0, 1)
	h.shieldbar.visible = player.shield > 1.0
	h.shieldbar.value = sh
	h.ammo.text = "%d / %d" % [player.ammo, player.gun_mag]

func _update_hud_dynamic() -> void:
	if not is_instance_valid(player): return
	for i in 4:
		var cd: float = player.ab_cd[i]
		var a = h.abil[i]
		if cd > 0.1:
			a.cd.text = str(int(ceil(cd)))
			a.panel.modulate = Color(0.5,0.5,0.55)
		else:
			a.cd.text = ""
			a.panel.modulate = Color(1,1,1)

func _toast(txt: String) -> void:
	if not h.has("toast"): return
	h.toast.text = txt
	h.toast.modulate = Color(1,1,1,1)
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(h.toast, "modulate:a", 0.0, 1.0)

func _floating_text(world: Vector3, txt: String, col: Color) -> void:
	if not is_instance_valid(player.cam): return
	if player.cam.is_position_behind(world): return
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0,0,0,0.9))
	l.add_theme_constant_override("outline_size", 5)
	l.position = player.cam.unproject_position(world)
	overlay.add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position", l.position + Vector2(0,-50), 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)

# ---------------- menu / pause / shop / result ----------------
func _build_menu() -> void:
	menu = CanvasLayer.new()
	menu.layer = 30
	add_child(menu)
	var bg := ColorRect.new()
	bg.color = Color(0.03,0.04,0.07,1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(bg)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.position = Vector2(-220,-180)
	v.custom_minimum_size.x = 440
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	menu.add_child(v)
	var title := _label(v, "LANEBREAK", 72, Color(0.6,0.85,1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := _label(v, "a lane shooter-MOBA · v0 vertical slice", 18, Color(0.7,0.7,0.8))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub2 := _label(v, "original working title · mechanics prototype · placeholder art", 13, Color(0.5,0.5,0.6))
	sub2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(Control.new())
	var play := Button.new()
	play.text = "▶  PLAY"
	play.custom_minimum_size = Vector2(240, 56)
	play.add_theme_font_size_override("font_size", 26)
	play.pressed.connect(func(): _start_match())
	var pc := CenterContainer.new(); pc.add_child(play); v.add_child(pc)
	var controls := _label(v, "WASD move · Mouse aim · LMB fire · R reload · Shift sprint · Space jump\n1/2/3 abilities · 4 ultimate · B shop · Esc pause", 14, Color(0.6,0.65,0.75))
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _show_menu() -> void:
	state = S.MENU
	menu.visible = true
	hud.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _unhandled_input(event: InputEvent) -> void:
	if demo: return
	if event.is_action_pressed("pause") and state in [S.PLAY, S.PAUSE]:
		_toggle_pause()
	if event.is_action_pressed("shop") and state in [S.PLAY, S.SHOP]:
		_toggle_shop()

func _toggle_pause() -> void:
	if state == S.PLAY:
		state = S.PAUSE
		get_tree().paused = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_shop_or_pause_panel("PAUSED", false)
	elif state == S.PAUSE:
		_close_panel()

func _toggle_shop() -> void:
	if state == S.PLAY:
		state = S.SHOP
		get_tree().paused = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_shop_or_pause_panel("CURIOSITY SHOP", true)
	elif state == S.SHOP:
		_close_panel()

var _panel: CanvasLayer

func _shop_or_pause_panel(title: String, is_shop: bool) -> void:
	_close_panel()
	_panel = CanvasLayer.new(); _panel.layer = 28; add_child(_panel)
	var bg := ColorRect.new(); bg.color = Color(0.02,0.03,0.06,0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT); _panel.add_child(bg)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.position = Vector2(-320, -230); v.custom_minimum_size = Vector2(640, 0)
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	var t := _label(v, title, 40, Color(0.8,0.7,1.0)); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if is_shop:
		var sl := _label(v, "✦ %d Souls — buy items to modify your stats" % player.souls, 18, Color(0.7,0.9,1.0))
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var grid := GridContainer.new(); grid.columns = 3; grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10)
		var gc := CenterContainer.new(); gc.add_child(grid); v.add_child(gc)
		for item in Data.ITEMS:
			grid.add_child(_shop_card(item))
	var cont := Button.new()
	cont.text = "Resume (B / Esc)"
	cont.custom_minimum_size = Vector2(200, 44)
	cont.pressed.connect(_close_panel)
	var cc := CenterContainer.new(); cc.add_child(cont); v.add_child(cc)

func _shop_card(item: Dictionary) -> Control:
	var owned := item in player.items_owned
	var p := Panel.new(); p.custom_minimum_size = Vector2(200, 120)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08,0.09,0.13,0.95)
	sb.border_color = Data.cat_color(item.cat); sb.set_border_width_all(2); sb.set_corner_radius_all(6)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new(); v.position = Vector2(8,6); v.custom_minimum_size = Vector2(184,0)
	p.add_child(v)
	_label(v, item.cat.to_upper(), 12, Data.cat_color(item.cat))
	_label(v, item.name, 17, Color(1,1,1))
	_label(v, item.blurb, 13, Color(0.75,0.78,0.85))
	var b := Button.new()
	b.text = ("OWNED" if owned else "Buy ✦%d" % item.cost)
	b.disabled = owned or player.souls < item.cost
	b.custom_minimum_size = Vector2(184, 30)
	b.pressed.connect(func():
		if player.buy_item(item):
			_toast("Bought %s" % item.name)
			_close_panel(); _shop_or_pause_panel("CURIOSITY SHOP", true))
	v.add_child(b)
	return p

func _close_panel() -> void:
	if _panel and is_instance_valid(_panel):
		_panel.queue_free()
		_panel = null
	if state in [S.PAUSE, S.SHOP]:
		state = S.PLAY
		get_tree().paused = false
		if not demo:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _show_result(win: bool) -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var cl := CanvasLayer.new(); cl.layer = 35; add_child(cl)
	var bg := ColorRect.new(); bg.color = Color(0.02,0.03,0.06,0.9); bg.set_anchors_preset(Control.PRESET_FULL_RECT); cl.add_child(bg)
	var v := VBoxContainer.new(); v.set_anchors_preset(Control.PRESET_CENTER); v.position = Vector2(-240,-120); v.custom_minimum_size.x = 480
	v.alignment = BoxContainer.ALIGNMENT_CENTER; cl.add_child(v)
	var t := _label(v, "VICTORY" if win else "DEFEAT", 72, Color(0.5,0.9,0.6) if win else Color(1,0.4,0.4))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var st := _label(v, "Souls: %d   ·   Creeps: %d (secured %d)   ·   Hero kills tracked" % [player.souls, creep_kills, secured], 18, Color(0.8,0.8,0.85))
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

# ---------------- demo autopilot ----------------
func _demo_step(delta: float) -> void:
	demo_t += delta
	if demo_t > 32.0:
		print("[demo] reached end, quitting")
		get_tree().quit()
		return
	var p := player
	if not p.alive:
		p.want_fire = false; p.want_move = Vector3.ZERO
		return
	# find nearest enemy + nearest orb
	var tgt = _nearest_enemy()
	var orb = _nearest_orb()
	var aim_node = orb if orb else tgt
	var aim_pos := Vector3.ZERO
	if orb:
		aim_pos = orb.global_position
	elif tgt:
		aim_pos = tgt.global_position + Vector3(0, 1.0, 0)
	# prefer the enemy Guardian when we are close and it is attackable (creeps pushing it)
	if is_instance_valid(red_guardian) and red_guardian.alive and not red_guardian._protected_from_hero() and p.global_position.distance_to(red_guardian.global_position) < 26.0:
		aim_node = red_guardian
		aim_pos = red_guardian.global_position + Vector3(0, 2.5, 0)
	elif is_instance_valid(red_walker) and red_walker.alive and not red_walker._protected_from_hero() and not (is_instance_valid(red_guardian) and red_guardian.alive) and p.global_position.distance_to(red_walker.global_position) < 26.0:
		aim_node = red_walker
		aim_pos = red_walker.global_position + Vector3(0, 3.0, 0)
	if aim_node:
		var pivot := p.global_position + Vector3(0, 1.5, 0)
		var dir := (aim_pos - pivot)
		var horiz := Vector2(dir.x, dir.z).length()
		var yaw := atan2(-dir.x, -dir.z)
		var pitch := -atan2(dir.y, max(0.1,horiz))
		p.set_look(yaw, clampf(pitch, -1.2, 0.5))
		var d := p.global_position.distance_to(aim_pos)
		p.want_fire = d < p.gun_range
	else:
		p.want_fire = false

	# movement: advance steadily down lane centre toward the enemy towers
	var push_z: float = clampf(20.0 - demo_t*0.95, -8.0, 20.0)
	var dest := Vector3(0, 0, push_z)
	if tgt and tgt.is_in_group("hero") and p.global_position.distance_to(tgt.global_position) < 9.0:
		dest = p.global_position + (p.global_position - tgt.global_position).normalized()*5.0
	var mv := dest - p.global_position
	mv.y = 0
	if mv.length() < 0.6:
		p.want_move = Vector3.ZERO
	else:
		p.want_move = mv.normalized()

	# scripted beats
	if demo_t > 7 and demo_phase == 0:
		demo_phase = 1; p.try_ability(0)                 # Emberdash
	elif demo_t > 11 and demo_phase == 1:
		demo_phase = 2; p.try_ability(1)                 # Cinderbloom
	elif demo_t > 15 and demo_phase == 2:
		demo_phase = 3
		# buy a few items to show the shop effect
		for id in ["w1","v1","s1"]:
			for it in Data.ITEMS:
				if it.id == id: player.buy_item(it)
		_toast("Shopped: Scrapshot + Ironhide + Hexfocus")
	elif demo_t > 19 and demo_phase == 3:
		demo_phase = 4; p.try_ability(2)                 # Ashward
	elif demo_t > 26 and demo_phase == 4:
		demo_phase = 5; p.try_ability(3)                 # Pyreclaim ult
	elif demo_t > 33 and demo_phase == 5:
		demo_phase = 6; p.try_ability(0)
	elif demo_t > 40 and demo_phase == 6:
		demo_phase = 7; p.try_ability(1)
	# reload when empty handled in player; force occasional reload
	if p.ammo == 0 and not p._reloading:
		p.start_reload()
	# periodic log
	_last_log += delta
	if _last_log > 2.0:
		_last_log = 0.0
		print("[demo] t=%.1f phase=%d souls=%d hp=%.0f kills=%d pos_z=%.1f bot_hp=%.0f" % [demo_t, demo_phase, p.souls, p.hp, creep_kills, p.global_position.z, bot.hp if is_instance_valid(bot) else -1])

func _nearest_enemy():
	var best = null; var bd := 70.0
	for g in ["creep","hero","tower"]:
		for u in get_tree().get_nodes_in_group(g):
			if not is_instance_valid(u) or u.get("team") == Data.BLUE or not u.get("alive"): continue
			# skip protected towers for aiming until exposed/creeps present
			var d := player.global_position.distance_to(u.global_position)
			if d < bd: bd = d; best = u
	return best

func _nearest_orb():
	var best = null; var bd := 32.0
	for o in get_tree().get_nodes_in_group("orb"):
		if not is_instance_valid(o): continue
		var d := player.global_position.distance_to(o.global_position)
		if d < bd: bd = d; best = o
	return best
