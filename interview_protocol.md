# Semi-Structured Interview Protocol

Conducted at the end of each Phase-2 session, after the participant has removed the headset and completed the final IPQ + VRSQ. Approximately **20 minutes**, audio-recorded with consent, transcribed for thematic analysis.

The interview is semi-structured: the questions below are the *anchors*. Probe deeper when the participant says something interesting. Skip questions that have already been answered earlier in the conversation.

---

## 1. Opening (1 min)

> "Thanks for completing the study. I'd like to ask you about your experience in the four conditions. There are no right or wrong answers — I want to understand what you noticed. Is it OK if I record this?"

[ ] Recording consent confirmed

> "Some of these questions will refer to specific things you experienced. If you can't remember, that's totally fine — just say so."

---

## 2. Free Recall (2–3 min)

> "Walk me through your experience. What stood out?"

Probe:
- *"Was anything frustrating?"*
- *"Was anything surprising?"*
- *"Was there a moment you felt particularly aware of your surroundings? Or particularly unaware?"*

---

## 3. Cue Noticing (5 min)

The four conditions have been displayed to the participant on a printed card during the session as **"Style 1, Style 2, Style 3, Style 4"** (without revealing which is which).

> "Which style felt the most helpful for finding the tools? Why?"

> "Which style felt the most helpful for *avoiding* the hazards? Why?"

> "Were there moments when you noticed something behind you without turning around? What tipped you off?"

> "Were there moments when you felt overwhelmed by the cues? Which style?"

> "Were there moments when you felt the cues weren't reacting to what you were doing? Which style?"

Probes:
- *"Did the buzzes feel directional — like they came from the left or right?"*
- *"Did you ever rely more on sound, or more on the glow, or more on the buzz?"*
- *"When you looked at an object, did the cues change in a way you noticed?"*

---

## 4. Workload and Annoyance (3–4 min)

> "Which style felt the most mentally demanding? Why?"

> "Were any of the styles annoying after a few minutes?"

> "If you had to pick one style for a real game or work app, which would it be? Why?"

Probes:
- *"What about for a high-stress task? A relaxing one?"*
- *"Did the cues ever feel 'too much'? Walk me through that moment."*

---

## 5. Specific to Condition D (the proposed system) (3–4 min)

Without naming it, surface the budget-arbitration behavior:

> "Did you ever notice that the cues seemed to *focus* on one thing at a time, rather than alerting you to everything at once?"

> "Did the system seem to know when to be quiet?"

> "Was there a moment when the system told you about something you would have missed?"

### Attribution probe *(critical for the budget mechanism story)*

This is the highest-leverage qualitative question — it tests whether the participant attributes selectivity to the system itself (the budget-arbitration mechanism in action) versus to chance.

> "In some moments, did the system seem to **selectively focus on the right object** — almost like it was making decisions on your behalf about what mattered most? Walk me through one of those moments."

Probes if the answer is yes:
- *"How did you know it was the system choosing, rather than just everything happening to be quiet?"*
- *"Was there a moment when you expected a cue and didn't get one — and then realized later the system had picked something more important?"*
- *"Did the system ever seem 'wrong' to you — drawing attention to something less important than what you were already focused on?"*

Probes if the answer is no:
- *"Did the cues feel uniform — same intensity for everything?"*
- *"Did you ever feel cues fighting for your attention?"*

### Handoff noticing

If the participant noticed handoff:

> "Did you notice the cues *shifting* — like, a sound becoming a glow, or a glow staying steady once you looked at something?"

---

## 6. Environment Comparison (2 min)

> "We had two rooms — a workshop and a kitchen. Did the cues feel different in the two rooms?"

> "Did one room feel more cluttered or more confusing than the other?"

---

## 7. Open Ended (2 min)

> "Anything else you want to mention about the experience?"

> "If you were designing this for someone else, what would you change?"

---

## 8. Wrap (1 min)

> "Thanks. Just so you understand what you experienced: the four styles were [explain briefly]. Any reactions?"

> "Any final questions for me?"

[ ] Stop recording  
[ ] Confirm participant has left contact info if they want a summary of results  
[ ] Save audio file as `Pxx_session_<timestamp>_interview.wav`

---

## 9. Coding Plan

After all interviews:

1. Transcribe all recordings (Whisper or human transcription).
2. **Open coding** — first pass with no scheme, mark every observation about cue noticing, helpfulness, annoyance, awareness, modality preference.
3. **Axial coding** — second pass, group codes into themes:
   - Cue helpfulness (positive)
   - Cue overload (negative)
   - Awareness gain (system attribution)
   - Awareness loss (system attribution)
   - Modality preference (visual / audio / haptic / handoff)
   - System intelligence noticed (budget / handoff)
   - Environment difference noticed
4. **Selective coding** — third pass to confirm theme saturation.
5. Two coders code 20% overlap; report inter-rater agreement (Cohen's κ; target κ ≥ 0.7).
6. Counts and exemplary quotes go into a Results subsection paired with the quantitative findings.

---

## 10. Why This Matters for the Paper

Top-tier HCI venues (CHI, IEEE VR/TVCG) increasingly want quantitative + qualitative paired evidence. Quantitative results show **that** the system works; qualitative interviews show **why** it works (and **why not**, where it doesn't).

For our paper specifically:
- D-vs-C is a subtle quantitative effect (budget arbitration).
- Interview quotes about "the system seemed to focus on one thing at a time" are the human-readable evidence that the budget mechanism is doing what we designed it for.
- Without that pairing, a reviewer reads the D-vs-C effect as "tiny statistical difference, mechanism unclear." With the pairing, it reads as "small but coherent behavioral effect, supported by user attribution."

---

## 11. Operational Notes

- Recorder: small lapel mic + phone running a recording app, OR Zoom recorder. Test before each session.
- Quiet, private room — interviews after the headset is removed, in a separate space if possible.
- Bring water for the participant.
- No leading questions. If a probe risks priming, drop it.
- If the participant flags recording-uncomfortable mid-interview, stop recording and continue with notes.
- IRB consent must include audio recording explicitly.
