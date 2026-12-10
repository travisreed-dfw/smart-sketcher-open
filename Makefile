# Open Sketcher — the same steps CI runs (.github/workflows/ci.yml).
#
#   make project     generate OpenSketcher.xcodeproj from project.yml
#   make test        swift test in every package: default flags, all on, all off
#   make build-mac   build the app and Share extension for macOS (unsigned)
#   make build-ios   build the app and Share extension for the iOS Simulator (unsigned)
#   make lint        SwiftLint and SwiftFormat checks on App/ and ShareExtension/
#   make format      apply SwiftFormat to App/ and ShareExtension/
#   make icons       regenerate the app icons from Design/AppIcons
#   make clean       remove generated project and build output

PACKAGES := SketcherKit OpenSketcherCore OpenSketcherUI
PROJECT := OpenSketcher.xcodeproj
SCHEME := OpenSketcher
CONFIGURATION ?= Debug
DERIVED_DATA ?= DerivedData
SHELL_SOURCES := App ShareExtension

XCODEBUILD := xcodebuild build \
	-project $(PROJECT) \
	-scheme $(SCHEME) \
	-configuration $(CONFIGURATION) \
	-derivedDataPath $(DERIVED_DATA) \
	CODE_SIGNING_ALLOWED=NO

.PHONY: project test test-default test-all-on test-all-off build-mac build-ios lint format icons clean

project:
	xcodegen generate

test: test-default test-all-on test-all-off

test-default:
	@set -e; for package in $(PACKAGES); do \
		echo "== $$package (default flags)"; \
		(cd Packages/$$package && env -u OPEN_SKETCHER_FLAGS swift test); \
	done

test-all-on:
	@set -e; for package in $(PACKAGES); do \
		echo "== $$package (OPEN_SKETCHER_FLAGS=all-on)"; \
		(cd Packages/$$package && OPEN_SKETCHER_FLAGS=all-on swift test); \
	done

test-all-off:
	@set -e; for package in $(PACKAGES); do \
		echo "== $$package (OPEN_SKETCHER_FLAGS=all-off)"; \
		(cd Packages/$$package && OPEN_SKETCHER_FLAGS=all-off swift test); \
	done

build-mac: project
	$(XCODEBUILD) -destination 'platform=macOS'

build-ios: project
	$(XCODEBUILD) -destination 'generic/platform=iOS Simulator'

lint:
	swiftlint lint --strict --quiet
	swiftformat $(SHELL_SOURCES) --lint

format:
	swiftformat $(SHELL_SOURCES)

icons:
	python3 Design/AppIcons/generate.py
	swift Design/AppIcons/render.swift
	python3 Design/AppIcons/install.py

clean:
	rm -rf $(PROJECT) $(DERIVED_DATA)

# End-to-end walk through demo mode with the system accessibility audit.
# SIMULATOR may be any installed iOS simulator name.
SIMULATOR ?= iPhone 17
ui-test: project
	xcodebuild -project OpenSketcher.xcodeproj -scheme OpenSketcher \
		-destination 'platform=iOS Simulator,name=$(SIMULATOR)' test
