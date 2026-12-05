TOOL = scripts/swift-run.sh
SWIFT_FILE_PATHS = Package.swift Sources Tests Examples

.PHONY: proj
proj:
	SWIFT_PACKAGE_RESOURCES=.build/checkouts/XcodeGen/SettingPresets $(TOOL) xcodegen -s Examples/project.yml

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

# The example deck's slides recorded to movies: `make record ARGS="--slide 3"`
# records slide 3 (numbered from 1) to the Desktop and quits. `--help` says
# what else can be given.
RECORDER_BUILD = .build/recorder
.PHONY: record
record:
	xcodebuild build -quiet -project Examples/SwiftDexExample.xcodeproj -scheme SwiftDexExampleRecorder \
		-configuration Release -destination platform=macOS -derivedDataPath $(RECORDER_BUILD)
	$(RECORDER_BUILD)/Build/Products/Release/SwiftDexExampleRecorder.app/Contents/MacOS/SwiftDexExampleRecorder $(ARGS)
