extends RefCounted
## Common impact gate for hitscan, projectiles and host AI. No network damage
## payload ever enters this path. The caller has already resolved the collision.

const LIMIT_XZ := 200.0
const MIN_Y := -60.0
const MAX_Y := 80.0


static func in_arena(pos: Vector3) -> bool:
	return pos.is_finite() and absf(pos.x) <= LIMIT_XZ and absf(pos.z) <= LIMIT_XZ \
			and pos.y >= MIN_Y and pos.y <= MAX_Y


static func available(actor: Node3D) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and in_arena(actor.global_position) \
			and not (actor.has_method("is_dead") and actor.is_dead()) \
			and not (actor.has_method("is_spawn_protected") and actor.is_spawn_protected())


static func accepts(target: Node3D, attacker: Node3D, amount: float) -> bool:
	if not is_finite(amount) or amount <= 0.0 or not available(target):
		return false
	# Local environment damage has no shooter. Never turn an expired projectile
	# owner into an environmental hit.
	if attacker == null:
		return true
	var root: Node = target.get_tree().root if target.get_tree() != null else null
	var match_mgr: Node = root.get_node_or_null("MatchManager") if root != null else null
	var game_cfg: Node = root.get_node_or_null("GameConfig") if root != null else null
	if not available(attacker) or (match_mgr != null and not match_mgr.is_match_active()):
		return false
	if target == attacker:
		return true
	if game_cfg != null and game_cfg.is_coop() and attacker.is_in_group("player") and target.is_in_group("player"):
		return false
	var friendly_fire: bool = bool(game_cfg.friendly_fire) if game_cfg != null else false
	return friendly_fire or target.team_id == "" or target.team_id != attacker.team_id


## Accumulate all pellets or blast victims before notifying the shooter once.
class ShotResult:
	var hit := false
	var head := false
	var armor_hit := false
	var broke := false
	var killed := false

	func apply(target: Object, amount: float, headshot: bool, explosive: bool, attacker: Node3D) -> bool:
		if target.has_method("is_dead") and target.is_dead():
			return false
		var before := float(target.armor) if "armor" in target else 0.0
		var accepted: Variant = target.apply_damage(amount, headshot, explosive, attacker)
		if typeof(accepted) == TYPE_BOOL and not accepted:
			return false
		if target != attacker:
			hit = true
			head = head or headshot
			armor_hit = armor_hit or (before > 0.0 and target.armor < before)
			broke = broke or (before > 0.0 and target.armor <= 0.0)
			killed = killed or (target.has_method("is_dead") and target.is_dead())
		return true

	func finish(shooter: Node3D) -> void:
		if hit and is_instance_valid(shooter) and shooter.has_method("confirm_shot"):
			shooter.confirm_shot(head, armor_hit, broke, killed)
