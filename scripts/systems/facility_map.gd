class_name FacilityMap
extends Node
## Manages the facility's room graph and tracks which specimens occupy each room.

var rooms: Dictionary = {} # room_id -> RoomData
var camera_order: PackedStringArray = PackedStringArray([
	"CAM_01", "CAM_02", "CAM_03", "CAM_04", "CAM_05", "CAM_06"
])


func _ready() -> void:
	_build_default_facility()


func _build_default_facility() -> void:
	rooms.clear()

	_add_room("CAM_01", "CAM 01", "CRYO CONTAINMENT",
		PackedStringArray(["CAM_02", "CAM_03"]), Vector2(0.50, 0.14), true, "", Color(0.25, 0.85, 0.95))
	_add_room("CAM_02", "CAM 02", "BIO-LAB CORRIDOR",
		PackedStringArray(["CAM_01", "CAM_04", "CAM_06"]), Vector2(0.24, 0.38), true, "", Color(0.35, 0.95, 0.65))
	_add_room("CAM_03", "CAM 03", "SERVER CORE",
		PackedStringArray(["CAM_01", "CAM_05", "CAM_06"]), Vector2(0.76, 0.38), true, "", Color(0.40, 0.80, 1.0))
	_add_room("CAM_04", "CAM 04", "WEST AIRLOCK HALL",
		PackedStringArray(["CAM_02", "LEFT_DOOR"]), Vector2(0.20, 0.68), true, "", Color(0.95, 0.65, 0.30))
	_add_room("CAM_05", "CAM 05", "EAST VENTILATION",
		PackedStringArray(["CAM_03", "RIGHT_DOOR", "OVERHEAD_VENT"]), Vector2(0.80, 0.68), true, "", Color(0.95, 0.50, 0.45))
	_add_room("CAM_06", "CAM 06", "POWER SUBSTATION",
		PackedStringArray(["CAM_02", "CAM_03"]), Vector2(0.50, 0.48), true, "", Color(1.0, 0.85, 0.25))

	_add_room("LEFT_DOOR", "WEST", "WEST SECURITY DOOR",
		PackedStringArray(["CAM_04"]), Vector2(0.28, 0.88), false, "left", Color(1.0, 0.3, 0.3))
	_add_room("RIGHT_DOOR", "EAST", "EAST SECURITY DOOR",
		PackedStringArray(["CAM_05"]), Vector2(0.72, 0.88), false, "right", Color(1.0, 0.3, 0.3))
	_add_room("OVERHEAD_VENT", "VENT", "CEILING VENT SHAFT",
		PackedStringArray(["CAM_05"]), Vector2(0.50, 0.74), false, "vent", Color(0.95, 0.65, 0.25))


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
