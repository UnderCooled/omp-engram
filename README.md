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
