# The party host: a yellow slime that comments on what's happening in a
# typewriter speech bubble. Lines are picked at random per event, never the
# same one twice in a row. Bubbles never block anything; a new line simply
# replaces the old one.
extends Control

const LINES := {
	"player_joined": [
		"Ooh, {name}'s in.",
		"Make some noise for {name}!",
		"{name} has entered!",
		"Welcome, {name}!",
	],
	"lobby_idle": [
		"Phones out. Scan the code!",
		"Room code's up there. Don't be shy.",
	],
	"intro_munch": [
		"Hungry? Tilt your way to the snacks.",
		"Chain those snacks for combos!",
	],
	"intro_sprint": [
		"Legs ready? You'll need them.",
		"Shake it like you mean it!",
		"Short, quick shakes. Grip tight!",
	],
	"intro_balance": [
		"Steady hands win this one.",
		"Stay in the zone. Breathe.",
	],
	"intro_freeze": [
		"Dance! But when I say freeze...",
		"Wiggle it. Then statue mode.",
	],
	"intro_peekaboo": [
		"Shh. Don't wake the monster.",
		"When it stirs, flip and hide!",
	],
	"intro_hot": [
		"Hot slime! Don't hold it long.",
		"Shake it off. Literally.",
	],
	"intro_slalom": [
		"Gates get tighter. Steer smooth.",
		"Snow's fresh. Don't hit rocks.",
	],
	"intro_crank": [
		"Bigger is better. Until it pops.",
		"How brave are you feeling?",
	],
	"intro_beat": [
		"Feel the beat. Shake on it.",
		"Listen for the tick!",
	],
	"intro_toss": [
		"Aim, flick, bullseye.",
		"Watch your last throw and adjust.",
	],
	"player_ready": [
		"{name} is ready to roll!",
		"{name}'s locked in.",
		"{name} says let's go!",
	],
	"all_ready": [
		"Everyone's in. Here we go!",
		"That's the whole crew. Let's play!",
		"All accounted for!",
	],
	"round_winner": [
		"{name} takes the crown!",
		"All hail {name}!",
		"{name} made that look easy.",
		"Crown goes to {name}. Wow.",
	],
	"round_tie": [
		"A tie! Crowns for everyone up top.",
		"Too close to call. Shared win!",
		"Dead even. I love it.",
	],
	"party_champion": [
		"{name} is your party champion!",
		"Long live {name}!",
		"{name} wins the whole party!",
	],
}
## Seconds between player_ready lines, so a burst of taps stays readable.
const READY_THROTTLE := 2.5

@export var chars_per_second := 40.0

var since_ready := 999.0
var last_lines: Dictionary = {}
var typed := 0.0
var rng := RandomNumberGenerator.new()

@onready var bubble: Label = $Bubble
@onready var face: Control = $Face


func _ready() -> void:
	rng.randomize()
	bubble.visible = false


func _process(delta: float) -> void:
	since_ready += delta
	if not bubble.visible or bubble.visible_characters < 0:
		return
	var before := bubble.visible_characters
	typed += chars_per_second * delta
	var shown := mini(int(typed), bubble.text.length())
	if shown >= bubble.text.length():
		bubble.visible_characters = -1
	else:
		bubble.visible_characters = shown
	# A soft blip every third character gives the host a voice.
	if shown / 3 > before / 3:
		var sfx := get_node_or_null("/root/Sfx")
		if sfx:
			sfx.play("tick", 1.7, -18.0)


## Say a random line for this event. Returns the line, or "" when the event
## is unknown or throttled.
func say(event: String, vars := {}) -> String:
	if not LINES.has(event):
		return ""
	if event == "player_ready":
		if since_ready < READY_THROTTLE:
			return ""
		since_ready = 0.0
	var lines: Array = LINES[event]
	var pick: String = lines[rng.randi_range(0, lines.size() - 1)]
	if pick == last_lines.get(event, "") and lines.size() > 1:
		pick = lines[(lines.find(pick) + 1) % lines.size()]
	last_lines[event] = pick
	var line := pick.format(vars)
	bubble.text = line
	bubble.visible = true
	bubble.visible_characters = 0
	typed = 0.0
	face.pop(0.2)
	return line


func hush() -> void:
	bubble.visible = false
