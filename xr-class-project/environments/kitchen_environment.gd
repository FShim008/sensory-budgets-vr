class_name KitchenEnvironment
extends EnvironmentBuilder
## Galley kitchen: central island, refrigerator, stove + range hood,
## sink/counter run, upper cabinets, ceiling lights.
##
## Different occlusion topology from the workshop. Same task structure
## (find-and-collect-while-avoiding) so the only thing varying between
## environments is the spatial layout. Generalizability claim hinges on this.

func build(parent: Node, center: Vector3) -> void:
	_setup_env_root(parent, center, "Kitchen")

	# Slightly cooler floor + ceiling than the workshop
	_add_floor_ceiling(Color(0.78, 0.74, 0.68), Color(0.95, 0.94, 0.92))
	_add_walls(Color(0.85, 0.83, 0.78))

	var counter_mat := StandardMaterial3D.new()
	counter_mat.albedo_color = Color(0.92, 0.90, 0.85)
	counter_mat.roughness = 0.4
	counter_mat.metallic = 0.1
	var cabinet_mat := StandardMaterial3D.new()
	cabinet_mat.albedo_color = Color(0.55, 0.45, 0.35)
	cabinet_mat.roughness = 0.7
	var stainless_mat := StandardMaterial3D.new()
	stainless_mat.albedo_color = Color(0.75, 0.77, 0.80)
	stainless_mat.roughness = 0.3
	stainless_mat.metallic = 0.6
	var stove_mat := StandardMaterial3D.new()
	stove_mat.albedo_color = Color(0.20, 0.20, 0.22)
	stove_mat.roughness = 0.5
	stove_mat.metallic = 0.3

	# Central island (primary occlusion barrier) — slightly off-center
	_add_furniture(room_center + Vector3(0.0, 0.45, 0.0), Vector3(2.0, 0.9, 0.9), cabinet_mat)
	_add_furniture_visual(room_center + Vector3(0.0, 0.92, 0.0), Vector3(2.1, 0.04, 1.0), counter_mat)

	# Refrigerator (NE corner) — tall, blocks sightlines
	_add_furniture(room_center + Vector3(2.3, 0.95, -2.3), Vector3(0.7, 1.9, 0.7), stainless_mat)

	# Stove + range hood (N wall)
	_add_furniture(room_center + Vector3(-1.5, 0.45, -2.65), Vector3(0.8, 0.9, 0.6), stove_mat)
	_add_furniture_visual(room_center + Vector3(-1.5, 0.92, -2.65), Vector3(0.85, 0.04, 0.65), stove_mat)
	# Range hood overhead (visual only — won't be a spawn surface)
	_add_furniture_visual(room_center + Vector3(-1.5, 1.85, -2.65), Vector3(0.85, 0.4, 0.5), stainless_mat)

	# Counter run along N wall (left of stove)
	_add_furniture(room_center + Vector3(0.5, 0.45, -2.65), Vector3(1.2, 0.9, 0.6), cabinet_mat)
	_add_furniture_visual(room_center + Vector3(0.5, 0.92, -2.65), Vector3(1.25, 0.04, 0.65), counter_mat)

	# Sink/counter (W wall)
	_add_furniture(room_center + Vector3(-2.65, 0.45, 0.5), Vector3(0.6, 0.9, 1.4), cabinet_mat)
	_add_furniture_visual(room_center + Vector3(-2.65, 0.92, 0.5), Vector3(0.65, 0.04, 1.45), counter_mat)
	# Sink basin recess (visual only)
	_add_furniture_visual(room_center + Vector3(-2.65, 0.86, 0.5), Vector3(0.40, 0.05, 0.50), stainless_mat)

	# Upper cabinets (N wall, above counter run)
	_add_furniture_visual(room_center + Vector3(0.5, 1.85, -2.85), Vector3(1.25, 0.5, 0.35), cabinet_mat)
	_add_static_collision(room_center + Vector3(0.5, 1.85, -2.85), Vector3(1.25, 0.5, 0.35))
	# Upper cabinet (W wall)
	_add_furniture_visual(room_center + Vector3(-2.85, 1.85, 0.5), Vector3(0.35, 0.5, 1.45), cabinet_mat)
	_add_static_collision(room_center + Vector3(-2.85, 1.85, 0.5), Vector3(0.35, 0.5, 1.45))

	# Small dining nook (SW corner)
	_add_furniture(room_center + Vector3(-2.0, 0.375, 2.2), Vector3(1.0, 0.75, 0.7), cabinet_mat)
	_add_furniture_visual(room_center + Vector3(-2.0, 0.79, 2.2), Vector3(1.05, 0.04, 0.75), counter_mat)

	# Pantry shelf (E wall)
	_add_furniture_visual(room_center + Vector3(2.85, 1.4, 0.5), Vector3(0.3, 0.04, 1.6), cabinet_mat)
	_add_static_collision(room_center + Vector3(2.85, 1.4, 0.5), Vector3(0.3, 0.04, 1.6))
	_add_furniture_visual(room_center + Vector3(2.85, 0.7, 0.5), Vector3(0.3, 0.04, 1.6), cabinet_mat)
	_add_static_collision(room_center + Vector3(2.85, 0.7, 0.5), Vector3(0.3, 0.04, 1.6))

	_add_ceiling_lights([
		room_center + Vector3(-1.0, WALL_HEIGHT - 0.15, -1.0),
		room_center + Vector3( 1.0, WALL_HEIGHT - 0.15, -1.0),
		room_center + Vector3(-1.0, WALL_HEIGHT - 0.15,  1.0),
		room_center + Vector3( 1.0, WALL_HEIGHT - 0.15,  1.0),
	])

	# Use a warm-tone start marker so the kitchen doesn't visually mimic the workshop
	_add_start_marker(Color(1.0, 0.6, 0.2, 0.7))


