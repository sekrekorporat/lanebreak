extends SceneTree
## Dumps every synthesized Audio voice as a WAV: godot --headless --path . -s tools/dump_sfx.gd -- <out dir> [name ...]
## (round 9 SIDE A 3; read the bands with python3 /work/deadlock/loop/iter_08/sfx_bands.py <out dir> <names>)

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/sfx_dump"
	DirAccess.make_dir_recursive_absolute(out)
	var audio = root.get_node_or_null("Audio")
	if audio == null:
		print("[dump_sfx] no Audio autoload"); quit(1); return
	var names: Array = []
	for i in range(1, args.size()): names.append(args[i])
	var n := 0
	for k in audio._streams:
		var st = audio._streams[k]
		if not (st is AudioStreamWAV) or (not names.is_empty() and not names.has(k)): continue
		var w: AudioStreamWAV = st
		w.save_to_wav("%s/%s.wav" % [out, k])
		var frames := w.data.size() / (2 * (2 if w.stereo else 1))
		print("[dump_sfx] %s %.2f s %d Hz" % [k, float(frames) / w.mix_rate, w.mix_rate])
		n += 1
	print("[dump_sfx] %d voices -> %s" % [n, out])
	quit(0)
