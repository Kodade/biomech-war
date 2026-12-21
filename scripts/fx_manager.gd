class_name FxManager
extends RefCounted
## Visual FX helper for BioMech War (Godot 4.3+).
## Spawns bullet impact sparks, concrete dust puffs, bullet tracers, and explosions.
##
## v0.2.3 performance notes (why this file looks the way it does):
##   * Meshes, particle process materials and StandardMaterial3Ds that never change
##     after creation are built ONCE and shared by every effect (see _shared_*()).
##     Before, every bullet impact allocated ~4 fresh resources, which caused GC /
##     shader-pipeline hitches during heavy firefights.
##   * Bullet impacts are POOLED. Each scene gets one hidden "FxImpactPool" node
##     holding a fixed ring of particle emitters and a small, capped set of flash
##     lights (MAX_IMPACT_LIGHTS). A new impact re-uses the OLDEST emitter / light
##     instead of creating new nodes, so a full-auto mag dump never adds nodes.
##   * Realism frags share the impact rings. Legacy retains its original burst.

const Rollout := preload("res://scripts/realism/rollout.gd")
const Emitter := preload("res://scripts/realism/impact_emitter.gd")
const Trail := preload("res://scripts/realism/impact_trail.gd")

## Maximum simultaneous dynamic impact OmniLight3D flashes per scene.
## Extra impacts steal the light that has been glowing the longest.
const MAX_IMPACT_LIGHTS: int = 6
## Pooled particle emitters per surface kind (metal sparks / concrete dust).
const IMPACT_EMITTERS_PER_KIND: int = 12
## Name of the pool node created under the FX parent (usually current_scene).
const IMPACT_POOL_NODE_NAME: String = "FxImpactPool"

## How long a bullet tracer beam stays visible, in seconds.
const TRACER_LIFETIME: float = 0.045
const TRACER_THICKNESS: float = 0.018

# ---------------------------------------------------------------------------
# Shared immutable resources (created lazily on first use, then re-used forever).
# GDScript static vars require Godot 4.1+, which our 4.3+ target satisfies.
# ---------------------------------------------------------------------------
static var _spark_mesh: BoxMesh = null
static var _spark_mat: StandardMaterial3D = null
static var _spark_proc: ParticleProcessMaterial = null
static var _dust_mesh: SphereMesh = null
static var _dust_mat: StandardMaterial3D = null
static var _dust_proc: ParticleProcessMaterial = null
static var _tracer_mesh: BoxMesh = null
static var _tracer_mat: StandardMaterial3D = null
static var _explosion_sphere_mesh: SphereMesh = null
static var _explosion_spark_mesh: BoxMesh = null
static var _explosion_spark_mat: StandardMaterial3D = null
static var _explosion_proc: ParticleProcessMaterial = null


## Read armor before applying damage. A head area belongs to its character.
static func impact_category(collider: Object, target: Object = null) -> String:
	if target == null and collider is CharacterBody3D:
		target = collider
	if target != null and "armor" in target and target.armor > 0.0:
		return "armor"
	if target is CharacterBody3D:
		return "metal" if target.is_in_group("biomech_bot") else "flesh"
	var node := collider as Node
	var hint := ""
	for depth in 3:
		if node == null:
			break
		if node.has_meta("audio_surface"):
			var tag := _surface_hint(str(node.get_meta("audio_surface")))
			if tag != "":
				return tag
		if hint == "":
			for group in node.get_groups():
				hint = _surface_hint(str(group))
				if hint != "":
					break
		if hint == "":
			hint = _surface_hint(str(node.name))
		if hint == "" and depth == 0:
			for child in node.get_children():
				if child is MeshInstance3D and child.mesh and child.mesh.get_surface_count() > 0:
					var mat: Material = child.get_active_material(0)
					if mat:
						hint = _surface_hint(mat.resource_name + " " + mat.resource_path.get_file())
						if hint != "":
							break
		node = node.get_parent()
	return hint if hint != "" else "concrete"


static func _surface_hint(value: String) -> String:
	var label := value.to_lower()
	for key in ["metal", "steel", "iron", "grate", "armor", "flesh", "rubble", "gravel", "debris", "concrete"]:
		if label.contains(key):
			if key in ["steel", "iron", "grate"]:
				return "metal"
			if key in ["gravel", "debris"]:
				return "rubble"
			return key
	return ""


