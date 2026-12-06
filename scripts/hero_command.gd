extends RefCounted
class_name HeroCommand
## One tick of hero input (NET-READY rule 1, William msg 38597). The local player's keyboard + mouse
## (input_sampler.gd), the demo autopilot, the selftest and the bot brains all produce this same object;
## hero bodies only consume it. "Just pressed" is worked out inside the hero from the previous command.
## to_bytes() is the shape that would go over the network later (16 bytes); nothing is sent today.

const FIRE := 1 << 0
const DASH := 1 << 1
const JUMP := 1 << 2
const SLIDE := 1 << 3
const RELOAD := 1 << 4
const AB1 := 1 << 5
const AB2 := 1 << 6
const AB3 := 1 << 7
const AB4 := 1 << 8
const ALT := 1 << 9
const ITEM1 := 1 << 10
const ITEM2 := 1 << 11
const ITEM3 := 1 << 12
const ITEM4 := 1 << 13
const MELEE := 1 << 14   # reserved (melee arrives in round 20)
const PARRY := 1 << 15   # reserved
const AB := [AB1, AB2, AB3, AB4]
const ITEM := [ITEM1, ITEM2, ITEM3, ITEM4]
const MOVE_Q := 127.0    # move axes travel as signed bytes

var tick: int = 0
var move: Vector2 = Vector2.ZERO   # x right, y forward (relative to yaw), length <= 1
var yaw: float = 0.0               # absolute look yaw (rad)
var pitch: float = 0.0             # absolute look pitch (rad)
var buttons: int = 0

# Server-local extras for bot brains (never serialized; a bot runs where the match runs).
# Round 10 replaces target nodes with net ids once every entity is registered.
var target: Object = null                    # what FIRE shoots at
var ab_target: Array = [null, null, null, null]
var ab_point: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]

func held(b: int) -> bool:
	return (buttons & b) != 0

func press(b: int) -> void:
	buttons |= b

## Snaps move to the byte grid so the local command equals what to_bytes() would carry.
func quantize() -> HeroCommand:
	move = Vector2(roundf(clampf(move.x, -1.0, 1.0) * MOVE_Q) / MOVE_Q, roundf(clampf(move.y, -1.0, 1.0) * MOVE_Q) / MOVE_Q)
	return self

## World-space horizontal direction of `move` for this command's yaw (same basis as the hero camera:
## forward = -Z rotated by yaw, right = +X rotated by yaw).
func move_world() -> Vector3:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return right * move.x + fwd * move.y

## Sets `move` from a world-space horizontal direction (bots think in world space).
func set_move_world(w: Vector3) -> void:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	move = Vector2(w.dot(right), w.dot(fwd))
	if move.length() > 1.0:
		move = move.normalized()

## 16 bytes: tick u32 · move x s8 · move y s8 · yaw f32 · pitch f32 · buttons u16.
func to_bytes() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(16)
	b.encode_u32(0, tick & 0xFFFFFFFF)
	b.encode_s8(4, int(roundf(clampf(move.x, -1.0, 1.0) * MOVE_Q)))
	b.encode_s8(5, int(roundf(clampf(move.y, -1.0, 1.0) * MOVE_Q)))
	b.encode_float(6, yaw)
	b.encode_float(10, pitch)
	b.encode_u16(14, buttons & 0xFFFF)
	return b

static func from_bytes(b: PackedByteArray) -> HeroCommand:
	var c := HeroCommand.new()
	if b.size() < 16:
		return c
	c.tick = b.decode_u32(0)
	c.move = Vector2(b.decode_s8(4) / MOVE_Q, b.decode_s8(5) / MOVE_Q)
	c.yaw = b.decode_float(6)
	c.pitch = b.decode_float(10)
	c.buttons = b.decode_u16(14)
	return c

func equals(o: HeroCommand) -> bool:
	return o != null and tick == o.tick and move.is_equal_approx(o.move) and is_equal_approx(yaw, o.yaw) \
		and is_equal_approx(pitch, o.pitch) and buttons == o.buttons

func duplicate_cmd() -> HeroCommand:
	var c := HeroCommand.new()
	c.tick = tick; c.move = move; c.yaw = yaw; c.pitch = pitch; c.buttons = buttons
	c.target = target; c.ab_target = ab_target.duplicate(); c.ab_point = ab_point.duplicate()
	return c
