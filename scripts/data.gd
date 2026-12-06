extends Node
# Gameplay random draws only (shot spread, recoil yaw, bot aim error, grunt spawn offsets). Sounds and VFX keep the
# global RNG: a 3D sound skipped by the voice cap depends on the audio thread's timing, and must not shift a fight.
var rng := RandomNumberGenerator.new()      # gameplay draws only (seeded from main.match_seed; NET-READY rule 4)
var fx_rng := RandomNumberGenerator.new()   # cosmetic draws (sound pitch, spark jitter): never affects the match
# LANEBREAK — global data: teams, heroes, items, map layout. All names ORIGINAL.

# Teams
const BLUE := 0      # player team (the "Covenant")
const RED  := 1      # enemy team (the "Hollow")
const NEUTRAL := 2   # jungle camps

func enemy_of(team:int) -> int:
	return RED if team == BLUE else BLUE

func team_color(team:int) -> Color:
	if team == NEUTRAL: return Color(0.85, 0.8, 0.55)
	return Color(0.35, 0.7, 1.0) if team == BLUE else Color(1.0, 0.4, 0.35)

func team_name(team:int) -> String:
	return "Covenant" if team == BLUE else "Hollow"

# ---------------- map ----------------
# Round 8 (MUST 1, William msg 38563 "whole map"): three lanes run along Z, blue base at +Z, red base at -Z, two jungle
# strips between them. Per lane per team: Bulwark -> Colossus -> a pair of Gatewardens at the base gate; inside each
# base two Wardstones (open once one lane's Gatewarden pair is down), then the Keystone (open once both Wardstones are
# down). Real game: 3 lanes, a guardian pair at each base gate, 2 shrines, the core last (refs/FULL_FEATURES.md 1-2).
# Distances are ours (the map is still short; rails and a longer map are round 10).
const BUILD := "r9"
const BLUE_BASE_Z := 56.0
const RED_BASE_Z := -56.0
const LANES := [-30.0, 0.0, 30.0]     # lane centre X: 0 = Harbor (player), 1 = Midway, 2 = Orchard
const LANE_NAMES := ["Harbor", "Midway", "Orchard"]
const LANE_HALF_WIDTH := 4.5
const BULWARK_Z := 22.0
const COLOSSUS_Z := 37.0
const GATE_Z := 47.0                  # Gatewarden pair per lane, at lane x -+ GATE_DX
const GATE_DX := 5.0
const KEYSTONE_Z := 60.0
const SPAWN_Z := 72.0                 # three spawn points 6 m apart behind the Keystone
const MAP_HALF_X := 46.5              # walkable bounds 93 x 156 m (edge walls; the outer house rows stand at x -+42)
const MAP_HALF_Z := 78.0
const WARDSTONE_X := 14.0
const WARDSTONE_Z := 54.0
const JUNGLE_X := [-15.0, 15.0]       # jungle strip centres (between the lanes)
# round 9 MAIN 3 item 1 (replaces round 8's 4 JUNGLE_CAMPS): 14 dens, 7 per jungle strip, point-symmetric
# ((x, z) -> (-x, -z)): small (tier 1) at |z| 25 / 38, large (tier 2) at |z| 12, elder (tier 3) at z 0. [design]
# Centres 12-13 m apart, 15 m from both lane centre lines; the strip houses stand 6.5 m off the strip centre.
const DENS := [
	{"pos": Vector3(-15, 0, 38), "tier": 1}, {"pos": Vector3(-15, 0, 25), "tier": 1}, {"pos": Vector3(-15, 0, 12), "tier": 2},
	{"pos": Vector3(-15, 0, 0), "tier": 3}, {"pos": Vector3(-15, 0, -12), "tier": 2}, {"pos": Vector3(-15, 0, -25), "tier": 1},
	{"pos": Vector3(-15, 0, -38), "tier": 1},
	{"pos": Vector3(15, 0, -38), "tier": 1}, {"pos": Vector3(15, 0, -25), "tier": 1}, {"pos": Vector3(15, 0, -12), "tier": 2},
	{"pos": Vector3(15, 0, 0), "tier": 3}, {"pos": Vector3(15, 0, 12), "tier": 2}, {"pos": Vector3(15, 0, 25), "tier": 1},
	{"pos": Vector3(15, 0, 38), "tier": 1},
]
const STRIP_HOUSE_DX := 6.5
# round 9 MAIN 3 items 2-4: one quadrant's breakables (Playhouse, x < 0, z > 0); the others are its mirrors
# (Lantern Row z -> -z, Sunken Court (x, z) -> (-x, -z), Hollow Lot x -> -x). Idol kinds: the near-side quadrants of
# each team get the same two kinds (weapon + health on the Harbor side, arcane + move on the Orchard side). [design]
const JUNGLE_Q := {
	"crate": [Vector3(-18.5, 0, 6), Vector3(-11.5, 0, 6), Vector3(-11, 0, 31.5), Vector3(-19, 0, 32), Vector3(-12, 0, 44), Vector3(-18, 0, 44)],
	"heavy": [Vector3(-22.5, 0, 18.5), Vector3(-15, 0, 31.8)],
	"idol": [Vector3(-7.5, 0, 18.5), Vector3(-15, 0, 45.5)],
	"heal": [Vector3(-15, 0, 6)],
}
const DISTRICTS := ["Playhouse", "Lantern Row", "Hollow Lot", "Sunken Court"]   # x<0 z>0, x<0 z<0, x>0 z>0, x>0 z<0
func district_of(p: Vector3) -> int:
	return (0 if p.z > 0.0 else 1) if p.x < 0.0 else (2 if p.z > 0.0 else 3)
