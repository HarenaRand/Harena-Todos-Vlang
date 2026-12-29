module main

import os
import ui
import src.storage
import src.app
import src.desktop

fn main() {
	start() or {
		eprintln('Harena Todos: ${err}')
		exit(1)
	}
}

fn start() ! {
	if '--help' in os.args {
		println('Harena Todos\n  --demo   Open an isolated in-memory sample workspace\n  --smoke  Validate UI trees at desktop widths without opening a window\n  --help   Show this help')
		return
	}
	demo := '--demo' in os.args || '--smoke' in os.args
	directory := if demo { '' } else { app.data_directory()! }
	if !demo {
		os.mkdir_all(directory)!
		os.chmod(directory, 0o700)!
	}
	path := if demo { ':memory:' } else { os.join_path(directory, 'todos.db') }
	mut store := storage.open(path)!
	defer { store.close() or {} }
	if !demo { os.chmod(path, 0o600)! }
	if demo { app.seed_demo(store)! }
	backup_path := if demo { '' } else { os.join_path(directory, 'backup.json') }
	mut state := &desktop.Desktop{ controller: app.new_controller(store, backup_path)! }
	if '--smoke' in os.args {
		for width in [960, 1100, 1360, 1600] {
			ui.validate_element_tree(state.screen(ui.rect(0, 0, width, 860)))!
			state.editing = true
			ui.validate_element_tree(state.screen(ui.rect(0, 0, width, 860)))!
			state.editing = false
			state.category_edit = true
			ui.validate_element_tree(state.screen(ui.rect(0, 0, width, 860)))!
			state.category_edit = false
			state.stats_view = true
			ui.validate_element_tree(state.screen(ui.rect(0, 0, width, 860)))!
			state.stats_view = false
		}
		println('UI smoke check passed: list, editor, categories and analytics at four widths.')
		return
	}
	state.controller.after_change()!
	state.message = state.controller.warning
	desktop.launch(mut state)
}
