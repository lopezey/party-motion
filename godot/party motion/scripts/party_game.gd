# Shared play loop for the custom-scene minigames (Freeze Dance, Peekaboo, Hot
# Slime, Slime Slalom, Balloon Crank, Beat Shake, Slime Toss).
#
# Each game scene inherits motion_munch.tscn (intro card, ready row, countdown,
# podium, host) and adds an Arena/Stage Control. The game script paints the
# stage in draw_stage() and plays in play_step(); this base handles the clock,
# pausing, motion packets, phone updates and the results heading.
extends "res://party motion/scripts/motion_munch.gd"

const StickerStyle := preload("res://party motion/scripts/sticker_style.gd")
const Art := preload("res://party motion/scripts/sticker_art.gd")
## Input older than this counts as "no motion" (same as the original games).
const FRESH := 0.22
const OK_GREEN := Color("8cf28a")
const BAD_RED := Color("ff5c8a")
const MUTED := Color("aab3c5")

## Catalog id; the phone uses it to pick its look, controls and vibrations.
@export var game_id := ""
@export var game_title := "MINIGAME"
@export var win_heading := "NICE ONE!"
@export var tie_heading := "SHARED WIN!"

var phone_update_remaining := 0.0
var cue_seq := 0
## Latest one-shot cue per player ("name:seq"), so phones buzz once per event.
var cues: Dictionary = {}
var display_font := SystemFont.new()

@onready var stage: Control = $Arena/Stage
## Drawn above the slimes (bushes, the hot slime bomb, flashes).
var front := Control.new()


func _ready() -> void:
	display_font = Art.font()
	stage.draw.connect(_on_stage_draw)
	front.name = "Front"
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.set_anchors_preset(Control.PRESET_FULL_RECT)
	$Arena.add_child(front)
	$Arena.move_child(front, $Arena/Players.get_index() + 1)
	front.draw.connect(_on_front_draw)
	super._ready()


# ---------------------------------------------------------------- hooks ---

## Called once avatars exist, before the countdown. Reset round state here.
func setup_round() -> void:
	pass


## Called every physics step while playing (the clock already moved).
func play_step(_delta: float) -> void:
	pass


## End early (e.g. one player left in Hot Slime).
func round_over() -> bool:
	return false


## Big status word for this player on the TV and phone (never color alone).
func status_word(_id: String) -> String:
	return ""


## What the phone says during play.
func phone_instructions(_id: String) -> String:
	return how_to_phone()


## What the phone says on the intro card.
func how_to_phone() -> String:
	return "Calibrate, then tap Ready."


## [heading, numbered instructions] for the intro card.
func tutorial_text() -> Array:
	return [game_title, ""]


## Short reminder line shown at the top during play.
func caption() -> String:
	return game_title


func draw_stage(_canvas: Control) -> void:
	pass


## Optional art above the slimes.
func draw_front(_canvas: Control) -> void:
	pass


## Pill color for a status word; games override for their own words.
func status_fill(word: String) -> Color:
	if word in ["RECONNECTING", "WAITING FOR MOTION"]:
		return Color("b8b2cc")
	return Art.SOFT


## Name + status pill under a slime.
func plate(canvas: Control, id: String, at: Vector2, font_size := 15) -> void:
	var word := status_word(id)
	Art.nameplate(canvas, at, participants[id]["name"], word, status_fill(word), font_size)


func score_pill(canvas: Control, at: Vector2, value: String, font_size := 16) -> void:
	Art.pill(canvas, at, value, font_size, Art.GOLD)


## Called after every motion packet, for edge detection (flicks, beats, passes).
func on_packet(_id: String) -> void:
	pass


# --------------------------------------------------------------- helpers ---

func fresh(player: Dictionary) -> bool:
	return player["connected"] and player["age"] < FRESH


## Ease toward the latest tilt; stale input drifts back to level.
func smooth_tilt(player: Dictionary, delta: float) -> void:
	var target: Vector2 = player["target_tilt"] if fresh(player) else Vector2.ZERO
	player["tilt"] = (player["tilt"] as Vector2).lerp(target, 1.0 - exp(-input_response * delta))


## One-shot event for one phone (vibration + pulse), e.g. "caught" or "pass".
func cue(id: String, name: String) -> void:
	cue_seq += 1
	cues[id] = "%s:%d" % [name, cue_seq]
	phone_update_remaining = 0.0


func cue_all(name: String) -> void:
	for id in participants:
		cue(id, name)


func title_case(text: String) -> String:
	var words: Array = []
	for word in text.split(" "):
		words.append(word.substr(0, 1) + word.substr(1).to_lower())
	return " ".join(words)


## Ids in stable join order: lanes and seats never reshuffle mid-round.
func ordered_ids() -> Array:
	return participants.keys()


func sticker(fill: Color, radius := 18, border := 6) -> StyleBox:
	var box: StyleBox = StickerStyle.new()
	box.fill = fill
	box.radius = radius
	box.border_width = border
	box.outline_width = 2
	box.shadow_offset = Vector2(4, 5)
	return box


## Outlined display text centered on `at`.
func draw_text(canvas: Control, at: Vector2, text: String, font_size: int, color: Color, outline := 8) -> void:
	Art.text(canvas, at, text, font_size, color, outline)


