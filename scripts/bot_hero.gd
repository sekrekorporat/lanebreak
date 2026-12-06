extends CharacterBody3D
class_name BotHero
# LANEBREAK — hero bot (ally or enemy). Plays one lane: pushes behind its grunts, fights heroes and
# grunts, sieges objectives when they are open, retreats to base when low and comes back healed, respawns.
# Round 5 (spec MAIN 2, MUST 3; real game: bot heroes in the IGN bot match buy items as they earn, use all four
# abilities, dash to chase and to escape, back off when low): bots earn shards from the same events as the player
# (Data.SHARD_*), buy items by a per-hero build order (Data.BOT_BUILDS) with the same effect keys, unlock abilities at
# 0 / 400 / 900 / 1800 shards earned after the start grant (Data.UNLOCK_AT), cast the whole kit through
# ability_fx.cast() (SIDE A's effects + voices), stamina-dash to chase, escape and dodge. The old per-minute
# "scale" (stand-in for buying) is gone.

const WORLD := 1
const UNIT := 2

var team := 1
var lane := 0
var lane_x := 0.0
var hero_id := "vess"
var hp := 700.0
var max_hp := 700.0
var alive := true
var speed := 6.4
var atk_range := 26.0
var atk_dmg := 30.0
var atk_cd := 0.45
var _atk_t := 0.0
var _ability_t := 3.0
var _ult_t := 40.0
var home := Vector3.ZERO
var _respawn_t := 0.0
var _bar: OverheadBar
var model: CharModel
var hero_name := ""
var kills := 0
var deaths := 0
var shards := 0
var shards_earned := 0  # after the start grant (unlocks)
var items_owned: Array = []          # item ids, in buy order
var level_t := 0.0      # minutes in match (respawn time)
var net_id := 0
# item stats (same keys as player.apply_items)
var base_max_hp := 700.0
var base_speed := 6.4
var base_atk_cd := 0.45
var gun_pct := 0.0
var fire_pct := 0.0
var arcane := 1.0
var cdr := 0.0
var dmg_red := 0.0
var regen := 5.0
var stamina_max := 3
# kit
const FX_PATH := "res://scripts/ability_fx.gd"
const AB_IDS := {"vess": ["emberdash", "cinderbloom", "ashward", "pyreclaim"], "sable": ["arcstep", "chainspark", "capacitor", "thunderhead"]}
var ab_cd := [0.0, 0.0, 0.0, 0.0]
var casts := [0, 0, 0, 0]
var dashes := 0
var retreats := 0
var stamina := 3.0
var shield := 0.0
var _speed_buff_t := 0.0
var _capacitor_t := 0.0
var _move_t := 0.0                   # dash / ability movement time left
var _move_v := Vector3.ZERO
var _dodge_t := 0.0                  # next sideways dodge allowed
var _dash_gap := 0.0                 # min gap between two stamina dashes
var _retreating := false
var _cast_t := 0.0                   # casting / ability movement (not "stuck")
var _stuck_pos := Vector3.ZERO
var _stuck_t := 0.0
var _idle_t := 0.0
var _fx = null
var spawn_safe_t := 0.0              # round 7 MAIN 1a item 3: 3 s respawn protection, ended by its own shot / cast
# round 9 (SIDE A 1 item 4, NET-READY rule 1, William msg 38597): the bot's BRAIN (the decision code in
# _physics_process) writes one HeroCommand per tick into `cmd` (move, look yaw, FIRE / DASH / AB1-4 bits; cast targets
# and points in the command's server-local fields) and the BODY (_apply_command: look, abilities, dash, fire, movement)
# reads only `cmd`, the same command shape the player's hero consumes. Behaviour is unchanged: an order the old code
# carried out at once is now carried out by the body later in the same tick, and the brain's same-tick guards read
# the orders already given (_move_free, _dash_free, _ready_ab). Round 10: bots become a Hero with a bot brain.
var cmd: HeroCommand = HeroCommand.new()
var _prev_buttons := 0
var _acted_move := false             # brain: an order that moves the body this tick (dash, Emberdash) was given
var _dash_world := Vector3.ZERO      # brain: world direction of this tick's dash order
var cmd_tick := 0

# round 11 MAIN 1 push call (main.gd _push_tick): lane is the lane the bot plays now; home_lane its own
var home_lane := 0
var push_lane := -1
var push_cd := 0.0
var push_nowave := 0.0

func setup(t: int, ln: int, hid: String) -> void:
	team = t
	lane = ln
	home_lane = ln
	lane_x = Data.lane_x(ln, 0.0)    # round 10: bowed lanes; per-z x comes from Data.lane_x(lane, z)
	hero_id = hid
	var k := Data.hero(hid)
	hero_name = "%s, %s" % [k.name, k.title]
	max_hp = k.max_health + 60.0
	hp = max_hp
	speed = k.move_speed - 0.4
	if hid == "sable":
		atk_dmg = 40.0; atk_cd = 0.75; atk_range = 34.0
	else:
		atk_dmg = 22.0; atk_cd = 0.32; atk_range = 22.0
	base_max_hp = max_hp; base_speed = speed; base_atk_cd = atk_cd
	stamina = float(stamina_max)

func _ready() -> void:
	add_to_group("unit")
	add_to_group("hero")
	add_to_group("bot")
	collision_layer = UNIT
	collision_mask = WORLD
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new(); cap.radius = 0.45; cap.height = 1.85
	cs.shape = cap; cs.position.y = 0.925
	add_child(cs)
	var k := Data.hero(hero_id)
	model = CharModel.new()
	add_child(model)
	# round 3: clothed CC0 body + code-built gun (char_model.gd build_hero); team mark on the shoulders
	model.build_hero(hero_id, Data.team_color(team), Color("#4FB3FF") if team == Data.BLUE else Color("#FF6658"))
	_build_bar()
	if ResourceLoader.exists(FX_PATH):
		_fx = load(FX_PATH)
	net_id = NetIds.register(self, "hero")

func _build_bar() -> void:
	_bar = OverheadBar.make(self, 2.3, 96.0, 9.0, Data.team_color(team), 80.0)

func _update_bar() -> void:
	if _bar:
		_bar.set_ratio(hp / max_hp)

func _main():
	return get_node_or_null("/root/Main")

var _gt := 0.0   # game time (round 3: the strafe read the wall clock, so no two demo runs matched)

# ---------------- shards, items, unlocks (round 5 MAIN 2) ----------------
func grant_start(v: int) -> void:
	shards += v                      # the start grant does not count toward unlocks

func add_shards(v: int) -> void:
	shards += v
	shards_earned += v

func ability_unlocked(i: int) -> bool:
	return shards_earned >= Data.UNLOCK_AT[i]

