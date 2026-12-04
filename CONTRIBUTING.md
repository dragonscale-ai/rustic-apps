# Contributing

This guide is for people who add or change apps in this repository. For how
a release is made and published, see [RELEASING.md](RELEASING.md).

## Prerequisites

- **Forge CLI**, 0.9.0 or later: the first release with `forge app sign`
  and `forge app verify --require`. Download it from
  [rustic-ai/forge releases](https://github.com/rustic-ai/forge/releases)
  and put `forge` on your `PATH`, or point the Makefile at it with
  `FORGE=/path/to/forge`.
- **uv**. `forge app pack` uses it to lock each agent's Python packages.
  CI uses uv 0.13.12.
- **Python 3**. The scripts in `tools/` use only the standard library. Set
  `PYTHON` if `python3` isn't the one you want.
- **make** and **git**.
- **gh**, signed in, for `make releases`, `make unreleased` and
  `make check-versions`.
- **Optional:** a [rustic-ui](https://github.com/rustic-ai/rustic-ui)
  checkout next to this repository, for `make check-host` and
  `make check-seed`, and Node with DiceBear 9.4.3 (rustic-ui's
  `node_modules` has it) for `make store-icons`.

Packing needs network access the first time, to resolve and download agent
packages. After that a warm uv cache is enough.

## Setup

```bash
git clone https://github.com/rustic-ai/rustic-apps.git
cd rustic-apps
git fetch --tags   # make check-versions compares apps with the release tags
make validate
```

If you work from a fork, also fetch the tags of `rustic-ai/rustic-apps`.
`make unreleased` and `make check-versions` compare with the releases of
`REPO`, which defaults to `rustic-ai/rustic-apps`, and `check-versions`
needs those release tags in your clone.

## Repository layout

```
apps/<app>/              one folder per app (see "How an app is built")
host/                    copies of Rustic Studio's Forge configuration
store/                   Rustic AI's app store site, built by store.yml
tools/                   scripts behind the Makefile targets
studio-seed.json         apps Studio still seeds, and their seed files
Makefile                 every local command; `make` targets loop over apps/
.github/workflows/       check.yml, release.yml, store.yml
.github/actions/forge/   installs a verified Forge CLI in CI
.github/CODEOWNERS       required reviewers
```

`dist/` (packages) and `build/` (release lists, seed output) are generated
and ignored by git. `make clean` removes both.

## How an app is built

Each folder under `apps/` is one app:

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

`apps/starter-chat` is the reference. It has every common part:

- `rustic-app.yaml` sets `schema: 1`, the `id` (reverse-DNS), `version`,
  `publisher`, `license`, the `listing` (name, tagline, descriptions,
  `great_for`, category, tags, icon), `engines.forge`, and the `blueprint`
  section (`entry`, `exposure`, `intro`, `starter_prompts`).
- `blueprint/guild.yaml` is the guild spec. It includes the launch form,
  the agents and the routes.
- `blueprint/launch-form.yaml` is the form shown at launch. Fields with
  `x-rustic-profile` pick a dependency profile (a model, file storage) and
  bind it to an agent's dependency. Values in `{{double braces}}` elsewhere
  in the blueprint come from this form.
- `blueprint/agents/<agent>.yaml` holds one agent each.
- `blueprint/routes.yaml` holds the routing steps; JSONata handlers live in
  `blueprint/routes/`.
- `prompts/` holds long prompts, and `assets/` the icon.

The apps converted from Studio's seed blueprints follow the same shape.
Their JSONata handlers are named
`blueprint/routes/<step>-<agent>-<message>.jsonata`.

Blueprint YAML can use two tags:

- `!include file.yaml` inserts another YAML file.
- `!code file.md` inserts a text file as a string (prompts, JSONata).

Paths are relative to the file that uses them and must stay inside the app
folder.

An app only needs `registry.yaml`, `profiles.yaml` and `agents.json` when it
uses agents or dependency profiles the host doesn't already have. No app
here uses them yet. Profiles must not contain secrets: name them under
`requirements` and the install review asks the user for them.

## Commands

The Forge commands for one app:

```bash
forge app init apps/my-app --template chat --id com.example.my-app --name "My App"
forge app validate apps/my-app
forge app pack apps/my-app -o dist
forge app inspect dist/com.example.my-app-0.1.0.rustic
forge app install dist/com.example.my-app-0.1.0.rustic --server http://localhost:9090
```

`validate` and `pack` also need the host configuration (see
[Host configuration](#host-configuration)); the Makefile passes it for you.

The Makefile runs them for every app, or for the folders in `APPS`:

| Target | What it does |
| --- | --- |
| `make validate` | Validates every app against the host configuration. |
| `make pack` | Writes `dist/<id>-<version>.rustic` for every app, with locks and an SBOM. |
| `make sbom` | Lists the packages of every package in `dist/`. |
| `make install` | Installs the packages in `dist/` into the Forge at `SERVER` (default `http://localhost:9090`). |
| `make sign` / `make verify` | Sign and check packages in `dist/`. See [RELEASING.md](RELEASING.md#signing-by-hand). |
| `make check-host` | Compares `host/` with Studio's files. |
| `make seed` / `make check-seed` | Write or check Studio's seed blueprints. |
| `make releases` | Writes `REPO`'s releases to `build/releases.jsonl`. |
| `make unreleased` | Lists the apps whose version no release has published. |
| `make unlisted` | Lists the apps `store/store.yaml` leaves out. |
| `make check-versions` | Fails if a published app changed without a version bump. |
| `make store-icons` | Writes the icon Studio draws for each app to `store/assets/app-icons`. |
| `make clean` | Removes `dist/` and `build/`. |

To work on one app only:

```bash
make validate APPS=apps/my-app
make pack APPS=apps/my-app
```

`make sign`, `make verify`, `make sbom` and `make install` work on every
package already in `dist/` and fail if there are none. They never repack,
so a signed package stays signed. Old packages in `dist/` are included too:
run `make clean` first when that matters.

## Adding a new app

1. Start from the chat template, the only one Forge has:

   ```bash
   forge app init apps/my-app --template chat --id ai.rustic.my-app --name "My App" --publisher "Rustic AI"
   ```

   Use an id under `ai.rustic.`. The trust store only vouches for
   `ai.rustic.` ids, so the release workflow's verify step fails on any
   other id.

2. Edit `rustic-app.yaml`: the listing, `version`, and the `blueprint`
   section. Pick a starting version, such as `0.1.0` or `1.0.0`.

3. Build the blueprint under `blueprint/`: agents in `blueprint/agents/`,
   routes in `blueprint/routes.yaml`, the launch form in
   `blueprint/launch-form.yaml`, prompts in `prompts/`. Use only agent
   classes in `host/forge-agent-registry.yaml` and profiles in
   `host/agent-dependencies.yaml`, or add `registry.yaml` and
   `profiles.yaml` to the app.

4. Validate and pack it:

   ```bash
   make validate APPS=apps/my-app
   make pack APPS=apps/my-app
   make sbom
   ```

5. Test it in Rustic Studio (see
   [Testing an app in Rustic Studio](#testing-an-app-in-rustic-studio)).

6. Write the icon the store shows when the app has none of its own, and
   commit it:

   ```bash
   make store-icons DICEBEAR=../rustic-ui/node_modules
   git add store/assets/app-icons/ai.rustic.my-app.svg
   ```

   It writes `store/assets/app-icons/<app id>.svg` for every app in
   `apps/`. With DiceBear 9.4.3 the files for existing apps come out the
   same; it warns if your DiceBear is another version.

7. Add a row for the app to the **Apps** table in [README.md](README.md).

8. If the app isn't ready to be published, add it under `unlisted` in
   `store/store.yaml` (see
   [Keeping an app unpublished](#keeping-an-app-unpublished)).

9. Open a pull request. The check workflow's summary should list the new
   app under "Next release".

## Changing an app and bumping its version

Bump `version` in an app's `rustic-app.yaml` whenever the app changes,
anywhere in its folder. A release publishes each app version once, and the
check workflow fails a pull request that changes a published app without a
new version. Forge installs each version once too; installing the same id
and version again is refused.

The check compares each published app's folder with the release tag that
published its version (`git diff <tag> HEAD -- apps/<app>`). Any difference
counts, including comments and whitespace.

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

For an app Studio still seeds, bump the **major** version. See
[Studio's seed blueprints](#studios-seed-blueprints).

To see what the next release would publish:

```bash
make -s unreleased
```

## Keeping an app unpublished

To keep an app in `apps/` without publishing it, add its id under
`unlisted` in `store/store.yaml`, with the reason, and merge:

```yaml
unlisted:
  ai.rustic.ui-component-demo: For trying UI components while developing.
```

Write one `<app id>: <reason>` line per app; `tools/release_plan.py` refuses
any other form.

Releases don't pack it (`make unlisted` lists these apps, and the check
workflow's summary names them), and the store leaves it out, including
versions an earlier release published: they stay in that release, but
Studio no longer sees them. People who installed it keep it, without
updates. The check, `make validate` and `make pack` still cover it. To
publish it again, remove it from the list; the next release packs it if
its version hasn't been published. `unlisted` needs Forge 0.9.2 or later,
which the store workflow uses once it's released.

## Locks and SBOM

`forge app pack` locks the Python packages each agent runs. For every agent
environment it resolves the agent's packages with uv and writes
`locks/<agent>.txt`, every line pinned with hashes, plus one CycloneDX SBOM,
`sbom.cdx.json`, for the whole package. Packages that Rustic itself provides
(`rusticai-forge`, `rusticai-core` and their dependencies) are listed in the
SBOM as provided by the host and left out of the locks. Forge then installs
exactly the locked packages, with hashes checked, when the app launches.

Locks are not kept in the repository. They are written into each package
every time it is packed, so to regenerate them, pack again:

```bash
make pack                       # every app
make pack APPS=apps/my-app      # one app
```

Packing needs network access the first time. `make pack PACK_FLAGS=--no-lock`
packs without locks; such apps resolve their packages at launch, as before.
Release builds always lock.

To read a package's SBOM:

```bash
make sbom                                                          # every package in dist/
forge app sbom dist/ai.rustic.starter-chat-0.1.0.rustic            # packages and licences
forge app sbom dist/ai.rustic.starter-chat-0.1.0.rustic --check    # plus known vulnerabilities (OSV)
```

`--check` sends package names and versions to osv.dev.

## Running the checks CI runs

The check workflow (`.github/workflows/check.yml`) runs on every pull
request to `main` and every push to `main`. Its one job, `apps`, runs these
steps, which you can run locally in the same order:

```bash
git fetch --tags
make check-versions   # a published app changed without a version bump?
make -s unreleased    # what the next release would publish
make -s unlisted      # apps the store leaves out
make validate         # every app validates against host/
make pack             # every app packs, with locks
make seed             # Studio's seed blueprints build
```

CI also installs Forge with `.github/actions/forge`: the latest Forge
release, or the version in the `FORGE_VERSION` repository variable (see
[RELEASING.md](RELEASING.md#forge-in-ci)).

Two checks are not in CI because they need a rustic-ui checkout. Run them
when you touch `host/` or a seeded app:

```bash
make check-host
make check-seed
```

## Testing an app in Rustic Studio

1. Pack the app. `PACK_FLAGS=--no-lock` is faster while you iterate:

   ```bash
   make pack APPS=apps/my-app
   ```

2. In Rustic Studio, open the App Store, click **Install App** and pick
   `dist/<id>-<version>.rustic`. Or install it into a running Forge from the
   command line:

   ```bash
   forge app install dist/ai.rustic.my-app-0.1.0.rustic --server http://localhost:9090
   make install SERVER=http://localhost:9090   # every package in dist/
   ```

3. Launch it and try it in a chat.

A local package is unsigned. In Forge's default app trust mode, `warn`, it
installs with a warning in the install review. In the `signed` and
`trusted` modes it is refused unless you sign it (see
[RELEASING.md](RELEASING.md#signing-by-hand)).

Forge installs each id and version once. To install a change again, give
it a new version first.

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
Studio creates that profile at runtime from the model the user picks. So
are warnings about the local model profiles Multi-LLM Guild and Uniko
Research Guild default to (`llm_local_qwen3_5_*`, `uniko_local_bge_small`),
which Studio also adds at runtime.

`host/trusted-publishers.yaml` decides which signatures count as Rustic AI.
A change to it needs a code owner's review, and it republishes the store.

## Studio's seed blueprints

The source of every app that ships with Rustic Studio lives here. Studio
still seeds 12 of them as blueprint JSON from its own
`electron-resources/rustic-seed/blueprints` folder rather than installing
packages, because bundled packages must be signed by a trusted publisher
and none can sign them yet. Until it switches, those JSON files are built
from the sources here.

`studio-seed.json` maps each app Studio still seeds to its file in
`rustic-ui/electron-resources/rustic-seed/blueprints`. Change the app here,
then write the seed file and copy it to Studio in the same change:

```bash
make seed                 # writes build/seed/<file>.json for every seeded app
make check-seed           # fails if Studio's files differ from the apps
make check-seed STUDIO_SEED=~/src/rustic-ui/electron-resources/rustic-seed/blueprints
```

`make seed` writes to `SEED_OUT` (default `build/seed`). Both pack the apps
without locks into `build/seed-packages` (never `dist/`) and read
`blueprint.json` from each package. Studio labels seed versions `vN`, so
version `N.0.0` here is written as `vN`; Studio uses the label and the name
to tell whether a blueprint is already seeded, so bump the major version
when a seeded app changes. A blueprint with no exposure counts as
`private`, as Forge stores it.

The apps were converted from those JSON files once: prompts longer than a
few lines went to `prompts/`, and JSONata handlers to
`blueprint/routes/<step>-<agent>-<message>.jsonata`. `make check-seed`
showed every converted blueprint identical to the original.

## Changing the store site

`store/` is the app store site. The packages it lists come from the
releases; the files here are its settings and look. A change to `store/`,
to `host/trusted-publishers.yaml` or to `.github/workflows/store.yml`
republishes the store when it is merged to `main`. See
[RELEASING.md](RELEASING.md#the-app-store) for how it is built.

- `store/store.yaml`: the store's name, where its packages come from,
  withdrawn (`yanked`) versions with the reason Studio shows, and
  `unlisted` apps.
- `store/about.md`, `store/index.md`, `store/_config.yml`: the rest of the
  site.

The site looks like Studio's App Store page, with Studio's default theme
(`rusticLightTheme` in `@rustic-ai/ui-components`, which the desktop app
uses; it has no dark mode), its header, Inter type and cards (rustic-ui
`src/pages/marketplace.tsx` and `src/components/storeAppCard`):

- `store/_sass/store-variables.scss`: the kit theme's colors, radius and
  font, set to Studio's.
- `store/_sass/studio.scss` and `store/assets/css/store.scss`: Studio's type
  scale, header, buttons, chips, grid and cards, on top of the kit's
  styles.
- `store/assets/store-icon.png`: Rustic's mark from Studio (rustic-ui
  `public/rustic-logo-icon.png`), the store's icon in `store.yaml`.
- `store/_includes/head-custom.html`: loads Inter and Material Symbols, as
  Studio does.
- `store/_includes/app-card.html`: Studio's app card, in place of the kit's.
  Keep its `data-app`, `data-category` and `data-text` attributes: the
  theme's search uses them.
- `store/_layouts/app.html`: the kit's app page, copied to show the app
  icon below. Bring it up to date when the kit pin in `store.yml` moves.
- `store/assets/app-icons/<app id>.svg`: for an app without an icon, the
  avatar Studio draws for it (DiceBear "shapes", seeded with the app id).
  After adding an app, run `make store-icons DICEBEAR=../rustic-ui/node_modules`
  (Node, and DiceBear 9.4.3 as in Studio) and commit the new file.

## Commits and pull requests

- Branch off `main` and open a pull request to `main`. Nobody can push to
  `main` directly.
- Write the commit subject as a short imperative sentence in plain
  English, such as "Keep apps in the repository without publishing them".
  An area prefix is fine when it helps (`ci:`, `store:`). The history does
  not use Conventional Commits.
- Use the body to say why, and list the changes as bullets when there are
  several.
- Keep one change per pull request. Bump the version of every app it
  changes, and copy changed seed blueprints and host files to rustic-ui in
  the same change.
- Run the checks above before you push.

## Review

`.github/CODEOWNERS` names the maintainers who review every file. Their
review decides what gets signed as a Rustic AI app, so `.github/` and
`host/trusted-publishers.yaml` are listed on their own.

The `main` branch ruleset requires:

- a pull request approved by a code owner after its last push;
- every review thread resolved;
- no force pushes and no deletion of `main`.

Nobody can bypass it.

The check workflow must pass. Workflows from outside contributors' pull
requests wait for a maintainer's approval before they run.

Actions in workflows must be pinned to a full commit SHA, and only GitHub's
own actions and `astral-sh/setup-uv`, `ruby/setup-ruby` and
`rustic-ai/rustic-store-kit` may run. A maintainer has to allow a new action
in the repository settings before a workflow can use it. Dependabot
(`.github/dependabot.yml`) proposes weekly updates to the pins.

## Reporting security issues

Don't open a public issue for a vulnerability. Report it privately through
the repository's **Security** tab, **Report a vulnerability**:
<https://github.com/rustic-ai/rustic-apps/security/advisories/new>.

Report other problems with an app in
[the issues](https://github.com/rustic-ai/rustic-apps/issues).
