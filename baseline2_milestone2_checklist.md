# Milestone 2 Checklist  
## Baseline 2 — Static Multimodal

## A. Decide the exact baseline scope
- [ ] Baseline chosen: **Static Multimodal**
- [ ] Feedback is based on **distance only**
- [ ] All nearby objects receive **visual + audio + haptic**
- [ ] No adaptive logic
- [ ] No semantic differentiation in feedback behavior
- [ ] No cue scheduler
- [ ] No state machine
- [ ] No sensory budget

## B. Set up the development tools
- [ ] Install **Godot 4.x**
- [ ] Install **Godot XR Tools**
- [ ] Set up **OpenXR**
- [ ] Choose one headset setup for testing:
  - [ ] Meta Quest 2 or 3 with Link to PC, or
  - [ ] standalone Quest export if you already know Android deployment well
- [ ] Install a code editor:
  - [ ] Godot built-in script editor, or
  - [ ] VS Code with Godot support
- [ ] Install **Git** or create manual backup folders
- [ ] Install **7-Zip** or another zip tool for submission
- [ ] Install a screen recorder for the video:
  - [ ] OBS Studio recommended

## C. Build the Godot project foundation
- [ ] Create a new Godot project
- [ ] Enable OpenXR
- [ ] Create the VR scene root
- [ ] Add:
  - [ ] `XROrigin3D`
  - [ ] `XRCamera3D`
  - [ ] left `XRController3D`
  - [ ] right `XRController3D`
- [ ] Confirm headset tracking works
- [ ] Confirm controller tracking works
- [ ] Confirm project runs without errors in VR
- [ ] **Forward-Compatibility:** Create a simple Autoload (Singleton) named `PlayerContext.gd` to store references to `XRCamera3D` and both `XRController3D`s for easier global access to player state.

## D. Create the indoor demo environment
- [ ] Pick one simple scene theme:
  - [ ] kitchen
  - [ ] lab
  - [ ] workshop
- [ ] Build one room that is easy to navigate
- [ ] Add around **10–15 objects**
- [ ] Place objects so some are close together and some are farther apart
- [ ] Make sure the room is not too empty and not too confusing
- [ ] Add floor, walls, lighting, and collision

## E. Create the baseline object prefab
Make one reusable object scene such as `BaselineObject.tscn`.

- [ ] Add `MeshInstance3D`
- [ ] Add `Area3D`
- [ ] Add `CollisionShape3D`
- [ ] Add `AudioStreamPlayer3D`
- [ ] Add script with:
  - [ ] activation radius
  - [ ] distance check to player
  - [ ] visual feedback control
  - [ ] audio feedback control
  - [ ] haptic feedback trigger
  - [ ] **Forward-Compatibility:** separate logic into distinct functions (e.g., `update_visuals()`, `trigger_haptics()`) so they can easily be controlled by the `CueScheduler` in Milestone 3 without a rewrite.
- [ ] **Forward-Compatibility:** Add an `export enum` for `Semantic Class` (Hazard, Target, Background). By tagging your objects now, you won't need to rebuild all 15 object instances when the final system goes live.

For Milestone 2, this object only needs to know:
- how far the player is,
- whether the player is inside the radius,
- which side the object is on for left/right haptics.

## F. Implement the three baseline feedback channels

### 1. Visual feedback
- [ ] Create a simple visual cue:
  - [ ] glow, or
  - [ ] emissive pulse, or
  - [ ] outline
- [ ] Make visual intensity increase as player gets closer
- [ ] Apply the same visual rule to all objects **(including background/clutter objects — experiencing sensory "overload" here is crucial for evaluating this baseline against the final scheduler)**
- [ ] Confirm the effect is clearly visible in VR

### 2. Audio feedback
- [ ] Add one audio source per object
- [ ] Use spatial audio through `AudioStreamPlayer3D`
- [ ] Adjust volume by distance
- [ ] Confirm the sound is directional and heard from the object’s location
- [ ] Keep sound simple and not too annoying
- [ ] Use either:
  - [ ] one common sound for all objects, or
  - [ ] 2–3 simple sounds if needed

