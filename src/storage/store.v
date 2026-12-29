module storage

import src.domain
import db.sqlite
import time

// Store owns one connection. Use a separate Store per thread and close it once.
pub struct Store {
mut:
	db     sqlite.DB
	closed bool
}

pub fn open(path string) !Store {
	if path.trim_space() == '' { return error('database path is required') }
	mut db := sqlite.connect(path)!
	mut store := Store{ db: db }
	store.initialize() or {
		db.close() or {}
		return err
	}
	return store
}

pub fn (mut s Store) close() ! {
	if s.closed { return }
	s.db.close()!
	s.closed = true
}

fn (s &Store) ensure_open() ! {
	if s.closed { return error('store is closed') }
}

fn (s &Store) validate_input(input domain.TaskInput, id i64) ! {
	if input.title.trim_space() == '' { return error('task title is required') }
	if input.project_id < 0 || input.parent_id < 0 || input.due_at < 0 {
		return error('IDs and deadline cannot be negative')
	}
	if input.category_id < 0 { return error('category ID cannot be negative') }
	if input.category_id > 0 {
		category := s.category(input.category_id)!
		archived := if id > 0 { s.task(id)!.archived_at > 0 } else { false }
		if input.status != .done && !archived && category.quota > 0 && s.category_load(category.id, id)! >= category.quota {
			return error('category quota reached')
		}
	}
	if input.project_id > 0 {
		rows := s.db.exec_param('SELECT id FROM projects WHERE id = ?', input.project_id.str())!
		if rows.len == 0 { return error('project not found') }
	}
	if input.parent_id > 0 {
		parent := s.task(input.parent_id)!
		if parent.project_id != input.project_id {
			return error('parent and child must belong to the same project')
		}
		rows := s.db.exec_param_many('WITH RECURSIVE ancestors(id, parent_id) AS (SELECT id, parent_id FROM tasks WHERE id = ? UNION SELECT t.id, t.parent_id FROM tasks t JOIN ancestors a ON t.id = a.parent_id) SELECT id FROM ancestors WHERE id = ?', [
			input.parent_id.str(),
			id.str(),
		])!
		if rows.len > 0 { return error('a task hierarchy cannot contain a cycle') }
	}
	if id > 0 {
		rows := s.db.exec_param_many('SELECT id FROM tasks WHERE parent_id = ? AND coalesce(project_id, 0) != CAST(? AS INTEGER)', [
			id.str(),
			input.project_id.str(),
		])!
		if rows.len > 0 { return error('move child tasks before changing the project') }
	}
}

pub fn (s &Store) create_task(input domain.TaskInput) !domain.Task {
	s.ensure_open()!
	s.db.exec('BEGIN IMMEDIATE')!
	defer { s.db.exec('ROLLBACK') or {} }
	s.validate_input(input, 0)!
	now := time.now().unix()
	completed := if input.status == .done { now } else { i64(0) }
	s.db.exec_param_many("INSERT INTO tasks(title, notes, project_id, parent_id, status, priority, due_at, created_at, updated_at, completed_at, category_id, manual_order, archived_at) VALUES (?, ?, nullif(?, '0'), nullif(?, '0'), ?, ?, ?, ?, ?, ?, nullif(?, '0'), ?, 0)", [
		input.title.trim_space(),
		input.notes,
		input.project_id.str(),
		input.parent_id.str(),
		int(input.status).str(),
		int(input.priority).str(),
		input.due_at.str(),
		now.str(),
		now.str(),
		completed.str(),
		input.category_id.str(),
		input.manual_order.str(),
	])!
	task := s.task(s.db.last_insert_rowid())!
	s.db.exec('COMMIT')!
	return task
}

pub fn (s &Store) task(id i64) !domain.Task {
	s.ensure_open()!
	rows := s.db.exec_param('SELECT * FROM tasks WHERE id = ?', id.str())!
	if rows.len == 0 { return error('task not found') }
	return task_from_row(rows[0])
}

fn task_from_row(row sqlite.Row) domain.Task {
	v := row.vals
	return domain.Task{ id: v[0].i64(), title: v[1], notes: v[2], project_id: v[3].i64(), parent_id: v[4].i64(), status: unsafe { domain.Status(v[5].int()) }, priority: unsafe { domain.Priority(v[6].int()) }, due_at: v[7].i64(), created_at: v[8].i64(), updated_at: v[9].i64(), completed_at: v[10].i64(), category_id: v[11].i64(), manual_order: v[12].i64(), archived_at: v[13].i64() }
}

pub fn (s &Store) update_task(id i64, input domain.TaskInput) !domain.Task {
	s.ensure_open()!
	s.db.exec('BEGIN IMMEDIATE')!
	defer { s.db.exec('ROLLBACK') or {} }
	old := s.task(id)!
	s.validate_input(input, id)!
	now := time.now().unix()
	completed := if input.status != .done {
		i64(0)
	} else if old.status == .done {
		old.completed_at
	} else {
		now
	}
	s.db.exec_param_many("UPDATE tasks SET title = ?, notes = ?, project_id = nullif(?, '0'), parent_id = nullif(?, '0'), status = ?, priority = ?, due_at = ?, updated_at = ?, completed_at = ?, category_id = nullif(?, '0'), manual_order = ? WHERE id = ?", [
		input.title.trim_space(),
		input.notes,
		input.project_id.str(),
		input.parent_id.str(),
		int(input.status).str(),
		int(input.priority).str(),
		input.due_at.str(),
		now.str(),
		completed.str(),
		input.category_id.str(),
		input.manual_order.str(),
		id.str(),
	])!
	task := s.task(id)!
	s.db.exec('COMMIT')!
	return task
}

// Deleting a task also deletes its descendants and tag associations.
pub fn (s &Store) delete_task(id i64) ! {
	s.ensure_open()!
	s.db.exec_param('DELETE FROM tasks WHERE id = ?', id.str())!
	if s.db.get_affected_rows_count() == 0 { return error('task not found') }
}
