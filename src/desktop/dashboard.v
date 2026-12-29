module desktop

import ui
import math
import time
import src.domain

pub fn (d &Desktop) screen(bounds ui.Rect) ui.Element {
	w, h := bounds.width, bounds.height
	side := 232.0
	right := if w >= 1200 || d.editing || d.category_edit { 336.0 } else { 0.0 }
	center := w - side - right
	mut children := [d.sidebar(side, h)]
	if d.stats_view {
		children << d.statistics(ui.rect(side, 0, w - side, h))
	} else {
		children << d.task_list(ui.rect(side, 0, center, h))
		if right > 0 {
			frame := ui.rect(w - right, 0, right, h)
			children << if d.editing || d.category_edit {
				d.editor(frame)
			} else {
				d.statistics(frame)
			}
		}
	}
	if d.message != '' {
		children << ui.view('message', ui.rect(side + 16, h - 58, w - side - 32, 42), box(0x26374b), [label('message-text', d.message, 14, 0, w - side - 60, 42, 13, foreground)])
	}
	return ui.screen(background, children)
}

fn (d &Desktop) sidebar(w f64, h f64) ui.Element {
	mut children := [
		label('brand-mark', '✓', 22, 24, 28, 30, 24, accent),
		ui.label('brand', 'Harena Todos', ui.rect(54, 24, w - 70, 30), ui.TextStyle{ size: 19, color: foreground, bold: true }),
		label('workspace', 'LOCAL WORKSPACE', 24, 76, w - 48, 20, 10, muted),
		label('workspace-description', 'A little clarity, every day.', 24, 100, w - 40, 24, 12, muted),
	]
	mut navigation := [label('quick-label', 'QUICK VIEWS', 8, 0, w - 48, 20, 10, muted)]
	views := [domain.QuickView.all, .inbox, .today, .upcoming, .overdue, .anytime, .completed,
		.archive]
	names := ['All tasks', 'Inbox', 'Today', 'Upcoming', 'Overdue', 'Anytime', 'Completed', 'Archive']
	for index, view in views {
		active := d.controller.view == view && d.controller.category_id == none && !d.stats_view
		navigation << button('view:${view}', names[index], 0, 30 + index * 36, w - 32, 30, active)
	}
	navigation << label('categories-label', 'CATEGORIES', 8, 340, w - 48, 22, 10, muted)
	for index, category in d.controller.categories {
		active := (d.controller.category_id or { i64(0) }) == category.id
		navigation << button('category:${category.id}', category.name, 0, 374 + index * 36, w - 32, 30, active)
		navigation << ui.view('category-dot-${category.id}', ui.rect(9, 385 + index * 36, 8, 8), ui.BoxStyle{ bg: hex_color(category.color), radius: 4 }, [])
	}
	children << ui.scroll('navigation-scroll', ui.rect(16, 152, w - 32, h - 322), sidebar_bg, navigation)
	children << button('new-category', 'Manage categories', 20, h - 150, w - 40, 30, false)
	children << button('stats', 'Analytics & Insights', 20, h - 110, w - 40, 30, d.stats_view)
	children << button('backup', 'Save JSON backup', 20, h - 70, w - 40, 30, false)
	children << label('storage', 'SQLite · local storage', 24, h - 32, w - 40, 20, 11, muted)
	return ui.view('sidebar', ui.rect(0, 0, w, h), ui.BoxStyle{ bg: sidebar_bg, border_color: border, border_right: 1 }, children)
}

