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
- `data/characters/legacy_named_npcs.json`: 98 race/gender-identifiable named-NPC records in the current extracted legacy roster. `data/characters/campaign2_named_npc_profiles.json` contains 62 supplemental profile records, but its description refers to a 120-person baseline. Those figures and source IDs do not reconcile cleanly; do not claim a definitive unique campaign population until the source lists are reconciled by stable identity.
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

## Roster reconciliation — source-level results

This pass reconciles the current repository's authored population sources. It is deliberately an evidence audit, not a blanket home assignment.

### What the counts actually mean

| Source | Records | What it represents | Housing treatment |
|---|---:|---|---|
| `legacy_named_npcs.json` | 98 | Race/gender-identifiable named-NPC records extracted from legacy campaign content | Candidate named-person roster; includes people who may be temporary, quest-only or placed elsewhere. |
| `campaign2_named_npc_profiles.json` | 62 | Supplemental named profile records | Not 62 additional unique people: 32 display names overlap the 98-record list. Several stable IDs differ, so names alone are not safe merge keys. |
| `hollowmere_npcs.json` | 22 | Opening Hollowmere cast | Includes companions, player avatar, background patron and three Ironbond encounter actors; not 22 resident villagers. |
| `campaign2_settlement_layouts.json` | 68 | Settlement/site NPC placement records across the listed layouts | Placement/start location only, not a home register. 58 names match the legacy named list; 10 placement IDs do not. |
| `campaign2_named_npc_placements.json` | 3 | Additional multi-storey placements | Current placements are High Cleric Adelram at the Grand Cathedral, Baron Corwin at Reddale Manor and Guildmaster Petra Voss at Reddale Guildhouse; these are work/scene placements, not proof of residence. |
| `legacy_enemy_roster.json` | 35 | Enemy templates | Excluded from household membership unless a specific named, persistent character is separately authored. |
| Procedural NPC factory | template-driven | Generates profiles rather than enumerating permanent individuals | Generated guards/population need a runtime residence policy; templates must not be counted as fixed households. |

The supplemental 62 records are sourced from: campaign2 content (34 records across the two source labels), the Millbrook expansion (12), Emberlode expansion (10), the Silver Flame chapterhouse (3), Aldric's oath quest (1), and Wren's Crown/Quiet Hand quest content (2). The 32 overlapping display names include people such as Hendra and Tam Wells, Baron Corwin, Guildmaster Petra Voss, Queen Seraphine, Tomas Wren, Del Ashworth, The Bone Trader, High Cleric Adelram, Old Hessa, several fort soldiers, and the dwarf/elf court cast. Because some records use different IDs or generic role names, the audit must retain aliases and source references rather than deduplicating on display name alone.

**Population total remains unresolved.** The 98-record legacy extract, the supplemental file's claim about a 120-person baseline, and the 62 supplemental profiles do not establish a single authoritative unique-person count. A later data migration should create canonical character IDs and explicit aliases, then report the deduplicated count. The 35 enemy templates, 22 opening-cast records and 68 placement records are different kinds of records and must not be added together.

### Settlement-by-settlement reconciliation

#### Hollowmere

The opening cast is explicitly role-tagged in `hollowmere_npcs.json`:
- **Potential resident NPCs:** Garrick Holt (tavern keeper), Mira Ashbrook, Oskar Vinn, Wick Hallow (general store keeper), Yvette Marlow, Hendra Wells, Elder Marta Wynfield, Bram Fenwick (background patron).
- **Traveller:** Rowan Fletcher is explicitly described as a wandering hunter; his camp dialogue calls him an overnight guest who leaves at dawn. He should be `travelling` / `temporary_guest`, not a Hollowmere householder.
- **Companions/player:** Wren, Aldric, Nix, Grukk, Reyna, Mirabel, Fenn, Brother Alden and Snik are party/companion records, not local residents simply because the opening cast file includes them. Their longer-term home status remains separate lore.
- **Temporary encounter:** Dray Coltayne, Tomlin Brask and Hask Greel are the Ironbond shakedown antagonists. Do not allocate them to Hollowmere homes.
- **Building evidence:** Elder's House, Mira House and Oskar House exist as distinct buildings; Old Mac's farmhouse is authored; the guild-den exterior is not a proven residence. Garrick's room is the only explicit private-residence label in the Tankard upper floor. The general store is Wick's workplace, not proof of accommodation.
- **Unresolved:** no household assignment for Yvette, Bram, Hendra/Tam, Wick or the other local villagers. Hendra's title and Tam's title imply a mother/child relationship, but the dwelling is not identified. Wren's parents Mara and Galen Talbot are deceased in her investigation story; they are not current household residents.

