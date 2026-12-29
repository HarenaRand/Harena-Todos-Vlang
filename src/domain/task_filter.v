module domain

pub enum TaskSort {
	manual
	priority
	due_date
	title
}

pub enum QuickView {
	all
	inbox
	today
	upcoming
	overdue
	anytime
	completed
	archive
}

@[params]
pub struct TaskFilter {
pub:
	project_id  ?i64
	parent_id   ?i64
	category_id ?i64
	status      ?Status
	priority    ?Priority
	query       string
	tag         string
	overdue_at  i64
	view        QuickView = .all
	// UTC boundaries by default; desktop supplies local-day boundaries.
	day_start        i64
	day_end          i64
	now              i64
	sort             TaskSort = .manual
	include_archived bool
	limit            int = 100
	offset           int
}
