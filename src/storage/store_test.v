module storage

import src.domain
import os
import rand
import db.sqlite

fn test_task_crud_and_completion() ! {
	mut s := open(':memory:')!
	defer { s.close() or {} }
	project := s.create_project(' Work ', 'Professional tasks')!
	assert project.name == 'Work'
	task := s.create_task(title: ' Ship core ', project_id: project.id, priority: .p2)!
	assert task.title == 'Ship core'
	assert task.created_at > 0
	assert task.completed_at == 0
	done := s.update_task(task.id, title: task.title, project_id: project.id, status: .done)!
	assert done.status == .done
	assert done.completed_at > 0
	again := s.update_task(task.id, title: task.title, project_id: project.id, status: .done)!
	assert again.completed_at == done.completed_at
	reopened := s.update_task(task.id, title: 'Reopened', project_id: project.id)!
	assert reopened.completed_at == 0
	s.delete_task(task.id)!
	if _ := s.task(task.id) {
		assert false, 'deleted task should be missing'
	}
	s.update_project(project.id, 'Home', 'Updated')!
	assert s.projects()![0].name == 'Home'
	s.delete_project(project.id)!
	assert s.projects()!.len == 0
}

fn test_hierarchy_integrity_and_cascade() ! {
	mut s := open(':memory:')!
	defer { s.close() or {} }
	p := s.create_project('Project', '')!
	root := s.create_task(title: 'Root', project_id: p.id)!
	child := s.create_task(title: 'Child', project_id: p.id, parent_id: root.id)!
	leaf := s.create_task(title: 'Leaf', project_id: p.id, parent_id: child.id)!
	s.add_tag(leaf.id, 'nested')!
	updated := s.update_task(root.id, title: 'Root', project_id: p.id, status: .in_progress)!
	assert updated.status == .in_progress
	if _ := s.update_task(root.id, title: 'Cycle', project_id: p.id, parent_id: leaf.id) {
		assert false, 'cycle must fail'
	}
	if _ := s.update_task(root.id, title: 'Self', project_id: p.id, parent_id: root.id) {
		assert false
	}
	if _ := s.create_task(title: 'Wrong project', parent_id: root.id) {
		assert false
	}
	if _ := s.update_task(root.id, title: 'Move') {
		assert false
	}
	if _ := s.delete_project(p.id) {
		assert false, 'non-empty project must be protected'
	}
	assert s.task(root.id)!.title == 'Root'
	s.delete_task(root.id)!
	assert s.tasks()!.len == 0
	assert s.db.q_int('SELECT count(*) FROM task_tags')! == 0
	s.delete_project(p.id)!
}

fn test_filters_tags_and_literal_queries() ! {
	mut s := open(':memory:')!
	defer { s.close() or {} }
	p := s.create_project('P', '')!
	a := s.create_task(title: "100% O'Brien", project_id: p.id, priority: .p1, due_at: 100)!
	s.create_task(title: 'Other', status: .done, due_at: 100)!
	s.create_task(title: 'Future', due_at: 500)!
	s.add_tag(a.id, ' Work ')!
	s.add_tag(a.id, 'work')!
	assert s.tags(a.id)! == ['work']
	assert s.tasks(query: "O'Brien")!.len == 1
	assert s.tasks(query: '%')!.len == 1
	assert s.tasks(query: "' OR 1=1 --")!.len == 0
	assert s.tasks(project_id: p.id, priority: domain.Priority.p1, tag: 'WORK')![0].id == a.id
	assert s.tasks(project_id: i64(0))!.len == 2
	assert s.tasks(status: domain.Status.done)!.len == 1
	assert s.tasks(overdue_at: 200)!.len == 1
	assert s.tasks(limit: 1, offset: 1)![0].title == 'Other'
	s.remove_tag(a.id, 'WORK')!
	assert s.tags(a.id)!.len == 0
	if _ := s.tasks(limit: 0) {
		assert false
	}
	if _ := s.tasks(offset: -1) {
		assert false
	}
}

fn test_validation_missing_records_and_closed_store() ! {
	mut s := open(':memory:')!
	if _ := s.create_task(title: '  ') {
		assert false
	}
	if _ := s.create_project('', '') {
		assert false
	}
	if _ := s.create_task(title: 'bad', due_at: -1) {
		assert false
	}
	if _ := s.create_task(title: 'bad', project_id: 999) {
		assert false
	}
	if _ := s.create_task(title: 'bad', parent_id: 999) {
		assert false
	}
	if _ := s.update_task(999, title: 'missing') {
		assert false
	}
	if _ := s.delete_task(999) {
		assert false
	}
	if _ := s.update_project(999, 'missing', '') {
		assert false
	}
	if _ := s.delete_project(999) {
		assert false
	}
	if _ := s.add_tag(999, 'orphan') {
		assert false
	}
	assert s.db.q_int('SELECT count(*) FROM tags')! == 0
	s.close()!
	s.close()!
	if _ := s.tasks() {
		assert false
	}
	if _ := s.create_task(title: 'closed') {
		assert false
	}
}

