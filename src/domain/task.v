module domain

// Timestamps are Unix seconds. Zero IDs/deadlines mean no relationship/deadline.
pub struct Task {
pub:
	id           i64
	title        string
	notes        string
	project_id   i64
	parent_id    i64
	status       Status
	priority     Priority = .p3
	due_at       i64
	created_at   i64
	updated_at   i64
	completed_at i64
	category_id  i64
	manual_order i64
	archived_at  i64
}

// Complete replacement of editable fields. Notes contain plain Markdown source.
@[params]
pub struct TaskInput {
pub:
	title        string
	notes        string
	project_id   i64
	parent_id    i64
	status       Status   = .todo
	priority     Priority = .p3
	due_at       i64
	category_id  i64
	manual_order i64
}

pub fn (task Task) input() TaskInput {
	return TaskInput{
		title:        task.title
		notes:        task.notes
		project_id:   task.project_id
		parent_id:    task.parent_id
		status:       task.status
		priority:     task.priority
		due_at:       task.due_at
		category_id:  task.category_id
		manual_order: task.manual_order
	}
}
