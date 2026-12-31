class_name InfrastructureNode
extends Node3D

enum NodeType { GENERATOR, ANTENNA_TAP, BUNKER_LIGHTS, WIRED_EXPLOSIVE }

@export var node_type: NodeType = NodeType.GENERATOR
@export var wire_required_meters: float = 5.0
@export var requires_battery: bool = false
@export var requires_fuel: bool = false

var is_powered: bool = false
var is_wired: bool = false
var current_wire_meters: float = 0.0
var connected_to: Node3D = null

signal state_changed(active: bool)

func try_connect_wire(meters_provided: float) -> float:
    var needed := wire_required_meters - current_wire_meters
    var used := minf(meters_provided, needed)
    current_wire_meters += used
    if current_wire_meters >= wire_required_meters:
        is_wired = true
        _check_activation()
    return used # Return meters consumed from player inventory

func try_insert_power(item_id: String) -> bool:
    if requires_battery and item_id == "car_battery":
        requires_battery = false
        _check_activation()
        return true
    if requires_fuel and item_id == "fuel_can":
        requires_fuel = false
        _check_activation()
        return true
    return false

func _check_activation() -> void:
    if is_wired and not requires_battery and not requires_fuel:
        is_powered = true
        emit_signal("state_changed", true)
        if node_type == NodeType.ANTENNA_TAP:
            print("Antenna feedline complete — radio range boosted!")
        elif node_type == NodeType.BUNKER_LIGHTS:
            print("Bunker/hut lights online!")
        elif node_type == NodeType.GENERATOR:
            print("Generator running!")
        elif node_type == NodeType.WIRED_EXPLOSIVE:
            print("Explosive wired and armed!")
