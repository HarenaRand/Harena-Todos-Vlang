module main

import src.storage
import src.domain

fn main() {
	demo() or {
		eprintln(err)
		exit(1)
	}
}

fn demo() ! {
	mut store := storage.open(':memory:')!
	defer { store.close() or {} }
	project := store.create_project('Harena', 'Core development')!
	task := store.create_task(title: 'Build the core', project_id: project.id, priority: .p2)!
	store.add_tag(task.id, 'development')!
	store.update_task(task.id,
		title:      task.title
		project_id: project.id
		status:     .done
		priority:   task.priority
	)!
	for completed in store.tasks(status: domain.Status.done)! {
		println('${completed.id}: ${completed.title} [${completed.status}]')
	}
}
