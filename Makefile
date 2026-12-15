# Convenience commands. Each only delegates to a product's own scripts; nothing here is required.
.PHONY: help test check desk-test desk-build desk-install ext-test ext-package
help:
	@echo "make test          everything: repository checks, Nexus Desk and Nexus Extension"
	@echo "make check         repository-wide checks only"
	@echo "make desk-test     NexusDesk/scripts/test.sh"
	@echo "make desk-build    NexusDesk/scripts/build.sh"
	@echo "make desk-install  build and install Nexus Desk to /Applications"
	@echo "make ext-test      NexusExtension/scripts/test.sh"
	@echo "make ext-package   zip the extension into NexusExtension/build"
test: check desk-test ext-test
check:
	./scripts/check-repo.sh
desk-test:
	cd NexusDesk && ./scripts/test.sh
desk-build:
	cd NexusDesk && ./scripts/build.sh
desk-install:
	cd NexusDesk && ./scripts/build.sh --install
ext-test:
	cd NexusExtension && ./scripts/test.sh
ext-package:
	cd NexusExtension && ./scripts/package.sh
