# Clothing economy and tailoring

The clothing economy is catalogue-driven. Currently supported garment styles are:

- `standard_bra`, `lace_bra` and `fishnet_bra` (all use the runtime `bra` visual)
- `bikini_top`
- `bikini_bottom`
- `skirt`

A catalogue style ID identifies the item and its appearance rules; its visual ID selects the runtime geometry. Equipment slots come from the item/catalogue definition, not from character-model defaults. The skirt occupies its own slot, independently of trousers and tights.

## General stores

`CampaignClothingService.stock_for` adds procedural garment stock to:

- Wick Hallow's village general store: a small selection
- Silverhart General Goods: a broader capital selection

Stock refreshes on a three-day in-game window. Every generated store selection includes at least one bra style. Material, colour and opacity are generated through the same appearance allocator used for NPC garments. Shop purchases add the item to inventory; they do not equip it automatically.

## Tailoring

`CampaignClothingService.commission` validates and copies the complete appearance dictionary, charges the player, and records a completion timestamp against `WorldSimulation.clock.world_seconds`. `collect_ready` adds completed garments to inventory without equipping them. Pending orders are included in campaign simulation snapshots and restored on load.

The paid interface is available from the in-game Menu under **Tailor / collect orders**. Dev Mode uses the same controls and validation but commissions free, instant orders.

## Runtime bra geometry and fit

Bra styles share one parametric runtime generator fitted to the wearer's current Ara body. Its controls are:

- Coverage
- Cup thickness/padding
- Band width
- Shoulder-strap width and strapless mode
- Support, compression and firmness

The support/compression/firmness values are stored on the equipped item's appearance. They drive a reversible body-shape field applied to the live body mesh; removing or changing the garment restores and recalculates the body from the remaining equipped items. No bra or other garment is baked into a character GLB.

## Layering and persistence

Garments carry coverage-region and layer-order metadata. Outer garments are fitted against the live body and the lower garments they overlap. A change to a lower garment's geometry, layer mode or body-shaping parameters invalidates the dependent outer-layer fit.

Equipment items and their appearance dictionaries are the source of truth. Save/load restores the equipped items and their appearance settings, then rebuilds the runtime body shape and garment geometry. Character GLBs provide the body and skeleton only.

The catalogue also supports independent equipment slots and compatible layer modes. New garment types should extend the catalogue and supply runtime geometry before being enabled in stores or procedural distribution.
