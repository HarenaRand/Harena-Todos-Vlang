module desktop

import ui
import time

fn (d &Desktop) statistics(frame ui.Rect) ui.Element {
	w := frame.width
	s := d.controller.summary
	mut items := [
		ui.label('analytics-title', 'Analytics & Insights', ui.rect(20, 26, w - 40, 30), ui.TextStyle{ size: 18, bold: true, color: foreground }),
		label('analytics-period', 'Live overview · last 7 UTC days', 20, 62, w - 40, 22, 11, muted),
	]
	values := ['${s.completion_rate:.0f}%', s.completed.str(), s.pending.str(), '${s.streak} days']
	titles := ['Completion', 'Completed', 'Pending', 'Active streak']
	card_width := (w - 52) / 2
	for i in 0 .. 4 {
		items << ui.view('kpi-${i}', ui.rect(20 + (i % 2) * (card_width + 12), 106 + (i / 2) * 94, card_width, 82), box(card_bg), [
			label('kpi-title-${i}', titles[i], 12, 10, card_width - 24, 20, 11, muted),
			ui.label('kpi-value-${i}', values[i], ui.rect(12, 34, card_width - 24, 30), ui.TextStyle{ size: 23, bold: true, color: foreground }),
		])
	}
	options := ui.ChartOptions{ background: card_bg, text_color: muted, grid_color: border, legend: false }
	items << ui.chart(
		id:      'weekly-chart'
		frame:   ui.rect(20, 310, w - 40, 224)
		type:    .bar
		data:    ui.ChartData{ labels: s.week.map(time.unix(it.day_start).custom_format('ddd')), datasets: [ui.ChartDataset{ label: 'Completed', data: s.week.map(f64(it.completed)), color: accent }] }
		options: ui.ChartOptions{ ...options, title: 'Weekly productivity' }
	) or { label('chart-error', err.msg(), 20, 310, w - 40, 40, 12, muted) }
	if s.categories.len > 0 {
		items << ui.chart(
			id:      'category-chart'
			frame:   ui.rect(20, 550, w - 40, 256)
			type:    .doughnut
			data:    ui.ChartData{ labels: s.categories.map(it.name), datasets: [ui.ChartDataset{ data: s.categories.map(f64(it.count)), colors: s.categories.map(hex_color(it.color)) }] }
			options: ui.ChartOptions{ ...options, title: 'Tasks by category', legend: true, cutout: 0.68 }
		) or { label('category-chart-error', err.msg(), 20, 550, w - 40, 40, 12, muted) }
	} else {
		items << label('category-chart-empty', 'Category insights appear as you add tasks.', 20, 560, w - 40, 50, 12, muted)
	}
	items << label('overdue-kpi', '${s.overdue} overdue · Average completion: ${s.average_completion_seconds / 3600}h', 20, 820, w - 40, 28, 11, muted)
	items << label('priority-stack-title', 'Pending workload by priority', 20, 872, w - 40, 26, 14, foreground)
	mut x := 20.0
	for i, count in s.priorities {
		width := if s.pending > 0 { (w - 40) * f64(count.count) / s.pending } else { 0.0 }
		color := priority_color(count.priority)
		items << ui.view('priority-segment-${i}', ui.rect(x, 914, width, 24), ui.BoxStyle{ bg: color }, [])
		items << label('priority-legend-${i}', '${count.priority.label()}: ${count.count}', 20, 956 + i * 26, w - 40, 22, 12, color)
		x += width
	}
	if s.pending == 0 {
		items << label('priority-empty', 'No pending tasks.', 20, 914, w - 40, 26, 12, muted)
	}
	return ui.scroll('analytics-scroll', frame, sidebar_bg, items)
}
