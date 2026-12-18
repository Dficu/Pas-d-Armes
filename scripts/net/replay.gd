class_name Replay
extends RefCounted
## A duel recorded as inputs only: config version, AI seed, the starting
## snapshot and both players' InputFrames for every tick, plus a checksum of
## the state after every tick to find the exact tick where a replay diverges.

const SAVE_PATH := "user://last_replay.bin"

var config_version := ""
var ai_seed := 0
var ai_difficulty := ""
var training := false
var initial_state: Array = []
var inputs: Array = []                 # [[p0 array, p1 array], ...]
var checksums := PackedInt64Array()
var final_state: Array = []


func begin(sim: CombatSim, seed_value: int, difficulty: String) -> void:
	config_version = CombatConfig.CONFIG_VERSION
	ai_seed = seed_value
	ai_difficulty = difficulty
	training = sim.training
	initial_state = sim.save_state()
	inputs.clear()
	checksums.clear()

func record(frames: Array, sim: CombatSim) -> void:
	inputs.append([frames[0].to_array(), frames[1].to_array()])
	checksums.append(sim.checksum())
	final_state = sim.save_state()

func length() -> int:
	return inputs.size()

func frames_at(i: int) -> Array:
	return [InputFrame.from_array(inputs[i][0]), InputFrame.from_array(inputs[i][1])]

## Re-simulates the whole recording from inputs alone.
## Returns -1 when every tick matches, otherwise the first diverging tick index.
func verify() -> int:
	if config_version != CombatConfig.CONFIG_VERSION:
		return 0
	var sim := CombatSim.new()
	sim.load_state(initial_state)
	for i in inputs.size():
		sim.step(frames_at(i))
		if sim.checksum() != checksums[i]:
			return i
	return -1

func save_to_disk(path := SAVE_PATH) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"config_version": config_version, "ai_seed": ai_seed, "ai_difficulty": ai_difficulty,
		"training": training, "initial_state": initial_state, "inputs": inputs, "checksums": checksums})
