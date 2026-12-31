# USDC to another chain through Circle's Gateway

Read this when the mandate has a venue of kind `gateway`, or when the user wants the agent to move USDC between
chains through Circle's Gateway. Test networks only: agent-keys has its decoder on Base Sepolia (Circle's
domain 6), Arc testnet (domain 26), Sepolia (domain 0) and Arbitrum Sepolia (domain 3), and has run transfers
between the first two.

Gateway keeps a balance of the account's USDC in Circle's wallet contract on each chain
(`0x0077777d7EBA4688BDeF3E311b846F25870A19B9`). To spend it on another chain, the agent registers one transfer
with the policy, the account confirms that transfer when Circle asks, Circle returns a signed attestation, and
the agent mints the USDC on the other chain with it. Circle then takes the amount and its fee from the balance
on the first chain.

So two mandates are at work, one on each chain, each with its own config and its own `.env`: the source's, with
the venue, and the destination's, which allows `gatewayMint` (`0x9fb01cc5`) at Gateway's minter
(`0x0022222ABE238Cc2C7Bb1f21003F0a260052475B`). Below, `$AGENT_CONFIG` and `$AGENT_ENV_FILE` are the source's;
ask the user for the destination's, written `$DEST_CONFIG` and `$DEST_ENV_FILE` here.

Every command in the next section is the agent's to run. The MCP server has no tool for any of them.

## The steps

### 1. Look first

```sh
"$AGENT_SIGNER" permission show --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"
"$AGENT_SIGNER" gateway balance --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"
"$AGENT_SIGNER" account status  --agent "$DEST_CONFIG"  --env-file "$DEST_ENV_FILE"
```

`gateway balance` signs nothing. It prints, for each token, `inTheWallet` (what the wallet contract holds for the
account, in the token's smallest units) and `circle` (what Circle counts, in USDC). Where the venue allows no
deposits its `balances` list is empty: read the wallet with
`cast call 0x0077777d7EBA4688BDeF3E311b846F25870A19B9 "availableBalance(address,address)(uint256)" <token> <account> --rpc-url "$RPC"`.
The third command has to show the same account address with `deployed:` saying `true`: a transfer to the account itself
goes to that address on the other chain, and the tool does not check that the account exists there.

### 2. Deposit, where the mandate allows it

```sh
"$AGENT_SIGNER" gateway deposit --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE" <amount in base units>
```

A deposit is charged to no budget; the owner's allowance to the wallet bounds it. It is not undone by a command
of yours: what sits in the wallet leaves it only by a transfer along a route of the mandate, or by the owner's
withdrawal, which waits about seven days. So deposit what the transfers asked for need, no more, and say this
to the user first.

Circle counts a deposit after 13 to 19 minutes on Base Sepolia and within seconds on Arc testnet. Wait until
`circle` covers the amount and the fee: the tool checks the wallet's figure only, and a transfer that Circle then
refuses is charged all the same.

### 3. Transfer: first dry, then for real

```sh
"$AGENT_SIGNER" gateway transfer --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE" \
  --to-domain <the other chain's domain> --amount <base units> --dry-run
```

- `--to`: the recipient. The account itself when left out; otherwise an address a route of the mandate names.
- `--max-fee`: the most Circle may take. Circle's own estimate when left out; never above the route's `maxFee`.
- `--vouch-for`: for how many seconds the account confirms the transfer, 900 when left out, at most the venue's
  `maxLife`: give a smaller number where `maxLife` is under 900.
- `--token`, where the routes to that chain spend several tokens.

The dry run registers and signs nothing. Its `charged` is the amount and the fee cap together: what the budget
pays, to be named to the user. The same command without `--dry-run` registers the transfer, which charges the
budget (given back only when the period turns, whatever happens next), and asks Circle, for up to six minutes.
It prints one line of JSON on stdout. Keep it: the mint needs `attestation`, `signature` and `transferSpecHash`,
and `gateway status` needs `transferId`.

### 4. Mint at once, on the other chain

```sh
"$AGENT_SIGNER" gateway mint --agent "$DEST_CONFIG" --env-file "$DEST_ENV_FILE" \
  --attestation <attestation> --signature <signature> --spec-hash <transferSpecHash>
```

The attestation lives about ten minutes. The mint is an operation of the account there and pays its gas there.
The USDC has arrived when it is included: report both transactions in full, `registeredIn` and the mint's `tx`.

### 5. Circle's record

```sh
"$AGENT_SIGNER" gateway status --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE" --id <transferId>
```

It signs nothing. `burnedHere` turns `true` when Circle has taken the amount from the balance on the first chain.
That comes after the mint, by seconds or by twenty minutes; `false` until then is no failure.

`order vouch --order <the "order" of the transfer's JSON>` prints the account's signature for a transfer
registered earlier, while the policy holds it, and sends nothing. `gateway transfer` makes that signature itself:
use `order vouch` only for other tooling the user names.

## What the mandate limits, and what it does not

- **It limits** where a transfer goes (the token, the chain, the minter, the recipient: only the routes the owner
  listed), Circle's fee on each (the route's `maxFee`), how much (the token's cap and budget count the amount and
  the fee cap), and for how long the account confirms a transfer (`maxLife`, an hour at most).
