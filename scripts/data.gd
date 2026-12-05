extends Node
# LANEBREAK — global data: teams, hero kit, item shop. All names ORIGINAL (placeholder).

# Teams
const BLUE := 0   # player team (the "Covenant")
const RED  := 1   # enemy team (the "Hollow")

func enemy_of(team:int) -> int:
	return RED if team == BLUE else BLUE

func team_color(team:int) -> Color:
	return Color(0.35, 0.7, 1.0) if team == BLUE else Color(1.0, 0.4, 0.35)

# Lane geometry: the lane runs along +Z (blue base) to -Z (red base).
const BLUE_BASE_Z := 46.0
const RED_BASE_Z := -46.0
const LANE_HALF_WIDTH := 5.0

# Hero kit — ORIGINAL hero "WARDEN VESS, the Ashbinder" (not a Valve hero).
const HERO := {
	"name": "Vess, the Ashbinder",
	"max_health": 620.0,
	"health_regen": 5.0,
	"move_speed": 7.2,
	"sprint_mult": 1.34,
	"gun_name": "Cinder Repeater",
	"gun_damage": 26.0,
	"gun_fire_rate": 7.5,     # shots/sec
	"gun_mag": 24,
	"gun_reload": 1.6,
	"gun_range": 60.0,
	"gun_spread": 0.012,
}

# Abilities (1/2/3) + ultimate (4). Original kit.
const ABILITIES := [
	{"key":"1","name":"Emberdash","cd":6.0,"desc":"Dash forward, leaving a burning trail."},
	{"key":"2","name":"Cinderbloom","cd":9.0,"desc":"Lob an ember that bursts, damaging an area."},
	{"key":"3","name":"Ashward","cd":14.0,"desc":"Gain a shield and 40% bonus move speed."},
	{"key":"4","name":"Pyreclaim (ULT)","cd":70.0,"desc":"Erupt a ring of fire around you; heavy damage + knock."},
]

# Shop — original item names across Weapon / Vitality / Spirit.
# effect keys modify player stats (see player.apply_items()).
const ITEMS := [
	# Weapon (amber)
	{"id":"w1","cat":"Weapon","name":"Scrapshot Rounds","cost":500,"effect":{"gun_damage_pct":0.22},"blurb":"+22% weapon damage"},
	{"id":"w2","cat":"Weapon","name":"Fastcycle Bolt","cost":1250,"effect":{"fire_rate_pct":0.25},"blurb":"+25% fire rate"},
	{"id":"w3","cat":"Weapon","name":"Deepdrum Magazine","cost":1250,"effect":{"mag_add":14},"blurb":"+14 ammo"},
	# Vitality (green)
	{"id":"v1","cat":"Vitality","name":"Ironhide Plate","cost":500,"effect":{"max_health_add":250.0},"blurb":"+250 health"},
	{"id":"v2","cat":"Vitality","name":"Quickblood","cost":1250,"effect":{"regen_add":12.0},"blurb":"+12 health regen"},
	{"id":"v3","cat":"Vitality","name":"Striderunes","cost":500,"effect":{"move_speed_add":1.1},"blurb":"+1.1 move speed"},
	# Spirit (violet)
	{"id":"s1","cat":"Spirit","name":"Hexfocus","cost":1250,"effect":{"spirit_pct":0.30},"blurb":"+30% ability power"},
	{"id":"s2","cat":"Spirit","name":"Chillbrand","cost":1600,"effect":{"lifesteal":0.12},"blurb":"12% weapon lifesteal"},
	{"id":"s3","cat":"Spirit","name":"Emberwell","cost":1600,"effect":{"cdr":0.22},"blurb":"-22% ability cooldowns"},
]

func cat_color(cat:String) -> Color:
	match cat:
		"Weapon": return Color(0.95, 0.72, 0.30)
		"Vitality": return Color(0.45, 0.85, 0.45)
		_: return Color(0.72, 0.5, 0.95)

# Soul rewards
const SOUL_LASTHIT := 48      # securing a trooper orb
const SOUL_PASSIVE := 18      # ambient kill without last-hit
const SOUL_HERO_KILL := 240
const SOUL_GUARDIAN := 450
const SOUL_WALKER := 700
const SOUL_START := 600
const SOUL_TRICKLE := 9        # souls/sec passive income