# round 6 MAIN 1b item 1: bots spend the start grant no earlier than 0:45 of match time (QA 5: a bot with an item at
# 0:02 against a player with none)
const FIRST_BUY_AT := 45.0
func _try_buy() -> void:
	var mm = _main()
	if mm and float(mm.get("match_time")) < FIRST_BUY_AT: return
	var order: Array = Data.BOT_BUILDS.get(hero_id, [])
	for id in order:
		if id in items_owned: continue
		var it: Dictionary = Data.item(id)
		if it.is_empty(): continue
		if items_owned.size() >= Data.MAX_ITEMS or shards < int(it.cost): return
		shards -= int(it.cost)
		items_owned.append(id)
		_apply_items()
		return                         # one item per call, next one in order only (no skipping ahead)

func _apply_items() -> void:
	var hp_add := 0.0; var ms := 0.0; var st := 0
	gun_pct = 0.0; fire_pct = 0.0; cdr = 0.0; dmg_red = 0.0
	arcane = 1.0
	regen = 5.0
	for id in items_owned:
		var e: Dictionary = Data.item(id).get("effect", {})
		gun_pct += e.get("gun_damage_pct", 0.0)
		fire_pct += e.get("fire_rate_pct", 0.0)
		hp_add += e.get("max_health_add", 0.0)
		regen += e.get("regen_add", 0.0)
		arcane += e.get("arcane_pct", 0.0)
		cdr += e.get("cdr", 0.0)
		dmg_red += e.get("damage_reduction", 0.0)
		ms += e.get("move_speed_add", 0.0)
		st += int(e.get("stamina_add", 0))
	cdr = minf(cdr, 0.5)
	var inv_hp := 0.0
	if Data.has_method("invest_bonus"):   # round 6 SIDE A 1 item 4: spending bonus per category, as the player
		var sp: Dictionary = Data.spent_by_cat(items_owned)
		gun_pct += Data.invest_bonus("Weapon", sp.Weapon)
		arcane += Data.invest_bonus("Arcana", sp.Arcana)
		inv_hp = Data.invest_bonus("Vigor", sp.Vigor)
	# round 11 MAIN 3 (QA 10 S2 1): idol buffs survive purchases, same formula as the player's (weapon x1.03, health +30,
	# arcane +0.04, move x1.015 per idol)
	var ib: Dictionary = get_meta("idol_buffs", {})
	var n_w := int(ib.get("weapon", 0)); var n_h := int(ib.get("health", 0)); var n_a := int(ib.get("arcane", 0)); var n_m := int(ib.get("move", 0))
	gun_pct = (1.0 + gun_pct) * pow(1.03, n_w) - 1.0
	arcane += 0.04 * n_a
	hp_add += 30.0 * n_h
	var new_max := (base_max_hp + hp_add) * (1.0 + inv_hp)
	if new_max > max_hp: hp += new_max - max_hp
	max_hp = new_max
	hp = minf(hp, max_hp)
	speed = (base_speed + ms) * pow(1.015, n_m)
	stamina_max = 3 + st
	atk_cd = base_atk_cd / (1.0 + fire_pct)
	_update_bar()

# ---------------- scan ----------------
var _hero_tgt = null          # nearest living enemy hero
var _hero_d := 999.0
var _grunts_near := 0         # enemy grunts within 16 m

func _scan() -> void:
	_hero_tgt = null; _hero_d = 999.0; _grunts_near = 0
	var m = _main()
	for u in _grp("hero"):
		if not is_instance_valid(u) or u == self or u.get("team") == team or u.get("alive") == false: continue
		if m and m.in_spawn_zone(u.team, u.global_position): continue   # round 7 MAIN 1a item 1: a hero in its own spawn is off limits
		var d := global_position.distance_to(u.global_position)
		if d < _hero_d: _hero_d = d; _hero_tgt = u
	for c in _grp("creep"):
		if is_instance_valid(c) and c.get("alive") != false and c.get("team") != team and c.get("team") != Data.NEUTRAL \
				and global_position.distance_to(c.global_position) < 16.0:
			_grunts_near += 1

func _ready_ab(i: int) -> bool:
	return ab_cd[i] <= 0.0 and ability_unlocked(i) and not cmd.held(HeroCommand.AB[i])

# brain guards: the old code read _move_t / _dash_gap right after an order had changed them
func _move_free() -> bool:
	return _move_t <= 0.0 and not _acted_move

func _dash_free() -> bool:
	return _dash_gap <= 0.0 and not cmd.held(HeroCommand.DASH)

func _cmd_right() -> Vector3:
	return Vector3(cos(cmd.yaw), 0.0, -sin(cmd.yaw))   # = global_basis.x once the body has turned to cmd.yaw

# ---- brain orders (write the command; nothing moves, shoots or casts here) ----
func _order_cast(i: int, tgt, to: Vector3) -> void:
	cmd.press(HeroCommand.AB[i])
	cmd.ab_target[i] = tgt
	cmd.ab_point[i] = to
	if i == 0 and hero_id != "sable": _acted_move = true    # Emberdash moves the body (Arc Step blinks instead)

func _order_dash(dir: Vector3) -> void:
	dir.y = 0
	if dir.length() < 0.1 or stamina < 1.0: return
	cmd.press(HeroCommand.DASH)
	_dash_world = dir.normalized()
	_acted_move = true

func _order_fire(tgt) -> void:
	cmd.press(HeroCommand.FIRE)
	cmd.target = tgt

func _order_look(p: Vector3) -> void:
	var f := p - global_position; f.y = 0
	if f.length() > 0.05:
		cmd.yaw = atan2(-f.x, -f.z)    # model faces -Z
		# where the gun points (char_model aim, presentation): the target's chest, or 15 m ahead when just walking
		_aim_at = (p + Vector3(0, 1.2, 0)) if f.length() > 4.0 else (global_position + f.normalized() * 15.0 + Vector3(0, 1.3, 0))

# ---- body: carries out this tick's command (the only place the bot turns, casts, dashes, shoots or walks) ----
func _apply_command(c: HeroCommand, delta: float) -> Vector3:
	var pressed: int = c.buttons & ~_prev_buttons
	_prev_buttons = c.buttons
	rotation.y = c.yaw
	for i in 4:
		if (pressed & HeroCommand.AB[i]) != 0:
			_cast(i, c.ab_target[i], c.ab_point[i])
	if (pressed & HeroCommand.DASH) != 0:
		_dash(c.move_world())
	if c.held(HeroCommand.FIRE) and _atk_t <= 0.0 and c.target != null and is_instance_valid(c.target):
		_shoot(c.target)
	var sp := speed * (1.4 if _speed_buff_t > 0.0 else 1.0)
	var want := Vector3.ZERO
	if _move_t > 0.0:
		_move_t -= delta
		velocity.x = _move_v.x; velocity.z = _move_v.z
	else:
		var w := c.move_world()
		if w.length() > 0.01:
			want = w.normalized()
			velocity.x = want.x * sp; velocity.z = want.z * sp
		else:
			velocity.x = move_toward(velocity.x, 0, 30 * delta)
			velocity.z = move_toward(velocity.z, 0, 30 * delta)
	if not is_on_floor(): velocity.y -= 24 * delta
	else: velocity.y = max(velocity.y, 0)
	move_and_slide()
	return want

