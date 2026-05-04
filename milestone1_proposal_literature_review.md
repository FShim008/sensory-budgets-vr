# Milestone 1 — Proposal: Sensory Budgets: Priority-Aware Multimodal Cue Handoff in Dense Indoor VR

## Literature Review

Recent VR research shows that feedback is most useful when it helps users notice, interpret, and react to nearby targets in ways that match the spatial demands of the task. Hu et al. [1] provide the closest baseline for this project by showing that proximity-based visual, auditory, and haptic cues can be integrated to improve moving-target selection in VR. Their work establishes two important points for the proposed system: proximity can be used as a continuous control signal for feedback, and multimodal cueing can be more effective than treating each modality in isolation. At the same time, their task focuses on target selection rather than cluttered indoor environments where many objects compete for attention at once, leaving open the question of how multiple cues should be allocated across competing objects.

Yun et al. [2] extend this line of work by studying expected collision feedback in crowded virtual environments. Their results suggest that different modalities support different aspects of behavior: audio affects more global navigation and copresence, while vibrotactile cues influence more local movement. This is important for the proposed research because it suggests that a useful feedback system should not only combine modalities, but also assign them according to functional role. However, their study centers on crowd interaction and expected collision, not on object-level prioritization, semantic importance, or cue competition among many nearby items in dense indoor scenes.

For directional guidance, Wu et al. [3] show that audio can serve as an active search aid rather than only as ambient feedback. Their study compares four audio interaction techniques for VR search and reports that all four reduce traversal distance relative to the baseline, while Audio Teleportation and Audio Cone are preferred and rated as more usable. This supports the use of directional spatial audio in the proposed system, especially during moments when an important object is outside the user's central view. Yet this work still treats audio as the main manipulated channel in a search task, rather than as one part of a larger policy that decides when audio should lead and when it should give way to visual or haptic guidance.

For haptics, Gao et al. [4] show that bimanual haptic guidance can improve spatial direction recognition in VR and reduce unnecessary head movement. This makes their work a strong practical basis for controller-based vibrotactile cues in the proposed system. In particular, it supports the idea that left-right vibration can communicate direction and urgency without requiring users to visually search for the object first. Still, the study does not address multimodal handoff, semantic object differences, or what should happen when several objects simultaneously demand attention.

Two additional lines of work sharpen the remaining gap. First, Goldilocks Zoning [6] shows that gaze-aware notification placement can use a 360-degree heatmap of recent attention to place information near, but not directly over, attended areas in VR. We treat Goldilocks Zoning as **complementary, not competing**: that work answers *where* a notification should appear in the visual field given recent attention, while the present work answers *which object* deserves a cue at all given the limited sensory budget. A combined system that consults a Goldilocks-style attention heatmap as one *additional* input to the priority score is a natural future direction; the two mechanisms operate at different layers of the feedback stack. Second, Jeong et al. [7] show that multisensory attentional cues are generally more effective than uni-sensory cues, but that their benefit changes with cognitive load and user capacity. Together, these studies suggest that adaptive cueing should depend not only on object location, but also on whether the user is already attending to the relevant region and how much additional stimulation the user can reasonably handle at that moment.

At a broader interface level, Davari and Bowman [5] argue that XR systems benefit from context-aware adaptation and show that adaptive placement strategies can improve efficiency, accuracy, and usability when they account for the user's current context. Their work is important because it gives theoretical support for adaptation as a system-level design choice, but it focuses on placement of XR content rather than multimodal arbitration among many competing objects. The main unresolved problem, therefore, is not whether multimodal cues can help, or whether XR interfaces can adapt in principle. The unresolved problem is how a system should allocate limited visual, audio, and haptic cues across multiple nearby objects with different urgency, visibility, and semantic importance, without overloading the user. That is the gap the proposed work addresses through a priority-aware multimodal cue handoff policy for dense indoor VR.

## Proposed Contribution

We propose a priority-aware multimodal cue handoff framework for dense indoor VR environments. Rather than applying fixed multimodal feedback to every nearby object or guessing at the rules of human attention with heuristic weights, this project introduces an empirically grounded approach to sensory resource allocation.

Our key contribution is two-fold:
1. **Empirical Priority Model (Formative Elicitation):** Using a discrete choice experiment (DCE) on a pilot cohort, we establish a data-driven _normative priority_ model. This formally derives statistical evaluation weights ($\beta$ coefficients) for object factors such as semantic class, discrete distance bands, and visibility, eliminating arbitrary design guesswork. 
2. **Four-State Budgeted Cue System:** We lock these empirical weights into a real-time scheduler that continuously calculates a priority score for each virtual object. This score dynamically arbitrates a limited computational and sensory budget across a four-state modal transition (Undetected, Alerting, Guiding, Confirming), shifting modality as the user's spatial context changes.

