module todos

pub fn (s &Store) tasks(filter TaskFilter) ![]Task {
	s.ensure_open()!
	if filter.limit < 1 || filter.limit > 1000 || filter.offset < 0 || filter.overdue_at < 0 {
		return error('limit must be 1..1000; offset and overdue_at must be nonnegative')
	}
	mut clauses := ['1 = 1']
	mut params := []string{}
	if id := filter.project_id {
		if id < 0 { return error('project ID cannot be negative') }
		clauses << 'coalesce(project_id, 0) = CAST(? AS INTEGER)'
		params << id.str()
	}
	if id := filter.parent_id {
		if id < 0 { return error('parent ID cannot be negative') }
		clauses << 'coalesce(parent_id, 0) = CAST(? AS INTEGER)'
		params << id.str()
	}
	if status := filter.status {
		clauses << 'status = ?'
		params << int(status).str()
	}
	if priority := filter.priority {
		clauses << 'priority = ?'
		params << int(priority).str()
	}
	if filter.query != '' {
		// instr deliberately treats %, _ and quotes as literal characters.
		clauses << '(instr(lower(title), lower(?)) > 0 OR instr(lower(description), lower(?)) > 0)'
		params << filter.query
		params << filter.query
	}
	if filter.tag != '' {
		clauses << 'EXISTS (SELECT 1 FROM task_tags tt WHERE tt.task_id = tasks.id AND tt.tag = ?)'
		params << filter.tag.trim_space().to_lower()
	}
	if filter.overdue_at > 0 {
		clauses << 'due_at > 0 AND due_at < ? AND status != 2'
		params << filter.overdue_at.str()
	}
	params << filter.limit.str()
	params << filter.offset.str()
	rows := s.db.exec_param_many('SELECT tasks.* FROM tasks WHERE ' + clauses.join(' AND ') + ' ORDER BY id LIMIT ? OFFSET ?', params)!
	return rows.map(task_from_row(it))
}

pub fn (s &Store) add_tag(task_id i64, name string) ! {
	s.ensure_open()!
	tag := name.trim_space().to_lower()
	if tag == '' { return error('tag name is required') }
	s.db.exec('BEGIN IMMEDIATE')!
	defer { s.db.exec('ROLLBACK') or {} }
	s.task(task_id)!
	s.db.exec_param('INSERT OR IGNORE INTO tags(name) VALUES (?)', tag)!
	s.db.exec_param_many('INSERT OR IGNORE INTO task_tags(task_id, tag) VALUES (?, ?)', [
		task_id.str(),
		tag,
	])!
	s.db.exec('COMMIT')!
}

pub fn (s &Store) tags(task_id i64) ![]string {
	s.task(task_id)!
	rows := s.db.exec_param('SELECT tag FROM task_tags WHERE task_id = ? ORDER BY tag', task_id.str())!
	return rows.map(it.vals[0])
}

pub fn (s &Store) remove_tag(task_id i64, name string) ! {
	s.task(task_id)!
	s.db.exec_param_many('DELETE FROM task_tags WHERE task_id = ? AND tag = ?', [
		task_id.str(),
		name.trim_space().to_lower(),
	])!
}
