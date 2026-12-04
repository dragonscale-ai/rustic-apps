# Build and install the Rustic apps in apps/.
#
#   make validate          check every app
#   make pack              write dist/<id>-<version>.rustic for every app,
#                          with locked agent packages and an SBOM
#   make sign KEY=...      sign every packed app with an Ed25519 key
#   make sign SIGSTORE=1   sign keylessly with Sigstore (CI, or a browser sign-in)
#   make verify            check that every packed app is signed by a trusted
#                          publisher (VERIFY_REQUIRE=signed only checks that
#                          the signatures are valid)
#   make sbom              list every packed app's packages
#   make install           install every packed app into a running Forge
#   make check-host        compare host/ with a Rustic Studio checkout
#   make check-seed        check that Studio's seed blueprints match the apps
#                          they were moved from (see studio-seed.json)
#   make seed              write Studio's seed blueprints from the apps, into
#                          SEED_OUT (default build/seed)
#   make releases          write REPO's releases to build/releases.jsonl
#                          (needs gh, signed in)
#   make unreleased        list the apps whose version no release has
#                          published: what the next release packs
#   make unlisted          list the apps store/store.yaml leaves out, which
#                          releases don't pack
#   make check-versions    fail if an app changed since a release published
#                          its version, without bumping the version
#   make store-icons       write the icon Studio draws for each app to
#                          store/assets/app-icons (needs Node and DiceBear:
#                          DICEBEAR=../rustic-ui/node_modules)
#
# A release publishes each app version once (see README, "Releases"). To
# pack only the apps the next release would publish:
#   make pack APPS="$(make -s unreleased)"
#
# sign, verify, sbom and install work on the packages already in dist/ and
# fail if there are none. They never repack, so a signed package stays
# signed. Signing replaces a package's existing signatures.
#
# Packing locks agent packages, which needs network access (or a warm uv
# cache). PACK_FLAGS=--no-lock packs without locks, for offline builds.
#
# FORGE is the forge binary. REGISTRY and DEPENDENCY_CONFIG are the host
# configuration that agent classes and launch-form profiles are checked
# against; they default to the copies of Rustic Studio's files in host/.
# DEPENDENCY_CONFIG may list several files, highest priority first. TRUST is
# the trusted publishers file `make verify` checks against; it defaults to
# the copy of Studio's trusted-publishers.yaml in host/.

FORGE ?= forge
SERVER ?= http://localhost:9090
REGISTRY ?= host/forge-agent-registry.yaml
DEPENDENCY_CONFIG ?= host/agent-dependencies.yaml
PACK_FLAGS ?=
KEY ?=
SIGSTORE ?=
TRUST ?= host/trusted-publishers.yaml
VERIFY_REQUIRE ?= verified
# Studio's forge configuration, for check-host.
STUDIO_CONF ?= ../rustic-ui/electron-resources/rustic-forge-conf
HOST_FILES := forge-agent-registry.yaml agent-dependencies.yaml trusted-publishers.yaml
# Studio's seed blueprints, for check-seed, and where `make seed` writes them.
STUDIO_SEED ?= ../rustic-ui/electron-resources/rustic-seed/blueprints
SEED_OUT ?= build/seed
PYTHON ?= python3
# The repository whose releases unreleased and check-versions compare with.
REPO ?= rustic-ai/rustic-apps
RELEASES := build/releases.jsonl
# A node_modules folder with DiceBear, for store-icons; empty uses Node's own lookup.
DICEBEAR ?=

