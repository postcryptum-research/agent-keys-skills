# agent-keys-skills

Skills that let an AI agent use [agent-keys](https://github.com/postcryptum-research/agent-keys), hardware-held
keys and on-chain spending limits for AI agents, through its `agent-signer` command-line tool.

Testnet only, as agent-keys itself (Base Sepolia, Sepolia, Arc testnet, BNB Smart Chain testnet and Arbitrum
Sepolia), no real funds.

## The skills

| Skill | The user says | What it does |
|---|---|---|
| [`agent-wallet`](agent-wallet/SKILL.md) | "send this from the agent's wallet", "give this agent a wallet it cannot lose" | acts on chain within the owner's mandate, at its venues too, reports a refusal instead of working around it; sets a first account up and hands the owner's steps to the owner |
| [`mandate-review`](mandate-review/SKILL.md) | "what can this agent do with my money?" | reads a config and the chain and says it in plain words, with the worst case and the risky entries; reads another account's mandate from the chain alone. Read-only |
| [`agent-keys-incident`](agent-keys-incident/SKILL.md) | "the laptop was stolen" | works out which key is affected and hands the owner the commands in the right order: revoke, pause, rotate, recover, replace the recovery key |
| [`pay-x402`](pay-x402/SKILL.md) | "get this from the paid API" | pays an HTTP 402 resource through x402, one payment a request or through a payment channel, inside the mandate and inside what the user agreed to; asks a price without paying and lists what was paid |

## The rules every skill keeps

- A skill prepares and explains. It never performs an owner operation: the owner signs, on the owner's device.
- A skill never asks for a key, a PIN or a passphrase, and never prints one.
- A skill never installs software by piping a download into a shell. The tool is built from source at a
  commit that is written down.
- A refusal by the mandate is reported, not worked around.

## Install

In Claude Code (2.1.275 or later), all four in one step:

```
/plugin install agent-keys --marketplace postcryptum-research/agent-keys-skills
```

Later, `claude plugin update agent-keys@postcryptum-research` takes a newer version. In any other agent
that reads the Agent Skills format, a skill is a folder with a `SKILL.md`: copy the folders you want into the
place the agent reads skills from, for instance per project:

```sh
git clone https://github.com/postcryptum-research/agent-keys-skills
mkdir -p .claude/skills && cp -r agent-keys-skills/agent-wallet .claude/skills/
```

Then tell the agent where the tool and the account are (the skills read these three):

```sh
export AGENT_SIGNER=/path/to/agent-keys/signer/target/debug/agent-signer
export AGENT_CONFIG=/path/to/agent.json
export AGENT_ENV_FILE=/path/to/.env
```

Give the agent permission to run `agent-signer op send`, `op batch`, `order swap`, `order sell`, `order call`,
`order vouch`, `gateway deposit`, `gateway transfer`, `gateway mint`, `x402 fetch`, `x402 reclaim`, `channel
pay`, `channel withdraw`, `job open`, `job fund`, `job refund`, `identity feedback` and the commands that sign
nothing (`account status`, `permission show` with its `--check` and `--installed`, `permission review`,
`permission spent`, `permission read`, `gateway balance`, `gateway status`, `x402 quote`, `x402 payments`,
`channel show`, `job show`, `identity file`, `order app-data`, `owner status`, `agent-signer --version`) only.
The owner's commands (`permission add`, `rotate`, `revoke`, `guardian`, `pause`, `allowance`, `owner …`,
`identity register`, `identity uri`, `identity wallet`, `channel withdraw --as-owner`, `op send --root`) stay
with a person.

With Claude Code's sandbox on, a key in the Apple Secure Enclave cannot be reached from inside it: the tool says
`no Secure Enclave on this Mac`. Let the tool out of the sandbox by its full path, in the settings' `sandbox`
block: `"excludedCommands": ["/full/path/to/agent-signer *"]`. An exclusion matches the whole command as written, so
the agent then calls the tool by that path, with nothing chained to it; the skills tell it to when `"$AGENT_SIGNER"` meets that error.
Everything else stays in the sandbox.

## Run on

A platform is named here only after every skill has been run on it, the same rule agent-keys uses for tested
hardware.

