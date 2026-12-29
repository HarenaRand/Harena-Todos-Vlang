module storage

const task_table = 'CREATE TABLE tasks_next (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL CHECK(length(trim(title)) > 0), notes TEXT NOT NULL, project_id INTEGER REFERENCES projects(id) ON DELETE RESTRICT, parent_id INTEGER REFERENCES tasks_next(id) ON DELETE CASCADE, status INTEGER NOT NULL CHECK(status BETWEEN 0 AND 2), priority INTEGER NOT NULL CHECK(priority BETWEEN 1 AND 4), due_at INTEGER NOT NULL CHECK(due_at >= 0), created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, completed_at INTEGER NOT NULL, category_id INTEGER REFERENCES categories(id) ON DELETE RESTRICT, manual_order INTEGER NOT NULL DEFAULT 0, archived_at INTEGER NOT NULL DEFAULT 0, CHECK(parent_id IS NULL OR parent_id != id))'

fn (mut s Store) initialize() ! {
	if s.db.busy_timeout(5000) != 0 { return error('cannot configure busy timeout') }
	// Foreign keys must be disabled outside the transaction when rebuilding v1.
	s.db.exec('PRAGMA foreign_keys = OFF')!
	defer { s.db.exec('PRAGMA foreign_keys = ON') or {} }
	s.db.exec('BEGIN IMMEDIATE')!
	defer { s.db.exec('ROLLBACK') or {} }
	version := s.db.q_int('PRAGMA user_version')!
	if version > 2 { return error('database schema is newer than this application') }
	if version == 0 {
		s.db.exec("CREATE TABLE projects (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL CHECK(length(trim(name)) > 0), description TEXT NOT NULL DEFAULT '')")!
		s.db.exec('CREATE TABLE tags (name TEXT PRIMARY KEY CHECK(length(trim(name)) > 0))')!
		s.db.exec('CREATE TABLE task_tags (task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE, tag TEXT NOT NULL REFERENCES tags(name) ON DELETE CASCADE, PRIMARY KEY(task_id, tag))')!
	}
	if version < 2 {
		s.db.exec('CREATE TABLE categories (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL CHECK(length(trim(name)) > 0), icon TEXT NOT NULL, color TEXT NOT NULL, quota INTEGER NOT NULL DEFAULT 0 CHECK(quota >= 0))')!
		s.db.exec(task_table)!
		if version == 1 {
			s.db.exec('INSERT INTO tasks_next(id, title, notes, project_id, parent_id, status, priority, due_at, created_at, updated_at, completed_at, manual_order) SELECT id, title, description, project_id, parent_id, status, 4 - priority, due_at, created_at, updated_at, completed_at, id FROM tasks')!
			s.db.exec('DROP TABLE tasks')!
		}
		s.db.exec('ALTER TABLE tasks_next RENAME TO tasks')!
		for statement in [
			'CREATE INDEX tasks_project_idx ON tasks(project_id)',
			'CREATE INDEX tasks_parent_idx ON tasks(parent_id)',
			'CREATE INDEX tasks_category_idx ON tasks(category_id)',
			'CREATE INDEX tasks_priority_idx ON tasks(priority, due_at)',
			'CREATE INDEX tasks_status_due_idx ON tasks(status, due_at)',
			'CREATE INDEX tasks_completed_idx ON tasks(completed_at)',
			'CREATE INDEX IF NOT EXISTS task_tags_tag_idx ON task_tags(tag)',
			'CREATE TABLE daily_snapshots (day_start INTEGER PRIMARY KEY, total INTEGER NOT NULL CHECK(total >= 0), completed INTEGER NOT NULL CHECK(completed >= 0 AND completed <= total))',
			'PRAGMA user_version = 2',
		] {
			s.db.exec(statement)!
		}
	}
	if s.db.exec('PRAGMA foreign_key_check')!.len > 0 {
		return error('database has broken foreign key references')
	}
	s.db.exec('COMMIT')!
}
