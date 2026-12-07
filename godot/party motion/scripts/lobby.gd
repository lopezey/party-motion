# Displays the lobby. The persistent PartySession owns networking and scene swaps.
extends Control

@export var player_slot_scene: PackedScene = preload("res://party motion/scenes/lobby_player.tscn")

@onready var session: Node = get_node("/root/PartySession")
@onready var slots: GridContainer = $Lobby/PlayerScroll/Slots

## Players already greeted, so returning from a game does not replay join cheers.
var greeted: Dictionary = {}


func _ready() -> void:
	session.transitioning = false
	session.changed.connect(refresh_players)
	slots.sort_children.connect(tilt_slots)
	$GamePicker.visibility_changed.connect(_on_picker_visibility)
	for id in session.players:
		if session.players[id]["connected"]:
			greeted[id] = true
	refresh_players()
	session.sync_controllers()
	$PartyHost.say("lobby_idle")


## Containers reset rotation when they lay out, so tilt the stickers afterwards.
func tilt_slots() -> void:
	var angles := [-2.2, 1.6, -1.2, 2.4, 1.4, -2.0, 2.2, -1.5]
	for index in range(slots.get_child_count()):
		var slot: Control = slots.get_child(index)
		slot.pivot_offset = slot.size * 0.5
		slot.rotation = deg_to_rad(angles[index % angles.size()])


## A new phone joined: hop, chime and sparkle so the room notices.
func greet(face: Control, color: Color, index: int) -> void:
	face.pop(0.35)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.play("join", 1.0 + (index % 4) * 0.08)
	var center := face.global_position + face.size * 0.5
	$Fx.burst(center, color, 18, 240.0)
	$Fx.ring(center, color, 60.0, 5.0)


func _on_primary_button() -> void:
	session.primary_action()


## The picker sits above everything, including the host's speech bubble.
func _on_games_button() -> void:
	$GamePicker.move_to_front()
	$GamePicker.show()
	_on_picker_visibility()


## The picker covers the whole lobby; hide the bottom row so nothing peeks out.
func _on_picker_visibility() -> void:
	var open: bool = $GamePicker.visible
	$Lineup.visible = not open
	$GamesButton.visible = not open


## Fill saved slots in join order, keeping offline players in their original place.
func refresh_players() -> void:
	var ids: Array = session.players.keys()
	while slots.get_child_count() < ids.size():
		slots.add_child(player_slot_scene.instantiate())
	for index in range(ids.size()):
		var player: Dictionary = session.players[ids[index]]
		var slot := slots.get_child(index)
		var online: bool = player["connected"]
		slot.get_node("Swatch").color = player["color"] if online else Color("4d4566")
		slot.get_node("Name").text = player["name"]
		slot.get_node("Name").add_theme_color_override("font_color", Color.WHITE if online else Color("9a94b8"))
		slot.get_node("Detail").text = "READY!" if online else "RECONNECTING…"
		slot.get_node("Detail").add_theme_color_override("font_color", Color("15101f") if online else Color("3a3550"))
		slot.filled = true
		slot.online = online
		slot.accent = player["color"]
		slot.get_node("Swatch").sleepy = not online
		if online and not greeted.has(ids[index]):
			greet(slot.get_node("Swatch"), player["color"], index)
			$PartyHost.say("player_joined", {"name": player["name"]})
		if online:
			greeted[ids[index]] = true
		else:
			greeted.erase(ids[index])
	for index in range(ids.size(), slots.get_child_count()):
		slots.get_child(index).get_node("Swatch").sleepy = true
		slots.get_child(index).filled = false
	$Lobby/PlayerCount.text = "%d PLAYERS IN" % session.online_count()
	$JoinPanel/JoinURL.text = session.server_base.trim_prefix("https://").trim_prefix("http://")
	$JoinPanel/CodeStrip/RoomCode.text = session.room_code if not session.room_code.is_empty() else "------"
	$JoinPanel/QRStamp/QRCode.texture = session.qr_texture
	$JoinPanel/QRStamp/QRPlaceholder.visible = session.qr_texture == null
	$JoinPanel/QRStamp/PlaceholderPhone.visible = session.qr_texture == null
	$JoinPanel/Status.text = session.status
	var button: Button = $JoinPanel/PrimaryButton
	button.disabled = session.busy or session.transitioning
	if session.room_code.is_empty():
		button.text = "CREATE ROOM"
	elif not session.connected:
		button.text = "RECONNECT"
	else:
		button.text = "START PARTY" if session.online_count() > 0 else "ROOM OPEN"
		button.disabled = session.online_count() == 0
	# Tonight's games show as sticker chips in Lineup; the hint line stays free.
	$Hint.text = ""
	$GamesButton.text = "PICK GAMES (%d)" % session.picked.size()