fn test_persistence_migration_and_multiple_connections() ! {
	path := os.join_path(os.temp_dir(), 'harena-${rand.uuid_v4()}.db')
	defer { os.rm(path) or {} }
	mut first := open(path)!
	project := first.create_project('Persistent', '')!
	task := first.create_task(title: 'Saved', project_id: project.id)!
	first.add_tag(task.id, 'saved')!
	first.close()!
	mut second := open(path)!
	defer { second.close() or {} }
	assert second.task(task.id)!.title == 'Saved'
	assert second.tags(task.id)! == ['saved']
	assert second.db.q_int('PRAGMA user_version')! == 2
	mut third := open(path)!
	defer { third.close() or {} }
	third.update_task(task.id, title: 'Changed', project_id: project.id)!
	assert second.task(task.id)!.title == 'Changed'
	assert third.db.q_int('PRAGMA foreign_keys')! == 1
}

fn test_reject_future_database_version() ! {
	path := os.join_path(os.temp_dir(), 'harena-future-${rand.uuid_v4()}.db')
	defer { os.rm(path) or {} }
	mut db := sqlite.connect(path)!
	db.exec('PRAGMA user_version = 99')!
	db.close()!
	if mut unexpected := open(path) {
		unexpected.close()!
		assert false, 'future schema should not be opened'
	}
}

fn test_failed_tag_attachment_rolls_back_dictionary_insert() ! {
	mut s := open(':memory:')!
	defer { s.close() or {} }
	task := s.create_task(title: 'Transaction')!
	s.db.exec("CREATE TRIGGER reject_tag BEFORE INSERT ON task_tags BEGIN SELECT RAISE(ABORT, 'simulated failure'); END")!
	if _ := s.add_tag(task.id, 'rollback') {
		assert false
	}
	assert s.db.q_int('SELECT count(*) FROM tags')! == 0
	assert s.tags(task.id)!.len == 0
	s.db.exec('DROP TRIGGER reject_tag')!
	s.add_tag(task.id, 'success')!
	assert s.tags(task.id)! == ['success']
}

fn test_failed_schema_creation_is_atomic() ! {
	path := os.join_path(os.temp_dir(), 'harena-migration-${rand.uuid_v4()}.db')
	defer { os.rm(path) or {} }
	mut db := sqlite.connect(path)!
	defer { db.close() or {} }
	db.exec('CREATE TABLE tags (existing_data TEXT)')!
	if mut unexpected := open(path) {
		unexpected.close()!
		assert false
	}
	assert db.q_int('PRAGMA user_version')! == 0
	assert db.q_int("SELECT count(*) FROM sqlite_master WHERE name IN ('projects', 'tasks')")! == 0
	db.exec('DROP TABLE tags')!
	mut recovered := open(path)!
	recovered.create_task(title: 'Recovered')!
	recovered.close()!
}

fn test_database_constraints_and_parent_filter() ! {
	mut s := open(':memory:')!
	defer { s.close() or {} }
	root := s.create_task(title: 'Root')!
	child := s.create_task(title: 'Child', parent_id: root.id)!
	s.update_task(root.id, title: 'Root updated')!
	assert s.tasks(parent_id: root.id)![0].id == child.id
	assert s.tasks(parent_id: i64(0))![0].id == root.id
	if _ := s.db.exec_param('UPDATE tasks SET project_id = 999 WHERE id = ?', root.id.str()) {
		assert false
	}
	if _ := s.db.exec_param('UPDATE tasks SET status = 99 WHERE id = ?', root.id.str()) {
		assert false
	}
	if _ := s.db.exec_param('UPDATE tasks SET due_at = -1 WHERE id = ?', root.id.str()) {
		assert false
	}
	assert s.task(root.id)!.project_id == 0
}

fn test_writer_contention_does_not_leave_a_transaction_open() ! {
	path := os.join_path(os.temp_dir(), 'harena-lock-${rand.uuid_v4()}.db')
	defer { os.rm(path) or {} }
	mut first := open(path)!
	defer { first.close() or {} }
	mut second := open(path)!
	defer { second.close() or {} }
	assert second.db.busy_timeout(10) == sqlite.sqlite_ok
	first.db.exec('BEGIN IMMEDIATE')!
	if _ := second.create_task(title: 'Blocked') {
		assert false
	}
	first.db.exec('ROLLBACK')!
	saved := second.create_task(title: 'Unblocked')!
	assert first.task(saved.id)!.title == 'Unblocked'
}
