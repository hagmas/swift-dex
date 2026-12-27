SWIFT_FILE_PATHS = Package.swift Sources Tests Examples

# The example deck, opened to look through and present.
.PHONY: example
example:
	swift run --package-path Examples/SwiftDexExample Talk

.PHONY: format
format:
	swift format format -i -p -r $(SWIFT_FILE_PATHS)

.PHONY: lint
lint:
	swift format lint -s -p -r $(SWIFT_FILE_PATHS)

# Loom's workbench: figures played through their changes, with a frame meter.
# `make lab ARGS=--autoplay` plays every way of appearing, prints what the
# meter saw, and quits.
.PHONY: lab
lab:
	swift run --package-path Examples/LoomLab LoomLab $(ARGS)

# The example deck's slides exported: `make export ARGS="--slide 3"` records
# slide 3 (numbered from 1) to a movie on the Desktop and quits. `--help` says
# what else can be given.
.PHONY: export
export:
	swift run -c release --package-path Examples/SwiftDexExample Export $(ARGS)