#### Millbrook

The 12 supplemental Millbrook profiles are more specific than the current settlement layout:
- Edda Crowl — Innkeeper (`millbrook-inn resident`).
- Bran Tallow — Village Smith (`millbrook-smithy resident`).
- Brother Cale — Chapel Keeper (`millbrook-chapel resident`).
- Marda Pell — Storehouse Keeper (`millbrook-barn resident`).
- Iven Noll and Rilla Noll — explicitly sourced as residents of `millbrook-home-1` and `millbrook-home-2`.
- Tom Ewer and Mae Ewer — explicitly sourced as residents of `millbrook-home-3` and `millbrook-home-4`.
- Elsin Ward — `millbrook-home-5` resident.
- Pate Durn and Sella Durn — `millbrook-home-6` and `millbrook-home-7` residents.
- Nim Orrel — `millbrook-home-8` resident.

Those source labels establish intended resident/building slots, but not family relationships between the named people. The current Silverhart Saga layout has only two placed actors (Petra Hollis and Quartermaster Rurik Voss) and one building (`millbrook_house`). It does not currently include the inn, smithy, chapel, barn or eight named home slots described by the supplemental source. This is a significant incomplete settlement port, not a reason to squeeze all twelve people into the lone house. Edda's inn and private innkeeper quarters must be restored as part of Millbrook's building reconciliation. Wren's parents Mara and Galen are deceased former residents, supported by her quest's Millbrook records and Talbot clues; no living Talbot household should be created.

#### Emberlode

The supplemental source has ten resident profiles: Mara Quill (assayer), Hobb Fen (toolsmith), Dorrin Slate (supply keeper), Tansy Pike (alewife), Sister Anwen (shrine keeper), Jory Kest (`home-1`), Elka Marrow (`home-2`), Perrin Doss (`home-3`), Nessa Vane (`home-4`) and Cal Wren (`home-5`). The settlement layout currently places only Corran Vale, Bettina Marrow and Rennik Coalmarrow and defines the foreman's hall, bunkhouse and mine entrance. The original resident set and the current placed cast therefore do not match.

The dialogue explicitly says Elka Marrow is Bettina Marrow's sister. That is a confirmed family relationship, but it does **not** by itself prove they share a dwelling; keep the relationship edge and household membership as separate data. The bunkhouse is a valid communal-residence candidate for workers, but capacity and resident allocation are not authored. Tansy is an alewife, not conclusively an innkeeper; verify the alehouse's operation and private quarters before treating her as its proprietor.

#### Reddale

The 13 placed actors are Captain Ilsa Rennick, Watchman Bram Oswick, Reeve Aldous Finch, Nella Brook, Mira Selk, Mirella Thorn, Guildmaster Petra Voss, Quartermaster Osric Vane, Guild Watchman Corley, Baron Corwin Aldervale, Steward Halvard Greer, Torvald Anvik and Mirabel Quill. Six authored buildings include guardhouse, reeve house, inn, guildhouse, manor and smithy.

- Nella Brook is the innkeeper: assign her to private quarters in `reddale_inn`, not a guest bed.
- Reeve Aldous, Baron Corwin and Guildmaster Petra have matching civic/workplace buildings, but their exact sleeping rooms/households are not authored.
- The watch and guild personnel are candidates for guardhouse/guild communal quarters; treat that as proposed until the interiors/capacity support it.
- Steward Halvard is a special case: current household service creates him as a resident of the player's Silverhart Manor when it becomes habitable. That is a conditional player-owned dwelling assignment, not evidence that all Reddale staff have homes.
- Mirabel's placement is a party/companion appearance, not a Reddale resident assignment.

#### Silverhart

The 41 layout actors include the queen, chancellor, court wizard, wall and royal guards, court/household staff, merchants, diplomats, clergy, guild/underworld actors and named quest characters. The 40 building records include royal rooms, barracks, a commons inn, several manors and houses, four embassies, shops, cathedral, thieves' guild and vault.