# retreat threshold (spec MAIN 2 item 4 says 30 %; 40 % in v1.5: at 30 % the outnumbered Hollow bots died 11-13
# times in 15 min against the demo hero + a bot, spec band 1-10)
const RETREAT_AT := 0.40
const REJOIN_HP := 0.85        # round 7 MAIN 2 item 1
const OWN_BASE_R := 18.0       # round 7 MAIN 2 item 2: "inside the own base" = within 18 m of the own spawn
var _rejoin := false
func _supported() -> bool:
	for c in _grp("creep"):
		if is_instance_valid(c) and c.get("team") == team and c.get("alive") != false and global_position.distance_to(c.global_position) < 12.0:
			return true
	for t in _grp("tower"):
		if is_instance_valid(t) and t.team == team and t.alive and global_position.distance_to(t.global_position) < 20.0:
			return true
	return false

# round 6 MAIN 1b item 1 [design]: damage a bot deals TO A HERO (gun and abilities) is x0.65 at 0:00, linear to x1.0 at
# 4:00 (grunts and objectives take full damage, so the lane pace does not change). Real game: the easy bots of the
# reference match never killed the player in the first two minutes.
const RAMP_LOW := 0.65
const RAMP_UNTIL := 240.0
static func hero_dmg_factor(mt: float) -> float:
	return lerpf(RAMP_LOW, 1.0, clampf(mt / RAMP_UNTIL, 0.0, 1.0))

func _ramp() -> float:
	var mm = _main()
	return hero_dmg_factor(float(mm.get("match_time")) if mm else 999.0)

# round 6 MAIN 1b item 2: [idle] = seconds a bot with > 60 % health stood within 6 m of its spawn for more than 3 s
var idle_total := 0.0
var _idle_run := 0.0
# round 7 MAIN 2 item 3: a second in which the bot fired or an enemy was within 30 m is not idle
func _idle_tick(delta: float, busy := false) -> void:
	if alive and not busy and not _retreating and hp > max_hp * 0.60 and global_position.distance_to(home) < 6.0:
		_idle_run += delta
	else:
		if _idle_run > 3.0: idle_total += _idle_run
		_idle_run = 0.0

func idle_seconds() -> float:
	return idle_total + (_idle_run if _idle_run > 3.0 else 0.0)

