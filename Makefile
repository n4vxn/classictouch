SHELL := /bin/bash

.PHONY: all app assets deb deb-shell classicos classicos-verify clean

all: app

app:
	./scripts/build_v1.sh

assets:
	./scripts/build_assets.sh

deb: app
	./scripts/package_v1.sh

deb-shell: app
	./scripts/package_shell.sh

classicos:
	./classicos/scripts/build_classicos.sh

classicos-verify:
	./classicos/scripts/verify_classicos.sh build/classicos/iPod1,1_3.1.3_7E18_ClassicOS.ipsw

clean:
	rm -rf build
