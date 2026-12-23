class_name SpecimenData
extends Resource
## Data container configuring an escaped lab entity's AI profile, route, and special ability.

@export var specimen_id: String = ""
@export var codename: String = ""
@export var subtitle: String = ""
@export var start_room: String = "CAM_01"
@export var preferred_entry: String = "left" # "left", "right", or "vent"
@export var route_rooms: PackedStringArray = PackedStringArray()
@export var base_ai_by_night: Array[int] = [3, 6, 9, 13, 17]
@export var move_interval: float = 4.5
@export var chase_move_interval: float = 1.8
@export var door_patience: float = 4.0
@export var eye_color: Color = Color(1.0, 0.2, 0.25)

# Unique entity abilities
@export var detects_sound: bool = false       # ENTITY-001: THE DISTORTED
@export var silent_camo: bool = false         # ENTITY-002: THE HOLLOW
@export var ambushes_from_above: bool = false # ENTITY-003: THE MUTANT
