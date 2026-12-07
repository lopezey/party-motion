# Lobby strip showing tonight's games as numbered sticker chips, in play order.
# Chips that don't fit fold into a "+N MORE" chip; PICK GAMES opens the picker.
extends Control

const Art := preload("res://party motion/scripts/sticker_art.gd")
const TAG := Color("ff5c8a")

@onready var session: Node = get_node_or_null("/root/PartySession")


func _ready() -> void:
	resized.connect(queue_redraw)
	if session:
		session.changed.connect(queue_redraw)


func chip_width(title: String) -> float:
	return 34.0 + Art.text_width(title, 14) + 14.0


func _draw() -> void:
	if session == null:
		return
	var mid := size.y * 0.5
	var tag_width := Art.text_width("TONIGHT", 15) + 26.0
	Art.rect(self, Rect2(0, mid - 16, tag_width, 32), TAG, 16, 3, 2, Vector2(3, 4))
	draw_string(Art.font(), Vector2(13, mid + 5.5), "TONIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
	var x := tag_width + 12.0
	var picked: Array = session.picked
	for index in range(picked.size()):
		var game: Dictionary = session.game_info(picked[index])
		var width := chip_width(game["title"])
		var left := picked.size() - index - 1
		var more := "+%d MORE" % (left + 1)
		var reserve := Art.text_width(more, 14) + 34.0 if left > 0 else 0.0
		if x + width + reserve > size.x:
			Art.pill(self, Vector2(x + (Art.text_width(more, 14) + 26.0) * 0.5, mid), more, 14, Color.WHITE)
			return
		Art.rect(self, Rect2(x, mid - 16, width, 32), game["accent"], 16, 3, 2, Vector2(3, 4))
		draw_circle(Vector2(x + 17, mid), 11, Art.INK)
		draw_circle(Vector2(x + 17, mid), 9, Art.GOLD)
		var number := str(index + 1)
		draw_string(Art.font(), Vector2(x + 17 - Art.text_width(number, 13) * 0.5, mid + 5), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Art.INK)
		draw_string(Art.font(), Vector2(x + 34, mid + 5), game["title"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Art.INK)
		x += width + 8.0
