# omp-engram

<p align="center">
  <img width="480" alt="Engram" src="assets/engram-logo-only.png" />
</p>

Persistent memory for [omp](https://github.com/oh-my-pi/omp) sessions: one local-or-cloud brain shared across sessions, compactions, and MCP agents.

`omp-engram` registers the `mem_*` tools in omp, keeps the local Engram daemon alive, and captures what a session learned so a later session can retrieve it — without stuffing raw tool output back into the prompt.

## Why this repository exists

Engram already ships a Pi plugin, [`gentle-engram`](https://github.com/Gentleman-Programming/engram/tree/main/plugin/pi). omp is a different host, and that plugin does not load in it. Four host differences are the whole migration:

| Upstream Pi | omp |
| --- | --- |
| `@earendil-works/pi-tui` `Text` | `@oh-my-pi/pi-tui/text/width` `wrap` |
| `exposure: "essential" | "discoverable"` | `loadMode` |
| `systemPromptOptions.selectedTools` | `pi.getActiveTools()` |
| `appendPromptSection(...)` | `before_agent_start.systemPrompt: string[]` |

This repository is that port, published on its own so omp users do not have to install a Pi package, keep a fork branch, or read upstream release notes that describe a host they are not running.

It is a fork of the MIT-licensed Engram plugin. Upstream remains the source of truth for the memory protocol; this repo tracks it and adapts the host layer.

## Requirements

- omp 19.2.1 or newer.
- The [Engram](https://github.com/Gentleman-Programming/engram) server. Install the `engram` binary and put it on `PATH`, or point `ENGRAM_URL` at a server that is already running.

## Install

```sh
omp plugin install github:UnderCooled/omp-engram
```

Or clone and link a checkout. A link reads the working tree directly, so edits show up after a restart instead of a reinstall:

```sh
git clone https://github.com/UnderCooled/omp-engram
omp plugin link /path/to/omp-engram
```

Restart omp afterwards, then call `mem_context` in a new session to confirm the connection.

## Tern widget

Tern keeps its own plugin layer, and this repository ships one: a brain icon in the widget bar carrying the observation count and the latest record's time.

<p>
  <img src="assets/tern-card.png" alt="The Engram widget's hover card" width="360">
</p>

```sh
tern plugin link /path/to/omp-engram/tern
```

`link` reads the plugin from the checkout, so an edit shows up after `tern plugin reload` instead of a reinstall. `tern plugin list` reports whether it loaded.

### What it shows

| Surface | Content |
| --- | --- |
| Widget bar | The brain icon, the observation count, and the latest record's time. |
| Hover card | A scope switch, the count for that scope, the latest record's title, fields and a short preview, then the earlier records. |
| Detail pane | Any record's row opens its full content in a split beside the focused pane, rendered as Markdown. |
| Not running | When no server answers, the card says so and offers a `Start` button that runs `engram run -d`. |

The scope switch is `Project` or `All`. `Project` resolves the focused pane's working directory, so it follows you between windows; hovering the count names the directory it resolved to.

<p>
  <img src="assets/tern-detail.png" alt="A record's detail pane, opened beside the focused pane" width="760">
</p>

### Configuration

The widget reads the same variables as the omp plugin, from Tern's own environment:

| Variable | Default | Effect |
| --- | --- | --- |
| `ENGRAM_URL` | unset | Server to read. When unset the widget falls back to `ENGRAM_PORT`. |
| `ENGRAM_PORT` | `7437` | Port of the local server. |
| `ENGRAM_BIN` | `engram` | Binary the `Start` button runs. |

It reads over HTTP and never spawns a server of its own. A server that dies with the omp session that owned it leaves the widget reading `Not running` until something starts one.

### Languages

Every string lives in a `tern/locales/<code>.toml` file; `plugin.toml`'s `default_locale` names the fallback. Add another file to add a language.

### Tests

```sh
tern plugin test tern
```

`tern/tests/widget.txt` drives the widget, hovers the card, clicks the scope switch, and opens a detail pane, saving a screenshot at each step.

### Demo shots

`tern/demo/` holds the canned observations and the stub server behind the images above, so the widget can be shot without a real Engram server:

```sh
OUT=.tern-demo && mkdir -p "$OUT"
bun tern/demo/serve.mjs 7438 &
echo "plugins load $PWD/tern" > "$OUT/prelude.txt"

ENGRAM_URL=http://127.0.0.1:7438 tern shot --prelude "$OUT/prelude.txt" --out "$OUT" --size 640x880@2 --theme light tern/demo/widget.txt
ENGRAM_URL=http://127.0.0.1:7438 tern shot --prelude "$OUT/prelude.txt" --out "$OUT" --theme light tern/demo/detail.txt
```

`serve.mjs` computes every `created_at` at serve time from the record's `age_ms`, so the relative times stay the ones the data names.

The card shot is then cropped to the card and the bar below it, using the `.wgc` rect from its `card.layout.json` expanded by 16px:

```sh
uv run --with pillow python tern/demo/crop.py "$OUT/widget/card.png" assets/tern-card.png 0 184 328 696 2
```

## What it does

- Registers the `mem_*` tools listed below.
- Starts the local daemon (`engram serve`) when `ENGRAM_URL` is unset, and stops it on session shutdown when the plugin owns it.
- Injects the memory protocol into the system prompt, so the model knows when to save and how to search.
- Captures the first user prompt of each turn and stores it against the session.
- Recovers memory writes after a compaction, redacts private blocks, and keeps topic keys stable.

### Tools

`mem_save`, `mem_update`, `mem_search`, `mem_context`, `mem_get_observation`, `mem_pin`, `mem_unpin`, `mem_review`, `mem_judge`, `mem_capture_passive`, `mem_save_prompt`, `mem_session_summary`, `mem_session_end`, `mem_session_start`, `mem_session_finalize`, `mem_search_prompts`, `mem_consolidate`, `mem_compare`, `mem_judge_many`, `mem_list_projects`, `mem_current_project`, `mem_suggest_topic_key`, `mem_doctor`.

Secondary tools register as `discoverable`, so they stay reachable through `codemode` or `tool_search` without crowding the prompt. A session with no discovery tool gets them back as direct tools.

## Configuration

Absent, empty, and whitespace-only `ENGRAM_URL`, `ENGRAM_BIN`, and `ENGRAM_PORT` values count as unset.

| Variable | Default | Effect |
| --- | --- | --- |
| `ENGRAM_URL` | unset | Adopt an already running Engram HTTP server. When set, the plugin skips spawning `engram serve` and treats the server as externally managed. |
| `ENGRAM_BIN` | `engram` | Binary used to auto-start the local server, resolve its instance identity, and report its version. |
| `ENGRAM_PORT` | `7437` | Port of the local server the plugin spawns and probes when `ENGRAM_URL` is unset. |
| `ENGRAM_DATA_DIR` | `~/.engram` | Data directory inherited by the spawned server. |
| `ENGRAM_SERVER_MODE` | unset | Literal `session-owned` runs an EOF-bound private child instead of the shared daemon. |
| `ENGRAM_STARTUP_POLICY` | unset | `disabled` turns the provider off before registration. `allow` keeps normal startup. |
| `ENGRAM_DEFER_MEMORY` | unset | Literal `1` keeps the tools registered but skips injecting the memory protocol. |
| `ENGRAM_HTTP_TOKEN` | unset | Bearer token for a server that requires one. |

## Differences from upstream `gentle-engram`

- omp host API only. The legacy Pi component API is not supported, and the plugin does not load in Pi.
- The `pi-engram init` CLI is not included. omp plugins are managed by `omp plugin`.
- The test suite covers the plugin only. Tests that build the Go server or assert on monorepo files are not part of this repository.

## Development

The suite runs on bun's test runner.

```sh
bun install
bun test
```

`bun run test` adds a 180 s per-test timeout, which the lifecycle fixtures need.
`bun run test:ci` writes JUnit XML to `junit.xml` for CI.

## License

MIT — see [LICENSE](LICENSE). Derived from [Gentleman-Programming/engram](https://github.com/Gentleman-Programming/engram), Copyright (c) 2026 Alan Buscaglia.
