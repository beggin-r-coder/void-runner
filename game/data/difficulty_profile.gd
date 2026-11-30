class_name DifficultyProfile
extends Resource
## Difficulty raises one variable at a time: speed, then pattern complexity,
## then hazard density. Pressure waves are followed by recovery space.

@export var band_distances: PackedFloat32Array = PackedFloat32Array([0.0, 800.0, 2000.0, 3600.0])
@export var density_by_band: PackedFloat32Array = PackedFloat32Array([0.5, 0.68, 0.85, 1.0])
@export var pressure_seconds: float = 40.0
@export var theme_length: float = 1500.0
@export var theme_count: int = 6


func band_for(distance: float) -> int:
	var band := 0
	for i in band_distances.size():
		if distance >= band_distances[i]:
			band = i
	return band


func density_for(band: int) -> float:
	return density_by_band[clampi(band, 0, density_by_band.size() - 1)]


func theme_for(distance: float) -> int:
	return int(floor(maxf(distance, 0.0) / theme_length)) % theme_count
