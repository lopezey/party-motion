# Slime Slalom: tilt left/right to steer down a snowy slope through flag gates
# and around rocks. Every lane gets the same course.
# Guideline: our hand-eye coordination follows laws (Fitts's law). Gates start
# wide and near the middle, then narrow and swing farther apart, so the game
# gets harder exactly the way the law predicts: smaller, farther targets.
extends "res://party motion/scripts/party_game.gd"

## Slope speed in px/s: starts gentle, ends fast.
@export var start_speed := 220.0
@export var end_speed := 420.0
@export var item_spacing := 300.0
@export var crash_seconds := 1.0
## Gate half-width as a fraction of the lane: start → end of the run.
@export var start_half_width := 0.45
@export var end_half_width := 0.18
const ROCK_HALF_WIDTH := 0.14
const SNOW := Color("eaf4ff")

## Shared course: {distance, kind ("gate"/"rock"), center (-1..1), half}.
var course: Array = []
var travelled := 0.0
var scroll_speed := 0.0
## One clipping window per lane, so gates slide in and out under the card edge.
var lane_windows: Array = []


func setup_round() -> void:
	travelled = 0.0
	scroll_speed = start_speed
	course.clear()
	var count := ceili((start_speed + end_speed) * 0.5 * round_seconds / item_spacing) + 4
	var side := 1.0
	for index in range(count):
		var progress := float(index) / maxf(1.0, count - 1.0)
		var item := {"distance": item_spacing * (index + 1.5), "kind": "rock" if index % 3 == 2 else "gate"}
		if item["kind"] == "gate":
			# Fitts: width shrinks and the swing between gates grows.
			side = -side
			item["half"] = lerpf(start_half_width, end_half_width, progress)
			item["center"] = side * lerpf(0.12, 0.62, progress) + rng.randf_range(-0.05, 0.05)
		else:
			item["half"] = ROCK_HALF_WIDTH
			item["center"] = rng.randf_range(-0.6, 0.6)
		course.append(item)
	for player in participants.values():
		player["x"] = 0.0
		player["next_item"] = 0
		player["crash"] = 0.0
		player["event"] = ""
		player["event_age"] = 9.0
	for window in lane_windows:
		window.queue_free()
	lane_windows.clear()
	for index in range(participants.size()):
		var window := Control.new()
		window.clip_contents = true
		window.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var inner := card_rect(index).grow(-9)
		window.position = inner.position
		window.size = inner.size
		window.draw.connect(draw_lane.bind(window, index))
		stage.add_child(window)
		lane_windows.append(window)
	place_avatars()


func lane_rect(index: int) -> Rect2:
	var width := (arena.size.x - 80.0) / maxi(1, participants.size())
	return Rect2(40.0 + index * width, 0.0, width, arena.size.y)


func lane_x(index: int, rel: float) -> float:
	var lane := lane_rect(index)
	return lane.position.x + lane.size.x * (0.5 + rel * 0.4)


func rider_y() -> float:
	return arena.size.y * 0.78


func place_avatars() -> void:
	var ids := ordered_ids()
	for index in range(ids.size()):
		avatar_at(ids[index], Vector2(lane_x(index, participants[ids[index]]["x"]), rider_y()), false)


func play_step(delta: float) -> void:
	# The slope speeds up smoothly over the round.
	var progress := clampf((round_seconds - time_left) / round_seconds, 0.0, 1.0)
	scroll_speed = lerpf(start_speed, end_speed, progress)
	travelled += scroll_speed * delta
	for window in lane_windows:
		window.queue_redraw()
	for id in participants:
		var player: Dictionary = participants[id]
		player["event_age"] += delta
		player["crash"] = maxf(0.0, player["crash"] - delta)
		smooth_tilt(player, delta)
		if player["crash"] <= 0.0:
			player["x"] = clampf(player["tilt"].x, -1.0, 1.0)
		while player["next_item"] < course.size() and course[player["next_item"]]["distance"] <= travelled:
			judge(id, course[player["next_item"]])
			player["next_item"] += 1
	place_avatars()


func judge(id: String, item: Dictionary) -> void:
	var player: Dictionary = participants[id]
	var inside: bool = absf(player["x"] - item["center"]) <= item["half"]
	if item["kind"] == "gate":
		if inside:
			player["score"] += 1
			event(id, "GATE!", "gate")
			sfx("ding", 1.0 + minf(player["score"], 20) * 0.02, -8.0)
		else:
			event(id, "MISSED", "miss")
	elif inside and player["crash"] <= 0.0:
		player["crash"] = crash_seconds
		event(id, "CRASH!", "crash")
		sfx("pop", 0.55)
		if avatars.has(id):
			fx.burst(arena.position + avatars[id].position, SNOW, 18, 260.0)


func event(id: String, word: String, cue_name: String) -> void:
	participants[id]["event"] = word
	participants[id]["event_age"] = 0.0
	cue(id, cue_name)


