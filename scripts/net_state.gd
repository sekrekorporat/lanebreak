extends Node
class_name NetState
## Determinism check (NET-READY, spec 9 SIDE A 1 item 5). state_hash() folds the whole match state into one int:
## every NetIds entity sorted by net_id (kind, team, position to 0.01 m, health to 0.1, alive, hero shards) plus the
## match time, plus (order-independent) every "unit" node that is not registered yet (MAIN's creeps / towers before
## MAIN registers them), so two runs with the same seed and the same commands must print the same hashes.
## Added by main.gd with --statehash: prints "[netids] heroes ..." once and "[statehash] t=<s> <hash> n=<n>" every
## 10 s of match time (600 physics ticks of PLAY at --fixed-fps 60), which tools/dettest.sh compares between two runs.

var main: Node
var _ticks := 0
var _said_ids := false

static func _r(x: float, step: float) -> int:
	return int(round(x / step))   # ints, so -0.004 and 0.004 hash the same

static func _line(n: Node, kind: String) -> String:
	var p := Vector3.ZERO
	if n is Node3D:
		p = (n as Node3D).global_position
	var hp = n.get("hp")
	var hpv: float = float(hp) if hp != null else -1.0
	var al = n.get("alive")
	var tm = n.get("team")
	var s := "%s|%s|%d,%d,%d|%d|%s" % [kind, str(tm), _r(p.x, 0.01), _r(p.y, 0.01), _r(p.z, 0.01), _r(hpv, 0.1), str(al)]
	if n.is_in_group("hero"):
		s += "|sh%s" % str(n.get("shards"))
	return s

## The state hash of the current match (main = the Main node, found by itself when null).
static func state_hash(m: Node = null) -> int:
	return ("0x" + state_text(m).md5_text().substr(0, 15)).hex_to_int()

## The text the hash is made from (one entity per line), for --statediff.
static func state_text(m: Node = null) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if m == null and tree:
		m = tree.root.get_node_or_null("Main")
	var lines := PackedStringArray()
	lines.append("t|%d" % _r(float(m.get("match_time")) if m else 0.0, 0.01))
	for id in NetIds.ids():
		var n := NetIds.node_of(id)
		if n:
			lines.append("%d|%s" % [id, _line(n, NetIds.kind_of(id))])
	var free_units := PackedStringArray()
	if tree:
		for u in tree.get_nodes_in_group("unit"):
			if is_instance_valid(u) and NetIds.id_of(u) == 0 and not u.is_queued_for_deletion():
				var k := "creep" if u.is_in_group("creep") else ("tower" if u.is_in_group("tower") else "unit")
				free_units.append("-|" + _line(u, k))
	free_units.sort()
	lines.append_array(free_units)
	return "\n".join(lines)

static func entity_count(m: Node = null) -> int:
	return state_text(m).count("\n")

func _ready() -> void:
	process_priority = 1000   # after the sim nodes in the same tick
	process_physics_priority = 1000

func _physics_process(_delta: float) -> void:
	if main == null or int(main.get("state")) != 1:   # Main.S.PLAY
		return
	if not _said_ids:
		_said_ids = true
		var hs: Array = main.all_heroes()
		var parts := PackedStringArray()
		for h in hs:
			parts.append("%d:%s:%s" % [NetIds.id_of(h), str(h.get("hero_id")), str(h.get("team"))])
		print("[netids] heroes %s" % " ".join(parts))
	_ticks += 1
	if _ticks % 600 == 0:
		var txt := state_text(main)
		print("[statehash] t=%d %d n=%d" % [int(_ticks / 60.0), ("0x" + txt.md5_text().substr(0, 15)).hex_to_int(), txt.count("\n")])
		if OS.get_environment("LB_STATEDIFF") != "":
			var f := FileAccess.open("%s/state_%03d.txt" % [OS.get_environment("LB_STATEDIFF"), int(_ticks / 60.0)], FileAccess.WRITE)
			if f:
				f.store_string(txt)
