module storage

import os
import rand
import json2
import time
import db.sqlite
import src.domain

fn test_categories_quotas_archive_and_reopen() ! {
	mut s := open(':memory:')!
	defer { s.close() or {} }
	category := s.create_category(name: 'Work', color: '#123abc', icon: 'code', quota: 1)!
	first := s.create_task(title: 'First', category_id: category.id, priority: .p1)!
	if _ := s.create_task(title: 'Over quota', category_id: category.id) {
		assert false
	}
	s.set_archived(first.id, true)!
	assert s.tasks()!.len == 0
	assert s.tasks(view: .archive)![0].id == first.id
	second := s.create_task(title: 'Second', category_id: category.id)!
	if _ := s.set_archived(first.id, false) {
		assert false
	}
	s.update_task(second.id, domain.TaskInput{ ...second.input(), status: .done })!
	s.set_archived(first.id, false)!
	assert s.tasks()!.len == 2
	if _ := s.delete_category(category.id) {
		assert false
	}
	s.update_category(category.id, name: 'Renamed', color: '#ffeedd', quota: 0)!
	assert s.categories()![0].name == 'Renamed'
	if _ := s.create_category(name: 'Bad color', color: '#oopsxx') {
		assert false
	}
	if _ := s.create_category(name: 'Bad quota', quota: -1) {
		assert false
	}
	if _ := s.create_task(title: 'Missing', category_id: 999) {
		assert false
	}
	s.delete_task(first.id)!
	s.delete_task(second.id)!
	s.delete_category(category.id)!
	assert s.categories()!.len == 0
}

fn test_quick_views_and_multicriteria_sorting() ! {
	mut s := open(':memory:')!
	defer { s.close() or {} }
	day := i64(1700006400)
	a := s.create_task(title: 'Zeta', priority: .p1, due_at: day + 100, manual_order: 30)!
	b := s.create_task(title: 'Alpha', priority: .p1, due_at: day + 50, manual_order: 20)!
	c := s.create_task(title: 'Tomorrow', priority: .p4, due_at: day + 86400, manual_order: 10)!
	s.create_task(title: 'Anytime', status: .in_progress)!
	s.create_task(title: 'Done', status: .done, due_at: day - 10)!
	s.create_task(title: 'Overdue', due_at: day - 100)!
	assert s.tasks(view: .today, day_start: day, now: day + 200)!.map(it.id) == [b.id, a.id]
	assert s.tasks(view: .upcoming, day_start: day, now: day + 200)![0].id == c.id
	assert s.tasks(view: .anytime)![0].title == 'Anytime'
	assert s.tasks(view: .overdue, now: day + 60)!.len == 2
	assert s.tasks(view: .completed)!.len == 1
	assert s.tasks(view: .inbox)!.len == 5
	assert s.tasks(sort: .priority)![0].id == b.id
	assert s.tasks(sort: .title)![0].title == 'Alpha'
	assert s.tasks(sort: .due_date)![0].title == 'Overdue'
}

fn test_json_roundtrip_and_atomic_rejection() ! {
	mut source := open(':memory:')!
	defer { source.close() or {} }
	category := source.create_category(name: 'Portable', quota: 2)!
	root := source.create_task(
		title:       'Root'
		notes:       '**Markdown**\nÉchéance'
		category_id: category.id
	)!
	child := source.create_task(
		title:       'Child'
		parent_id:   root.id
		category_id: category.id
		priority:    .p4
	)!
	source.add_tag(child.id, 'travel')!
	source.set_archived(child.id, true)!
	source.snapshot(time.now().unix())!
	data := source.export_json()!
	mut target := open(':memory:')!
	defer { target.close() or {} }
	target.import_json(data)!
	assert target.task(root.id)! == source.task(root.id)!
	assert target.task(child.id)! == source.task(child.id)!
	assert target.tags(child.id)! == ['travel']
	assert target.categories()! == source.categories()!
	assert target.db.q_int('SELECT count(*) FROM daily_snapshots')! == 1
	if _ := target.import_json(data) {
		assert false
	}
	mut invalid := open(':memory:')!
	defer { invalid.close() or {} }
	backup := json2.decode[domain.Backup](data)!
	bad := domain.Backup{ ...backup, tags: [domain.TaskTag{ task_id: 999, tag: 'missing' }] }
	if _ := invalid.import_json(json2.encode(bad)) {
		assert false
	}
	assert invalid.tasks(include_archived: true)!.len == 0
	assert invalid.categories()!.len == 0
	invalid.import_json(data)!
	assert invalid.tasks(include_archived: true)!.len == 2
}

