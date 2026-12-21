extends "res://scripts/weapon_models.gd".ReloadPose
## Camera-space framing study for the procedural AR-15. All poses are absolute
## so a cancelled reload can return to the original geometry in one sample.

var sleeve: Node3D
var sleeve_rest: Transform3D
var grip: Transform3D
var wrist: Vector3
var rear: Node3D
var rear_rest: Transform3D


func _init(root: Node3D) -> void:
	super(root)
	rear = root.get_node("Gloves/RightSleeve")
	rear_rest = rear.transform
	grip = hand.transform
	sleeve = root.get_node("Gloves/LeftSleeve")
	sleeve_rest = sleeve.transform
	wrist = grip.affine_inverse() * sleeve.position
	# The leather bridge now travels with the glove, including wrist rotation.
	var bridge := root.get_node("Gloves/Wrist") as Node3D
	var local := grip.affine_inverse() * bridge.transform
	bridge.reparent(hand, false)
	bridge.transform = local


func sample(t: float) -> void:
	var lift := smoothstep(0.0, 0.24, t) - smoothstep(0.72, 1.0, t)
	var reach := smoothstep(0.04, 0.25, t) - smoothstep(0.71, 0.9, t)
	var pull := smoothstep(0.25, 0.39, t) - smoothstep(0.56, 0.69, t)
	var kick := smoothstep(0.68, 0.76, t) - smoothstep(0.76, 0.86, t)
	model.transform = rest
	model.position += Vector3(0.005, 0.078, -0.10) * lift
	model.rotate_object_local(Vector3.BACK, -0.82 * lift)
	action.position = Vector3.BACK * 0.055 * kick

	# Keep the grip locked through extraction and seating. Curve away from
	# the rail on release instead of sliding the fingers through the barrel.
	magazine.position = Vector3(-0.018, -0.123, 0.008) * pull
	# Reuse the magazine below the frame. Return from farther left,
	# then align with the well before seating.
	var fetch := smoothstep(0.41, 0.49, t) - smoothstep(0.49, 0.57, t)
	var arc := smoothstep(0.47, 0.54, t) - smoothstep(0.54, 0.63, t)
	magazine.position += model.basis.inverse() * Vector3(-0.065 * arc, -0.285 * fetch, 0.045 * fetch)
	# Avoid a quaternion round trip when restoring the exact authored pose.
	hand.transform = grip
	if reach > 0.0:
		var hold := Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0.006, -0.129, -0.050))
		hand.transform = grip.interpolate_with(hold, reach)
	hand.position += magazine.position + Vector3(-0.05, -0.042, 0) * (4.0 * reach * (1.0 - reach))

	# Aim the cuff back toward the player's elbow as the rifle rolls.
	rear.transform = rear_rest
	sleeve.transform = sleeve_rest
	if lift > 0.0:
		rear.position += Vector3(0, 0.01, -0.012) * lift
		rear.basis = Basis.looking_at(model.basis.inverse() * Vector3(0.33, -0.34, 0.27) - rear.position, Vector3.UP)
		sleeve.position = hand.transform * wrist
		var elbow := model.basis.inverse() * Vector3(-0.33, -0.34, 0.27)
		sleeve.basis = Basis.looking_at(elbow - sleeve.position, Vector3.UP)
