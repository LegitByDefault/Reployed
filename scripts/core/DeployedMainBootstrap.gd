class_name DeployedMainBootstrap
extends Node

@export var coordinator_path: NodePath = NodePath("Coordinator")
@export var frontend_layer_path: NodePath = NodePath("FrontendLayer")
@export var hud_layer_path: NodePath = NodePath("HudLayer")

var coordinator: DeployedShellCoordinator
var frontend_layer: CanvasLayer
var hud_layer: CanvasLayer

func _ready() -> void:
	coordinator = get_node_or_null(coordinator_path) as DeployedShellCoordinator
	frontend_layer = get_node_or_null(frontend_layer_path) as CanvasLayer
	hud_layer = get_node_or_null(hud_layer_path) as CanvasLayer

	show_frontend()

	if coordinator != null and coordinator.shell != null:
		coordinator.shell.match_launch_requested.connect(_on_match_started)
		coordinator.shell.lan_join_requested.connect(_on_lan_joined)

func show_frontend() -> void:
	if frontend_layer != null:
		frontend_layer.visible = true
	if hud_layer != null:
		hud_layer.visible = false

func show_hud() -> void:
	if frontend_layer != null:
		frontend_layer.visible = false
	if hud_layer != null:
		hud_layer.visible = true

func _on_match_started(_role: DeployedFrontendShell.AccessRole, _seed_value: int, _max_players: int, _map_id: String) -> void:
	show_hud()

func _on_lan_joined(_host_ip: String, _port: int) -> void:
	show_hud()
