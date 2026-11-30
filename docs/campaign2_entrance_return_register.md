# Campaign 2 interior entrance and return register

**Source:** Hex-crpg Campaign 2, pinned commit `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Target:** Silverhart Saga 3D, World Map 1.0 feature branch  
**Canonical data:** `data/world/campaign2_entry_return_contracts.json`  
**Validation:** `Campaign2EntryReturnContractRegistry` and `tests/test_campaign2_entry_return_contracts.gd`

## Inventory

- 71 authored location records have an explicit entry/return classification.
- 62 are single-floor locations: 50 linked, 6 active exterior gaps, 5 deferred Silverhart records, and 1 documented legacy exception.
- 9 locations have multiple floors: 2 linked, 3 active site transitions and 4 deferred Kragmoor/Silverhart records.
- A linked record means its stable location/building relationship exists; it does **not** by itself prove that the approach is walkable or that the player can traverse the threshold in-game.

## Status meanings

| Status | Meaning |
|---|---|
| `linked` | Exterior/building identity is linked to the interior record. Runtime and return-path validation still apply. |
| `site_transition` | A physical site entrance or deliberate secret-passage network connects the location. |
| `exterior_missing` | The interior floor and entrance object exist, but its exterior site/structure is not yet linked. |
| `geometry_incomplete` | The source location has a partial/ambiguous room footprint; do not invent a finished interior. |
| `deferred_beyond_world_map_1_0` | Known unfinished Kragmoor/Silverhart entry work deliberately excluded from the 1.0 backlog. Preserve the record for later. |
| `legacy_unreferenced` | Historical duplicate carve with no live playable location. Keep it excluded from runtime. |

## Location contracts

### linked (52)

| Location | Floors | Entry object | Threshold (q,r) | Approach / return (q,r) | Return policy |
|---|---:|---|---:|---:|---|
| `hollowmere_chapel` | 1 | hollowmere_chapel_east_door (door_open) | (-11, 0) | (-10, 0) | `walk_back_through_same_physical_threshold` |
| `hollowmere_general_store` | 1 | hollowmere_general_store_north_door (door_open) | (0, 15) | (0, 14) | `walk_back_through_same_physical_threshold` |
| `hollowmere_house` | 1 | hollowmere_house_south_door (door_open) | (0, -10) | (0, -9) | `walk_back_through_same_physical_threshold` |
| `hollowmere_tavern` | 1 | hollow_tankard_front_door (door_closed) | (0, 4) | (0, 5) | `walk_back_through_same_physical_threshold` |
| `mira_house` | 1 | mira_house_west_door (door_open) | (10, 9) | (9, 9) | `walk_back_through_same_physical_threshold` |
| `oskar_house` | 1 | oskar_house_east_door (door_open) | (-4, 9) | (-3, 9) | `walk_back_through_same_physical_threshold` |
| `hollowmere_guild_den` | 1 | hollowmere_guild_den_door (door_open) | (-12, -6) | (-12, -5) | `walk_back_through_same_physical_threshold` |
| `emberlode_bunkhouse` | 1 | emberlode_bunkhouse_north_door (door_open) | (-252, 26) | (-252, 25) | `walk_back_through_same_physical_threshold` |
| `emberlode_foremans_hall` | 1 | emberlode_foremans_hall_east_door (door_open) | (-253, 22) | (-252, 22) | `walk_back_through_same_physical_threshold` |
| `old_mac_farmhouse` | 1 | old_mac_farmhouse_east_door (door_open) | (3, 194) | (4, 194) | `walk_back_through_same_physical_threshold` |
| `reddale_guardhouse` | 1 | reddale_guardhouse_door (door_open) | (137, 24) | (138, 24) | `walk_back_through_same_physical_threshold` |
| `reddale_guildhouse` | 1 | reddale_guildhouse_door (door_open) | (143, 34) | (142, 34) | `walk_back_through_same_physical_threshold` |
| `reddale_inn` | 1 | reddale_inn_door (door_open) | (138, 28) | (138, 27) | `walk_back_through_same_physical_threshold` |
| `reddale_manor` | 1 | reddale_manor_door (door_open) | (143, 14) | (142, 14) | `walk_back_through_same_physical_threshold` |
| `reddale_reeve_house` | 1 | reddale_reeve_house_door (door_open) | (138, 20) | (138, 21) | `walk_back_through_same_physical_threshold` |
| `reddale_smithy` | 1 | reddale_smithy_door (door_open) | (137, 32) | (138, 32) | `walk_back_through_same_physical_threshold` |
| `silverhart_palace` | 2 | grand_hall_front_door (door_closed) | (8, -491) | (8, -490) | `walk_back_through_same_physical_threshold` |
| `silverhart_palace_wizard_tower` | 3 | wizard_tower_door (door_open) | (-7, -484) | (-7, -485) | `walk_back_through_same_physical_threshold` |
| `silverhart_palace_council_chamber` | 1 | council_front_door (door_open) | (-2, -494) | (-1, -494) | `walk_back_through_same_physical_threshold` |
| `silverhart_thieves_guild` | 1 | thieves_guild_front_door (door_open) | (14, -428) | (14, -429) | `walk_back_through_same_physical_threshold` |
| `silverhart_stables` | 1 | stables_front_door (door_open) | (-19, -502) | (-18, -502) | `walk_back_through_same_physical_threshold` |
| `silverhart_general_goods` | 1 | general_goods_front_door (door_open) | (-19, -490) | (-18, -490) | `walk_back_through_same_physical_threshold` |
| `silverhart_clothier` | 1 | clothier_front_door (door_open) | (-32, -502) | (-33, -502) | `walk_back_through_same_physical_threshold` |
| `silverhart_magic_shop` | 1 | magic_shop_front_door (door_open) | (-32, -490) | (-33, -490) | `walk_back_through_same_physical_threshold` |
| `millbrook_house` | 1 | millbrook_house_east_door (door_open) | (4, -366) | (5, -366) | `walk_back_through_same_physical_threshold` |
| `silverhart_elven_embassy` | 1 | silverhart_elven_embassy_east_door (door_open) | (3, -466) | (4, -466) | `walk_back_through_same_physical_threshold` |
| `silverhart_dwarven_embassy` | 1 | silverhart_dwarven_embassy_west_door (door_open) | (13, -470) | (12, -470) | `walk_back_through_same_physical_threshold` |
| `silverhart_aldenreach_embassy` | 1 | silverhart_aldenreach_embassy_east_door (door_open) | (3, -460) | (4, -460) | `walk_back_through_same_physical_threshold` |
| `silverhart_corvane_embassy` | 1 | silverhart_corvane_embassy_west_door (door_open) | (13, -463) | (12, -463) | `walk_back_through_same_physical_threshold` |
| `silverhart_ironbond_office` | 1 | silverhart_ironbond_office_east_door (door_open) | (4, -454) | (5, -454) | `walk_back_through_same_physical_threshold` |
| `silverhart_grand_cathedral` | 1 | silverhart_grand_cathedral_west_door (door_open) | (10, -451) | (9, -451) | `walk_back_through_same_physical_threshold` |
| `silverhart_commons_inn` | 1 | silverhart_commons_inn_south_door (door_open) | (8, -526) | (8, -525) | `walk_back_through_same_physical_threshold` |
| `silverhart_warrens_shack_west` | 1 | silverhart_warrens_shack_west_south_door (door_open) | (2, -431) | (2, -430) | `walk_back_through_same_physical_threshold` |
| `silverhart_warrens_shack_centre` | 1 | silverhart_warrens_shack_centre_north_door (door_open) | (5, -429) | (5, -430) | `walk_back_through_same_physical_threshold` |
| `silverhart_warrens_shack_east` | 1 | silverhart_warrens_shack_east_south_door (door_open) | (11, -431) | (11, -430) | `walk_back_through_same_physical_threshold` |
| `silverhart_north_cottage_one` | 1 | silverhart_north_cottage_one_east_door (door_open) | (37, -507) | (38, -507) | `walk_back_through_same_physical_threshold` |
| `silverhart_north_cottage_two` | 1 | silverhart_north_cottage_two_east_door (door_open) | (37, -513) | (38, -513) | `walk_back_through_same_physical_threshold` |
| `silverhart_north_cottage_three` | 1 | silverhart_north_cottage_three_east_door (door_open) | (37, -519) | (38, -519) | `walk_back_through_same_physical_threshold` |
| `silverhart_east_house_one` | 1 | silverhart_east_house_one_east_door (door_open) | (28, -479) | (29, -479) | `walk_back_through_same_physical_threshold` |
| `silverhart_east_house_two` | 1 | silverhart_east_house_two_east_door (door_open) | (34, -480) | (35, -480) | `walk_back_through_same_physical_threshold` |
| `silverhart_east_house_three` | 1 | silverhart_east_house_three_east_door (door_open) | (24, -470) | (25, -470) | `walk_back_through_same_physical_threshold` |
| `silverhart_east_house_four` | 1 | silverhart_east_house_four_east_door (door_open) | (27, -471) | (28, -471) | `walk_back_through_same_physical_threshold` |
| `silverhart_middle_ring_house_east` | 1 | silverhart_middle_ring_house_east_east_door (door_open) | (51, -496) | (52, -496) | `walk_back_through_same_physical_threshold` |
| `silverhart_middle_ring_house_northeast` | 1 | silverhart_middle_ring_house_northeast_east_door (door_open) | (49, -538) | (49, -539) | `walk_back_through_same_physical_threshold` |
| `silverhart_middle_ring_house_north` | 1 | silverhart_middle_ring_house_north_north_door (door_open) | (8, -538) | (8, -539) | `walk_back_through_same_physical_threshold` |
| `silverhart_middle_ring_house_west` | 1 | silverhart_middle_ring_house_west_west_door (door_open) | (-34, -496) | (-35, -496) | `walk_back_through_same_physical_threshold` |
| `silverhart_middle_ring_house_southwest` | 1 | silverhart_middle_ring_house_southwest_west_door (door_open) | (-34, -455) | (-35, -455) | `walk_back_through_same_physical_threshold` |
| `silverhart_middle_ring_house_southeast` | 1 | silverhart_middle_ring_house_southeast_west_door (door_open) | (20, -452) | (19, -452) | `walk_back_through_same_physical_threshold` |
| `silverhart_noble_neighbor_house` | 1 | silverhart_noble_neighbor_house_east_door (door_open) | (48, -502) | (49, -502) | `walk_back_through_same_physical_threshold` |
| `silverhart_outlying_house_east` | 1 | silverhart_outlying_house_east_south_door (door_open) | (63, -544) | (63, -543) | `walk_back_through_same_physical_threshold` |
| `silverhart_outlying_house_far_east` | 1 | silverhart_outlying_house_far_east_south_door (door_open) | (88, -544) | (88, -543) | `walk_back_through_same_physical_threshold` |
| `silverhart_outlying_house_west` | 1 | silverhart_outlying_house_west_east_door (door_open) | (22, -476) | (23, -476) | `walk_back_through_same_physical_threshold` |

### site transition (3)

| Location | Floors | Entry object | Threshold (q,r) | Approach / return (q,r) | Return policy |
|---|---:|---|---:|---:|---|
| `emberlode_mine` | 3 | mine_front_door (door_open) | (-252, 18) | (-252, 19) | `return_to_surface_entrance_and_reciprocal_stairs` |
| `silthandriel` | 3 | tree_stair_up (stair_up) | (-252, 932) | (-252, 931) | `reciprocal_stairs_to_surface_clearing` |
| `thieves_cove` | 4 | sunken_cave_front_door (door_open) | (-277, 40) | (-278, 40) | `return_to_surface_entrance_and_reciprocal_stairs` |

### exterior missing (6)

| Location | Floors | Entry object | Threshold (q,r) | Approach / return (q,r) | Return policy |
|---|---:|---|---:|---:|---|
| `corvin_ashgrave_barrow` | 1 | barrow_entrance_door (door_open) | (60, -160) | (59, -160) | `return_to_surface_entrance` |
| `vessel_seekers_crypt` | 1 | crypt_entrance_door (door_open) | (29, -154) | (28, -154) | `return_to_surface_entrance` |
| `lich_chapterhouse` | 1 | chapterhouse_east_door (door_open) | (-36, -346) | (-35, -346) | `return_to_surface_entrance` |
| `abandoned_house` | 1 | abandoned_house_west_door (door_open) | (11, -176) | (10, -176) | `return_to_surface_entrance` |
| `northwatch_keep` | 1 | northwatch_keep_door (door_open) | (273, -21) | (274, -21) | `return_to_surface_entrance` |
| `ridgehold_keep` | 1 | ridgehold_keep_door (door_open) | (426, 45) | (426, 46) | `return_to_surface_entrance` |

### deferred beyond World Map 1.0 (9)

| Location | Floors | Entry object | Threshold (q,r) | Approach / return (q,r) | Return policy |
|---|---:|---|---:|---:|---|
| `kragmoor` | 6 | gate_door (door_open) | (908, -605) | (908, -604) | `deferred_beyond_world_map_1_0` |
| `silverhart_palace_barracks` | 2 | missing_barracks_interior_door (missing_door_object) | (18, -494) | (17, -494) | `deferred_beyond_world_map_1_0` |
| `silverhart_palace_tunnel` | 2 | palace_secret_passage (secret_passage) | (-9, -492) | — | `deferred_beyond_world_map_1_0` |
| `silverhart_city_tunnel` | 2 | city_secret_passage (secret_passage) | (-20, -489) | — | `deferred_beyond_world_map_1_0` |
| `silverhart_corstane_manor` | 1 | silverhart_corstane_manor_west_door (door_open) | (36, -502) | (35, -502) | `deferred_beyond_world_map_1_0` |
| `silverhart_builder_house` | 1 | — | — | — | `deferred_beyond_world_map_1_0` |
| `silverhart_outlying_house_1` | 1 | silverhart_outlying_house_1_south_door (door_open) | (23, -544) | (23, -543) | `deferred_beyond_world_map_1_0` |
| `silverhart_outlying_house_2` | 1 | silverhart_outlying_house_2_south_door (door_open) | (48, -544) | (48, -543) | `deferred_beyond_world_map_1_0` |
| `silverhart_outlying_house_3` | 1 | silverhart_outlying_house_3_east_door (door_open) | (-30, -476) | (-29, -476) | `deferred_beyond_world_map_1_0` |

### legacy unreferenced (1)

| Location | Floors | Entry object | Threshold (q,r) | Approach / return (q,r) | Return policy |
|---|---:|---|---:|---:|---|
| `hollowmere_store` | 1 | — | — | — | `not_a_live_location` |

## Active 1.0 gaps and deferred exceptions

1. **Six active exterior-missing sites:** Corvin Ashgrave's Barrow, Vessel-Seeker's Crypt, Lich Chapterhouse, Abandoned House, Northwatch Keep and Ridgehold Keep. Their interior entrance objects and approach coordinates are recorded; the exterior/site joins remain the active entry/return work.
2. **Nine deferred records:** Kragmoor, the remaining Silverhart Palace Barracks door, both Silverhart secret-tunnel entry links, Corstane Manor, Builder's House and the three numbered Silverhart outlying houses. They remain in the register but are not World Map 1.0 blockers.
3. **Hollowmere legacy store:** retained as a non-playable legacy exception so it cannot become a duplicate store.
4. **Active multi-floor site transitions:** Emberlode Mine, Sil'thandriel and Thieves' Cove have explicit entry/return classifications and reciprocal stair contracts. Their in-game traversal still needs verification.
5. **Secret tunnel stubs:** the deferred Palace and City tunnel locations retain their discovered surface-passage references. They do not have invented exterior approach hexes of their own.
6. **Fast-travel network:** the special three-node tunnel fast-travel network is a source-faithful exception, not a reason to add teleport doors to ordinary buildings.

## World Map 1.0 acceptance

- Ordinary buildings remain in one continuous world: walk through the same physical threshold in both directions.
- Every active threshold has a walkable approach, a stable door/object ID and a destination floor/landing.
- Natural sites have an authored physical entrance and an explicit return to the same surface location.
- Every multi-floor stair is reciprocal and returns to the same shaft coordinate.
- Door state, secret discovery and other persistent object state remain in simulation/location data, not in the rendered mesh.
- Any source exception is documented; missing exterior geometry or room geometry is never silently counted as ported.

This register is an implementation checklist, not a completion claim. The runtime validation still needs to verify the six active exterior joins and in-game traversal for the three active multi-floor site transitions.
