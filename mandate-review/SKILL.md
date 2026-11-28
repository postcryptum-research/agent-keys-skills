---
name: mandate-review
description: Read the mandate of an agent-keys account (the on-chain limits an owner set for an AI agent's wallet) and say in plain words what the agent can do with the owner's money, what the worst case is, and which entries are risky. Use this skill whenever the user asks "what can this agent do", "what can it spend", "is this config safe", "review this mandate / policy / permission / allow-list", wants an `agent-signer` config file (a JSON with `policy`, `allow`, `budget`, `validUntil`, `tokens`) explained or checked before the owner installs it, or wants to know whether the file still matches what the chain enforces. Read-only: it signs nothing and changes nothing.
---

# Mandate review

A mandate is the set of limits the owner of an agent-keys account wrote on chain for the agent's key: which
contracts and functions it may call, how much value per operation, a total budget, a time window and
per-token limits. The account refuses everything outside it.

The person asking is usually the owner, and often not a developer. They want to know what they have exposed.
Answer that, in their units (ETH, USDC, dates), and say what you could not check.

## The file is intent, the chain is state

A config file describes a mandate. Only an operation signed with the owner's key puts it on chain. So there
are two different reviews, and the report must say which one it is:

- **What the chain enforces** for an existing account: needs the config, an RPC and `agent-signer`.
- **What a file would install**, for a mandate not installed yet: the file alone.

If the account exists, always read the chain. A file that was edited after the install proves nothing.

```sh
"$AGENT_SIGNER" permission show --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"
"$AGENT_SIGNER" account status  --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"
"$AGENT_SIGNER" owner status    --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"
```

All three only read. Run nothing else from `agent-signer` in a review. On a machine that cannot reach the
agent's chip, the config needs `agentPublicKey` for these to work. For `cast`, take the RPC URL from the
`.env` without printing the file: `RPC=$(sed -n 's/^BASE_SEPOLIA_RPC_URL=//p' "$AGENT_ENV_FILE")`. Do not
print the config or the `.env`: they can hold secrets.

`account status` also names the chain (say whether it is a test network: the user asked about their money),
the account's ETH balance, its `ep deposit` (ETH already set aside for gas) and whether a paymaster pays its
gas (`gas budget left` above zero). `owner status` prints the root key and the recovery key's state:
`installed`, and `is root now` (true only in the middle of a recovery).

`permission show` prints one line per field: `ok` when chain and file agree, `DIFF` when they do not, with
both values. On a `DIFF` the chain's value is the one in force. It also prints `spent`, and for each token
`chain <max per operation>/<budget> (spent <n>)`. Its last line matters: entries allowed on chain but absent
from the file are **not listed**, because the chain keeps no list. A review from a file can therefore show that
the chain allows less than the file, never that it allows nothing more. Say so.

On a policy divided into parts (agent-keys #251; the test networks get it with their next redeploy),
`permission show` also prints `guardian`: the address the owner named to pause one part of this mandate (a
venue's decoder, the Safe judge), or `none`. A guardian can stop the agent's use of a part and lift its own
stop; it cannot lift the owner's, widen the mandate or move funds. A `PAUSE module <address>` line names a
part that is paused now: the agent's new calls through it are refused until it is lifted (the owner lifts any
pause, the guardian only its own), and the rest of the mandate runs. A venue's pause also voids the orders the
agent registered there before it, while it holds. Say both. An older policy prints neither line.

A specific guess can be tested, though. Add the entries you wonder about to `policy.allow` in a **copy** of
the config (`jq '.policy.allow += [{"target": "0x…", "selector": "0x…"}]' agent.json > probe.json`) and
run `permission show` on the copy: each prints `ok` or `NOT allowed on chain`. Worth doing when the file has
already shown a `DIFF`: the other functions of an allowed token, ETH to the addresses that appear elsewhere
in the mandate. Delete the copy afterwards, and report it as a spot check, not as proof.

## Turning the fields into plain words

| Field | Say it as |
|---|---|
| `allow` entry, selector `0x00000000` | "may send ETH to `<address>`" (a plain transfer, nothing else) |
| `allow` entry, another selector | "may call `<function>` on `<contract>`". Name the function: the table below, `cast sig "<signature>"` to confirm a guess off line, or `cast 4byte <selector>` (an online lookup). Say what the contract is if you can tell: the deployments file the config points to names the project's own contracts, `cast call <addr> "symbol()(string)"` names a token, `cast code <addr>` is `0x` for a plain address; say "unknown contract" if you cannot. ETH up to the cap per operation can go along with any allowed call if the contract accepts it |
| `maxValuePerOp` | "at most N ETH per operation" (`cast from-wei <n>`) |
| `budget`, `spent` | "N ETH in total, of which M is used". The budget also pays the gas of every operation the account pays for itself, so part of it goes to fees |
| `validAfter`, `validUntil` | dates in UTC; how many days are left |
| `tokens` entry | "at most N per operation and M in total of `<symbol>`", in the token's units (`cast call <token> "decimals()(uint8)"`; USDC has 6) |
| `payees` | `"anyone"`: the agent chooses who is paid. A list: only those addresses |
| `"x402": true` | the agent may also pay web APIs in this token, from the same budget |
| `period` | "the budgets renew every N" (seconds; `86400` is a day, from 00:00 UTC). Each budget is then per period, and across a renewal up to twice a budget can go in a short time |
| `venues` entry | a place where the agent may trade or call past the allow-list. Say it by its `kind`, below |

A venue is read by its `kind`. `permission show` prints one `venue` line for each, with its decoder; the terms
are in the file:

| `kind` | Say it as |
|---|---|
| `cowswap`, `1inch` | "may sign orders that sell `<sellToken>` for `<buyToken>`, never for less than `minBuy` per `perSell`, each living at most `maxLife` seconds". The order is filled later by others; what is bought comes to the account |
| `uniswap` | "may swap `<sellToken>` for `<buyToken>` at once, never below that price" |
| `rules` | "may call these functions at `<contract>`": for each function, each argument in order: `"account"` (must be this account), `{"is": v}` (must equal `v`), `{"atMost": v}`, `{"charged": token}` (an amount, counted against that token's limit), `"any"` (the agent picks it) |

What a venue sells or charges is counted against the same token limits as transfers. With a venue goes an
allowance: the owner's install lets the venue's own contract pull the sold token, up to one budget. Read it
(`cast call <token> "allowance(address,address)(uint256)" <account> <spender>`).

Selectors you will meet:

| Selector | Function |
|---|---|
| `0xa9059cbb` | `transfer(address,uint256)` |
| `0x23b872dd` | `transferFrom(address,address,uint256)` |
| `0x095ea7b3` | `approve(address,uint256)` |
| `0x39509351` | `increaseAllowance(address,uint256)` |
| `0xd09de08a` | `increment()`: the project's demo counter |
| `0x6a761202` | `Safe.execTransaction`: the account drives that Safe; each inner call is judged by the same mandate. On a divided policy the mandate also pins the judge that reads the Safe transaction (`safeShapes` in the deployments file) |
| `0x8d80ff0a` | `multiSend`: a batch inside a Safe transaction; every leg must pass the mandate. Read by the same pinned judge on a divided policy |
| `0x4993d616` | `x402Authorize` on the policy: register an x402 payment |
| `0xf3ea183e` | `x402Reclaim` on the policy: return an expired, unused payment to the budget |

## The worst case

The question behind every review: if the agent's machine were taken over today, what is the most that could
leave before the owner revokes it? Work it out and state it as one sentence with numbers:

- ETH: the budget left (`budget − spent`), or the account's balance if that is smaller. It can go to the
  addresses that have a `0x00000000` entry, and it can go as gas: the budget pays the fees of the operations
  the account pays for itself, and fees go to whoever delivers the operation. So count the whole ETH budget
  left as able to leave, even when no ETH transfer is allowed.
- Each token: its budget left, or the balance if smaller, to anyone or to the listed payees.
- Each venue: the same token budget, sold at the lowest price the mandate allows. A trade does not send the
  token away, it exchanges it at the worst listed price: say what would come back at that price, and that the
  difference to a fair price is the loss. For `rules`, read every `"any"` argument as the agent's choice.
- With a `period`: the budgets come back at each renewal, so the worst case is per period, every period, until
  the owner revokes. Say it as "N per day", not as a total.
- How fast: a cap per operation limits one operation, not their number. Nothing in the mandate limits how many
  operations follow each other, so count the whole remaining budget as leaving within minutes.
- What a revocation does not undo: an allowance the agent granted with `approve` stays valid in the token
  after the permission is gone, until the owner sets it to zero.
- Say what the number is today (the balances) and what it becomes when the account is topped up (the budgets).
- Add what the numbers do not bound: see the flags.

## What to flag

Flag an entry when it gives the agent a choice the owner may not have meant to give. For each flag say what it
allows in one sentence and what the narrower alternative is. Do not pad the list: a flag that applies to every
mandate is noise. Put them in the order of what they could cost, merge those that have one cause, and for a
reader who is not a developer keep to the few that matter.

- **ETH may go to an address the owner does not control.** A `0x00000000` entry is only as safe as its target.
  Ask whose address it is if the file does not say.
- **A token with `"payees": "anyone"`.** The limit bounds the amount, and the agent picks the recipient. x402
  needs this; a mandate that only pays known parties should list them.
- **A venue's lowest price far from the market.** `minBuy` per `perSell` is the floor the owner accepted. If
  it is far under today's price, the agent may sell the whole budget at that floor. Compare it with a price
  you can read, and say the gap.
- **`"any"` on an argument that names who receives.** In a `rules` venue the arguments that say where value
  goes (`receiver`, `to`, `onBehalfOf`, `recipient`, `owner`) should be `"account"`. An `"any"` there lets the
  agent name another address. An `"any"` on an amount that only brings value back (a withdrawal to the
  account) is usual.
- **`approve` or `increaseAllowance` in `allow`.** The agent can give an address a standing right to pull the
  token: any address when `payees` is `"anyone"`, only the listed ones otherwise. An approval is charged to
  the token's limits like a transfer. The spender can then move its allowance wherever it likes, so a spender
  is worth listing only if the owner would list everyone it pays. Allowances that already exist stay valid
  whatever the mandate says: read them (`cast call <token> "allowance(address,address)(uint256)" <account>
  <spender>`) for the spenders you know of, and say that others cannot be ruled out.
- **A function on a contract that is not a token.** The mandate checks which function is called, not its
  arguments. If the function takes a recipient or an amount (a vault's `withdraw`, a router's swap), the agent
  chooses them. Say that the reach of such an entry depends on the contract and that you have not audited it.
- **The cap per operation equals the budget.** One operation can spend everything; the cap adds nothing.
- **A budget far above what the agent's job needs**, or above the account's balance (then the balance is the
  real limit, and it grows when the account is topped up).
- **A long window.** `validUntil` months or years away: a mandate that is no longer needed keeps working
  until then unless the owner revokes it.
- **An older policy module.** `permission show` names the `policy module` the mandate was installed with;
  compare it with `agentPolicy` in the deployments file the config points to. If it is one of the older
  entries there (`agentPolicyV…`), earlier instances checked less; say that the owner should move the mandate
  to the current one with `permission rotate`.
- **No recovery key** (`owner status`: `installed = false`). Not a limit of the agent, and still the first
  thing an owner should know: with the owner key lost, nobody can ever change, cancel or renew this mandate,
  and once it expires the account is frozen with what it holds.
- **The owner's key within reach of the agent's machine.** Look at where the config's `owner` entry points:
  the same chip as the agent's key, a key file on this disk, or a `software` key in the file itself. The
  mandate binds the agent's key only; whoever takes a machine that also holds the owner's key has no limits
  at all. A `software` key is for tests and never for funds.
- **Any `DIFF`.** The file and the chain disagree. Quote both values and say which is in force.
- **A guardian.** Whoever holds the `guardian` address can pause a part of the mandate: a delay or a stop of
  the agent's work, never a loss of funds. Ask the user whether they know who it is; an address they do not
  know is worth raising with the owner.
- **A paused part.** A `PAUSE module` line: the agent cannot use that venue or Safe until it is lifted. Say
  which part, and that the guardian or the owner lifts it.

Never call a mandate "safe". Say what it bounds and what it leaves open.

## The report

Use this shape. Keep it short enough to be read whole.

```
# What this agent can do

**Read from:** the chain at <UTC time>, compared with the file | the file only (not installed, or not checked)
**Network:** <name and chain id; say if it is a test network>
**Account:** <address>  **Permission:** <id>  **Valid until:** <UTC date> (<n> days left)

## In one paragraph
<what the agent can do, in the owner's words and units>

## What it may do
| It may | Limit | Used so far |

## The worst case
<one sentence with numbers>

## Flags
<each: what it allows, and the narrower alternative. "None" if none>

## Where the file and the chain differ
<each DIFF with both values, or "They agree on every field shown">

## Not checked
<what you could not see: entries on chain that the file does not name, the code of the contracts allowed,
allowances to spenders you were not told about>

## Questions for you
<what only the owner knows: whose an address is, what a limit was meant to be. Leave out if none>
```

## If the review leads to a change

Changing a mandate is the owner's operation. Do not run `permission add`, `rotate` or `revoke`, even when the
config on this machine would let you. Prepare the change instead: an edited copy of the config with a new
`permissionId`, the difference in plain words, and the command for the owner to run on their own machine,
first with `--dry-run`:

```sh
agent-signer permission rotate --agent new.json --env-file .env --old-id 0x<current id> --dry-run
```

Never ask for a key, a PIN or a passphrase, and never print one. A review needs none.

---
Run with agent-keys at commit `9e5d331ea7706632e5a5651d4180a7ff10b15883`, `agent-signer` 0.1.0.
