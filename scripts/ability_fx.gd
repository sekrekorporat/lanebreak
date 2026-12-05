extends RefCounted
# LANEBREAK — ability effects + voices (SIDE A, round 5). Interface 1 of iter_05/spec.md.
# STUB (pushed first so MAIN can code against the signature); the real effects follow on side/05a.
# ids: emberdash cinderbloom ashward pyreclaim arcstep chainspark capacitor thunderhead

static func cast(id: String, caster: Node3D, from: Vector3, to: Vector3, color: Color) -> void:
	print("[fx] cast %s from %s to %s" % [id, from, to])

static func hit(id: String, pos: Vector3, color: Color) -> void:
	pass
