## HOOD RP, By Rekington. All rights reserved (private test build, see LICENSE). The placer for views/kidnap.gd: a child node that runs after the player in the physics
## frame and asks the kidnap view to place a held captive in front of the captor.
extends Node

var owner_view: Object


func _physics_process(_d: float) -> void:
	if owner_view != null and is_instance_valid(owner_view):
		owner_view.call(&"place")
