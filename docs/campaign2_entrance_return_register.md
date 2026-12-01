# Campaign 2 interior entry and return register

**Source:** Hex-crpg Campaign 2, pinned commit `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Target:** Silverhart Saga 3D, current `dev` baseline  
**Canonical identity data:** `data/world/campaign2_interior_exterior_links.json`  
**Entry/return data:** `data/world/campaign2_entry_return_contracts.json`  
**Validation:** `Campaign2EntryReturnContractRegistry`

## Two independent questions

- `link_status` is copied from the canonical interior/exterior link registry. It answers which exterior building or site identity is associated with an interior location.
- `entry_status` answers whether the physical entrance, exterior approach and return path have been authored and verified.

An incomplete physical entrance must not erase a valid stable-ID building relationship. Likewise, a candidate door does not establish an exterior link by itself. The two registries deliberately keep those facts separate.

## Acceptance

- Every authored multi-storey location has exactly one entry/return contract.
- Every contract source anchor and transition count matches the location manifest.
- Primary entry objects and stair objects resolve by stable ID.
- Reciprocal floor transitions use the same shaft coordinate.
- Ordinary buildings use continuous physical walking; only source-backed cave/dungeon/tunnel exceptions may use streamed transitions.
- The audit is not a claim that every route has passed in-game visual traversal or save/restore QA.

## Deferred spatial work

Kragmoor's surface footprint/entrance and the remaining Silverhart room geometry remain explicit map backlog items. Their existing canonical identity links and site-transition classifications are preserved.