- **Circle asks once.** A transfer Circle has accepted completes after a pause or a revocation of the mandate.
- **The balance in Circle's wallet** is the account's, in a contract Circle can upgrade. The policy does not count
  it, and `account status` does not show it: name it when you report what the account holds.

## The owner's part

Not yours to run, on either chain: installing or changing the two mandates, `permission allowance` (it renews the
wallet's allowance when the deposits have used it up), a deposit where the mandate allows none, and the
withdrawal from Circle's wallet. What the source's mandate needs in `policy`, beside the fields every mandate has
(here Base Sepolia to Arc testnet; `0x<agentPolicy here>` is `agentPolicy` and `0x<gatewayIntentDecoder
here>` is `gatewayIntentDecoder` in the deployments file the config names, and `0x<USDC here>` is
`0x036CbD53842c5426634e7929541eC2318f3dCF7e`, Circle's USDC on Base Sepolia):

```json
{
  "allow": [
    { "target": "0x<agentPolicy here>", "selector": "0x27ddae76" }
  ],
  "period": 86400,
  "tokens": [
    { "token": "0x<USDC here>", "maxPerOp": "1050000", "budget": "3000000", "payees": "none" }
  ],
  "venues": [
    {
      "kind": "gateway",
      "decoder": "0x<gatewayIntentDecoder here>",
      "maxLife": 3600,
      "deposits": true,
      "routes": [
        {
          "sourceToken": "0x<USDC here>",
          "destinationDomain": 26,
          "destinationContract": "0x0022222ABE238Cc2C7Bb1f21003F0a260052475B",
          "destinationToken": "0x3600000000000000000000000000000000000000",
          "recipient": "account",
          "maxFee": "50000"
        }
      ]
    }
  ]
}
```

The destination's mandate needs one `allow` entry, the minter with `0x9fb01cc5`, and a budget for gas. A venue's
token has no payee list, so an agent that also pays in USDC (a transfer, x402) does that under another permission.
A phone needs the owner app 0.4.16 (core 0.3.18) or later to show and sign a mandate with this venue.

The withdrawal, for the owner, without Circle's help (agent-keys' `docs/RESILIENCE.md`, from the wallet's source;
not run by the project yet): `agent-signer op send --root` to the wallet with
`cast calldata "initiateWithdrawal(address,uint256)" <token> <amount>`, and after the delay, about seven days,
with `cast calldata "withdraw(address)" <token>`.

## When it does not go through

| The output says | What it means | What to do |
|---|---|---|
| `the owner allows no deposits under this mandate …`, or `the account lets Circle's Gateway wallet … take <n> of …, less than this deposit` | nothing was signed: the mandate allows no deposits, or the allowance is used up | Tell the user: the deposit or `permission allowance` is the owner's |
| `no route of this mandate goes to Circle's domain …`, `no route of this mandate to domain … pays …` | that chain or that recipient is not on the owner's list. Nothing was signed | Say which routes there are. Another route is the owner's to add |
| `a fee cap of <n> is above the <m> this route allows Circle` | Circle asks more than the owner allows, or `--max-fee` did. Nothing was signed | A smaller `--max-fee` if you gave one; otherwise the route's cap is the owner's |
| `--vouch-for <n> s: under this mandate the account vouches for a transfer at most <m> s` | the time asked is above `maxLife`. Nothing was signed | Give `--vouch-for <m>` or less |
| `this budget period ends in <n> s, and a transfer ends 900 s before the period it is charged in` | too close to the renewal. Nothing was signed | Run it after the renewal |
| `the account's balance in Circle's Gateway wallet is <n> …` | too little there for the amount and the fee cap. Nothing was signed | Deposit first (step 2) |
| `booked, not delivered: …` | the transfer is registered and charged, and Circle gave no attestation | Report the transaction and Circle's words. Do not run it again on your own: that registers and charges another transfer |
| `Circle's attestation is of another transfer …: refused, not minted` | Circle's answer is not the transfer the account confirmed | Report it. Mint nothing |
| `the spec <hash> is minted already` | this mint was made before | Nothing to do: the USDC has arrived |
| `the attestation expired at block <n> …` | the mint came too late. The balance stays the account's; the charge stays until the period turns | Tell the user. A new transfer is charged anew |
| `operation … went out and was not seen included` | see "When you do not know whether it went through" in the skill. None of these commands takes `--nonce` | After a **transfer**: nothing was sent to Circle, so no money moves, but a new run may charge the budget a second time. After a **mint**: run the same command again; it is refused if the first went in. After a **deposit**: `gateway balance` first |

---
Text checked against agent-keys `3344dd5b01384b6dccc8ca3f99355335b04d9552` on 2026-12-22 UTC; the networks that have the decoder, and the decoder named by its place in the deployments file, checked against `4f608cd8eeb52f84671d4c1648e93f3a981e44a5` on 2026-12-31 UTC; the skill was not run with it.
Needs `agent-signer` from the release `0.1.0-pre.5` or later: the release `0.1.0-pre.4` refuses a config with a `gateway` venue and has no `gateway` commands and no `order vouch`.
