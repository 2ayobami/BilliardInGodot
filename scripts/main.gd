extends Node3D

const BALL_RADIUS      := 0.02857
const BALL_MASS        := 0.165
const CUE_MASS         := 0.553

const TABLE_HALF_X     := 1.270
const TABLE_HALF_Z     := 0.635
const TABLE_TOP_Y      := 0.800
const FELT_Y           := TABLE_TOP_Y + 0.012

const POCKET_RADIUS    := 0.057
const POCKET_DEPTH     := -0.30

const CUE_LENGTH       := 1.45
const MAX_SHOOT_FORCE  := 80.0
const CHARGE_RATE      := 60.0

const CUE_MOVE_SPEED   := 1.2
const ANGLE_SPEED_H    := 90.0
const ANGLE_SPEED_V    := 40.0

var cue_ball        : RigidBody3D = null
var balls           : Array[RigidBody3D] = []
var cue_body        : RigidBody3D = null

var cue_pos         := Vector3.ZERO
var cue_yaw         := 0.0
var cue_pitch       := 3.0

var charge_time     := 0.0
var is_charging     := false
var balls_moving    := false

var label_power     : Label = null
var label_state     : Label = null

var pocket_positions : Array[Vector3] = []
var shoot_released := false

func _ready() -> void:
	_build_scene()
	_spawn_balls()
	_build_ui()

func _build_scene() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.3
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -150, 0)
	fill.light_energy = 0.4
	add_child(fill)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.06, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.28, 0.32)
	env.ambient_light_energy = 0.9
	env_node.environment = env
	add_child(env_node)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 2.8, 2.1)
	cam.rotation_degrees = Vector3(-53, 0, 0)
	cam.fov = 58
	add_child(cam)

	_build_table()
	_build_cue()

func _build_table() -> void:
	var table_root := Node3D.new()
	table_root.name = "Table"
	add_child(table_root)

	# Slate
	var slate := StaticBody3D.new()
	slate.name = "Slate"
	table_root.add_child(slate)
	slate.position = Vector3(0, TABLE_TOP_Y - 0.02, 0)

	var slate_col := CollisionShape3D.new()
	var slate_box := BoxShape3D.new()
	slate_box.size = Vector3(TABLE_HALF_X * 2, 0.04, TABLE_HALF_Z * 2)
	slate_col.shape = slate_box
	slate.add_child(slate_col)

	var slate_mesh := MeshInstance3D.new()
	var box_m := BoxMesh.new()
	box_m.size = slate_box.size
	slate_mesh.mesh = box_m
	var slate_mat := StandardMaterial3D.new()
	slate_mat.albedo_color = Color(0.07, 0.36, 0.11)
	slate_mat.roughness = 0.95
	slate_mesh.material_override = slate_mat
	slate.add_child(slate_mesh)

	var felt_phys := PhysicsMaterial.new()
	felt_phys.friction = 0.55
	felt_phys.bounce   = 0.05
	slate.physics_material_override = felt_phys

	# Rails
	var rail_phys := PhysicsMaterial.new()
	rail_phys.friction = 0.35
	rail_phys.bounce   = 0.75

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.32, 0.16, 0.04)
	wood_mat.roughness = 0.65

	var rail_h := 0.048
	var rail_t := 0.07

	var rails_data := [
		[ TABLE_HALF_X + rail_t * 0.5,  0.0,  rail_t,  TABLE_HALF_Z * 2 + rail_t * 2],
		[-(TABLE_HALF_X + rail_t * 0.5), 0.0,  rail_t,  TABLE_HALF_Z * 2 + rail_t * 2],
		[ 0.0,  TABLE_HALF_Z + rail_t * 0.5,  TABLE_HALF_X * 2,  rail_t],
		[ 0.0, -(TABLE_HALF_Z + rail_t * 0.5), TABLE_HALF_X * 2,  rail_t],
	]
	for rd in rails_data:
		var rail := StaticBody3D.new()
		rail.physics_material_override = rail_phys
		table_root.add_child(rail)
		rail.position = Vector3(rd[0], TABLE_TOP_Y + rail_h * 0.5, rd[1])
		var rc := CollisionShape3D.new()
		var rb := BoxShape3D.new()
		rb.size = Vector3(rd[2], rail_h, rd[3])
		rc.shape = rb
		rail.add_child(rc)
		var rm := MeshInstance3D.new()
		var rmm := BoxMesh.new()
		rmm.size = rb.size
		rm.mesh = rmm
		rm.material_override = wood_mat
		rail.add_child(rm)

	# Legs
	var leg_h := TABLE_TOP_Y - 0.02
	for lp in [
		Vector3( TABLE_HALF_X + 0.04, leg_h * 0.5,  TABLE_HALF_Z + 0.04),
		Vector3(-TABLE_HALF_X - 0.04, leg_h * 0.5,  TABLE_HALF_Z + 0.04),
		Vector3( TABLE_HALF_X + 0.04, leg_h * 0.5, -TABLE_HALF_Z - 0.04),
		Vector3(-TABLE_HALF_X - 0.04, leg_h * 0.5, -TABLE_HALF_Z - 0.04),
	]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.08, leg_h, 0.08)
		leg.mesh = lm
		leg.material_override = wood_mat
		leg.position = lp
		table_root.add_child(leg)

	# Pockets
	pocket_positions = [
		Vector3( TABLE_HALF_X, TABLE_TOP_Y,  TABLE_HALF_Z),
		Vector3(-TABLE_HALF_X, TABLE_TOP_Y,  TABLE_HALF_Z),
		Vector3( TABLE_HALF_X, TABLE_TOP_Y, -TABLE_HALF_Z),
		Vector3(-TABLE_HALF_X, TABLE_TOP_Y, -TABLE_HALF_Z),
		Vector3(0.0,           TABLE_TOP_Y,  TABLE_HALF_Z),
		Vector3(0.0,           TABLE_TOP_Y, -TABLE_HALF_Z),
	]
	var hole_mat := StandardMaterial3D.new()
	hole_mat.albedo_color = Color(0.02, 0.02, 0.02)
	hole_mat.roughness = 1.0
	for pp in pocket_positions:
		var pv := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius    = POCKET_RADIUS
		cyl.bottom_radius = POCKET_RADIUS
		cyl.height        = 0.025
		pv.mesh = cyl
		pv.material_override = hole_mat
		pv.position = Vector3(pp.x, pp.y + 0.013, pp.z)
		table_root.add_child(pv)

