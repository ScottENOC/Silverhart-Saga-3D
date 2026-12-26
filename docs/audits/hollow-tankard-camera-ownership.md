# Hollow Tankard camera and zoom ownership audit

**Status:** Partial cleanup in PR #1052. This document records the remaining camera responsibilities that have deliberately not been moved as part of the stale HUD-signal fix.

## Completed in PR #1052

- Removed the obsolete `CampaignHUD.zoom_step_requested` connection.
- Removed the obsolete `CampaignHUD.zoom_value_changed` connection.
- Removed the now-unreachable `_on_zoom_step_requested()` and `_on_zoom_slider_changed()` callbacks.
- The location no longer connects HUD zoom controls to the camera. Zoom input remains in the shared `OrbitCameraRig` implementation.

## Remaining camera-related code in `scripts/world/hollow_tankard.gd`

| Responsibility | Current location | Recommended owner / follow-up |
| --- | --- | --- |
| Holds an `OrbitCameraRig` reference | `camera_rig` member near line 129 | WorldRoot should own the camera rig and inject it as a presentation dependency. |
| Constructs the rig and Camera3D; sets `max_zoom` and initial `zoom_distance` | `_create_camera()` near line 1420 | Move rig and camera construction/configuration to WorldRoot or a dedicated world camera service. |
| Passes the rig into `CampaignHUD.configure()` | `_create_hud()` | WorldRoot should configure the HUD with its camera service; the location should not broker camera UI configuration. |
| Writes `zoom_distance` and camera rotation into the location snapshot | `_build_save_snapshot()` | Move camera-state serialization to the world/save orchestration boundary, preserving the existing save contract during migration. |
| Restores `zoom_distance` and rotation | `_apply_save_data()` | Move camera-state restoration alongside camera ownership in WorldRoot. |
| Changes `follow_target` on turn changes, party switches and interior transitions | `_on_combat_turn_started()`, `_switch_party_member()`, and location transition handling | This is camera-follow orchestration, not zoom UI. Prefer world-owned target-follow requests/signals in a separate follow-up so the building does not own camera lifecycle. |

## Boundary

The immediate regression was the stale HUD signal access during location startup. PR #1052 fixes that without reintroducing zoom UI into CampaignHUD.

The remaining entries above are real camera ownership coupling, not additional zoom controls. They are listed for an explicit follow-up rather than being silently treated as complete. The eventual target is:

1. WorldRoot (or a dedicated world camera service) creates and owns `OrbitCameraRig` and `Camera3D`.
2. CampaignHUD receives the world-owned camera service only where required by non-zoom UI behavior; it does not expose zoom slider/step signals.
3. WorldRoot/save orchestration owns camera-state persistence.
4. Location content emits semantic follow-target requests rather than creating or configuring a camera.

No camera/save schema migration is included in this PR.
