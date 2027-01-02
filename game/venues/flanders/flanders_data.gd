extends Resource
## Land and roads between Roubaix and Ghent, baked by assets/source_blender/flanders.
@export var origin := Vector2.ZERO ## North-west corner of the height map.
@export var columns := 0
@export var grid := 10.0
@export var land := PackedFloat32Array()
@export var size := Vector2.ONE ## Metres covered by land.jpg.
@export var water_y := 0.0
@export var bridge := Vector3.ZERO ## x, z and heading of the river crossing.
@export var canal := PackedVector2Array() ## Its middle, a point every 5 m, from wood to wood.
@export var canal_y := 0.0
@export var trees := PackedFloat32Array() ## x, z, kind, road, station
@export var roads: Array[Dictionary] = [] ## {points, heights, limits, sections}
@export var timed := PackedStringArray()
@export var marks := {} ## Stations with a name, only for the Ardennes.
@export var forest := PackedByteArray() ## On the grid of the land: 0 open, 1 woods far away, 2 woods within sight.
@export var rivers: Array[Dictionary] = [] ## {road, course, white, wide, open}, a point every 1.5 m, downstream; open: 1 = no left bank here, 2 = no right bank.
