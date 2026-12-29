module domain

pub struct TaskTag {
pub:
	task_id i64
	tag     string
}

pub struct Backup {
pub:
	version     int = 1
	exported_at i64
	projects    []Project
	categories  []Category
	tasks       []Task
	tags        []TaskTag
	snapshots   []DailySnapshot
}
