extends SceneTree

const PRESENTATION = preload("res://scripts/presentation/campaign_dwelling_world_presentation.gd")

var failures := 0

func _initialize() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var state := CampaignDwellingState.new()
	var initial := PRESENTATION.present_all(parent, state, 1.0)
	_check(bool(initial.get("ok", false)), "Dwelling world presentation should initialise.")
	var presentation_root := parent.get_node_or_null("CampaignDwellingPresentation")
	_check(presentation_root != null, "Presentation root should be created.")
	var field_before_purchase := presentation_root.get_node_or_null("PlayerHomesteadField")
	_check(field_before_purchase == null, "Unowned field should not appear as purchased construction.")

	var journal := CampaignJournal.new()
	var player := CharacterState.new("player", "Player")
	state.complete_action("build_crossroads_cottage", journal, player, "materials", "crossroads_plot")
	player.gold = 50
	_check(bool(state.complete_action("buy_player_field", journal, player, "gold", "crossroads_plot").get("ok", false)), "Player field should be purchasable.")
	player.inventory.append({"instance_id":"field_wood","id":"wood","quantity":16})
	for segment in state.field_boundary_segments():
		var placed := state.place_field_fence(segment.position.x, segment.position.y, player, segment.position)
		_check(bool(placed.get("ok", false)), "Purchased field fence should be renderable.")
	player.gold = 20
	_check(bool(state.buy_field_lamb(player, CampaignDwellingState.FIELD_LAMB_SHOP_HEX).get("ok", false)), "Fenced field should accept the purchased lamb.")
	player.inventory.append({"instance_id":"field_fruit","id":"fruit","quantity":1})
	var tree_hex := Vector2i(18, 27)
	_check(bool(state.plant_apple_tree(tree_hex.x, tree_hex.y, player, tree_hex).get("ok", false)), "Field should accept the planted apple tree.")

	var rendered := PRESENTATION.present_all(parent, state, 1.0)
	_check(bool(rendered.get("ok", false)), "Owned field presentation should rebuild.")
	presentation_root = parent.get_node_or_null("CampaignDwellingPresentation")
	var field_root := presentation_root.get_node_or_null("PlayerHomesteadField") as Node3D
	_check(field_root != null, "Owned field should have a presentation root.")
	if field_root != null:
		_check(field_root.get_child_count() == 18, "Field should render sixteen fences, one orchard tree and one lamb.")
		_check(field_root.get_node_or_null("player_field_fence_16_25") != null, "Fence segment should retain its stable ID.")
		_check(field_root.get_node_or_null("player_field_apple_tree_000002") is SeasonalTreeVisual, "Apple tree should use the shared seasonal tree visual.")
		_check(field_root.get_node_or_null("player_field_lamb_000001") != null, "Lamb should retain its stable livestock ID.")
	parent.free()
	if failures > 0:
		push_error("%d dwelling presentation test(s) failed." % failures)
		quit(1)
		return
	print("Campaign dwelling world presentation tests passed.")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