func animate_avatars(_delta: float) -> void:
	for id in avatars:
		var player: Dictionary = participants[id]
		var avatar: CharacterBody2D = avatars[id]
		var face: Control = avatar.get_node("Face")
		face.sleepy = not player["connected"]
		face.look = Vector2(player["tilt"].x, -0.6)
		avatar.rotation = sin(Time.get_ticks_msec() * 0.03) * 0.4 if player["crash"] > 0.0 else player["tilt"].x * 0.25


func status_word(id: String) -> String:
	var player: Dictionary = participants[id]
	if not player["connected"]:
		return "RECONNECTING"
	if player["crash"] > 0.0:
		return "CRASH!"
	if player["event_age"] < 0.6:
		return player["event"]
	return "STEER" if fresh(player) else "WAITING FOR MOTION"


func phone_instructions(id: String) -> String:
	return "Tilt left / right through the gates. %d gates so far." % participants[id]["score"]


func how_to_phone() -> String:
	return "Tilt left or right to steer through the flag gates. Avoid rocks."


func tutorial_text() -> Array:
	return ["STEER SMOOTH.", "1   Calibrate at a comfortable angle.\n2   Tilt LEFT or RIGHT to steer down the slope.\n3   Between the flags = 1 point. Rocks stop you briefly.\nFaster and narrower as you go. Most gates in %d seconds wins!" % int(round_seconds)]


func caption() -> String:
	return "SLIME SLALOM  ·  steer between the flags  ·  it speeds up!"


func score_label(player: Dictionary) -> String:
	return "%d %s" % [player["score"], "gate" if player["score"] == 1 else "gates"]


func status_fill(word: String) -> Color:
	match word:
		"GATE!":
			return Art.GOOD
		"MISSED", "CRASH!":
			return Art.BAD
		"STEER":
			return Color.WHITE
	return super.status_fill(word)


func card_rect(index: int) -> Rect2:
	var lane := lane_rect(index)
	return Rect2(lane.position.x + 8, 96, lane.size.x - 16, arena.size.y - 112)


func draw_stage(canvas: Control) -> void:
	var ids := ordered_ids()
	for index in range(ids.size()):
		Art.rect(canvas, card_rect(index), Color("eaf4ff"), 24, 6, 3, Vector2(5, 8))


## Names and scores sit above the scrolling gates and the slimes.
func draw_front(canvas: Control) -> void:
	var ids := ordered_ids()
	for index in range(ids.size()):
		var card := card_rect(index)
		var player: Dictionary = participants[ids[index]]
		var spot := Vector2(lane_x(index, player["x"]), rider_y())
		# Keep the nameplate on the card even when the slime hugs the edge.
		var label_x := clampf(spot.x, card.position.x + 60, card.end.x - 60)
		plate(canvas, ids[index], Vector2(label_x, spot.y + 46), 14)
		score_pill(canvas, Vector2(card.position.x + card.size.x * 0.5, card.position.y + 30), "%d" % player["score"], 18)


## Everything that scrolls, drawn inside the lane's clipping window: items
## slide in from under the top edge and slide out past the bottom edge.
func draw_lane(window: Control, index: int) -> void:
	if phase != Phase.COUNTDOWN and phase != Phase.PLAYING:
		return
	var origin := window.position
	var height := window.size.y
	# Snow streaks wrap well outside the window, so none pop in.
	for streak in range(10):
		var y := fmod(streak * 97.0 + travelled, height + 80.0) - 40.0
		var x := 14.0 + fmod(streak * 53.0, window.size.x - 50.0)
		window.draw_line(Vector2(x, y), Vector2(x + 22, y), Color(0.55, 0.7, 0.9, 0.45), 3.0, true)
	for item_index in range(course.size()):
		var item: Dictionary = course[item_index]
		var y: float = rider_y() - (item["distance"] - travelled) - origin.y
		if y > height + 70.0:
			continue
		if y < -10.0:
			break
		var left := lane_x(index, item["center"] - item["half"]) - origin.x
		var right := lane_x(index, item["center"] + item["half"]) - origin.x
		if item["kind"] == "gate":
			var flag := Color("ff5c8a") if item_index % 2 == 0 else Color("4d7cff")
			for dash in range(int((right - left) / 18.0)):
				var dx := left + 9.0 + dash * 18.0
				window.draw_line(Vector2(dx, y), Vector2(dx + 9, y), Color(flag, 0.45), 3.0, true)
			for pole in [left, right]:
				var side := 1.0 if pole == left else -1.0
				window.draw_line(Vector2(pole, y + 2), Vector2(pole, y - 50), INK, 5.0, true)
				Art.polygon(window, PackedVector2Array([Vector2(pole, y - 52), Vector2(pole + side * 24, y - 42), Vector2(pole, y - 32)]), flag, 2.5, Vector2(2, 3))
		else:
			var mid := (left + right) * 0.5
			Art.polygon(window, Art.blob(Vector2(mid, y - 12), (right - left) * 0.5, item_index, 0.12), Color("8d90a6"), 3.0, Vector2(3, 4))
