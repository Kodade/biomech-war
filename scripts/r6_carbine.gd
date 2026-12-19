extends RefCounted
## Keep the rifle's reload rig and slot bindings, but give this build a
## shorter stock, copper receiver and long, cyan illuminated sight.

static func equip(slot: Dictionary) -> void:
	slot.merge({
		"name": "R-6", "model_id": "r6", "auto": false, "damage": 42.0,
		"mag": 12, "mag_size": 12, "reserve": 48, "fire_rate": 0.25,
		"ads_fov": 44.0, "recoil": 0.026,
	}, true)


static func model(rifle: Node3D) -> Node3D:
	rifle.name = "WeaponModel_r6"
	var copper := StandardMaterial3D.new()
	copper.albedo_color = Color("cc743e")
	copper.metallic = 0.65
	for part in ["UpperReceiver", "OpticLeft", "OpticRight", "OpticTop", "FlashHiderRing"]:
		rifle.get_node(part).material_override = copper
		if part.begins_with("Optic"):
			rifle.get_node(part).scale.z = 2.1
	for part in ["Buttstock", "Buttpad"]:
		rifle.get_node(part).position.z -= 0.065
	var dot: MeshInstance3D = rifle.get_node("RedDotReticle")
	# The dot and its ring share this model-local material.
	dot.material_override.albedo_color = Color.CYAN
	dot.material_override.emission = Color.CYAN
	return rifle


## Deep report followed by a pair of bright action sounds.
static func shot(audio: Node) -> AudioStreamWAV:
	var buffer: PackedFloat32Array = audio._new_buffer(0.48)
	audio._add_noise(buffer, 0.0, 0.16, 1.0, 0.026, 6800.0, 460.0)
	audio._add_tone(buffer, 0.0, 0.28, 145.0, 48.0, 0.04, 0.95, 0.0005, 0.09)
	audio._add_metal(buffer, 0.045, 0.08, 2900.0, 0.25, 0.012)
	audio._add_metal(buffer, 0.115, 0.08, 1750.0, 0.22, 0.016)
	audio._add_noise(buffer, 0.04, 0.42, 0.18, 0.11, 1050.0, 120.0)
	return audio._to_wav(buffer, 0.94, 2.2)
