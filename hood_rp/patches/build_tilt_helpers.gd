

## HOOD RP (hood_rp mod.json, J80 built tilt): helpers for the build ghost's tilt, asked by our other
## build_tilt_* patches. They call parts/build_tilt.gd (Engine meta hood_rp_build_tilt); with no such part (not an RP
## client, or the remote players' controllers on a server) they give the game's own values.
func __hood_rp_tilt() -> Object:
	var t: Variant = Engine.get_meta(&"hood_rp_build_tilt") if Engine.has_meta(&"hood_rp_build_tilt") else null
	return t as Object if t is Object and is_instance_valid(t) else null


func __hood_rp_tilt_basis(basis: Basis, normal: Vector3) -> Basis:
	var t := __hood_rp_tilt()
	if t == null or not _is_local or _item == null:
		return basis
	return t.call(&"tilted", basis, normal, _item)


func __hood_rp_tilt_lift() -> Vector3:
	var t := __hood_rp_tilt()
	if t == null or not _is_local:
		return Vector3.ZERO
	return t.call(&"lift")


func __hood_rp_tilt_reset() -> void:
	var t := __hood_rp_tilt()
	if t != null and _is_local:
		t.call(&"reset")


func __hood_rp_tilt_yaw_from(target: Node3D) -> float:
	var t := __hood_rp_tilt()
	if t == null or not _is_local:
		return target.global_basis.orthonormalized().get_euler().y
	return t.call(&"yaw_from", target, _item)