# every breakable: [kind, pos, idol kind]
func BREAKABLES() -> Array:
	var out: Array = []
	var idk := {0: ["weapon", "health"], 1: ["arcane", "move"], 2: ["arcane", "move"], 3: ["weapon", "health"]}
	for q in 4:
		var mx := -1.0 if q >= 2 else 1.0                   # quadrants 2, 3: x > 0
		var mz := -1.0 if q == 1 or q == 3 else 1.0          # quadrants 1, 3: z < 0
		for k in ["crate", "heavy", "idol", "heal"]:
			var i := 0
			for p in JUNGLE_Q[k]:
				out.append([k, Vector3(p.x * mx, 0, p.z * mz), idk[q][i] if k == "idol" else ""])
				i += 1
	return out
# the minimap (hud.gd, SIDE A) still reads JUNGLE_CAMPS: the den centres (a creature's meta "camp" = its den index)
var JUNGLE_CAMPS: Array = _den_centres()
static func _den_centres() -> Array:
	var out: Array = []
	for d in DENS: out.append(d.pos)
	return out

func base_z(team:int) -> float:
	return BLUE_BASE_Z if team == BLUE else RED_BASE_Z

func team_sign(team:int) -> float:
	return 1.0 if team == BLUE else -1.0

# the two Wardstones of a team (index 0 = Harbor side, 1 = Orchard side)
func WARDSTONE_POS(team:int) -> Array:
	var z := WARDSTONE_Z * team_sign(team)
	return [Vector3(-WARDSTONE_X, 0, z), Vector3(WARDSTONE_X, 0, z)]

func GATEWARDEN_POS(team:int, lane:int) -> Array:
	var z := GATE_Z * team_sign(team)
	var lx: float = LANES[lane]
	return [Vector3(lx - GATE_DX, 0, z), Vector3(lx + GATE_DX, 0, z)]

