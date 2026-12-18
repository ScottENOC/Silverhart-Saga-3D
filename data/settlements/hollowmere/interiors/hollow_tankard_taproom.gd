extends RefCounted
## Authored taproom furnishings for the Hollow Tankard.
## Authored furniture dimensions and reusable support-surface profiles (metres).

const DEFINITION := {
	"id": "TaproomFurniture",
	"features": [
		{"name":"BarFront","position":Vector3(2.5,0.62,-4.45),"size":Vector3(5.2,1.15,0.85),"material":"dark_wood"},
		{"name":"BarTop","position":Vector3(2.5,1.25,-4.45),"size":Vector3(5.45,0.16,1.0),"material":"timber"},
		{"name":"BackBarShelf","position":Vector3(2.5,1.75,-5.0),"size":Vector3(4.5,0.18,0.3),"material":"timber"},
		{"name":"Bottle","position":Vector3(0.8,1.98,-5.0),"size":Vector3(0.18,0.34,0.18),"material":"bottle_green"},
		{"name":"Bottle","position":Vector3(1.6,1.98,-5.0),"size":Vector3(0.18,0.34,0.18),"material":"bottle_green"},
		{"name":"Bottle","position":Vector3(2.4,1.98,-5.0),"size":Vector3(0.18,0.34,0.18),"material":"bottle_green"},
		{"name":"Bottle","position":Vector3(3.2,1.98,-5.0),"size":Vector3(0.18,0.34,0.18),"material":"bottle_green"},
		{"name":"Bottle","position":Vector3(4.0,1.98,-5.0),"size":Vector3(0.18,0.34,0.18),"material":"bottle_green"},
		{"name":"FireplaceStone","position":Vector3(-7.15,0.75,-1.0),"size":Vector3(1.35,1.5,2.0),"material":"stone"},
		{"name":"FireplaceOpening","position":Vector3(-6.42,0.62,-1.0),"size":Vector3(0.08,0.85,1.05),"material":"dark_wood"},
		{"name":"HearthStone","position":Vector3(-6.4,0.12,-1.0),"size":Vector3(1.6,0.22,2.2),"material":"stone"},
		{"name":"ChimneyBreast","position":Vector3(-7.2,2.55,-1.0),"size":Vector3(1.1,2.1,1.4),"material":"stone"},
		{"name":"TableTop","position":Vector3(-2.65,0.88,0.0),"size":Vector3(2.0,0.16,1.0),"material":"timber"},
		{"name":"TableLeg","position":Vector3(-3.47,0.43,-0.32),"size":Vector3(0.14,0.86,0.14),"material":"dark_wood"},
		{"name":"TableLeg","position":Vector3(-3.47,0.43,0.32),"size":Vector3(0.14,0.86,0.14),"material":"dark_wood"},
		{"name":"TableLeg","position":Vector3(-1.83,0.43,-0.32),"size":Vector3(0.14,0.86,0.14),"material":"dark_wood"},
		{"name":"TableLeg","position":Vector3(-1.83,0.43,0.32),"size":Vector3(0.14,0.86,0.14),"material":"dark_wood"},
		{"name":"Bench","position":Vector3(-2.65,0.60,-1.45),"size":Vector3(2.0,0.16,0.42),"material":"timber"},
		{"name":"Bench","position":Vector3(-2.65,0.60,1.45),"size":Vector3(2.0,0.16,0.42),"material":"timber"},
		{"name":"TableTop","position":Vector3(2.65,0.88,0.0),"size":Vector3(2.0,0.16,1.0),"material":"timber"},
		{"name":"TableLeg","position":Vector3(1.83,0.43,-0.32),"size":Vector3(0.14,0.86,0.14),"material":"dark_wood"},
		{"name":"TableLeg","position":Vector3(1.83,0.43,0.32),"size":Vector3(0.14,0.86,0.14),"material":"dark_wood"},
		{"name":"TableLeg","position":Vector3(3.47,0.43,-0.32),"size":Vector3(0.14,0.86,0.14),"material":"dark_wood"},
		{"name":"TableLeg","position":Vector3(3.47,0.43,0.32),"size":Vector3(0.14,0.86,0.14),"material":"dark_wood"},
		{"name":"Bench","position":Vector3(2.65,0.60,-1.45),"size":Vector3(2.0,0.16,0.42),"material":"timber"},
		{"name":"Bench","position":Vector3(2.65,0.60,1.45),"size":Vector3(2.0,0.16,0.42),"material":"timber"},
		{"name":"StorageChest","position":Vector3(6.7,0.48,-3.2),"size":Vector3(1.0,0.9,0.8),"material":"dark_wood"},
		{"name":"Stool","position":Vector3(5.9,0.42,-2.2),"size":Vector3(0.65,0.8,0.65),"material":"timber"},
		{"name":"StoolSeat","position":Vector3(5.9,0.85,-2.2),"size":Vector3(0.7,0.12,0.7),"material":"dark_wood"}
	],
	# Seat surfaces are independent of their rendered meshes. Other locations can
	# declare chairs, stools, beds, ledges or ground-level sitting with the same schema.
	"sitting_surfaces": [
		{"id":"taproom_left_south_bench","position":Vector3(-2.65,0.60,1.45),"surface_height_m":0.68,"floor_height_m":0.12,"animation_tokens":["sit"],"animation_seat_height_m":0.57,"reference_character_height_m":1.8,"foot_forward_per_extra_m":0.30,"max_foot_forward_m":0.18},
		{"id":"taproom_left_north_bench","position":Vector3(-2.65,0.60,-1.45),"surface_height_m":0.68,"floor_height_m":0.12,"animation_tokens":["sit"],"animation_seat_height_m":0.57,"reference_character_height_m":1.8,"foot_forward_per_extra_m":0.30,"max_foot_forward_m":0.18},
		{"id":"taproom_right_south_bench","position":Vector3(2.65,0.60,1.45),"surface_height_m":0.68,"floor_height_m":0.12,"animation_tokens":["sit"],"animation_seat_height_m":0.57,"reference_character_height_m":1.8,"foot_forward_per_extra_m":0.30,"max_foot_forward_m":0.18},
		{"id":"taproom_right_north_bench","position":Vector3(2.65,0.60,-1.45),"surface_height_m":0.68,"floor_height_m":0.12,"animation_tokens":["sit"],"animation_seat_height_m":0.57,"reference_character_height_m":1.8,"foot_forward_per_extra_m":0.30,"max_foot_forward_m":0.18}
	]
}