func _physics_process(delta: float) -> void:
	_gt += delta
	if not alive:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			respawn()
		return
	if spawn_safe_t > 0.0: spawn_safe_t = maxf(0.0, spawn_safe_t - delta)
	level_t += delta / 60.0
	var at_base := global_position.distance_to(home) < 9.0
	if hp < max_hp:
		hp = min(max_hp, hp + (regen + (max_hp * 0.10 if at_base else 0.0)) * delta)   # base heals 10 %/s (real game: the base heals fast)
		_update_bar()
	if _atk_t > 0.0: _atk_t -= delta
	for i in 4:
		if ab_cd[i] > 0.0: ab_cd[i] -= delta
	if stamina < stamina_max: stamina = minf(float(stamina_max), stamina + delta / 4.5)   # player STAMINA_REGEN
	if _speed_buff_t > 0.0: _speed_buff_t -= delta
	if _capacitor_t > 0.0: _capacitor_t -= delta
	if _dodge_t > 0.0: _dodge_t -= delta
	if _dash_gap > 0.0: _dash_gap -= delta
	if _cast_t > 0.0: _cast_t -= delta
	if at_base and shards > 0: _try_buy()
	elif shards >= 800: _try_buy()      # buys as it earns (same shop rule as the player: no shop zone)
	# --- brain: a fresh command for this tick (look stays where the body faces unless an order turns it) ---
	cmd_tick += 1
	cmd = HeroCommand.new()
	cmd.tick = cmd_tick
	cmd.yaw = rotation.y
	_acted_move = false
	_dash_world = Vector3.ZERO
	_scan()
	# retreat below 30 %, back when healed to 90 % (spec MAIN 2 item 4)
	var ring_atk = _ring_attack()       # round 10 MAIN 2 item 3: attackers in the enemy phase-2 ring stay until 25 %
	if not _retreating and hp < max_hp * (RING_LEAVE if ring_atk else RETREAT_AT):
		_retreating = true; retreats += 1
		if ring_atk: _ring_left()
		ring_atk = null
	if _retreating and hp >= max_hp * 0.90:
		_retreating = false; _rejoin = true
	# round 7 MAIN 2 item 1: back from a retreat, a bot fights again only with hp >= 85 % AND support (an own grunt
	# within 12 m or an own standing objective within 20 m); below 85 % before that it goes back to heal
	if _rejoin and not _retreating and hp < max_hp * REJOIN_HP:
		_retreating = true
	var tgt = _find_target()
	var hold_off := false
	if _rejoin and not _retreating:
		if _supported(): _rejoin = false
		else: hold_off = tgt != null
	# round 7 MAIN 2 item 2: no target -> stand 8 m behind the own lane front (3 m when there is something to fight)
	var dest := _push_point(3.0 if tgt else 8.0)
	# round 10 MAIN 2 item 5 lever (b): answering a defence call -> stand 4 m behind the called objective until it has
	# had 8 s without hero damage (main.gd _defence_tick picks the bot)
	if defend_tw != null:
		if not is_instance_valid(defend_tw) or not defend_tw.alive or _retreating or _mtime() - float(defend_tw.last_hero_hit_t) > 8.0:
			defend_tw = null
		else:
			var fz := -1.0 if team == Data.BLUE else 1.0
			dest = defend_tw.global_position - Vector3(0, 0, fz * 4.0) + Vector3(_side() * 0.6, 0, 0)
			hold_off = false
	# round 8 MAIN 2 item 4: the own Keystone in phase 2 with enemies near it -> defenders above 40 % hp hold its ring
	var ring_ks = _ring_duty()
	if ring_ks:
		dest = ring_ks.global_position + Vector3(_side() * 1.6, 0, (-5.0 if team == Data.BLUE else 5.0))
		ring_atk = null
	if ring_atk:
		dest = _ring_stand(ring_atk)
		var defs: Array = []
		for hh in _grp("hero"):
			if is_instance_valid(hh) and hh.get("team") == 1 - team and hh.get("alive") != false and ring_atk.in_ring(hh.global_position):
				defs.append(hh)
		if defs.size() >= 2:     # 2+ defenders block the damage: the one with the least hp first
			defs.sort_custom(func(a, b): return float(a.hp) < float(b.hp))
			tgt = defs[0]
		elif ring_atk.in_ring(global_position) and (tgt == null or not (tgt.is_in_group("hero") and global_position.distance_to(tgt.global_position) < atk_range)):
			tgt = ring_atk       # inside the ring with no defender in reach: shoot the Keystone
		hold_off = false
		if ring_atk.in_ring(global_position) and not _ring_logged:
			_ring_logged = true
			ring_ins += 1
			print("[siege] ring_in team=%s hero=%s t=%.1f" % [Data.team_name(team), hero_name, _mtime()])
		elif not ring_atk.in_ring(global_position):
			_ring_logged = false
	var firing := false
	var aimed_hero = _hero_tgt if _hero_tgt and _hero_d < 30.0 else null
	if _retreating:
		dest = _retreat_point()
		# escape (spec: own hp <= 35 % and an enemy hero within 15 m)
		if _hero_tgt and _hero_d < 15.0:
			var away: Vector3 = global_position - _hero_tgt.global_position; away.y = 0
			if _ready_ab(0): _order_cast(0, _hero_tgt, global_position + away.normalized() * 10.0)
			elif stamina >= 1.0 and _dash_free(): _order_dash(away)
		if tgt and global_position.distance_to(tgt.global_position) <= atk_range:
			if _atk_t <= 0.0: _order_fire(tgt)
			firing = true
	elif hold_off:
		# walk back to the lane (dest = push point); shoot what is in reach on the way, never chase it
		if global_position.distance_to(tgt.global_position) <= atk_range:
			_order_look(tgt.global_position)
			if _atk_t <= 0.0: _order_fire(tgt)
			firing = true
	elif tgt:
		var d := global_position.distance_to(tgt.global_position)
		var siege = _siege_target()
		# with the wave at an open objective and no hero near, hit the objective (spec MAIN 2 item 6); an open Keystone
		# is hit unless an enemy hero is within 18 m (round 6 MAIN 1a item 2: bots finish the match)
		if siege and _hero_d > 18.0 and (_grunts_near < 3 or siege.kind == "Keystone"):
			tgt = siege; d = global_position.distance_to(siege.global_position)
		_order_look(tgt.global_position)
		if d <= atk_range:
			firing = true
			if _atk_t <= 0.0:
				_order_fire(tgt)
			var keep := 14.0 if hero_id == "sable" else 8.0
			if d < keep:
				dest = global_position + (global_position - tgt.global_position).normalized() * 5.0
			else:
				dest = tgt.global_position
			dest += _cmd_right() * sin(_gt * 1.5 + lane) * 3.0
		_use_kit(tgt, d)
	else:
		var obj = _siege_target()
		if obj:
			_order_look(obj.global_position)
			firing = true
			if _atk_t <= 0.0:
				_order_fire(obj)
	var ring_hold = ring_ks if ring_ks else ring_atk
	if ring_hold:   # stay inside the ring while fighting (8 m of the 10 m)
		var off: Vector3 = dest - ring_hold.global_position; off.y = 0
		if off.length() > 8.0: dest = ring_hold.global_position + off.normalized() * 8.0
	# round 7 MAIN 2 item 2: with nothing to fight, never wait inside the own base while the enemy Keystone is open
	var mb = _main()
	if mb and not _retreating and ring_ks == null and tgt == null and not firing and float(mb.ks_unlocked_at.get(1 - team, -1.0)) >= 0.0 \
			and Vector2(dest.x - home.x, dest.z - home.z).length() < OWN_BASE_R:
		var oz: float = home.z + (-1.0 if team == Data.BLUE else 1.0) * (OWN_BASE_R + 2.0)
		dest = Vector3(Data.lane_x(lane, oz), 0, oz)
	# round 7 MAIN 1a item 1: never path into an enemy spawn zone; inside one, leave at once
	var mz = _main()
	if mz and mz.has_method("spawn_zone_clamp"):
		var foe := 1 - team
		if mz.in_spawn_zone(foe, global_position):
			dest = mz.spawn_zone_clamp(foe, global_position, 2.5)
		else:
			dest = mz.spawn_zone_clamp(foe, dest)
	# travel: far from where it wants to be and nothing to fight -> mobility ability / dash toward it
	var far: float = Vector2(dest.x - global_position.x, dest.z - global_position.z).length()
	if not firing and far > 30.0 and _move_free():
		var to := dest - global_position; to.y = 0
		if _ready_ab(0) and not _retreating and _hero_d > 25.0: _order_cast(0, null, global_position + to.normalized() * 10.0)
		elif stamina >= stamina_max - 0.01 and _dash_free(): _order_dash(to)
	# dodge: an enemy hero within 20 m aims at us -> sideways dash, at most every 3 s, chance from Data.rng
	if _hero_tgt and _hero_d < 20.0 and _dodge_t <= 0.0 and stamina >= 1.0 and _move_free():
		var fwd: Vector3 = -_hero_tgt.global_basis.z; fwd.y = 0
		var to_me: Vector3 = global_position - _hero_tgt.global_position; to_me.y = 0
		if fwd.length() > 0.1 and to_me.length() > 0.1 and fwd.normalized().dot(to_me.normalized()) > 0.97:
			_dodge_t = 3.0
			if Data.rng.randf() < 0.35:
				var side: Vector3 = _cmd_right() * (1.0 if Data.rng.randf() < 0.5 else -1.0)
				_order_dash(side)
	# move order (the body keeps a dash / Emberdash going on its own)
	if _move_free():
		var dir := (dest - global_position)
		dir.y = 0
		if dir.length() > 1.0:
			dir = dir.normalized()
			if not firing: _order_look(global_position + dir)
			cmd.set_move_world(dir)          # relative to the final look of this tick
	elif cmd.held(HeroCommand.DASH):
		cmd.set_move_world(_dash_world)      # a dash goes along the move, as for the player
	# --- body ---
	var sp := speed * (1.4 if _speed_buff_t > 0.0 else 1.0)
	var want := _apply_command(cmd, delta)
	_idle_tick(delta, firing or tgt != null or _hero_d < 30.0)
	_unblock(delta, want, sp)
	_stuck_check(delta, at_base, tgt, firing, dest)
	_unstick_check(delta, at_base, firing, dest, sp)
	_behind_check(delta)
	if model:
		model.aim_target = _aim_at if _aim_at != Vector3.ZERO else global_position - global_basis.z * 15.0 + Vector3(0, 1.3, 0)
		model.aim_on = true
		model.locomotion(Vector2(velocity.x, velocity.z).length(), is_on_floor(), false, sp + 1.0, firing)

