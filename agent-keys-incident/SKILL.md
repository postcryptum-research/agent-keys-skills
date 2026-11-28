---
name: agent-keys-incident
description: The runbook for an agent-keys account when a device or a key is lost, stolen or suspected compromised (the machine the AI agent runs on, the owner's device such as a YubiKey or phone, or the cold recovery file). Use this skill whenever the user says a laptop, server, phone or security key that holds an agent-keys key was stolen, lost, wiped, broken or hacked, that an agent is "doing things it should not", that they forgot a PIN or passphrase, or asks how to revoke, stop, rotate or recover an agent-keys agent or account. It works out which key is affected, reads the account's state, and hands the owner the exact commands in the right order. It never runs them itself.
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

What you run yourself only reads: these three, `--help` of a command you are about to hand over, and `cast`
calls that read the chain.

```sh
"$AGENT_SIGNER" account status  --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"   # address, balances
"$AGENT_SIGNER" permission show --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"   # the mandate, and what is spent
"$AGENT_SIGNER" owner status    --agent "$AGENT_CONFIG" --env-file "$AGENT_ENV_FILE"   # the root key; is a recovery key installed
```

These need a config that names the account and an RPC. When the agent's machine is gone, its chip is gone too:
the config used on the owner's machine must carry `agentPublicKey`, or the commands will try to open a key
that is not there. If it is missing, read the key from the chain and add it to the config as
`"agentPublicKey": {"x": "0x…", "y": "0x…"}` (`p256Signer` is in the deployments file; the id is the
permission id padded with zeros to 32 bytes):

```sh
cast call <p256Signer> "publicKeys(bytes32,address)(uint256,uint256)" <permission id>00000000000000000000000000000000000000000000000000000000 <account> --rpc-url <rpc>
```

The tool shortens keys in what it prints; take full values from the config or from the chain.

## First: which key, and does a stranger hold it

Ask only what you cannot read:

- which device, and was it **stolen** (someone else holds the chip) or **lost or broken** (nobody does);
- what else was on it: a copy of the owner's key file or of the recovery file, or the key file of a gas
  wallet. A machine that also held the owner's key or the recovery file is not "the agent's machine": use the
  branch for that key as well, and that one first.

Do not wait for the answers before reading the state with the three commands above. From `permission show`
take the permission id, the calls and recipients allowed, the cap per operation, the budget and what is spent
(the budget left is the difference; gas is charged to it too), each token's line, and `validUntil` (a Unix
time: `date -u -r <n>` on macOS, `date -u -d @<n>` on Linux). From `owner status` take whether a recovery key
is installed. Read what the account actually holds, since a budget is only worth what is there: the ETH
balance from `account status`, each token with
`cast call <token> "balanceOf(address)(uint256)" <account> --rpc-url <rpc>`.

Your answer leads with the command to run now. Right under it, what is at stake, in numbers: with the
agent's machine it is the budget left and the token budgets left (or the balances, if smaller), to the
recipients the mandate allows, and nothing more.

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
   Use the config the permission was installed from: when the mandate has venues, the same operation then
   takes back the allowances their contracts were given, and orders the agent signed stop being honoured by
   the account. It prints `revoked permission 0x…: tx 0x… (block …, … gas)`. From that block the agent's key signs nothing
   the account accepts. Payments it already authorised through x402 and that have not settled die with it.
   The command is delivered like any operation: by the gas wallet or the bundler named in the `.env` on the
   owner's machine. If that would be a gas wallet whose key was also on the stolen machine, it may be empty by
   now: use another funded one, or a bundler (`--bundler <url>`).
2. You check: `permission show` now prints `on chain: NOT INSTALLED — the config describes nothing the account
   enforces`. Then say what left the account before the revocation: compare the balances and `spent` with
   your first reading, and look at the account's page on the chain's explorer where there is one.
3. If a gas wallet's key file was on that machine: it is an ordinary key in a file, with no mandate over it,
   so everything that account holds is exposed, and that can be more than the agent's budget. It has no rights
   over the agent's account. Whoever holds a copy of that key moves what is left to a new address, after the
   revocation if this wallet is what delivers it. This tool does not manage that key; do not ask for it.
