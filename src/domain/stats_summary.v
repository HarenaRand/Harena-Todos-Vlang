module domain

pub struct DayCount {
pub:
	day_start i64
	completed int
}

pub struct CategoryCount {
pub:
	id    i64
	name  string
	color string
	count int
}

pub struct PriorityCount {
pub:
	priority Priority
	count    int
}

pub struct StatsSummary {
pub:
	total                      int
	completed                  int
	pending                    int
	overdue                    int
	completion_rate            f64
	streak                     int
	average_completion_seconds i64
	week                       []DayCount
	categories                 []CategoryCount
	priorities                 []PriorityCount
}