# round 5: a bot walking straight into a wall, a pillar or a crowd (velocity after the slide < 25 % of what it asked for
# for 0.5 s) steps sideways for 0.9 s, first toward its lane's centre line, then alternating. No randomness.
var _block_t := 0.0
var detours := 0
var _detour_side := 1.0
func _unblock(delta: float, want: Vector3, sp: float) -> void:
	if want == Vector3.ZERO or _move_t > 0.0:
		_block_t = 0.0
		return
	if Vector2(velocity.x, velocity.z).length() >= sp * 0.25:
		_block_t = 0.0
		return
	_block_t += delta
	if _block_t < 0.5: return
	_block_t = 0.0
	var side := Vector3(-want.z, 0, want.x)
	var to_lane := -Data.lane_offset(lane, global_position)
	var sgn := _detour_side
	if absf(to_lane) > 1.0 and absf(side.x) > 0.2: sgn = signf(side.x * to_lane)
	_detour_side = -_detour_side
	_move_v = (side * sgn * 0.85 - want * 0.5).normalized() * sp
	_move_t = 0.9
	detours += 1

# round 8 MAIN 4 item 3: a bot that moved < 1 m in 4 s while it has somewhere to go (> 2 m away) side-steps 3 m and
# re-paths (QA 7: bots stuck in lane 1 at x 5-15, z 6-21 of the old map). Logged as [bot] unstick.
var _un_pos := Vector3.ZERO
var _un_t := 0.0
var unsticks := 0
func _unstick_check(delta: float, at_base: bool, firing: bool, dest: Vector3, sp: float) -> void:
	_un_t += delta
	if _un_t < 4.0: return
	var moved := global_position.distance_to(_un_pos)
	var far := Vector2(dest.x - global_position.x, dest.z - global_position.z).length()
	var mo = _main()
	var over: bool = mo != null and mo.has_method("match_over") and mo.match_over()
	if alive and not over and moved < 1.0 and far > 2.0 and not firing and _cast_t <= 0.0 and not at_base:
		var to := Vector3(dest.x - global_position.x, 0, dest.z - global_position.z).normalized()
		var side := Vector3(-to.z, 0, to.x) * _detour_side
		_detour_side = -_detour_side
		_move_v = side * maxf(sp, 6.0)
		_move_t = 3.0 / maxf(sp, 6.0)
		unsticks += 1
		print("[bot] unstick t=%.1f %s (%s, lane %d) pos=(%.1f,%.1f) moved %.2f m in 4 s, dest=(%.1f,%.1f)" % [mo.match_time if mo else _gt, hero_id, Data.team_name(team), lane, global_position.x, global_position.z, moved, dest.x, dest.z])
	_un_t = 0.0
	_un_pos = global_position

# round 8 MAIN 4 item 3: no standing behind the own Bulwark line for more than 20 s while the lane has an own wave in
# front (QA 7 S3): after 20 s the bot drops its rejoin hold and walks up to the wave.
var _behind_t := 0.0
var _lane_wave := false
var behind_breaks := 0
func _behind_check(delta: float) -> void:
	var fwd := -1.0 if team == Data.BLUE else 1.0
	var line_z: float = Data.BULWARK_Z * -fwd    # the own Bulwark line (z +22 for BLUE)
	var behind: bool = (global_position.z - line_z) * fwd < -2.0 and Vector2(global_position.x - home.x, global_position.z - home.z).length() > 9.0
	if alive and behind and _lane_wave and not _retreating:
		_behind_t += delta
		if _behind_t > 20.0:
			_rejoin = false
			_behind_t = 0.0
			behind_breaks += 1
	else:
		_behind_t = 0.0

# round 8 MAIN 4 item 5: retreating, a bot first falls back to its nearest living own objective that lies between it and
# its spawn (QA 7: one bot died 14 times walking home through the fight), then to the spawn to heal
func _retreat_point() -> Vector3:
	var m = _main()
	if m == null: return home
	var fwd := -1.0 if team == Data.BLUE else 1.0
	var best = null
	var bd := 1e9
	for t in _grp("tower"):
		if not is_instance_valid(t) or t.team != team or not t.alive or t.kind == "Keystone": continue
		var behind_me: float = (global_position.z - t.global_position.z) * fwd   # > 0: the objective is nearer home
		if behind_me < 4.0: continue
		var d := global_position.distance_to(t.global_position)
		if d < bd: bd = d; best = t
	if best == null: return home
	return best.global_position + Vector3(0, 0, -fwd * 3.0)

# spec MAIN 2 item 5: [stuck] when a bot moves < 1 m in 8 s while not at base, not casting and no target in range
func _stuck_check(delta: float, at_base: bool, tgt, firing: bool, dest := Vector3.ZERO) -> void:
	_stuck_t += delta
	if _stuck_t < 8.0: return
	var moved := global_position.distance_to(_stuck_pos)
	var mo = _main()
	if mo and mo.has_method("match_over") and mo.match_over(): moved = 99.0   # round 7 MAIN 2 item 3: no [stuck] after the end
	if moved < 1.0 and not at_base and _cast_t <= 0.0 and not firing and not _retreating:
		var m = _main()
		print("[stuck] t=%.1f %s (%s, lane %d) pos=(%.1f,%.1f) moved %.2f m in 8 s, tgt=%s hero_d=%.0f grunts=%d dest=(%.1f,%.1f) vel=%.1f" % [m.match_time if m else _gt, hero_id, Data.team_name(team), lane, global_position.x, global_position.z, moved, (tgt.name if tgt else "-"), _hero_d, _grunts_near, dest.x, dest.z, Vector2(velocity.x, velocity.z).length()])
	_stuck_t = 0.0
	_stuck_pos = global_position

func _dash(dir: Vector3) -> void:
	dir.y = 0
	if dir.length() < 0.1 or stamina < 1.0: return
	stamina -= 1.0
	dashes += 1
	_dash_gap = 0.8
	_move_v = dir.normalized() * 16.0      # player DASH_SPEED for DASH_TIME 0.18 s
	_move_t = 0.18
	_cast_t = maxf(_cast_t, 0.2)
	Audio.play_at("dash", global_position, -12.0)

