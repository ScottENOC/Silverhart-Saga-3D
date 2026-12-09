# Campaign NPC housing and household audit — step 0

## Purpose

Establish where every persistent named NPC and household lives before implementing NPC-owned wardrobes or daily clothing changes. A character's current spawn point, work station or dialogue location is not proof of their home.

This is an audit and data-contract proposal, not a claim that all NPCs already have homes. Do not invent family ties or silently assign residents to buildings simply because the names appear to match.

## Core residence rules

1. **A household has a residence, not necessarily one house per NPC.** Partners, parents, children and other explicitly related household members share a dwelling where the source supports that relationship.
2. **Tavern and inn proprietors normally live at their place of business.** The residence should be a private room or private quarters within the inn/tavern, not an unrelated house elsewhere. Garrick Holt is already an explicit example: the Hollow Tankard upper floor contains "GARRICK'S ROOM" as well as guest rooms. Apply this convention to other innkeepers only when their building/interior has private quarters or can be extended to provide them.
3. **Shopkeepers may live above or behind their shop**, but this must be supported by the building/interior or authored household data. Do not assume every merchant does.
4. **Communal residences are valid homes.** Bunkhouses, barracks, guild halls, monasteries, embassies, keeps, camps and other institution-specific quarters can house workers, guards, initiates, travellers or members.
5. **Travellers, adventurers, temporary visitors and active companions need explicit non-household statuses**, not fabricated homes. Companions may use the party's camp while travelling and retain a separate home only if the lore establishes one.
6. **Keep household membership separate from employment.** A blacksmith working in a smithy does not automatically live there.
7. **Use stable IDs** for NPCs, households, dwellings and rooms. Never use display names, scene names or current hex positions as identity.
8. Every assignment must record its evidence and confidence: `confirmed`, `strongly_implied`, `proposed` or `unknown`. Only confirmed assignments should become authoritative runtime data without review.

## Current data inventory

The campaign has several overlapping sources of population data:
- `data/characters/hollowmere_npcs.json`: opening Hollowmere cast, including companions and temporary encounter characters.
- `data/characters/campaign2_named_npc_profiles.json`: supplemental named identities; its description says it supplements a 120-person roster baseline.
- `data/world/campaign2_settlement_layouts.json`: settlement buildings and local NPC placements.
- `data/settlements/hollowmere/buildings.gd` and `placements.gd`: Hollowmere's authored buildings and opening actor positions.
- `data/campaign/campaign2_named_npc_placements.json`: additional placements in multi-storey locations.
- `scripts/simulation/campaign_dwelling_state.gd`: player-owned dwelling state and a small resident registry. This is not a world-wide NPC housing register.
- `scripts/world/campaign_household_world_service.gd`: currently presents the special case of Steward Halvard Greer at Silverhart Manor. It is not a general household simulation.

The settlement catalogue currently registers Hollowmere, Millbrook, Emberlode, Reddale, Silverhart, Old Mac's Farmstead, Skarn-tooth Camp, Skarnak's Hold and several special sites. A count of NPC profile records is not a count of unique active residents: the sources include duplicates, templates, companions, background patrons, encounter actors and characters who are not currently spawned.

### Settlement building and resident coverage

The following is a structural inventory from the authored settlement layout file. The counts are buildings and NPC placement records, not proof of resident assignments.

| Settlement/site | NPC placements | Building records | Housing-relevant structures | Audit finding |
|---|---:|---:|---|---|
| Hollowmere | opening cast in separate files | 8 authored structures | elder house, Mira house, Oskar house, guild-den exterior, Old Mac farmhouse; Hollow Tankard has an upper floor | Some strong candidate matches; only Garrick's private room is explicitly labelled as his residence. |
| Millbrook | 2 | 1 | one house | Two NPC placements and one house; cannot assume both live there. Supplemental profile lists many more Millbrook residents, so population/building coverage is incomplete. |
| Emberlode | 3 | 3 | foreman's hall, bunkhouse | Communal accommodation exists, but the individual assignments for Corran, Bettina and Rennik are not authored. Supplemental profiles list additional residents. |
| Reddale | 13 | 6 | inn, reeve house, manor, guildhouse | Innkeeper Nella should have private quarters in the inn. Other household-to-building assignments are not explicit. |
| Silverhart | 41 | 40 | palace/royal bedroom, barracks, inn, manor, embassies, numerous houses and guild properties | Ample housing structures exist, but the 41 placed NPCs are not mapped to specific homes/rooms. |
| Old Mac's Farmstead | 2 | 1 | farmhouse | Old Mac is a strong candidate for the farmhouse; Reyna's status is not established by the placement data. |
| Skarn-tooth Camp | 4 | 7 | chief's hut and five other huts | Huts imply residential capacity, but occupants are not assigned. |
| Skarnak's Hold | 2 | 9 | warlord's hut and seven other huts | Huts imply residential capacity, but occupants are not assigned. |
| Abandoned House site | 0 | 1 | abandoned house | Not an occupied household in the current layout. |
| Silver Flame Chapterhouse site | 0 | 1 | chapterhouse | Institutional residence may be appropriate for members, but occupants need source-backed assignments. |
| Northwatch Keep site | 1 | 1 | keep | Commander/guard quarters are plausible; no specific residence assignment exists. |
| Ridgehold Keep site | 0 | 1 | keep | No resident placement in this record. |

Note: Hollowmere's building count includes the general store, chapel and barn as non-residential structures. The guild-den exterior is not automatically a private home. The Hollow Tankard is authored separately and its upper-floor layout is the source for Garrick's room and guest rooms.

## Evidence-backed initial findings

### Hollowmere

