# Rustic apps

Source for Rustic apps that ship as `.rustic` packages. Each folder under
`apps/` is one app. `forge app pack` turns it into a package that Rustic
Studio's **Install app** button, or `forge app install`, installs into Forge.

Signed releases are listed in Rustic AI's app store,
<https://apps.rustic.ai/>, which is built from `store/`
after each release (see [App store](#app-store)). Studio adds that store by
default, so new releases show up in its App Store.

The source of every app that ships with Rustic Studio lives here. Studio
still seeds 12 of them as blueprint JSON from its own
`electron-resources/rustic-seed/blueprints` folder rather than installing
packages, because bundled packages must be signed by a trusted publisher
and none can sign them yet. Until it switches, those JSON files are built
from the sources here: see [Studio's seed blueprints](#studios-seed-blueprints).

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
Studio creates that profile at runtime from the model the user picks. So
are warnings about the local model profiles Multi-LLM Guild and Uniko
Research Guild default to (`llm_local_qwen3_5_*`, `uniko_local_bge_small`),
which Studio also adds at runtime.

## Studio's seed blueprints

`studio-seed.json` maps each app Studio still seeds to its file in
`rustic-ui/electron-resources/rustic-seed/blueprints`. Change the app here,
then write the seed file and copy it to Studio in the same change:

```bash
make seed                 # writes build/seed/<file>.json for every seeded app
make check-seed           # fails if Studio's files differ from the apps
make check-seed STUDIO_SEED=~/src/rustic-ui/electron-resources/rustic-seed/blueprints
```

Both pack the apps without locks into `build/seed-packages` (never `dist/`)
and read `blueprint.json` from each package. Studio labels seed versions
`vN`, so version `N.0.0` here is written as `vN`; Studio uses the label and
the name to tell whether a blueprint is already seeded, so bump the major
version when a seeded app changes. A blueprint with no exposure counts as
`private`, as Forge stores it.

The apps were converted from those JSON files once: prompts longer than a
few lines went to `prompts/`, and JSONata handlers to
`blueprint/routes/<step>-<agent>-<message>.jsonata`. `make check-seed`
showed every converted blueprint identical to the original.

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
forge app sbom dist/ai.rustic.starter-chat-0.1.0.rustic          # packages and licences
forge app sbom dist/ai.rustic.starter-chat-0.1.0.rustic --check  # plus known vulnerabilities (OSV)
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
a release packs each app with a new version, signs it with the workflow's
own identity at the release tag (no key to keep) and attaches the packages
to a GitHub release (see [Releases](#releases)).
Studio's `trusted-publishers.yaml` trusts exactly that workflow on tags, so
those packages show as "Verified: Rustic AI".

`make verify` checks that every package in `dist/` is signed by a publisher
in `TRUST` (by default `host/trusted-publishers.yaml`) and fails otherwise.
`make verify VERIFY_REQUIRE=signed` only checks that the signatures are
valid, for packages signed with your own key or identity, or point `TRUST`
at a trust store that has it. `make sign` replaces any signatures a package
already has.

To sign by hand with an Ed25519 key:

```bash
forge app keygen -o ~/.rustic/rustic-ai        # once; keep the .key file secret
make pack
make sign KEY="$HOME/.rustic/rustic-ai.key"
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

A release publishes the apps whose version no earlier release has
published. Each app version is published exactly once: packages are signed
when they are published, signatures differ every time, and the app store
refuses two different packages with the same id and version. So:

- To publish a change to an app, bump `version` in its `rustic-app.yaml`
  (see [Versions](#versions)).
- A release packs and signs only the apps with a new version, and leaves
  every other app as its earlier release published it.
- A release with nothing new to publish stops before it creates a tag.
- A release never packs an app listed under `unlisted` in
  `store/store.yaml` (see [App store](#app-store)).
- On every pull request, the check workflow fails if an app changed since
  a release published its version without a version bump, and its summary
  lists what the next release would publish. `make unreleased` and
  `make check-versions` do the same locally (they need `gh`, signed in).

Steps:

1. Bump the version of each app to publish and merge the pull request to
   `main`.
2. Open the Actions tab, pick **release**, and **Run workflow** on `main`,
   with the release's version or empty for the next patch version (1.0.0
   for the first release). The release's version only names the release;
   each app keeps its own version.
3. Another maintainer approves the `sign` job of the run at the tag.
4. The same run publishes the packages to the app store.

The run on `main` lists the apps to publish, checks that an administrator
started it, creates the `v<version>` tag and starts the workflow again at
the tag. Pushing a `v*` tag yourself starts that run directly. The run at
the tag works in jobs with only the permissions each needs, so the signing
identity is never available while app code or package installers run:

1. **plan** (read-only) checks that no published app changed without a
   version bump and lists the apps with a new version.
2. **authorize** finds who started the release and stops unless they are a
   repository admin.
3. **pack** (read-only token, no saved git credentials) checks that the
   tagged commit is on `main`, validates every app, and packs and lists the
   SBOM of the planned ones.
4. **sign** (only the OIDC token) waits for approval in the `release`
   environment, then runs only `forge app sign --sigstore --replace` and
   `forge app verify --require verified` against `host/trusted-publishers.yaml`.
5. **release** (contents write) creates the GitHub release with the signed
   packages, listing the apps it publishes.
6. **store** runs the store workflow (see [App store](#app-store)). If the
   store fails to build, the release run fails, and re-running the failed
   job retries it.

Anyone with write access can create a `v*` tag, and the workflow file that
runs is the one at the tagged commit, so the checks below decide what gets
signed. The repository is set up so that only reviewed code on `main` is
signed, and only when an admin starts the release and a maintainer
approves it:

- **Who released.** The `authorize` job stops unless the person who started
  the release (who pushed the tag, or ran the workflow from the Actions
  tab) is a repository admin.
- **Tags.** "Release tags: immutable" stops everyone, admins included, from
  moving or deleting a `v*` tag, so a signed tag always names the commit it
  was signed from. The `pack` job refuses a tag that isn't on `main`. There
  is no rule limiting who can create tags, because the release workflow
  creates them with its own token, which GitHub doesn't allow as a ruleset
  bypass.
- **Protected environment.** The `release` environment needs approval from
  one of the maintainers, admins can't bypass it, and it only runs for `v*`
  tags. The sign job can't get an OIDC token until a reviewer approves it.
- **`main`.** The "main" branch ruleset requires a pull request approved by
  a code owner (`.github/CODEOWNERS`) after its last push, with every
  review thread resolved, and blocks force pushes and deletion. Nobody can
  bypass it.
- **Actions.** Workflows get a read-only token unless a job asks for more,
  and can't approve pull requests. Only GitHub's own actions and
  `astral-sh/setup-uv`, `ruby/setup-ruby` and `rustic-ai/rustic-store-kit`
  may run, pinned to a full commit SHA: allow a new action in Settings,
  Actions before using it. Dependabot (`.github/dependabot.yml`) proposes
  updates to the pins. Workflows from outside contributors' pull requests
  wait for a maintainer's approval.
- **Releases** are immutable: once published, their packages can't be
  replaced.

### Forge

The check and release workflows install Forge with
`.github/actions/forge`: the latest Forge release, so a new Forge needs no
change here. Each download is checked against that release's
`checksums.txt` and its build provenance attestation, which proves Forge's
release workflow built it (`gh attestation verify`; 0.9.0 predates
attestations and gets a warning instead). Releases older than 0.9.0, the
first with `forge app sign` and `forge app verify --require`, are refused.
A release run picks the version once, in the pack job, and the sign job
installs the same archive, checked by its SHA-256. The job summary names
the version used.

To hold Forge at a version, for example while a new release breaks packing,
set the repository variable `FORGE_VERSION` (Settings, Secrets and
variables, Actions, Variables) to it, such as `0.9.1`. Delete the variable
to go back to the latest release.

## App store

`store/` is Rustic AI's app store, published with GitHub Pages at
<https://apps.rustic.ai/>. It lists every signed package
attached to a release of this repository. The store workflow
(`.github/workflows/store.yml`) builds it with
[rustic-store-kit](https://github.com/rustic-ai/rustic-store-kit): it runs
`forge store export`, then Jekyll, and publishes the site.

- `store/store.yaml`: the store's name, where its packages come from, and
  withdrawn (`yanked`) versions with the reason Studio shows.
- `store/about.md`, `store/index.md`, `store/_config.yml`: the rest of the
  site.
- The pages call a publisher verified using `host/trusted-publishers.yaml`,
  the trust store Studio ships, and the build fails on a package that isn't
  verified.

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
- `store/_layouts/app.html`: the kit's app page, copied to show the app
  icon below. Bring it up to date when the kit pin in `store.yml` moves.
- `store/assets/app-icons/<app id>.svg`: for an app without an icon, the
  avatar Studio draws for it (DiceBear "shapes", seeded with the app id).
  After adding an app, run `make store-icons DICEBEAR=../rustic-ui/node_modules`
  (Node, and DiceBear 9.4.3 as in Studio) and commit the new file.

The store workflow always builds `main`'s `store/`. It runs as the last job
of every release, when a change to `store/` or the trust store is merged to
`main`, and by hand from the Actions tab.

Repository settings: Pages with source **GitHub Actions**, custom domain
`apps.rustic.ai` with **Enforce HTTPS** on; the `github-pages` environment
allowing the `main` branch and `v*` tags, since the release run at the tag
deploys it; and the two actions above allowed. The domain needs a CNAME
record from `apps.rustic.ai` to `rustic-ai.github.io`. The old address,
`rustic-ai.github.io/rustic-apps/`, redirects to it, but Forge only follows
catalog redirects that stay on the same host, so Studio uses
`https://apps.rustic.ai/` directly.

To withdraw a version, add it under `yanked` in `store/store.yaml` and merge
the pull request; the store republishes on its own. The package stays in
its release, and Studio tells people running it why it was withdrawn.

To keep an app in `apps/` without publishing it, add its id under
`unlisted` in `store/store.yaml`, with the reason, and merge:

```yaml
unlisted:
  ai.rustic.ui-component-demo: For trying UI components while developing.
```

Releases don't pack it (`make unlisted` lists these apps, and the check
workflow's summary names them), and the store leaves it out, including
versions an earlier release published: they stay in that release, but
Studio no longer sees them. People who installed it keep it, without
updates. The check, `make validate` and `make pack` still cover it. To
publish it again, remove it from the list; the next release packs it if
its version hasn't been published. `unlisted` needs Forge 0.9.2 or later,
which the store workflow uses once it's released.

## Versions

Bump `version` in an app's `rustic-app.yaml` whenever the app changes: a
release publishes each app version once, and the check workflow fails a
pull request that changes a published app without a new version. Forge
installs each version once too; installing the same id and version again is
refused.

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
| Starter Chat | `ai.rustic.starter-chat` | One assistant on the model you pick. A starting point for new apps. |
| Data Analyst Assistant | `ai.rustic.data-analyst` | Analyses uploaded CSV files with a ReAct agent. Seeded by Studio from `react_data_analyst.json`. |
| Debate Simulator | `ai.rustic.debate-simulator` | Two AI actors debate a topic while a third checks facts. Seeded by Studio from `debate_simulator_blueprint.json`. |
| LLM Council | `ai.rustic.llm-council` | Several models answer, review each other, and a chair combines them. Seeded by Studio from `llm_council.json`. |
| Multi-LLM Guild | `ai.rustic.multi-llm` | Compares answers from the model profiles you configure. Seeded by Studio from `multi_llm_blueprint.json`. |
| PaperBanana | `ai.rustic.paper-banana` | Generates academic illustrations for papers. Seeded by Studio from `paper_banana_guild.json`. |
| Personal Workspace | `ai.rustic.personal-workspace` | Captures web pages into Notion through MCP agents. Seeded by Studio from `personal_workspace.json`. |
| Researcher | `ai.rustic.researcher` | Researches a question on the web and answers from what it found. Seeded by Studio from `researcher.json`. |
| Rustic Assistant | `ai.rustic.rustic-assistant` | An assistant that remembers useful details and reads pages and files you share. Seeded by Studio from `semantic_memory_assistant.json`. |
| Simple Echo | `ai.rustic.simple-echo` | Repeats your messages. A test app. Seeded by Studio from `echo_app.json`. |
| Todo Guild | `ai.rustic.todo` | Manages tasks, and takes tasks other chats delegate. Seeded by Studio from `todo_blueprint.json`. |
| UI Component Demo App | `ai.rustic.ui-component-demo` | Sends messages in each UI format. A test app. Seeded by Studio from `ui_component_blueprint.json`. |
| Uniko Research Guild | `ai.rustic.uniko-research` | Research with persistent memory in Uniko. Seeded by Studio from `uniko_research_guild.json`. |
