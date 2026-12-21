extends "res://tests/test_rifle_pair.gd"
## Both factions use one authored rig and the same weapon-space contact targets.


func verify() -> void:
	quit(1)
	var config := root.get_node("GameConfig")
	config.character_skin = "Human Resistance"
	var fabric := Pair.create() as Pair
	assert(fabric and fabric.rig.has_node("Ripstop"))
	root.add_child(fabric)
	for body in ["Man", "Woman"]:
		config.character_gender = body
		config.character_skin = "Biomech Infiltrator"
		var assets := Pair.load_assets()
		var armor := Pair.create(assets) as Pair
		assert(armor and armor.rig != fabric.rig and armor.rests == fabric.rests)
		root.add_child(armor)
		var metal: StandardMaterial3D = armor.rig.get_node("Carapace").get_active_material(0)
		var strip: StandardMaterial3D = armor.rig.get_node("Status").get_active_material(0)
		assert(metal.normal_enabled and metal.ao_enabled and metal.metallic_texture)
		assert(metal.normal_texture.get_width() == 512 and metal.roughness_texture)
		assert(strip.emission_enabled and strip.emission.r > strip.emission.g)
		for i in 38:
			assert(armor.rig.get_bone_name(i) == fabric.rig.get_bone_name(i))
			assert(armor.bone_rests[i].is_equal_approx(fabric.bone_rests[i]))
		for clip in Pair.POSES:
			for t in [0.0, .15, 1.0/3.0]:
				for pair in [armor, fabric]:
					pair.player.play(clip)
					pair.player.seek(t, true)
					pair.player.pause()
				for i in 38:
					assert(armor.rig.get_bone_pose(i).is_equal_approx(fabric.rig.get_bone_pose(i)))
		armor.free()
		config.character_skin = "Human Resistance"
		var other := Pair.create() as Pair
		assert(other.rig.has_node("Ripstop") and other.rig != fabric.rig)
		other.free()
		assets.sleeves = Pair._scene(Pair.ARMS)
		assert(Pair.create(assets) == null)
	fabric.free()
	print("PASS alternating rigs, shared clips, rigid armor materials and wrong faction rejection")
	# Exercise all posed surfaces at the six roll angles against the imported rifle.
	config.character_skin = "Biomech Infiltrator"
	super.verify()
