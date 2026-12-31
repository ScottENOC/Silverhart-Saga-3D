# Native leather armour

Leather armour is generated from the wearer's live Ara body surface and skinned to
the existing character skeleton. It does not use per-character fitted GLBs.

## Equipment model

- `reinforced_leather_armor` is one inventory item in the `armour` slot.
- Its cuirass, belt, shoulder straps, pteruges, spaulders, bracers, boots and
  greaves are visual components of that one item. They are not inventory items
  and do not create equipment slots.
- `leather_cap` is a separate item in the `helmet` slot.
- Removing or replacing the armour item removes the complete armour visual group.
- The cap can be hidden with `AraCharacterActor.set_helmet_visible(false)`
  without unequipping it. While visible, it hides embedded and swappable hair;
  hiding or removing it restores the current hairstyle.

## Runtime geometry

The builders use `AraRuntimeBody` region and limb coordinates and
`AraRuntimeShellGeometry` to fit shell surfaces to the current shaped body.
The generator transfers skin weights through the existing shared batch path.
Body-shape changes invalidate the actor's fitting cache; material tint changes
do not trigger geometry rebuilds.

This first pass uses fitted shell panels for the cuirass and component coverage.
It deliberately reuses the existing body-surface topology rather than
introducing body-specific armour GLBs or independently equippable components.
Detailed buckle/strap ornament, material response, tailor controls and
in-engine fit review remain follow-up work.
