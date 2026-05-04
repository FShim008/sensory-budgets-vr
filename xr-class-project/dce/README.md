# DCE Survey App (Phase 1)

Standalone Godot scene for the Discrete Choice Experiment described in
`empirical_priority_model_study.md` and `dce_analysis_script.md`.

## Run it

The survey scene is independent of the VR project. Open it directly:

```bash
# from the xr-class-project directory
godot dce/dce_survey.tscn
```

Or build a separate desktop export with `dce/dce_survey.tscn` set as the main
scene — the survey doesn't load any XR autoloads it doesn't need.

## Files

| File | Role |
|---|---|
| `dce_survey.tscn` | Survey UI |
| `dce_survey.gd` | Controller — loads design, presents pairs, writes CSV |
| `dce_design.csv` | **Provided as a 20-task placeholder.** Replace with the R-generated D-efficient design before real data collection (see `dce_analysis_script.md` Step 0). |

## Output

Each session writes one CSV to `user://dce_responses/<participant_id>_<timestamp>.csv`
in long format (two rows per choice task) with columns:

```
Participant_ID,Task_ID,Option,Semantic_Class,Distance_Band,Visibility,
Unattended_Status,Chosen,Item_Type,Response_Time_Ms
```

`Item_Type` is one of `main`, `attention_check`, `repeat_a`, `repeat_b` — the
analysis pipeline uses these flags to drop participants who fail the attention
check or flip on both repeats.

## Per-session task list

The controller automatically appends:

- 1 attention-check (Hazard/Near/Off-screen/Ignored Long vs Background/Far/In-view/Just Appeared)
- 2 repeats of randomly chosen main tasks
- All tasks shuffled into random order

So a 20-row design CSV becomes 23 rendered tasks per participant.

## After collection

Concatenate all per-participant CSVs and feed them into the R pipeline in
`dce_analysis_script.md`:

```R
files <- list.files("user/dce_responses", pattern="*.csv", full.names=TRUE)
raw <- do.call(rbind, lapply(files, read.csv))
write.csv(raw, "dce_data.csv", row.names=FALSE)
# Then proceed to Step 2 of dce_analysis_script.md
```

The analysis output gets exported as `priority_weights.gd`, which replaces the
placeholder file in the VR project root.
