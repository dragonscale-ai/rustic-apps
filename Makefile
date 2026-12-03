# Build and install the Rustic apps in apps/.
#
#   make validate          check every app
#   make pack              write dist/<id>-<version>.rustic for every app
#   make install           install every packed app into a running Forge
#
# FORGE is the forge binary. Point REGISTRY and DEPENDENCY_CONFIG at the host
# configuration to check agent classes and launch-form profiles against it,
# for example Rustic Studio's electron-resources/rustic-forge-conf.

FORGE ?= forge
SERVER ?= http://localhost:9090
REGISTRY ?=
DEPENDENCY_CONFIG ?=

APPS := $(patsubst %/rustic-app.yaml,%,$(wildcard apps/*/rustic-app.yaml))
HOST_FLAGS := $(if $(REGISTRY),--registry $(REGISTRY)) $(if $(DEPENDENCY_CONFIG),--dependency-config $(DEPENDENCY_CONFIG))

.PHONY: validate pack install clean

validate:
	@set -e; for app in $(APPS); do $(FORGE) app validate $$app $(HOST_FLAGS); done

pack:
	@mkdir -p dist
	@set -e; for app in $(APPS); do $(FORGE) app pack $$app -o dist $(HOST_FLAGS); done

install: pack
	@set -e; for pkg in dist/*.rustic; do $(FORGE) app install $$pkg --server $(SERVER); done

clean:
	rm -rf dist