# spec MAIN 2 item 2: use-conditions for the four abilities
func _use_kit(tgt, d: float) -> void:
	if not _move_free(): return
	var hero = _hero_tgt if _hero_tgt and _hero_d < 30.0 else null
	var hero_low: bool = hero != null and hero.hp <= hero.max_hp * 0.35
	var hero_mid: bool = hero != null and hero.hp <= hero.max_hp * 0.60
	var reach := 26.0 if hero_id == "sable" else 16.0
	# ult: an enemy hero in range and <= 60 % hp
	var ult_r := 30.0 if hero_id == "sable" else 8.0
	if _ready_ab(3) and hero and _hero_d < ult_r and hero_mid:
		_order_cast(3, hero, hero.global_position); return
	# damage ability: >= 1 enemy hero or >= 3 grunts in range
	if _ready_ab(1) and ((hero and _hero_d < reach) or _grunts_near >= 3):
		var t = hero if hero and _hero_d < reach else tgt
		_order_cast(1, t, t.global_position); return
	# third ability: Vess shield when hurt in a fight, Sable capacitor in a fight
	if _ready_ab(2):
		if hero_id == "vess" and hp < max_hp * 0.75 and ((hero and _hero_d < 18.0) or _grunts_near >= 3):
			_order_cast(2, null, global_position); return
		if hero_id == "sable" and ((hero and _hero_d < reach) or _grunts_near >= 3):
			_order_cast(2, null, global_position); return
	# mobility to chase: target hero <= 35 % within 14 m
	if hero_low and _hero_d < 14.0 and _hero_d > 4.0:
		if _ready_ab(0):
			_order_cast(0, hero, hero.global_position); return
		if stamina >= 1.0 and _dash_free():
			_order_dash(hero.global_position - global_position)

func _fx_cast(i: int, from: Vector3, to: Vector3) -> void:
	if _fx:
		_fx.cast(AB_IDS[hero_id][i], self, from, to, Data.hero(hero_id).color)

func _enemies_near(p: Vector3, r: float) -> Array:
	var out := []
	for u in _grp("unit"):
		if u == self or not is_instance_valid(u): continue
		if u.get("team") == team or u.get("team") == Data.NEUTRAL or u.get("alive") == false: continue
		if u.is_in_group("tower"): continue
		if p.distance_to(u.global_position) < r and u.has_method("take_damage"):
			out.append(u)
	return out

func _hit(u, amount: float) -> void:
	if is_instance_valid(u) and u.get("alive") != false:
		if u.is_in_group("hero"): amount *= _ramp()   # round 6 MAIN 1b: newcomer ramp, heroes only
		if u.has_method("hero_damage"):   # round 10 MAIN 2 item 2: the phase-2 ring tests this bot's own position
			u.hero_damage(amount, team, global_position, false, u.global_position + Vector3(0, 1, 0))
		else:
			u.take_damage(amount, team, false, u.global_position + Vector3(0, 1, 0))

func _patch(pos: Vector3, r: float, dps: float, life: float) -> void:
	var patch = preload("res://scripts/fire_patch.gd").new()
	get_tree().current_scene.add_child(patch)
	patch.setup(pos, r, dps, life, team)
	patch.owner_hero = self   # round 10 SIDE A 1: the phase-2 ring tests the patch owner's position

func _later(t: float, f: Callable) -> void:
	get_tree().create_timer(t, false, true).timeout.connect(f)   # physics-step timer: the demo repeats

func _cast(i: int, tgt, to: Vector3) -> void:
	var cd: float = Data.hero(hero_id).abilities[i].cd
	ab_cd[i] = cd * (1.0 - cdr)
	casts[i] += 1
	spawn_safe_t = 0.0
	_cast_t = 0.6
	if model: model.one_shot("Spell_Simple_Shoot", 0.35)
	var from := global_position + Vector3(0, 1.2, 0)
	if hero_id == "sable":
		match i:
			0:   # Arc Step: blink 9 m toward `to`, shock where it lands
				var dir := to - global_position; dir.y = 0
				dir = dir.normalized() if dir.length() > 0.1 else -global_basis.z
				var q := PhysicsRayQueryParameters3D.create(from, from + dir * 9.0, WORLD)
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				var dest: Vector3 = (hit.position - dir * 0.8) if hit else (from + dir * 9.0)
				_fx_cast(0, from, dest)
				global_position = Vector3(dest.x, global_position.y, dest.z)
				for u in _enemies_near(global_position, 4.0): _hit(u, 70.0 * arcane)
			1:   # Chain Spark: up to 4 jumps within 7 m
				_fx_cast(1, from, to + Vector3(0, 1.0, 0))
				var done := []
				var cur = tgt
				for k in 4:
					if cur == null or not is_instance_valid(cur): break
					_hit(cur, 85.0 * arcane * pow(0.9, k))
					done.append(cur)
					var nxt = null; var bd := 7.0
					for u in _enemies_near(cur.global_position, 7.0):
						if u in done: continue
						var dd: float = cur.global_position.distance_to(u.global_position)
						if dd < bd: bd = dd; nxt = u
					cur = nxt
			2:   # Capacitor: +40 % fire rate and arcane on shots for 5 s
				_capacitor_t = 5.0
				_fx_cast(2, from, from)
			3:   # Thunderhead: 6 strikes over the target area
				var center := to
				_fx_cast(3, from, center)
				for k in 6:
					_later(0.6 + k * 0.35, func():
						if not is_instance_valid(self) or not alive: return
						for u in _enemies_near(center, 8.0): _hit(u, 70.0 * arcane))
	else:
		match i:
			0:   # Emberdash: dash toward `to`, burning trail
				var dir := to - global_position; dir.y = 0
				dir = dir.normalized() if dir.length() > 0.1 else -global_basis.z
				_move_v = dir * 26.0; _move_t = 0.3
				var start := global_position
				_fx_cast(0, start + Vector3(0, 0.3, 0), start + dir * 8.0)
				for k in 5:
					var pos := start + dir * (2.0 + k * 1.6)
					_later(k * 0.05, func():
						if is_instance_valid(self): _patch(pos, 2.2, 22.0 * arcane, 2.5))
			1:   # Cinderbloom: lobbed ember -> burst + fire pool
				_fx_cast(1, from, to)
				var proj = preload("res://scripts/projectile.gd").new()
				get_tree().current_scene.add_child(proj)
				proj.setup(from, (to + Vector3(0, 0.5, 0) - from).normalized(), team, 0.0, 30.0, Color(1.0, 0.5, 0.2), true)
				var dmg := 90.0 * arcane
				proj.on_impact = func(pos):
					if not is_instance_valid(self): return
					for u in _enemies_near(pos, 3.4): _hit(u, dmg)
					_patch(pos, 3.4, dmg * 0.25, 2.0)
			2:   # Ashward: shield + 40 % move speed for 4 s
				shield += 220.0 * arcane
				_speed_buff_t = 4.0
				_fx_cast(2, from, from)
			3:   # Pyreclaim: fire ring 8 m, knock-back
				_fx_cast(3, global_position, global_position)
				for u in _enemies_near(global_position, 8.0):
					_hit(u, 260.0 * arcane)
					if u is CharacterBody3D and is_instance_valid(u):
						var away = (u.global_position - global_position).normalized()
						u.velocity += away * 14.0 + Vector3.UP * 5.0
				_patch(global_position, 6.0, 0.0, 2.5)