# ---------------- heroes ----------------
# Both kits are original. "kit" ids are dispatched in player.gd / bot_hero.gd.
const HEROES := {
	"vess": {
		"id": "vess", "name": "Vess", "title": "the Ashbinder",
		"blurb": "Close-range fire brawler. Dash in, burn the lane, erupt.",
		"color": Color(0.95, 0.45, 0.18), "accent": Color(0.25, 0.12, 0.08),
		"max_health": 640.0, "health_regen": 4.0, "move_speed": 6.8, "stamina": 3,
		"gun_name": "Cinder Repeater", "gun_damage": 24.0, "gun_fire_rate": 7.5,
		"gun_mag": 26, "gun_reload": 1.6, "gun_range": 55.0, "gun_spread": 0.014,
		"abilities": [
			{"key":"1","name":"Emberdash","cd":8.0,"desc":"Dash forward, leaving a burning trail.",
				"up":["+30% trail damage","-25% cooldown","Trail lasts twice as long, dash goes further"]},
			{"key":"2","name":"Cinderbloom","cd":10.0,"desc":"Lob an ember that bursts into a fire pool.",
				"up":["+30% burst damage","-25% cooldown","+60% radius and damage"]},
			{"key":"3","name":"Ashward","cd":16.0,"desc":"Gain a shield and 40% bonus move speed.",
				"up":["+30% shield","-25% cooldown","Shield also heals you for 40% of its value"]},
			{"key":"4","name":"Pyreclaim","cd":75.0,"desc":"ULTIMATE: erupt a ring of fire; heavy damage and knock-back.",
				"up":["+30% damage","-25% cooldown","Leaves a 4 s fire ring behind"]},
		],
	},
	"sable": {
		"id": "sable", "name": "Sable", "title": "the Stormwright",
		"blurb": "Long-range storm caller. Heavy rifle, blink, chain lightning.",
		"color": Color(0.35, 0.85, 0.95), "accent": Color(0.12, 0.1, 0.25),
		"max_health": 560.0, "health_regen": 3.5, "move_speed": 7.0, "stamina": 3,
		"gun_name": "Tempest Longrifle", "gun_damage": 46.0, "gun_fire_rate": 3.0,
		"gun_mag": 12, "gun_reload": 2.0, "gun_range": 80.0, "gun_spread": 0.004,
		"abilities": [
			{"key":"1","name":"Arc Step","cd":9.0,"desc":"Blink 9 m where you aim; shock enemies where you land.",
				"up":["+30% shock damage","-25% cooldown","Blink twice as far"]},
			{"key":"2","name":"Chain Spark","cd":8.0,"desc":"A bolt that jumps between up to 4 enemies.",
				"up":["+30% damage","-25% cooldown","Jumps to 7 enemies"]},
			{"key":"3","name":"Capacitor","cd":14.0,"desc":"For 5 s: +40% fire rate and shots add arcane damage.",
				"up":["+30% bonus damage","-25% cooldown","Lasts 8 s"]},
			{"key":"4","name":"Thunderhead","cd":70.0,"desc":"ULTIMATE: a storm cell strikes every enemy near your aim 6 times.",
				"up":["+30% damage","-25% cooldown","Radius +50%"]},
		],
	},
}
const HERO_ORDER := ["vess", "sable"]

# ability upgrade costs (ability points) per tier, Deadlock-style 1 / 2 / 5
const AP_COST := [1, 2, 5]
# total shards EARNED at which you gain an ability point (power increase)
const AP_THRESHOLDS := [400, 900, 1500, 2200, 3000, 3900, 4900, 6000, 7200, 8500, 9900, 11400]

# Old name kept for code that still reads Data.HERO / Data.ABILITIES (bots, menus)
var HERO: Dictionary = HEROES["vess"]
var ABILITIES: Array = HEROES["vess"].abilities

func hero(id:String) -> Dictionary:
	return HEROES.get(id, HEROES["vess"])

