module storage

import src.domain

fn validate_category(input domain.CategoryInput) ! {
	if input.name.trim_space() == '' { return error('category name is required') }
	if input.quota < 0 { return error('quota cannot be negative') }
	if input.color.len != 7 || !input.color.starts_with('#') {
		return error('category color must be #RRGGBB')
	}
	for c in input.color[1..] {
		if !c.is_hex_digit() { return error('category color must be #RRGGBB') }
	}
}

pub fn (s &Store) create_category(input domain.CategoryInput) !domain.Category {
	s.ensure_open()!
	validate_category(input)!
	s.db.exec_param_many('INSERT INTO categories(name, icon, color, quota) VALUES (?, ?, ?, ?)', [
		input.name.trim_space(),
		input.icon,
		input.color,
		input.quota.str(),
	])!
	return s.category(s.db.last_insert_rowid())
}

pub fn (s &Store) category(id i64) !domain.Category {
	s.ensure_open()!
	rows := s.db.exec_param('SELECT id, name, icon, color, quota FROM categories WHERE id = ?', id.str())!
	if rows.len == 0 { return error('category not found') }
	v := rows[0].vals
	return domain.Category{ id: v[0].i64(), name: v[1], icon: v[2], color: v[3], quota: v[4].int() }
}

pub fn (s &Store) categories() ![]domain.Category {
	s.ensure_open()!
	rows := s.db.exec('SELECT id FROM categories ORDER BY id')!
	mut result := []domain.Category{}
	for row in rows { result << s.category(row.vals[0].i64())! }
	return result
}

pub fn (s &Store) update_category(id i64, input domain.CategoryInput) !domain.Category {
	s.ensure_open()!
	validate_category(input)!
	s.db.exec('BEGIN IMMEDIATE')!
	defer { s.db.exec('ROLLBACK') or {} }
	s.category(id)!
	count := s.category_load(id, 0)!
	if input.quota > 0 && count > input.quota {
		return error('quota is below the current active task count')
	}
	s.db.exec_param_many('UPDATE categories SET name = ?, icon = ?, color = ?, quota = ? WHERE id = ?', [
		input.name.trim_space(),
		input.icon,
		input.color,
		input.quota.str(),
		id.str(),
	])!
	result := s.category(id)!
	s.db.exec('COMMIT')!
	return result
}

pub fn (s &Store) delete_category(id i64) ! {
	s.ensure_open()!
	s.db.exec_param('DELETE FROM categories WHERE id = ?', id.str())!
	if s.db.get_affected_rows_count() == 0 { return error('category not found') }
}

fn (s &Store) category_load(id i64, excluding i64) !int {
	rows := s.db.exec_param_many('SELECT count(*) FROM tasks WHERE category_id = ? AND id != ? AND status != 2 AND archived_at = 0', [
		id.str(),
		excluding.str(),
	])!
	return rows[0].vals[0].int()
}
