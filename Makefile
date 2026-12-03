# Build and install the Rustic apps in apps/.
#
#   make validate          check every app
#   make pack              write dist/<id>-<version>.rustic for every app,
#                          with locked agent packages and an SBOM
#   make sign KEY=...      sign every packed app with an Ed25519 key
#   make sign SIGSTORE=1   sign keylessly with Sigstore (CI, or a browser sign-in)
#   make verify            check every packed app's signatures
#   make install           install every packed app into a running Forge
#
# Packing locks agent packages, which needs network access (or a warm uv
# cache). PACK_FLAGS=--no-lock packs without locks, for offline builds.
#
# FORGE is the forge binary. Point REGISTRY and DEPENDENCY_CONFIG at the host
# configuration to check agent classes and launch-form profiles against it,
# for example Rustic Studio's electron-resources/rustic-forge-conf.

FORGE ?= forge
SERVER ?= http://localhost:9090
REGISTRY ?=
DEPENDENCY_CONFIG ?=
PACK_FLAGS ?=
KEY ?=
SIGSTORE ?=
TRUST ?=

APPS := $(patsubst %/rustic-app.yaml,%,$(wildcard apps/*/rustic-app.yaml))
HOST_FLAGS := $(if $(REGISTRY),--registry $(REGISTRY)) $(if $(DEPENDENCY_CONFIG),--dependency-config $(DEPENDENCY_CONFIG))
SIGN_FLAGS := $(if $(KEY),--key $(KEY),$(if $(SIGSTORE),--sigstore))
TRUST_FLAGS := $(if $(TRUST),--trust $(TRUST))

.PHONY: validate pack sign verify sbom install clean

validate:
	@set -e; for app in $(APPS); do $(FORGE) app validate $$app $(HOST_FLAGS); done

pack:
	@mkdir -p dist
	@set -e; for app in $(APPS); do $(FORGE) app pack $$app -o dist $(HOST_FLAGS) $(PACK_FLAGS); done

sign:
	@test -n "$(SIGN_FLAGS)" || { echo "set KEY=<file.key> or SIGSTORE=1" >&2; exit 1; }
	@set -e; for pkg in dist/*.rustic; do $(FORGE) app sign $$pkg $(SIGN_FLAGS); done

verify:
	@set -e; for pkg in dist/*.rustic; do echo "$$pkg"; $(FORGE) app verify $$pkg $(TRUST_FLAGS); done

sbom:
	@set -e; for pkg in dist/*.rustic; do echo "$$pkg"; $(FORGE) app sbom $$pkg; done

install: pack
	@set -e; for pkg in dist/*.rustic; do $(FORGE) app install $$pkg --server $(SERVER); done

clean:
	rm -rf dist