This is adequate *structural variety* for multiple residence types, but not evidence of which person sleeps where. Use role-based candidates only as proposals:
- Queen and immediate royal household: royal/private palace quarters.
- Wall and royal guards: barracks or assigned watch quarters, not random cottages.
- Ambassadors: their respective embassy quarters; distinguish visiting diplomats from permanent household residents.
- Hollis Vane: private quarters at Silverhart Commons Inn.
- Clergy: cathedral/chapterhouse accommodation only where the clergy role and interior support it.
- Guild/underworld actors: guild quarters or private homes only when authored; a thieves' guild workplace is not automatically every member's home.
- Merchants and craftspeople: do not infer residence above a shop from occupation alone.
- High Cleric Adelram, Baron Corwin and Guildmaster Petra also appear in the separate multi-storey placement file. Those placements reinforce their work/scene locations; they are not residence assignments.
- Crown Archivist Merra Vale and Elspeth Vane are quest-source characters in the Wren Crown/Quiet Hand content; their persistent world status and household links need explicit confirmation.

#### Old Mac's Farmstead

Old Mac and Reyna Fletcher are the two placed actors and an authored farmhouse exists. Old Mac is a strong candidate for the farmhouse, but no household member list is supplied. Reyna is a companion and her placement is not proof that she permanently lives there. Treat the farmstead as Old Mac's home only after confirming the authored routine/scene context; do not assign Reyna to his household.

#### Skarn-tooth Camp and Skarnak's Hold

Skarn-tooth Camp places Chief Skarnub, Nix Sharpear, Gralk Bonecaster and Grondle among a chief's hut and five other huts. Skarnak's Hold places Warlord Grukk Ironhide and Kesh among a warlord's hut and seven other huts. These are strong candidates for faction communal residences, but current placements do not identify hut occupants or household units. Nix and Grukk also have companion/party identities, so their current faction scene must not silently become a permanent residence. Give faction members explicit `camp_resident` / `communal_resident` status when story canon confirms it; companions can later transition to travelling/camping.

#### Northwatch, Ridgehold, Chapterhouse and other sites

Northwatch currently places Commander Ysolde Hart in the keep; a commander's private quarters or garrison accommodation are plausible but not explicitly assigned. Ridgehold has a keep and no placed residents. The Silver Flame Chapterhouse site has no layout actors, while its supplemental source has three named quest/institutional characters (Inquisitor Halden Voss and Witch Hunters Perren and Oswin); they should be classified as chapterhouse members/temporary quest actors only after spawn and persistence behaviour is checked. The abandoned house is unoccupied in the layout.

### Family and relationship evidence ledger

| Relationship | Evidence | Confidence | Residence consequence |
|---|---|---|---|
| Elka Marrow is Bettina Marrow's sister | Emberlode resident dialogue explicitly says “Bettina's my sister.” | Confirmed relationship | Do not assume shared home without further evidence. |
| Hendra Wells is Tam Wells' mother | Supplemental profile titles are “Worried Mother” and “Village Boy”; no explicit relationship field found in the inspected records. | Strongly implied | Household candidate only; dwelling unknown. |
| Mara and Galen Talbot are Wren's parents | Wren's Millbrook investigation dialogue and quest records identify them as her parents and establish their deaths. | Confirmed, deceased | Historical household only; no current NPC household. |
| Old Mac and Reyna Fletcher | Same farmstead placement, but Reyna is a companion and no kinship/home statement found. | Unknown | Do not merge into one household. |
| Iven/Rilla Noll, Tom/Mae Ewer, Pate/Sella Durn | Shared surnames and separate home-slot source labels; no relationship field found in inspected profile records. | Unconfirmed | Do not encode family relationships based on surname alone. |

### Residence assignment readiness

The audit has identified candidate locations and reliable exclusions, but it is **not yet safe to create the authoritative household register**. The Millbrook and Emberlode source-port mismatches, missing room/capacity data, and canonical-ID reconciliation need to be resolved first. This avoids encoding false households and then building wardrobes/routines on top of them.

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

1. Resolve the remaining canonical-ID/alias discrepancies and inspect quest-spawn persistence for the small set of unresolved quest-source actors.
2. Restore the missing Millbrook and Emberlode resident/building content, including Millbrook's inn and Edda Crowl's private quarters.
3. Author the household/residence register and validator.
4. Only then implement NPC-owned wardrobes and daily outfit selection.
