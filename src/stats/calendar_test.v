module stats

fn test_utc_days_and_streaks() {
	day := i64(1700006400)
	assert day_start(day + 86399) == day
	assert streak([], day + 100) == 0
	assert streak([day, day - 86400, day - 86400, day - 2 * 86400], day + 100) == 3
	assert streak([day - 86400, day - 2 * 86400], day + 100) == 2
	assert streak([day - 2 * 86400], day + 100) == 0
}
