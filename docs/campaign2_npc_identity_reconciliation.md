# Campaign 2 NPC identity reconciliation

**Scope:** read-only reconciliation of authored placement and character identity sources. This audit does not assign homes or infer family relationships.

## Source counts

The current placement sources contain:

- 94 placement rows across settlement layouts, multi-story floor placements and campaign-owned placements.
- 83 distinct raw placement IDs.
- 11 repeated placement IDs shared by settlement and multi-story sources. Each pair has the same stable ID and display name and represents one actor in two presentation contexts, not an additional person.
- Three further short settlement IDs that resolve to already-profiled campaign NPCs under full character IDs. After canonicalising these aliases, the 83 raw IDs represent **80 canonical actor identities**.

The 80 identities resolve across three runtime identity sources:

- 54 layout-owned character identities, authored directly in settlement or multi-story layout data.
- 18 character-profile identities, including the three canonical identities also referenced by short settlement IDs.
- 8 monster-backed NPC identities, kept separate from Ara/human character profiles.

The 57 raw IDs without a matching supplemental profile or monster profile are not missing runtime definitions: the settlement layout loader registers their inline authored definitions. The 3 short settlement aliases are the exception and now resolve to the corresponding supplemental profile IDs.

## Exact repeated placement IDs

These eleven actors occur in both settlement and multi-story placement sources:

- Queen Seraphine Corrin
- Chancellor Merric Vane
- Court Wizard Thessaly
- Royal Guards Denna, Corwin, Ashe, Petra, Osric and Isolde
- Tessa Nightshade
- Corvin Ashe

The stable IDs match across the two contexts. They must remain one simulation identity each; their placement records do not establish a residence.

## Canonical identity aliases

Three settlement records use short IDs while their campaign-owned placement records and supplemental character profiles use full IDs. The names, race/gender fields where present, and authored dialogue routes support the following canonical mappings:

| Settlement placement ID | Canonical character ID | Authored dialogue ID |
| --- | --- | --- |
| `petra_voss` | `guildmaster_petra_voss_human_female` | `reddale_guildmaster` |
| `baron_corwin_aldervale` | `baron_corwin_aldervale_human_male` | `reddale_baron` |
| `high_cleric_adelram` | `high_cleric_adelram_human_male` | `high_cleric_adelram` |

The full profile IDs remain canonical. The shorter IDs are compatibility aliases for the existing settlement placement records, not new characters. The character definition registry resolves both forms to one profile. The settlement builder now canonicalises IDs before simulation-state lookup and again at actor creation, matching the existing multi-storey runtime behaviour.

The character registry tests assert that each alias and canonical ID return the same profile, retain the authored name and dialogue ID, and produce only one canonical registry entry.

## Similar names that must not be merged

- `corvin_ashe` is an elf rare-goods dealer using `silverhart_magic_dealer`.
- `corvin_ashe_guildmaster` is a human thieves-guild master using `thieves_guildmaster`.

Although both display as Corvin Ashe, their authored race, role and dialogue route differ. They remain distinct actors. This is why name-only matching is insufficient for identity reconciliation.

## Identity quality follow-up

Kragmoor currently has two separate profile IDs, `hall_guard_01` and `hall_guard_02`, both displayed as **Hall Guard**. They are separate actors, but their individual names are not authored. Do not invent names during this reconciliation. They need an authoring decision before they can satisfy the project's named-NPC identity standard.

## Housing implications

Placement is not residence. A character appearing in a palace, guildhouse, cathedral, barracks, mine, guard post or workplace does not thereby acquire a home assignment. This reconciliation supplies stable identity resolution only; it adds no household, home, bed or family links. Housing remains evidence-led, and characters without a plausible authored home stay unassigned or `todo_build_home` where their resident status is explicitly established.
