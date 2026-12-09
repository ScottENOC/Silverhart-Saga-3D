# Clothing economy and tailoring

The live clothing economy supports the fitted Ara runtime visuals:
- `bra` (catalogue style `standard_bra`)
- `bikini_top`
- `bikini_bottom`
- `skirt`

The supported list lives in `CampaignClothingService.SUPPORTED_VISUALS`. The service resolves each visual through `GarmentCatalog.get_garment_for_visual`, so the catalogue style ID can differ from the equipped visual ID (as it does for `standard_bra`). Shop and tailor transactions do not assume a fixed number of garment types.

## General stores

`CampaignMerchantService.stock_for(merchant_id, world_seconds)` appends procedural garment stock for:
- Wick Hallow's village general store: a small selection.
- Silverhart General Goods: a broader capital selection.

Stock refreshes on a three-day in-game window. Appearance generation reuses `NpcGarmentAllocator.make_starting_appearance`, then applies shop-tier material and skirt-shape weighting. This keeps ordinary shop clothing within the same procedural appearance rules used for NPC clothing rather than exposing every extreme setting as common stock.

## Tailoring

`CampaignClothingService.commission` validates and copies the complete appearance dictionary, charges the player immediately, and records a completion timestamp against `WorldSimulation.clock.world_seconds`. `collect_ready` adds completed garments to inventory without equipping them. Pending orders are included in campaign simulation snapshots and restored on load.

The paid interface is available from the in-game Menu under **Tailor / collect orders**. Opening it collects any ready orders and displays the remaining orders. The Dev Mode interface uses the same controls and validation but commissions free, instant orders.

## Appearance controls

- All supported garments: fabric, custom hex colour and opacity/transparency.
- Bra: coverage, cup thickness, back-band height, shoulder-strap width, strapless mode, support, compression and firmness. Support/compression/firmness drive the runtime body-shape field; outer garments fitted over `underTop` follow the resulting shape and clear the cup footprint.
- Bikini bottom: rise, front coverage, back coverage and leg cut.
- Skirt: length, hem width, waist/top position, hem depth, flare start, flare curve, looseness and ease.
- Bikini top: material, colour and opacity; no unsupported shape sliders are exposed because its current runtime geometry does not consume any.

Only settings consumed by the current runtime generator are exposed. Bra parameters are saved on the equipped item's appearance dictionary, so changing garments or reloading a character does not rely on per-character GLB defaults. The current layer-fit pass handles bra-under-outerwear; arbitrary triangle-to-triangle clearance for every layer combination remains future work.
