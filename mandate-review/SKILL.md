---
name: mandate-review
description: Read the mandate of an agent-keys account (the on-chain limits an owner set for an AI agent's wallet) and say in plain words what the agent can do with the owner's money, what the worst case is, and which entries are risky. Use this skill whenever the user asks "what can this agent do", "what can it spend", "is this config safe", "review this mandate / policy / permission / allow-list", wants an `agent-signer` config file (a JSON with `policy`, `allow`, `budget`, `validUntil`, `tokens`, `venues`) explained or checked before the owner installs it, wants to know whether the file still matches what the chain enforces, asks which entries the agent never uses, how much of a budget is left in this period or over the mandate's life, how to narrow a mandate to what the agent does, or who the guardian is, what a pause, a withdrawn module or a rotation does to the limits, or what another agent's account may do when only its address or its ERC-8004 agent id is known. Read-only: it signs nothing and changes nothing.
---

# Mandate review

A mandate is the set of limits the owner of an agent-keys account wrote on chain for the agent's key: which
contracts and functions it may call, how much value per operation, a budget (in all or per period), a
time window and per-token limits. The account refuses everything outside it.

The person asking is usually the owner, and often not a developer. They want to know what they have exposed.
Answer that, in their units (ETH, USDC, dates), and say what you could not check.

## The file is intent, the chain is state

A config file describes a mandate. Only an operation signed with the owner's key puts it on chain. So there
are two different reviews, and the report must say which one it is:

- **What the chain enforces** for an existing account: needs the config, an RPC and `agent-signer`.
- **What a file would install**, for a mandate not installed yet: the file alone.

If the account exists, always read the chain. A file that was edited after the install proves nothing.

```sh
"$AGENT_SIGNER" permission show   --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE" --installed
"$AGENT_SIGNER" account status    --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"
"$AGENT_SIGNER" owner status      --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"
"$AGENT_SIGNER" permission review --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"
"$AGENT_SIGNER" permission spent  --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"
```

All five only read. Run nothing else from `agent-signer` in a review, but for one more read where the mandate has
a venue of kind `gateway`: `gateway balance`, with the same two flags (what the account holds in Circle's
wallet); where it has one of kind `channels`: `channel show` (what sits in payment channels); where it has one
of kind `jobs` and the user names a job: `job show <number>`; and `permission read`, for a mandate whose file
you do not have (below). Read-only `cast` is part of it (`call`,
`code`, `balance`, `block`, `from-wei`, `sig`); `cast send` never is. The time for the report: `date -u`, or the
chain's own, `cast block latest --field timestamp`. They need the release
`0.1.0-pre.4` or later: the release `0.1.0-pre.3` refuses
`--installed` as an unknown argument (then run `permission show` without it, and say that the list of what the
chain allows beyond the file could not be read). On a machine that cannot reach the
agent's chip, the config needs `agentPublicKey` for these to work. For `cast`, take the RPC URL from the
`.env` without printing the file: `RPC=$(sed -n -e 's/^BASE_SEPOLIA_RPC_URL=//p' -e 's/^RPC_URL=//p' "$AGENT_ENV_FILE" | head -1)`. Do not
print the config or the `.env`: they can hold secrets. The keys' kinds, which the flags below need, without
the keys: `account status` prints them (`agent key:`, `owner key:`, `recovery key:`; the release
`0.1.0-pre.4` or later), and on an older build `jq '{owner: (.owner|keys), agent: (.agent|keys), recovery: ((.recovery // {})|keys)}' "$AGENT_CONFIG"`. To read the mandate from the file, take only the fields that cannot: `jq '{account, permissionId, deployments, ownerPublicKey, agentPublicKey, policy}' "$AGENT_CONFIG"`.
The key entries (`owner`, `agent`, `recovery`, `secondKey`) are left out on purpose: in a test setup they hold
the keys themselves.

`account status` also names the chain, by its id and, for the networks the deployments know, by name
(`84532 (Base Sepolia)`; an older build prints the id alone: 84532 Base Sepolia, 11155111 Sepolia, 5042002
Arc testnet; say whether it is a test network, the user asked about their money)
and the node that answered: when its `node:` line says `on this machine`, the chain read is a local chain or a
fork with the network's id, and the report says so. It prints the account's ETH balance, its `ep deposit` (ETH
already set aside for gas), the `gas wallet` (or `none — operations go through the bundler`) and whether a
paymaster pays its gas (`gas budget left` above zero). `owner status` prints the root key and the recovery
key's state: `installed` (the module is on the account), `may take root` (the account lets it make itself root:
without it the recovery key cannot replace a lost owner key) and `is root now` (true only in the middle of a
recovery).

