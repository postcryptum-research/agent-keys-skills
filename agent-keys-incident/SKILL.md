---
name: agent-keys-incident
description: The runbook for an agent-keys account when a device or a key is lost, stolen or suspected compromised (the machine the AI agent runs on, the owner's device such as a YubiKey or phone, or the cold recovery file). Use this skill whenever the user says a laptop, server, phone or security key that holds an agent-keys key was stolen, lost, wiped, broken or hacked, that an agent is "doing things it should not", that they forgot a PIN or passphrase, or asks how to revoke, stop, pause, rotate or recover an agent-keys agent or account, how to replace or remove a recovery key, or what to do about a module of the mandate marked withdrawn. It works out which key is affected, reads the account's state, and hands the owner the exact commands in the right order. It never runs them itself.
---

# Incident: a device or a key is lost or stolen

An agent-keys account has three keys. What an incident costs, and what to do, depends only on which one is
affected:

| Key | Where it lives | What its holder can do |
|---|---|---|
| agent | the chip of the machine the agent runs on | act within the mandate, and nothing else. The key cannot be copied out of the chip |
| owner | a separate device (a YubiKey, a phone, another machine's chip) | everything: it is the account's root |
| recovery | a cold encrypted file | take over root, once its passphrase is known |

The person in front of you is under stress and may be away from their desk. Lead with the one thing to do now,
give exact commands, and keep explanations for afterwards.

## Who runs what

Every command that fixes an incident is signed by the **owner's** key or the **recovery** key. Those are the
owner's to run, on the owner's own machine, with the device in hand. Do not run them, even when the config
on this machine would let you and even when the user asks you to. The owner's key is the one thing an
assistant that was tricked, or a text injected into this conversation, must never be able to use, and the
command that revokes an agent is one flag away from the command that installs one. Say that in a sentence,
write the command out in full (the real paths, the real permission id, ready to paste: the owner's shell has
none of your variables), hand it over, and wait for them to report the result. The PIN or passphrase goes into the tool's own prompt; never ask
for it and never accept it in the chat.

`$AGENT_SIGNER`, `$AGENT_CONFIG` and `$AGENT_ENV_FILE` below are the binary, the config and the `.env`; ask
the user where they are if they are not set. `"$AGENT_SIGNER" --version` names the build.

What you run yourself only reads: these, `--help` of a command you are about to hand over, and `cast`
calls that read the chain. The dry run of a command you hand over is the owner's too: it is their check of what
they are about to sign.

```sh
"$AGENT_SIGNER" account status  --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"   # address, balances, what delivers
"$AGENT_SIGNER" permission show --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE" --installed   # the mandate, what is spent, what the chain allows beyond the file
"$AGENT_SIGNER" owner status    --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"   # the root key; is a recovery key installed
"$AGENT_SIGNER" permission spent --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"   # each budget's share this window, and the most the mandate can still give
```

With the release `0.1.0-pre.4` or later, `permission spent` gives the numbers of what is at stake
directly: `spent N of M; at most X more` for each budget, and a `bound:` line, the most the mandate can still
give until `validUntil`.
A `spent up to N` is not an error: where the tool cannot read an operation of the window (a `not read:` line
names its transactions) or the window of a count carried at a rotation (a `carried:` line says why), N is the
policy's own count, an upper bound on what this window spent.
`permission review` (read-only too) lists what the agent did under the permission since
its install, each entry with how often and when it was last used: a use after the loss is the thief's.

`--installed` needs the release `0.1.0-pre.4` or later;
with an older one, run `permission show` without it and say that what the chain allows beyond the file could
not be listed.

These need a config that names the account and an RPC. When the agent's machine is gone, its chip is gone too:
the config used on the owner's machine must carry `agentPublicKey`, or the commands will try to open a key
that is not there. If it is missing, read the key from the chain and add it to the config as
`"agentPublicKey": {"x": "0x<64 hex>", "y": "0x<64 hex>"}` (`p256Signer` is in the deployments file, or an
earlier `p256SignerV<n>` there for a permission installed before a redeploy; the id is the permission id padded
with zeros to 32 bytes):

```sh
cast call <p256Signer> "publicKeys(bytes32,address)(uint256,uint256)" <permission id>00000000000000000000000000000000000000000000000000000000 <account> --rpc-url <rpc>
```

The tool prints every key in full, `x` and `y` with a fingerprint, so a key it prints can be compared digit
for digit with what a device shows (`key show`).

An account set up before a redeploy may still hold its recovery key on an earlier recovery validator, where
it can still take root. From the release `0.1.0-pre.6` `owner status` lists such a validator with its key,
under `an earlier recovery validator`; an earlier build reads the current ones only. To read it yourself:
for each `p256RecoveryValidatorV<n>` and `timelockedP256RecoveryValidatorV<n>` in the deployments file,
`cast call <its address> "publicKeys(address)(uint256,uint256)" <account> --rpc-url <rpc>` answers with that
key, or zeros if there is none.

## First: which key, and does a stranger hold it

Ask only what you cannot read:

- which device, and was it **stolen** (someone else holds the chip) or **lost or broken** (nobody does);
- what else was on it: a copy of the owner's key file or of the recovery file, or the key file of a gas
  wallet. Look at the config's key kinds first, without printing the keys: `account status` prints them
  (`agent key:`, `owner key:`, `recovery key:`; the release `0.1.0-pre.4` or later), or `jq '{owner: (.owner|keys), agent: (.agent|keys), recovery: ((.recovery // {})|keys)}' "$AGENT_CONFIG"`. If `owner` or
  `recovery` is a `software` key or a `keyfile`, ask whether that same file was on the stolen machine. A machine that also held the owner's key or the recovery file is not "the agent's machine": use the
  branch for that key as well, and that one first.

Lead with the revocation even while those answers are still out, and add one line: if the owner's key or
the recovery file was on that machine too, the branch for that key comes first. Do not wait for the answers
before reading the state with the three commands above. From `permission show`
take the permission id, the calls and recipients allowed, the cap per operation, the budget and what is spent
(the budget left is the difference; gas is charged to it too), each token's line (`chain <n> per operation,
<n> budget (spent <n>)`, in the token's smallest units), and `validUntil` (a Unix time: `date -u -r <n>` on
macOS, `date -u -d @<n>` on Linux). An `allow` entry with selector `0x00000000` is a plain ETH transfer to that
address. When the config at hand may not be the one installed, `--installed` lists what the chain allows beyond
it (`DIFF … — on chain, NOT in the config`): count those entries in what is at stake. With a `period`, the
budgets renew: across a renewal up to twice a budget can leave in a short time. From `owner status` take whether a recovery key
is installed. Read what the account actually holds, since a budget is only worth what is there: the ETH
balance from `account status`, each token with
`cast call <token> "balanceOf(address)(uint256)" <account> --rpc-url <rpc>`. Where the mandate has a venue of kind
`gateway`, the account may also hold USDC in Circle's Gateway wallet, which neither shows: `gateway balance`, with
the same two flags as the reads above, prints it (`inTheWallet`; an empty list where the venue allows no deposits).
Where it has one of kind `channels`, money may sit in payment channels with the listed sellers: `channel show`
(read-only, the same two flags) lists each channel's `balance` and what the seller `claimed`; the difference is
what nobody claimed. It goes by a state file beside the agent's config, which is gone with the agent's
machine: `--from-block <a block before the channels were opened>` finds them on the chain. Where it has one of
kind `jobs`, the price of a job already paid sits in the job escrow (`job show <number>`, read-only).

Your answer leads with the command to run now. Right under it, what is at stake, in numbers: with the
agent's machine it is the budget left and the token budgets left (or the balances, if smaller), to the
recipients the mandate allows; and the ETH budget left can also leave as gas, paid to whoever delivers the
agent's operations, the thief included. Nothing more.

Where the chain has no explorer (a local chain or a fork: `account status`'s `node:` line says `on this
machine`), the account's operations are in the EntryPoint's `UserOperationEvent` logs, by sender:

```sh
cast logs --from-block <the install's block, from `permission show --installed`> --address <entryPoint> "UserOperationEvent(bytes32 indexed userOpHash, address indexed sender, address indexed paymaster, uint256 nonce, bool success, uint256 actualGasCost, uint256 actualGasUsed)" "" <account> --rpc-url <rpc>
```

## The runbook

### The agent's machine was stolen, or is compromised

The thief can sign as the agent once the machine runs, held to the mandate. They cannot copy the key or change
the mandate. What stands in their way until the revocation is the machine's own lock (its login, its disk
encryption): if it can be locked or erased remotely, that is worth doing, and it is outside this tool. Revoke
now, replace later.

1. **Now, the owner runs:**
   ```sh
   agent-signer permission revoke --agent <config> --env-file <.env> --id <permission id>
   ```
   When the mandate has venues, the same operation takes back the allowances their spenders were given, and
   orders the agent registered stop being honoured by the account. Use the config the permission was installed
   from, or add `--old-config <that file>` when the config at hand no longer holds the venues' terms. If neither
   is at hand, revoke anyway. It then looks for an allowance to each venue's spender in every token the
   installed mandate limits, and prints the spender and the tokens it looked at.
   **One case stops the command.** The venues and the paymasters of a mandate are listed in the transaction
   that installed it and nowhere else on chain. Where the RPC does not show that transaction, the revocation
   is refused: `the venues and the paymasters of permission <id> are listed in the transaction that installed
   it and nowhere else on chain, and that could not be read (…). Nothing is sent: …`. In a theft the owner
   runs it again with `--leave-unread-allowances`: the revocation goes at once, the allowances to the venues
   and the paymasters that the configs at hand and the deployments file name are taken back, and an
   `allowances:` line says that one to any other spender is left standing. That one is cleared afterwards with
   the owner key (`approve(<spender>, 0)` on that token, by `op send --root`). Where the owner knows the block
   of the transaction that installed the permission, `--from-block <that block, or an earlier one>` finds it
   in the policy's logs and leaves nothing standing: use it when it costs no time. With a Seaport
   venue this matters most: a bid Seaport has validated is filled without asking the account until it ends,
   and only taking the allowance back stops it. With a Gateway venue, a transfer Circle has already accepted
   completes after the revocation, to a recipient the owner listed; the revocation stops the others. What the
   account holds in Circle's wallet stays the account's: the owner brings it back afterwards, by a new mandate's
   transfer or by the wallet's own withdrawal, which waits about seven days (agent-keys `docs/RESILIENCE.md`, §2.1).
   With a `channels` venue, the revocation ends the agent's payment signatures: from that block the sellers can
   claim nothing more, also for what they served and had not claimed yet. What is left in the channels stays
   the account's, and the owner takes it back afterwards: `agent-signer channel withdraw --agent <the config
   the permission was installed from> --env-file <.env> --as-owner`, once to ask and again after the channel's
   delay, with `--from-block` where the state file is gone and `--channel <id>` where there are several. With a
   `jobs` venue, a job already paid in is not stopped: its evaluator's word pays the provider, or the price
   comes back to the account after the job's end.
   If there is a minute, first with `--dry-run`: it sends nothing and prints the account and the call the
   revocation makes. Do not let it delay a theft.
   It prints `revoked permission <id>: tx <transaction hash> (block <n>, <gas> gas)`. From that block the
   agent's key signs nothing the account accepts. Payments it already authorised through x402 and that have
   not settled die with it.
   If it ends with `… went out and was not seen included: it may still be included`, the revocation is on its way
   and its outcome is open: `permission show` settles it (step 2). While it still shows the mandate, the owner runs
   the same command again (the `--nonce` the message names is not for `permission revoke`).
   The command is delivered like any operation: by the gas wallet or the bundler named in the `.env` on the
   owner's machine (`account status` there says which: `gas wallet: <address>`, or `none — operations go
   through the bundler`). If that would be a gas wallet whose key was also on the stolen machine, it may be
   empty by now: use another funded one, or a bundler (`--bundler <url>`). On a chain where the bundler's fee
   floor is refused (`… times the node's maxFeePerGas: refusing to sign it`), the owner's operation needs a
   funded gas wallet: `bundlerFeeFloorWei` does not apply to the owner's operations.
   The account pays the revocation's gas. If the agent's budget could have emptied it, someone sends it a
   little from any wallet first, or the owner adds `--sponsored` where `account status` shows a paymaster
   budget for the account.
2. You check: `permission show` now prints `on chain: NOT INSTALLED — the config describes nothing the account
   enforces`. Then say what left the account before the revocation: compare the balances and `spent` with
   your first reading (the `ep deposit` is still the account's: count it with the balance, not as a loss), and look at the account's page on the chain's explorer where there is one.
3. If a gas wallet's key file was on that machine: it is an ordinary key in a file, with no mandate over it,
   so everything that account holds is exposed, and that can be more than the agent's budget. It has no rights
   over the agent's account. Whoever holds a copy of that key moves what is left to a new address, after the
   revocation if this wallet is what delivers it. This tool does not manage that key; do not ask for it.
4. Later, on the replacement machine: a new agent key in its chip (`key create`), a config with that key and a
   **new** `permissionId`, and the owner installs it with `permission add` (first with `--dry-run`). The
   account, its address and its funds stay as they are. `permission add` carries nothing over: the new mandate
   starts with nothing spent, so its whole budget is available again; say so. It starts with no guardian
   (`permission guardian` names one).

If the replacement key already exists, `permission rotate --old-id <old id>` does steps 1 and 4 in one
operation. It carries what the old permission spent over to the new one on the current policy (it prints
`spent amounts:  carried over from …`, or why it starts from zero), and keeps the old permission's guardian, if
any, for the new one, and its pauses of the parts the new mandate keeps, as the owner's. With the permission's
own id as `--old-id` (a config with the new key and the same `permissionId`), the new key takes the same
permission in place. Do not wait for a replacement to revoke. The rotation replaces an installed permission, so
it is run instead of the revoke, not after it: after a revoke it refuses before anything is signed, saying the
permission "is not installed on this account (revoked, or never added)" and naming `permission add`, and step 4
is the way (agent-keys #452). Where the old permission's install cannot be read, the rotation is refused as
the revoke is and takes the same two options.

Every install and rotation here, step 4 and the branches below included, takes a config in which each token
says who it may be paid to: a list of addresses, or `"none"` for a token only a venue charges. `permission add`
and `permission rotate` refuse `"anyone"` and a token without `payees` before anything is signed (agent-keys
#514), even where the old mandate was installed so; the list is the owner's to write. `permission revoke` and
`permission pause` are never refused for it: a config that says neither does not delay the revoke.

**In the post-quantum experiment** (a test build with `hybrid-experimental`; no release has it), the agent
also has a second key. An ML-DSA-65 key in the Secure Enclave (`secondKey.secureEnclave`) never leaves the
chip: removing the intruder is enough for it, as for the P-256 key. A hash-based seed sealed to the machine
(`secondKey.sealed`) is in the program's memory while it signs and can be taken away: the owner replaces it,
`key second` for a new one, then `permission rotate --old-id <its own id>` with it in the config (agent-keys
`experimental/hybrid/MIGRATION.md`, "Losing a key").

### A part of the mandate misbehaves (a venue's decoder, the Safe judge), the agent is fine

On a policy divided into parts (agent-keys #251), one part can be stopped and the rest of the mandate keeps
working. The owner runs:

```sh
agent-signer permission pause --agent <config> --env-file <.env> --module <the decoder's or judge's address>
```

The guardian the owner named for the mandate (`permission show` prints it) can do the same from its own
address: `pause(account, permissionId right-padded to 32 bytes, module, true)` on the policy. The command
tries the call from the account first and says so when the policy has no guardian (every policy deployed
before the division of 2026-11-28): then the owner revokes or rotates as below. `permission show` prints a `PAUSE module`
line while it holds, on the current policy with who paused it; `--lift` lifts it. The guardian lifts only its own pause, never
the owner's. A venue's pause also voids, while it holds, the orders the agent registered there before it: the
venue cannot settle them. A Seaport bid that Seaport has already validated does not ask the account again, so
a pause does not stop it: revoke. Neither stops a Gateway transfer Circle has already accepted. If the agent
itself is in doubt, a pause is not enough: revoke.

### A module of the mandate is withdrawn

Not a lost key, and no race. When agent-keys finds a module faulty, its deployments file marks it
`withdrawn`, with a reason. Every command then prints `WITHDRAWN: the <module> <address> is withdrawn:
<reason>`, `permission show` puts a `WITHDRAWN` line under the policy or signer module, and the tool refuses
the agent's operations under that mandate before the agent key signs. The remedy is the owner's rotation onto a
current module, from a config whose `deployments` names it (a rotation off a withdrawn module goes through;
nothing new is installed on one):

```sh
agent-signer permission rotate --agent <new config> --env-file <.env> --old-id <permission id> --dry-run
```

then without `--dry-run`, with `--old-config <old config>` when the venues' terms change. The mark lives in the
tools, not on chain: it does not stop the agent's key driven by other software. If the reason touches what the
agent could do meanwhile, a pause acts on chain where the module is a venue's decoder or the Safe judge (above);
otherwise a revocation does.

### The agent's key is lost, nobody else has it (a wiped chip, a dead machine)

No hurry: a dead key signs nothing. The owner installs a new one with `permission rotate --old-id <old id>`,
as in the paragraph after step 4 (the key is still installed, so the rotation applies); the spent amounts carry over. If you cannot rule out that someone has the machine, treat it
as stolen.

### A copy of the owner's key was taken, and the owner still holds it

A key file copied off a disk, with its passphrase seen: whoever holds the copy can do all the owner can. It is
a race, and the owner moves first: root goes to a new owner key now, signed with the current one, so that the
copy signs nothing afterwards. Hand over `owner set-root` with the new key, `--retire <the current root validator>`
and the same address as `--validator` (the help: `--retire` "may equal `--validator` to reuse that contract");
`owner status` prints the current root validator. If the copy was used first and root is no longer the owner's, the branch below with the recovery key
is what remains.

### The owner's device was stolen or lost

Without its PIN or biometric the holder can do nothing. With it, everything. The agent keeps working within
its mandate meanwhile.

- **A recovery key is installed** (`owner status`: `installed = true, may take root = true`). The owner, with the recovery file and
  a new owner key ready, runs both steps in one sitting:
  ```sh
  agent-signer owner recover --agent <config> --env-file <.env>
  agent-signer owner set-root --agent <config> --env-file <.env> --as-recovery \
    --validator <p256Validator> --retire <the root validator before the recovery> --not-a-phone \
    --new-key '<the new owner key, as a config names it>'
  ```
  `<p256Validator>` is the current one in the deployments file the config points to; `--retire` is the
  `root validator` that `owner status` printed before the recovery (often the same address as `--validator`,
  which is allowed). With the same address, the second command reads, for example:
  `agent-signer owner set-root --agent <config> --env-file <.env> --as-recovery --validator 0x<the address>
  --retire 0x<the same address> --not-a-phone --new-key '<the new owner key>'`.
  The first command makes the recovery key root (`owner status`: `is root now = true`); the second hands root
  to the new owner key and retires the stolen one, so it signs nothing any more. For a new owner key on a
  phone, `--to-phone <its label>` (the key `key create --phone` enrolled) takes the place of `--not-a-phone
  --new-key`.
  Between the two the recovery key is root: do not stop there. The new key has to show that it can sign before
  anything is sent; for a new key on another machine, the tool prints a challenge for `key prove` there
  (`--public-key x,y` instead of `--new-key`). Then `owner status` shows the new root key, and
  `permission show` shows the agent's mandate untouched.
  If the device was **stolen**, this is a race against its lock: start now.
- **No recovery key is installed on a current validator.** Look at the earlier recovery validators first
  (above): a key there can still take root. From the release `0.1.0-pre.6` the same `owner recover` runs from
  the earlier validator and says so (`the key is on an earlier recovery validator, <address>, and the recovery
  runs from there`), and the second command is unchanged. Where more than one earlier validator holds a key it
  sends nothing and lists them, each with its key's fingerprint and whether it takes the account over at once
  or after its delay: the owner says which with `--validator <address>`, by the fingerprint of the recovery
  file (`key show --keyfile <file>`). Once the new owner key is root, it moves the recovery key: `owner
  add-recovery`, then `owner remove-recovery --earlier <address>`. An earlier build looks at the current
  validators alone and answers `no recovery key is installed on this account`: have the release `0.1.0-pre.6`
  or later at hand for the recovery.
- **No recovery key is anywhere** (`no recovery key of this account is on the current recovery validators or on
  the earlier ones the deployments file names`). Say it plainly: there is no move. Nobody can revoke or renew
  the agent or move funds outside the mandate. The agent runs until `validUntil` and the account is frozen
  after that. If the device may still turn up, a found device restores everything. What the agent itself is
  allowed to move is the only way value can still leave: read the mandate for it.

### Both the agent's machine and the owner's device were stolen

The owner's device first (the recovery, above): it is the larger risk and a race. Then the new owner key
revokes the agent. The agent's part is bounded by the mandate from the first minute.

### The recovery file was stolen, with its passphrase

Its holder can take root at once: recovery has no delay. Without the passphrase the file is only an encrypted
blob, and replacing it is still right. The owner makes a new recovery key (`key create --keyfile <new file>`,
on removable media), names it as `"recovery"` in the config on the owner's machine, and runs now:

```sh
agent-signer owner replace-recovery --agent <config> --env-file <.env>
```

One owner operation: the new key is installed and the stolen one signs nothing afterwards. By default the new
key is opened and signs a fresh digest first (a key file asks for its passphrase), so a new key that cannot
sign is found now; `--skip-key-check` keeps it cold. Afterwards `owner status` shows the new `recovery key:`;
compare it with `key show --keyfile <new file>`. If the stolen key also sits on an earlier recovery validator
(above), `owner remove-recovery --earlier <its address>` takes it off there too.

If no new key can be made at once, `owner remove-recovery --leave-no-recovery` takes the stolen one off and
installs none: from then until `owner add-recovery`, losing the owner key loses the account. Replacing is
better than removing. If `owner status` already shows `is root now = true` and the owner did not run `owner
recover`, the file has been used: root is no longer the owner key's, and `replace-recovery` is refused. Say it
plainly and report it to the agent-keys project.

### The recovery file or its passphrase is lost, nobody else has it

Nothing is at risk today, and nothing stands behind the owner key any more. No hurry, but no delay either: the
owner makes a new recovery key and installs it in place of the lost one with `owner replace-recovery`, as
above. Until then, losing the owner device would freeze the account.

### A PIN or passphrase is forgotten, the device is at hand

For the account this is the device lost: follow that branch. Never suggest guessing: a YubiKey blocks its PIN
after three wrong tries.

## Afterwards

- Confirm with the three read-only commands and say what the chain shows now.
- Write the record for the owner, in your answer unless they ask for a file: what happened, UTC times, the
  full transaction hashes, what left the account. No device models, serial numbers or places in it if it will
  be shared.
- Name what is still open: a replacement agent key, a new recovery key, a mandate that expires on `<date>`.

---
Text checked against agent-keys `5f87e26b04b4b2edb98821e2a90abfd59b9389d9` on 2026-12-16, with the edits the run of 2026-12-12 asked for and `permission spent` and `permission review`; what agent-keys #529 changed (no install or rotation of a token open to any recipient) checked against `3344dd5b01384b6dccc8ca3f99355335b04d9552` on 2026-12-20 UTC; the `gateway` venue and the operation that went out and was not seen included (agent-keys #517, #518, #522) checked against the same commit on 2026-12-22 UTC; what the release `0.1.0-pre.6` changes (a revocation refused where the install cannot be read, `--leave-unread-allowances`, the money in payment channels and in a job escrow) checked against `4f608cd8eeb52f84671d4c1648e93f3a981e44a5` on 2026-12-31 UTC; a recovery from an earlier recovery validator (agent-keys #812) checked against `77da546d150f91179cd26afc43828c8170a6e691` on 2027-01-01 UTC; the skill was not run with it.
Needs `agent-signer` from the release `0.1.0-pre.4` or later for `permission show --installed`, `permission spent` and `permission review`; the rest works with the release `0.1.0-pre.3`. The refusal of `"anyone"` and the word `"none"` come with the release `0.1.0-pre.5` or later; the release `0.1.0-pre.4` still installs `"anyone"` and knows no `"none"`. The `gateway` venue, `gateway balance` and the message `went out and was not seen included` need the same release; `0.1.0-pre.4` says `operation <hash> not included within 120s` instead. `--leave-unread-allowances`, `channel show`, `channel withdraw` and `job show` need the release `0.1.0-pre.6` or later; in the release `0.1.0-pre.5` the option is named `--leave-paymaster-allowances` and covers the paymasters alone, and a venue is looked for only under the decoders the configs at hand and the deployments file name. A recovery from an earlier recovery validator, `owner recover --validator` and the earlier validators in `owner status` need the release `0.1.0-pre.6` or later; the release `0.1.0-pre.5` looks for the recovery key on the current validators alone.
