class_name BandDiscretizer
extends RefCounted
## BandDiscretizer — turns continuous scene state into the categorical bands
## that the Phase 1 DCE survey used. Same cutoffs are referenced by the survey
## app, the runtime scheduler, and the post-hoc aggregator.
##
## Cutoffs are defined in Section 9 of Full Implementation Plan_complete.md.

enum DistanceBand { NEAR, MEDIUM, FAR }
enum UnattendedBand { JUST_APPEARED, IGNORED_BRIEF, IGNORED_LONG }

const NEAR_MAX_M       := 1.5
const MEDIUM_MAX_M     := 3.5

const JUST_APPEARED_MAX_S := 2.0
const IGNORED_BRIEF_MAX_S := 10.0

static func distance_band(distance_m: float) -> int:
	if distance_m < NEAR_MAX_M:
		return DistanceBand.NEAR
	elif distance_m < MEDIUM_MAX_M:
		return DistanceBand.MEDIUM
	else:
		return DistanceBand.FAR

static func unattended_band(seconds: float) -> int:
	if seconds < JUST_APPEARED_MAX_S:
		return UnattendedBand.JUST_APPEARED
	elif seconds < IGNORED_BRIEF_MAX_S:
		return UnattendedBand.IGNORED_BRIEF
	else:
		return UnattendedBand.IGNORED_LONG

static func distance_band_label(band: int) -> String:
	match band:
		DistanceBand.NEAR:   return "Near"
		DistanceBand.MEDIUM: return "Medium"
		DistanceBand.FAR:    return "Far"
	return "?"

static func unattended_band_label(band: int) -> String:
	match band:
		UnattendedBand.JUST_APPEARED: return "Just appeared"
		UnattendedBand.IGNORED_BRIEF: return "Ignored briefly"
		UnattendedBand.IGNORED_LONG:  return "Ignored long"
	return "?"
