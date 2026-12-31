class_name DeployedCrashLoggerHook
extends Node

static func install(root: Node = null) -> void:
	if root == null:
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null:
			return
		root = tree.root
	if root.has_node("CrashLogger"):
		return
	var logger := DeployedCrashLogger.new()
	logger.name = "CrashLogger"
	root.add_child(logger)

static func capture_tree_error(tag: String, message: String, context: Dictionary = {}) -> void:
	install()
	DeployedCrashLogger.log_error(tag, message, context)
