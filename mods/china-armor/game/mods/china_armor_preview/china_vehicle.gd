extends "res://scripts/vehicles/vehicle.gd"

# Stable model identifiers for purchases, saves and network spawns. Native
# chassis indexes are consumed only by the base game's component adapters.
const CATALOG := {
	"99ag": {"id": 10001, "chassis": Kind.T90, "price": 684},
	"ztz20": {"id": 10002, "chassis": Kind.T72, "price": 790, "reverse_scale": 1.15, "main_gun_impact": 200.0},
	"zbl08ag": {"id": 10003, "chassis": Kind.BMP, "price": 460, "forward_scale": 1.10},
	"pgz09ag": {"id": 10004, "chassis": Kind.SAM, "price": 446},
	"scud": {"id": 10005, "chassis": Kind.SCUD, "price": 1920},
	"ms2017": {"id": 10006, "chassis": Kind.KOZAK, "price": 157.5},
	"plz05ag": {"id": 10007, "chassis": Kind.ARTILLERY, "price": 685.87},
	"z10ag": {"id": 10008, "chassis": Kind.APACHE, "price": 1661},
	"z20": {"id": 10009, "chassis": Kind.BLACKHAWK},
}

var china_type: String
var china_unit_id: int
var reverse_scale := 1.0
var _forward_scale := 1.0

func configure_model(key: String) -> void:
	var spec: Dictionary = CATALOG[key]
	china_type = key
	china_unit_id = spec.id
	_forward_scale = spec.get("forward_scale", 1.0)
	set_meta("china_type", key)
	if spec.has("main_gun_impact"):
		set_meta("community_main_gun_impact", float(spec.main_gun_impact))
	if spec.has("reverse_scale"):
		reverse_scale = spec.reverse_scale
		set_meta("community_reverse_scale", reverse_scale)

func setup(g: Node, in_kind: int, in_team: int, at: Vector3, facing: Vector3) -> void:
	var spec: Dictionary = CATALOG.get(china_type, {})
	super.setup(g, int(spec.get("chassis", in_kind)), in_team, at, facing)
	# Join-in-progress may apply puppet_die before the next periodic visual scan.
	var trainer := Engine.get_meta("community_china_trainer",null) as Node
	if is_instance_valid(trainer) and china_type != "z20":
		trainer.call("_swap_model",self)

func top_speed() -> float:
	return super.top_speed() * _forward_scale