func avatar_at(id: String, at: Vector2, show_name := true) -> void:
	if not avatars.has(id):
		return
	var avatar: CharacterBody2D = avatars[id]
	avatar.position = at
	avatar.velocity = Vector2.ZERO
	avatar.get_node("Name").visible = show_name


# ------------------------------------------------------------ the loop ---

func begin(roster: Dictionary) -> void:
	cues.clear()
	super.begin(roster)
	for player in participants.values():
		player["shake"] = 0.0
		player["spin"] = Vector3.ZERO


func prepare_round() -> void:
	if phase != Phase.TUTORIAL:
		return
	super.prepare_round()
	for snack in snacks.get_children():
		snacks.remove_child(snack)
		snack.queue_free()
	for player in participants.values():
		player["shake"] = 0.0
		player["spin"] = Vector3.ZERO
	setup_round()
	stage.queue_redraw()
	refresh_display()


func uses_chips() -> bool:
	return false


func apply_motion_packet(message: Dictionary) -> void:
	var id := str(message.get("playerId", ""))
	if not participants.has(id) or not participants[id]["connected"]:
		return
	var player: Dictionary = participants[id]
	var axes = message.get("tilt", [])
	if axes is Array:
		apply_motion(id, axes)
	var shake = message.get("shake", null)
	if (shake is float or shake is int) and is_finite(float(shake)):
		player["shake"] = clampf(float(shake), 0.0, 1.0)
		player["age"] = 0.0
	var rates = message.get("rotation", null)
	if rates is Array and rates.size() >= 3:
		var spin := Vector3.ZERO
		var valid := true
		for axis in range(3):
			if not (rates[axis] is float or rates[axis] is int) or not is_finite(float(rates[axis])):
				valid = false
				break
			spin[axis] = clampf(float(rates[axis]), -720.0, 720.0)
		if valid:
			player["spin"] = spin
			player["age"] = 0.0
	if phase == Phase.PLAYING:
		on_packet(id)


func _physics_process(delta: float) -> void:
	tick_ready_beat(delta)
	if not active or phase == Phase.TUTORIAL or phase == Phase.RESULTS:
		return
	if phase == Phase.COUNTDOWN or online_count() == 0:
		# The base handles the 3-2-1 and the "waiting for players" pause.
		super._physics_process(delta)
		stage.queue_redraw()
		front.queue_redraw()
		return
	$Arena/Countdown.hide()
	var step := minf(delta, time_left)
	time_left = maxf(0.0, time_left - delta)
	update_timer()
	for player in participants.values():
		player["age"] += delta
	play_step(step)
	stage.queue_redraw()
	front.queue_redraw()
	if time_left <= 0.0 or round_over():
		finish_round()
		return
	# The TV animates every step; phones get at most 4 updates a second, plus cues.
	phone_update_remaining -= delta
	if phone_update_remaining <= 0.0:
		phone_update_remaining = 0.25
		session.sync_controllers()


func _on_stage_draw() -> void:
	if phase == Phase.COUNTDOWN or phase == Phase.PLAYING:
		draw_stage(stage)


func _on_front_draw() -> void:
	if phase == Phase.COUNTDOWN or phase == Phase.PLAYING:
		draw_front(front)


func finish_round() -> void:
	if phase == Phase.RESULTS:
		return
	super.finish_round()
	var best := -INF
	for player in participants.values():
		best = maxf(best, float(player["score"]))
	var winners := 0
	for player in participants.values():
		winners += int(is_equal_approx(float(player["score"]), best))
	$Arena/Results/Heading.text = tie_heading if winners > 1 else win_heading


func refresh_display() -> void:
	super.refresh_display()
	$Title.text = "PARTY MOTION" if session.party_final else game_title
	var text := tutorial_text()
	$Arena/Tutorial/Heading.text = text[0]
	$Arena/Tutorial/Instructions.text = text[1]
	$Arena/Tutorial/Demo.mode = game_id
	stage.visible = phase == Phase.COUNTDOWN or phase == Phase.PLAYING
	front.visible = stage.visible
	$Scoreboard.text = round_caption(caption())
	stage.queue_redraw()
	front.queue_redraw()


func controller_state(id: String) -> Dictionary:
	var state := super.controller_state(id)
	if session.party_final:
		return state
	state["family"] = game_id
	if not session.party_running:
		state["roundLabel"] = game_title
	if phase != Phase.COUNTDOWN:
		state["title"] = title_case(game_title)
	if phase == Phase.TUTORIAL:
		state["game"] = game_id + "_tutorial"
	elif phase == Phase.PLAYING:
		state["game"] = game_id
	state["instructions"] = how_to_phone()
	if phase == Phase.PLAYING and participants.has(id):
		state["title"] = status_word(id)
		state["instructions"] = phone_instructions(id)
	elif phase == Phase.COUNTDOWN:
		state["instructions"] = "Hold your calibrated angle and watch the shared screen!"
	elif phase == Phase.RESULTS:
		state["title"] = score_label(participants[id]) if participants.has(id) else "Round complete"
		state["instructions"] = "Check the shared screen for the podium."
	if participants.has(id):
		state["cue"] = cues.get(id, "")
	if not id.is_empty() and not participants.has(id):
		state["instructions"] = "Watch this party. Join the next one when the leader selects Play Again."
	elif phase != Phase.RESULTS and online_count() == 0:
		state["instructions"] = "Waiting for players to reconnect. The leader can end the round."
	return state