- **Garrick Holt — confirmed residence at the Hollow Tankard.** The upper-floor layout explicitly labels "GARRICK'S ROOM". This is the model for tavern keepers living on-site.
- **Elder Marta Wynfield — likely Elder's House, not yet an explicit assignment.** There is an authored `elder_house` and a matching elder NPC, but the data does not currently bind them.
- **Mira Ashbrook — likely Mira House, not yet an explicit assignment.** Matching names are suggestive, but the residence link is not authored.
- **Oskar Vinn — likely Oskar House, not yet an explicit assignment.** Matching names are suggestive, but the residence link is not authored.
- **Old Mac — likely Old Mac's Farmhouse, not yet an explicit assignment.** His farmstead placement and the farmhouse support this inference; confirm household members before assigning.
- **Wick Hallow — unknown.** The general store is his workplace; no private living quarters or residence assignment has been identified.
- **Hendra Wells and Tam Wells — parent/child household indicated by the authored profile titles ("Worried Mother" and "Village Boy"), but the dwelling is unknown.** Do not assign them to Mira's or Oskar's house by proximity.
- **Yvette Marlow, Bram Fenwick (background patron) and Rowan Fletcher — unknown.** Current starts are not residence evidence.
- **Dray Coltayne, Tomlin Brask and Hask Greel — temporary encounter antagonists, not ordinary Hollowmere household residents.** Their actual home/quarters elsewhere, if any, must be determined from source lore.
- **Wren and the other companions — party/camp status while travelling; do not assign them permanent Hollowmere homes merely because they appear in the opening cast.**

### Tavern and inn proprietors

- **Garrick Holt / Hollow Tankard:** private room already explicitly authored upstairs.
- **Nella Brook / Reddale Inn:** innkeeper placement exists; audit/extend the inn interior to provide her private quarters and bind her residence there.
- **Hollis Vane / Silverhart Commons Inn:** innkeeper placement exists; bind him to private inn quarters, checking the existing interior layout first.
- **Edda Crowl / Millbrook:** supplemental profile identifies her as innkeeper, but Millbrook's current settlement layout has only one house and no inn building record. This is a clear building/population gap; do not place her in the lone house without evidence.
- **Tansy Pike / Emberlode:** supplemental profile identifies her as alewife, not necessarily innkeeper. Determine whether she runs a tavern/alehouse and whether that building has living quarters before applying the tavern-owner rule.

## Immediate gaps to resolve

1. **World-wide coverage gap:** no authoritative registry maps every persistent named NPC to a home, household or explicit non-residential status.
2. **Millbrook mismatch:** supplemental population contains multiple named residents and an innkeeper, while the current layout has one house and only two NPC placement records. Reconcile the source builders and supplemental profiles before assigning homes.
3. **Emberlode capacity/assignment gap:** bunkhouse and foreman's hall exist, but the named residents and supplemental worker profiles are not allocated to them.
4. **Reddale residence mapping:** several residential/institutional buildings exist; no household mapping exists. Innkeeper quarters should be explicit.
5. **Silverhart mapping:** many homes, barracks, inn, royal quarters and embassy buildings exist; assignments for residents, guards, merchants, staff, diplomats and guild members are missing.
6. **Hollowmere private quarters:** Garrick's room is explicit; the other named households need evidence-backed bindings. Wick's residence and Hendra/Tam's home are unresolved.
7. **Special populations:** assign communal or institutional residence rules for guards, miners, soldiers, clergy, diplomats, guild members and camp factions. Distinguish permanent members from visitors and quest-only spawns.

## Proposed authoritative data contract

After the audit is reconciled, add a world-owned household/residence registry, separate from player-owned `CampaignDwellingState`. Suggested shape:

- `households[]`: stable household ID, member character IDs, residence ID, household type, source/evidence and confidence.
- `residences[]`: stable dwelling/building ID, settlement/location ID, building ID, optional interior/room ID, residence kind and capacity.
- `character_residence_status[]`: explicit status for every persistent NPC not in a household, e.g. `travelling`, `camping`, `barracks`, `institutional`, `temporary_guest`, `unknown`.
- Tavern/inn proprietors should point to a private room inside the tavern/inn residence, while guests use separate guest rooms.
- A household may contain multiple NPCs; a residence may contain multiple households only where separate rooms/units are authored.
- Save/load should persist household changes and residence state, but static authored identity/residence definitions should remain data-driven.

Do not implement daily wardrobe changes until the registry is complete enough to answer: who owns the wardrobe, where is it stored, and which room can the NPC physically reach?

## Acceptance criteria for step zero

- Every persistent named NPC in the reconciled campaign roster has exactly one explicit residence/household assignment or an explicit non-residential status.
- Every assigned building/residence ID resolves to an authored world building or a documented institutional residence.
- No household exceeds its authored capacity without an explicit shared-room/communal accommodation rule.
- Tavern/inn proprietors live on-site in private quarters; guest rooms remain separate.
- Family relationships are only encoded when supported by source lore or confirmed authored canon.
- Quest-only actors, enemies, visitors and procedural population templates are not misclassified as permanent residents.
- Automated validation reports unresolved NPCs, orphaned households, missing buildings, invalid room IDs and capacity conflicts.
- The register is stable-ID based and can later drive household routines, wardrobe storage and save/load.

## Next implementation sequence

1. Finish reconciling the full unique NPC roster against every settlement, multi-storey location, quest-spawn source and procedural resident source.
2. Resolve the evidence gaps above, including the missing Millbrook inn and Edda Crowl's residence.
3. Author the household/residence register and validator.
4. Only then implement NPC-owned wardrobes and daily outfit selection.