4. Later, on the replacement machine: a new agent key in its chip (`key create`), a config with that key and a
   **new** `permissionId`, and the owner installs it with `permission add` (first with `--dry-run`). The
   account, its address and its funds stay as they are. The new mandate starts with nothing spent.

If the replacement key already exists, `permission rotate --old-id <old id>` does steps 1 and 4 in one
operation, and keeps the old permission's guardian, if any, for the new one, and its pauses of the parts the
new mandate keeps, as the owner's. Do not wait for a replacement to revoke.

### A part of the mandate misbehaves (a venue's decoder, the Safe judge), the agent is fine

On a policy divided into parts (agent-keys #251), one part can be stopped and the rest of the mandate keeps
working. The owner runs:

```sh
agent-signer permission pause --agent <config> --env-file <.env> --module <the decoder's or judge's address>
```

The guardian the owner named for the mandate (`permission show` prints it) can do the same from its own
address: `pause(account, permissionId right-padded to 32 bytes, module, true)` on the policy. The command
tries the call from the account first and says so when the policy has no guardian (every policy deployed
before the division): then the owner revokes or rotates as below. `permission show` prints a `PAUSE module`
line while it holds; `--lift` lifts it. The guardian lifts only its own pause, never the owner's. A pause
stops new calls through the part; an order the agent registered at that venue before it stays good until it
expires, and only a revocation (`permission revoke`) ends those at once. If the agent itself is in doubt, or
such an order must not settle, a pause is not enough: revoke.

### The agent's key is lost, nobody else has it (a wiped chip, a dead machine)

No hurry: a dead key signs nothing. The owner installs a new one with `permission rotate --old-id <old id>`,
as in step 4 above. If you cannot rule out that someone has the machine, treat it as stolen.

### The owner's device was stolen or lost

Without its PIN or biometric the holder can do nothing. With it, everything. The agent keeps working within
its mandate meanwhile.

- **A recovery key is installed** (`owner status`: `installed = true`). The owner, with the recovery file and
  a new owner key ready, runs both steps in one sitting:
  ```sh
  agent-signer owner recover --agent <config> --env-file <.env>
  agent-signer owner set-root --agent <config> --env-file <.env> --as-recovery \
    --validator <p256Validator> --retire <p256Validator> --not-a-phone \
    --new-key '<the new owner key, as a config names it>'
  ```
  `<p256Validator>` is in the deployments file the config points to. The first command makes the recovery key
  root (`owner status`: `is root now = true`); the second hands root to the new owner key and retires the
  stolen one, so it signs nothing any more.
  Between the two the recovery key is root: do not stop there. The new key has to show that it can sign before
  anything is sent; for a new key on another machine, the tool prints a challenge for `key prove` there
  (`--public-key x,y` instead of `--new-key`). Then `owner status` shows the new root key, and
  `permission show` shows the agent's mandate untouched.
  If the device was **stolen**, this is a race against its lock: start now.
- **No recovery key is installed.** Say it plainly: there is no move. Nobody can revoke or renew the agent or
  move funds outside the mandate. The agent runs until `validUntil` and the account is frozen after that. If
  the device may still turn up, a found device restores everything. What the agent itself is allowed to move
  is the only way value can still leave: read the mandate for it.

### Both the agent's machine and the owner's device were stolen

The owner's device first (the recovery, above): it is the larger risk and a race. Then the new owner key
revokes the agent. The agent's part is bounded by the mandate from the first minute.

### The recovery file was stolen, with its passphrase

Its holder can take root at once: recovery has no delay. Without the passphrase the file is only an encrypted
blob. The tool has **no command that replaces or removes an installed recovery key** today
(`owner add-recovery` refuses when one is installed). Say so. What the owner's key can still do is move what
the account holds to an address the owner controls, with root operations, before the file is used; that is
the owner's decision. Report the gap to the agent-keys project.

### The recovery file or its passphrase is lost, nobody else has it

Nothing is at risk today, and nothing stands behind the owner key any more. For the same reason as above the
tool cannot install a second recovery key. Tell the owner that losing the owner device now would freeze the
account, and that the remedy needs the project.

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
Run with agent-keys at commit `9e5d331ea7706632e5a5651d4180a7ff10b15883`, `agent-signer` 0.1.0.
