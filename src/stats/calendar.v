module stats

// Daily aggregates and snapshots use UTC days; task views may use local days.
pub fn day_start(timestamp i64) i64 {
	return timestamp - timestamp % 86400
}

pub fn streak(days []i64, now i64) int {
	mut present := map[i64]bool{}
	for day in days { present[day_start(day)] = true }
	mut cursor := day_start(now)
	if !present[cursor] { cursor -= 86400 }
	mut count := 0
	for present[cursor] {
		count++
		cursor -= 86400
	}
	return count
}
