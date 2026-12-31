extends Node
## World-owned bridge from resolved simulation attacks to character presentation.
## Locations provide actor lookup and turn-pacing callbacks; this service owns the
## animation presenter and can be reused by any location that supplies those adapters.

const PRESENTER_SCRIPT := preload("res://scripts/combat_anim/combat_animation_presenter.gd")

var presenter: Node
var _simulation: Object
var _actor_provider: Callable
var _pause_handler: Callable


func _ready() -> void:
	presenter = PRESENTER_SCRIPT.new()
	presenter.name = "CombatAnimationPresenter"
	add_child(presenter)


func configure(simulation: Object, actor_provider: Callable, pause_handler: Callable) -> void:
	_simulation = simulation
	_actor_provider = actor_provider
	_pause_handler = pause_handler


func present_resolved_action(result: Dictionary) -> void:
	if presenter == null or _simulation == null or not _actor_provider.is_valid():
		return
	var actor_by_id: Dictionary = _actor_provider.call()
	var seconds: float = presenter.present(result, actor_by_id, _simulation)
	if seconds > 0.0 and _pause_handler.is_valid():
		_pause_handler.call(seconds)
