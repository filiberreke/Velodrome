extends Resource
## Land and roads between Roubaix and Ghent, baked by assets/source_blender/flanders.
@export var origin := Vector2.ZERO ## North-west corner of the height map.
@export var columns := 0
@export var grid := 10.0
@export var land := PackedFloat32Array()
@export var size := Vector2.ONE ## Metres covered by land.jpg.
@export var water_y := 0.0
@export var bridge := Vector3.ZERO ## x, z and heading of the river crossing.
@export var trees := PackedFloat32Array() ## x, z, kind, road, station
@export var roads: Array[Dictionary] = [] ## {points, heights, limits, sections}
@export var timed := PackedStringArray()
@export var marks := {} ## Stations with a name, only for the Ardennes.
