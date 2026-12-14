extends RefCounted
## Shared by the arena, its decorative layer and the offline bounce bake.
const RACKS := [
	Vector3(-12, 0, 13.5), Vector3(12, 0, 13.5),
	Vector3(-12, 0, 18.5), Vector3(12, 0, 18.5),
	Vector3(-4.5, 0, 16), Vector3(4.5, 0, 16),
]
const BANK_SIZE := Vector3(4.0, 2.4, 1.0)
const NORTH_LAYER := 4

# Fixture position, aim point, lamp color, energy, range, half-angle, shadow.
const LIGHTS := [
	[Vector3(-5.9, 3.92, 19.4), Vector3(-2.4, 0.5, 16.45), Color("ffb456"), 46.0, 12.0, 49.0, true],
	[Vector3(4.25, 3.72, 18.8), Vector3(4.0, 0.4, 16.4), Color("a5edff"), 11.0, 9.0, 52.0, true],
	[Vector3(1.8, 3.86, 12.6), Vector3(-0.9, 1.3, 9.1), Color("ffd499"), 24.0, 9.0, 52.0, true],
	[Vector3(-4.2, 3.78, 12.9), Vector3(-4.6, 0.9, 15.6), Color("7ccfff"), 10.0, 8.0, 55.0, false],
	[Vector3(-1.1, 3.72, 21.1), Vector3(1.75, 1.6, 23.5), Color("91d6ff"), 19.0, 8.0, 58.0, false],
	[Vector3(5.6, 3.8, 12.85), Vector3(5.3, 0, 15.5), Color("ff7441"), 6.0, 8.0, 55.0, false],
	[Vector3(1.2, 4.04, 15.6), Vector3(-1.8, 0.0, 17.6), Color("ffda9a"), 46.0, 11.0, 41.0, true],
	[Vector3(-1.2, 3.83, 18.3), Vector3(-4.2, 0.5, 23.5), Color("7cccdf"), 12.0, 10.0, 49.0, false],
]
