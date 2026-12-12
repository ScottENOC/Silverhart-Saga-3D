# Clothing economy and tailoring

The live clothing economy supports the fitted Ara runtime visuals `bikini_top`, `bikini_bottom` and `skirt`, plus the bra catalogue styles `standard_bra`, `lace_bra` and `fishnet_bra`. Bra commissions and purchases create ordinary inventory garment objects; fitting remains a separate equip-time operation.

The supported list lives in `CampaignClothingService.SUPPORTED_VISUALS`. The service resolves item/style metadata through `GarmentCatalog`. The dev tailor and paid tailor share the same catalogue-driven panel; the dev version creates free, instant orders, while the paid version retains its normal commission and collection timing. Bra items are not automatically assigned to NPCs or companions.

## General stores

`CampaignMerchantService.stock_for(merchant_id, world_seconds)` appends procedural garment stock for:
- Wick Hallow's village general store: a small selection, including one bra style per refresh.
- Silverhart General Goods: a broader capital selection, including one bra style per refresh.

Stock refreshes on a three-day in-game window. Appearance generation reuses `NpcGarmentAllocator.make_starting_appearance`, then applies shop-tier material and skirt-shape weighting. This keeps ordinary shop clothing within the same procedural appearance rules used for NPC clothing rather than exposing every extreme setting as common stock.

## Tailoring

`CampaignClothingService.commission` validates and copies the complete appearance dictionary, charges the player immediately, and records a completion timestamp against `WorldSimulation.clock.world_seconds`. `collect_ready` adds completed garments to inventory without equipping them. Pending orders are included in campaign simulation snapshots and restored on load.

The paid interface is available from the in-game Menu under **Tailor / collect orders**. Opening it collects any ready orders and displays the remaining orders. The Dev Mode interface uses the same controls and validation but commissions free, instant orders.

## Appearance controls

- All supported garments: fabric, custom hex colour and opacity/transparency.
- Bikini bottom: rise, front coverage, back coverage and leg cut.
- Skirt: length, hem width, waist/top position, hem depth, flare start, flare curve, looseness and ease.
- Bikini top and bras: material, colour and opacity; bra support/compression geometry is deferred to the separate equip-time fitting path.

Only settings consumed by the current runtime generator are exposed. When more garment geometry is implemented, its controls can be added to the catalogue-driven interface without changing the order persistence model.
