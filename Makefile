SHELL := /bin/bash

.PHONY: all app assets deb clean

all: app

app:
	./scripts/build_v1.sh

assets:
	./scripts/build_assets.sh

deb: app
	./scripts/package_v1.sh

clean:
	rm -rf build
