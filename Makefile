V ?= v
VFLAGS ?= $(HARENA_VFLAGS)
export VMODULES := $(CURDIR)/.local/vmodules:$(HOME)/.vmodules

.PHONY: test fmt fmt-check check demo build run ui-smoke ui-deps

test:
	$(V) test src

fmt:
	$(V) fmt -w src examples

fmt-check:
	$(V) fmt -verify src examples

check: fmt-check test

demo:
	$(V) run examples/core_demo.v

ui-deps:
	sh scripts/install-ui.sh

build:
	mkdir -p bin
	$(V) $(VFLAGS) -o bin/harena-todos src

run: build
	./bin/harena-todos

ui-smoke: build
	./bin/harena-todos --smoke
