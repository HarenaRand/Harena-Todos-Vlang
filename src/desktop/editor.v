module desktop

import ui

fn field(id string, title string, value string, y f64, w f64) []ui.Element {
	return [label(id + '-label', title, 20, y, w - 40, 22, 12, muted),
		ui.text_field_with_change(id, '', value, ui.rect(20, y + 26, w - 40, 36), box(background), text_style(13, foreground), 0)]
}

fn (d &Desktop) editor(frame ui.Rect) ui.Element {
	w := frame.width
	mut items := [
		ui.label('editor-title', if d.category_edit {
			'Categories'
		} else if d.draft_id == 0 {
			'New task'
		} else {
			'Task details'
		}, ui.rect(20, 26, w - 90, 30), ui.TextStyle{ size: 20, bold: true, color: foreground }),
		button('close-editor', '×', w - 54, 26, 34, 30, false),
	]
	if d.category_edit {
		mut options := ['New category']
		mut selected := 'New category'
		for category in d.controller.categories {
			options << category_option(category)
			if category.id == d.edit_category_id { selected = category_option(category) }
		}
		items << ui.dropdown('category-edit-select', selected, options, ui.rect(20, 90, w - 40, 36), box(background), text_style(12, foreground))
		items << field('category-name', 'Name', d.category_name, 154, w)
		items << field('category-color', 'Color · #RRGGBB', d.category_color, 240, w)
		items << field('category-icon', 'Icon name', d.category_icon, 326, w)
		items << field('category-quota', 'Active task quota · 0 = unlimited', d.category_quota, 412, w)
		items << button('save', 'Save category', 20, 510, w - 40, 40, true)
		if d.edit_category_id > 0 {
			items << button('delete-category', 'Delete empty category', 20, 570, w - 40, 36, false)
		}
	} else {
		items << field('field-title', 'Task title', d.draft.title, 90, w)
		items << label('notes-label', 'Notes · Markdown source', 20, 176, w - 40, 22, 12, muted)
		items << ui.Element{ ...ui.text_area('field-notes', d.draft.notes, ui.rect(20, 204, w - 40, 126), box(background), text_style(13, foreground)), emit_change: true }
		items << label('priority-field-label', 'Priority', 20, 350, (w - 52) / 2, 22, 12, muted)
		items << label('status-field-label', 'Status', w / 2 + 6, 350, (w - 52) / 2, 22, 12, muted)
		items << ui.dropdown('field-priority', d.draft.priority.label(), ['P1 Critical', 'P2 High',
			'P3 Medium', 'P4 Low'], ui.rect(20, 378, (w - 52) / 2, 36), box(background), text_style(12, foreground))
		status := match d.draft.status {
			.todo { 'To do' }
			.in_progress { 'In progress' }
			.done { 'Done' }
		}
		items << ui.dropdown('field-status', status, ['To do', 'In progress', 'Done'], ui.rect(w / 2 + 6, 378, (w - 52) / 2, 36), box(background), text_style(12, foreground))
		mut options := ['Uncategorized']
		mut selected := 'Uncategorized'
		for category in d.controller.categories {
			options << category_option(category)
			if category.id == d.draft.category_id { selected = category_option(category) }
		}
		items << label('category-field-label', 'Category', 20, 432, w - 40, 22, 12, muted)
		items << ui.dropdown('field-category', selected, options, ui.rect(20, 460, w - 40, 36), box(background), text_style(12, foreground))
		items << field('field-due', 'Due · YYYY-MM-DD [HH:mm:ss] · local time', d.due_text, 514, w)
		items << field('field-order', 'Manual order · lower values come first', d.order_text, 600, w)
		items << button('save', 'Save task · Ctrl+S', 20, 690, w - 40, 40, true)
		if d.draft_id > 0 {
			archived := d.controller.view == .archive
			items << button('archive', if archived { 'Restore task' } else { 'Archive task' }, 20, 748, (w - 52) / 2, 34, false)
			items << button('delete', 'Delete…', w / 2 + 6, 748, (w - 52) / 2, 34, false)
			if d.confirm_delete {
				items << label('delete-warning', 'Delete this task and all its subtasks?', 20, 802, w - 40, 26, 12, 0xef6e78)
				items << button('confirm-delete', 'Delete permanently', 20, 840, w - 40, 34, false)
				items << button('cancel-delete', 'Cancel', 20, 886, w - 40, 34, false)
			}
		}
	}
	return ui.scroll('editor-scroll', frame, sidebar_bg, items)
}
