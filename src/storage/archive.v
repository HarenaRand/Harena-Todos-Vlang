module storage

import time

pub fn (s &Store) set_archived(id i64, archived bool) ! {
	s.ensure_open()!
	s.db.exec('BEGIN IMMEDIATE')!
	defer { s.db.exec('ROLLBACK') or {} }
	task := s.task(id)!
	if !archived && task.category_id > 0 && task.status != .done {
		category := s.category(task.category_id)!
		if category.quota > 0 && s.category_load(category.id, id)! >= category.quota {
			return error('category quota reached')
		}
	}
	now := time.now().unix()
	archived_at := if archived {
		if task.archived_at > 0 { task.archived_at } else { now }
	} else {
		i64(0)
	}
	s.db.exec_param_many('UPDATE tasks SET archived_at = ?, updated_at = ? WHERE id = ?', [
		archived_at.str(),
		now.str(),
		id.str(),
	])!
	s.db.exec('COMMIT')!
}