# where to stand in the lane: just behind our front grunts, never deep under a shielded objective
# round 6 MAIN 1a item 2: at an unlocked Keystone stand 18 m from it with the wave (in gun range; heroes take beam fire
# there, that is the risk); while the wave sieges an objective step to the side of it (+-2.5 m in x by a hash of the
# name) instead of parking behind the front grunt (round 5 [stuck] at t=691.9). MAIN 1b item 2: with no own wave in
# the lane, wait at the own lane's front objective instead of walking home to the spawn.
func _side() -> float:
	return 2.5 if (hash(hero_name + str(team)) & 1) == 0 else -2.5

func _push_point(back := 3.0) -> Vector3:
	var fwd := -1.0 if team == Data.BLUE else 1.0      # BLUE pushes toward -Z
	var front := home.z
	var have_wave := false
	for c in _grp("creep"):
		if is_instance_valid(c) and c.get("team") == team and c.get("alive") != false and absf(Data.lane_offset(lane, c.global_position)) < 8.0 + (14.0 if absf(c.global_position.z) > 36.0 else 0.0) + (40.0 if absf(c.global_position.z) > Data.GATE_Z - 3.0 else 0.0):   # round 8: in the base every wave converges on the Wardstones
			if not have_wave or (c.global_position.z - front) * fwd > 0.0:
				front = c.global_position.z
				have_wave = true
	_lane_wave = have_wave
	var z := front - fwd * (back if have_wave else 3.0)
	var x := Data.lane_x(lane, z)
	var m = _main()
	if m and m.has_method("front_objective"):
		if not have_wave:
			var own = m.front_objective(team, lane)
			if own and is_instance_valid(own) and own.kind != "Keystone":
				z = own.global_position.z + fwd * 3.0      # wait in front of the own objective, not at the spawn
		var obj = m.front_objective(1 - team, lane)
		if obj and is_instance_valid(obj):
			if obj.kind == "Keystone" and not obj.locked():
				var kp: Vector3 = obj.global_position
				var kdir := Vector3(Data.lane_x(lane, kp.z - fwd * 16.0) - kp.x, 0, -fwd * 16.0).normalized()
				var stand_k := kp + kdir * (7.0 if obj.phase == 2 else 18.0)   # round 8 MAIN 2: phase 2 damage counts only from inside the 10 m ring
				if have_wave and (front - stand_k.z) * fwd > -2.0:
					return stand_k + Vector3(_side(), 0, 0)
				if (z - stand_k.z) * fwd > 0.0: z = stand_k.z
				return Vector3(Data.lane_x(lane, z) if absf(z) < 36.0 else lerpf(Data.lane_x(lane, z), stand_k.x, 0.6), 0, z)
			var stand: float = obj.global_position.z - fwd * (6.0 if not obj._protected_from_hero() else 20.0)
			var ox: float = obj.global_position.x if obj.kind == "Wardstone" else Data.lane_x(lane, stand)   # round 8: the Wardstones stand off the lanes
			if (z - stand) * fwd > 0.0:
				z = stand
				x = ox
				if have_wave and not obj._protected_from_hero(): x = ox + _side()
	return Vector3(x, 0, z)

var _aim_at := Vector3.ZERO

func look_at_flat(p: Vector3) -> void:
	var f := p - global_position; f.y = 0
	if f.length() > 0.05:
		rotation.y = atan2(-f.x, -f.z)    # model faces -Z
		# where the gun points (char_model aim): the target's chest, or 15 m straight ahead when just walking
		_aim_at = (p + Vector3(0, 1.2, 0)) if f.length() > 4.0 else (global_position + f.normalized() * 15.0 + Vector3(0, 1.3, 0))

func _find_target():
	var best = null
	var bd := 30.0
	var m = _main()
	for g in ["hero","creep"]:
		for u in _grp(g):
			if not is_instance_valid(u) or u == self: continue
			if u.get("team") == team or u.get("team") == Data.NEUTRAL or u.get("alive") == false: continue
			if g == "hero" and m and m.in_spawn_zone(u.team, u.global_position): continue   # round 7 MAIN 1a item 1
			var d := global_position.distance_to(u.global_position)
			if g == "hero": d -= 6.0    # prefer heroes
			if g == "hero" and _in_foe_ring(u): d -= 10.0   # round 8 MAIN 2 item 4: clear the defenders out of a phase-2 ring first
			if d < bd: bd = d; best = u
	return best

# round 10 MAIN 2 item 3: attacker ring duty. Enemy Keystone in phase 2, this bot within 30 m of it and hp >= 35 % ->
# stand 7 m from it on the own approach side and fire from inside the ring (2+ defenders: the weakest defender first);
# leave below 25 % hp (RING_LEAVE replaces RETREAT_AT while on duty). [siege] ring_in once per entry into the ring.
var defend_tw = null                 # round 10 MAIN 2 item 5 lever (b): objective this bot was called to
const RING_ENTER := 0.35
const RING_LEAVE := 0.25
var _ring_on := false
var _ring_logged := false
var ring_ins := 0
func _ring_attack():
	var m = _main()
	if m == null or _retreating: return _ring_left()
	var ks = m.keystones[1 - team]
	if not is_instance_valid(ks) or not ks.alive or ks.get("phase") != 2: return _ring_left()
	var d := Vector2(global_position.x - ks.global_position.x, global_position.z - ks.global_position.z).length()
	if d > 30.0 or hp < max_hp * (RING_LEAVE if _ring_on else RING_ENTER): return _ring_left()
	_ring_on = true
	return ks

func _ring_left():
	_ring_on = false
	_ring_logged = false
	return null

func _ring_stand(ks) -> Vector3:
	var kp: Vector3 = ks.global_position
	var fwd := -1.0 if team == Data.BLUE else 1.0
	var app := Vector3(Data.lane_x(lane, kp.z - fwd * 16.0) - kp.x, 0, -fwd * 16.0).normalized()   # own approach side
	return kp + app * 7.0 + app.cross(Vector3.UP) * (_side() * 0.8)

func _mtime() -> float:
	var m = _main()
	return float(m.match_time) if m else 0.0

