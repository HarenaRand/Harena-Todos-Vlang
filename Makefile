V ?= v

.PHONY: test fmt fmt-check check demo

test:
	$(V) test todos

fmt:
	$(V) fmt -w todos examples

fmt-check:
	$(V) fmt -verify todos examples

check: fmt-check test

demo:
	$(V) run examples/core_demo.v
