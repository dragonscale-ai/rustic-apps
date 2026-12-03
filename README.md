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

`make validate`, `make pack` and `make install` run these for every app. To
check apps against Studio's agent registry and dependency profiles:

```bash
make validate REGISTRY=../rustic-ui/electron-resources/rustic-forge-conf/forge-agent-registry.yaml \
  DEPENDENCY_CONFIG=../rustic-ui/electron-resources/rustic-forge-conf/agent-dependencies.yaml
```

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
file. Studio shows who signed a package, and installs only packages whose
signature matches.

Releases are signed in CI by `.github/workflows/release.yml` with Sigstore:
pushing a `v*` tag packs every app, signs it with the workflow's own
identity (no key to keep) and attaches the packages to a GitHub release.
Studio's `trusted-publishers.yaml` trusts exactly that workflow on tags, so
those packages show as "Verified: Dragonscale".

To sign by hand with an Ed25519 key:

```bash
forge app keygen -o ~/.rustic/dragonscale        # once; keep the .key file secret
make pack
make sign KEY=~/.rustic/dragonscale.key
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

## Versions

Bump `version` in `rustic-app.yaml` for every release. Forge installs each
version once; installing the same id and version again is refused.

## Apps

| App | Id | What it is |
| --- | --- | --- |
| Starter Chat | `ai.dragonscale.starter-chat` | One assistant on the model you pick. A starting point for new apps. |
