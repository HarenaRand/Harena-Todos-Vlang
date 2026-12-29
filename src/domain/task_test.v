module domain

fn test_priority_values_and_editable_input_preserve_relationships() {
	assert int(Priority.p1) == 1
	assert int(Priority.p4) == 4
	task := Task{ id: 12, title: 'Test', notes: '**notes**', category_id: 3, project_id: 2, parent_id: 1, priority: .p2, manual_order: 40 }
	input := task.input()
	assert input.category_id == 3
	assert input.project_id == 2
	assert input.parent_id == 1
	assert input.manual_order == 40
	assert input.priority == .p2
}
