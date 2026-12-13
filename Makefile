.DEFAULT_GOAL := help
PYTHON ?= python3
SOURCEMOD_VERSION ?= 1.12
CHANNEL ?= local
export SOURCEMOD_VERSION CHANNEL
CONTRACT := $(PYTHON) scripts/package/artifact_contract.py

.PHONY: help check-sm-version deps-smx build-smx test package-smx validate-artifact release clean
help:
	@echo 'make deps-smx && make build-smx && make release'
	@echo 'make test | package-smx | validate-artifact | clean'

check-sm-version:
	$(PYTHON) scripts/deps/fetch.py --check-version

deps-smx: check-sm-version
	$(PYTHON) scripts/deps/fetch.py

test:
	$(PYTHON) -m unittest discover -s tests/python -v

build-smx: check-sm-version test
	$(CONTRACT) build

package-smx:
	$(CONTRACT) stage

validate-artifact:
	$(CONTRACT) validate

release: package-smx
	$(CONTRACT) release

clean:
	rm -rf .build dist
