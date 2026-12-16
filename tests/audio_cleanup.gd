extends RefCounted


## With --fixed-fps the scene may quit before the dummy audio driver's next
## real-time mix. Release looping sources and let the mixer retire its voices.
static func drain(tree: SceneTree) -> void:
	tree.unload_current_scene()
	for player in tree.root.get_node("AudioManager").get_children():
		if player is AudioStreamPlayer:
			player.stop()
	await tree.process_frame
	OS.delay_msec(150)
	await tree.process_frame