`permission show` prints one line per field: `ok` when chain and file agree, `DIFF` when they do not, with
both values. On a `DIFF` the chain's value is the one in force. It also prints `spent` (in wei), and for each
token `chain <n> per operation, <n> budget (spent <n>), x402 on|off / config …`, in the token's smallest units.
The exit code is 0 whatever they say: count the `DIFF` lines (with `--check` the exit code is 2 when there is
one). Those lines start from the file, so entries the chain allows and the file does not name are not among
them.
`--installed` lists them, read from the transaction that installed the permission, each as
`DIFF … — on chain, NOT in the config`. If `--installed` ends with an error (an RPC that does not serve the
chain's earlier state, which the error names with `--from-block`, or an install it cannot read), the list was
not read: say that the chain may allow more than the file shows.

Who a token may be paid to: a list prints a `payee <token> -> <address>` line for each address. A token without
a list prints `payees <token> chain none / config none` where the agent can name no recipient of it (no
transfer of it allowed, no x402 in it: paid to nobody, a venue may charge it), and `chain anyone` with an `OPEN`
line under it where it can: installed open, anyone the agent picks may be paid. The `OPEN` line, also printed
from the install with `--installed`, names the owner's two ways to close it; it is not a `DIFF`, and `--check`
does not count it. The release `0.1.0-pre.4` prints `chain anyone` for both kinds and no `OPEN` line: there, a
token is open only when `allow` lists its `transfer` (`0xa9059cbb`) or `transferFrom` (`0x23b872dd`), or its
line reads `x402 on`.

On a policy divided into parts (agent-keys #251; on the three test networks since 2026-11-28),
`permission show` also prints `guardian`: the address the owner named to pause one part of this mandate (a
venue's decoder, the Safe judge), or `none`. A guardian can stop the agent's use of a part and lift its own
stop; it cannot lift the owner's, widen the mandate or move funds. The owner names or removes it with
`permission guardian`; `permission rotate` carries it to the new permission, and `permission add` starts with
none. A `PAUSE module <address>` line names a part that is paused now, and on the current policy says who
paused it (`paused by the owner: the guardian cannot lift it`, `paused by the guardian`, or both): the agent's
new calls through it are refused until it is lifted (the owner lifts any pause, the guardian only its own),
and the rest of the mandate runs. A venue's pause also voids the orders the agent registered there before it,
while it holds; a Seaport bid that Seaport has already validated is filled without asking the account again,
and a Gateway transfer Circle has accepted completes, so a pause does not reach either. Say so. An older policy
prints neither line.

`permission show` also names the `policy module` the mandate was installed with, followed by `(an older
AgentPolicy than deployments.agentPolicy)` when it is not the current one (a module printed without that mark
is the current one, and has every rule this skill names), and a `WITHDRAWN` line under it, or
under a `signer module` line, when the deployments file marks that module as faulty (agent-keys #316; every
command then prints a `WITHDRAWN:` notice with the reason). The tool refuses the agent's operations under such a
mandate. The mark is in the tools, not on chain: it does not stop the agent's key used with other software.

If `--installed` could not read the list, a specific guess can still be tested. Add the entries you wonder
about to `policy.allow` in a **copy** of the config (`jq '.policy.allow += [{"target": "<address>", "selector":
"<selector>"}]' agent.json > probe.json`) and run `permission show` on the copy: each prints `ok allow …`, or
`DIFF allow … — in the config, NOT allowed on chain`. Worth doing when the file has
already shown a `DIFF`: the other functions of an allowed token, ETH to the addresses that appear elsewhere
in the mandate. Delete the copy afterwards, and report it as a spot check, not as proof.

`permission review` holds the mandate to what the agent did under it since its last install: each allow
entry, token, payee and venue is `used` (how often, and when last) or `UNUSED`, a token without a payee
list is `OPEN`, with the addresses it went to, and one that nothing of the agent's can pay to anyone is `none`
(a venue's token). Each token line gives the most it moved in one operation and in
one window, against its cap and budget. Its `bound:` line is the most the mandate can still give until
`validUntil`. It reads the operations from the chain's logs: on a public RPC that can take a minute, and an
RPC that does not serve logs that far back is an error that names `--from-block`. Under thirty days of
operations it prints a `caution:` line: an action the agent takes now and then (a monthly payment) may not be
among them, so an `UNUSED` entry there is not proof that it is never needed. `permission spent` says how much
of each budget the current window has used (`spent N of M (P%); at most X more`) and the same `bound:`. Both
need the release `0.1.0-pre.4` or later, their `bound:` lines included; an older build
refuses them as unknown commands: then say that what the agent used could not be read.
A `spent up to N` is not an error: where the tool cannot read an operation of the window (a `not read:` line
names its transactions) or the window of a count carried at a rotation (a `carried:` line says why), N is the
policy's own count, an upper bound on what this window spent.

## A mandate without its file

The file is with the owner and the agent. For anyone else's account (a seller's agent, an agent offered for
hire, an account the user was only given the address of) the mandate is read from the chain, with no config
and no key:

```sh
"$AGENT_SIGNER" permission read --account <address> --permission <0x and 8 hex digits> --env-file "$AGENT_ENV_FILE"
"$AGENT_SIGNER" permission read --agent-id <n> --registry <the identity registry> --env-file "$AGENT_ENV_FILE"
```

The second form is for an agent registered in an ERC-8004 identity registry (a draft standard): the registry's
wallet for the agent is the account, and the agent's registration file names the permission. Without
`--registry` it is the registry this build knows on the chain. The command fetches nothing: where the agent's
URI does not carry the file itself, the caller fetches it and gives it as `--registration <file>`. `--rpc
<URL>` takes the place of `--env-file`; a URL that carries a key belongs in the `.env`.

It reads the code before the mandate: the account must be a Kernel account of this build's deployments, and
the policy, the signer and each venue's decoder are named by their place in the deployments, or as `UNKNOWN
code`. Then every entry of the install is a line, `ok` where the chain confirms it now and `NOT` where it does
not. Read the lines as in the tables below. What cannot be read this way:

- **A venue's terms.** The chain holds their hash alone. The line names the decoder and the hash, and the
  terms (tokens, prices, recipients) are with the account's owner. So is the document behind a CoW Swap
  venue's `appData`.
- **What was spent.** The read shows the limits, not what is left of them.
- **Anything the owner does next.** The owner can change or end the permission at any time, and the owner's
  key and any other permission of the account are not bound by it.

A list `NOT ESTABLISHED (n):` closes the output where something is open, and the exit code says it: 0 when
every line is `ok`, 2 when something is not established (the mandate is still printed), 1 for an error, with
nothing printed. Put that list under "Not checked" in the report, word for word. A `NOT in force` line says
the permission's record stands and the permission does not: ended by the owner, or past its window. `--json`
prints one object; its `policy` is the mandate in the form of a config's `policy`. `--from-block <block>` is
for an RPC that does not serve the chain's earlier state.

## Turning the fields into plain words

| Field | Say it as |
|---|---|
| `allow` entry, selector `0x00000000` | "may send ETH to `<address>`" (a plain transfer, nothing else) |
| `allow` entry, another selector | "may call `<function>` on `<contract>`". Name the function: the table below, `cast sig "<signature>"` to confirm a guess off line, or `cast 4byte <selector>` (an online lookup). Say what the contract is if you can tell: the deployments file the config points to names the project's own contracts, `cast call <addr> "symbol()(string)"` names a token, `cast code <addr>` is `0x` for a plain address (`0xef0100…` is an EIP-7702 delegation: an ordinary account
that runs another contract's code); the burn address `0x000000000000000000000000000000000000dEaD` destroys
what is sent to it; anvil's well-known test accounts have public keys and are never a recipient on a real
network; say "unknown contract" if you cannot. ETH up to the cap per operation can go along with any allowed call if the contract accepts it |
| `maxValuePerOp` | "at most N ETH per operation" (`cast from-wei <n>`) |
| `budget`, `spent` | "N ETH in total, of which M is used". The budget also pays the gas of every operation the account pays for itself, so part of it goes to fees |
| `validAfter`, `validUntil` | dates in UTC; how many days are left |
| `tokens` entry | "at most N per operation and M in total of `<symbol>`", in the token's units (`cast call <token> "decimals()(uint8)"`; USDC has 6) |
| `payees` | A list: "may go only to these addresses" (the recipient of a transfer, the spender of an approval, the seller of an x402 payment). `"none"`: "paid to nobody": no transfer of it and no x402 in it, and a venue may charge it within the limit. `"anyone"`, or no `payees` at all: open, the agent chooses who is paid. No new mandate says so (agent-keys #514): the CLI refuses to install it or rotate to it, and a mandate installed so keeps working until the owner rotates it |
| `"x402": true` | the agent may also pay web APIs in this token, from the same budget. `permission show` says `x402 on` or `off` for the token, on chain and in the file; a difference is a `DIFF` |
| `period` | "the budgets renew every N" (seconds; `86400` is a day, from 00:00 UTC). Each budget is then per period, and across a renewal up to twice a budget can go in a short time |
| `venues` entry | a place where the agent may trade or call past the allow-list. Say it by its `kind`, below |
| `nativeFace` | on a chain whose gas token is also an ERC-20 (Arc testnet: USDC): "one budget for both": what that token's limit charges counts against `maxValuePerOp` and `budget` too |
| `tokenIds` entry | "at most N per operation and M in total of id `<id>` at `<contract>`" (ERC-6909). No payee list and no x402: the agent picks who receives |

A venue is read by its `kind`. `permission show` prints one `venue` line for each, with its decoder; the terms
are in the file:

| `kind` | Say it as |
|---|---|
| `cowswap`, `1inch` | "may sign orders that sell `<sellToken>` for `<buyToken>`, never for less than `minBuy` per `perSell`, each living at most `maxLife` seconds". The order is filled later by others; what is bought comes to the account. A `cowswap` venue also pins `appData`, the hash of a document that tells CoW's order book which application an order comes from, whether a partner fee is taken and for whom, and which calls are made around an order; all zeros is no document. With `appDataDocument` in the file, `permission show` says what the document holds in a line `order data` under the venue's: report the application and any fee with its recipient. With the hash alone, say that what the orders commit to was not shown |
| `uniswap` | "may swap `<sellToken>` for `<buyToken>` at once, never below that price" |
| `rules` | "may call these functions at `<contract>`": for each function, each argument in order: `"account"` (must be this account), `{"is": v}` (must equal `v`), `{"atMost": v}`, `{"charged": token}` (an amount, counted against that token's limit), `"any"` (the agent picks it) |
| `seaport` | "may bid at Seaport for one item of the collection `<buyToken>`, paying at most `perSell / minBuy` of `<sellToken>` for it (rounded down), each bid living at most `maxLife` seconds". The item comes to the account. Whoever holds an item of the collection may fill the bid, and where the bid names no item, that holder picks which. `agent-signer` builds no bid: other tooling registers one with the policy |
| `gateway` | for each of its `routes`: "may move `<sourceToken>` from the account's balance in Circle's Gateway wallet to `<recipient>` on `<chain>`, with a fee to Circle of at most `<maxFee>` each time". The chain is `destinationDomain`: 0 Sepolia, 3 Arbitrum Sepolia, 6 Base Sepolia, 26 Arc testnet. `"account"` is this account's own address there. No route is open to any recipient. `maxLife` is for how many seconds (3600 at most) the account confirms a transfer to Circle. `"deposits": true`: "may also move that token from the account into Circle's wallet", up to the owner's allowance and charged to no budget |
| `jobs` | "may hire the `providers` listed through the job escrow (ERC-8183, a draft; on Arc testnet), with one of the `evaluators` listed deciding whether a job is paid, each job running at most `maxLife` seconds (more than 300)". One to sixteen of each. A job's price is charged to the escrow token's limits when the agent pays it in. A listed provider can be paid up to the token's whole budget, on a listed evaluator's word. What a job asks for is the agent's text, and nothing reads it |
| `channels` | "may pay the `receivers` listed (one to sixteen sellers) request by request through x402 payment channels". A deposit into a channel is charged whole to the token's limits when the agent registers it; the requests after it are paid by signatures that charge nothing and are together worth no more than the deposits. `maxLife`: for how many seconds after its registration a deposit can still be taken in. `maxWithdrawDelay` (900 seconds to 30 days): the longest the account waits for money no seller claimed. It works only where the owner has installed the validator of vouchers on the account (`owner add-vouchers`, once) |

What a venue sells or charges is counted against the same token limits as transfers, when it is registered,
filled or not; the charge comes back only when the period turns (a mandate with venues always has a `period`).
With a venue goes an allowance: the owner's install lets the venue's spender (CoW Swap's vault relayer,
Seaport's conduit, the router itself for 1inch and Uniswap, Circle's wallet for a Gateway venue with deposits)
pull the sold token, up to one budget, and the
owner renews it with `permission allowance` when it is used up. Read it
(`cast call <token> "allowance(address,address)(uint256)" <account> <spender>`). The venue takes tokens
through this allowance and not through the mandate, so the allowance is what a fault at the venue could cost.

A `jobs` and a `channels` venue differ in three ways. Their token has no payee list (`"payees": "none"`), so
an agent that also pays by x402 in that token, which needs a list, has a second permission for it. They come
with no allowance, and none should stand to the job escrow or to the channels' collector: where you know that
address, read the allowance as above and flag one that is not zero. And part of a charge can come back: a job's, where the mandate lists `venueReclaim` (`0x9278fcc9`) on the policy
and the agent takes an unanswered job's money back with `job refund`. A channel's deposit stays charged also
when the tokens return. A file under which no job could be paid or no deposit made is refused at `permission
add` and `rotate`, with the entry that is missing.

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
| `0x27ddae76` | `orderRegister` on the policy: register an order, a swap, a call, a Gateway transfer, a job or a deposit into a payment channel at one of the mandate's `venues` |
| `0x9278fcc9` | `venueReclaim` on the policy: take back what a job escrow returns for an unanswered job, and give that much of the job's charge back to the budget |
| `0x3c036a7e` | `giveFeedback` at ERC-8004's reputation registry (`0x8004B663056A597Dffe9eCcC1965A193B7388713` on the test networks): say what a payment to another agent was worth. It moves no funds |
| `0x9fb01cc5` | `gatewayMint(bytes,bytes)` at Circle's Gateway minter: receive a Gateway transfer from another chain. Circle's signed attestation fixes the amount and the recipient, not the agent |

## The worst case

The question behind every review: if the agent's machine were taken over today, what is the most that could
leave before the owner revokes it? If the owner's key is within reach of that machine (the flag below), lead
with it: the mandate then bounds nothing, and the answer is everything the account holds. Otherwise work it
out and state it as one sentence with numbers:

- ETH: the budget left (`budget − spent`), or the account's balance plus its `ep deposit` if that is smaller.
  A `maxValuePerOp` above the budget is no limit of its own: the budget is. It can go to the
  addresses that have a `0x00000000` entry, and it can go as gas: the budget pays the fees of the operations
  the account pays for itself, and fees go to whoever delivers the operation. So count the whole ETH budget
  left as able to leave, even when no ETH transfer is allowed.
- Each token: its budget left, or the balance if smaller, to the listed payees, to anyone where the token is
  open, and only through a venue where it is paid to nobody.
- Each venue: the same token budget, sold at the lowest price the mandate allows. A trade does not send the
  token away, it exchanges it at the worst listed price: say what would come back at that price, and that the
  difference to a fair price is the loss. For `rules`, read every `"any"` argument as the agent's choice. For
  `seaport`, the token budget can go on items at the highest price per item the mandate allows, and the holder
  who fills a bid that names no item picks which: count the collection's cheapest item as what comes back. For
  `gateway`, the token budget left can go to the routes' recipients on the other chain, Circle's fees included;
  with `deposits`, count beside it what the allowance lets into Circle's wallet: not lost, but out of reach for
  about seven days if no transfer brings it back. For `jobs`, the token budget left can go to the listed
  providers on the listed evaluators' word: a provider and an evaluator who act together take it. For
  `channels`, the token budget left can be paid into channels with the listed sellers, and a seller can claim
  what the agent's signatures allow, up to what was paid in; what no seller claimed returns to the account
  after the channel's delay, `maxWithdrawDelay` at most, and the budget's charge does not return with it.
- With a `period`: the budgets come back at each renewal, so the worst case is per period, every period, until
  the owner revokes. Say it as "N per day", and beside it the total that `validUntil` bounds: one budget in each
  window left, the current one included, less what this window spent. `permission spent` prints it (`bound: N
  window(s) left until validUntil …`, and `at most X more` for each budget); a mandate of a day in windows of an
  hour gives at most 24 budgets, 25 if it starts mid-window.
- How fast: a cap per operation limits one operation, not their number. Nothing in the mandate limits how many
  operations follow each other, so count the whole remaining budget as leaving within minutes.
- What a revocation does not undo: an allowance that already stands in a token (granted under a policy
  instance from before 2026-11-25, or by the owner) stays valid after the permission is gone, until the owner
  sets it to zero. The venues' allowances are taken back by `permission revoke`, and for a Seaport bid
  already validated that is the only thing that stops it. Nothing stops a Gateway transfer Circle has accepted.
  A job already paid in stays with the escrow until its evaluator's word or its end. A payment channel is the
  other way round: once the mandate ends, is revoked or paused, or the agent's key is replaced, sellers can
  claim nothing more, and the owner takes what is left out with `channel withdraw --as-owner`.
- What a rotation does: on the current policy `permission rotate` carries what was spent over to the new
  permission, so a new mandate does not refill a budget within its period. A rotation off an instance of
  2026-11-28 or earlier, a change of `period`, or `--no-carry` starts every budget from zero: the whole budget
  again.
- Say what the number is today (the balances) and what it becomes when the account is topped up (the budgets).
- Add what the numbers do not bound: see the flags.

## What to flag

Flag an entry when it gives the agent a choice the owner may not have meant to give. For each flag say what it
allows in one sentence and what the narrower alternative is. Do not pad the list: a flag that applies to every
mandate is noise. Put them in the order of what they could cost, merge those that have one cause, and for a
reader who is not a developer keep to the few that matter.

- **ETH may go to an address the owner does not control.** A `0x00000000` entry is only as safe as its target.
  Ask whose address it is if the file does not say.
- **A token open to any recipient** (an `OPEN` line in `permission show`; `"anyone"` or no `payees` in the
  file). The limit bounds the amount, and the agent picks the recipient. No new mandate may say so; one
  installed so keeps working until the owner rotates it. `permission review` prints who the token went to
  (`OPEN payees …: it went to …`): those are the list to propose, or `"none"` where it went to nobody. A new
  x402 seller is then added one at a time by the owner. In a file not installed yet, such a token is refused at
  install, and so is `"none"` beside a `transfer` or `transferFrom` of the token or `"x402": true`: say that
  the file cannot be installed as it is, and that the list is the owner's to write.
- **Entries the agent never uses.** `permission review` marks them `UNUSED`. Each is a right anyone probing the
  agent can read on chain, and of no use to the owner. The narrower alternative is the mandate without them
  (below). Over less than thirty days of operations, say that a rare action may look unused.
- **A venue's lowest price far from the market.** `minBuy` per `perSell` is the floor the owner accepted. If
  it is far under today's price, the agent may sell the whole budget at that floor. Compare it with a price
  you can read, and say the gap.
- **`"any"` on an argument that names who receives.** In a `rules` venue the arguments that say where value
  goes (`receiver`, `to`, `onBehalfOf`, `recipient`, `owner`) should be `"account"`. An `"any"` there lets the
  agent name another address. An `"any"` on an amount that only brings value back (a withdrawal to the
  account) is usual.
- **`approve` or `increaseAllowance` in `allow`.** On a policy instance from 2026-11-25 on, the agent may grant
  an allowance only inside an operation that withdraws it again (`op batch --allow`), so none stands after it;
  within that operation the spender may pull up to the amount: any address when the token has no list
  (`"none"`, or open), only the listed ones otherwise. On an older instance the agent can leave a standing
  right to pull the token. An
  approval is charged to the token's limits like a transfer. The spender can move what it pulls wherever it
  likes, so a spender is worth listing only if the owner would list everyone it pays. Allowances that already
  exist stay valid whatever the mandate says: read them (`cast call <token>
  "allowance(address,address)(uint256)" <account> <spender>`) for the spenders you know of, and say that others
  cannot be ruled out.
- **A Seaport venue.** A bid Seaport has validated is filled without asking the account again, until its end:
  revoking the mandate does not stop it, taking the allowance back does (`permission revoke` does that). Say
  how long `maxLife` lets a bid live, and that the filler picks the item when the bid names none.
- **A Gateway venue.** Four things to look at:
  - each `recipient` that is an address: ask whose it is. For `"account"`, ask whether this account exists on that
    chain with the owner's key as its root: the tool does not check it, and the money goes to that address;
  - Circle asks the account once per transfer. A transfer it has accepted completes after a pause or a revocation;
  - with `deposits`, the bound on what the agent may park in Circle's wallet is the allowance, not the budget. It
    comes back only by a transfer along a route, or by the owner's own withdrawal, which waits about seven days, and
    the wallet is a contract Circle can upgrade. Report `inTheWallet` of `gateway balance` with the account's
    balances (its list is empty where deposits are not allowed);
  - `maxFee`: each transfer is charged its amount and the fee cap it names. Circle took 0.01 USDC a transfer from
    Base Sepolia and 0.0035 from Arc testnet on 2026-12-19: a cap far above that is wider than the job.
  The mint on the other chain is a mandate of its own there, usually one entry, `0x9fb01cc5`: review it separately.
- **A partner fee in a CoW Swap venue's document.** A share of each order's volume goes to the address the
  document names. It comes out of what an order gets above its own lowest price, never out of that price. Ask
  whose address it is. A document the file does not carry (the hash alone) is a flag of its own: nobody was
  shown what the orders commit to.
- **A jobs venue.** Ask who each provider and each evaluator is: the evaluators are whom the owner trusts to
  judge, and a provider is paid on an evaluator's word alone. The money of a job sits in an escrow whose
  administrator can replace its rules; a revoke or a pause stops the next job, not one already paid in.
  Without `venueReclaim` in `allow` a refund brings back the tokens and not the budget. On chain, a job the
  owner opened, or one opened under an earlier mandate with other lists, can still be paid until it ends: the
  tool refuses it, other software with the agent's key would not.
- **A channels venue.** Ask who each seller is: each can be paid up to the token's whole budget. A long
  `maxWithdrawDelay` is how long unclaimed money can be out of reach, up to 30 days. Money paid in and taken
  back is budget spent. Report what `channel show` lists (`balance` less `claimed` for each channel) with the account's balances.
  Agent-keys has run one channel on a public test network (Base Sepolia, 2026-12-31 UTC: one seller, one
  deposit, one claim, one withdrawal); the rest of what channels do was tested on a local chain only.
- **`giveFeedback` in `allow`.** The entry allows the function, not what is said with it. The tool holds
  itself to a settled payment; a key that was taken over could say anything about anyone in the account's
  name until the gas budget ends. No funds are at stake.
- **Another function of an ERC-8004 identity registry in `allow`** (`0x8004A818BFB912233c491871b3d84c89A494BD9e`
  on the test networks). `setAgentURI` lets the agent rewrite what it says about itself, `setAgentWallet` and
  `unsetAgentWallet` change where it is paid, and the token's `approve`, `setApprovalForAll`, `transferFrom`
  and `safeTransferFrom` give its identity away. Only `setMetadata` is one an agent may need. Name the
  function with `cast sig`.
- **A function on a contract that is not a token.** The mandate checks which function is called, not its
  arguments. If the function takes a recipient or an amount (a vault's `withdraw`, a router's swap), the agent
  chooses them. Say that the reach of such an entry depends on the contract and that you have not audited it.
- **The cap per operation equals the budget.** One operation can spend everything; the cap adds nothing.
- **A budget far above what the agent's job needs**, or above the account's balance (then the balance is the
  real limit, and it grows when the account is topped up).
- **A long window.** `validUntil` months or years away: a mandate that is no longer needed keeps working
  until then unless the owner revokes it.
- **An older policy module.** `permission show` marks it: `(an older AgentPolicy than
  deployments.agentPolicy)`. Find which in the deployments file the config points to (`agentPolicyV<n>`);
  agent-keys' `docs/DEPLOYMENTS.md` says what each instance lacks (those before 2026-11-28 have no guardian or
  pause; those of 2026-11-28 and earlier cannot carry spent amounts over). Say that the owner should move the
  mandate to the current one with `permission rotate`, and that the rotation off such an instance starts the
  budgets from zero, this once.
- **A withdrawn module.** A `WITHDRAWN` line: the tools hold the module faulty, for the reason printed, and
  refuse the agent's operations under this mandate. The remedy is the owner's `permission rotate` onto a
  current module. Until then the mandate stays installed on chain: an agent key driven by other software is not
  stopped by the mark, so if that matters, a pause by the guardian or the owner, or a revocation, is what acts.
- **No recovery key** (`owner status`: `installed = false`, or `may take root = false`, which leaves an
  installed key unable to replace the owner's). Not a limit of the agent, and still the first
  thing an owner should know: with the owner key lost, nobody can ever change, cancel or renew this mandate,
  and once it expires the account is frozen with what it holds.
- **The owner's key within reach of the agent's machine.** Look at where the config's `owner` entry points:
  the same chip as the agent's key, a key file on this disk, or a `software` key in the file itself. The
  mandate binds the agent's key only; whoever takes a machine that also holds the owner's key has no limits
  at all. A `software` key is for tests and never for funds.
- **Any `DIFF`.** The file and the chain disagree. Quote both values and say which is in force. A
  `DIFF … — on chain, NOT in the config` from `--installed` is the one to lead with: the agent can do something
  the file does not show.
- **A guardian.** Whoever holds the `guardian` address can pause a part of the mandate: a delay or a stop of
  the agent's work, never a loss of funds. Ask the user whether they know who it is; an address they do not
  know is worth raising with the owner.
- **A paused part.** A `PAUSE module` line: the agent cannot use that venue or Safe until it is lifted. Say
  which part, who paused it, and that the owner lifts any pause and the guardian only its own.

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
<what you could not see: entries on chain that the file does not name, when `--installed` could not read the
install; the code of the contracts allowed; allowances to spenders you were not told about>

## Questions for you
<what only the owner knows: whose an address is, what a limit was meant to be. Leave out if none>
```

## If the review leads to a change

Changing a mandate is the owner's operation. Do not run `permission add`, `rotate`, `revoke`, `guardian`,
`pause` or `allowance`, even when the config on this machine would let you. Prepare the change instead: an
edited copy of the config with a new `permissionId`, the difference in plain words, and the command for the
owner to run on their own machine, first with `--dry-run`. To narrow the mandate to what the agent uses,
`permission review --out <new file>` writes that copy. It writes only a new file, and only from a config that
is the mandate on chain; it keeps the `permissionId`, caps, budgets and the window, so the owner installs it in
place, with what was spent kept: `permission rotate --agent <new file> --old-id <the same id>`. Once the agent
has registered an order at a venue it keeps every token, since it cannot read which token an order is charged
to. A config with an open payee list needs `--close-payees` as well, which closes the list to the addresses
paid, or to `"none"` where nobody was paid (taking the token's x402 off); without it `--out` refuses, since no
rotation takes an open list. One more recipient or x402 seller on a token's list is the owner's `permission
rotate --agent <config> --old-id <id> --add-payee <token> <address>`: it rotates in place, with what was spent
carried over, and writes the widened config over the file it names. Several go into the one rotation:
`--add-payee` once for each, or `--add-payees <file>` with a JSON list of `{"token": "0x<address>", "payee":
"0x<address>", "name": "<a label>"}`. A name there is the file's word, printed beside the address and checked
against nothing: review the addresses, not the names.

Where the user wants a mandate for a common case and has none to edit, the agent-keys repository has six
starter mandates (`examples/mandates/`), each a whole config with placeholders in angle brackets:

| File | The agent may |
|---|---|
| `x402-sellers.json` | pay the listed x402 sellers in one token: so much a payment, a week and over the mandate's life |
| `x402-sellers-gas-in-token.json` | the same, with its gas billed in that token by one paymaster |
| `x402-sellers-feedback.json` | the same as the first, and `giveFeedback` at the reputation registry |
| `capped-allowance.json` | send one token to one address |
| `sell-one-pair.json` | place sell orders of one token for one other at CoW Swap, never under a lowest price |
| `calls-only.json` | call the listed functions of one contract |

In all six `maxValuePerOp` is `"0"`: the agent sends no native value. Every command refuses a file that still
holds a placeholder and names the place (`one place of the config still holds a placeholder for a value:
policy.validUntil is <VALID_UNTIL>. …`), so `permission show --agent <file>` says what is left to fill in and
changes nothing. Review the filled file as any file not installed yet: the values are the owner's, and the
shape being a starter's says nothing about them. Each goes on an account that exists, by `permission add` or
`permission rotate`.

```sh
agent-signer permission rotate --agent new.json --env-file .env --old-id 0x<current id> --dry-run
```

Say what happens to what was spent: the rotation carries it over and prints `spent amounts:  carried over
from …`, or says why it starts from zero; `--no-carry` starts from zero on purpose, which hands the agent its
whole budget again. When the new file changes or drops a venue, the command needs `--old-config <the file the
permission was installed from>` to take back the allowances the new mandate does not keep. A guardian of the
old permission goes over to the new one. A phone app needs core 0.3.12 (app 0.4.11) or later to show and sign a
mandate with a Seaport venue, and core 0.3.18 (app 0.4.16) one with a Gateway venue; from core 0.3.19
(app 0.4.17) it refuses a token without a payee list beside a
transfer of it or x402 in it, and shows a token paid to nobody as "none — paid to nobody".
From core 0.4.3 (app 0.4.27) it shows the document behind a CoW Swap venue's `appData`. A `jobs` or a
`channels` venue is signed only by a build that knows the decoder's address and code: for the decoders on the
test networks, core 0.4.4 (app 0.4.28) or later.

A rotation or a revocation takes back the allowances the old mandate's venues and paymasters hold, and reads
who they are from the transaction that installed it. Where that cannot be read (an RPC that does not serve the
chain's earlier state) the command is refused and sends nothing; `--from-block <the block of that
transaction, or an earlier one>` finds it. `--leave-unread-allowances` goes on without it and leaves an
allowance to a spender the configs at hand do not name standing: say which allowances you read as zero and
which spenders you could not know of.

Never ask for a key, a PIN or a passphrase, and never print one. A review needs none.

---
Text checked against agent-keys `5f87e26b04b4b2edb98821e2a90abfd59b9389d9` on 2026-12-16, with the edits the run of 2026-12-12 asked for and `permission review` and `permission spent`; what agent-keys #529 changed (who a token may be paid to: a list or `"none"`, the refusal of `"anyone"`, the `OPEN` line, `--close-payees` to `"none"`, `--add-payee`) checked against `3344dd5b01384b6dccc8ca3f99355335b04d9552` on 2026-12-20 UTC; the `gateway` venue (agent-keys #518, #522, #524, #527) checked against the same commit on 2026-12-22 UTC; what the release `0.1.0-pre.6` adds (`permission read`, the `jobs` and `channels` venues, a CoW Swap venue's document, `venueReclaim`, `giveFeedback`, `--add-payees`, the starter mandates, `--leave-unread-allowances`) checked against `4f608cd8eeb52f84671d4c1648e93f3a981e44a5` on 2026-12-31 UTC, and the channel run of that day against agent-keys' record of it at `53ff7aaa45507824055d92f2eacaa899c77e1680`; the skill was not run with it.
Needs `agent-signer` from the release `0.1.0-pre.4` or later: the release `0.1.0-pre.3` has no `permission show --check` or `--installed`, `permission review` or `permission spent`. What agent-keys #529 changed needs the release `0.1.0-pre.5` or later: the release `0.1.0-pre.4` still installs `"anyone"`, knows no `"none"` (a venue's token is written `"anyone"` there), prints no `OPEN` line and has no `--add-payee`. A config with a `gateway` venue needs the same release: `0.1.0-pre.4` refuses to read it. `permission read`, `channel show`, `job show`, a config with a `jobs` or a `channels` venue or with `appDataDocument`, `--add-payees` and `--leave-unread-allowances` need the release `0.1.0-pre.6` or later.
