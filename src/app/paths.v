module app

import os

pub fn data_directory() !string {
	base := os.getenv('XDG_DATA_HOME')
	if base != '' && os.is_abs_path(base) { return os.join_path(base, 'harena-todos') }
	home_dir := os.home_dir()
	if home_dir == '' { return error('cannot determine the application data directory') }
	return os.join_path(home_dir, '.local', 'share', 'harena-todos')
}
