module desktop

import ui
import strconv
import src.domain

const background = u32(0x131720)
const sidebar_bg = u32(0x191e28)
const card_bg = u32(0x1d2431)
const border = u32(0x303b4e)
const foreground = u32(0xe9edf5)
const muted = u32(0x94a0b4)
const accent = u32(0x329bbb)

fn text_style(size f64, color u32) ui.TextStyle {
	return ui.TextStyle{ size: size, color: color }
}

fn label(id string, text string, x f64, y f64, w f64, h f64, size f64, color u32) ui.Element {
	return ui.label(id, text, ui.rect(x, y, w, h), text_style(size, color))
}

fn box(color u32) ui.BoxStyle {
	return ui.BoxStyle{ bg: color, radius: 7, border_color: border, border_left: 1, border_right: 1, border_top: 1, border_bottom: 1 }
}

fn button(id string, text string, x f64, y f64, w f64, h f64, active bool) ui.Element {
	return ui.button(id, text, ui.rect(x, y, w, h), box(if active { accent } else { card_bg }), text_style(13, foreground))
}

fn hex_color(color string) u32 {
	return u32(strconv.parse_uint(color.trim_left('#'), 16, 32) or { 0x718096 })
}

fn priority_color(priority domain.Priority) u32 {
	return match priority {
		.p1 { 0xef6e78 }
		.p2 { 0xe6a25b }
		.p3 { 0xe0c66d }
		.p4 { 0x74a9ee }
	}
}

fn category_option(category domain.Category) string {
	return '${category.name} (#${category.id})'
}
