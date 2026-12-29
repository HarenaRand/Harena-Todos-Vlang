module app

import time
import json2
import src.domain

// Explicit demo mode only. Normal startup never inserts sample tasks.
pub fn seed_demo(store domain.TaskStore) ! {
	now := time.now().unix()
	day := now - now % 86400
	categories := [
		domain.Category{ id: 1, name: 'Work & Code', icon: 'code', color: '#438eeb' },
		domain.Category{ id: 2, name: 'Marketing', icon: 'megaphone', color: '#a177e4' },
		domain.Category{ id: 3, name: 'Personal', icon: 'user', color: '#36ba99' },
		domain.Category{ id: 4, name: 'Health', icon: 'heart', color: '#edb83b' },
	]
	titles := ['Implement custom stats canvas', 'Migrate SQLite schema for task categories',
		'Review Linux keyboard shortcuts', 'Design release banner for v0.2.0',
		'Draft newsletter for beta users', 'Plan the week ahead', 'Workout & cardio session',
		'Ship category filters', 'Write migration tests', 'Review the project architecture',
		'Prepare the Linux build', 'Document JSON backups']
	mut tasks := []domain.Task{}
	for i, title in titles {
		completed := i == 2 || i >= 7
		category_id := if i < 3 || i >= 7 {
			i64(1)
		} else if i < 5 {
			i64(2)
		} else if i == 5 {
			i64(3)
		} else {
			i64(4)
		}
		completed_at := if completed { day - i64((i + 1) % 5) * 86400 + 3600 } else { i64(0) }
		tasks << domain.Task{
			id:           i64(i + 1)
			title:        title
			notes:        if i == 0 {
				'Use gg / Sokol rendering through vlang/ui.'
			} else {
				''
			}
			category_id:  category_id
			priority:     unsafe { domain.Priority(i % 4 + 1) }
			status:       if completed {
				.done
			} else {
				.todo
			}
			created_at:   day - 10 * 86400
			updated_at:   now
			completed_at: completed_at
			due_at:       if i == 4 {
				day + 2 * 86400
			} else if i == 5 {
				i64(0)
			} else {
				day + 14 * 3600 + i64(i) * 1800
			}
			manual_order: i64(i)
		}
	}
	store.import_json(json2.encode(domain.Backup{ exported_at: now, categories: categories, tasks: tasks }))!
}
