# ADR: Settlement population, generated residents, and finite institutions

- **Status:** Accepted direction; implementation staged
- **Date:** 2026-12-03

## Context

The campaign has a relatively small authored cast, while settlements imply populations far larger than the number of individually authored NPCs. The player must still be able to treat encountered people as persistent individuals. In particular, occupations such as "Hall Guard" are roles, not personal names, and a guard should remain the same person when encountered at work, at home, or elsewhere.

The world also needs finite institutions. Killing guards must not cause the same guards to respawn when a location reloads, but a city should not be limited to the few guards explicitly authored in campaign content.

Existing systems already provide important building blocks:

- `Campaign2CharacterDefinitionRegistry` owns authored character definitions and merges supplemental profiles.
- `ProceduralNpcProfileFactory` creates deterministic appearance profiles from character IDs and can reuse authored appearance data.
- `CampaignCharacterFactory` creates gameplay `CharacterState` instances.
- `WorldSimulation` owns active character states and serializes its runtime state.
- `CampaignJournal` stores campaign-level faction, regional and relationship-adjacent state.
- Settlement layouts provide authored placements; they should not become a second source of character identity.

## Decision

Use a layered population model rather than simulating every resident as a full character.

### 1. Authored people

Authored characters remain the canonical source for story-critical and deliberately designed NPCs. Their stable IDs, personal names, race, gender, appearance, relationships and authored content must be preserved.

A character's personal name and occupational role are separate fields. Examples:

- `name: "Dorrik Flintward"`, `title: "Hall Guard"`
- `name: "Sella Stonebrook"`, `title: "Hall Guard"`

Generic role labels must not be used as personal names for persistent named characters. A role is not an identity and must not participate as a substitute identity key.

### 2. Persistent generated residents

Generated residents use the same identity, appearance, gameplay-character and presentation pipelines as authored residents. They are not a second NPC architecture.

Generation must be deterministic from a stable identity seed. Once a generated person becomes individually relevant to the player (for example, is encountered, followed, spoken to, harmed, hired, or linked into a relationship), their identity and relevant state must persist in the campaign save.

A generated identity must have at least:

- a stable, globally unique character ID;
- a personal name (never only an occupation);
- race and gender;
- an appearance seed/profile;
- a settlement or household association where applicable;
- a role/occupation stored separately from the personal name.

Name generation must respect the settlement's population and race composition, avoid collisions with authored and previously persisted names, and avoid making race/gender combinations into identity keys. Race and gender can validate a candidate match but cannot establish identity by themselves.

### 3. Abstract population

The game does not instantiate or individually simulate every person in a settlement. Settlement population is represented statistically through population totals and, where useful, household, occupation and institutional aggregates.

Background crowds can be presentation-only or sampled from this aggregate. They must not silently become persistent individuals unless gameplay makes them relevant.

### 4. Active characters

Only characters needed for current gameplay/presentation are instantiated as full `CharacterState` objects. Streaming an area in or out must not create a new identity or reset a character's persistent state.

### 5. Finite institutions and guard establishments

Institutions such as a city watch have a finite authorised establishment and a finite roster of people.

- Authored officers and other important guards retain their authored identities.
- Additional guards may be recruited from the settlement's generated population.
- A guard who dies remains dead; the same ID is never recycled or respawned.
- Vacancies may be filled only through an explicit recruitment/transfer process that takes in-game time and produces a new person with a new ID.
- Recruitment is not instantaneous and must not be triggered merely by unloading/reloading a location.
- The player may reduce an institution to zero active members. The consequences are represented in settlement security, faction behaviour and world responses; the game must not secretly refill the institution to preserve encounter difficulty.
- Recruitment may be constrained by available population, resources, political control, morale and security. It is not an infinite source of combatants.

A future guard roster should distinguish authorised establishment, active members, vacancies, recruits in training, casualties and retired/transferred members. It should link roster entries to actual character IDs rather than treating guards as anonymous spawn slots.

## Persistence and ownership

- `WorldSimulation` remains the owner of instantiated character states and their save representation.
- Settlement population/institution state must be saved as campaign simulation state, not reconstructed from the current scene or randomised on every load.
- The authored settlement and character registries remain definition sources, not mutable save-state stores.
- Use the existing campaign clock for recruitment and other elapsed-time effects.
- Reuse `CampaignCharacterFactory`, `ProceduralNpcProfileFactory`, character registration and existing relationship storage. Do not create a competing NPC factory or a second relationship system.

## Staged implementation

1. Complete and validate the existing authored-NPC registry integration, including personal names for the two dwarf Hall Guards.
2. Audit identity, save/restore and streaming boundaries. Ensure generated people use the same stable-ID path as authored people.
3. Introduce settlement population aggregates and finite institutional establishments as serializable simulation state.
4. Add deterministic name/identity generation that checks authored and persisted names.
5. Add time-based recruitment and explicit casualty/transfer handling for institutions.
6. Connect generated residents to the existing character factory and spawner only when they need to become active characters.
7. Add regression tests for stable identity across reloads, no duplicate names/IDs, guard deaths persisting, delayed recruitment, and an institution remaining depleted when recruitment is unavailable.

## Non-goals

- Simulating 100,000 independent character nodes.
- Respawning killed guards or reusing dead character IDs.
- Generating a new person every time a settlement scene streams in.
- Using generic occupational titles as personal names.
- Building a second NPC, appearance, relationship, or save architecture.
- Forcing a settlement's security level or guard count back to a preferred gameplay value after player actions.

## Consequences

This model allows settlements to have believable population scale without imposing full per-person simulation costs. It also makes violence and other player actions persistent: killing a particular guard removes that person, while any later replacement is a genuinely new resident whose arrival can be observed and whose identity can persist.