static func sparks_for(category: String) -> bool:
	return category in ["metal", "armor"]


## Use the same bounded contacts, in the same order, on every machine.
static func select_impacts(impacts: Array, limit: int) -> Array:
	var selected: Array = []
	for category in ["armor", "flesh", "metal", "rubble", "concrete"]:
		for entry in impacts:
			if entry.category == category:
				selected.append(entry)
				if selected.size() >= limit:
					return selected
	return selected


static func spawn_impact_batch(parent: Node, impacts: Array) -> void:
	if parent == null or impacts.is_empty():
		return
	var pool := _get_impact_pool(parent)
	for i in impacts.size():
		var entry: Dictionary = impacts[i]
		# A soft hit uses the character's damage flash and flinch, never a wall decal.
		if entry.category == "flesh":
			continue
		var normal: Vector3 = entry.normal.normalized()
		if pool.enhanced and normal.is_zero_approx():
			normal = Vector3.UP
		pool.emit_impact(entry.position + normal * 0.02, normal, entry.category, i == 0)


## Draws short-lived bullet tracer beams from `from_pos` to each point in `to_points`.
## All beams share one unit-length mesh and one material (scaled per beam) and are
## grouped under a single container that frees itself with one timer.
static func spawn_tracers(parent: Node, from_pos: Vector3, to_points: PackedVector3Array) -> void:
	if to_points.is_empty() or parent == null or not is_instance_valid(parent) or parent.get_tree() == null:
		return
	var container: Node3D = null
	for to_pos in to_points:
		var dist: float = from_pos.distance_to(to_pos)
		if dist < 0.2:
			continue
		if container == null:
			container = Node3D.new()
			container.name = "Tracers"
			parent.add_child(container)
		var beam := MeshInstance3D.new()
		beam.mesh = _shared_tracer_mesh()
		beam.material_override = _shared_tracer_mat()
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(beam)
		beam.global_position = from_pos.lerp(to_pos, 0.5)
		if absf(from_pos.direction_to(to_pos).dot(Vector3.UP)) < 0.99:
			beam.look_at(to_pos, Vector3.UP)
		# Unit-length mesh along local Z, stretched to the beam length.
		beam.scale = Vector3(1.0, 1.0, dist)
	if container != null:
		container.get_tree().create_timer(TRACER_LIFETIME).timeout.connect(container.queue_free)


## Only presentation changes here. The legacy shockwave below keeps its
## original radius while the new burst stays close to the contact.
static func spawn_explosion_fx(parent: Node, pos: Vector3, radius: float) -> void:
	if parent == null or not is_instance_valid(parent) or parent.get_tree() == null:
		return

	if Rollout.enabled():
		_get_impact_pool(parent).detonate(pos)
		return

	var safe_radius: float = max(radius, 1.5)

	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos

	# 1. Expanding fiery shockwave sphere (shared mesh; the material is per-explosion
	#    because its alpha/emission are tweened below).
	var sphere_mesh_instance := MeshInstance3D.new()
	sphere_mesh_instance.mesh = _shared_explosion_sphere_mesh()
	sphere_mesh_instance.scale = Vector3.ONE * 0.25
	sphere_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var sphere_mat := StandardMaterial3D.new()
	sphere_mat.albedo_color = Color(1.0, 0.55, 0.15, 0.88)
	sphere_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sphere_mat.emission_enabled = true
	sphere_mat.emission = Color(1.0, 0.42, 0.06)
	sphere_mat.emission_energy_multiplier = 5.0
	sphere_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere_mesh_instance.material_override = sphere_mat
	root.add_child(sphere_mesh_instance)

	var shock_tween := sphere_mesh_instance.create_tween()
	shock_tween.set_parallel(true)
	shock_tween.tween_property(
		sphere_mesh_instance,
		"scale",
		Vector3.ONE * (safe_radius * 0.82),
		0.30
	).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	shock_tween.tween_property(sphere_mat, "albedo_color:a", 0.0, 0.30)
	shock_tween.tween_property(sphere_mat, "emission_energy_multiplier", 0.0, 0.30)

	# 2. Bright omnidirectional flash light
	var flash_light := OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.58, 0.18)
	flash_light.light_energy = 14.0
	flash_light.omni_range = max(14.0, safe_radius * 3.0)
	root.add_child(flash_light)

	var flash_tween := flash_light.create_tween()
	flash_tween.tween_property(flash_light, "light_energy", 0.0, 0.28).set_ease(Tween.EASE_OUT)

	# 3. Radial glowing spark burst (shared mesh / material / process material)
	var sparks := Emitter.new(36, .95)
	sparks.lifetime = .55
	sparks.process_material = _shared_explosion_proc()
	sparks.set_geometry(_shared_explosion_spark_mesh(), _shared_explosion_spark_mat())
	root.add_child(sparks)
	sparks.restart()

	# Auto-free container using a child Timer so it cancels cleanly if the scene changes
	var cleanup_timer := Timer.new()
	cleanup_timer.one_shot = true
	cleanup_timer.wait_time = 0.75
	cleanup_timer.autostart = true
	cleanup_timer.timeout.connect(root.queue_free)
	root.add_child(cleanup_timer)


