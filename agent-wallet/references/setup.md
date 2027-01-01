# First-time setup: an agent account with a hardware-held key

Read this when there is no account yet. Testnet only today: Base Sepolia (84532), Sepolia (11155111), Arc
testnet (5042002), BNB Smart Chain testnet (97) and Arbitrum Sepolia (421614), no real funds. The examples use
Base Sepolia; for another chain, point `deployments` at its file. The files of the last two came with the
release `0.1.0-pre.5`; the release `0.1.0-pre.4` has none for them.

What you do here: build the tool, create the **agent's** key in this machine's chip, write the config, derive
the address. What you hand over: every step that needs the **owner's** key or the owner's judgment. They are
marked "the owner's step" below.

## 1. Build the tool from source

Never install it by piping a download into a shell. Clone
`https://github.com/postcryptum-research/agent-keys`, check out a commit you can name later, and build with
the feature for this machine's chip. Needs Rust 1.94.1 or later. The release `v0.1.0-pre.6` or later has
everything these skills describe (`v0.1.0-pre.5` lacks what the last lines of each skill name): check out
its tag, or install it with `cargo install agent-signer --version 0.1.0-pre.6 --features <backend>`.

```sh
cd agent-keys/signer
cargo build -p agent-signer --features <backend>     # the binary: target/debug/agent-signer
```

| This machine | `<backend>` | The key spec in the config |
|---|---|---|
| Linux with a TPM 2.0 | `tpm` | `{"tpm": "0x81010011"}` |
| a Mac (Apple Secure Enclave) | `secure-enclave` | `{"secure-enclave": "my-agent"}` |
| Windows with a TPM | `windows-tpm` | `{"windows-tpm": "my-agent"}` |
| a TROPIC01 USB devkit | `tropic01` | `{"tropic01": {"port": "/dev/ttyACM0", "slot": 1}}` |

Record what was built: `target/debug/agent-signer --version` prints `agent-signer 0.1.0 (commit <40 hex
digits>)`, and adds `, with uncommitted changes` when the sources differ from that commit.

## 2. The agent's key, in this machine's chip

```sh
agent-signer key create --enclave my-agent        # macOS
agent-signer key create --handle 0x81010011       # Linux TPM
agent-signer key create --cng my-agent            # Windows
agent-signer key create --tropic01 /dev/ttyACM0 --slot 1
```

It prints the public key, `x` and `y`. Only that half ever leaves the chip. `key check` with the same option
signs a random digest and verifies it, without any transaction.

## 3. The owner's key (the owner's step)

The owner key is the account's root. It should not be on the agent's machine: whoever controls this machine
must not be able to widen the agent's limits. The owner makes the key on a device of their own and sends back
only its **public** half, the `x` and `y` that `key show` prints there. A public key is safe to paste.

Ask the owner for `x` and `y`. Do not ask for anything else, and do not offer to hold the owner key "for now".
The agent-keys documentation lists the owner devices that have been tested (`docs/HOW_IT_WORKS.md`,
`docs/YUBIKEY.md`).

## 4. The config

```json
{
  "deployments": "<path to agent-keys>/contracts/deployments/84532.json",
  "owner": { "yubikey": { "slot": "9c" } },
  "ownerPublicKey": { "x": "0x<64 hex, from the owner>", "y": "0x<64 hex, from the owner>" },
  "agent": { "secure-enclave": "my-agent" },
  "agentPublicKey": { "x": "0x<64 hex, from step 2>", "y": "0x<64 hex, from step 2>" },
  "permissionId": "0x61673031",
  "salt": "0x0",
  "policy": {
    "allow": [
      { "target": "0x<demoCounter here>", "selector": "0xd09de08a" }
    ],
    "maxValuePerOp": "0",
    "budget": "3000000000000000",
    "validUntil": 1798675200
  }
}
```

- `owner` says where the owner key lives on the **owner's** machine. On this machine it is never opened: the
  agent's operations need only `ownerPublicKey`.
- `permissionId`: any four bytes, unique within the account.
- `policy` is the first mandate. Write it from what the user says the agent is for, and start narrow: the
  exact contracts and functions, small caps, a window of days or weeks. The example allows one call,
  `increment()` on the project's demo counter (`0x<demoCounter here>` is `demoCounter` in the deployments file
  the config names), and no ETH transfers; `budget` still has to cover the gas of
  the operations the account pays for itself. Every field: `docs/AGENT_CONFIG.md` in agent-keys.
- A token the agent may move gets an entry in `tokens` (limits in its base units), and every entry says who the
  token may be paid to: `"payees": ["0x<address>", …]`, the only recipients, spenders and x402 sellers, or
  `"payees": "none"`, paid to nobody, for a token only a venue charges (the CLI refuses `"none"` beside a
  `transfer` or `transferFrom` of the token in `allow`, or beside `"x402": true`). `"anyone"` and an entry
  without `payees` are refused by the account's first operation and by `permission add` (agent-keys #514; the
  release `0.1.0-pre.5` or later: the release `0.1.0-pre.4` still takes `"anyone"` and knows no `"none"`). A seller met later is added by the owner,
  with `permission rotate --add-payee`.
