class_name EnvironmentBuilder
extends RefCounted
## Common interface for procedurally-built environments.
##
## A concrete environment (workshop, kitchen, …) extends this class and
## implements `build()` and `define_spawn_zones()`. The game manager calls
## `build()` to construct geometry/lighting/static-collision, then calls
## `define_spawn_zones()` to obtain the AABB list for object placement.
##
## All concrete environments must:
##   - Build a 6m × 6m enclosed room centered at `room_center`
##   - Add a start marker at the player's feet
##   - Provide ≥ 6 reachable spawn zones so 18 objects can place without overlap
##   - Place furniture that creates real occlusion / sightline breaks

const ROOM_SIZE := 6.0
const WALL_HEIGHT := 3.0
const WALL_THICKNESS := 0.12

var room_center := Vector3.ZERO
var parent_node: Node = null
var env_root: Node3D = null


func build(_parent: Node, _center: Vector3) -> void:
	push_error("EnvironmentBuilder.build() must be overridden")


func define_spawn_zones() -> Array:
	push_error("EnvironmentBuilder.define_spawn_zones() must be overridden")
	return []


## Concrete builders should call this at the start of build() so all geometry
## becomes a child of env_root. Cleanup() then queue_free()s the whole subtree.
func _setup_env_root(parent: Node, center: Vector3, env_name: String) -> void:
	parent_node = parent
	room_center = center
	env_root = Node3D.new()
	env_root.name = "Environment_" + env_name
	parent_node.add_child(env_root)


func cleanup() -> void:
	if is_instance_valid(env_root):
		env_root.queue_free()
		env_root = null


# ============================================================================
# Shared helpers (used by all concrete builders)
# ============================================================================
func _add_furniture(pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	env_root.add_child(mesh_inst)
	_add_static_collision(pos, size)


func _add_furniture_visual(pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	env_root.add_child(mesh_inst)


func _add_static_collision(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = pos
	env_root.add_child(body)


func _add_floor_ceiling(floor_color: Color, ceil_color: Color) -> void:
	var floor_mesh := MeshInstance3D.new()
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(ROOM_SIZE, 0.05, ROOM_SIZE)
	floor_mesh.mesh = floor_box
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = floor_color
	floor_mat.roughness = 0.9
	floor_mesh.material_override = floor_mat
	floor_mesh.position = room_center + Vector3(0, -0.025, 0)
	env_root.add_child(floor_mesh)
	_add_static_collision(room_center + Vector3(0, -0.025, 0), Vector3(ROOM_SIZE, 0.05, ROOM_SIZE))

	var ceil_mesh := MeshInstance3D.new()
	var ceil_box := BoxMesh.new()
	ceil_box.size = Vector3(ROOM_SIZE, 0.1, ROOM_SIZE)
	ceil_mesh.mesh = ceil_box
	var ceil_mat := StandardMaterial3D.new()
	ceil_mat.albedo_color = ceil_color
	ceil_mesh.material_override = ceil_mat
	ceil_mesh.position = room_center + Vector3(0, WALL_HEIGHT, 0)
	env_root.add_child(ceil_mesh)


func _add_walls(wall_color: Color) -> void:
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = wall_color
	wall_mat.roughness = 0.85
	var half := ROOM_SIZE * 0.5
	var configs := [
		[Vector3(0, WALL_HEIGHT * 0.5, -half), Vector3(ROOM_SIZE, WALL_HEIGHT, WALL_THICKNESS)],
		[Vector3(0, WALL_HEIGHT * 0.5,  half), Vector3(ROOM_SIZE, WALL_HEIGHT, WALL_THICKNESS)],
		[Vector3(-half, WALL_HEIGHT * 0.5, 0), Vector3(WALL_THICKNESS, WALL_HEIGHT, ROOM_SIZE)],
		[Vector3( half, WALL_HEIGHT * 0.5, 0), Vector3(WALL_THICKNESS, WALL_HEIGHT, ROOM_SIZE)],
	]
	for cfg in configs:
		var wall := MeshInstance3D.new()
		var wbox := BoxMesh.new()
		wbox.size = cfg[1]
		wall.mesh = wbox
		wall.material_override = wall_mat
		wall.position = room_center + cfg[0]
		env_root.add_child(wall)
		_add_static_collision(room_center + cfg[0], cfg[1])


func _add_ceiling_lights(positions: Array) -> void:
	for lpos in positions:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.95, 0.85)
		light.light_energy = 1.8
		light.omni_range = 5.0
		light.shadow_enabled = true
		light.position = lpos
		env_root.add_child(light)
		var fixture := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(0.6, 0.04, 0.15)
		fixture.mesh = fbox
		var fix_mat := StandardMaterial3D.new()
		fix_mat.albedo_color = Color(0.9, 0.9, 0.9)
		fix_mat.emission_enabled = true
		fix_mat.emission = Color(1.0, 0.95, 0.85)
		fix_mat.emission_energy_multiplier = 1.5
		fixture.material_override = fix_mat
		fixture.position = lpos
		env_root.add_child(fixture)


func _add_start_marker(color: Color = Color(0.1, 0.8, 0.8, 0.7)) -> void:
	var marker := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.4
	torus.outer_radius = 0.55
	torus.rings = 32
	torus.ring_segments = 16
	marker.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker.material_override = mat
	marker.position = room_center + Vector3(0, -0.27, 0)
	marker.rotation_degrees.x = 90.0
	env_root.add_child(marker)
