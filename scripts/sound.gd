extends Node
## Original, locally synthesized stadium and contact sounds. Each sample has
## a dedicated player so a catch, an appeal and the crowd can overlap.
const MIX = {
	"bat": [preload("res://art/sound_bat.wav"), -1.5],
	"pick": [preload("res://art/sound_pick.wav"), -6.5],
	"pitch": [preload("res://art/sound_pitch.wav"), -7.5],
	"stumps": [preload("res://art/sound_stumps.wav"), -3.0],
	"tap": [preload("res://art/sound_tap.wav"), -12.5],
	"steps": [preload("res://art/sound_steps.wav"), -16.0],
	"appeal": [preload("res://art/sound_appeal.wav"), -8.0],
	"cheer": [preload("res://art/sound_cheer.wav"), -10.5],
	"crowd": [preload("res://art/sound_crowd.wav"), -21.0],
}

var _channels := {}
var _enabled := false
var _stadium := false
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	for key in MIX:
		var player := AudioStreamPlayer.new()
		var sample: AudioStreamWAV = MIX[key][0]
		if key == "crowd":
			# The bed is crossfaded at the endpoints during synthesis.
			sample = sample.duplicate()
			sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
			sample.loop_end = roundi(sample.get_length() * sample.mix_rate)
		player.stream = sample
		player.volume_db = MIX[key][1]
		_channels[key] = player
		add_child(player)

func enable(on: bool) -> void:
	_enabled = on
	if not on:
		for player in _channels.values():
			player.stop()
	elif _stadium:
		play("crowd")

func play(event: String) -> void:
	if event == "quiet":
		_stadium = false
		_channels.crowd.stop()
		return
	if event == "crowd":
		_stadium = true
		if _channels.crowd.playing:
			return
	if not _enabled or not _channels.has(event):
		return
	var channel: AudioStreamPlayer = _channels[event]
	# Keep the run-up in sync and menu feedback consistent. A separate RNG
	# ensures that audio variation cannot alter simulation results.
	if event not in ["steps", "tap", "crowd"]:
		channel.pitch_scale = _rng.randf_range(0.946, 1.055)
	channel.play()
