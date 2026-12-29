module storage

import src.domain
import src.stats

pub fn (s &Store) analytics(now i64) !domain.StatsSummary {
	s.ensure_open()!
	if now <= 0 { return error('analytics requires a positive timestamp') }
	s.db.exec('BEGIN')!
	defer { s.db.exec('ROLLBACK') or {} }
	rows := s.db.exec_param('SELECT count(*), coalesce(sum(status = 2), 0), coalesce(sum(status != 2 AND due_at > 0 AND due_at < CAST(? AS INTEGER)), 0), coalesce(avg(CASE WHEN status = 2 THEN max(0, completed_at - created_at) END), 0) FROM tasks WHERE archived_at = 0', now.str())!
	v := rows[0].vals
	total := v[0].int()
	completed := v[1].int()
	mut week := []domain.DayCount{}
	today := stats.day_start(now)
	for i in 0 .. 7 {
		start := today - i64(6 - i) * 86400
		day := s.db.exec_param_many('SELECT count(*) FROM tasks WHERE status = 2 AND completed_at >= CAST(? AS INTEGER) AND completed_at < CAST(? AS INTEGER)', [
			start.str(),
			(start + 86400).str(),
		])!
		week << domain.DayCount{ day_start: start, completed: day[0].vals[0].int() }
	}
	days := s.db.exec_param('SELECT DISTINCT completed_at - completed_at % 86400 FROM tasks WHERE status = 2 AND completed_at > 0 AND completed_at <= CAST(? AS INTEGER)', now.str())!
	mut categories := []domain.CategoryCount{}
	for row in s.db.exec("SELECT coalesce(c.id, 0), coalesce(c.name, 'Uncategorized'), coalesce(c.color, '#718096'), count(*) FROM tasks t LEFT JOIN categories c ON c.id = t.category_id WHERE t.archived_at = 0 GROUP BY t.category_id ORDER BY coalesce(c.id, 0)")! {
		categories << domain.CategoryCount{ id: row.vals[0].i64(), name: row.vals[1], color: row.vals[2], count: row.vals[3].int() }
	}
	mut priorities := []domain.PriorityCount{}
	for row in s.db.exec('SELECT priority, count(*) FROM tasks WHERE archived_at = 0 AND status != 2 GROUP BY priority ORDER BY priority')! {
		priorities << domain.PriorityCount{ priority: unsafe { domain.Priority(row.vals[0].int()) }, count: row.vals[1].int() }
	}
	result := domain.StatsSummary{
		total:                      total
		completed:                  completed
		pending:                    total - completed
		overdue:                    v[2].int()
		completion_rate:            if total > 0 { f64(completed) * 100 / f64(total) } else { 0 }
		average_completion_seconds: i64(v[3].f64())
		streak:                     stats.streak(days.map(it.vals[0].i64()), now)
		week:                       week
		categories:                 categories
		priorities:                 priorities
	}
	s.db.exec('COMMIT')!
	return result
}

pub fn (s &Store) snapshot(now i64) ! {
	s.ensure_open()!
	if now <= 0 { return error('snapshot requires a positive timestamp') }
	s.db.exec_param('INSERT INTO daily_snapshots(day_start, total, completed) SELECT ?, count(*), coalesce(sum(status = 2), 0) FROM tasks WHERE archived_at = 0 ON CONFLICT(day_start) DO UPDATE SET total = excluded.total, completed = excluded.completed', stats.day_start(now).str())!
}