## Returns (creating on first use) the impact pool that lives under `parent`.
## Because the pool is a child of the scene, it is freed with the scene and a new
## one is made automatically for the next map.
static func _get_impact_pool(parent: Node) -> ImpactPool:
	var existing: Node = parent.get_node_or_null(IMPACT_POOL_NODE_NAME)
	if existing is ImpactPool and not existing.is_queued_for_deletion():
		return existing as ImpactPool
	var pool := ImpactPool.new()
	pool.name = IMPACT_POOL_NODE_NAME
	parent.add_child(pool)
	return pool


# ---------------------------------------------------------------------------
# Shared resource builders
# ---------------------------------------------------------------------------

static func _shared_spark_mesh() -> BoxMesh:
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.028, 0.028, 0.09)
	return _spark_mesh


static func _shared_spark_mat() -> StandardMaterial3D:
	if _spark_mat == null:
		# Glowing orange/yellow hot sparks on Biomech armor & metal surfaces
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.albedo_color = Color(1.0, 0.85, 0.35)
		_spark_mat.emission_enabled = true
		_spark_mat.emission = Color(1.0, 0.58, 0.12)
		_spark_mat.emission_energy_multiplier = 4.5
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _spark_mat


static func _shared_spark_proc() -> ParticleProcessMaterial:
	if _spark_proc == null:
		# Emitters are rotated so their local +Y points along the surface normal.
		_spark_proc = ParticleProcessMaterial.new()
		_spark_proc.direction = Vector3.UP
		_spark_proc.spread = 58.0
		_spark_proc.initial_velocity_min = 4.5
		_spark_proc.initial_velocity_max = 10.5
		_spark_proc.gravity = Vector3(0.0, -14.0, 0.0)
		_spark_proc.damping_min = 1.0
		_spark_proc.damping_max = 3.0
		_spark_proc.scale_min = 0.65
		_spark_proc.scale_max = 1.25
	return _spark_proc


static func _shared_dust_mesh() -> SphereMesh:
	if _dust_mesh == null:
		# Concrete / rubble dust puffs
		_dust_mesh = SphereMesh.new()
		_dust_mesh.radius = 0.065
		_dust_mesh.height = 0.13
		_dust_mesh.radial_segments = 8
		_dust_mesh.rings = 4
	return _dust_mesh


static func _shared_dust_mat() -> StandardMaterial3D:
	if _dust_mat == null:
		_dust_mat = StandardMaterial3D.new()
		_dust_mat.albedo_color = Color(0.72, 0.70, 0.65, 0.72)
		_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dust_mat.roughness = 1.0
	return _dust_mat


static func _shared_dust_proc() -> ParticleProcessMaterial:
	if _dust_proc == null:
		_dust_proc = ParticleProcessMaterial.new()
		_dust_proc.direction = Vector3.UP
		_dust_proc.spread = 46.0
		_dust_proc.initial_velocity_min = 1.2
		_dust_proc.initial_velocity_max = 3.2
		_dust_proc.gravity = Vector3(0.0, -2.5, 0.0)
		_dust_proc.damping_min = 1.0
		_dust_proc.damping_max = 3.0
		_dust_proc.scale_min = 0.65
		_dust_proc.scale_max = 1.25
	return _dust_proc


