# System Architecture: How Every Script Works Together
## Sensory Budgets: Priority-Aware Multimodal Cue Handoff in Dense Indoor VR

> **Submission target:** IEEE VR 2027 (TVCG track / full paper).
>
> **Note:** This document describes the architecture aligned with the canonical plan (`Full Implementation Plan_complete.md`) and the empirical priority model (`empirical_priority_model_*.md`, `dce_analysis_script.md`).
>
> **Stage 5 (empirical refactor) is done:** `cue_scheduler.gd` discretizes continuous state into Phase-0 categorical bands and sums the dummy-coded β coefficients exposed by `priority_weights.gd`. The β values shipped today are placeholder constants (illustrative, drawn from `dce_analysis_script.md` examples). They will be replaced by the auto-generated output of the Phase-1 R pipeline.
>
> **Stage 8 (eye tracking) and Stage 9 (second environment) are scaffolded:**
> - `player_context.gd` now reads an OpenXR eye-gaze tracker (`XR_EXT_eye_gaze_interaction`) when available on the HTC VIVE Focus Vision and exposes `get_gaze_position()` / `get_gaze_forward()`. `is_in_fov()` uses gaze direction with a head-direction fallback. Eye-tracker status is logged so analysis can per-frame distinguish gaze-driven from head-driven attention signal.
> - `environments/` contains `environment_base.gd` (`EnvironmentBuilder` interface), `workshop_environment.gd` (refactor of original `_build_room`), and `kitchen_environment.gd` (galley kitchen — second environment for generalizability). `game_manager.gd` swaps environments at the midpoint of each session.

---

## The Big Picture

```mermaid
graph TD
    GM["game_manager.gd<br/>(Experiment Sequencer)"] -->|"spawns objects"| BO["baseline_object.gd<br/>(Each Object's Brain)"]
    GM -->|"sets condition"| CS["cue_scheduler.gd<br/>(The Central Scheduler)"]
    PW["priority_weights.gd<br/>(Phase-1 β constants)"] -->|"locked weights"| CS
    CS -->|"discretizes state<br/>computes priority_score<br/>assigns states"| BO
    BO -->|"reads player state"| PC["player_context.gd<br/>(Player Sensor API)"]
    CS -->|"reads player state"| PC
    BO -->|"logs events"| DL["data_logger.gd<br/>(Data Pipeline)"]
    CS -->|"logs budget events"| DL
    GM -->|"logs trial summaries"| DL
    BO -->|"signals grab/hazard"| GM
```

**Data flows in one direction:** GameManager orchestrates → CueScheduler decides → BaselineObject renders → DataLogger records.

---

## Script 1: `game_manager.gd` — The Experiment Sequencer

**Role:** Controls the entire study lifecycle. It builds the room, spawns objects, manages trials, handles condition switching, and runs the NASA-TLX pause workflow.

### Section: Participant Setup (Lines 53-68)
```gdscript
@export_range(1, 24) var participant_number: int = 1
```
The operator sets this in the Inspector. On `_ready()`, it:
- Looks up the Latin Square row: `var latin_row = (participant_number - 1) / 6`
- Sets `condition_order` from the `LATIN_SQUARE` table
- Pushes the participant ID (`"P01"`) to `DataLogger.participant_id`

### Section: Room Construction — `_build_room()` (Lines ~430-570)
Dynamically creates the entire 6m×6m cluttered workshop using code (no pre-built scene):
- Floor, ceiling, 4 walls → all with `StaticBody3D` collisions
- 1 central workbench (primary occlusion barrier)
- 1 tall tool cart (secondary occlusion, blocks sightlines)
- 1 storage divider (west-side sightline break)
- 1 corner table in SW
- North wall shelves at 2 tiers, east wall shelf
- 4 ceiling lights with emissive fixtures
- 1 teal torus start marker at the player's feet