### 3. Haptic feedback
- [ ] Trigger controller vibration when object is near
- [ ] Route stronger vibration to left or right controller based on object angle
- [ ] Increase haptic intensity as player gets closer
- [ ] Confirm haptics work reliably in headset/controller testing
- [ ] Keep pulse timing simple and stable

## G. Add a simple playable task
Milestone 2 does not need the full experiment system, but it should show the baseline working in a meaningful way.

- [ ] Add **5 target objects** to collect
- [ ] Add **3 hazard zones** to avoid
- [ ] Show a simple objective at the start
- [ ] Detect when a target is collected
- [ ] Detect when the player enters a hazard zone
- [ ] End the demo when all targets are collected

## H. Add minimal UI
- [ ] Start menu or simple start button
- [ ] On-screen instructions or floating instruction panel
- [ ] Target count display
- [ ] Hazard warning text if needed
- [ ] End screen with basic results

## I. Add minimal logging
You do not need the full paper logging system yet.

- [ ] Save task completion time
- [ ] Save number of collected targets
- [ ] Save number of hazard violations
- [ ] Write results to a simple file in `user://` or show on final screen

## J. Test everything properly
- [ ] Test headset tracking
- [ ] Test controller tracking
- [ ] Test grabbing or collection
- [ ] Test hazard detection
- [ ] Test visual cue distance scaling
- [ ] Test audio distance scaling
- [ ] Test left/right haptic routing
- [ ] Test all objects in one scene together
- [ ] Confirm the demo runs without obvious bugs
- [ ] Confirm there is no major frame drop or crashing

## K. Prepare the Milestone 2 deliverables
- [ ] Clean the project folder
- [ ] Remove unnecessary temp files
- [ ] Make sure all assets used are included
- [ ] Export executable or prepare runnable project
- [ ] Zip the project code
- [ ] Zip any extra files needed to run the executable
- [ ] Record the 10-minute video

## L. Video checklist
Your video should include:
- [ ] short project intro
- [ ] what Baseline 2 is
- [ ] live demo in VR
- [ ] explanation of how visual feedback works
- [ ] explanation of how audio feedback works
- [ ] explanation of how haptics work
- [ ] brief walkthrough of the main Godot scenes/scripts
- [ ] short summary of what will be added later in the complete version

# Tools you need

## Required
- **Godot 4.x**
- **Godot XR Tools**
- **OpenXR**
- **Meta Quest 2 or 3** plus Link cable / Air Link, or another OpenXR-compatible headset
- **PC capable of running VR**
- **Audio files** for object feedback
- **Basic 3D assets** for room and objects
- **Zip tool** like 7-Zip
- **OBS Studio** or another recorder for the milestone video

## Strongly recommended
- **VS Code** for easier script editing
- **Git** for backup/version control
- **Audacity** for trimming or adjusting sounds
- **Blender** only if you need to create or fix simple 3D assets
- **Image editor** like GIMP, Krita, or Photoshop if you need icons/textures

## Optional
- **Python** for checking the saved log file
- **Trello / Notion / checklist app** to track your work
- **Free asset sources** for room props and sound effects

# What you should NOT spend time on yet
Leave these for the complete version:
- central cue scheduler
- urgency score
- semantic priority logic in feedback behavior (aside from simply applying the dummy tags on the objects)
- attention proxy / gaze logic
- 4-state handoff model
- sensory budget
- multiple experimental conditions
- full questionnaires
- detailed statistics
- full paper-style logging framework

# Best implementation order
Do the work in this order:

1. **Set up Godot + XR and confirm VR runs**
2. **Build one room**
3. **Make one object with visual feedback**
4. **Add spatial audio**
5. **Add haptics**
6. **Duplicate object setup across the room**
7. **Add target collection and hazard zones**
8. **Add simple UI and logging**
9. **Test and polish**
10. **Record the milestone video**
11. **Zip and submit**

# Simplest definition of success for Milestone 2
You are done when you have:

- a VR room running in Godot,
- several objects that give **visual + audio + haptic** feedback when the user gets close,
- a small working task,
- runnable code/executable,
- and a 10-minute explanation video.
