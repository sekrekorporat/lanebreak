extends RefCounted
class_name NetIds
## Stable integer ids for every gameplay entity (NET-READY rule 3, William msg 38597).
## Heroes get 1, 2, 3 ... (up to HERO_SLOTS) in register() call order, everything else HERO_SLOTS + 1, + 2 ...,
## so the six heroes are ids 1-6 in every match whatever MAIN builds first (dens, towers); reset() starts a new match.
## Gameplay should refer to entities by id (later: the id is what goes over the network).
## Kinds: hero, grunt, den_creature, objective, projectile, orb, den, crate, idol, pickup.

const HERO_SLOTS := 32
static var _next: int = HERO_SLOTS + 1
static var _next_hero: int = 1
static var _nodes: Dictionary = {}   # id -> Node
static var _kinds: Dictionary = {}   # id -> kind
static var seen: Dictionary = {}     # kind -> registrations this match (round 11: the [net] kinds= line)

static func reset() -> void:
	# Nodes of the old match that leave later are ignored by _on_exit (it checks the node too).
	_next = HERO_SLOTS + 1
	_next_hero = 1
	_nodes.clear()
	_kinds.clear()
	seen.clear()

## Gives `n` the next id (or its existing one), sets meta net_id / net_kind and forgets the id when
## the node leaves the tree. Safe to call before or after add_child.
static func register(n: Node, kind: String) -> int:
	if n == null:
		return 0
	if n.has_meta("net_id"):
		var old: int = int(n.get_meta("net_id"))
		if _nodes.has(old) and _nodes[old] == n:
			return old
	var id := _next
	if kind == "hero" and _next_hero <= HERO_SLOTS:
		id = _next_hero
		_next_hero += 1
	else:
		_next += 1
	_nodes[id] = n
	_kinds[id] = kind
	seen[kind] = int(seen.get(kind, 0)) + 1
	n.set_meta("net_id", id)
	n.set_meta("net_kind", kind)
	var wr: WeakRef = weakref(n)
	n.tree_exiting.connect(func(): _on_exit(id, wr.get_ref()), CONNECT_ONE_SHOT)
	return id

static func _on_exit(id: int, n) -> void:
	if _nodes.get(id, null) != n:
		return   # id was reset and reused by a newer match
	_nodes.erase(id)
	_kinds.erase(id)

## The node with this id, or null when it is gone.
static func node_of(id: int) -> Node:
	var n = _nodes.get(id, null)
	if n == null or not is_instance_valid(n):
		return null
	return n

## The id of `n`, 0 = none.
static func id_of(n: Node) -> int:
	if n == null or not is_instance_valid(n) or not n.has_meta("net_id"):
		return 0
	var id: int = int(n.get_meta("net_id"))
	return id if _nodes.get(id, null) == n else 0

## Live entities of a kind ("" = all kinds).
static func count(kind := "") -> int:
	if kind == "":
		return _nodes.size()
	var c := 0
	for id in _kinds:
		if _kinds[id] == kind:
			c += 1
	return c

## Ids sorted ascending (for state hashes and snapshots).
static func ids() -> Array:
	var a := _nodes.keys()
	a.sort()
	return a

static func kind_of(id: int) -> String:
	return String(_kinds.get(id, ""))

## "hero:6,grunt:412,..." — every kind registered this match with its count, sorted by kind (round 11 [net] kinds=).
static func seen_line() -> String:
	var ks := seen.keys(); ks.sort()
	var parts: Array = []
	for k in ks: parts.append("%s:%d" % [k, int(seen[k])])
	return ",".join(parts)