static func _shared_tracer_mesh() -> BoxMesh:
	if _tracer_mesh == null:
		_tracer_mesh = BoxMesh.new()
		_tracer_mesh.size = Vector3(TRACER_THICKNESS, TRACER_THICKNESS, 1.0)
	return _tracer_mesh


static func _shared_tracer_mat() -> StandardMaterial3D:
	if _tracer_mat == null:
		_tracer_mat = StandardMaterial3D.new()
		_tracer_mat.albedo_color = Color(1.0, 0.85, 0.45)
		_tracer_mat.emission_enabled = true
		_tracer_mat.emission = Color(1.0, 0.72, 0.25)
		_tracer_mat.emission_energy_multiplier = 3.0
	return _tracer_mat


static func _shared_explosion_sphere_mesh() -> SphereMesh:
	if _explosion_sphere_mesh == null:
		_explosion_sphere_mesh = SphereMesh.new()
		_explosion_sphere_mesh.radius = 1.0
		_explosion_sphere_mesh.height = 2.0
	return _explosion_sphere_mesh


static func _shared_explosion_spark_mesh() -> BoxMesh:
	if _explosion_spark_mesh == null:
		_explosion_spark_mesh = BoxMesh.new()
		_explosion_spark_mesh.size = Vector3(0.05, 0.05, 0.14)
	return _explosion_spark_mesh


static func _shared_explosion_spark_mat() -> StandardMaterial3D:
	if _explosion_spark_mat == null:
		_explosion_spark_mat = StandardMaterial3D.new()
		_explosion_spark_mat.albedo_color = Color(1.0, 0.82, 0.3)
		_explosion_spark_mat.emission_enabled = true
		_explosion_spark_mat.emission = Color(1.0, 0.52, 0.1)
		_explosion_spark_mat.emission_energy_multiplier = 5.0
		_explosion_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _explosion_spark_mat


static func _shared_explosion_proc() -> ParticleProcessMaterial:
	if _explosion_proc == null:
		_explosion_proc = ParticleProcessMaterial.new()
		_explosion_proc.direction = Vector3.UP
		_explosion_proc.spread = 180.0
		_explosion_proc.initial_velocity_min = 6.0
		_explosion_proc.initial_velocity_max = 15.0
		_explosion_proc.gravity = Vector3(0.0, -14.0, 0.0)
		_explosion_proc.damping_min = 1.5
		_explosion_proc.damping_max = 3.5
		_explosion_proc.scale_min = 0.8
		_explosion_proc.scale_max = 1.6
	return _explosion_proc


## Rotation that turns local +Y into `dir` (used to aim pooled emitters along a normal).
static func _basis_from_up(dir: Vector3) -> Basis:
	var d: float = dir.dot(Vector3.UP)
	if d > 0.9999:
		return Basis.IDENTITY
	if d < -0.9999:
		return Basis(Vector3.RIGHT, PI)
	var axis: Vector3 = Vector3.UP.cross(dir).normalized()
	return Basis(axis, acos(clampf(d, -1.0, 1.0)))


