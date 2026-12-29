module storage

import json2
import time
import src.domain

pub fn (s &Store) export_json() !string {
	s.ensure_open()!
	s.db.exec('BEGIN')!
	defer { s.db.exec('ROLLBACK') or {} }
	rows := s.db.exec('SELECT * FROM tasks ORDER BY id')!
	tags := s.db.exec('SELECT task_id, tag FROM task_tags ORDER BY task_id, tag')!
	snapshots := s.db.exec('SELECT day_start, total, completed FROM daily_snapshots ORDER BY day_start')!
	backup := domain.Backup{
		exported_at: time.now().unix()
		projects:    s.projects()!
		categories:  s.categories()!
		tasks:       rows.map(task_from_row(it))
		tags:        tags.map(domain.TaskTag{ task_id: it.vals[0].i64(), tag: it.vals[1] })
		snapshots:   snapshots.map(domain.DailySnapshot{ day_start: it.vals[0].i64(), total: it.vals[1].int(), completed: it.vals[2].int() })
	}
	s.db.exec('COMMIT')!
	return json2.encode(backup, prettify: true)
}

// Import restores into an empty database only, preserving IDs and timestamps.
// Parent tasks are restored first; invalid cycles/references abort the whole import.
pub fn (s &Store) import_json(data string) ! {
	s.ensure_open()!
	backup := json2.decode[domain.Backup](data)!
	if backup.version != 1 { return error('unsupported backup version') }
	s.db.exec('BEGIN IMMEDIATE')!
	defer { s.db.exec('ROLLBACK') or {} }
	if s.db.q_int('SELECT (SELECT count(*) FROM tasks) + (SELECT count(*) FROM categories) + (SELECT count(*) FROM projects) + (SELECT count(*) FROM daily_snapshots) + (SELECT count(*) FROM tags)')! != 0 {
		return error('import requires an empty database')
	}
	for p in backup.projects {
		if p.id <= 0 || p.name.trim_space() == '' { return error('invalid project in backup') }
		s.db.exec_param_many('INSERT INTO projects(id, name, description) VALUES (?, ?, ?)', [
			p.id.str(),
			p.name,
			p.description,
		])!
	}
	for c in backup.categories {
		validate_category(name: c.name, icon: c.icon, color: c.color, quota: c.quota)!
		if c.id <= 0 { return error('invalid category ID') }
		s.db.exec_param_many('INSERT INTO categories(id, name, icon, color, quota) VALUES (?, ?, ?, ?, ?)', [
			c.id.str(),
			c.name,
			c.icon,
			c.color,
			c.quota.str(),
		])!
	}
	mut remaining := backup.tasks.clone()
	mut restored := map[i64]bool{}
	for remaining.len > 0 {
		mut pending := []domain.Task{}
		for task in remaining {
			if task.parent_id > 0 && !restored[task.parent_id] {
				pending << task
				continue
			}
			if task.id <= 0 || task.created_at <= 0 || task.updated_at < task.created_at || task.archived_at < 0 || (task.status == .done && task.completed_at < task.created_at) || (task.status != .done && task.completed_at != 0) {
				return error('invalid task timestamps or ID')
			}
			// Temporarily omit quotas; verify final active counts after restoration.
			s.validate_backup_task(task)!
			s.db.exec_param_many("INSERT INTO tasks(id, title, notes, project_id, parent_id, status, priority, due_at, created_at, updated_at, completed_at, category_id, manual_order, archived_at) VALUES (?, ?, ?, nullif(?, '0'), nullif(?, '0'), ?, ?, ?, ?, ?, ?, nullif(?, '0'), ?, ?)", [
				task.id.str(),
				task.title,
				task.notes,
				task.project_id.str(),
				task.parent_id.str(),
				int(task.status).str(),
				int(task.priority).str(),
				task.due_at.str(),
				task.created_at.str(),
				task.updated_at.str(),
				task.completed_at.str(),
				task.category_id.str(),
				task.manual_order.str(),
				task.archived_at.str(),
			])!
			restored[task.id] = true
		}
		if pending.len == remaining.len {
			return error('backup contains missing parents or cycles')
		}
		remaining = pending.clone()
	}
	for category in backup.categories {
		if category.quota > 0 && s.category_load(category.id, 0)! > category.quota {
			return error('backup exceeds a category quota')
		}
	}
	for tag in backup.tags {
		if tag.tag.trim_space() == '' || tag.tag != tag.tag.trim_space().to_lower() {
			return error('invalid tag in backup')
		}
		s.db.exec_param('INSERT OR IGNORE INTO tags(name) VALUES (?)', tag.tag)!
		s.db.exec_param_many('INSERT INTO task_tags(task_id, tag) VALUES (?, ?)', [
			tag.task_id.str(),
			tag.tag,
		])!
	}
	for snapshot in backup.snapshots {
		if snapshot.day_start < 0 || snapshot.day_start % 86400 != 0 {
			return error('invalid snapshot date')
		}
		s.db.exec_param_many('INSERT INTO daily_snapshots(day_start, total, completed) VALUES (?, ?, ?)', [
			snapshot.day_start.str(),
			snapshot.total.str(),
			snapshot.completed.str(),
		])!
	}
	s.db.exec('COMMIT')!
}

fn (s &Store) validate_backup_task(task domain.Task) ! {
	if task.title.trim_space() == '' || task.due_at < 0 || task.project_id < 0 || task.parent_id < 0 || task.category_id < 0 {
		return error('invalid task in backup')
	}
	if task.parent_id > 0 && s.task(task.parent_id)!.project_id != task.project_id {
		return error('parent and child must share a project')
	}
}