- A mandate for a common case need not be put together by hand once the account exists: agent-keys'
  `examples/mandates/` has six starter configs (paying listed x402 sellers, with gas in the token or with
  feedback; one token to one address; sell orders of one pair; calls only), each with placeholders the tool
  refuses until they are filled. The owner installs one with `permission add` or `permission rotate` (the
  release `0.1.0-pre.6` or later). The account's first mandate is still the one written here.
- Unknown fields are refused, so a typing error in a field name does not pass silently.
- `"ownerKeyOnly": true` (optional) creates the account from the owner's key alone: its address then follows
  from the owner's key, the salt and the deployed contracts only, whatever mandates it gets later, and the owner installs the first
  mandate with their own key (step 7). Without it, the account is created with the file's `policy` already in
  it, by the agent's first operation.

The `.env` beside it names the RPC and the delivery, and stays out of any repository:

```
BASE_SEPOLIA_RPC_URL=https://…
BUNDLER_URL=<the bundler's URL>
```

The tool takes the RPC from `BASE_SEPOLIA_RPC_URL`, or from `RPC_URL`, whatever the chain.

With `BUNDLER_URL`, a bundler puts each operation on chain from its own wallet and is repaid from the account's
balance, through the EntryPoint, within the mandate's budget: the `.env` holds no key. agent-keys'
`docs/GETTING_STARTED.md` names a free endpoint for Base Sepolia. Without a bundler, `GAS_WALLET_KEYFILE`
names a file with the key of a small funded account that submits the operations; `account fund` and
`account create` always send from it. It has no rights over the agent's account, and it is an ordinary hot
wallet outside what agent-keys protects: keep a few dollars in it.

## 5. The address

```sh
agent-signer account status --agent agent.json --env-file .env
```

The address is derived from three things in the file: the owner's public key, the first mandate and the salt.
The account does not exist yet, and nothing has been signed.

## 6. The owner's check, before any money goes in (the owner's step)

The first operation creates the account with the owner key and the mandate **that the file names**, and it is
signed by the agent's key alone. So whoever wrote the file chose who the owner is. Before funding the address,
the owner confirms two things:

- **The owner key in the file is theirs.** Compare `ownerPublicKey` (`x` and `y`, every digit) with what their
  own device shows for `key show`.
- **The mandate is what they want.** Read it to them in plain words (the mandate-review skill of this repository does this, if it is installed), or
  have them read `policy` themselves.

Hand both to the owner and wait for their yes. Do not fund on their behalf before it. (With `ownerKeyOnly`
the owner signs the first mandate themselves, so the second check is part of their own install; the first still
comes before any money goes in.)

## 7. Fund, and the first operation

With a bundler, the owner sends some test ETH to the address from step 5, from any wallet; with a gas
wallet, `account fund` sends it from there. Then the agent's first operation creates the account:

```sh
agent-signer account fund --agent agent.json --env-file .env --wei 2000000000000000   # only with a gas wallet
agent-signer demo --agent agent.json --env-file .env                                  # creates the account
```

`account fund` refuses to send to an address that could never be deployed; a transfer from another wallet has
no such check, so let the owner's check of step 6 come first. `demo` increments the project's counter, so it
needs that call in `allow`; any other allowed call through `op send` creates the account as well.

With `ownerKeyOnly`, `demo` does not create the account. After `account fund`, the account is created first
and the mandate after it:

```sh
agent-signer account create --agent agent.json --env-file .env     # a plain call of the factory, from the gas wallet
```

Anyone may make that call: the address commits to the owner's key, so it creates nothing but what the file
describes. Without a gas wallet, any wallet can send it: `account init-data` prints it as `initCode` (the
factory's address, then the call). Then the owner's step: `agent-signer permission add --agent agent.json --env-file .env`, first with
`--dry-run`, on the owner's machine (from the phone too). Until both are done the agent's operations are refused,
naming the two steps; then `demo` runs as above.

Then pin the address in the config, because the derived address changes as soon as the mandate changes (with
`ownerKeyOnly` it does not; a config with venues needs the pin all the same):

```json
"account": "0x<the address from account status>"
```

## 8. Check what the chain holds

```sh
agent-signer permission show --agent agent.json --env-file .env --check --installed   # exit code 0, every line ok
agent-signer owner status    --agent agent.json --env-file .env     # the root key, and the recovery state
```

The owner can read the root key from the chain without this tool or this machine, and compare it with their
device once more (`p256Validator` is in the deployments file):

```sh
cast call <p256Validator> "publicKeys(address)(uint256,uint256)" <account> --rpc-url <rpc>
```

## 9. What remains with the owner (the owner's steps)

Say these plainly at the end; they are the difference between an account that survives a lost device and one
that does not.

- **A recovery key.** Without one, a lost or stolen owner device leaves the agent running until its mandate
  expires and the account frozen after that. The owner creates a cold key file on removable media
  (`key create --keyfile …`), names it as `"recovery"` in the config on their own machine, and installs it
  with `owner add-recovery`. `owner status` then shows `installed = true, may take root = true`. If the file is later lost, stolen
  or changes hands, `owner replace-recovery` puts a new key in its place and the old one signs nothing more.
- **Keep the owner device away from this machine**, and the recovery file away from both.
- **Rehearse the recovery** once (`docs/RECOVERY_DRILL.md` in agent-keys).
- **The mandate ends at `validUntil`.** Renewing it is an owner operation; note the date.
