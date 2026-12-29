module domain

pub struct Category {
pub:
	id    i64
	name  string
	icon  string
	color string
	quota int
}

@[params]
pub struct CategoryInput {
pub:
	name  string
	icon  string = 'folder'
	color string = '#3b82f6'
	// Zero is unlimited; otherwise limits active, unfinished tasks.
	quota int
}