# ---------------- items ----------------
# Three categories, four tiers (800 / 1600 / 3200 / 6400 Shards), 10 items each (3 / 3 / 2 / 2 per tier; round 6,
# spec SIDE A 1 item 3: real game = four price rows per category). "active" items get the next free key of Z / X / V.
# effect keys are read by player.apply_items() and bot_hero._apply_items(); names are our own (BANNED_WORDS-clean).
const ITEMS := [
	# --- Weapon (amber) ---
	{"id":"w1","cat":"Weapon","tier":1,"name":"Scrapshot Rounds","cost":800,"effect":{"gun_damage_pct":0.18},"blurb":"+18% weapon damage"},
	{"id":"w2","cat":"Weapon","tier":1,"name":"Quickcycle Spring","cost":800,"effect":{"fire_rate_pct":0.15,"reload_pct":-0.15},"blurb":"+15% fire rate, 15% faster reload"},
	{"id":"w3","cat":"Weapon","tier":2,"name":"Deepdrum Magazine","cost":1600,"effect":{"mag_pct":0.5,"gun_damage_pct":0.10},"blurb":"+50% ammo, +10% weapon damage"},
	{"id":"w4","cat":"Weapon","tier":2,"name":"Keeneye Sights","cost":1600,"effect":{"crit_add":0.45},"blurb":"Headshots deal +45% more"},
	{"id":"w5","cat":"Weapon","tier":3,"name":"Overpressure Chamber","cost":3200,"effect":{"gun_damage_pct":0.40},"blurb":"+40% weapon damage"},
	{"id":"w6","cat":"Weapon","tier":3,"name":"Overclock Trigger","cost":3200,"effect":{"fire_rate_pct":0.12},"active":{"kind":"overclock","cd":30.0},"blurb":"+12% fire rate. ACTIVE: +60% fire rate for 5 s"},
	{"id":"w7","cat":"Weapon","tier":1,"name":"Bloodtap Rounds","cost":800,"effect":{"lifesteal":0.08},"blurb":"Heal 8% of weapon damage dealt"},
	{"id":"w8","cat":"Weapon","tier":2,"name":"Longbarrel Rig","cost":1600,"effect":{"gun_damage_pct":0.14,"crit_add":0.05},"blurb":"+14% weapon damage, +5% headshot damage"},
	{"id":"w9","cat":"Weapon","tier":4,"name":"Stormfeed Belt","cost":6400,"effect":{"fire_rate_pct":0.35,"mag_pct":0.60},"blurb":"+35% fire rate, +60% ammo"},
	{"id":"w10","cat":"Weapon","tier":4,"name":"Executioner's Bore","cost":6400,"effect":{"gun_damage_pct":0.55,"crit_add":0.30},"blurb":"+55% weapon damage, +30% headshot damage"},
	# --- Vigor (green) ---
	{"id":"v1","cat":"Vigor","tier":1,"name":"Ironhide Plate","cost":800,"effect":{"max_health_add":180.0},"blurb":"+180 health"},
	{"id":"v2","cat":"Vigor","tier":1,"name":"Mending Draught","cost":800,"effect":{"regen_add":2.0},"active":{"kind":"heal","cd":30.0},"blurb":"+2 regen. ACTIVE: heal 260 over 3 s"},
	{"id":"v3","cat":"Vigor","tier":2,"name":"Striderunes","cost":1600,"effect":{"move_speed_add":1.0,"stamina_add":1},"blurb":"+1 m/s, +1 stamina"},
	{"id":"v4","cat":"Vigor","tier":2,"name":"Blink Charm","cost":1600,"effect":{"max_health_add":100.0},"active":{"kind":"blink","cd":18.0},"blurb":"+100 health. ACTIVE: blink 10 m forward"},
	{"id":"v5","cat":"Vigor","tier":3,"name":"Ironroot Heart","cost":3200,"effect":{"max_health_add":550.0,"regen_add":6.0},"blurb":"+550 health, +6 regen"},
	{"id":"v6","cat":"Vigor","tier":3,"name":"Stoneweave Mantle","cost":3200,"effect":{"damage_reduction":0.20,"max_health_add":150.0},"blurb":"-20% damage taken, +150 health"},
	{"id":"v7","cat":"Vigor","tier":1,"name":"Roadwraps","cost":800,"effect":{"move_speed_add":0.6,"stamina_add":1},"blurb":"+0.6 m/s, +1 stamina"},
	{"id":"v8","cat":"Vigor","tier":2,"name":"Wardstitch Vest","cost":1600,"effect":{"damage_reduction":0.12,"max_health_add":120.0},"blurb":"-12% damage taken, +120 health"},
	{"id":"v9","cat":"Vigor","tier":4,"name":"Mountain's Marrow","cost":6400,"effect":{"max_health_add":900.0,"regen_add":10.0},"blurb":"+900 health, +10 regen"},
	{"id":"v10","cat":"Vigor","tier":4,"name":"Aegis of Cinders","cost":6400,"effect":{"damage_reduction":0.28,"max_health_add":300.0},"blurb":"-28% damage taken, +300 health"},
	# --- Arcana (violet) ---
	{"id":"s1","cat":"Arcana","tier":1,"name":"Hexfocus","cost":800,"effect":{"arcane_pct":0.18},"blurb":"+18% ability power"},
	{"id":"s2","cat":"Arcana","tier":1,"name":"Emberwell","cost":800,"effect":{"cdr":0.12},"blurb":"-12% ability cooldowns"},
	{"id":"s3","cat":"Arcana","tier":2,"name":"Arcane Conduit","cost":1600,"effect":{"arcane_pct":0.32},"blurb":"+32% ability power"},
	{"id":"s4","cat":"Arcana","tier":2,"name":"Disruptor Pulse","cost":1600,"effect":{"arcane_pct":0.10},"active":{"kind":"pulse","cd":22.0},"blurb":"+10% power. ACTIVE: 160 damage burst around you"},
	{"id":"s5","cat":"Arcana","tier":3,"name":"Archon Lens","cost":3200,"effect":{"arcane_pct":0.60},"blurb":"+60% ability power"},
	{"id":"s6","cat":"Arcana","tier":3,"name":"Timewound Coil","cost":3200,"effect":{"cdr":0.28,"arcane_lifesteal":0.15},"blurb":"-28% cooldowns, 15% arcane lifesteal"},
	{"id":"s7","cat":"Arcana","tier":1,"name":"Kindling Vial","cost":800,"effect":{"arcane_pct":0.10,"regen_add":1.0},"blurb":"+10% ability power, +1 regen"},
	{"id":"s8","cat":"Arcana","tier":2,"name":"Leyline Tap","cost":1600,"effect":{"cdr":0.16,"arcane_lifesteal":0.06},"blurb":"-16% cooldowns, 6% arcane lifesteal"},
	{"id":"s9","cat":"Arcana","tier":4,"name":"Worldsplit Prism","cost":6400,"effect":{"arcane_pct":0.95},"blurb":"+95% ability power"},
	{"id":"s10","cat":"Arcana","tier":4,"name":"Hourglass of Ash","cost":6400,"effect":{"cdr":0.35,"arcane_pct":0.25},"blurb":"-35% cooldowns, +25% ability power"},
]
const CATS := ["Weapon", "Vigor", "Arcana"]
const TIER_COST := [0, 800, 1600, 3200, 6400]
# round 6 (spec SIDE A 1 item 4) spending bonus [design, own numbers]: shards spent in a category (items owned now)
# -> a bonus while they are owned. Real game: a per-category bar that grows with what you spend there.
# round 7 (spec SIDE A 2 item 1): steps closer together and bigger, so what you buy is felt. Real game: Weapon +18 % at
# 3,200 spent, +46 % at 4,800, a step every 800 early (DattoDoesDeadlock jloym5Qs7lo @ 3:21-4:31, QA 6's reading).
# Ours stays a little under on purpose (bots get it too; the Keystone phase was tuned on the old table).
const INVEST_STEPS := [800, 1600, 3200, 4800, 7200]
const INVEST_BONUS := {"Weapon": [0.07, 0.13, 0.20, 0.28, 0.38], "Vigor": [0.08, 0.14, 0.22, 0.32, 0.44],
	"Arcana": [0.07, 0.13, 0.20, 0.28, 0.38]}