func _build_cue() -> void:
	cue_body = RigidBody3D.new()
	cue_body.name = "Cue"
	cue_body.mass = CUE_MASS
	cue_body.freeze = true
	cue_body.gravity_scale = 0.0
	add_child(cue_body)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.009
	cap.height = CUE_LENGTH
	col.shape = cap
	col.rotation_degrees = Vector3(0, 0, 90)
	cue_body.add_child(col)

	var tip_mat := StandardMaterial3D.new()
	tip_mat.albedo_color = Color(0.1, 0.5, 0.8)
	tip_mat.roughness = 0.35

	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.albedo_color = Color(0.80, 0.62, 0.32)
	shaft_mat.roughness = 0.28
	shaft_mat.metallic = 0.04

	var tip_mesh := MeshInstance3D.new()
	var tip_cyl := CylinderMesh.new()
	tip_cyl.top_radius    = 0.006
	tip_cyl.bottom_radius = 0.011
	tip_cyl.height        = CUE_LENGTH * 0.30
	tip_mesh.mesh = tip_cyl
	tip_mesh.material_override = tip_mat
	tip_mesh.position = Vector3(CUE_LENGTH * 0.35, 0.0, 0.0)
	tip_mesh.rotation_degrees = Vector3(0, 0, 90)
	cue_body.add_child(tip_mesh)

	var shaft_mesh := MeshInstance3D.new()
	var shaft_cyl := CylinderMesh.new()
	shaft_cyl.top_radius    = 0.011
	shaft_cyl.bottom_radius = 0.018
	shaft_cyl.height        = CUE_LENGTH * 0.72
	shaft_mesh.mesh = shaft_cyl
	shaft_mesh.material_override = shaft_mat
	shaft_mesh.position = Vector3(-CUE_LENGTH * 0.34, 0.0, 0.0)
	shaft_mesh.rotation_degrees = Vector3(0, 0, 90)
	cue_body.add_child(shaft_mesh)

	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.30
	phys_mat.bounce   = 0.10
	cue_body.physics_material_override = phys_mat

