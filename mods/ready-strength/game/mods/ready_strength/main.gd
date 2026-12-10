extends Node

func _enter_tree() -> void:
	Engine.set_meta("community_ready_strength", true)

func _exit_tree() -> void:
	Engine.remove_meta("community_ready_strength")
