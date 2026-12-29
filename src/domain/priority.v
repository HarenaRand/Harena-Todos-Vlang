module domain

// Smaller numbers are more urgent. Persisted values match P1..P4.
pub enum Priority {
	p1 = 1
	p2
	p3
	p4
}

pub fn (p Priority) label() string {
	return match p {
		.p1 { 'P1 Critical' }
		.p2 { 'P2 High' }
		.p3 { 'P3 Medium' }
		.p4 { 'P4 Low' }
	}
}
