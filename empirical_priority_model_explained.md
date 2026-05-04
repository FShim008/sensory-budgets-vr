# The Empirical Priority Model: A Plain-English Guide

This document explains the core concepts behind the Empirical Priority Model without the dense academic jargon. It is the "easy translation" of the formal methodology.

---

## Part 1: The Core Logic (Why do we need this?)

Imagine you are driving a car.
*   A **check-engine light** turns on (A Target).
*   A **pedestrian** 10 feet away steps into the street (A Hazard).

Both are competing for your attention. Which one should your brain focus on?
Obviously, the pedestrian. But what if the pedestrian is 100 feet away and safely on the sidewalk, and your check-engine light means your brakes just failed? Suddenly the priorities flip.

**Importance is not static.** It changes constantly based on distance, what you are currently looking at, and how long you've ignored something.

If you (the programmer) just guess the rules by hard-coding: *"proximity is worth 0.3 points, and hazards are worth 0.2 points,"* you are just guessing. A reviewer will ask, *"Who are you to decide the rules of human attention?"*

The Empirical Priority Model solves this by asking real humans to build the rules for you.

---

## Part 2: Phase 1 (The "A vs B" Human Test)

In Phase 1, you sit ~50–60 people (target 60, minimum 50 valid after exclusions) down at a laptop and show them pairs of situations.

> **Situation A:** A Hazard, 1 meter away, behind you. 
> **Situation B:** A Target, 1 meter away, right in front of you. 
> *Which should the system yell at you about first?*

You force them to choose. You do this ~20 times per person with different combinations:
*   Off-screen Hazard vs In-view Target.
*   Far Hazard vs Close Target.
*   Ignored Target vs Brand-new Hazard.

The "Near / Medium / Far" and "Just appeared / Ignored briefly / Ignored long" labels each have specific cutoffs (1.5 m, 3.5 m for distance; 2 s, 10 s for unattended time). Same cutoffs are used at runtime so the survey and the game speak the same language. Full table is in `empirical_priority_model_study.md`.

You also slip two extra items into each survey to keep the data clean:
*   **One attention-check** — an obviously dominant pair (e.g., "Near Off-screen Hazard ignored long" vs "Far In-view Background just appeared"). Anyone who picks the wrong side gets dropped.
*   **Two repeated tasks** — the same pair shown twice. Anyone who flips on both repeats gets dropped.

This is officially called a **Discrete Choice Experiment**.

---

## Part 3: The Translation (Turning Choices into Weights)

Here is where the magic happens. You take all 600 of those human choices and organize them into what statisticians call **"Long Format"** data. 
Every choice the user made gets two rows in a spreadsheet: one for Option A, and one for Option B, with a `1` next to the option they picked.

Then, you feed this spreadsheet into a statistical script specifically designed for forced-choice tests, called a **Conditional Logistic Regression** (or *clogit* in R). The math looks for patterns in the wins and losses.

The software realizes: *"Wow, every time an object was 'Off-screen', people chose it 80% more often. But when an object was 'Far Away', people barely ever picked it."*

The script translates these human patterns into two crucial things:
1.  **Fixed numerical weights (Coefficients, or $\beta$):** The actual point values.
2.  **P-values ($p < 0.001$):** Mathematically proving that the rule isn't just a coincidence.

Let's pretend the software spits out these exact numbers (the $\beta$ coefficients):

*   **Hazard**: points = +3.0
*   **Target**: points = +1.5
*   **Near (< 1.5m)**: points = +2.0
*   **Medium (1.5-3.5m)**: points = +1.0
*   **Off-screen**: points = +1.5
*   **Ignored for 5s**: points = +0.5 

*(Note: "Background", "Far", and "In-view" are worth 0 points because they are the baseline reference levels).*

These numbers, backed by statistically significant p-values, form your **Empirical Priority Model**.
---

## Part 4: The Runtime (How it assigns continuous values)

Now you take those exact numbers and put them in your Godot code for Phase 2.

You drop the player into the VR room. The player is walking around. Godot looks at **Object X** 60 times a second and does a simple math equation using your human-derived weights.

Let's say **Object X is a red Hazard**. It is currently 1 meter away (**Near**). The player is looking the other way (**Off-screen**), and it just spawned 1 second ago (**not ignored**).

Godot calculates the score for Object X instantly:
*   Is it a Hazard? Yes. (+3.0)
*   Is it Near? Yes. (+2.0)
*   Is it Off-screen? Yes. (+1.5)
*   Has it been ignored long? No. (+0.0)

**`3.0 + 2.0 + 1.5 = 6.5`**
Object X has a continuous priority score of **6.5**.

At the exact same millisecond, Godot looks at **Object Y**. It's a **green Target**. It's 2 meters away (**Medium**). It is right in the player's field of view (**In-view**).

*   Is it a Target? Yes. (+1.5)
*   Is it Medium distance? Yes. (+1.0)
*   Is it In-view? Yes. (+0.0)
*   Has it been ignored long? No. (+0.0)

**`1.5 + 1.0 + 0 = 2.5`**
Object Y has a continuous priority score of **2.5**.

---

## Part 5: Managing the Budget

Now your **Sensory Budget** steps in. The budget says: *"I only have 2 audio speakers. Who gets them?"*

It sorts the room mathematically:
1.  **Object X (Score: 6.5)**
2.  **Object Y (Score: 2.5)**
3.  *(...and all the other objects)*

It grants an audio cue to Object X, because 6.5 is higher.

But then, the player turns their head and looks directly at Object X. 
Instantly, Object X is no longer Off-screen. Godot recalculates on the fly: 
**`3.0 (Hazard) + 2.0 (Near) + 0.0 (In-view) = 5.0`**

Object X's continuous score dynamically drops from 6.5 down to 5.0 just because the player looked at it. It is now less urgent, so the system might free up that audio speaker for the next unseen hazard that needs it more!

---

## Summary

The logic is accurate because the math perfectly replicates human judgment. If a reviewer asks why your system behaved a certain way, your answer is always: 
> *"Because that's exactly what 30 human users told the system to do during our Phase 1 elicitation."*