const INVEST_WHAT := {"Weapon": "weapon damage", "Vigor": "max health", "Arcana": "ability power"}

## Interface (1) of spec 6: bonus (0.05 = +5 %) for `spent` shards in category `cat`.
func invest_bonus(cat: String, spent: int) -> float:
	var b := 0.0
	var steps: Array = INVEST_BONUS.get(cat, [])
	for i in mini(INVEST_STEPS.size(), steps.size()):
		if spent >= INVEST_STEPS[i]: b = steps[i]
	return b

## how many of the 5 steps are reached (0-5)
func invest_step(spent: int) -> int:
	var n := 0
	for t in INVEST_STEPS:
		if spent >= t: n += 1
	return n

## shards spent per category for a list of owned items (Dictionaries or ids)
func spent_by_cat(owned: Array) -> Dictionary:
	var out := {"Weapon": 0, "Vigor": 0, "Arcana": 0}
	for o in owned:
		var it: Dictionary = o if o is Dictionary else item(str(o))
		if it.has("cat"): out[it.cat] = int(out.get(it.cat, 0)) + int(it.cost)
	return out
const ACTIVE_KEYS := ["Z", "X", "V"]
const MAX_ITEMS := 12

func item(id:String) -> Dictionary:
	for it in ITEMS:
		if it.id == id: return it
	return {}

