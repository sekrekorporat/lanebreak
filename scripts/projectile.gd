extends Node3D
# LANEBREAK — generic projectile (ability bombs + ranged grunt/bot shots).

var vel := Vector3.ZERO
var team := 0
var by_player := false   # spawned by the player: its damage numbers are shown
var gravity := 0.0
var damage := 0.0
var _life := 4.0
var color := Color(1,1,1)
var on_impact: Callable = Callable()
# round 10 SIDE A 1: where the shooter stood when it fired. setup() stores the fire point (the muzzle, <= 1.5 m from the
# owner); a hero's own spawn code overwrites it with its exact position right after setup(). A direct hit on an
# objective goes through hero_damage(src_pos), so a shot fired from inside the Keystone ring counts even when the
# shooter has stepped out before it lands (spec 10 case E). Grunt shots at objectives carry 0 damage (creep.gd).
var src_pos := Vector3.INF
var trail := false        # round 5 (spec SIDE A 1b): Cinderbloom's lobbed ember leaves an ember trail (ability_fx dots)
var _trail_k := 0
var _mesh: MeshInstance3D
var _started := false
# round 5 (QA 4 bug 6): every spawner calls add_child() BEFORE setup(), so _ready() used to build the ball in the
# default white. The colour is now applied in setup() as well, and a short streak in the same colour trails the ball
# along its flight (stretched cone, 1.6 m, fading to the tail), so an enemy shot reads as a red/blue bolt, not a ball.
var _mat: StandardMaterial3D
var _light: OmniLight3D
var _streak: MeshInstance3D
var _streak_mat: StandardMaterial3D
const STREAK_LEN := 1.6

func setup(pos: Vector3, dir: Vector3, t: int, dmg: float, speed: float, col: Color, arc := false) -> void:
	global_position = pos
	src_pos = pos
	team = t
	damage = dmg
	color = col
	vel = dir.normalized() * speed
	gravity = 18.0 if arc else 0.0
	if arc:
		vel += Vector3.UP * 6.0
	_started = true
	# round 10 SIDE A 1 item 5 (NET-READY rule 3): every projectile has a net_id from the moment it is set up
	if NetIds.id_of(self) == 0: NetIds.register(self, "projectile")
	_apply_color()
	_orient_streak()

# saturated core colour: plain team colours at energy 2 read white after the tonemap (ability_fx._hot probe)
func _core(c: Color) -> Color:
	return Color.from_hsv(c.h, maxf(c.s, 0.75), 1.0) if c.s > 0.15 else c

func _apply_color() -> void:
	if _mat == null: return
	var c := _core(color)
	var enemy := team != Data.BLUE   # the player is always Data.BLUE
	if enemy:
		# round 7 (spec SIDE A 2 item 5): an enemy ball's core is its TEAM colour, not a near-white tint: unshaded albedo
		# + emission added up to ~2.3 x a light colour and blew out (V5 white 0.043). Now red at ~1.45 x (reads red).
		c = _core(Data.team_color(team))
	_mat.albedo_color = c * 0.55 if enemy else c
	_mat.emission = c
	_mat.emission_energy_multiplier = 0.9 if enemy else (1.3 if color.s > 0.15 else 2.0)
	_light.light_color = c
	_streak_mat.albedo_color = Color(c.r, c.g, c.b, 0.75)
	_streak_mat.emission = c

func _orient_streak() -> void:
	if _streak == null or vel.length() < 0.5: return
	var d := vel.normalized()
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	# CylinderMesh axis = local Y; point it backwards along the flight, centred half a streak behind the ball
	var y := -d
	var x := up.cross(y).normalized()
	var z := x.cross(y).normalized()
	_streak.basis = Basis(x, y, z)
	_streak.position = Vector3.ZERO
	_streak.global_position = global_position - d * STREAK_LEN * 0.5

func _ready() -> void:
	_mesh = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.28
	s.height = 0.56
	_mesh.mesh = s
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.0
	_mesh.material_override = m
	_mat = m
	add_child(_mesh)
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 4.0
	light.light_energy = 1.4
	add_child(light)
	_light = light
	_streak = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0          # tail end (local +Y = backwards along the flight)
	cm.bottom_radius = 0.2
	cm.height = STREAK_LEN
	cm.radial_segments = 8
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	_streak.mesh = cm
	_streak_mat = StandardMaterial3D.new()
	_streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_streak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_streak_mat.emission_enabled = true
	_streak_mat.emission_energy_multiplier = 1.0
	_streak.material_override = _streak_mat
	_streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_streak)
	_apply_color()

func _physics_process(delta: float) -> void:
	if not _started:
		return
	_life -= delta
	if _life <= 0.0:
		_impact(global_position)
		return
	vel.y -= gravity * delta
	if trail:
		_trail_k += 1
		if _trail_k % 2 == 0:
			preload("res://scripts/ability_fx.gd")._trail_dot(get_tree().current_scene, global_position, color)
	var from := global_position
	var to := from + vel * delta
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
	var hit := sp.intersect_ray(q)
	if hit:
		var col = hit.collider
		if col and col.is_in_group("unit") and col.get("team") == team:
			# pass through friendlies
			global_position = to
			return
		if col and col.has_method("take_damage") and col.get("team") != team and damage > 0.0:
			Juice.by_player = by_player
			if col.has_method("hero_damage") and src_pos != Vector3.INF:
				col.hero_damage(damage, team, src_pos, false, hit.position)
			else:
				col.take_damage(damage, team, false, hit.position)
			Juice.by_player = false
		_impact(hit.position)
		return
	global_position = to
	if gravity > 0.0: _orient_streak()

func _impact(pos: Vector3) -> void:
	if on_impact.is_valid():
		on_impact.call(pos)
	queue_free()
