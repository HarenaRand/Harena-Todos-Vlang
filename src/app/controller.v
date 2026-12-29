module app

import os
import rand
import time
import src.domain

pub enum Grouping {
	category
	priority
	none
}

pub struct Controller {
	repo        domain.TaskStore
	backup_path string
pub mut:
	view        domain.QuickView = .all
	sort        domain.TaskSort  = .priority
	grouping    Grouping         = .category
	query       string
	category_id ?i64
	tasks       []domain.Task
	categories  []domain.Category
	summary     domain.StatsSummary
	selected_id i64
	warning     string
}

pub fn new_controller(repo domain.TaskStore, backup_path string) !Controller {
	mut controller := Controller{ repo: repo, backup_path: backup_path }
	controller.refresh()!
	return controller
}

pub fn (mut c Controller) refresh() ! {
	now := time.now()
	// Task views follow local calendar dates; analytics uses UTC day buckets.
	start := time.Time{ year: now.year, month: now.month, day: now.day }.as_local().unix()
	end := time.Time{ year: now.year, month: now.month, day: now.day }.add_days(1).as_local().unix()
	mut tasks := []domain.Task{}
	mut offset := 0
	for {
		page := c.repo.tasks(
			view:        c.view
			sort:        c.sort
			query:       c.query
			category_id: c.category_id
			now:         now.unix()
			day_start:   start
			day_end:     end
			limit:       1000
			offset:      offset
		)!
		tasks << page
		if page.len < 1000 { break }
		offset += page.len
	}
	c.tasks = tasks
	c.categories = c.repo.categories()!
	c.summary = c.repo.analytics(now.unix())!
}

pub fn (mut c Controller) save(id i64, input domain.TaskInput) !domain.Task {
	task := if id == 0 { c.repo.create_task(input)! } else { c.repo.update_task(id, input)! }
	c.selected_id = task.id
	c.after_change()!
	return task
}

pub fn (mut c Controller) toggle(id i64) ! {
	task := c.repo.task(id)!
	c.repo.update_task(id, domain.TaskInput{
		...task.input()
		status: if task.status == .done {
			.todo
		} else {
			.done
		}
	})!
	c.after_change()!
}

pub fn (mut c Controller) archive(id i64, archived bool) ! {
	c.repo.set_archived(id, archived)!
	c.after_change()!
}

pub fn (mut c Controller) delete(id i64) ! {
	c.repo.delete_task(id)!
	if c.selected_id == id { c.selected_id = 0 }
	c.after_change()!
}

pub fn (mut c Controller) save_category(id i64, input domain.CategoryInput) ! {
	if id == 0 { c.repo.create_category(input)! } else { c.repo.update_category(id, input)! }
	c.after_change()!
}

pub fn (mut c Controller) delete_category(id i64) ! {
	c.repo.delete_category(id)!
	if (c.category_id or { i64(0) }) == id { c.category_id = none }
	c.after_change()!
}

pub fn (mut c Controller) after_change() ! {
	c.warning = ''
	// A committed mutation stays successful if optional maintenance fails.
	// This prevents a failed backup from causing duplicate inserts on retry.
	c.repo.snapshot(time.now().unix()) or { c.warning = 'Changes saved; daily snapshot failed: ${err}' }
	c.refresh() or { c.warning = 'Changes saved; refresh failed: ${err}' }
	c.backup() or { c.warning = 'Changes saved to SQLite; JSON backup failed: ${err}' }
}

pub fn (c &Controller) backup() ! {
	if c.backup_path == '' { return }
	data := c.repo.export_json()!
	path := c.backup_path + '.${rand.uuid_v4()}.tmp'
	defer { os.rm(path) or {} }
	os.write_file(path, data)!
	os.chmod(path, 0o600)!
	os.mv(path, c.backup_path)!
}

pub fn (c &Controller) selected() !domain.Task {
	return c.repo.task(c.selected_id)
}