func _spawn_balls() -> void:
	for b in balls:
		if is_instance_valid(b):
			b.queue_free()
	balls.clear()
	cue_ball = null
	charge_time = 0.0
	is_charging = false

	cue_ball = _make_ball(Color(0.95, 0.95, 0.92),
						  Vector3(0.0, FELT_Y + BALL_RADIUS, TABLE_HALF_Z * 0.5))
	cue_ball.name = "CueBall"
	cue_ball.freeze = true
	cue_pos = Vector3(cue_ball.global_position.x, FELT_Y, cue_ball.global_position.z)
	balls.append(cue_ball)

	var colors := [
		Color(0.95, 0.85, 0.10), Color(0.10, 0.15, 0.80), Color(0.85, 0.10, 0.10),
		Color(0.55, 0.10, 0.65), Color(0.95, 0.45, 0.10), Color(0.10, 0.60, 0.15),
		Color(0.55, 0.05, 0.05), Color(0.12, 0.12, 0.12), Color(0.95, 0.85, 0.10),
		Color(0.10, 0.15, 0.80), Color(0.85, 0.10, 0.10), Color(0.55, 0.10, 0.65),
		Color(0.95, 0.45, 0.10), Color(0.10, 0.60, 0.15), Color(0.55, 0.05, 0.05),
	]
	var rack_tip_z := -TABLE_HALF_Z * 0.35
	var spacing    := BALL_RADIUS * 2.05
	var idx := 0
	for row in range(5):
		for col in range(row + 1):
			var xoff := (col - row * 0.5) * spacing
			var zoff := row * spacing * 0.866
			var ball := _make_ball(colors[idx],
								   Vector3(xoff, FELT_Y + BALL_RADIUS, rack_tip_z + zoff))
			ball.name = "Ball%d" % (idx + 1)
			balls.append(ball)
			idx += 1

	_update_cue_transform()

func _make_ball(color: Color, pos: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = BALL_MASS
	add_child(body)
	body.global_position = pos

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = BALL_RADIUS
	col.shape  = sph
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = BALL_RADIUS
	sm.height = BALL_RADIUS * 2
	mi.mesh   = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness    = 0.18
	mat.metallic     = 0.06
	mi.material_override = mat
	body.add_child(mi)

	var phys := PhysicsMaterial.new()
	phys.friction = 0.18
	phys.bounce   = 0.60
	body.physics_material_override = phys

	body.linear_damp  = 0.40
	body.angular_damp = 1.20
	return body

func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var vbox := VBoxContainer.new()
	vbox.position = Vector2(14, 14)
	canvas.add_child(vbox)

	label_state = Label.new()
	vbox.add_child(label_state)

	label_power = Label.new()
	vbox.add_child(label_power)

	var help := Label.new()
	help.text = "R = rerack"
	vbox.add_child(help)

func _process(delta: float) -> void:
	_check_balls_moving()
	_handle_aim(delta)
	_handle_cue_movement(delta)
	_handle_shoot(delta)
	_update_cue_transform()
	_check_pockets()
	_update_ui()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_R and event.pressed and not event.echo:
		_spawn_balls()
	if event is InputEventKey and event.physical_keycode == KEY_SPACE and not event.pressed:
		shoot_released = true

func _check_balls_moving() -> void:
	balls_moving = false
	for b in balls:
		if b == cue_ball:
			continue
		if is_instance_valid(b) and b.linear_velocity.length_squared() > 0.0004:
			balls_moving = true
			return

func _handle_aim(delta: float) -> void:
	if Input.is_physical_key_pressed(KEY_LEFT):
		cue_yaw -= ANGLE_SPEED_H * delta
	if Input.is_physical_key_pressed(KEY_RIGHT):
		cue_yaw += ANGLE_SPEED_H * delta
	if Input.is_physical_key_pressed(KEY_UP):
		cue_pitch = clampf(cue_pitch - ANGLE_SPEED_V * delta, 0.0, 25.0)
	if Input.is_physical_key_pressed(KEY_DOWN):
		cue_pitch = clampf(cue_pitch + ANGLE_SPEED_V * delta, 0.0, 25.0)

func _handle_cue_movement(delta: float) -> void:
	if balls_moving or not is_instance_valid(cue_ball) or is_charging:
		return
	if not cue_ball.freeze:
		return

	var yaw_rad := deg_to_rad(cue_yaw)
	var fwd     := Vector3(sin(yaw_rad),  0.0, cos(yaw_rad))
	var right   := Vector3(cos(yaw_rad),  0.0, -sin(yaw_rad))

	var move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):  move -= fwd
	if Input.is_physical_key_pressed(KEY_S):  move += fwd
	if Input.is_physical_key_pressed(KEY_A):  move -= right
	if Input.is_physical_key_pressed(KEY_D):  move += right

	if move.length_squared() < 0.0001:
		return

	cue_pos += move.normalized() * CUE_MOVE_SPEED * delta
	cue_pos.x = clampf(cue_pos.x, -TABLE_HALF_X + BALL_RADIUS * 3, TABLE_HALF_X - BALL_RADIUS * 3)
	cue_pos.z = clampf(cue_pos.z, -TABLE_HALF_Z + BALL_RADIUS * 3, TABLE_HALF_Z - BALL_RADIUS * 3)

	cue_ball.global_position = Vector3(cue_pos.x, FELT_Y + BALL_RADIUS, cue_pos.z)

