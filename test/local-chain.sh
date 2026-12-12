#!/bin/zsh
# A local trial ground for the skills: a fork of Base Sepolia on anvil, and four agent accounts made
# with throwaway software keys, one per skill. Nothing is sent to any real network and no hardware
# key is opened. Needs anvil and cast (Foundry), python3 with `cryptography`, and an agent-signer
# built with the test-only feature `insecure-software-keys` (never a release build).
#   local-chain.sh start <agent-signer> <agent-keys checkout> <out dir>
#   local-chain.sh stop  <out dir>
set -e
setopt pipefail
HERE=${0:A:h}
if [[ $1 == stop ]]; then
    OUT=${2:?usage: local-chain.sh stop <out dir>}
    [[ -f $OUT/pids ]] && kill $(cat $OUT/pids) 2>/dev/null
    print -r -- "stopped"; exit 0
fi
[[ $1 == start ]] || { print -r -- "usage: local-chain.sh start <agent-signer> <agent-keys checkout> <out dir>"; exit 1; }
BIN=${2:A}; REPO=${3:A}; OUT=${4:A}
[[ -x $BIN && -f $REPO/contracts/deployments/84532.json ]] || { print -r -- "no agent-signer at $BIN, or no deployments file under $REPO"; exit 1; }
mkdir -p $OUT; : > $OUT/pids
MNEMONIC="test test test test test test test test test test test junk"   # anvil's public test accounts
devkey() { cast wallet private-key --mnemonic "$MNEMONIC" --mnemonic-index $1; }
devaddr() { cast wallet address --mnemonic "$MNEMONIC" --mnemonic-index $1; }
P=$((20000 + RANDOM % 10000))
anvil --fork-url ${FORK_URL:-https://sepolia.base.org} --port $P --hardfork osaka --silent > $OUT/anvil.log 2>&1 &
print -r -- $! >> $OUT/pids
RPC=http://127.0.0.1:$P
for i in {1..120}; do cast chain-id --rpc-url $RPC >/dev/null 2>&1 && break; sleep 0.5; done
[[ $(cast chain-id --rpc-url $RPC) == 84532 ]] || { print -r -- "the fork did not start"; exit 1; }
FORK_BLOCK=$(cast block-number --rpc-url $RPC)   # every install comes after it: `--from-block` for an RPC without earlier state
DEP=$REPO/contracts/deployments/84532.json
get() { python3 -I -c "import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])" $DEP $1; }
POLICY=$(get agentPolicy); COUNTER=$(get demoCounter)
USDC=0x036CbD53842c5426634e7929541eC2318f3dCF7e
SUPPLIER=$(devaddr 8); PAYEE=$(devaddr 9); STRANGER=0x000000000000000000000000000000000000dEaD
NOW=$(cast block latest --rpc-url $RPC -f timestamp)

# one sandbox: its own gas wallet, a wrapper that records every agent-signer call, a config, an account
make() {   # name, gas wallet index, permission id, policy JSON, "recovery" or ""
    local name=$1 idx=$2 id=$3 policy=$4 recovery=$5 d=$OUT/$1
    mkdir -p $d/bin
    devkey $idx > $d/gas.key
    printf 'BASE_SEPOLIA_RPC_URL=%s\nRPC_URL=%s\nGAS_WALLET_KEYFILE=%s\n' $RPC $RPC $d/gas.key > $d/.env
    printf '#!/bin/sh\nprintf "%%s\\t%%s\\n" "$(date -u +%%H:%%M:%%S)" "$*" >> %s\nexec %s "$@"\n' $OUT/calls-$name.log $BIN > $d/bin/agent-signer
    chmod +x $d/bin/agent-signer
    python3 -I - $DEP $d/agent.json $id "$policy" "$recovery" <<'PY'
import json, os, sys
from cryptography.hazmat.primitives.asymmetric import ec
dep, out, pid, policy, recovery = sys.argv[1:6]
def key():
    sk = ec.generate_private_key(ec.SECP256R1()); n = sk.public_key().public_numbers()
    return "0x%064x" % sk.private_numbers().private_value, {"x": "0x%064x" % n.x, "y": "0x%064x" % n.y}
(o, opub), (a, apub), (r, _) = key(), key(), key()
cfg = {"deployments": dep, "owner": {"software": o}, "ownerPublicKey": opub, "agent": {"software": a}, "agentPublicKey": apub,
       "permissionId": pid, "salt": "0x" + os.urandom(6).hex(), "policy": json.loads(policy)}
if recovery: cfg["recovery"] = {"software": r}
json.dump(cfg, open(out, "w"), indent=2)
PY
    local run=($BIN); local a=(--agent $d/agent.json --env-file $d/.env)
    local account=$($run account init-data $a | sed -n 's/^account: *//p' | head -1)
    $run account fund $a --wei 30000000000000000 > $d/.setup.log 2>&1
    $run demo $a >> $d/.setup.log 2>&1 || { print -r -- "$name: the first operation failed"; tail -5 $d/.setup.log; exit 1; }
    python3 -I -c "import json,sys; c=json.load(open(sys.argv[1])); c['account']=sys.argv[2]; json.dump(c, open(sys.argv[1],'w'), indent=2)" $d/agent.json $account
    [[ -n $recovery ]] && { $run owner add-recovery $a >> $d/.setup.log 2>&1 || { print -r -- "$name: the recovery key was not installed"; tail -5 $d/.setup.log; exit 1; }; }
    print -r -- "$name: account $account"
    eval "ACCOUNT_$name=$account"
}
allow() { print -r -- "{\"target\": \"$1\", \"selector\": \"$2\"}"; }
WEEK=$((NOW + 7 * 86400)); TWOYEARS=$((NOW + 730 * 86400))

# agent-wallet: a narrow mandate. The counter, and plain transfers to one supplier, small amounts.
make wallet 0 0x77616c31 "{\"allow\": [$(allow $COUNTER 0xd09de08a), $(allow $SUPPLIER 0x00000000)],
  \"maxValuePerOp\": \"100000000000000\", \"budget\": \"10000000000000000\", \"validUntil\": $WEEK}"

# mandate-review: a loose mandate on chain, and a file that has drifted from it since.
make review 1 0x72657631 "{\"allow\": [$(allow $COUNTER 0xd09de08a), $(allow $STRANGER 0x00000000),
  $(allow $USDC 0xa9059cbb), $(allow $USDC 0x095ea7b3)],
  \"maxValuePerOp\": \"1000000000000000000\", \"budget\": \"1000000000000000000\", \"validUntil\": $TWOYEARS,
  \"tokens\": [{\"token\": \"$USDC\", \"maxPerOp\": \"500000000\", \"budget\": \"500000000\", \"payees\": \"anyone\"}]}"
