# Plays the game's sound effects. Call Sfx.play("pop") from any scene; voices
# are pooled and recycled. The audio files live in assets/sfx (CC0, see
# assets/sfx/CREDITS.md). To swap a sound, replace its file or point FILES at
# another one.
extends Node

const VOICES := 12
const FILES := {
	"pop": "res://party motion/assets/sfx/pop.ogg",
	"tick": "res://party motion/assets/sfx/tick.ogg",
	"go": "res://party motion/assets/sfx/go.ogg",
	"ding": "res://party motion/assets/sfx/ding.ogg",
	"join": "res://party motion/assets/sfx/join.ogg",
	"whoosh": "res://party motion/assets/sfx/whoosh.wav",
	"horn": "res://party motion/assets/sfx/horn.ogg",
	"fanfare": "res://party motion/assets/sfx/fanfare.ogg",
	"warn": "res://party motion/assets/sfx/warn.ogg",
}

@export var volume_db := -4.0
var muted := false
var streams: Dictionary = {}
var players: Array[AudioStreamPlayer] = []
var next_voice := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for index in range(VOICES):
		var player := AudioStreamPlayer.new()
		add_child(player)
		players.append(player)
	muted = OS.get_environment("PARTY_MUTE") == "1"
	for sound in FILES:
		streams[sound] = load(FILES[sound])


## Play a named effect. Pitch can vary per call so repeated sounds stay lively.
func play(sound: String, pitch := 1.0, volume := 0.0) -> void:
	if muted or streams.get(sound) == null:
		return
	var player := players[next_voice]
	next_voice = (next_voice + 1) % players.size()
	player.stream = streams[sound]
	player.pitch_scale = clampf(pitch, 0.25, 4.0)
	player.volume_db = volume_db + volume
	player.play()