By treating VR feedback as a limited sensory budget governed directly by empirical human data, this framework aims to drastically reduce cue competition and cognitive overload while improving hazard awareness and task response quality in dense, high-clutter indoor scenes.

## System Design: Four-State Feedback Model

To make the adaptive policy explicit and reproducible, the proposed system uses a four-state feedback model for each object: **Undetected**, **Alerting**, **Guiding**, and **Confirming**.

*   **Undetected** — No feedback is presented because the object is not currently relevant, not urgent enough, or outside the activation criteria.
*   **Alerting** — The object is urgent or important but not yet in the user's view. The system uses directional audio and/or lateralized haptics to draw attention toward it.
*   **Guiding** — The object has entered the user's view, but the user is not yet interacting with it. The system shifts to localized visual highlighting and reduces the strength of directional cues.
*   **Confirming** — The user is actively engaging with the object. The system provides only a minimal confirmation cue to acknowledge correct attention or action without adding unnecessary load.

### Transition Rules

State transitions are triggered by measurable factors including object urgency, field-of-view visibility, user attention, and interaction state:

*   **Undetected → Alerting:** Object urgency exceeds the activation threshold and the object is outside the user's field of view.
*   **Alerting → Guiding:** Object enters the user's field of view, or the attention proxy (gaze direction or head orientation) detects it.
*   **Guiding → Alerting:** Object exits the user's field of view before interaction begins. The system switches back to directional audio/haptics.
*   **Guiding → Confirming:** Active interaction begins, such as sustained gaze, hand reach, grab, or task-relevant selection.
*   **Confirming → Undetected:** Interaction ends or the object's urgency drops below the activation threshold.

### Sensory Budget Constraint

Only the highest-priority objects are allowed to occupy the Alerting or Guiding states simultaneously, preventing too many objects from competing for strong cues at once. When the number of urgent objects exceeds the budget, only the top-ranked objects (by urgency score) receive active feedback; remaining objects are deferred to the Undetected state until a slot opens.

## References

[1] X. Hu, W. Xu, Y. Wei, H. Zhang, J. Huang, and H.-N. Liang, "Optimizing Moving Target Selection in VR by Integrating Proximity-Based Feedback Types and Modalities," in *Proc. IEEE Conference on Virtual Reality and 3D User Interfaces (VR)*, 2025, pp. 52–62. DOI: [10.1109/VR59515.2025.00030](https://doi.org/10.1109/VR59515.2025.00030).

[2] H. Yun, J. L. Ponton, A. Beacco, C. Andujar, and N. Pelechano, "Exploring the Role of Expected Collision Feedback in Crowded Virtual Environments," in *Proc. IEEE Conference on Virtual Reality and 3D User Interfaces (VR)*, 2024, pp. 472–481. DOI: [10.1109/VR58804.2024.00068](https://doi.org/10.1109/VR58804.2024.00068).

[3] M. Wu, Y. F. Cheng, and D. Lindlbauer, "New Ears: An Exploratory Study of Audio Interaction Techniques for Performing Search in a Virtual Reality Environment," in *Proc. IEEE International Symposium on Mixed and Augmented Reality (ISMAR)*, 2024, pp. 386–395. DOI: [10.1109/ISMAR62088.2024.00053](https://doi.org/10.1109/ISMAR62088.2024.00053).

[4] B. Gao, T. Shao, H. Tu, Q. Ma, Z. Liu, and T. Han, "Exploring Bimanual Haptic Feedback for Spatial Search in Virtual Reality," *IEEE Transactions on Visualization and Computer Graphics*, vol. 30, no. 5, pp. 2422–2433, 2024. DOI: [10.1109/TVCG.2024.3372045](https://doi.org/10.1109/TVCG.2024.3372045).

[5] S. Davari and D. A. Bowman, "Towards Context-Aware Adaptation in Extended Reality: A Design Space for XR Interfaces and an Adaptive Placement Strategy," CoRR abs/2411.02607, 2024. DOI: [10.48550/arXiv.2411.02607](https://doi.org/10.48550/arXiv.2411.02607).

[6] C. Ilo, S. DiVerdi, and D. A. Bowman, "Goldilocks Zoning: Evaluating a Gaze-Aware Approach to Task-Agnostic VR Notification Placement," in *Proc. ACM Symposium on Spatial User Interaction (SUI)*, 2024. DOI: [10.1145/3677386.3682087](https://doi.org/10.1145/3677386.3682087).

[7] S. Jeong, J. Kim, and J. Lee, "The Differential Effects of Multisensory Attentional Cues on Task Performance in VR Depending on the Level of Cognitive Load and Cognitive Capacity," *IEEE Transactions on Visualization and Computer Graphics*, vol. 30, no. 5, pp. 2703–2712, 2024. DOI: [10.1109/TVCG.2024.3372126](https://doi.org/10.1109/TVCG.2024.3372126).
