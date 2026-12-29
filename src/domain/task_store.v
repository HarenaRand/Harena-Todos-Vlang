module domain

// UI/controllers depend on this contract; SQLite remains an implementation detail.
pub interface TaskStore {
	create_task(input TaskInput) !Task
	task(id i64) !Task
	tasks(filter TaskFilter) ![]Task
	update_task(id i64, input TaskInput) !Task
	delete_task(id i64) !
	set_archived(id i64, archived bool) !
	create_category(input CategoryInput) !Category
	categories() ![]Category
	update_category(id i64, input CategoryInput) !Category
	delete_category(id i64) !
	add_tag(task_id i64, name string) !
	tags(task_id i64) ![]string
	remove_tag(task_id i64, name string) !
	analytics(now i64) !StatsSummary
	snapshot(now i64) !
	export_json() !string
	import_json(data string) !
}
