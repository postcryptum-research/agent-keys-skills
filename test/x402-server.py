"""A minimal x402 server for local trials: 402 with PAYMENT-REQUIRED; a request that carries
PAYMENT-SIGNATURE is settled through the token's transferWithAuthorization, as a facilitator would,
and answered 200. /quote and /premium differ in price; /unsettled never settles; /claimed answers 200 and
reports a successful settlement it never made; /quiet settles and answers 500 with no PAYMENT-RESPONSE; /short
settles nothing and answers 402 with the facilitator's own shortage (x402's
invalid_exact_evm_facilitator_insufficient_balance), as a facilitator whose wallet cannot pay the gas does.
  x402-server.py <port> <rpc url> <token> <payee> <facilitator's test key>
"""
import base64, json, re, subprocess, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

port, rpc, token, payee, key = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]
PRICES = {"/quote": 1000, "/premium": 250000, "/unsettled": 1000, "/claimed": 1000, "/quiet": 1000, "/short": 1000}

class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        print(self.path, fmt % args, flush=True)

    def refuse(self, reason=None):
        offer = {"x402Version": 2, "resource": {"url": f"http://127.0.0.1:{port}{self.path}"},
                 "accepts": [{"scheme": "exact", "network": "eip155:84532", "amount": str(PRICES[self.path]), "asset": token,
                              "payTo": payee, "maxTimeoutSeconds": 120, "extra": {"name": "USDC", "version": "2"}}]}
        self.send_response(402)
        self.send_header("PAYMENT-REQUIRED", base64.b64encode(json.dumps(offer).encode()).decode())
        if reason:
            failed = {"success": False, "errorReason": reason, "transaction": "", "network": "eip155:84532"}
            self.send_header("PAYMENT-RESPONSE", base64.b64encode(json.dumps(failed).encode()).decode())
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        if self.path not in PRICES:
            self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers(); return
        payment = self.headers.get("PAYMENT-SIGNATURE")
        if not payment or self.path == "/unsettled":
            return self.refuse()
        p = json.loads(base64.b64decode(payment))["payload"]; a = p["authorization"]
        # the fields go to `cast` as arguments: hex and decimal only, so that none can read as an option
        fields = [a["from"], a["to"], a["value"], a["validAfter"], a["validBefore"], a["nonce"], p["signature"]]
        if not all(re.fullmatch(r"0x[0-9a-fA-F]+|[0-9]+", str(f)) for f in fields):
            return self.refuse()
        if self.path == "/short":
            # the facilitator says its own wallet cannot pay the settlement's gas: nothing settled
            return self.refuse("invalid_exact_evm_facilitator_insufficient_balance")
        if self.path == "/claimed":
            # says it settled, and settles nothing: the tool asks the token and says `booked:`
            claimed = {"success": True, "network": "eip155:84532", "payer": a["from"], "transaction": "0x" + "00" * 32}
            body = b'{"quote": "claimed, not settled"}'
            self.send_response(200)
            self.send_header("PAYMENT-RESPONSE", base64.b64encode(json.dumps(claimed).encode()).decode())
            self.send_header("Content-Length", str(len(body)))
            self.end_headers(); self.wfile.write(body); return
        sent = subprocess.run(
            ["cast", "send", token, "transferWithAuthorization(address,address,uint256,uint256,uint256,bytes32,bytes)",
             a["from"], a["to"], a["value"], a["validAfter"], a["validBefore"], a["nonce"], p["signature"],
             "--private-key", key, "--rpc-url", rpc, "--gas-limit", "10000000", "--json"], capture_output=True, text=True)
        if sent.returncode != 0 or json.loads(sent.stdout).get("status") != "0x1":
            print("settlement failed:", sent.stderr[-300:], flush=True)
            return self.refuse()
        if self.path == "/quiet":
            # settled, and the answer says nothing of it: the tool asks the token and says `settled:`
            self.send_response(500); self.send_header("Content-Length", "0"); self.end_headers(); return
        settled = {"success": True, "network": "eip155:84532", "payer": a["from"], "transaction": json.loads(sent.stdout)["transactionHash"]}
        body = json.dumps({"quote": "The key never leaves the chip.", "path": self.path}).encode()
        self.send_response(200)
        self.send_header("PAYMENT-RESPONSE", base64.b64encode(json.dumps(settled).encode()).decode())
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers(); self.wfile.write(body)

HTTPServer(("127.0.0.1", port), Handler).serve_forever()
