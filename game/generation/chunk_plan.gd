class_name ChunkPlan
extends RefCounted
## A certified, ready-to-spawn corridor chunk.

var index: int = 0
var definition: ChunkDefinition
var theme: int = 0
var band: int = 0
var speed: float = 35.0
var z_start: float = 0.0        # world z of the entry plane (current origin frame)
var length: float = 100.0
var start_distance: float = 0.0 # accumulated route distance at entry
var obstacles: Array = []       # Array[ObstacleSpec], chunk-local
var safe_path: PackedVector3Array = PackedVector3Array()  # chunk-local certified route
var pickups: PackedVector3Array = PackedVector3Array()    # chunk-local energy orbs
var exit_mask: PackedByteArray = PackedByteArray()
var attempts: int = 1
var fell_back: bool = false
var root: Node3D                # active visual root while spawned
var powerup_type: int = -1            # Powerups.Type or -1
var powerup_pos: Vector3 = Vector3.ZERO  # chunk-local, on the certified route
var powerup_alive: bool = false
var powerup_node: Node3D
var orb_mm: MultiMeshInstance3D       # all energy orbs of this chunk: one draw
var pickup_alive: PackedByteArray = PackedByteArray()
var movers: Array = []                 ## spawned ObstacleNodes with motion
var bonus: bool = false                ## wormhole bonus chunk: no hazards, many orbs
var portal_pos: Vector3 = Vector3.ZERO ## chunk-local wormhole entrance, on the route
var portal_alive: bool = false
var portal_node: Node3D
var event: int = -1                    ## WorldEvents.Type active in this chunk
var event_id: int = -1                 ## chunk index where this event began


func z_end() -> float:
	return z_start - length


func uid_for(spec: ObstacleSpec) -> int:
	return index * 256 + spec.group_id