# ===========================================================================
# ImpactPool — one per scene. Owns a ring of re-usable particle emitters and a
# capped set of flash lights. Lights fade in _process (no Tween / Timer per hit),
# and processing switches itself off when nothing is glowing.
# ===========================================================================
class ImpactPool extends Node3D:
	var _metal_emitters: Array[Emitter] = []
	var _dust_emitters: Array[Emitter] = []
	var _next_metal: int = 0
	var _next_dust: int = 0

	var _lights: Array[OmniLight3D] = []
	## Seconds of fade remaining for each light (0 = idle / hidden).
	var _light_time_left: PackedFloat32Array = PackedFloat32Array()
	var _light_duration: PackedFloat32Array = PackedFloat32Array()
	var _light_start_energy: PackedFloat32Array = PackedFloat32Array()
	## Monotonic counter so "oldest" light can be stolen when all are busy.
	var _light_stamp: PackedInt64Array = PackedInt64Array()
	var _stamp_counter: int = 0
	var _scorches: Array[MeshInstance3D] = []
	var _next_scorch := 0
	var _scorch_mesh: PlaneMesh
	var enhanced := Rollout.enabled()
	var trails: Dictionary[Emitter, Trail] = {}
	var _profiles := {}
	var _card: QuadMesh
	var _soot: ImageTexture
	var _chips: PrismMesh
	var _stone: StandardMaterial3D
	var _streak: BoxMesh
	var _mark_age: Array[float] = []

	func _ready() -> void:
		set_process(false)

	# A frag can burst in midair. Only a nearby static floor earns a mark.
	# The incoming message still contains just the original detonation data.
	func detonate(pos: Vector3) -> void:
		var ray := PhysicsRayQueryParameters3D.create(pos, pos + Vector3.DOWN * 1.3, 1)
		var ground := get_world_3d().direct_space_state.intersect_ray(ray)
		var grounded: bool = not ground.is_empty() and ground.collider is StaticBody3D and ground.normal.y > .5
		var kind := FxManager.impact_category(ground.collider) if grounded else "metal"
		var up: Vector3 = ground.normal if grounded else Vector3.UP
		var point: Vector3 = ground.position if grounded else pos
		if not FxManager.sparks_for(kind):
			# Hot casing fragments accompany the slower floor material.
			_emit_trail(pos, up, "metal", false, point, false)
		_emit_trail(pos, up, kind, true, point, grounded)
		_flash_light(pos, true, true)

	func emit_impact(pos: Vector3, dir: Vector3, kind: String, with_light: bool) -> void:
		var is_metal := FxManager.sparks_for(kind)
		if enhanced:
			_emit_trail(pos, dir, kind, false, pos - dir * .02, true)
		else:
			if not is_metal and DisplayServer.get_name() != "headless":
				_mark_surface(pos - dir * 0.016, dir)
			var emitter := _acquire_emitter(is_metal)
			emitter.global_transform = Transform3D(FxManager._basis_from_up(dir), pos)
			emitter.restart()
		if with_light:
			_flash_light(pos, is_metal)

	func _emit_trail(pos: Vector3, dir: Vector3, kind: String, blast: bool,
			point: Vector3, grounded: bool) -> void:
		var metal := FxManager.sparks_for(kind)
		var emitter := _acquire_emitter(metal)
		var trail: Trail = trails[emitter]
		emitter.global_transform = Transform3D(FxManager._basis_from_up(dir), pos)
		emitter.process_material = _debris(kind, blast)
		emitter.lifetime = .48 if blast else (.22 if metal else .31)
		trail.begin(kind, point, dir, blast, grounded, _card)
		set_process(true)

	# Only clone immutable presets once. Local +Y is rotated onto the hit
	# normal, while world-space gravity continues to pull down on wall hits.
	func _debris(kind: String, blast: bool) -> ParticleProcessMaterial:
		if kind not in ["armor", "metal", "rubble"]:
			kind = "concrete"
		var key := kind + ("_frag" if blast else "")
		if _profiles.has(key):
			return _profiles[key]
		var metal := FxManager.sparks_for(kind)
		var base := FxManager._shared_spark_proc() if metal else FxManager._shared_dust_proc()
		var debris := base.duplicate() as ParticleProcessMaterial
		if not metal:
			debris.angle_max = 360
			debris.angular_velocity_min = -540
			debris.angular_velocity_max = 540
		debris.gravity = Vector3.DOWN * 12
		match kind:
			"armor":
				debris.spread = 36
				debris.initial_velocity_max = 6
			"metal":
				debris.spread = 68
			"rubble":
				debris.spread = 74
				debris.initial_velocity_max = 4.2
				debris.scale_max = 1.8
			_:
				debris.spread = 39
		if blast:
			debris.spread = 85 if metal else 70
			debris.initial_velocity_min = 3.5
			debris.initial_velocity_max = 10 if metal else 7
			debris.scale_max *= 1.6
		var shrink := CurveTexture.new()
		shrink.curve = Curve.new()
		shrink.curve.add_point(Vector2(0, 1))
		shrink.curve.add_point(Vector2(.38, .86))
		shrink.curve.add_point(Vector2(1, 0))
		debris.scale_curve = shrink
		_profiles[key] = debris
		return debris

	# A shared soft-edged decal works in Compatibility as well as Forward+.
	# Metal hits include moving actors, so only stamp static dust impacts.
	func _mark_surface(pos: Vector3, normal: Vector3, blast := false) -> void:
		if _scorch_mesh == null:
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			if enhanced:
				# Specular highlights on a lit plane read as a shiny puddle.
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.albedo_texture = _soot
			else:
				var mask := GradientTexture2D.new()
				mask.fill = GradientTexture2D.FILL_RADIAL
				mask.fill_from = Vector2(0.5, 0.5)
				mask.fill_to = Vector2(1, 0.5)
				mask.gradient = Gradient.new()
				mask.gradient.offsets = PackedFloat32Array([0.0, 0.28, 1.0])
				mask.gradient.colors = PackedColorArray([Color.BLACK, Color(0.07, 0.045, 0.03, 0.85), Color.TRANSPARENT])
				mat.albedo_texture = mask
			_scorch_mesh = PlaneMesh.new()
			_scorch_mesh.size = Vector2(0.22, 0.22)
			_scorch_mesh.material = mat
		if _scorches.size() < 48:
			var mark := MeshInstance3D.new()
			mark.mesh = _scorch_mesh
			mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mark)
			_scorches.append(mark)
			if enhanced:
				mark.material_override = _scorch_mesh.material.duplicate()
				_mark_age.append(0.0)
		_scorches[_next_scorch].global_transform = Transform3D(FxManager._basis_from_up(normal), pos)
		if enhanced:
			var mark := _scorches[_next_scorch]
			mark.scale = Vector3.ONE * (5.5 if blast else 1.0)
			mark.material_override.albedo_color.a = .78
			mark.show()
			_mark_age[_next_scorch] = 0
		_next_scorch = (_next_scorch + 1) % 48

	func _acquire_emitter(is_metal: bool) -> Emitter:
		var list: Array[Emitter] = _metal_emitters if is_metal else _dust_emitters
		var idx: int = _next_metal if is_metal else _next_dust
		if list.size() < FxManager.IMPACT_EMITTERS_PER_KIND:
			# Grow lazily up to the cap so quiet scenes never allocate the full ring.
			var e := _make_emitter(is_metal)
			list.append(e)
			idx = list.size() - 1
		var emitter: Emitter = list[idx]
		var next_idx: int = (idx + 1) % FxManager.IMPACT_EMITTERS_PER_KIND
		if is_metal:
			_next_metal = next_idx
		else:
			_next_dust = next_idx
		return emitter

	func _make_emitter(is_metal: bool) -> Emitter:
		var p := Emitter.new(18 if is_metal else 10, .92)
		p.lifetime = .28 if is_metal else .42
		if not enhanced:
			if is_metal:
				p.process_material = FxManager._shared_spark_proc()
				p.set_geometry(FxManager._shared_spark_mesh(), FxManager._shared_spark_mat())
			else:
				p.process_material = FxManager._shared_dust_proc()
				p.set_geometry(FxManager._shared_dust_mesh(), FxManager._shared_dust_mat())
		else:
			if not _card:
				_card = Trail.dust_card()
				_soot = Trail.soot()
				_stone = FxManager._shared_dust_mat().duplicate()
				_stone.albedo_color = Color("847d72")
				_stone.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				_chips = PrismMesh.new()
				_chips.left_to_right = .29
				_streak = BoxMesh.new()
				_streak.size = Vector3(.014, .105, .014)
				_chips.size = Vector3(.044, .026, .037)
			var trail := Trail.new()
			trail.emitter = p
			trails[p] = trail
			p.process_material = _debris("metal" if is_metal else "concrete", false)
			if is_metal:
				p.set_geometry(_streak, FxManager._shared_spark_mat(), true)
			else:
				p.set_geometry(_chips, _stone)
		add_child(p)
		return p

	func _flash_light(pos: Vector3, is_metal: bool, blast := false) -> void:
		var idx: int = _acquire_light_index()
		var light: OmniLight3D = _lights[idx]
		light.light_color = Color(1.0, 0.72, 0.25) if is_metal else Color(0.95, 0.88, 0.76)
		light.omni_range = 3.6 if is_metal else 2.2
		var energy: float = 4.5 if is_metal else 1.6
		if blast:
			energy = 11
			light.omni_range = 8
			light.light_color = Color(1, .56, .21)
		light.light_energy = energy
		light.global_position = pos
		light.visible = true
		var duration: float = 0.09 if is_metal else 0.06
		if blast:
			duration = .16
		_light_time_left[idx] = duration
		_light_duration[idx] = duration
		_light_start_energy[idx] = energy
		_stamp_counter += 1
		_light_stamp[idx] = _stamp_counter
		set_process(true)

	## Returns an idle light, creating one if under the cap, else the OLDEST busy one.
	func _acquire_light_index() -> int:
		for i in range(_lights.size()):
			if _light_time_left[i] <= 0.0:
				return i
		if _lights.size() < FxManager.MAX_IMPACT_LIGHTS:
			var l := OmniLight3D.new()
			l.visible = false
			l.shadow_enabled = false
			add_child(l)
			_lights.append(l)
			_light_time_left.append(0.0)
			_light_duration.append(0.0)
			_light_start_energy.append(0.0)
			_light_stamp.append(0)
			return _lights.size() - 1
		var oldest: int = 0
		for i in range(1, _lights.size()):
			if _light_stamp[i] < _light_stamp[oldest]:
				oldest = i
		return oldest

	func _process(delta: float) -> void:
		var any_active: bool = false
		for i in range(_lights.size()):
			var left: float = _light_time_left[i]
			if left <= 0.0:
				continue
			left -= delta
			_light_time_left[i] = left
			var light: OmniLight3D = _lights[i]
			if left <= 0.0:
				light.light_energy = 0.0
				light.visible = false
			else:
				light.light_energy = _light_start_energy[i] * (left / maxf(_light_duration[i], 0.001))
				any_active = true
		for emitter in trails:
			var trail := trails[emitter]
			if trail.age >= Trail.END:
				continue
			if trail.advance(delta):
				# Clear the 12 mm decorative floor finish without lifting wall hits.
				var bias := .016 if trail.normal.y > .9 else .004
				_mark_surface(trail.surface + trail.normal * bias, trail.normal, trail.blast)
			any_active = true
		for i in _mark_age.size():
			if not _scorches[i].visible:
				continue
			_mark_age[i] += delta
			var fade := smoothstep(.35, 1.0, _mark_age[i])
			_scorches[i].material_override.albedo_color.a = .78 * (1.0 - fade)
			_scorches[i].visible = fade < 1.0
			any_active = true
		if not any_active:
			set_process(false)


