# Bow exchange animation

One arrow shot between two fighters, played through the same pipeline as the sword exchange
(`COMBAT_EXCHANGE.md`). Animation only presents a combat result; it never changes a roll, damage
or position.

## Outcomes

| Result | What plays |
|---|---|
| hit | Arrow lands on the defender's chest, shoulder or thigh (chosen per shot). Defender flinches with the sword exchange's hit reaction, or falls on a killing blow. Keeps their facing. |
| miss | Arrow passes 0.5 body-heights to one side, flies on and sticks in the ground. Defender gives a small flinch and keeps their facing. |
| block | Defender (only if they carry a shield) turns to face the archer and raises the shield. Arrow sticks in the shield board and follows the shield as it recoils. Defender ends facing the archer. |

The presenter picks the bow exchange when the attacker's weapon is `bow`, `nightowl_bow` or
`hunting_bow`. Hit comes from combat; miss versus block is chosen here (block only with a shield),
the same way miss, dodge and block are for the sword. A parried ranged result (sword of arrow
deflection) plays as a miss for now.

## Pieces (`scripts/combat_anim/`)

| File | Job |
|---|---|
| `bow_exchange.gd` | Extends `DuelExchange` with the same `plan` / `sample` / `events` / `contacts` interface. Plans the shot: turns the archer side-on, solves bow arm, string hand and arrow line for the target, keys the defender's reaction. Also owns the arrow flight maths (`flight`, `arrow_at`). |
| `bow_rig.gd` | The bow's own visuals. Draws the string from tip to string hand, flexes the limbs with a `draw` blend shape, nocks the arrow on the string, flies it, sticks it. Reads bone poses, writes only the bow, string and arrow. |
| `duel_player.gd` | Chooses `BowExchange` when `options.attacker_weapon == "bow"`, gives the archer a `BowRig`, feeds it the clock. `nock` / `release` events belong to the rig; only `contact` is emitted as the `contact` signal. |
| `duel_body.gd` | Two additive changes: a frame may carry `pole_r` / `pole_l` (elbow directions, used to raise the drawing elbow) and `left_fist_world()` gives the string hand position. Sword exchanges are unchanged. |

## How a shot is built

The archer holds the bow in the right hand (the `WeaponR` socket) and draws with the left, so they
stand with their right side to the target and the head turned down the arrow. Timeline (seconds):
turn side-on 0 to 0.42, string hand takes the string 0.52, full draw 1.06, release 1.26, arrow
flight 0.17 to 0.6 depending on distance (deliberately slower than real so it can be followed),
back to the ready stance after contact.

1. The defender's pose at the moment of impact fixes the target point.
2. The arrow's tail leaves the face on a shallow arc and its tip lands on the target (`flight`).
3. The string hand goes to an anchor beside the cheek; the bow hand goes where the arm, nearly
   straight, puts the arrow rest on the same line. The stave stands square to the arrow.
4. At runtime the arrow sits between the string hand and the bow's `ArrowRest` marker, so it follows
   what the solver actually reached; at release it eases onto the planned path.

Everything the exchange asks of the body is within the sword exchange's limits (feet planted, wrist
bend, hex bounds). The archer never leaves their hex.

## Assets

`tools/ara/build_bow_props.py` (pure Python and numpy, no Blender) writes
`art/characters/ara_runtime/props/silverhart_bow.glb` and `silverhart_arrow.glb` and updates
`weapon_manifest.json`.

- Bow: origin at the grip centre on the stave, +Y along the stave, +Z toward the target, string on
  the -Z side. Mesh `Stave` has a morph target `draw`; empties `TipTop`, `TipBottom` (braced nock
  points), `TipTopDrawn`, `TipBottomDrawn` (at full draw) and `ArrowRest`; `Bowstring` is the braced
  string, hidden by the rig while it draws its own.
- Arrow: origin at the nock, +Y toward the point, 0.75 m.

The old `bow.glb` (Ara generator placeholder) is left in place but no longer used: its stave floated
about 14 cm in front of the grip and its string ran through the hand. `ara_character_actor.gd` now
maps `bow`, `nightowl_bow` and `hunting_bow` to `silverhart_bow`. It has its own file name so that
re-running the Ara props workflow cannot overwrite it.

## Tests and tools

- `tests/test_posing_bow_exchange.gd`: 265 shots across four body sizes, every starting facing,
  every outcome and aim point, a height step, and shots at three and five hexes. Checks arm reach,
  string hand on the anchor, arrow line against planned flight (under 0.01 rad), target accuracy
  (shield face within 4.5 cm, body hits within 0.25 body-heights of the torso line, misses clear of
  torso and skull, misses land before the exchange ends), planted feet, hex bounds, continuity and
  ending position and facing.
- `tests/test_posing_combat_animation_player.gd`: now also plays bow hit, miss and block through the
  presenter, with a fake character carrying a bow.
- `tools/anim_lab/render_bow.gd`: still frames with the real props (needs a display, see header).

## Not done yet

- The string hand is the guard clip's open hand; fingers do not hook the string. `FingerGripLayer`
  could close them.
- A hit arrow vanishes on impact rather than staying in the body. If the archer has no bow prop
  equipped, the rig puts a stand-in bow in their hand for the shot.
- Stowing the bow (back or hip) with a draw animation, quivers, crossbows and thrown weapons.
- Protector Parry and Shield Other (third fighter) are still skipped by the presenter.