# round 8 MAIN 2 item 4
func _ring_duty():
	if _retreating or hp <= max_hp * 0.40: return null
	var m = _main()
	if m == null: return null
	var ks = m.keystones[team]
	if not is_instance_valid(ks) or not ks.alive or ks.get("phase") != 2: return null
	for g in ["creep", "hero"]:
		for u in _grp(g):
			if is_instance_valid(u) and u.get("team") == 1 - team and u.get("alive") != false \
					and Vector2(u.global_position.x - ks.global_position.x, u.global_position.z - ks.global_position.z).length() < 30.0:
				return ks
	return null

func _in_foe_ring(u) -> bool:
	var m = _main()
	if m == null: return false
	var ks = m.keystones[1 - team]
	return is_instance_valid(ks) and ks.alive and ks.get("phase") == 2 and ks.in_ring(u.global_position)

func _siege_target():
	for t in _grp("tower"):
		if not is_instance_valid(t) or t.team == team or not t.alive: continue
		if global_position.distance_to(t.global_position) < atk_range and not t._protected_from_hero():
			# round 10 MAIN 2 item 5 pace lever (a): a Bulwark only with >= 3 own grunts within 12 m of it (QA 9: bots dove
			# it alone, first Bulwark at 2:46-3:03 against the 3:45-7:00 band)
			# round 11: the numbers moved into Data.PACE (grunts_needed per kind, grunt_r)
			var need: int = int(Data.PACE.grunts_needed.get(t.kind, 0))
			if need > 0 and _own_grunts_at(t.global_position, float(Data.PACE.grunt_r)) < need: continue
			return t
	return null

func _own_grunts_at(p: Vector3, r: float) -> int:
	var n := 0
	for c in _grp("creep"):
		if is_instance_valid(c) and c.get("team") == team and c.get("alive") != false and c.get("den") == null \
				and Vector2(c.global_position.x - p.x, c.global_position.z - p.z).length() <= r:
			n += 1
	return n

func _shoot(tgt) -> void:
	_atk_t = atk_cd / (1.4 if _capacitor_t > 0.0 else 1.0)
	spawn_safe_t = 0.0
	var muzzle := global_position + Vector3(0,1.4,0)
	if model and model.muzzle_tip: muzzle = model.muzzle_tip.global_position
	var aim = tgt.global_position + Vector3(0, 1.0, 0)
	var miss := 1.2 if hero_id == "vess" else 0.6
	aim += Vector3(Data.rng.randf_range(-miss,miss),Data.rng.randf_range(-0.5,0.5),Data.rng.randf_range(-miss,miss))
	var proj = preload("res://scripts/projectile.gd").new()
	get_tree().current_scene.add_child(proj)
	var col := Color(0.6, 0.95, 1.0) if hero_id == "sable" else Color(1.0, 0.75, 0.4)
	var pdmg: float = atk_dmg * (1.0 + gun_pct) + (12.0 * arcane if _capacitor_t > 0.0 else 0.0)
	if tgt.is_in_group("hero"): pdmg *= _ramp()   # round 6 MAIN 1b: newcomer ramp on shots aimed at a hero
	proj.setup(muzzle, (aim-muzzle).normalized(), team, pdmg, 60.0 if hero_id == "sable" else 46.0, col, false)
	proj.src_pos = global_position   # round 10 SIDE A 1: the shooter's position at fire time (phase-2 ring)
	# round 4 (spec SIDE A 1c): the player's streak in this hero's colour (visual only)
	if hero_id == "sable": preload("res://scripts/tracer.gd").shoot(self, muzzle, aim, Color("#BFF3FF"), Color("#3FA9FF"))
	else: preload("res://scripts/tracer.gd").shoot(self, muzzle, aim, Color("#FFB04A"), Color("#FF5A1E"))
	Audio.play_at("shoot_heavy" if hero_id == "sable" else "shoot", global_position, -12.0, 1.1)

func take_damage(amount: float, from_team: int, crit := false, hit_pos := Vector3.ZERO) -> void:
	if not alive or from_team == team or spawn_safe_t > 0.0:
		return
	amount *= (1.0 - minf(dmg_red, 0.6))
	if shield > 0.0:
		var a := minf(shield, amount)
		shield -= a; amount -= a
	hp -= amount
	Juice.damage_number(global_position + Vector3(0,2.2,0), amount, Color(1,0.6,0.6), crit)
	_update_bar()
	if hp <= 0.0:
		_die(from_team)

func _die(from_team: int) -> void:
	alive = false
	visible = false
	deaths += 1
	_retreating = false
	shield = 0.0; _move_t = 0.0; _capacitor_t = 0.0; _speed_buff_t = 0.0
	_respawn_t = 8.0 + 2.0 * level_t
	Audio.play_at("death", global_position, -6.0, 0.9)
	var m = _main()
	if m and m.has_method("on_hero_killed"):
		m.on_hero_killed(self, from_team)

func respawn() -> void:
	alive = true
	visible = true
	hp = max_hp
	global_position = home
	velocity = Vector3.ZERO
	stamina = float(stamina_max)
	_stuck_pos = home; _stuck_t = 0.0
	spawn_safe_t = 3.0                   # round 7 MAIN 1a item 3
	_rejoin = true                       # round 7 MAIN 2 item 1: a respawned bot also waits for support before fighting
	_prev_buttons = 0                    # round 9: no button carried over from the life before
	cmd = HeroCommand.new(); cmd.yaw = rotation.y
	_update_bar()

# spec MAIN 2 item 5: one [bots] line per bot at 5:00 / 10:00 / 15:00 (main.gd calls it)
func report_line(t: float) -> String:
	return "[bots] t=%d:%02d %s %s lane %d: shards earned %d (unspent %d), items %d [%s], casts %s, dashes %d, kills %d deaths %d, retreats %d, detours %d, hp %.0f/%.0f%s" % [int(t) / 60, int(t) % 60, Data.team_name(team), hero_id, lane, shards_earned, shards, items_owned.size(), ",".join(items_owned), str(casts), dashes, kills, deaths, retreats, detours, maxf(hp, 0.0), max_hp, "" if alive else " (dead)"]

func respawn_left() -> float:
	return max(0.0, _respawn_t)

# round 9 MAIN 1 / spec MAIN 1 item 2: one node list per group per physics tick from main (was a fresh copy per call)
var _gmain = null
func _grp(n: String) -> Array:
	if _gmain == null:
		var m0 = get_node_or_null("/root/Main")
		if m0 != null and m0.has_method("group_cached"): _gmain = m0
	if _gmain != null and is_instance_valid(_gmain): return _gmain.group_cached(n)
	return get_tree().get_nodes_in_group(n)