fn test_analytics_utc_buckets_streak_and_snapshot() ! {
	mut s := open(':memory:')!
	defer { s.close() or {} }
	day := i64(1700006400)
	category := s.create_category(name: 'Stats')!
	for i in 0 .. 3 {
		task := s.create_task(title: 'Done ${i}', category_id: category.id, status: .done)!
		s.db.exec_param_many('UPDATE tasks SET created_at = ?, completed_at = ? WHERE id = ?', [
			(day - 4 * 86400).str(),
			(day - i64(i) * 86400 + 100).str(),
			task.id.str(),
		])!
	}
	s.create_task(title: 'Late', due_at: day - 100, priority: .p1)!
	s.create_task(title: 'Future', due_at: day + 86400)!
	result := s.analytics(day + 1000)!
	assert result.total == 5
	assert result.completed == 3
	assert result.pending == 2
	assert result.overdue == 1
	assert result.completion_rate == 60.0
	assert result.streak == 3
	assert result.week.len == 7
	assert result.week[6].completed == 1
	assert result.categories.len == 2
	assert result.priorities[0].priority == .p1
	s.snapshot(day + 1000)!
	s.snapshot(day + 2000)!
	assert s.db.q_int('SELECT count(*) FROM daily_snapshots')! == 1
}

fn test_v1_migration_preserves_ids_relations_tags_and_priorities() ! {
	path := os.join_path(os.temp_dir(), 'harena-v1-${rand.uuid_v4()}.db')
	defer { os.rm(path) or {} }
	mut db := sqlite.connect(path)!
	for statement in [
		'CREATE TABLE projects(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, description TEXT NOT NULL)',
		'CREATE TABLE tasks(id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, description TEXT NOT NULL, project_id INTEGER REFERENCES projects(id), parent_id INTEGER REFERENCES tasks(id) ON DELETE CASCADE, status INTEGER NOT NULL, priority INTEGER NOT NULL CHECK(priority BETWEEN 0 AND 3), due_at INTEGER NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, completed_at INTEGER NOT NULL)',
		'CREATE TABLE tags(name TEXT PRIMARY KEY)',
		'CREATE TABLE task_tags(task_id INTEGER REFERENCES tasks(id) ON DELETE CASCADE, tag TEXT REFERENCES tags(name), PRIMARY KEY(task_id, tag))',
		"INSERT INTO projects VALUES (7, 'Legacy', 'Preserved')",
		"INSERT INTO tasks VALUES (10, 'Low', '**notes**', 7, NULL, 0, 0, 0, 100, 100, 0)",
		"INSERT INTO tasks VALUES (11, 'Urgent', '', 7, 10, 0, 3, 0, 100, 100, 0)",
		"INSERT INTO tags VALUES ('legacy')",
		"INSERT INTO task_tags VALUES (11, 'legacy')",
		'PRAGMA user_version = 1',
	] {
		db.exec(statement)!
	}
	db.close()!
	mut migrated := open(path)!
	defer { migrated.close() or {} }
	assert migrated.task(10)!.priority == .p4
	assert migrated.task(11)!.priority == .p1
	assert migrated.task(10)!.notes == '**notes**'
	assert migrated.task(11)!.parent_id == 10
	assert migrated.tags(11)! == ['legacy']
	assert migrated.projects()![0].id == 7
	assert migrated.db.q_int('PRAGMA user_version')! == 2
	assert migrated.db.exec('PRAGMA foreign_key_check')!.len == 0
	migrated.delete_task(10)!
	assert migrated.tasks()!.len == 0
	assert migrated.db.q_int('SELECT count(*) FROM task_tags')! == 0
}
