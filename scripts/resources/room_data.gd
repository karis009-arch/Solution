class_name RoomData
extends Resource
## Data container describing a facility room/camera node in the navigation graph.

@export var room_id: String = ""
@export var cam_code: String = ""
@export var display_name: String = ""
@export var adjacent_rooms: PackedStringArray = PackedStringArray()
@export var map_position: Vector2 = Vector2.ZERO
@export var is_camera_room: bool = true
@export var door_side: String = "" # "", "left", or "right"
@export var accent_color: Color = Color(0.2, 0.85, 0.65)
