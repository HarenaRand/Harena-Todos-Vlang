module storage

import src.domain

pub fn (s &Store) create_project(name string, description string) !domain.Project {
	s.ensure_open()!
	clean := name.trim_space()
	if clean == '' { return error('project name is required') }
	s.db.exec_param_many('INSERT INTO projects(name, description) VALUES (?, ?)', [
		clean,
		description,
	])!
	return domain.Project{ id: s.db.last_insert_rowid(), name: clean, description: description }
}

pub fn (s &Store) projects() ![]domain.Project {
	s.ensure_open()!
	rows := s.db.exec('SELECT id, name, description FROM projects ORDER BY id')!
	return rows.map(domain.Project{ id: it.vals[0].i64(), name: it.vals[1], description: it.vals[2] })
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