### Section: Spawn Zones — `_define_spawn_zones()` (Lines ~93-155)
Defines 13 AABB zones categorized by distance from room center:
- **Near** (< 1.5m): workbench top, floor beside bench
- **Medium** (1.5–3.0m): corner table, wall shelves, south floor, cart area
- **Far** (> 3.0m): room corner floors
- **Background-only**: high shelf, cart top
```gdscript
_spawn_zones.append({"origin": c + Vector3(0.3, 0.89, -0.5), 
                      "size": Vector3(1.2, 0.1, 0.5), 
                      "reachable": true, "label": "workbench_top"})
```
Each zone has:
- `origin` = center point in world space
- `size` = the bounding box extent
- `reachable` = whether targets/hazards can go here (false = background only)
- `label` = human-readable name for debugging

### Section: Spawn Engine — `_pick_zone_and_spawn()` (Lines ~140-155)
**Rejection sampling** with minimum distance enforcement:
1. Shuffle all allowed zones randomly
2. For each zone, try up to 20 random positions
3. Each candidate must be ≥ 0.5m from all previously placed objects
4. If it passes → place object. If all retries fail → try next zone

### Section: Trial Spawning — `_start_next_trial()` (Lines ~160-250)
The heart of each trial:
1. Sets the PRNG seed from `_moderate_seeds` or `_high_seeds` (controlled templates)
2. Determines which zones are "behind" the player using dot product against camera forward
3. Forces 1st target and 1st hazard into behind-zones (off-screen constraint)
4. Spawns remaining targets/hazards on reachable zones only
5. Spawns background objects on ALL zones (including high shelves)
6. Waits for tracking validation → starts the timer → begins recording

### Section: Score Handling — `_on_object_grabbed()` / `_on_hazard_zone_breach()` (Lines ~310-355)
- **Target grabbed:** Increment score. If 5/5 → call `_end_trial()`
- **Hazard grabbed:** Log severe violation + destroy hazard
- **Hazard zone entered:** Log proximity violation, hazard stays alive (persistent danger)

### Section: Trial Flow — `_end_trial()` (Lines ~355-400)
- Logs trial summary to CSV
- If both trials (moderate + high) done → pause for NASA-TLX
- If only moderate done → auto-advance to high trial after 3 seconds
- SPACEBAR advances to next condition block

---

## Script 2: `cue_scheduler.gd` — The Central Scheduler

**Role:** The core algorithmic contribution. Runs every physics frame (~90Hz). Reads all active objects, computes urgency scores, and assigns proposed feedback states. This is the "brain" that decides WHAT each object should be doing.

### Section: Condition Dispatcher (Lines 22-34)
```gdscript
match current_condition:
    ExperimentCondition.VISUAL_ONLY:      _process_condition_a()
    ExperimentCondition.STATIC_TRIMODAL:  _process_condition_b()
    ExperimentCondition.ADAPTIVE_NO_BUDGET: _process_condition_c()
    ExperimentCondition.FULL_SYSTEM:      _process_condition_d()
```
Each condition calls a different processing function. The `current_condition` is set by `game_manager.gd` at the start of each trial block.

### Section: Condition A — Visual Only (Lines 41-54)
Simple: compute `proximity_score`, set `proposed_state = GUIDING` if close enough, `UNDETECTED` if far. No urgency formula, no state machine.

### Section: Condition B — Static Trimodal (Lines 62-76)
Same as A but sets `proposed_state = GUIDING` so the object's feedback function activates all 3 modalities. The key difference from C/D: **no urgency formula, no priority sorting, no budget.**

### Section: Condition C — Adaptive, No Budget (Lines 83-116)
Uses the full urgency formula and priority sorting (identical to D), but when assigning states, every qualifying object gets Alerting or Guiding without any cap. The `alerting_rank` is always 0 (full intensity for everyone).

### Section: Condition D — Full System (Lines 124-180)
The proposed contribution. After computing urgency and sorting:
```gdscript
if alerting_count < MAX_ALERTING:        # max 2
    obj.proposed_state = ALERTING
elif guiding_count < MAX_GUIDING:        # max 2  
    obj.proposed_state = GUIDING
else:
    obj.proposed_state = UNDETECTED      # budget suppressed!
    DataLogger.log_event("budget_suppression", ...)
```
Only the top hazard gets `alerting_rank = 0` (full intensity). Everyone else gets `rank = 1` (reduced).

### Section: Empirical Priority Score — `_compute_all_priorities()` (target)

For each object, on every physics frame:

1. **Discretize** the continuous scene state into the Phase-0 categorical bands:
   - distance → `Near` (< 1.5 m) | `Medium` (1.5–3.5 m) | `Far` (> 3.5 m, reference)
   - visibility → `Off-screen` | `In-view` (reference)
   - unattended duration → `Just appeared` (< 2 s, reference) | `Ignored briefly` (2–10 s) | `Ignored long` (> 10 s)
   - semantic class → `Hazard` | `Target` | `Background` (reference)

2. **Sum** the dummy-coded β coefficients exported from Phase 1:

```gdscript
var priority_score := 0.0
match obj.semantic_class:
    HAZARD:     priority_score += B_HAZARD
    TARGET:     priority_score += B_TARGET
match band(distance):
    NEAR:       priority_score += B_NEAR
    MEDIUM:     priority_score += B_MEDIUM
if visibility == OFFSCREEN:
    priority_score += B_OFFSCREEN
match band(unattended_time):
    BRIEF:      priority_score += B_IGNORED_BRIEF
    LONG:       priority_score += B_IGNORED_LONG
```

3. **Normalize** by the maximum possible sum so the state machine still works in [0, 1]:

```gdscript
const B_MAX = B_HAZARD + B_NEAR + B_OFFSCREEN + B_IGNORED_LONG
priority_norm = priority_score / B_MAX
```

4. **`interaction_readiness` is engineering-only.** It is not part of the priority score; it is consulted purely as the Guiding → Confirming transition signal (hand within 0.45 m, or sustained attention ≥ 300 ms).

Implementation is in `cue_scheduler.gd::_compute_all_priorities`. Discretization helpers live in `band_discretizer.gd` (a `class_name BandDiscretizer` static utility). β values come from the `PriorityWeights` autoload (`priority_weights.gd`) — currently placeholder values; replaced wholesale by the R pipeline's `priority_weights.gd` export after Phase 1.

### Section: Priority Sort — `_sort_by_priority()` (Lines 231–259)
5-tier tiebreaker system:
1. Semantic class (Hazard > Target > Background)
2. Priority score (higher wins)
3. Distance (closer wins)
4. FOV status (off-screen wins — they need alerts more)
5. Unattended time (longer-ignored wins)

---

## Script 3: `baseline_object.gd` — Each Object's Brain

**Role:** Attached to every spawned object. Handles the object's own state machine, renders all 3 modalities of feedback (glow, sound, vibration), tracks study metrics, and manages the hazard danger zone. This is the "body" — the scheduler tells it what to do, and it executes.

### Section: State Machine — `_handle_state_transition()` (Lines ~236-312)
Only runs for Conditions C/D (A/B bypass it). Implements:
- **Hysteresis:** Must sustain urgency > threshold for 200ms before promoting to Alerting
- **Dwell gate:** Must be in FOV for 150ms before Alerting → Guiding
- **Reverse handoff:** Guiding → Alerting if object exits FOV before interaction (switches back to audio/haptics)
- **Sustained attention:** 300ms in FOV while Guiding triggers → Confirming
- **Cooldown:** 300ms lockout after leaving a high-priority state (prevents flicker)

Also logs `cue_handoff` events when modality dominance shifts (audio→visual or visual→audio).

### Section: Feedback Rendering — 4 condition-specific functions

**Condition A feedback** (`_apply_condition_a_feedback`, Lines ~338-345):
- Visual: proximity glow only. All other modalities silenced.

**Condition B feedback** (`_apply_condition_b_feedback`, Lines ~354-395):
- Uniform glow intensity, audio tone, and haptic pulse for ALL semantic classes
- All 3 modalities active simultaneously on every nearby object
- No state-dependent modality switching
- Only glow COLOR varies (red for hazard, green for target)

**Condition C/D feedback** — uses the state-machine states:
- `_apply_alerting()`: UNIFORM audio tone + lateralized haptics. Visual OFF (object is off-screen anyway)
- `_apply_guiding()`: Audio fades to background. UNIFORM visual glow pulse (color from semantic class). Particles emit.
- `_apply_confirming()`: One-shot chime. One gentle haptic pulse. Subtle steady glow.
- `_apply_undetected()`: Everything fades to zero.

