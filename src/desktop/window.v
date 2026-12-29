module desktop

import ui
import os
import time
import strconv
import src.app
import src.domain

@[heap]
pub struct Desktop {
pub mut:
	controller       app.Controller
	editing          bool
	category_edit    bool
	edit_category_id i64
	stats_view       bool
	confirm_delete   bool
	draft            domain.TaskInput
	draft_id         i64
	due_text         string
	order_text       string
	category_name    string
	category_color   string = '#3b82f6'
	category_icon    string = 'folder'
	category_quota   string = '0'
	message          string
}

pub fn launch(mut state Desktop) {
	$if linux && !sokol_wayland ? {
		// This binary uses X11/XWayland even inside a Wayland desktop session.
		// Mesa must not interpret an X11 Display pointer as a Wayland connection.
		os.setenv('EGL_PLATFORM', 'x11', true)
	}
	ui.on_key_event(fn [mut state] (event ui.KeyEvent) {
		mut handled := true
		if event.ctrl && !event.alt {
			match event.code {
				.n { state.new_task() }
				.f { ui.focus('search') }
				.s {
					if state.editing || state.category_edit { state.dispatch('save') }
				}
				else { handled = false }
			}
		} else {
			match event.code {
				.escape {
					state.editing = false
					state.category_edit = false
					state.confirm_delete = false
				}
				.f5 { state.controller.refresh() or { state.message = err.msg() } }
				else { handled = false }
			}
		}
		if handled {
			ui.consume_key()
			ui.refresh()
		}
	})
	ui.run_window_with_options(ui.WindowOptions{
		title:      'Harena Todos'
		width:      1360
		height:     860
		min_width:  960
		min_height: 680
		app_id:     'harena-todos'
		refresh:    if os.getenv('VGG_SCREENSHOT_FRAMES') != '' {
			.continuous
		} else {
			.on_demand
		}
	}, fn [mut state] () ui.Element {
		return state.screen(ui.bounds())
	}, fn [mut state] (id string) {
		state.dispatch(id)
	})
}

pub fn (mut d Desktop) new_task() {
	d.controller.selected_id = 0
	d.draft_id = 0
	d.draft = domain.TaskInput{ category_id: d.controller.category_id or { i64(0) } }
	d.due_text = ''
	d.order_text = '0'
	d.message = ''
	d.confirm_delete = false
	d.editing = true
	d.stats_view = false
	d.category_edit = false
	ui.refresh()
}

pub fn (mut d Desktop) dispatch(id string) {
	d.controller.warning = ''
	d.handle(id) or { d.message = err.msg() }
	if d.controller.warning != '' { d.message = d.controller.warning }
	ui.refresh()
}

