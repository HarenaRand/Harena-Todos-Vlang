module main

import todos

fn main() {
	demo() or {
		eprintln(err)
		exit(1)
	}
}

fn demo() ! {
	mut store := todos.open(':memory:')!
	defer { store.close() or {} }
	project := store.create_project('Harena', 'Core development')!
	task := store.create_task(title: 'Build the core', project_id: project.id, priority: .high)!
	store.add_tag(task.id, 'development')!
	store.update_task(task.id,
		title:      task.title
		project_id: project.id
		status:     .done
		priority:   task.priority
	)!
	for completed in store.tasks(status: todos.Status.done)! {
		println('${completed.id}: ${completed.title} [${completed.status}]')
	}
}
