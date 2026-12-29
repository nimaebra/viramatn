.PHONY: build test test-core test-swift sync sync-check version-check extension app run release-pkg bump clean

sync:
	node scripts/sync-shared.mjs

sync-check:
	node scripts/sync-shared.mjs --check

version-check:
	node scripts/bump-version.mjs --check

build:
	bash scripts/build-direct.sh debug

test-core:
	node --test packages/core/test/*.test.ts extension/test/*.test.ts

test-swift:
	bash scripts/test-direct.sh

test: sync-check version-check test-core test-swift

extension:
	node scripts/build-extension.mjs

app: sync-check
	bash scripts/bundle.sh release

release-pkg:
	bash scripts/package-release.sh

bump:
	@if [ -z "$(VERSION)" ]; then echo "Usage: make bump VERSION=1.1.0"; exit 1; fi
	node scripts/bump-version.mjs $(VERSION)

run:
	bash scripts/bundle.sh debug
	open build/ViraMatn.app

clean:
	rm -rf .build build dist extension/dist extension/src/generated
