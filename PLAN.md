# agent-keys-skills: plan

Status: the first batch is written, reviewed and merged, and run four times by fresh agents on a local trial
ground (2026-11-22, 2026-12-10, 2026-12-12, 2026-12-16). On 2026-12-16 the texts were checked against agent-keys
`5f87e26b04b4b2edb98821e2a90abfd59b9389d9`, each skill was picked by its description in Claude Code, and
agent-wallet ran with keys in the Apple Secure Enclave. The repository is public since 2026-12-16, and the
one-line install was run from GitHub that day. Since agent-keys `v0.1.0-pre.4` (tagged 2026-12-18 UTC) the plugin
carries the release's number as its `version` and the texts name the release they need, `v0.1.0-pre.5` (tagged
2026-12-25 UTC) since that day and `v0.1.0-pre.6` (tagged DATE_TODO UTC) since that one, with what that release
adds described in all four; those edits were not run again.

## What this repository is for

Skills that let an AI agent use [agent-keys](https://github.com/postcryptum-research/agent-keys) (hardware-held keys
and on-chain spending limits for AI agents) through its `agent-signer` command-line tool.

## Rules for every skill

- A skill prepares and explains. It never performs an owner operation: the owner signs on the owner device.
- A skill never asks for a key, a PIN or a passphrase, and never prints one.
- A skill never installs software by piping a download into a shell. It builds the tool from a source it can
  name later: a release tag, or a commit that is written down (`agent-signer --version` prints it), while the
  skills need features no release carries yet.
- One copy of each skill, here. The main repository links to it and keeps no duplicate.

## First batch

Each is written, then run for real, before the repository is published.

| Skill | The user says | What it does |
|---|---|---|
| agent-wallet | "send this from the agent's wallet", "give this agent a wallet it cannot lose" | acts within the mandate and reports a refusal; for a first account, creates the key in the machine's chip, the config and the address, and hands the owner's steps to the owner |
| mandate-review | "what can this agent do with my money?" | reads a config or the chain and says it in plain words; flags the risky entries |
| agent-keys-incident | "the laptop was stolen" | the runbook: revoke, rotate, recover, in the right order. Named with the project's prefix, because "incident" alone would collide with other skills |
| pay-x402 | "pay for this API" | pays an HTTP resource through x402 inside the mandate |

Second batch: mandate-author (a mandate from plain words, with a dry run) and policy-check (the bundler-rule check
of a trace).

## Platforms

A platform is named on the page only after every skill has been run on it, the same rule agent-keys uses for
tested hardware.

- Order: Claude Code first, then Codex, Cursor, Gemini CLI, GitHub Copilot.
- Only agents that can run local commands qualify: the tool has to reach the chip of the machine it runs on.
- Everything else gets one line: any agent that reads the Agent Skills format should work; not run by us.

## Staying in step with agent-keys

- Each skill names the agent-keys version it was run with.
- Planned, not built: a scheduled check that builds the agent-keys tool from its head, runs every skill's
  commands and opens an issue here on a failure. Until then the texts are checked and the skills run by hand
  (the README's "Staying in step with agent-keys").
- Links both ways between the two READMEs.

## The page

Short enough to read whole: one line saying what this is, the platforms it was run on, the install step as a
sentence to paste into the agent, a table of the skills, and a footer (contributing, security, licence, contacts).

## Decided (2026-12-16)

- The licence: MIT, following agent-keys (`LICENSE`).
- The install: in Claude Code, `/plugin install agent-keys --marketplace postcryptum-research/agent-keys-skills`
  (the plugin manifest in `.claude-plugin/` lists the four folders where they are); in any other agent,
  the folders copied into its skills directory.
- A new or changed skill is listed once a maintainer of agent-keys has approved it and its run is recorded
  in the README's "Run on" table.
