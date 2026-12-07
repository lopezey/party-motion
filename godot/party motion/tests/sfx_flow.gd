# Run with Godot --headless --path godot --script "res://party motion/tests/sfx_flow.gd".
# Every sound the game plays comes from a real audio file in assets/sfx.
extends SceneTree

const USED := ["pop", "tick", "go", "ding", "join", "whoosh", "horn", "fanfare", "warn"]


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Sfx test timed out"); quit(1))


func verify() -> void:
	var sfx: Node = root.get_node("Sfx")
	for sound in USED:
		assert(sfx.FILES.has(sound))
		var stream: AudioStream = sfx.streams[sound]
		assert(stream != null)
		# Files, not synthesized buffers.
		assert(not stream.resource_path.is_empty())
		assert(stream.resource_path.begins_with("res://party motion/assets/sfx/"))
		assert(stream.get_length() > 0.0)
	# Unknown names stay silent instead of erroring.
	sfx.play("nope")
	print("sfx_flow: PASS")
	quit(0)
