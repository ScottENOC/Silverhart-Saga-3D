class_name CampaignMerchantPanel
extends PanelContainer
## Reusable presentation for a merchant's current stock. Purchase decisions are
## emitted to the campaign adapter; this panel never mutates character state.

signal purchase_requested(item_id: String)
signal close_requested

var _merchant_id: String = ""
var _stock: Array[Dictionary] = []
var _buyer_gold: int = 0
var _content: VBoxContainer


func _ready() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -300.0
	offset_right = 300.0
	offset_top = -230.0
	offset_bottom = 230.0
	visible = false
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	add_child(_content)


func present(merchant_id: String, stock: Array[Dictionary], buyer_gold: int) -> void:
	_merchant_id = merchant_id
	_stock = stock.duplicate(true)
	_buyer_gold = buyer_gold
	_rebuild()
	visible = true


func update_buyer_gold(buyer_gold: int) -> void:
	_buyer_gold = buyer_gold
	_rebuild()


func dismiss() -> void:
	visible = false
	close_requested.emit()


func _rebuild() -> void:
	if _content == null:
		return
	for child in _content.get_children():
		child.queue_free()
	var heading := Label.new()
	heading.text = String(_stock[0].get("merchant_name", _merchant_id)) if not _stock.is_empty() else _merchant_id.replace("_", " ").capitalize()
	heading.add_theme_font_size_override("font_size", 24)
	_content.add_child(heading)
	var balance := Label.new()
	balance.text = "Your gold: %d" % _buyer_gold
	_content.add_child(balance)
	var separator := HSeparator.new()
	_content.add_child(separator)
	if _stock.is_empty():
		var empty_label := Label.new()
		empty_label.text = "There is nothing for sale."
		_content.add_child(empty_label)
	for item in _stock:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_content.add_child(row)
		var item_label := Label.new()
		item_label.text = "%s  ·  %d gold" % [String(item.get("name", item.get("item_id", "Item"))), int(item.get("price", 0))]
		item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(item_label)
		var buy_button := Button.new()
		buy_button.text = "Buy"
		buy_button.disabled = _buyer_gold < int(item.get("price", 0))
		buy_button.pressed.connect(_emit_purchase.bind(String(item.get("item_id", ""))))
		row.add_child(buy_button)
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(0.0, 38.0)
	close_button.pressed.connect(dismiss)
	_content.add_child(close_button)


func _emit_purchase(item_id: String) -> void:
	if not item_id.is_empty():
		purchase_requested.emit(item_id)
