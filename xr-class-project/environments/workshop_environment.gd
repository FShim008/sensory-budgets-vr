class_name WorkshopEnvironment
extends EnvironmentBuilder
## Workshop-lab hybrid: central workbench, tool cart, storage divider,
## corner table, north + east wall shelves, ceiling lights.
##
## Original geometry from game_manager.gd::_build_room — refactored here so
## the kitchen variant can sit alongside it under the same interface.

func build(parent: Node, center: Vector3) -> void:
	_setup_env_root(parent, center, "Workshop")

	_add_floor_ceiling(Color(0.30, 0.28, 0.25), Color(0.85, 0.82, 0.78))
	_add_walls(Color(0.55, 0.52, 0.48))

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.45, 0.30, 0.15)
	wood_mat.roughness = 0.7
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.40, 0.42, 0.44)
	metal_mat.roughness = 0.5
	metal_mat.metallic = 0.3
	var shelf_mat := StandardMaterial3D.new()
	shelf_mat.albedo_color = Color(0.38, 0.36, 0.34)

	# Central workbench
	_add_furniture(room_center + Vector3(0.3, 0.375, -0.5), Vector3(1.6, 0.75, 0.8), wood_mat)
	_add_furniture_visual(room_center + Vector3(0.3, 0.79, -0.5), Vector3(1.7, 0.04, 0.9), wood_mat)

	# Tool cart (SE)
	_add_furniture(room_center + Vector3(1.8, 0.6, 1.0), Vector3(0.6, 1.2, 0.6), metal_mat)

	# Storage divider (W)
	_add_furniture(room_center + Vector3(-1.5, 0.75, 0.0), Vector3(0.2, 1.5, 1.2), metal_mat)

	# Corner table (SW)
	_add_furniture(room_center + Vector3(-2.0, 0.375, 2.0), Vector3(1.0, 0.75, 0.6), wood_mat)
	_add_furniture_visual(room_center + Vector3(-2.0, 0.79, 2.0), Vector3(1.1, 0.04, 0.7), wood_mat)

	# North wall shelves (2 tiers)
	_add_furniture_visual(room_center + Vector3(0.0, 1.2, -2.8), Vector3(3.0, 0.04, 0.4), shelf_mat)
	_add_static_collision(room_center + Vector3(0.0, 1.2, -2.8), Vector3(3.0, 0.04, 0.4))
	_add_furniture_visual(room_center + Vector3(0.0, 2.0, -2.8), Vector3(3.0, 0.04, 0.4), shelf_mat)
	_add_static_collision(room_center + Vector3(0.0, 2.0, -2.8), Vector3(3.0, 0.04, 0.4))
	for ux in [-1.4, 1.4]:
		_add_furniture_visual(room_center + Vector3(ux, 1.6, -2.85), Vector3(0.04, 1.8, 0.06), shelf_mat)

	# East wall shelf
	_add_furniture_visual(room_center + Vector3(2.8, 1.2, -0.5), Vector3(0.4, 0.04, 2.0), shelf_mat)
	_add_static_collision(room_center + Vector3(2.8, 1.2, -0.5), Vector3(0.4, 0.04, 2.0))

	_add_ceiling_lights([
		room_center + Vector3(-1.2, WALL_HEIGHT - 0.15, -1.2),
		room_center + Vector3( 1.2, WALL_HEIGHT - 0.15, -1.2),
		room_center + Vector3(-1.2, WALL_HEIGHT - 0.15,  1.2),
		room_center + Vector3( 1.2, WALL_HEIGHT - 0.15,  1.2),
	])
	_add_start_marker()


func define_spawn_zones() -> Array:
	var c := room_center
	var zones: Array = []
	zones.append({"origin": c + Vector3(0.3,   0.885, -0.5), "size": Vector3(1.2, 0.1, 0.5),  "reachable": true,  "label": "workbench_top"})
	zones.append({"origin": c + Vector3(-2.0,  0.885,  2.0), "size": Vector3(0.7, 0.1, 0.4),  "reachable": true,  "label": "corner_table_SW"})
	zones.append({"origin": c + Vector3(0.0,   1.295, -2.7), "size": Vector3(2.4, 0.1, 0.25), "reachable": true,  "label": "shelf_N_low"})
	zones.append({"origin": c + Vector3(2.7,   1.295, -0.5), "size": Vector3(0.25, 0.1, 1.6), "reachable": true,  "label": "shelf_E"})
	zones.append({"origin": c + Vector3(-1.0,  0.05,  -1.5), "size": Vector3(0.8, 0.05, 0.8), "reachable": true,  "label": "floor_NW"})
	zones.append({"origin": c + Vector3(1.5,   0.05,   1.8), "size": Vector3(0.8, 0.05, 0.8), "reachable": true,  "label": "floor_SE"})
	zones.append({"origin": c + Vector3(2.0,   1.25,   1.0), "size": Vector3(0.5, 0.1, 0.5),  "reachable": true,  "label": "tool_cart_top"})
	zones.append({"origin": c + Vector3(0.0,   2.05, -2.7),  "size": Vector3(2.4, 0.1, 0.25), "reachable": false, "label": "shelf_N_high"})
	return zones
