# Rustic apps

Source for Rustic apps that ship as `.rustic` packages. Each folder under
`apps/` is one app. `forge app pack` turns it into a package that Rustic
Studio's **Install app** button, or `forge app install`, installs into Forge.

The apps that ship with Studio today are seeded from its own
`electron-resources/rustic-seed` folder and are not part of this repo.

## Layout

```
apps/<app>/
  rustic-app.yaml        manifest: id, version, listing, engines, blueprint
  listing/description.md long description shown before install
  blueprint/guild.yaml   the GuildSpec, split into modular YAML
  blueprint/...          agents, routes, launch form, intro
  prompts/               prompts pulled in with !code
  assets/                icon and screenshots
  registry.yaml          optional: agent registry entries the app adds
  profiles.yaml          optional: dependency profiles the app adds
  agents.json            optional: catalog entries for the agents it adds
```

Blueprint YAML can use two tags:

- `!include file.yaml` inserts another YAML file.
- `!code file.md` inserts a text file as a string (prompts, JSONata).

Paths are relative to the file that uses them and must stay inside the app
folder.

An app only needs `registry.yaml`, `profiles.yaml` and `agents.json` when it
uses agents or dependency profiles the host doesn't already have. Profiles
must not contain secrets: name them under `requirements` and the install
review asks the user for them.

## Commands

```bash
forge app init apps/my-app --template chat --id com.example.my-app --name "My App"
forge app validate apps/my-app
forge app pack apps/my-app -o dist
forge app inspect dist/com.example.my-app-0.1.0.rustic
forge app install dist/com.example.my-app-0.1.0.rustic --server http://localhost:9090
```

`make validate`, `make pack` and `make install` run these for every app.
`make install` installs the packages already in `dist/` (run `make pack`
first); it never repacks, so it installs signed packages as signed.

## Host configuration

Apps are checked against the host they install into: agent classes against
its agent registry, launch-form profiles against its dependency profiles.
Starter Chat's agent class comes from Rustic Studio's registry, so packing
fails without it. `host/` holds copies of Studio's files from
`rustic-ui/electron-resources/rustic-forge-conf/`, and the Makefile uses them
by default:

| File | Makefile variable | Used by |
| --- | --- | --- |
| `host/forge-agent-registry.yaml` | `REGISTRY` | `validate`, `pack` |
| `host/agent-dependencies.yaml` | `DEPENDENCY_CONFIG` | `validate`, `pack` |
| `host/trusted-publishers.yaml` | `TRUST` | `verify`, and the release workflow |

When Studio changes any of these files, copy them over in the same change.
To check, with a rustic-ui checkout next to this repo (or anywhere, with
`STUDIO_CONF`):

```bash
make check-host
make check-host STUDIO_CONF=~/src/rustic-ui/electron-resources/rustic-forge-conf
```

It prints a diff and fails if any file differs. To check against other host
files, override the variables, for example
`make validate REGISTRY=path/to/registry.yaml DEPENDENCY_CONFIG="mine.yaml host/agent-dependencies.yaml"`
(several dependency files are allowed, highest priority first).

A warning that the `llm` profile isn't in the dependency config is expected:
Studio creates that profile at runtime from the model the user picks.

## Locks and SBOM

`forge app pack` locks the Python packages each agent runs. For every agent
environment it resolves the agent's packages with uv and writes
`locks/<agent>.txt`, every line pinned with hashes, plus one CycloneDX SBOM,
`sbom.cdx.json`, for the whole package. Packages that Rustic itself provides
(`rusticai-forge`, `rusticai-core` and their dependencies) are listed in the
SBOM as provided by the host and left out of the locks. Forge then installs
exactly the locked packages, with hashes checked, when the app launches.

Packing needs network access the first time. `make pack PACK_FLAGS=--no-lock`
packs without locks; such apps resolve their packages at launch, as before.

```bash
forge app sbom dist/ai.dragonscale.starter-chat-0.1.0.rustic          # packages and licences
forge app sbom dist/ai.dragonscale.starter-chat-0.1.0.rustic --check  # plus known vulnerabilities (OSV)
```

## Signing

A signature covers `manifest.json`, which lists the hash of every other
file. Studio shows who signed a package. What it installs depends on
Forge's app trust mode (`--app-trust-mode` / `FORGE_APP_TRUST_MODE`):

- **warn** (the default): unsigned packages, and packages signed by someone
  Forge doesn't trust, install with a warning in the install review.
