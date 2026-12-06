class_name Prof
# round 9 MAIN 1 item 1: `-- --bench --prof` adds a per-script time table to the [bench] line. Each MAIN script wraps
# its tick body as `if Prof.on: var t0 := Time.get_ticks_usec(); _tick(d); Prof.add("tower", t0) else: _tick(d)`.
# Measuring only; nothing in the game reads it.

static var on := false
static var acc := {}       # name -> total microseconds
static var calls := {}     # name -> number of calls

static func add(name: String, t0: int) -> void:
	acc[name] = int(acc.get(name, 0)) + (Time.get_ticks_usec() - t0)
	calls[name] = int(calls.get(name, 0)) + 1

static func reset() -> void:
	acc.clear(); calls.clear()

# "[prof] tower 6.1 ms · creep 9.8 ms · …" (ms per physics frame, sorted by cost)
static func line(frames: int) -> String:
	var ks := acc.keys()
	ks.sort_custom(func(a, b): return int(acc[a]) > int(acc[b]))
	var parts := []
	var tot := 0.0
	for k in ks:
		var ms := float(acc[k]) / 1000.0 / maxf(1.0, float(frames))
		tot += ms
		parts.append("%s %.2f ms (%d/f)" % [k, ms, int(round(float(calls[k]) / maxf(1.0, float(frames))))])
	return "[prof] per physics frame over %d frames: %s · sum %.2f ms" % [frames, " · ".join(parts), tot]