func define_spawn_zones() -> Array:
	var c := room_center
	var zones: Array = []
	# Reachable surfaces
	zones.append({"origin": c + Vector3(0.0,   0.945,  0.0), "size": Vector3(1.6, 0.1, 0.7),  "reachable": true,  "label": "island_top"})
	zones.append({"origin": c + Vector3(0.5,   0.945, -2.6), "size": Vector3(1.0, 0.1, 0.45), "reachable": true,  "label": "counter_N"})
	zones.append({"origin": c + Vector3(-2.6,  0.945,  0.5), "size": Vector3(0.45, 0.1, 1.2), "reachable": true,  "label": "counter_W"})
	zones.append({"origin": c + Vector3(-1.5,  0.945, -2.6), "size": Vector3(0.55, 0.1, 0.4), "reachable": true,  "label": "stove_top"})
	zones.append({"origin": c + Vector3(-2.0,  0.815,  2.2), "size": Vector3(0.85, 0.1, 0.55), "reachable": true,  "label": "dining_nook"})
	zones.append({"origin": c + Vector3(2.85,  0.745, 0.5),  "size": Vector3(0.20, 0.1, 1.4), "reachable": true,  "label": "pantry_low"})
	zones.append({"origin": c + Vector3(1.0,   0.05,   1.8), "size": Vector3(0.8, 0.05, 0.8), "reachable": true,  "label": "floor_SE"})
	zones.append({"origin": c + Vector3(-1.0,  0.05,   1.5), "size": Vector3(0.8, 0.05, 0.8), "reachable": true,  "label": "floor_SW"})
	# Background-only (high pantry shelf, top of fridge)
	zones.append({"origin": c + Vector3(2.85,  1.42,   0.5), "size": Vector3(0.20, 0.1, 1.4), "reachable": false, "label": "pantry_high"})
	zones.append({"origin": c + Vector3(2.3,   1.95, -2.3),  "size": Vector3(0.55, 0.1, 0.55), "reachable": false, "label": "fridge_top"})
	return zones
