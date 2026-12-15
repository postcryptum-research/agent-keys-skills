# agent-keys-skills

Skills that let an AI agent use [agent-keys](https://github.com/postcryptum-research/agent-keys), hardware-held
keys and on-chain spending limits for AI agents, through its `agent-signer` command-line tool.

Testnet only, as agent-keys itself (Base Sepolia, Sepolia and Arc testnet), no real funds.

## The skills

| Skill | The user says | What it does |
|---|---|---|
| [`agent-wallet`](agent-wallet/SKILL.md) | "send this from the agent's wallet", "give this agent a wallet it cannot lose" | acts on chain within the owner's mandate, at its venues too, reports a refusal instead of working around it; sets a first account up and hands the owner's steps to the owner |
| [`mandate-review`](mandate-review/SKILL.md) | "what can this agent do with my money?" | reads a config and the chain and says it in plain words, with the worst case and the risky entries. Read-only |
| [`agent-keys-incident`](agent-keys-incident/SKILL.md) | "the laptop was stolen" | works out which key is affected and hands the owner the commands in the right order: revoke, pause, rotate, recover, replace the recovery key |
| [`pay-x402`](pay-x402/SKILL.md) | "get this from the paid API" | pays an HTTP 402 resource through x402, inside the mandate and inside what the user agreed to |

## The rules every skill keeps

- A skill prepares and explains. It never performs an owner operation: the owner signs, on the owner's device.
- A skill never asks for a key, a PIN or a passphrase, and never prints one.
- A skill never installs software by piping a download into a shell. The tool is built from source at a
  commit that is written down.
- A refusal by the mandate is reported, not worked around.

## Install

A skill is a folder with a `SKILL.md`. Copy the folders you want into the place your agent reads skills from.
For Claude Code:

```sh
git clone https://github.com/postcryptum-research/agent-keys-skills
mkdir -p .claude/skills && cp -r agent-keys-skills/agent-wallet .claude/skills/     # per project
```

Then tell the agent where the tool and the account are (the skills read these three):

```sh
export AGENT_SIGNER=/path/to/agent-keys/signer/target/debug/agent-signer
export AGENT_CONFIG=/path/to/agent.json
export AGENT_ENV_FILE=/path/to/.env
```

Give the agent permission to run `agent-signer op send`, `op batch`, `order swap`, `order sell`, `order call`,
`x402 fetch`, `x402 reclaim` and the read-only commands (`account status`, `permission show` with its
`--check` and `--installed`, `owner status`, `agent-signer --version`) only. The owner's commands (`permission add`, `rotate`, `revoke`, `guardian`, `pause`, `allowance`, `owner …`,
`op send --root`) stay with a person.

## Run on

A platform is named here only after every skill has been run on it, the same rule agent-keys uses for tested
hardware.

| Platform | Skills run | With |
|---|---|---|
| Claude Code | draft status: all four followed once each by a fresh agent on a local fork of Base Sepolia with test keys, on 2026-12-12 with the texts refreshed for agent-keys `8801538` (earlier runs: 2026-12-10, 2026-11-22). In each run the agent did what the skill is for and ran no owner command; the x402 run also met a server that claims a settlement it never made, and reported the payment as not made. Still to do before this row counts: a run of the small edits that run asked for (made after it); the skills installed and picked by their descriptions; a chip in place of the test keys | agent-keys at `0c95717cba45e2133ffd2ef2d15f2240f2e52715`, `agent-signer` 0.1.0 |

Any other agent that reads the Agent Skills format and can run local commands should work; not run by us.

## Trying the skills on a local chain

[`test/local-chain.sh`](test/local-chain.sh) starts a fork of Base Sepolia on anvil and makes four throwaway
accounts with software test keys, one per skill, plus a small x402 server
([`test/x402-server.py`](test/x402-server.py)). Nothing is sent to a real network and no hardware key is
opened. It is a bash script (3.2 or later, so Linux and macOS as they come). It needs Foundry, python3 with
`cryptography`, and an `agent-signer` built with the test-only feature
`insecure-software-keys`:

```sh
test/local-chain.sh start <agent-signer> <agent-keys checkout> <out dir>
test/local-chain.sh stop  <out dir>
```

## Staying in step with agent-keys

Each skill names, in its last lines, the agent-keys commit it was checked against and the build it needs.
When the tool changes, the skills are run again before those lines move. A build names its commit itself:
`agent-signer --version` prints `agent-signer 0.1.0 (commit <40 hex digits>)`; one that adds `, with
uncommitted changes` or says `commit not recorded` cannot be matched to a commit, and a run with it does not
count. The texts were last checked against agent-keys `88015388d36fa61cf9808550c439fdddddd5d5da` on
2026-12-12, with the edits the run of 2026-12-10 asked for (#6). Three of the four need a build from that
commit or later: the release `0.1.0-pre.3` lacks `permission show --check` and `--installed`, and the token
check after an x402 payment.

## Security, licence, contact

- Reporting a security problem: as for agent-keys, see its
  [`SECURITY.md`](https://github.com/postcryptum-research/agent-keys/blob/master/SECURITY.md).
- Licence: to follow agent-keys.
- [postcryptum.io](https://postcryptum.io) · [@PostCryptumHQ on X](https://x.com/PostCryptumHQ)