### Section: Directional Haptics — `_trigger_haptics()` (Lines ~515-530)
The lateralization engine:
```gdscript
var dot_right = cam_right.dot(dir_to_obj)
if dot_right > 0.2:   right_controller.trigger_haptic_pulse(...)
elif dot_right < -0.2: left_controller.trigger_haptic_pulse(...)
```
Object to your right → right controller vibrates. Object to your left → left controller. This implements Gao et al. [4]'s bimanual direction finding.

### Section: Hazard Danger Zone — `_setup_danger_zone()` (Lines ~118-150)
Only created for HAZARD-type objects:
- Adds an `Area3D` child with a 0.6m `SphereShape3D`
- Connects `body_entered` signal → logs `hazard_proximity_violation`
- 3-second cooldown between repeated violations
- Semi-transparent red sphere mesh as visual indicator

### Section: Grab Handling — `_on_picked_up()` (Lines ~535-543)
When XRToolsPickable fires its `picked_up` signal:
```gdscript
object_collected.emit(self, semantic_type)  # tells GameManager
```
GameManager then decides: target → score point, hazard → severe violation.

### Section: Study Metrics (Lines ~190-212)
Every physics frame:
- Tracks `time_in_fov` (resets when object leaves FOV)
- Tracks `unattended_time` (resets when object enters FOV)
- Fires `first_noticed` event when FOV dwell reaches 150ms threshold
- Updates `min_distance_to_player` (closest approach ever)

---

## Script 4: `player_context.gd` — The Player Sensor API

**Role:** A thin utility that finds the XR hardware nodes and exposes clean functions for everyone else to call.

| Function | What It Returns | Who Uses It |
|---|---|---|
| `get_camera_position()` | Head position in world space | CueScheduler, DataLogger, BaselineObject |
| `get_camera_forward()` | Head forward direction vector | BaselineObject (haptics), DataLogger |
| `is_in_fov(pos, threshold)` | Whether a position is within the viewing cone | CueScheduler (state assignments), BaselineObject (attention tracking) |
| `get_nearest_hand_distance(pos)` | Distance from closest controller to a point | CueScheduler (Confirming trigger) |

---

## Script 5: `data_logger.gd` — The Data Pipeline

**Role:** Captures everything needed for statistical analysis. Outputs two file types per session.

### Output 1: `events.jsonl` — Raw Event Stream
Every line is a JSON object with millisecond timestamps. Event types include:

| Event | Source | When |
|---|---|---|
| `continuous_sample` | DataLogger (10Hz) | Every 100ms during trial |
| `first_noticed` | BaselineObject | First 150ms FOV dwell on any object |
| `state_transition` | BaselineObject | Any UNDETECTED↔ALERTING↔GUIDING↔CONFIRMING change |
| `cue_handoff` | BaselineObject | Modality dominance switches (audio→visual or back) |
| `budget_suppression` | CueScheduler | Object denied cue slot due to budget |
| `hazard_proximity_violation` | BaselineObject | Hand/body enters 0.6m danger sphere |
| `hazard_grab_violation` | GameManager | Player physically grabbed a hazard |
| `target_collected` | GameManager | Player grabbed a target |
| `object_grabbed` | BaselineObject | Any object picked up (raw XR event) |
| `interaction_start/end` | BaselineObject | Confirming state entered/left |

### Output 2: `trial_summary.csv` — Aggregated Results
One row per trial, 7 columns:
```
participant_id, session_id, condition, targets_collected, hazard_grab_violations, proximity_violations, completion_time
```

---

## Scene Files

### `Main.tscn` — The Scene Tree
```
Node3D (root)
├── XROrigin3D
│   ├── XRCamera3D
│   ├── LeftHand (XRController3D)
│   │   ├── LeftPhysicsHand
│   │   ├── MovementDirect       ← thumbstick locomotion
│   │   └── FunctionPickup       ← grip-to-grab
│   ├── RightHand (XRController3D)
│   │   ├── RightPhysicsHand
│   │   ├── MovementTurn         ← snap turn
│   │   └── FunctionPickup       ← grip-to-grab
│   └── PlayerBody
├── StaticBody3D                 ← ground collision
├── GameManager                  ← runs game_manager.gd
├── DirectionalLight3D
└── WorldEnvironment
```

