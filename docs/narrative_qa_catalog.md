# Narrative QA: current trigger inventory

This is a practical inventory of the authored narrative systems found during the Dev Mode work. It deliberately distinguishes dialogue/vignettes from cinematic cutscenes: the current camp systems present authored text and speech exchanges, not a general camera/animation cutscene director.

## Camp-related narrative content

| Content | Trigger | Prerequisites and selection | Repeat behaviour |
| --- | --- | --- | --- |
| Camp-start relationship vignette | `CampLifecycleController._on_camp_started()` calls `CompanionRelationshipMomentService.camp_start_vignette()` | A party companion with a supported relationship profile must score at least 25. The strongest eligible companion is selected; relationship band, trust and friendship determine the score. Camp context can select watch/cold/romantic/friend variants. | CampaignJournal stores the camp start timestamp and selected companion. The same camp start is not presented twice. |
| One-to-one relationship moment | The companion's relationship-moment interaction is offered through `choice_for_companion()`; selection resolves through `resolve_moment()` | Companion must be in the party, have a supported profile and be outside their relationship-band cooldown. The relationship band selects the authored pool. Active camp context can select camp-specific pools; watch and cold pools take priority. | Use count and last-presented world time live in `CompanionRelationshipState`; cooldown is 12 game hours normally and 8 game hours for close/romantic/strained bands. |
| Companion-to-companion camp banter | `CampPartyActivityDirector._process_social_exchanges()` during the evening | Requires at least two living, acting, supported companions in the party. Pairs rotate. The system attempts a campaign-memory exchange before ordinary ambient banter. | Campaign-memory exchanges are keyed by chapter, resolution and completion time and are not repeated for the same pair/outcome. Ordinary banter has its own event keys. |
| Campaign-memory camp conversation | Built by `CampCompanionDialogueService.build_campaign_memory_exchange()` as part of the companion-pair exchange | One of the two companions must own a completed personal chapter or companion prerequisite quest. The CampaignJournal must say `completed`; the most recently completed eligible chapter is selected and its recorded effective resolution drives the lines. | A previously recorded pair/outcome is skipped; ordinary banter can run instead. |

### Timing details

- With two or more companions, the evening social exchange scheduler attempts a companion-pair exchange every 22 real seconds. It cycles through available pairs.
- With only one companion, the player-and-companion exchange starts after 6 real seconds and then repeats on an 18-second interval. That path is ordinary player banter, not the companion-pair campaign-memory path.
- Morning routine exchanges use a separate morning path.

## Water and camp placement

`CampSiteEvaluator.evaluate()` marks `environment.water_nearby` when a water-terrain hex is found within four hexes of the proposed camp site. This currently informs camp logistics (for example, fetching water). The camp-start relationship vignette and campaign-memory conversation do **not** currently check that flag.

Therefore, a quest-completed + camp-near-water cinematic trigger is not present in the camp narrative paths inspected for this inventory. It should be added as an explicit authored narrative event with its own prerequisites and repeat policy, rather than relying on the camp's water-supply flag by accident.

## How to test a completed-quest camp conversation today

1. Complete a registered companion chapter or companion-specific prerequisite quest in the CampaignJournal, including a valid recorded resolution.
2. Recruit the companion who owns that chapter and at least one other supported companion.
3. Establish an evening camp and let the pair scheduler run. It rotates pairs, so a particular pair may need more than one interval to be selected.
4. Confirm the exchange uses the completed chapter title, resolution label and authored reason. Confirm the responding companion can support, disagree or remain neutral according to their authored stance and directional bond.
5. Repeat the camp or wait for the same pair: the same chapter/resolution/completion event should not be replayed for that pair.

For a deterministic automated test, call `build_campaign_memory_exchange()` with a fixture CampaignJournal and quest-chain state, then test: incomplete quest, completed quest with missing/invalid resolution, completed quest with a valid resolution, wrong pair, and duplicate event key. The runtime scheduler should also be tested separately to verify that it eventually selects the pair and presents the exchange.

## QA tooling still needed

The first Dev Mode pass adds relationship editing, class level grants and existing debug teleport gating. It does not yet provide a narrative catalogue or one-click scenario runner. The next useful layer is a searchable catalogue where each authored event exposes:

- stable event ID and human-readable title;
- trigger source and exact prerequisite predicates;
- location/terrain, time, weather and party requirements;
- quest IDs and accepted statuses/resolutions;
- companion/relationship conditions;
- one-shot, cooldown or repeat policy;
- a preview of the authored lines or scene;
- buttons to satisfy prerequisites, teleport/place the party, trigger the normal runtime path, and reset only that event's test state.

Tests should exercise the real trigger path after applying fixtures, not call the presentation method directly. Each event should have positive and negative cases so missing triggers and over-eager triggers are both caught.
