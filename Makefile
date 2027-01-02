# Convenience commands. Each only delegates to a product's own scripts; nothing here is required.
.PHONY: community community-fresh mobile-check mobile-try mobile-test mobile-open mobile-run mobile-phone tidy help test check version xcode desk-test desk-build desk-install desk-dev ext-test ext-package
help:
	@echo "make test          everything: repository checks, Nexus Desk and Nexus Extension"
	@echo "make check         repository-wide checks only (includes the version check)"
	@echo "make version       show the public version and what each platform gets (scripts/version.py sync after editing version.json)"
	@echo "make xcode         open Nexus.xcworkspace in Xcode"
	@echo "make desk-test     NexusDesk/scripts/test.sh"
	@echo "make desk-build    NexusDesk/scripts/build.sh"
	@echo "make desk-install  build and install Nexus Desk to /Applications"
	@echo "make desk-dev      build and open Nexus Desk on separate development data"
	@echo "make ext-test      NexusExtension/scripts/test.sh"
	@echo "make ext-package   zip the extension into NexusExtension/build"
	@echo "make mobile-test   Nexus Mobile: all its tests on the one simulator (iPhone 18 Pro)"
	@echo "make mobile-run    Nexus Mobile: build and open in a simulator, with an invented student"
	@echo "make mobile-open   Nexus Mobile: make the Xcode project and open it"
	@echo "make mobile-try    both phone apps in one simulator, on invented data, ready to touch"
	@echo "make mobile-check  what is ready and missing for your own iPhone"
	@echo "make mobile-phone  Nexus Mobile: build and install on your own iPhone (needs NexusMobile/device.local)"
	@echo "make community     Community to try out: Nexus, the service and the dashboard with invented entries, on this computer only"
	@echo "make tidy          remove what tests left behind; scripts/storage.sh deep removes builds too (docs/workspace.md)"
test: check desk-test ext-test
mobile-test:
	cd NexusMobile && python3 -I scripts/test-device.py
	cd NexusMobile && ./scripts/sim-test.sh
community community-fresh:
	@test -d Cloud/node_modules || (cd Cloud && npm ci)
	cd Cloud && node community.mjs $(if $(filter community-fresh,$@),--fresh)
mobile-run:
	cd NexusMobile && ./scripts/run.sh
mobile-open:
	cd NexusMobile && ./scripts/project.sh && open NexusMobile.xcodeproj
mobile-try:
	cd NexusMobile && ./scripts/checkpoint.sh
mobile-check:
	cd NexusMobile && ./scripts/device.sh check
mobile-phone:
	cd NexusMobile && ./scripts/device.sh
tidy:
	./scripts/tidy.sh
check:
	./scripts/check-repo.sh
version:
	python3 -I scripts/version.py show
xcode:
	open Nexus.xcworkspace
desk-test:
	cd NexusDesk && ./scripts/test.sh
desk-build:
	cd NexusDesk && ./scripts/build.sh
desk-install:
	cd NexusDesk && ./scripts/build.sh --install
desk-dev:
	cd NexusDesk && ./scripts/run-dev.sh
ext-test:
	cd NexusExtension && ./scripts/test.sh
ext-package:
	cd NexusExtension && ./scripts/package.sh
