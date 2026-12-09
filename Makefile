SHELL := /bin/bash

.PHONY: all app assets deb deb-shell release-check clean

all: app

app:
	./scripts/build_v1.sh

assets:
	./scripts/build_assets.sh

deb: app
	./scripts/package_v1.sh

deb-shell: app
	./scripts/package_shell.sh

release-check:
	./scripts/release_check.sh

clean:
	rm -rf build
