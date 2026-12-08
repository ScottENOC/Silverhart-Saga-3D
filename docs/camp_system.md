# In-world camp system

## Time and interaction rules

- Camp is established in the current world; it does not load a separate camp map.
- Evening activities use the ordinary exploration clock (5 game seconds per real second).
- Social contact, flirting and intimacy are not restricted to a camp phase or a dedicated social activity. The interaction system resolves the event and supplies its actual relationship changes.
- Sleep is an explicit eight-hour skip to morning, not eight hours of accelerated real-time simulation. It advances the authoritative world clock and applies overnight recovery in bulk.
- Night watch is assigned when sleep begins, not during evening chores.
- The simulation now divides the night into three shifts, rotates the watch roster, scales shift boundaries to the actual sleep duration, and persists that roster through saves. Each shift resolves detection using its own strongest watcher's perception and fatigue, with visibility/weather modifiers, so a capable watcher on one shift does not lend their detection bonus to a later shift. The resolved result records whether an attack occurred, whether it was detected, and which watcher detected it. WorldSimulation republishes attacks through `camp_night_encounter_resolved` for encounter presentation and combat integration.
- An attacked night now hands off to a two-wolf ambush through the shared `CombatEncounterService` and `CombatEncounterController`. The world presenter selects valid spawn cells and creates the existing wolf actors; the encounter service owns wolf registration, lifecycle and victory/defeat cleanup. A detected attack presents the watcher alarm without an initiative penalty. An undetected attack applies an explicit 20 TP penalty to each party member before combat starts. The wolves use the canonical `AnimalCatalog` wolf profile and ordinary combat AI/rules.
- An attack now interrupts sleep at the deterministic time within the watch shift: the world clock advances only to that point, and recovery/hunger/thirst are scaled to the elapsed sleep. A detected attack is placed at the midpoint of the detecting shift; an undetected attack reaches camp during the final shift. The night ends at the encounter rather than silently granting a full night's recovery. After combat, the player can pack camp; interrupted sleep is not resumed.
- After the ambush is won, the player can return to sleep for the remaining hours or pack camp immediately. Interrupted sleep state, elapsed/planned hours and consumed meal/water state are saved, so continuing after a save/load does not reroll the ambush or double-charge provisions.
- Remaining: active-combat encounter-session save/load, richer authored threat variety and visual acceptance of the wolf approach. Save/load during the watch schedule remains deterministic and idempotent. See [issue #393](https://github.com/ScottENOC/Silverhart-Saga-3D/issues/393).
- Combat and pending reactions take priority over autonomous companion movement.

## Companion routine presentation

Companions receive a camp station based on their simulation assignment. They path to that station through the existing hex movement system; the player remains directly controlled. When a companion reaches the station, the actor is asked to play the matching Ara animation.

Ara's documented Godot workflow is a rigged, animated GLB with looping clips marked in the export panel so Godot imports names such as `Walk-loop`. The game uses the existing shared Ara animation carrier, so camp routines do not need a separate skeleton or per-character animation set.

Current animation mapping:

| Camp activity | Ara clip preference | Notes |
| --- | --- | --- |
| Gather wood | `pick_up` → `carry_idle` | Generic ground pickup followed by a two-hand carry pose; no dedicated chopping clip is documented |
| Set up tents | `pick_up` → `use_press` | Generic lifting and interaction gestures; tent assembly itself is not animated yet |
| Fetch water | `pick_up` → `carry_idle` | Generic two-hand carry pose; no water container prop is attached yet |
| Start fire | `crouch_idle` | Holds a fire steel and dagger on hand-bone attachments; PoseDirector reaches and grips both props, while a repeated dagger tap plays over the crouch. The simulation commits ignition only after the task completes. |
| Cook | `pick_up` → `carry_idle` → `use_press` | The cook visits a rucksack, carries the imported skillet and ingredient bundle to the hearth, stirs, then leaves the meal to simmer while returning to other evening activity. The world clock resolves cooking after 60 in-world seconds; the cook returns and each allocated recipient receives an individual bowl and an eating animation |
| Repair gear | `use_press` | Generic interaction gesture |
| Study map | `use_press` | Standing interaction gesture avoids sitting without a chair; no map prop is attached yet |
| Train | `squat`, `push_up` | Fitness clips are loops |
| Socialise | `talk_gestures` | Background conversational loop |
| Watch | `look_around` | Background look-around loop |
| Sleep | `lie_down` → `sleep` | Uses the authored transition into the looping sleep pose; bedding alignment remains a separate task |

The runtime uses Ara's canonical clip IDs (rather than display labels), tries preferences in order and falls back gracefully when an imported character asset does not contain a clip. Looping clips remain active; one-shot clips are replayed or chained into a carry/interaction pose while the character remains assigned.

### Dwelling-aware routine staging

The camp activity director now reads the active dwelling layout ID from the camp lodging profile. It uses layout-specific station anchors around the dwelling's world hex when routing companions: hearth for cooking, workshop for repairs, study for map work, common room for socialising, threshold for watch, and yard for outdoor tasks. A one-room cottage routes study to its shared common area; a three-room country house has a separate study and workshop; the restored roadside house and fortified manor use their own distinct anchor patterns.

These are currently hex-map staging positions, not navigable indoor room interiors. If a preferred station hex is absent, blocked or occupied, the director chooses the nearest available walkable hex to that station's intended position, then falls back to the ordinary camp radius. It still reserves one destination per companion and uses normal pathfinding and movement. Wilderness camps retain the terrain-based station selection.

When the ambient topic is home, the conversation service also receives the active dwelling layout and adds a short observation appropriate to that property. This is deliberately limited to the home topic; it does not pretend that the companions have access to rooms or facilities that are not yet represented in the world.

Regression tests cover the different study/cooking station placements and cottage-versus-manor home dialogue. The next presentation step is to build actual property geometry and usable room stations, then let routine schedules react to weather, danger, injuries and party needs.

## Ara export requirements

Ara documents 259 animation clips and exports each selected clip into the rigged GLB. The gameplay animation carrier must therefore be exported with the camp clips included; a rigged-only export is not sufficient. Mark looping clips in their names so Godot imports them with the `-loop` suffix. Keep root motion disabled for these stationary camp actions because world locomotion is already controlled by the hex movement system. Retain the shared 65-bone game rig and matching bind pose used by the existing animation carrier.

Ara GLBs use metres, +Y up, and face +Z. The current gameplay actor wrapper already applies its 180-degree model-forward correction, so new body exports should not add a second manual rotation.

## Deliberate limitations

- Ara's published clip list does not include dedicated chopping, cooking, map-reading, tent-pitching or equipment-repair performances. Current mappings are visual approximations, not claims that those tasks have bespoke animation.
- Ara's two-person Handshake is documented for two characters of similar height at a precise relative position. It should not be treated as a general-purpose hug, romance or contact animation.
- Character-specific height, body proportions and rig differences should be respected by the Ara animation carrier and any future interaction placement. Paired contact scenes need their own contact validation before being considered complete.
- The first fire-starting visual slice starts wilderness fires unlit, assigns a companion to light them, attaches a fire steel and dagger to the actual hand bones, and lights the fire only after the task completes. The simulation consumes one unit of camp wood when ignition succeeds. The camp presenter prefers the Tevy canvas backpack GLB instead of its box-built rucksack, and the imported Innerscene cast-iron skillet GLB instead of the procedural pan. The committed Tevy source still needs the new Meshopt/quantization conversion workflow run before Godot 4.7.2 can import it; until then the backpack fallback remains active. Procedural props remain resilience fallbacks if an asset is missing. Ingredients remain simple placeholders.
- Imported open-source camp props: [Tevy Canvas Backpack with Bedroll](https://tevy.dev/models/canvas-backpack-bedroll) (CC0; 0.44 × 0.56 × 0.30 m, 7,160-triangle LOD0) is now in `art/environment/camp/canvas_backpack_bedroll.glb`; [Innerscene Cast-iron skillet](https://www.innerscene.com/tools/library/3d-parts/cast-iron-skillet-dd43d836) (CC0/public domain; approximately 0.386 × 0.273 × 0.058 m) is now in `art/environment/camp/cookware/cast-iron-skillet.glb`. The source files passed binary GLB validation. The Tevy source's Meshopt/quantization extensions are decoded and dequantized by the new import workflow because the project's Godot 4.7.2 importer does not support those source extensions; that conversion still needs to be run and checked on the latest branch head. The optional [Polytus Cookware](https://polytus.itch.io/cookware) CC0 set can still be added through the importer if a wider set of cooking props is wanted. [Tevy](https://tevy.dev/models) remains a candidate source for matching food/ingredient props where its PBR models fit. Do not use the bright Kenney food set or Quaternius Fantasy Props as the main close-up camp art: both are more overtly toy-like/low-poly than the detailed character presentation. The available Tevy Ferro Rod Fire Steel is a modern orange-handled ferro rod, so do not use it unchanged; make a simple period-appropriate metal striker and pair it with the existing dagger prop. Keep the CC0 licence/source record with every imported asset.
- The first full cooking chore now retrieves the imported skillet and a small ingredient bundle from a visible rucksack, attaches them to the cook's hand bones, routes the companion to the hearth, places the pan, and uses Ara's interaction clip for stirring. CampSimulation owns a 60 in-world-second simmer timer; sleep is held while an assigned meal is still cooking. Once ready, each allocated recipient gets an individual bowl and an eating animation, while the cook performs the serving interaction. This is a first choreography pass: the ingredient meshes are still simple stand-ins, and the bowl placement / hand grip / eating pose still need visual acceptance in Godot.

## Companion-to-companion camp dialogue

Camp now schedules autonomous companion exchanges rather than waiting for the player to speak to someone. Every 22 real seconds during the evening, the director selects a pair from the recruited companions (excluding the player), cycles through all possible pairs, and starts a short two-turn conversation. The speakers receive the Ara talk-gesture animation and each line appears as a speech bubble above its speaker.

The authored banter service currently covers Wren, Aldric, Nix, Grukk, Reyna, Mirabel, Fenn, Brother Alden, Snik and Dagna. Four recurring subjects (the road, camp work, home and danger) give each character a distinct voice. Dagna's initial ambient lines reflect her upbringing in a religious community and her growing questions about how its teachings are interpreted, while deliberately leaving her deity, doctrine and eventual direction undefined. A listener's response is guarded when familiarity is low and becomes warmer when that listener's trust and friendship with the speaker are established.

Each completed exchange records directional familiarity/trust/friendship changes and improves both companions' camp social satisfaction. Event keys make those effects idempotent. Conversations are not gated on a character having the socialise assignment: companions can talk while taking a break from another camp duty. The player remains directly controlled and is not inserted as a participant in these autonomous exchanges.

This is an initial ambient-dialogue layer, not yet a full branching conversation UI between NPCs. It does not infer romance or consent from friendship, and it does not yet create a relationship agreement. The authored exchange content is data-driven so further pair-specific history, quest references and conflict reactions can be added without changing the camp movement system.


## Campaign-aware party conversations

Ambient camp dialogue now checks the authoritative companion quest-chain state before choosing a generic topic. When either participant has completed a personal chapter or a companion-specific prerequisite quest, the pair can discuss the most recently completed authored quest that belongs to one of them. The conversation uses the recorded resolution (including the effective resolution when the companion chose for themselves) and the authored reason from that chapter's data. An unresolved or merely offered chapter is never described as completed.

The responding companion has an authored outlook across a small set of decision themes represented by the existing quest content: shared responsibility, self-reliance, restraint, bold inquiry, institutional trust, independence, tradition, stewardship, personal dignity and pragmatism. A compatible outlook produces support; a conflicting outlook produces an explicit but civil disagreement; an unaligned outlook asks the companion to reflect. Existing directional companion bonds temper how openly the response is delivered.

These memory conversations are recorded against the pair and chapter outcome, so the same completed decision is not repeated every time that pair talks at camp. Agreement and disagreement also have different relationship effects: support can deepen friendship, while disagreement can build familiarity and trust without automatically awarding friendship. The ordinary ambient topics continue after a campaign memory has been discussed.

This pass uses the existing CompanionQuestChainState and CampaignJournal as the source of truth. It does not invent quest outcomes, infer a companion's decision from the player's choice, or make every companion agree with the player. Current authored decision stances cover the Fenn prerequisite quest and completed companion chapters for Aldric, Mirabel, Fenn, Reyna and Brother Alden; other companions continue to use their ordinary camp banter until their own authored quest outcomes are available.


## Player-owned dwellings and sheltered camps

The legacy housing routes remain distinct campaign actions rather than a generic property shop:

| Action | Gate | Payment | Layout and camp capacity |
| --- | --- | --- | --- |
| Build crossroads cottage | Surveyed starting plot; no reputation or quest gate in the source | No charge in the original MVP | One-room cottage; one indoor sleeping place |
| Expand to country house | Own the crossroads cottage | 6 wood + 6 stone, or 90 gold | Larger three-room layout; three indoor sleeping places |
| Restore abandoned roadside house | Complete the abandoned-house clearing quest | 8 wood + 8 stone; no gold substitute | Restored roadside layout; two indoor sleeping places |
| Claim Silverhart manor | Silverhart Kingdom standing of at least 60 | Royal grant; no purchase price | Ruined manor until fortified |
| Fortify Silverhart manor | Own the royal grant | 10 wood + 10 stone; no gold substitute | Livable multi-room manor; eight indoor sleeping places |

The manor's reputation threshold is a distinct high-standing reward, not a single-quest reward. The abandoned house requires its clearing quest before materials can be spent. The cottage expansion accepts either gathered materials or the original gold alternative. The adjoining-field purchase remains a separate homestead feature.

Campaign dwelling state owns the action gates, payments, ownership and improvement state. It validates requirements before consuming inventory or gold and is included in world and location save snapshots. Each action also identifies its intended layout and sheltered-camp profile.

When a camp is explicitly established at an owned, livable dwelling, indoor beds are assigned before tents or open-air sleeping. Indoor sleepers receive that property's warmth, security and comfort bonuses; companions beyond its indoor capacity still use ordinary tent and sleeping-bag rules. The camp site must supply its dwelling ID, so owning a house does not shelter a party camping elsewhere.

This pass defines layout IDs and connects dwelling shelter to camp simulation. It does not yet build all four property interiors as explorable 3D locations, add a builder interaction UI, or port the abandoned-house clearing encounter. The required quest-state ID for that encounter is abandoned_house_cleared; until the quest port completes it, the restoration action correctly remains unavailable.


### Changing evening routines

Camp time now moves through three routine stages using the ordinary exploration clock: initial setup, the main evening, and late-evening wind-down. The first transition resolves gathered firewood, water and meal preparation once, before companions move on to personal activities. Player-directed assignments remain protected until their normal override expires.

Routine selection considers persistent fatigue, injury inferred from current health/hobbling, class role, explicitly authored personality tags, available supplies, nearby water/wood, weather severity and whether the camp has a livable dwelling. Fatigued or injured companions avoid strenuous work; scholarly and methodical companions favour map study; practical/craft-oriented companions can take repair work when kits exist. The late routine becomes quieter rather than repeatedly cycling through chores.

The dwelling distinction is functional rather than merely cosmetic: a livable house allows indoor-oriented late activities and shelter from severe weather, while a wilderness camp remains exposed and continues to prioritise essential water/fire needs. No personality is invented where the character has no matching authored tag; those companions use neutral defaults. Routine stage, profiles and preparation completion are saved with camp state.


The routine-stage thresholds are measured in world seconds: 120 seconds (24 seconds of ordinary real-time exploration) begins the main evening, and 360 seconds (72 seconds of ordinary real-time exploration) begins the wind-down. Indoor sleeping capacity is considered before tent setup, so a manor with enough beds is not treated like a wilderness camp with redundant tents.


Physical evening duties now add fatigue over elapsed world time: training, gathering wood, pitching tents and fetching water are more tiring than cooking, repair, map study or conversation. This feeds back into the next routine decision, while the existing overnight recovery remains authoritative. A player override also updates the hidden autonomous fallback at each stage, so it resumes the current routine when the override expires rather than reverting to an obsolete setup chore.


### Morning wake-up and breaking camp

Resolving the night now enters a saved, time-based morning phase instead of ending the camp immediately. The sequence uses the ordinary exploration clock: companions wake, dress for travel, share breakfast, then pack the camp. Dwelling camps use the bedroom and table stations; wilderness camps use outdoor staging positions.

Breakfast consumes one ration per party member when available. Servings are allocated deterministically in party order; anyone without a serving starts the day hungrier. The morning summary records servings and shortfall, and the routine state survives save/load.

At an exposed wilderness camp, one companion is assigned to deal with the fire while the others pack. Completion records the fire as extinguished, covered with soil and no longer lit, then marks the camp packed. Sheltered dwellings do not perform the wilderness fire-burying step.

The current Ara animation package does not document a dedicated dressing, eating or fire-burying clip. Morning actions therefore use the nearest available interaction, pickup, carrying or idle clips; these are honest animation fallbacks, not bespoke performances. Equipment remains equipped overnight in the current character presentation, so the dressing phase is a staged routine rather than an armour unequip/re-equip visual transition.

### World weather and camp response

The campaign already had an authoritative calendar and seasonal presentation (the 12-month WorldClock and SeasonalTreeVisual), but no live precipitation, wind or temperature simulation. WorldWeatherState now extends that existing calendar rather than introducing a second clock: a campaign seed deterministically selects weather in three-hour world-time periods, with season-weighted clear, overcast, rain, heavy-rain, storm, fog and snow conditions. Temperature follows the existing seasonal month mapping and time of day. Local terrain modifies exposure: forest cover reduces wind, while mountain and rocky ground increase it.

WorldSimulation owns and saves the weather seed, updates weather from WorldClock ticks, and supplies the current local conditions when camp is established. An active camp receives later weather changes as the clock crosses a weather period. Exposed wilderness routines move away from outdoor study/training during severe storms, snow, high wind or dangerous cold; a livable dwelling can retain appropriate indoor routines. The camp HUD reports the current weather, temperature and wind. Weather is deterministic for a campaign seed and world time, so loading a save does not reroll the sky.

This is a simulation foundation, not yet a full atmospheric renderer: rain/snow particles, wet-ground accumulation, wind-swaying foliage, thunder/lightning and weather audio remain presentation work.


### Visible dwelling stations

A livable owned dwelling now presents visible station props at the same layout anchors used by companion routing. The hearth has a stone surround and optional firelight; the table, workshop bench/tool rack, study desk/books, common-room bench, threshold/lantern, yard log stack/barrel and bedroom bed are built only when those stations exist in the selected layout. The nameplate identifies the actual property. Wilderness camps retain the exposed fire ring, tents and bedrolls and do not receive permanent furniture. These are still outdoor staging props on the current continuous map, not a complete enclosed or walkable interior; the room geometry and interior navigation remain a separate step.


### Recurring overnight guests

A registered non-party guest can arrive after camp is established, receive a separate sleeping arrangement, and have their rest simulated without consuming party rations or water or contributing to party ambush exposure. Guest rest is recorded in the night summary. Guests marked `leaves_at_dawn` are removed as the morning routine begins, including when the player ends an interrupted night early.

Rowan Fletcher's world actor uses this lifecycle. Interacting with him while he is within normal range of an active evening camp presents a visit-specific conversation based on his saved familiarity, trust, friendship and attraction. Accepting his invitation registers him as a guest and lets the existing camp activity director move his actor to a camp station. He returns to his authored roaming hex after dawn; his visit history and return point survive saves. He never joins the party or becomes a permanent household resident.