### `BaselineObject.tscn` — The Object Template
```
RigidBody3D (XRToolsPickable)    ← physics body, grabbable
├── MeshInstance3D               ← 0.2m cube with material
├── CollisionShape3D             ← physics hitbox
└── AudioStreamPlayer3D          ← spatial audio (beep-01a.wav)
```
When spawned, `baseline_object.gd` dynamically adds:
- `GPUParticles3D` for visual particle effects
- `Area3D` danger zone (hazards only)

---

## Autoload Singletons

These scripts are registered in `project.godot` as autoloads, meaning they exist as globals accessible from anywhere:

| Singleton | Script | Access Pattern |
|---|---|---|
| `CueScheduler` | `cue_scheduler.gd` | `CueScheduler.current_condition`, `CueScheduler.register_object()` |
| `PlayerContext` | `player_context.gd` | `PlayerContext.get_camera_position()`, `PlayerContext.get_gaze_forward()`, `PlayerContext.is_in_fov()`, `PlayerContext.is_using_gaze()` |
| `DataLogger` | `data_logger.gd` | `DataLogger.log_event()`, `DataLogger.participant_id` |
| `PriorityWeights` | `priority_weights.gd` | `PriorityWeights.B_HAZARD`, `PriorityWeights.B_NEAR`, …  — auto-generated from Phase 1 |

## Environment Builders

Concrete environments live in `environments/` and share an `EnvironmentBuilder` interface (`environment_base.gd`). Each builder owns an `env_root: Node3D` so swapping environments mid-session is a single `queue_free()`.

| File | Class | Purpose |
|---|---|---|
| `environments/environment_base.gd` | `EnvironmentBuilder` | abstract base, shared geometry helpers |
| `environments/workshop_environment.gd` | `WorkshopEnvironment` | original 6m × 6m workshop; 8 spawn zones (7 reachable + 1 background) |
| `environments/kitchen_environment.gd` | `KitchenEnvironment` | 6m × 6m galley kitchen; 10 spawn zones (8 reachable + 2 background) |

`game_manager.gd::_load_environment(kind)` instantiates the right builder, calls `build()`, copies the spawn-zone list, and emits an `environment_loaded` event into `events.jsonl`.

## Eye Tracking

`PlayerContext` listens for the OpenXR `XR_EXT_eye_gaze_interaction` tracker (probed under several path candidates: `/user/eyes_ext`, `eye_gaze`, `eyes`). When the tracker is present and reporting fresh poses (within 300 ms), `get_gaze_forward()` returns the gaze direction in world space; otherwise it falls back to head forward. The eye-tracker status is logged every 5 s so post-hoc analysis can per-frame distinguish gaze-driven from head-driven attention signal.

The 0.7 cosine FOV threshold is unchanged from the head-direction era — same geometry, more accurate direction signal.

## Sensory Budget (Condition D)

| Channel | Cap | Rationale |
|---|---|---|
| Alerting | 1 | Single dominant directional source; humans reliably resolve one off-screen audio source. |
| Guiding | 2 | Two concurrent in-view highlighted items remain trackable. |

The single Alerting slot always renders at full intensity. Tie-breaking order: Hazard > Target > Background, then priority_score, then distance, then off-screen, then unattended time.

## State Transition Thresholds

| Constant | Initial value | Notes |
|---|---|---|
| `ALERT_THRESHOLD`   | 0.40 | Compared against `priority_norm`. |
| `RELEASE_THRESHOLD` | 0.15 | Hysteresis: must differ from ALERT_THRESHOLD. |
| Alerting dwell      | 200 ms | Promotion delay from Undetected. |
| Guiding dwell       | 150 ms | In-FOV time for Alerting → Guiding. |
| Confirming dwell    | 300 ms | Sustained attention for Guiding → Confirming. |
| Cooldown            | 300 ms | Prevents flicker after leaving high-priority states. |
| FOV cosine          | 0.70 | Roughly a 45° half-angle cone. |

These are pilot-tuned and frozen before the main study (Stage 9 of the roadmap).
