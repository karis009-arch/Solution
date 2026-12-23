class_name FacilityMap
extends Node
## Manages the facility's room graph and tracks which specimens occupy each room.

var rooms: Dictionary = {} # room_id -> RoomData
var camera_order: PackedStringArray = PackedStringArray([
	"CAM_01", "CAM_02", "CAM_03", "CAM_04", "CAM_05", "CAM_06",
	"CAM_07", "CAM_08", "CAM_09", "CAM_10",
	"VENT_02", "VENT_01",
])


func _ready() -> void:
	_build_default_facility()


func _build_default_facility() -> void:
	rooms.clear()

	# Row 1 (Deepest / Farthest Sector from Office)
	_add_room("CAM_07", "CAM 07", "DEEP CONTAINMENT VAULT",
		PackedStringArray(["CAM_08", "CAM_09"]), Vector2(0.50, 0.08), true, "", Color(0.55, 0.72, 1.0))

	# Row 2 (Deep Quarantine & Reactor Wings)
	_add_room("CAM_08", "CAM 08", "WEST QUARANTINE WING",
		PackedStringArray(["CAM_07", "CAM_01", "CAM_02"]), Vector2(0.17, 0.21), true, "", Color(0.32, 0.90, 0.78))
	_add_room("CAM_09", "CAM 09", "EAST REACTOR BAY",
		PackedStringArray(["CAM_07", "CAM_01", "CAM_10"]), Vector2(0.83, 0.21), true, "", Color(0.98, 0.52, 0.28))

	# Row 3 (Core Containment & Upper Duct Relay)
	_add_room("CAM_01", "CAM 01", "CRYO CONTAINMENT",
		PackedStringArray(["CAM_08", "CAM_09", "CAM_02", "CAM_03"]), Vector2(0.50, 0.30), true, "", Color(0.25, 0.85, 0.95))
	_add_room("CAM_10", "CAM 10", "UPPER DUCT RELAY",
		PackedStringArray(["CAM_09", "CAM_03", "VENT_02"]), Vector2(0.83, 0.38), true, "", Color(0.96, 0.76, 0.32))

	# Row 4 (Main Lab & Substation Floor)
	_add_room("CAM_02", "CAM 02", "BIO-LAB CORRIDOR",
		PackedStringArray(["CAM_08", "CAM_01", "CAM_04", "CAM_06"]), Vector2(0.17, 0.44), true, "", Color(0.35, 0.95, 0.65))
	_add_room("CAM_06", "CAM 06", "POWER SUBSTATION",
		PackedStringArray(["CAM_02", "CAM_03"]), Vector2(0.50, 0.47), true, "", Color(1.0, 0.85, 0.25))
	_add_room("CAM_03", "CAM 03", "SERVER CORE",
		PackedStringArray(["CAM_10", "CAM_01", "CAM_05", "CAM_06"]), Vector2(0.83, 0.54), true, "", Color(0.40, 0.80, 1.0))

	# Row 5 (Approach Hallways + 2 Chained Vent Ducts leading to Overhead Vent)
	_add_room("VENT_02", "VENT 2", "OUTER VENT DUCT",
		PackedStringArray(["CAM_10", "CAM_05", "VENT_01"]), Vector2(0.50, 0.61), true, "", Color(0.95, 0.68, 0.30))
	_add_room("CAM_04", "CAM 04", "WEST AIRLOCK HALL",
		PackedStringArray(["CAM_02", "LEFT_DOOR"]), Vector2(0.17, 0.70), true, "", Color(0.95, 0.65, 0.30))
	_add_room("VENT_01", "VENT 1", "MID VENT JUNCTION",
		PackedStringArray(["VENT_02", "OVERHEAD_VENT"]), Vector2(0.50, 0.73), true, "", Color(0.98, 0.48, 0.28))
	_add_room("CAM_05", "CAM 05", "EAST VENTILATION",
		PackedStringArray(["CAM_03", "RIGHT_DOOR", "VENT_02"]), Vector2(0.83, 0.71), true, "", Color(0.95, 0.50, 0.45))

	# Row 6 (Player Office Entry Points)
	_add_room("LEFT_DOOR", "WEST", "WEST SECURITY DOOR",
		PackedStringArray(["CAM_04"]), Vector2(0.24, 0.89), false, "left", Color(1.0, 0.3, 0.3))
	_add_room("RIGHT_DOOR", "EAST", "EAST SECURITY DOOR",
		PackedStringArray(["CAM_05"]), Vector2(0.76, 0.89), false, "right", Color(1.0, 0.3, 0.3))
	_add_room("OVERHEAD_VENT", "VENT", "CEILING VENT SHAFT",
		PackedStringArray(["VENT_01"]), Vector2(0.50, 0.82), false, "vent", Color(0.95, 0.65, 0.25))


func get_distances_from_office() -> Dictionary:
	# BFS shortest-path distances starting from the 3 office entry points (distance 1)
	var dist: Dictionary = {}
	var queue: Array[String] = ["LEFT_DOOR", "RIGHT_DOOR", "OVERHEAD_VENT"]
	for entry in queue:
		dist[entry] = 1
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var r: RoomData = get_room(cur)
		if r == null:
			continue
		for nb in r.adjacent_rooms:
			if not dist.has(nb):
				dist[nb] = int(dist[cur]) + 1
				queue.append(nb)
	return dist


func get_farthest_rooms() -> PackedStringArray:
	var dist := get_distances_from_office()
	var max_d := 0
	for k in dist.keys():
		max_d = maxi(max_d, int(dist[k]))
	var out := PackedStringArray()
	for k in dist.keys():
		if int(dist[k]) == max_d:
			out.append(str(k))
	return out


func _add_room(
	id: String,
	code: String,
	title: String,
	neighbors: PackedStringArray,
	pos: Vector2,
	is_cam: bool,
	door: String,
	color: Color
) -> void:
	var r := RoomData.new()
	r.room_id = id
	r.cam_code = code
	r.display_name = title
	r.adjacent_rooms = neighbors
	r.map_position = pos
	r.is_camera_room = is_cam
	r.door_side = door
	r.accent_color = color
	rooms[id] = r


func get_room(room_id: String) -> RoomData:
	return rooms.get(room_id, null)


func are_adjacent(room_a: String, room_b: String) -> bool:
	var r: RoomData = get_room(room_a)
	if r == null:
		return false
	return room_b in r.adjacent_rooms