func _handle_shoot(delta: float) -> void:
	if balls_moving or not is_instance_valid(cue_ball):
		shoot_released = false
		return

	if Input.is_physical_key_pressed(KEY_SPACE):
		is_charging = true
		charge_time = minf(charge_time + delta, MAX_SHOOT_FORCE / CHARGE_RATE)

	if shoot_released and is_charging:
		shoot_released = false
		is_charging = false
		var impulse := charge_time * CHARGE_RATE
		charge_time = 0.0

		var yaw_rad   := deg_to_rad(cue_yaw)
		var pitch_rad := deg_to_rad(cue_pitch)
		var shoot_dir := Vector3(-sin(yaw_rad), -sin(pitch_rad), -cos(yaw_rad)).normalized()

		cue_ball.freeze = false
		cue_ball.apply_central_impulse(shoot_dir * impulse)

		shoot_released = false
func _update_cue_transform() -> void:
	if not is_instance_valid(cue_body) or not is_instance_valid(cue_ball):
		return

	if not cue_ball.freeze:
		cue_pos = Vector3(cue_ball.global_position.x, FELT_Y, cue_ball.global_position.z)

	if not cue_ball.freeze and not balls_moving:
		cue_ball.freeze = true
		cue_ball.global_position = Vector3(cue_pos.x, FELT_Y + BALL_RADIUS, cue_pos.z)

	var pullback := 0.0
	if is_charging:
		pullback = (charge_time * CHARGE_RATE / MAX_SHOOT_FORCE) * 0.28

	var yaw_rad   := deg_to_rad(cue_yaw)
	var pitch_rad := deg_to_rad(cue_pitch)
	var aim_h     := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))

	var ball_contact := Vector3(
		cue_ball.global_position.x,
		FELT_Y + BALL_RADIUS,
		cue_ball.global_position.z
	)

	var tip_gap  := BALL_RADIUS * 1.15 + pullback
	var tip_pos  := ball_contact + aim_h * tip_gap
	tip_pos.y   += sin(pitch_rad) * tip_gap

	var butt_pos  := ball_contact + aim_h * (tip_gap + CUE_LENGTH)
	butt_pos.y   += sin(pitch_rad) * CUE_LENGTH

	cue_body.global_position = (tip_pos + butt_pos) * 0.5

	var local_x := (tip_pos - butt_pos).normalized()
	var ref_up  := Vector3.UP if abs(local_x.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var local_z := local_x.cross(ref_up).normalized()
	var local_y := local_z.cross(local_x).normalized()
	cue_body.global_basis = Basis(local_x, local_y, local_z)

func _check_pockets() -> void:
	var to_remove : Array[RigidBody3D] = []

	for ball in balls:
		if not is_instance_valid(ball):
			to_remove.append(ball)
			continue
		if ball.global_position.y < TABLE_TOP_Y + POCKET_DEPTH:
			to_remove.append(ball)
			continue
		for pp in pocket_positions:
			var dx := ball.global_position.x - pp.x
			var dz := ball.global_position.z - pp.z
			var pr := POCKET_RADIUS * 1.9
			if dx * dx + dz * dz < pr * pr:
				to_remove.append(ball)
				break

	for ball in to_remove:
		balls.erase(ball)
		var was_cue := (ball == cue_ball)
		if was_cue:
			cue_ball = null
		if is_instance_valid(ball):
			ball.queue_free()
		if was_cue:
			await get_tree().create_timer(1.5).timeout
			_respawn_cue_ball()

func _respawn_cue_ball() -> void:
	cue_ball = _make_ball(Color(0.95, 0.95, 0.92),
						  Vector3(0.0, FELT_Y + BALL_RADIUS, TABLE_HALF_Z * 0.5))
	cue_ball.name = "CueBall"
	cue_ball.freeze = true
	cue_pos = Vector3(cue_ball.global_position.x, FELT_Y, cue_ball.global_position.z)
	balls.append(cue_ball)

func _update_ui() -> void:
	if not is_instance_valid(label_state) or not is_instance_valid(label_power):
		return

	if not is_instance_valid(cue_ball):
		label_state.text = "Cue ball pocketed — respawning…"
	elif balls_moving:
		label_state.text = "Balls in motion…"
	else:
		label_state.text = "WASD: move  |  ← →: rotate  |  ↑ ↓: pitch  |  SPACE: charge & shoot  |  R: rerack"

	if is_charging:
		var pct := int(charge_time * CHARGE_RATE / MAX_SHOOT_FORCE * 100.0)
		label_power.text = "Power: %d%%  (release SPACE to shoot)" % pct
		label_power.modulate = Color(1.0, 1.0 - pct * 0.008, 0.05)
	else:
		label_power.text = "Hold SPACE to charge shot"
		label_power.modulate = Color(1.0, 1.0, 1.0)
