# The intro card's ready row: one slime per connected participant with a
# READY / WAITING sticker under it. Slots use the same face variant the player
# gets in play, so everyone recognizes their slime before the countdown.
extends HFlowContainer

const StickerStyle := preload("res://party motion/scripts/sticker_style.gd")
const READY_FILL := Color("b7ed72")
const WAITING_FILL := Color("c9c4dc")
const INK := Color("15101f")

@export var slot_scene: PackedScene = preload("res://party motion/scenes/ready_slot.tscn")

## id -> slot node, in participant order.
var slots: Dictionary = {}
var marked: Dictionary = {}


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for child in get_children():
		if child.name.begins_with("Preview"):
			remove_child(child)
			child.queue_free()


## participants: id -> {name, color, connected, ready}. Rebuilds only when the
## set of connected players changes, so pops and stickers aren't reset.
func update_entries(participants: Dictionary) -> void:
	var ids: Array = []
	var variants: Dictionary = {}
	var index := 0
	for id in participants:
		# Same index prepare_round() uses, counted over every participant.
		variants[id] = index % 8
		index += 1
		if participants[id]["connected"]:
			ids.append(id)
	if ids != slots.keys():
		for slot in slots.values():
			remove_child(slot)
			slot.queue_free()
		slots.clear()
		marked.clear()
		for id in ids:
			var slot: Control = slot_scene.instantiate()
			add_child(slot)
			slot.get_node("Face").color = participants[id]["color"]
			slot.get_node("Face").face_variant = variants[id]
			slot.get_node("Name").text = participants[id]["name"]
			slots[id] = slot
	for id in ids:
		set_tag(id, participants[id].get("ready", false))


## Flip one slot's sticker; pops the slime when it readies. Returns the slot's
## global center so the caller can aim effects at it.
func mark(id: String, is_ready: bool) -> Vector2:
	if not slots.has(id):
		return Vector2.ZERO
	var slot: Control = slots[id]
	set_tag(id, is_ready)
	if is_ready:
		slot.get_node("Face").pop(0.35)
	return slot.get_node("Face").global_position + slot.get_node("Face").size * 0.5


func set_tag(id: String, is_ready: bool) -> void:
	marked[id] = is_ready
	var tag: Label = slots[id].get_node("Tag")
	tag.text = "READY" if is_ready else "WAITING"
	var style := StickerStyle.new()
	style.fill = READY_FILL if is_ready else WAITING_FILL
	style.radius = 10
	style.border_width = 3
	style.outline_width = 2
	style.padding = Vector2(5, 0)
	style.shadow_offset = Vector2(2, 3)
	tag.add_theme_stylebox_override("normal", style)
	tag.add_theme_color_override("font_color", INK)


func is_marked_ready(id: String) -> bool:
	return marked.get(id, false)


func entry_count() -> int:
	return slots.size()
