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
from the sources here: see
[Studio's seed blueprints](CONTRIBUTING.md#studios-seed-blueprints).

- [CONTRIBUTING.md](CONTRIBUTING.md): adding and changing apps, versions,
  locks and SBOM, host configuration, seed blueprints, running the checks,
  and review.
- [RELEASING.md](RELEASING.md): releases, signing with Sigstore, the
  release workflow, the app store, withdrawing a version, and
  troubleshooting.

## Layout

```
apps/<app>/              one app: rustic-app.yaml, blueprint/, prompts/, assets/
host/                    copies of Rustic Studio's Forge configuration
store/                   Rustic AI's app store site
tools/                   scripts behind the Makefile targets
studio-seed.json         apps Studio still seeds, and their seed files
.github/workflows/       check.yml, release.yml, store.yml
```

An app's manifest is `rustic-app.yaml`, and its blueprint is modular YAML
under `blueprint/`, joined with `!include` and `!code`. See
[How an app is built](CONTRIBUTING.md#how-an-app-is-built).

## Commands

```bash
forge app init apps/my-app --template chat --id com.example.my-app --name "My App"
forge app validate apps/my-app
forge app pack apps/my-app -o dist
forge app inspect dist/com.example.my-app-0.1.0.rustic
forge app install dist/com.example.my-app-0.1.0.rustic --server http://localhost:9090
```

`make validate`, `make pack` and `make install` run these for every app,
checked against Studio's host files in `host/`.
`make install` installs the packages already in `dist/` (run `make pack`
first); it never repacks, so it installs signed packages as signed. The
Makefile's header lists every target, and
[CONTRIBUTING.md](CONTRIBUTING.md#commands) explains them.

Packing locks each agent's Python packages and writes an SBOM, which needs
network access the first time (see
[Locks and SBOM](CONTRIBUTING.md#locks-and-sbom)).

## Versions and releases

Bump `version` in an app's `rustic-app.yaml` whenever the app changes. A
release publishes each app version once, signed with Sigstore by
`.github/workflows/release.yml`, and the check workflow fails a pull
request that changes a published app without a new version.
`make -s unreleased` lists what the next release would publish. See
[Changing an app](CONTRIBUTING.md#changing-an-app-and-bumping-its-version)
and [RELEASING.md](RELEASING.md).

## App store

`store/` is Rustic AI's app store, published with GitHub Pages at
<https://apps.rustic.ai/>. It lists every signed package attached to a
release of this repository, and only packages verified against
`host/trusted-publishers.yaml`, the trust store Studio ships. The store
workflow (`.github/workflows/store.yml`) builds it with
[rustic-store-kit](https://github.com/rustic-ai/rustic-store-kit) after
every release and whenever its files change on `main`.

`store/store.yaml` sets the store's name and sources, the versions it
marks withdrawn (`yanked`), and the apps it leaves out (`unlisted`). See
[Withdrawing a version](RELEASING.md#withdrawing-a-version),
[Keeping an app unpublished](CONTRIBUTING.md#keeping-an-app-unpublished),
[The app store](RELEASING.md#the-app-store) and
[Changing the store site](CONTRIBUTING.md#changing-the-store-site).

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

## Contributing and security

See [CONTRIBUTING.md](CONTRIBUTING.md). Report a vulnerability privately
through the repository's Security tab, not in a public issue.