## Local presentation only. A top-level pool follows the lifetime of the manager,
## but spent cases and smoke stay in world space as the camera turns.
class ShotPool extends Node3D:
	const CAPACITY := 24
	const CASE_SIZE := {
		"ar15": Vector2(0.005, 0.045), "mp5": Vector2(0.005, 0.020),
		"pistol_1911": Vector2(0.006, 0.024), "shotgun_m870": Vector2(0.010, 0.067),
		"sniper_m24": Vector2(0.006, 0.052),
	}

	class Shot:
		var casing: MeshInstance3D
		var rim: MeshInstance3D
		var smoke: MeshInstance3D
		var mist: StandardMaterial3D
		var flash: MeshInstance3D
		var velocity: Vector3
		var drift: Vector3
		var spin: Vector3
		var ground: float
		var tick_pending := false
		var age := 2.0

		# The pool can outlive a paused viewmodel waiting to eject brass.
		func expired() -> bool:
			return age >= 1.35

	var enhanced := Rollout.enabled()
	var slots: Array[Shot] = []
	var cursor := 0
	var rng := RandomNumberGenerator.new()
	var brass := StandardMaterial3D.new()
	var red := StandardMaterial3D.new()
	var fire := StandardMaterial3D.new()
	var plasma := StandardMaterial3D.new()

	func _ready() -> void:
		top_level = true
		global_transform = Transform3D.IDENTITY
		set_process(false)
		brass.albedo_color = Color("efb957")
		brass.metallic = 0.82
		brass.roughness = 0.26
		red.albedo_color = Color("bc2024")
		# A soft radial alpha falloff avoids a visible edge on the smoke cards.
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(0.75, 0.77, 0.8, 0.18), Color(0.6, 0.64, 0.68, 0)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1, 0.5)
		var mist := StandardMaterial3D.new()
		mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mist.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mist.billboard_keep_scale = true
		mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mist.albedo_texture = texture
		for mat in [fire, plasma]:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fire.albedo_color = Color(3.5, 1.45, 0.36, 0.85)
		plasma.albedo_color = Color(0.25, 2.6, 3.5, 0.85)
		var tube := CylinderMesh.new()
		tube.radial_segments = 12
		tube.height = 1.0
		tube.top_radius = 1.0
		tube.bottom_radius = 1.0
		var card := QuadMesh.new()
		var burst := SphereMesh.new()
		burst.radial_segments = 12
		burst.rings = 6
		for i in CAPACITY:
			var shot := Shot.new()
			shot.casing = _part(self, tube, brass)
			shot.rim = _part(shot.casing, tube, brass)
			shot.rim.position.y = -0.44
			shot.rim.scale = Vector3(1.1, 0.18, 1.1)
			shot.rim.show()
			shot.mist = mist.duplicate() as StandardMaterial3D
			shot.smoke = _part(self, card, shot.mist)
			shot.flash = _part(self, burst, fire)
			# Overlapping lobes give the burst a bright core from any angle.
			for side in [-1, 1]:
				var lobe := _part(shot.flash, burst, fire)
				lobe.position.x = side * 0.23
				lobe.rotation.y = side * 0.82
				lobe.scale = Vector3(0.26, 0.31, 0.91)
				lobe.show()
			slots.append(shot)

	func _part(parent: Node, mesh: Mesh, mat: Material) -> MeshInstance3D:
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = mat
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.hide()
		parent.add_child(part)
		return part

	func emit_shot(id: String, muzzle: Vector3, port: Vector3, view: Basis, floor_y: float) -> void:
		var shot := slots[cursor]
		cursor = (cursor + 1) % CAPACITY
		shot.age = 0.0
		shot.flash.material_override = plasma if id == "plasma_rifle" else fire
		for i in shot.flash.get_child_count():
			shot.flash.get_child(i).material_override = shot.flash.material_override
		shot.flash.transform = Transform3D(view * Basis.from_scale(Vector3(0.09, 0.09, 0.22)), muzzle - view.z * 0.09)
		shot.flash.show()
		shot.smoke.position = muzzle
		shot.smoke.scale = Vector3.ONE * 0.075
		shot.mist.albedo_color.a = 1.0
		shot.smoke.show()
		shot.drift = Vector3.UP * 0.17 - view.z * 0.26 + view.x * rng.randf_range(-0.12, 0.12)
		shot.casing.visible = CASE_SIZE.has(id)
		if shot.casing.visible:
			var size: Vector2 = CASE_SIZE[id]
			shot.casing.material_override = red if id == "shotgun_m870" else brass
			shot.casing.transform = Transform3D(view, port)
			shot.casing.scale = Vector3(size.x, size.y, size.x)
			shot.velocity = view * Vector3(rng.randf_range(1.2, 1.9), rng.randf_range(0.8, 1.45), 0.32)
			shot.spin = Vector3(12, 5, rng.randf_range(-22, -14))
			shot.tick_pending = enhanced
			shot.ground = floor_y + size.x
		set_process(true)

	func _process(delta: float) -> void:
		var active := false
		for shot in slots:
			if shot.expired():
				continue
			shot.age += delta
			active = true
			if shot.flash.visible:
				shot.flash.scale = Vector3(0.09, 0.09, 0.22) * maxf(0.01, 1.0 - shot.age / 0.055)
				shot.flash.visible = shot.age < 0.055
			if shot.smoke.visible:
				shot.smoke.position += shot.drift * delta
				shot.smoke.scale = Vector3.ONE * (0.075 + shot.age * 0.34)
				shot.mist.albedo_color.a = maxf(0.0, 1.0 - shot.age / 0.72)
				shot.smoke.visible = shot.age < 0.72
			if shot.casing.visible:
				shot.velocity.y -= 9.8 * delta
				shot.casing.position += shot.velocity * delta
				shot.casing.rotation += shot.spin * delta
				# Approximate the local floor without physics bodies or gameplay rays.
				if shot.casing.position.y < shot.ground:
					shot.casing.position.y = shot.ground
					if shot.tick_pending:
						shot.tick_pending = false
						var audio := get_node_or_null("/root/AudioManager")
						if audio:
							audio.play_case_tick(shot.casing.global_position, shot.casing.material_override == red)
					shot.velocity *= Vector3(0.55, -0.32, 0.55)
					shot.spin *= 0.44
					shot.casing.rotation.z = PI * 0.5
				shot.casing.visible = not shot.expired()
		set_process(active)