fn (mut d Desktop) handle(id string) ! {
	d.message = ''
	if id.starts_with('view:') {
		d.controller.view = match id.all_after('view:') {
			'inbox' { .inbox }
			'today' { .today }
			'upcoming' { .upcoming }
			'overdue' { .overdue }
			'anytime' { .anytime }
			'completed' { .completed }
			'archive' { .archive }
			else { .all }
		}
		d.controller.category_id = none
		d.stats_view = false
		d.controller.refresh()!
	} else if id.starts_with('category:') {
		d.controller.category_id = id.all_after('category:').i64()
		d.controller.view = .all
		d.stats_view = false
		d.controller.refresh()!
	} else if id.starts_with('toggle:') {
		d.controller.toggle(id.all_after('toggle:').i64())!
	} else if id.starts_with('edit:') {
		d.confirm_delete = false
		d.controller.selected_id = id.all_after('edit:').i64()
		task := d.controller.selected()!
		d.draft = task.input()
		d.draft_id = task.id
		d.due_text = if task.due_at > 0 { time.unix(task.due_at).local().format_ss() } else { '' }
		d.order_text = task.manual_order.str()
		d.editing = true
		d.category_edit = false
	} else {
		match id {
			'new', 'empty-new' { d.new_task() }
			'search' {
				d.controller.query = ui.text('search')
				d.controller.refresh()!
			}
			'sort' {
				d.controller.sort = match ui.text('sort') {
					'Due date' { .due_date }
					'Title' { .title }
					'Manual order' { .manual }
					else { .priority }
				}
				d.controller.refresh()!
			}
			'group' {
				d.controller.grouping = match ui.text('group') {
					'Priority' { .priority }
					'None' { .none }
					else { .category }
				}
			}
			'stats' {
				d.stats_view = !d.stats_view
				d.editing = false
				d.category_edit = false
			}
			'close-editor' {
				d.editing = false
				d.category_edit = false
				d.confirm_delete = false
			}
			'field-title' { d.draft = domain.TaskInput{ ...d.draft, title: ui.text(id) } }
			'field-notes' { d.draft = domain.TaskInput{ ...d.draft, notes: ui.text(id) } }
			'field-due' { d.due_text = ui.text(id) }
			'field-order' { d.order_text = ui.text(id) }
			'field-priority' {
				d.draft = domain.TaskInput{
					...d.draft
					priority: match ui.text(id) {
						'P1 Critical' { .p1 }
						'P2 High' { .p2 }
						'P4 Low' { .p4 }
						else { .p3 }
					}
				}
			}
			'field-status' {
				d.draft = domain.TaskInput{
					...d.draft
					status: match ui.text(id) {
						'Done' { .done }
						'In progress' { .in_progress }
						else { .todo }
					}
				}
			}
			'field-category' {
				mut category_id := i64(0)
				for category in d.controller.categories {
					if category_option(category) == ui.text(id) { category_id = category.id }
				}
				d.draft = domain.TaskInput{ ...d.draft, category_id: category_id }
			}
			'save' {
				if d.category_edit {
					quota := strconv.atoi(d.category_quota)!
					d.controller.save_category(d.edit_category_id,
						name:  d.category_name
						color: d.category_color
						icon:  d.category_icon
						quota: quota
					)!
					d.category_edit = false
				} else if d.editing {
					order := strconv.parse_int(d.order_text, 10, 64)!
					mut due := i64(0)
					if d.due_text.trim_space() != '' {
						text := if d.due_text.len == 10 {
							d.due_text + ' 00:00:00'
						} else {
							d.due_text
						}
						due = time.parse(text)!.as_local().unix()
					}
					d.controller.save(d.draft_id, domain.TaskInput{ ...d.draft, due_at: due, manual_order: order })!
					d.editing = false
				}
			}
			'archive' {
				task := d.controller.selected()!
				d.controller.archive(task.id, task.archived_at == 0)!
				d.editing = false
			}
			'delete' { d.confirm_delete = true }
			'confirm-delete' {
				d.controller.delete(d.draft_id)!
				d.editing = false
				d.confirm_delete = false
			}
			'cancel-delete' { d.confirm_delete = false }
			'new-category' {
				d.edit_category_id = 0
				d.category_edit = true
				d.editing = false
				d.stats_view = false
				d.category_name = ''
				d.category_color = '#3b82f6'
				d.category_icon = 'folder'
				d.category_quota = '0'
			}
			'category-edit-select' {
				d.edit_category_id = 0
				d.category_name = ''
				d.category_color = '#3b82f6'
				d.category_icon = 'folder'
				d.category_quota = '0'
				for category in d.controller.categories {
					if category_option(category) == ui.text(id) {
						d.edit_category_id = category.id
						d.category_name = category.name
						d.category_color = category.color
						d.category_icon = category.icon
						d.category_quota = category.quota.str()
					}
				}
			}
			'delete-category' {
				d.controller.delete_category(d.edit_category_id)!
				d.category_edit = false
			}
			'category-name' { d.category_name = ui.text(id) }
			'category-color' { d.category_color = ui.text(id) }
			'category-icon' { d.category_icon = ui.text(id) }
			'category-quota' { d.category_quota = ui.text(id) }
			'backup' {
				d.controller.backup()!
				d.message = 'Local JSON backup saved.'
			}
			else {}
		}
	}
}