- **signed**: only signed packages install, and an update must be signed by
  the same signer as the installed version.
- **trusted**: only packages verified for their app id, by the trust store
  or the publisher's domain, install.

A package whose signature doesn't match its contents is refused in every
mode.

Releases are signed in CI by `.github/workflows/release.yml` with Sigstore:
pushing a `v*` tag packs every app, signs it with the workflow's own
identity (no key to keep) and attaches the packages to a GitHub release.
Studio's `trusted-publishers.yaml` trusts exactly that workflow on tags, so
those packages show as "Verified: Dragonscale".

`make verify` checks that every package in `dist/` is signed by a publisher
in `TRUST` (by default `host/trusted-publishers.yaml`) and fails otherwise.
`make verify VERIFY_REQUIRE=signed` only checks that the signatures are
valid, for packages signed with your own key or identity, or point `TRUST`
at a trust store that has it. `make sign` replaces any signatures a package
already has.

To sign by hand with an Ed25519 key:

```bash
forge app keygen -o ~/.rustic/dragonscale        # once; keep the .key file secret
make pack
make sign KEY="$HOME/.rustic/dragonscale.key"
make verify TRUST=path/to/trusted-publishers.yaml
```

A key only verifies once its public key (the `.pub` file) is in a trust
store or the publisher's `https://<domain>/.well-known/rustic-publisher.json`.

To sign by hand with Sigstore, sign in through the browser:

```bash
make pack
make sign SIGSTORE=1
```

In a terminal, `forge app sign --sigstore` opens a browser to sign in with
GitHub, Google or Microsoft (add `--oidc-provider github` to skip the
choice). Your email address goes into the signing certificate and Sigstore's
public log, where it stays. Studio shows such a package as unverified unless
your identity is in its trust store; official releases come from CI.

## Releases

The release workflow runs in three jobs, so the signing identity is never
available while app code or package installers run:

1. **pack** (read-only token, no saved git credentials) checks that the
   tagged commit is on the default branch, then validates, packs and lists
   the SBOM of every app.
2. **sign** (only the OIDC token) waits for approval in the `release`
   environment, then runs only `forge app sign --sigstore --replace` and
   `forge app verify --require verified` against `host/trusted-publishers.yaml`.
3. **release** (contents write) creates the GitHub release with the signed
   packages.

Anyone who can push a `v*` tag can run this workflow, and the workflow file
that runs is the one at the tagged commit, so the default-branch check alone
doesn't stop a tag on another commit. These repository settings are
required before the first release:

- **Tag ruleset.** Settings, Rules, Rulesets: a tag ruleset targeting `v*`
  that restricts creation, update and deletion, with only the maintainers
  (or a maintainers team) in the bypass list.
- **Protected environment.** Settings, Environments: an environment named
  `release` with required reviewers (maintainers), "Prevent self-review"
  on, and deployment branches and tags limited to the `v*` tag pattern. The
  sign job can't get an OIDC token until a reviewer approves it.

The workflow downloads the Forge CLI release named by `FORGE_VERSION` and
checks it against that release's `checksums.txt`. It must be a Forge
release that has `forge app sign` and `forge app verify --require`.

Steps:

1. Bump `version` in each changed app's `rustic-app.yaml` and merge to `main`.
2. Tag the merge commit on `main`: `git tag v1.2.3 && git push origin v1.2.3`.
3. Approve the `sign` job in the Actions tab.

## Versions

Bump `version` in `rustic-app.yaml` for every release. Forge installs each
version once; installing the same id and version again is refused.

Installing a newer version doesn't change existing chats: each chat stays on
the version it was launched from until the person who started it updates it.
New chats use the newest installed version. Agents an update keeps keep their
memory, so a new version of an agent must read what its earlier versions
wrote.

Say what changed in `listing.release_notes`. Rustic shows it when people
install the new version and when they update a chat to it:

```yaml
listing:
  name: Starter Chat
  release_notes: |
    Answers now cite their sources.
```

When `release_notes` is set and `engines.forge` isn't, `forge app pack` adds
`engines.forge: ">=<its own version>"`, so a Forge too old to show the notes
refuses the package instead of ignoring them.

## Apps

| App | Id | What it is |
| --- | --- | --- |
| Starter Chat | `ai.dragonscale.starter-chat` | One assistant on the model you pick. A starting point for new apps. |