func cat_color(cat:String) -> Color:
	match cat:
		"Weapon": return Color(0.95, 0.72, 0.30)
		"Vigor": return Color(0.45, 0.85, 0.45)
		_: return Color(0.72, 0.5, 0.95)

# ---------------- shards ----------------
const SHARD_LASTHIT := 52      # securing a grunt orb
const SHARD_PASSIVE := 20      # orb you didn't shoot
const SHARD_JUNGLE := 70       # jungle creature orb
const SHARD_HERO_KILL := 280
const SHARD_BULWARK := 500
const SHARD_COLOSSUS := 800
# round 3 (QA 2 SHOULD 4a): one tier-1 item (800) affordable at 0:00 (was 600)
const SHARD_START := 800
# round 3 (SHOULD 4c): the one place the version lives (menu subtitle; the HUD watermark should read it too)
const VERSION := "1.8"
const SHARD_TRICKLE := 8        # shards/sec passive income
# round 5 (spec MAIN 2 / SIDE A 2 item 1): abilities 1-4 unlock at these shards EARNED after the start grant
# (player and bots; the player's --demo is exempt)
const UNLOCK_AT := [0, 400, 900, 1800]
# round 5 (spec MAIN 2 item 1): bot build orders (a tier-3 item only after two tier-2s; real game: bots buy as they
# earn). The demo hero uses its hero's order from follow mode on.
const BOT_BUILDS := {
	"vess": ["w1", "v1", "w2", "v3", "w3", "v5", "w5", "v6", "s2", "w4", "w10", "v9"],
	"sable": ["s1", "w1", "s2", "s3", "v3", "s5", "w5", "v6", "s6", "v1", "s9", "v10"],
}

# ---------------- input map (built in code so it is identical on every platform) ----------------
const KEYMAP := {
	"move_fwd": [KEY_W], "move_back": [KEY_S], "move_left": [KEY_A], "move_right": [KEY_D],
	"jump": [KEY_SPACE], "dash": [KEY_SHIFT], "slide": [KEY_CTRL, KEY_C],
	"reload": [KEY_R], "ability_1": [KEY_1], "ability_2": [KEY_2], "ability_3": [KEY_3], "ability_4": [KEY_4],
	"item_1": [KEY_Z], "item_2": [KEY_X], "item_3": [KEY_V], "shop": [KEY_B], "pause": [KEY_ESCAPE],
	"scoreboard": [KEY_TAB],   # round 8 SIDE A 1 item 5: hold Tab = match board (hud.gd)
}

func _ready() -> void:
	rng.randomize()   # a normal match differs every time; --demo re-seeds it in main.gd
	for act in KEYMAP:
		if InputMap.has_action(act):
			InputMap.action_erase_events(act)
		else:
			InputMap.add_action(act, 0.5)
		for k in KEYMAP[act]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(act, ev)
	if InputMap.has_action("fire"):
		InputMap.action_erase_events("fire")
	else:
		InputMap.add_action("fire", 0.5)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("fire", mb)