APPS ?= $(patsubst %/rustic-app.yaml,%,$(wildcard apps/*/rustic-app.yaml))
HOST_FLAGS := $(if $(REGISTRY),--registry "$(REGISTRY)") $(foreach f,$(DEPENDENCY_CONFIG),--dependency-config "$(f)")
SIGN_FLAGS := $(if $(KEY),--key "$(KEY)",$(if $(SIGSTORE),--sigstore))
TRUST_FLAGS := $(if $(TRUST),--trust "$(TRUST)")

# Sets "$@" to the packages in dist/, or fails if there are none.
PACKAGES = set -- dist/*.rustic; test -e "$$1" || { echo "no packages in dist/: run make pack first" >&2; exit 1; }

.PHONY: validate pack sign verify sbom install check-host seed-packages check-seed seed releases unreleased unlisted check-versions store-icons clean

validate:
	@set -e; for app in $(APPS); do "$(FORGE)" app validate "$$app" $(HOST_FLAGS); done

pack:
	@mkdir -p dist
	@set -e; for app in $(APPS); do "$(FORGE)" app pack "$$app" -o dist $(HOST_FLAGS) $(PACK_FLAGS); done

sign:
	@test -z "$(KEY)" || test -z "$(SIGSTORE)" || { echo "set KEY or SIGSTORE, not both" >&2; exit 1; }
	@test -n "$(KEY)$(SIGSTORE)" || { echo "set KEY=<file.key> or SIGSTORE=1" >&2; exit 1; }
	@set -e; $(PACKAGES); for pkg in "$$@"; do "$(FORGE)" app sign "$$pkg" $(SIGN_FLAGS) --replace; done

verify:
	@set -e; $(PACKAGES); for pkg in "$$@"; do echo "$$pkg"; "$(FORGE)" app verify "$$pkg" --require "$(VERIFY_REQUIRE)" $(TRUST_FLAGS); done

sbom:
	@set -e; $(PACKAGES); for pkg in "$$@"; do echo "$$pkg"; "$(FORGE)" app sbom "$$pkg"; done

install:
	@set -e; $(PACKAGES); for pkg in "$$@"; do "$(FORGE)" app install "$$pkg" --server "$(SERVER)"; done

check-host:
	@test -d "$(STUDIO_CONF)" || { echo "$(STUDIO_CONF) not found: set STUDIO_CONF to rustic-ui/electron-resources/rustic-forge-conf" >&2; exit 1; }
	@status=0; for f in $(HOST_FILES); do diff -u "host/$$f" "$(STUDIO_CONF)/$$f" || status=1; done; \
	if [ "$$status" -ne 0 ]; then echo "host/ differs from $(STUDIO_CONF): copy the files over" >&2; fi; exit "$$status"

# Packs every app without locks into build/seed-packages, for the seed
# targets. Kept apart from dist/ so these unlocked packages are never
# signed or installed.
seed-packages:
	@rm -rf build/seed-packages && mkdir -p build/seed-packages
	@set -e; for app in $(APPS); do "$(FORGE)" app pack "$$app" -o build/seed-packages --no-lock $(HOST_FLAGS) >/dev/null; done

check-seed: seed-packages
	@test -d "$(STUDIO_SEED)" || { echo "$(STUDIO_SEED) not found: set STUDIO_SEED to rustic-ui/electron-resources/rustic-seed/blueprints" >&2; exit 1; }
	@$(PYTHON) tools/studio_seed.py check build/seed-packages "$(STUDIO_SEED)"

seed: seed-packages
	@$(PYTHON) tools/studio_seed.py write build/seed-packages "$(SEED_OUT)"

releases:
	@mkdir -p build
	@gh api --paginate "repos/$(REPO)/releases" \
	  --jq '.[] | {tag: .tag_name, draft: .draft, assets: [.assets[].name]}' > "$(RELEASES).tmp"
	@mv "$(RELEASES).tmp" "$(RELEASES)"

unreleased: releases
	@$(PYTHON) tools/release_plan.py unreleased "$(RELEASES)"

unlisted:
	@$(PYTHON) tools/release_plan.py unlisted

check-versions: releases
	@$(PYTHON) tools/release_plan.py check "$(RELEASES)"

store-icons:
	@node tools/store_icons.mjs $(DICEBEAR)

clean:
	rm -rf dist build
