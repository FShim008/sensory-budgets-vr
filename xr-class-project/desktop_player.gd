extends CharacterBody3D
class_name DesktopPlayer

var speed = 3.0
var mouse_sense = 0.003
var cam: Camera3D

func _ready():
	# Create and setup the specific desktop camera
	cam = Camera3D.new()
	cam.name = "DesktopCamera"
	cam.current = true
	cam.position = Vector3(0, 1.6, 0)
	add_child(cam)
	
	# Add a collision hull so the player can't walk through walls/furniture
	var col = CollisionShape3D.new()
	var cap = CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.6
	col.shape = cap
	col.position = Vector3(0, 0.8, 0) # Center the capsule
	add_child(col)
	
	# Capture mouse to look around
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	# Create a simple center crosshair so the user knows where they are aiming
	var canvas = CanvasLayer.new()
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var dot = ColorRect.new()
	dot.custom_minimum_size = Vector2(4, 4)
	dot.color = Color(1, 1, 1, 0.8) # Semi-transparent white square
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	center.add_child(dot)
	canvas.add_child(center)
	add_child(canvas)

func _unhandled_input(event):
	# Escape to free mouse, Click to recapture
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			_try_grab()
			
	# Mouselook
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sense)
		cam.rotate_x(-event.relative.y * mouse_sense)
		# Clamp looking straight up or down
		cam.rotation.x = clamp(cam.rotation.x, -1.5, 1.5)

func _physics_process(delta):
	# Skip movement if mouse isn't captured
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
		
	var dir = Vector3.ZERO
	if Input.is_key_pressed(KEY_W): dir -= global_transform.basis.z
	if Input.is_key_pressed(KEY_S): dir += global_transform.basis.z
	if Input.is_key_pressed(KEY_A): dir -= global_transform.basis.x
	if Input.is_key_pressed(KEY_D): dir += global_transform.basis.x
	
	# Keep movement horizontally flat
	dir.y = 0
	
	if dir.length_squared() > 0:
		dir = dir.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
	else:
		velocity.x = 0
		velocity.z = 0
		
	# Apply basic gravity
	if not is_on_floor():
		velocity.y -= 9.8 * delta
		
	move_and_slide()

func _try_grab():
	# Fire an invisible 5-meter raycast from the camera center
	var space = get_world_3d().direct_space_state
	var q = PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_transform.basis.z * 5.0)
	q.collision_mask = 0xFFFFFFFF # Hit any layer
	
	var res = space.intersect_ray(q)
	if res and res.collider is SemanticObject:
		var obj = res.collider
		# Simulate a VR grab by directly triggering the object's pickup handler
		obj._on_picked_up(null)
