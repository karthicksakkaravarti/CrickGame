extends Node
## Each cue is bundled with the game. Gentle keeps the bat audible while
## lowering the repeating background and menu cues a little further.
const MIX = {
	# Local sample, Gentle dB, Standard dB
	"bat": [preload("res://art/sound_bat.wav"), -7., -3.],
	"pick": [preload("res://art/sound_pick.wav"), -14., -9.],
	"pitch": [preload("res://art/sound_pitch.wav"), -13., -8.],
	"stumps": [preload("res://art/sound_stumps.wav"), -11., -6.],
	"tap": [preload("res://art/sound_tap.wav"), -19., -14.],
	"steps": [preload("res://art/sound_steps.wav"), -23., -16.],
	"appeal": [preload("res://art/sound_appeal.wav"), -20., -14.],
	"cheer": [preload("res://art/sound_cheer.wav"), -20., -14.],
	"crowd": [preload("res://art/sound_crowd.wav"), -27., -21.],
}

var _channels := {}
var _enabled := false
var _stadium := false
var _gentle := true
var _fade: Tween
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	for key in MIX:
		var player := AudioStreamPlayer.new()
		var sample: AudioStreamWAV = MIX[key][0]
		if key=="crowd":
			sample=sample.duplicate()
			sample.loop_mode=AudioStreamWAV.LOOP_FORWARD
			sample.loop_end=roundi(sample.get_length()*sample.mix_rate)
		player.stream=sample
		player.volume_db=MIX[key][1]
		_channels[key]=player
		add_child(player)

func enable(on: bool, gentle:=true) -> void:
	if _enabled==on and _gentle==gentle:return
	_enabled=on
	_gentle=gentle
	for key in MIX:
		if !_enabled:_channels[key].stop()
		if key!="crowd":_channels[key].volume_db=MIX[key][1 if _gentle else 2]
	_update_crowd()

func stadium(active: bool) -> void:
	if active==_stadium:return
	_stadium=active
	if !active:
		for key in MIX:
			if key not in ["crowd","tap"]:_channels[key].stop()
	_update_crowd()

func _update_crowd() -> void:
	if _fade:_fade.kill()
	if !_enabled:return
	var bed: AudioStreamPlayer=_channels.crowd
	if _stadium:
		if !bed.playing:
			bed.volume_db=-65.
			bed.play()
		_fade=create_tween()
		_fade.tween_property(bed,"volume_db",MIX.crowd[1 if _gentle else 2],.55).set_trans(Tween.TRANS_SINE)
	elif bed.playing:
		_fade=create_tween()
		_fade.tween_property(bed,"volume_db",-65.,.17)
		_fade.tween_callback(bed.stop)

func play(event: String) -> void:
	if !_enabled or !_channels.has(event):return
	if event!="tap" and !_stadium:return
	var channel: AudioStreamPlayer=_channels[event]
	if event=="tap" and channel.playing:return
	# Vary impacts without changing the random sequence used by the match.
	if event not in ["steps","tap","crowd"]:
		channel.pitch_scale=_rng.randf_range(.97,1.025)
	channel.play()