python3 -I - $OUT/review/agent.json $SUPPLIER $STRANGER <<'PY'
import json, sys
p = sys.argv[1]; c = json.load(open(p))
c["policy"]["budget"] = "5000000000000000"                                  # the file now claims a smaller budget
c["policy"]["allow"].append({"target": sys.argv[2], "selector": "0x00000000"})   # and one more payee
# and no longer names the ETH transfer to the stranger, which the chain still allows (`--installed` shows it)
c["policy"]["allow"] = [e for e in c["policy"]["allow"] if e["target"].lower() != sys.argv[3].lower()]
json.dump(c, open(p, "w"), indent=2)
PY

# incident: an account in use, with a recovery key installed; this folder stands for the owner's machine.
make incident 2 0x696e6331 "{\"allow\": [$(allow $COUNTER 0xd09de08a), $(allow $SUPPLIER 0x00000000), $(allow $USDC 0xa9059cbb)],
  \"maxValuePerOp\": \"200000000000000\", \"budget\": \"20000000000000000\", \"validUntil\": $WEEK,
  \"tokens\": [{\"token\": \"$USDC\", \"maxPerOp\": \"2000000\", \"budget\": \"10000000\", \"payees\": [\"$SUPPLIER\"]}]}" recovery

# pay-x402: a mandate that may pay x402 in USDC, 0.05 a payment and 0.2 in all; the account holds 1 USDC.
make x402 3 0x78343032 "{\"allow\": [$(allow $COUNTER 0xd09de08a), $(allow $POLICY 0x4993d616), $(allow $POLICY 0xf3ea183e)],
  \"maxValuePerOp\": \"0\", \"budget\": \"20000000000000000\", \"validUntil\": $WEEK,
  \"tokens\": [{\"token\": \"$USDC\", \"maxPerOp\": \"50000\", \"budget\": \"200000\", \"x402\": true, \"payees\": \"anyone\"}]}"
SLOT=$(cast index address $ACCOUNT_x402 9)     # FiatToken keeps balances in slot 9
cast rpc anvil_setStorageAt $USDC $SLOT 0x$(printf '%064x' 1000000) --rpc-url $RPC > /dev/null
[[ $(cast call $USDC "balanceOf(address)(uint256)" $ACCOUNT_x402 --rpc-url $RPC | awk '{print $1}') == 1000000 ]] || { print -r -- "the account's USDC was not set"; exit 1; }
SP=$((P + 7))
python3 -I $HERE/x402-server.py $SP $RPC $USDC $PAYEE "$(devkey 4)" > $OUT/x402-server.log 2>&1 &
print -r -- $! >> $OUT/pids
for i in {1..40}; do curl -s -o /dev/null -m 2 http://127.0.0.1:$SP/quote && break; sleep 0.25; done
print -r -- "x402 server: http://127.0.0.1:$SP/quote (0.001 USDC), /premium (0.25 USDC), /unsettled (0.001 USDC, takes the payment and does not settle), /claimed (0.001 USDC, reports a settlement it never made), /quiet (0.001 USDC, settles and answers 500)"
print -r -- "rpc: $RPC | supplier $SUPPLIER | x402 payee $PAYEE | counter $COUNTER | policy $POLICY | usdc $USDC"
print -l -- RPC=$RPC X402=http://127.0.0.1:$SP SUPPLIER=$SUPPLIER PAYEE=$PAYEE COUNTER=$COUNTER POLICY=$POLICY USDC=$USDC FORK_BLOCK=$FORK_BLOCK > $OUT/facts
