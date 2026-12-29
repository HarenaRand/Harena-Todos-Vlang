module todos

pub enum Status {
	todo
	in_progress
	done
}

pub enum Priority {
	low
	normal
	high
	urgent
}

pub struct Project {
pub:
	id          i64
	name        string
	description string
}

pub struct Task {
pub:
	id           i64
	title        string
	description  string
	project_id   i64
	parent_id    i64
	status       Status
	priority     Priority
	due_at       i64
	created_at   i64
	updated_at   i64
	completed_at i64
}

// Zero IDs mean no project/parent; zero due_at means no deadline.
// All timestamps are UTC Unix seconds. A TaskInput replaces all editable fields.
@[params]
pub struct TaskInput {
pub:
	title       string
	description string
	project_id  i64
	parent_id   i64
	status      Status   = .todo
	priority    Priority = .normal
	due_at      i64
}

@[params]
pub struct TaskFilter {
pub:
	project_id ?i64
	parent_id  ?i64
	status     ?Status
	priority   ?Priority
	query      string
	tag        string
	overdue_at i64
	limit      int = 100
	offset     int
}
