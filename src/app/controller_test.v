module app

import os
import rand
import json2
import src.storage
import src.domain

fn test_controller_repository_contract_and_automatic_backup() ! {
	path := os.join_path(os.temp_dir(), 'harena-backup-${rand.uuid_v4()}.json')
	defer { os.rm(path) or {} }
	mut store := storage.open(':memory:')!
	defer { store.close() or {} }
	repo := domain.TaskStore(store)
	mut controller := new_controller(repo, path)!
	controller.save_category(0, name: 'Work')!
	task := controller.save(0, title: 'From controller', category_id: controller.categories[0].id)!
	controller.toggle(task.id)!
	assert controller.tasks[0].status == .done
	assert controller.summary.completed == 1
	backup := json2.decode[domain.Backup](os.read_file(path)!)!
	assert backup.tasks.len == 1
	assert backup.tasks[0].status == .done
	controller.archive(task.id, true)!
	assert controller.tasks.len == 0
	controller.view = .archive
	controller.refresh()!
	assert controller.tasks[0].id == task.id
	controller.delete(task.id)!
	assert controller.tasks.len == 0
}

fn test_backup_failure_does_not_report_a_committed_insert_as_failed() ! {
	mut store := storage.open(':memory:')!
	defer { store.close() or {} }
	missing := os.join_path(os.temp_dir(), 'harena-missing-${rand.uuid_v4()}', 'backup.json')
	mut controller := new_controller(store, missing)!
	task := controller.save(0, title: 'Saved despite backup failure')!
	assert controller.selected_id == task.id
	assert store.tasks()!.len == 1
	assert controller.warning.contains('JSON backup failed')
}