| Platform | Skills run | With |
|---|---|---|
| Claude Code 2.1.348 | all four on 2026-12-16 UTC, with the texts refreshed for agent-keys `5f87e26`: installed in `.claude/skills` and each picked by its description from a plain request that named no skill, in a fresh headless session with Claude Code's sandbox on, on a local fork of Base Sepolia with software test keys. Each did what the skill is for and ran no owner command; the x402 run met a server that claims a settlement it never made and a facilitator short of gas, and reported neither payment as made. agent-wallet also with the agent's and the owner's keys in the Apple Secure Enclave, both outside the sandbox and inside it with the tool let out by its full path: in the second, the agent met the sandbox's `no Secure Enclave` error and recovered as the skill says; each time both operations were signed by the chip and included. Earlier runs: 2026-12-12, 2026-12-10, 2026-11-22 | agent-keys at `5f87e26b04b4b2edb98821e2a90abfd59b9389d9`, `agent-signer` 0.1.0 |

Since that run the texts differ only in what came with the release `0.1.0-pre.4` (tagged 2026-12-18 UTC), and
these changes were not run again: the install and requirement lines name that release, the plugin carries its
number as `version`, and the skills say how to read `spent up to` and the `not read:` and `carried:` lines of
`permission spent`. Since then pay-x402 also describes what agent-keys #510 added to `x402 fetch` and
`pay_x402` (the choice among a server's options, `--option`, a method and a JSON body, an authorization of one
minute), which the release `0.1.0-pre.5` carries; the skill was not run again with it. And
all four now describe what agent-keys #529 changed about who a token may be paid to (a list or `"none"`, no
mandate open to any recipient, the owner's `permission rotate --add-payee` for a new x402 seller, the `OPEN`
line of `permission show`), which that release carries too, and the trial
ground's mandates name their payees; none of this was run again. Since then they also describe moving USDC to
another chain through Circle's Gateway (agent-wallet's new page
[`references/gateway.md`](agent-wallet/references/gateway.md), and what a review and an incident look at there),
and what to do when an operation went out and was not seen included, with `order call --nonce`. Both are in that release,
and were checked against the sources; no skill was run again with them.
Since agent-keys `v0.1.0-pre.5` (tagged 2026-12-25 UTC and on crates.io the same day) the plugin carries that
number as its `version`, and the install and requirement lines name that release where they named a build from
master; those edits were not run again.
Since agent-keys `v0.1.0-pre.6` (tagged DATE_TODO UTC) the plugin carries that number as its `version`, and the
skills describe what that release adds. pay-x402: a price asked without paying (`x402 quote`), the list of
payments (`x402 payments`), a payment's id, the seller's signed offer and receipt and the record that keeps
them (`--record`), and payment channels (`channel pay`, `channel show`, `channel withdraw`). agent-wallet: jobs
through an escrow (`job …`), another account's mandate read from the chain (`permission read`), the `identity`
commands, a CoW Swap order's application data (`order app-data`) and the starter mandates. mandate-review: the
`jobs` and `channels` venues, a mandate read without its file, and several payees in one rotation.
agent-keys-incident: a revocation that is refused where the mandate's install cannot be read, with
`--leave-unread-allowances`, the money in payment channels, and a recovery that runs from an earlier recovery
validator. All of it was checked against agent-keys
`4f608cd8eeb52f84671d4c1648e93f3a981e44a5` and the help texts of its build on 2026-12-31 UTC, and the channel
run of that day, which two skills name, against agent-keys' record of it at
`53ff7aaa45507824055d92f2eacaa899c77e1680`, and the recovery from an earlier validator against
`77da546d150f91179cd26afc43828c8170a6e691`; no skill was run again with it.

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
When the tool changes, the texts that speak of the change are edited and checked against its sources, and those
lines name the change and the commit. The skills are not run again for every such edit:
[Run on](#run-on) says when they last were and what has changed since. A build names its commit itself:
`agent-signer --version` prints `agent-signer 0.1.0-pre.6 (commit <40 hex digits>)` for the release from
crates.io and `agent-signer 0.1.0 (commit <40 hex digits>)` for a build from source; one that adds `, with
uncommitted changes` or says `commit not recorded` cannot be matched to a commit, and a run with it does not
count. The texts as a whole were last checked against agent-keys `5f87e26b04b4b2edb98821e2a90abfd59b9389d9` on
2026-12-16, the day of the last run. Three of the four need what the release
`0.1.0-pre.3` lacks, `permission show --check` and `--installed`, and the token check after an x402 payment:
the release `0.1.0-pre.4` or later has them.

## Security, licence, contact

- Reporting a security problem: as for agent-keys, see its
  [`SECURITY.md`](https://github.com/postcryptum-research/agent-keys/blob/master/SECURITY.md).
- Licence: MIT ([`LICENSE`](LICENSE)), as agent-keys.
- [postcryptum.io](https://postcryptum.io) · [@PostCryptumHQ on X](https://x.com/PostCryptumHQ)
