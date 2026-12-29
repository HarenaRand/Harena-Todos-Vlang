module todos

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

fn (mut s Store) initialize() ! {
	s.db.exec('PRAGMA foreign_keys = ON')!
	if s.db.busy_timeout(5000) != sqlite.sqlite_ok { return error('cannot configure busy timeout') }
	version := s.db.q_int('PRAGMA user_version')!
	if version > 1 { return error('database schema is newer than this application') }
	if version == 1 { return }
	s.db.exec('BEGIN IMMEDIATE')!
	defer { s.db.exec('ROLLBACK') or {} }
	// Another connection may have initialized the file while this one waited.
	locked_version := s.db.q_int('PRAGMA user_version')!
	if locked_version > 1 { return error('database schema is newer than this application') }
	if locked_version == 0 {
		s.create_schema()!
	}
	s.db.exec('COMMIT')!
}

fn (s &Store) create_schema() ! {
	// Each statement is separate: sqlite.exec executes one prepared statement.
	for statement in [
		"CREATE TABLE projects (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL CHECK(length(trim(name)) > 0), description TEXT NOT NULL DEFAULT '')",
		'CREATE TABLE tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL CHECK(length(trim(title)) > 0), description TEXT NOT NULL, project_id INTEGER REFERENCES projects(id) ON DELETE RESTRICT, parent_id INTEGER REFERENCES tasks(id) ON DELETE CASCADE, status INTEGER NOT NULL CHECK(status BETWEEN 0 AND 2), priority INTEGER NOT NULL CHECK(priority BETWEEN 0 AND 3), due_at INTEGER NOT NULL CHECK(due_at >= 0), created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, completed_at INTEGER NOT NULL, CHECK(parent_id IS NULL OR parent_id != id))',
		'CREATE TABLE tags (name TEXT PRIMARY KEY CHECK(length(trim(name)) > 0))',
		'CREATE TABLE task_tags (task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE, tag TEXT NOT NULL REFERENCES tags(name) ON DELETE CASCADE, PRIMARY KEY(task_id, tag))',
		'CREATE INDEX tasks_project_idx ON tasks(project_id)',
		'CREATE INDEX tasks_parent_idx ON tasks(parent_id)',
		'CREATE INDEX tasks_status_due_idx ON tasks(status, due_at)',
		'CREATE INDEX task_tags_tag_idx ON task_tags(tag)',
		'PRAGMA user_version = 1',
	] {
		s.db.exec(statement)!
	}
}

pub fn (s &Store) create_project(name string, description string) !Project {
	s.ensure_open()!
	clean := name.trim_space()
	if clean == '' { return error('project name is required') }
	s.db.exec_param_many('INSERT INTO projects(name, description) VALUES (?, ?)', [
		clean,
		description,
	])!
	return Project{ id: s.db.last_insert_rowid(), name: clean, description: description }
}

pub fn (s &Store) projects() ![]Project {
	s.ensure_open()!
	rows := s.db.exec('SELECT id, name, description FROM projects ORDER BY id')!
	return rows.map(Project{ id: it.vals[0].i64(), name: it.vals[1], description: it.vals[2] })
}

pub fn (s &Store) update_project(id i64, name string, description string) ! {
	s.ensure_open()!
	if name.trim_space() == '' { return error('project name is required') }
	s.db.exec_param_many('UPDATE projects SET name = ?, description = ? WHERE id = ?', [
		name.trim_space(),
		description,
		id.str(),
	])!
	if s.db.get_affected_rows_count() == 0 { return error('project not found') }
}

// A non-empty project cannot be deleted; move/delete its tasks first.
pub fn (s &Store) delete_project(id i64) ! {
	s.ensure_open()!
	s.db.exec_param('DELETE FROM projects WHERE id = ?', id.str())!
	if s.db.get_affected_rows_count() == 0 { return error('project not found') }
}

fn (s &Store) validate_input(input TaskInput, id i64) ! {
	if input.title.trim_space() == '' { return error('task title is required') }
	if input.project_id < 0 || input.parent_id < 0 || input.due_at < 0 {
		return error('IDs and deadline cannot be negative')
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

pub fn (s &Store) create_task(input TaskInput) !Task {
	s.ensure_open()!
	s.db.exec('BEGIN IMMEDIATE')!
	defer { s.db.exec('ROLLBACK') or {} }
	s.validate_input(input, 0)!
	now := time.now().unix()
	completed := if input.status == .done { now } else { i64(0) }
	s.db.exec_param_many("INSERT INTO tasks(title, description, project_id, parent_id, status, priority, due_at, created_at, updated_at, completed_at) VALUES (?, ?, nullif(?, '0'), nullif(?, '0'), ?, ?, ?, ?, ?, ?)", [
		input.title.trim_space(),
		input.description,
		input.project_id.str(),
		input.parent_id.str(),
		int(input.status).str(),
		int(input.priority).str(),
		input.due_at.str(),
		now.str(),
		now.str(),
		completed.str(),
	])!
	task := s.task(s.db.last_insert_rowid())!
	s.db.exec('COMMIT')!
	return task
}

pub fn (s &Store) task(id i64) !Task {
	s.ensure_open()!
	rows := s.db.exec_param('SELECT * FROM tasks WHERE id = ?', id.str())!
	if rows.len == 0 { return error('task not found') }
	return task_from_row(rows[0])
}

fn task_from_row(row sqlite.Row) Task {
	v := row.vals
	return Task{ id: v[0].i64(), title: v[1], description: v[2], project_id: v[3].i64(), parent_id: v[4].i64(), status: unsafe { Status(v[5].int()) }, priority: unsafe { Priority(v[6].int()) }, due_at: v[7].i64(), created_at: v[8].i64(), updated_at: v[9].i64(), completed_at: v[10].i64() }
}

pub fn (s &Store) update_task(id i64, input TaskInput) !Task {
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
	s.db.exec_param_many("UPDATE tasks SET title = ?, description = ?, project_id = nullif(?, '0'), parent_id = nullif(?, '0'), status = ?, priority = ?, due_at = ?, updated_at = ?, completed_at = ? WHERE id = ?", [
		input.title.trim_space(),
		input.description,
		input.project_id.str(),
		input.parent_id.str(),
		int(input.status).str(),
		int(input.priority).str(),
		input.due_at.str(),
		now.str(),
		completed.str(),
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