fn (d &Desktop) task_list(frame ui.Rect) ui.Element {
	w, h := frame.width, frame.height
	view_title := if category_id := d.controller.category_id {
		mut name := 'Category'
		for category in d.controller.categories {
			if category.id == category_id { name = category.name }
		}
		name
	} else {
		match d.controller.view {
			.all { 'My Tasks' }
			.inbox { 'Inbox' }
			.today { 'Today' }
			.upcoming { 'Upcoming' }
			.overdue { 'Overdue' }
			.anytime { 'Anytime' }
			.completed { 'Completed' }
			.archive { 'Archive' }
		}
	}
	mut children := [
		ui.label('page-title', view_title, ui.rect(24, 24, w - 200, 32), ui.TextStyle{ size: 24, color: foreground, bold: true }),
		label('page-date', time.now().custom_format('dddd, D MMMM YYYY'), 24, 60, w - 48, 22, 12, muted),
		button('new', '+ New task', w - 156, 30, 132, 36, true),
		ui.text_field_with_change('search', 'Search tasks and notes…', d.controller.query, ui.rect(24, 108, w - 48, 36), box(background), text_style(13, foreground), 0),
	]
	sort_name := match d.controller.sort {
		.priority { 'Priority' }
		.due_date { 'Due date' }
		.title { 'Title' }
		.manual { 'Manual order' }
	}
	group_name := match d.controller.grouping {
		.category { 'Category' }
		.priority { 'Priority' }
		.none { 'None' }
	}
	children << label('group-label', 'Group', 24, 154, 54, 32, 12, muted)
	children << ui.dropdown('group', group_name, ['Category', 'Priority', 'None'], ui.rect(84, 154, 130, 32), box(card_bg), text_style(12, foreground))
	children << label('sort-label', 'Sort', 228, 154, 36, 32, 12, muted)
	children << ui.dropdown('sort', sort_name, ['Priority', 'Due date', 'Title', 'Manual order'], ui.rect(272, 154, math.max(90.0, w - 296), 32), box(card_bg), text_style(12, foreground))
	mut rows := []ui.Element{}
	mut y := 0.0
	mut groups := []i64{}
	match d.controller.grouping {
		.category {
			groups << i64(0)
			for c in d.controller.categories { groups << c.id }
		}
		.priority { groups = [i64(1), 2, 3, 4] }
		.none { groups << i64(-1) }
	}
	for group in groups {
		tasks := d.controller.tasks.filter(match d.controller.grouping {
			.category { it.category_id == group }
			.priority { i64(int(it.priority)) == group }
			.none { true }
		})
		if tasks.len == 0 { continue }
		mut title := 'All tasks'
		mut color := muted
		if d.controller.grouping == .category {
			title = 'Uncategorized'
			for category in d.controller.categories {
				if category.id == group {
					title = category.name
					color = hex_color(category.color)
				}
			}
		} else if d.controller.grouping == .priority {
			priority := unsafe { domain.Priority(group) }
			title = priority.label()
			color = priority_color(priority)
		}
		rows << ui.view('group-${group}', ui.rect(0, y, w - 48, 32), box(card_bg), [
			label('group-title-${group}', title.to_upper(), 12, 0, w - 112, 32, 11, color),
			label('group-count-${group}', tasks.len.str(), w - 90, 0, 24, 32, 11, muted),
		])
		y += 38
		for task in tasks {
			rows << d.task_row(task, y, w - 48)
			y += 98
		}
		y += 12
	}
	if d.controller.tasks.len == 0 {
		rows << label('empty-title', 'A clear space to start.', 0, 56, w - 48, 40, 20, foreground)
		rows << label('empty-help', 'Create a task, or choose another view.', 0, 100, w - 48, 30, 13, muted)
		rows << button('empty-new', '+ New task', 0, 150, 150, 36, true)
	}
	children << ui.scroll('tasks-scroll', ui.rect(24, 206, w - 48, h - 254), background, rows)
	children << label('task-count', '${d.controller.tasks.len} tasks · Ctrl+N new · Ctrl+F search', 24, h - 36, w - 48, 24, 11, muted)
	return ui.view('task-pane', frame, ui.BoxStyle{ bg: background }, children)
}

fn (d &Desktop) task_row(task domain.Task, y f64, w f64) ui.Element {
	color := priority_color(task.priority)
	mut category_name := 'Uncategorized'
	mut category_color := muted
	for category in d.controller.categories {
		if category.id == task.category_id {
			category_name = category.name
			category_color = hex_color(category.color)
		}
	}
	due := if task.due_at == 0 {
		'No deadline'
	} else {
		time.unix(task.due_at).local().custom_format('D MMM · HH:mm')
	}
	return ui.view('task-${task.id}', ui.rect(0, y, w, 90), box(0x181e28), [
		ui.checkbox('toggle:${task.id}', '', task.status == .done, ui.rect(12, 14, 24, 24), text_style(14, accent)),
		ui.button_view('edit:${task.id}', ui.rect(42, 8, w - 56, 30), ui.BoxStyle{ transparent: true }, [ui.label('task-title-${task.id}', task.title, ui.rect(0, 0, w - 56, 30), ui.TextStyle{
			size:          14
			color:         if task.status == .done {
				muted
			} else {
				foreground
			}
			strikethrough: task.status == .done
		})]),
		label('priority-${task.id}', task.priority.label(), 44, 41, 100, 18, 11, color),
		label('category-${task.id}', category_name, 152, 41, w - 164, 18, 11, category_color),
		label('due-${task.id}', due, 44, 64, w - 60, 16, 11, muted),
	])
}
