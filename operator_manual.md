# Operator Manual
## Per-Participant Session Checklist

This is the script the operator follows for every participant in the Phase-2 VR study. Print it; check off each line. The session takes **~75–90 minutes** end to end.

The questionnaires (NASA-TLX, IPQ, VRSQ, custom Likert) are administered **on paper** in this study. They are filed by participant ID + timestamp + condition label so they can be matched back to the digital logs.

---

## 0. Pre-Session Setup *(before participant arrives)*

- [ ] Booting laptop + headset; confirm VIVE Focus Vision is charged ≥ 60% or plugged in
- [ ] Confirm headset OpenXR runtime is active and eye-tracking calibration tool is reachable
- [ ] Open the Godot project; **set `participant_number`** in the inspector on the `GameManager` node
- [ ] Confirm `skip_tutorial` and `skip_practice` are both **OFF** (unchecked)
- [ ] Print this checklist + the four paper questionnaires (1× IPQ, 1× VRSQ, 4× NASA-TLX, 4× custom Likert)
- [ ] Have a clipboard, pen, water bottle, and audio recorder ready
- [ ] Verify `user://logs/` is writable (run a 10-second test session if uncertain)

## 1. Greeting & Consent (~5 min)

- [ ] Greet participant; offer water
- [ ] Walk through the consent form; verbal explanation of what they will do
- [ ] Confirm consent for **audio recording** of the post-session interview
- [ ] Sign and file consent form with participant ID

## 2. Headset Fit & Eye Calibration (~5 min)

- [ ] Adjust IPD slider until participant reports clear, single image
- [ ] Tighten head strap; check that headset is stable when participant looks down
- [ ] Run **VIVE eye-tracking calibration** (system-level tool)
- [ ] Confirm calibration succeeded; if not, retry up to 2x
- [ ] Once calibrated, **do not** ask the participant to remove the headset until §6

## 3. Run the App (~75 min total in VR)

- [ ] Hit Play in Godot
- [ ] Watch the console output for the participant ID and the condition + environment order — write them down on this checklist:

```
Participant ID:   ______
Latin row:        ______
Condition order:  ______ → ______ → ______ → ______
Env order:        ______ → ______
```

### 3a. Tutorial *(~1 min)*

The tutorial runs automatically in the workshop. The participant:

1. Sees a welcome message
2. Grabs a green target with the grip button
3. Notices and turns to look at a red hazard behind them
4. Reads the danger-zone explanation
5. Transitions to the practice trial

- [ ] Confirm participant completed all 4 tutorial steps without confusion. If they got stuck, intervene briefly via voice.

### 3b. Practice trial *(~1–2 min)*

One moderate-clutter Condition-B trial (5 targets, 3 hazards, all cues active). **Logging is disabled** during practice.

- [ ] Confirm participant collected all 5 targets and avoided all 3 hazards
- [ ] If practice took > 90 seconds, ask the participant if they have any questions before recorded trials begin

### 3c. Environment 1: 4 conditions × 2 trials *(~30 min)*

The system runs Latin-square-ordered conditions in env_order[0]. Between condition blocks, the system pauses and prints:

```
>> ADMINISTER NASA-TLX SURVEY FOR CONDITION: <X> <<
```

- [ ] After **each condition's 2 trials**, the system pauses. The participant **keeps the headset on**.
- [ ] Tell the participant: *"Take a moment to remember the cues you just experienced. I'll ask you to rate them on a paper questionnaire."*
- [ ] Hand the participant the headset-removed paper NASA-TLX. **Yes — they remove the headset for the questionnaire.** Re-fit on resume.
- [ ] Hand the custom Likert (clarity / helpfulness / annoyance, 5-pt) on the same sheet
- [ ] File completed paper with: `Pxx_<condition_label>_<env>.pdf` e.g. `P05_D_workshop.pdf`
- [ ] Press **SPACEBAR** in Godot to advance to the next condition

After the 4th condition completes in env 1, the system auto-swaps to env 2 with a 4-second VR message:

```
ENVIRONMENT SWITCH
Ready when you are.
```

- [ ] Offer water; ask if they need a break (max 5 minutes; resume promptly to avoid fatigue effects)

### 3d. Environment 2: 4 conditions × 2 trials *(~30 min)*

Same as 3c.

- [ ] Same questionnaire flow per condition

### 3e. End-of-VR questionnaires

After the 4th condition completes in env 2:

```
EXPERIMENT FINISHED
Thank you!
```

- [ ] Help participant remove headset
- [ ] Hand IPQ + VRSQ; let participant complete at their own pace (~5 min)

## 4. Semi-Structured Interview (~20 min)

- [ ] Move to a quiet room if available
- [ ] Confirm audio recording consent again *(operationally, not legally — they already signed)*
- [ ] Start audio recorder; verify level
- [ ] Run through `interview_protocol.md` — semi-structured, follow probes
- [ ] Stop recording; save audio file as `Pxx_session_<timestamp>_interview.wav`

## 5. Debrief (~5 min)

- [ ] Reveal the 4 conditions and their differences (only after the interview, so labels don't bias responses)
- [ ] Answer any questions about the study purpose
- [ ] Offer a thank-you compensation per IRB-approved schedule
- [ ] Confirm they're physically OK; check for cybersickness (self-reported)

## 6. Post-Session Cleanup

- [ ] Wipe down headset + controllers with disinfectant wipe
- [ ] Plug headset in to charge
- [ ] File all paper questionnaires in the participant folder: `Pxx/`
- [ ] Copy `user://logs/Pxx_session_<ts>/` to the analysis archive
- [ ] Copy interview audio to the same folder
- [ ] Update participant tracking spreadsheet: `participant_log.xlsx`

---

## Filing convention

For each participant `Pxx`:

```
participants/Pxx/
├── consent.pdf
├── tlx_A_workshop.pdf
├── tlx_B_workshop.pdf
├── tlx_C_workshop.pdf
├── tlx_D_workshop.pdf
├── tlx_A_kitchen.pdf
├── tlx_B_kitchen.pdf
├── tlx_C_kitchen.pdf
├── tlx_D_kitchen.pdf
├── ipq.pdf
├── vrsq.pdf
├── interview.wav
├── interview_transcript.txt
└── logs/
    ├── events.jsonl
    └── trial_summary.csv
```

The condition label printed by Godot at trial-start (`A - Visual Only_workshop_moderate`) is the canonical identifier — use it consistently across paper and digital files.

---

## Recovering from problems

| Problem | Recovery |
|---|---|
| Eye tracker drops mid-session | Pause, recalibrate, resume. Flag the affected trials in the participant log. |
| Headset disconnects | Pause Godot (Esc); reconnect; resume. Restart current trial from beginning. |
| Participant requests break | Pause Godot; up to 5 min; resume. Note in log. |
| Cybersickness ≥ moderate | End session. Mark participant as withdrawn. Replace per pre-registration. |
| Tracking-confidence dropouts (eye_tracker_status events show < 0.7 frequently) | Re-fit headset; re-calibrate. If persistent, switch to head-direction fallback and flag the session. |
| Hardware crash mid-trial | Restart Godot; bump participant ID by .R suffix (e.g., P05.R); resume from current condition. |

---

## Class-project note

For class-project deliverables, no actual study sessions are run. The β coefficients in `priority_weights.gd` are heuristic (see that file's documentation). The operator manual above describes the **planned** Phase-2 protocol that runs **after** class submission, before IEEE VR 2027 submission.

For class-project demo: open the project, set `skip_tutorial = true` and `skip_practice = true` for fast iteration, and run trials as needed to demonstrate the system.
