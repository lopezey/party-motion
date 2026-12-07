# Saves a screenshot to work/<name>.png when a test runs with a window
# (no --headless). Headless runs skip it, so CI stays fast. Physics is driven
# by hand in the tests, so waiting here never advances the round.
extends RefCounted


static func take(tree: SceneTree, name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Let the scene-change curtain and GO banner clear first.
	await tree.create_timer(1.0).timeout
	await tree.process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://").path_join("../work/%s.png" % name)
	assert(tree.root.get_texture().get_image().save_png(path) == OK)
