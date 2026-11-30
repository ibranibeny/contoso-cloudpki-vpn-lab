# Contoso Company Portal - a tiny stdlib-only web app for the Cloud PKI VPN lab.
# It shows how the request reached it: client IP, forwarded headers, host and TLS.
import html, ipaddress, json, os, socket, datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

POOL = ipaddress.ip_network(os.environ.get("VPN_CLIENT_POOL", "172.16.201.0/24"))
# Private Link does not preserve the client IP: through the environment's private endpoint the app
# sees a NAT address from the shared range 100.64.0.0/10 (observed in the lab run: 100.100.x.x).
PL_NAT = ipaddress.ip_network("100.64.0.0/10")
REGION = os.environ.get("PORTAL_REGION", "indonesiacentral")
REVISION = os.environ.get("CONTAINER_APP_REVISION", "local")
REPLICA = socket.gethostname()

def client_view(headers, peer):
    xff = headers.get("X-Forwarded-For", "")
    chain = [p.strip() for p in xff.split(",") if p.strip()]
    first = chain[0] if chain else peer
    try:
        ip = ipaddress.ip_address(first)
        in_pool = ip in POOL
        private = ip.is_private
        pl_nat = ip in PL_NAT
    except ValueError:
        in_pool, private, pl_nat = False, False, False
    xh = {k: v for k, v in headers.items() if k.lower().startswith("x-") and "cookie" not in k.lower()}
    return {
        "clientIp": first,
        "forwardedChain": chain,
        "inVpnPool": in_pool,
        "privateSource": private,
        "privateLinkNat": pl_nat,
        "path": "vpn-pool" if in_pool else ("private-endpoint" if pl_nat else ("private" if private else "public")),
        "host": headers.get("Host", ""),
        "scheme": headers.get("X-Forwarded-Proto", "http"),
        "userAgent": headers.get("User-Agent", ""),
        "region": REGION,
        "revision": REVISION,
        "replica": REPLICA,
        "serverTimeUtc": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC"),
        "vpnPool": str(POOL),
        "xHeaders": xh,
    }

PAGE = """<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Contoso Company Portal</title><style>
:root{--blue:#0078d4;--ink:#1b1b1b;--sub:#616161;--line:#e1e1e1;--ok:#107c10;--warn:#c75000}
*{box-sizing:border-box}body{margin:0;font-family:"Segoe UI",-apple-system,BlinkMacSystemFont,Roboto,Helvetica,Arial,sans-serif;color:var(--ink);background:#f5f5f5}
header{background:linear-gradient(120deg,#0f6cbd,#0078d4 55%,#8661c5);color:#fff;padding:22px 20px 26px}
header .brand{display:flex;align-items:center;gap:10px;font-weight:600;letter-spacing:.2px}
.logo{display:grid;grid-template-columns:9px 9px;gap:2px}.logo i{width:9px;height:9px;display:block}
header h1{margin:14px 0 4px;font-size:26px;font-weight:600}header p{margin:0;opacity:.92}
main{max-width:860px;margin:-14px auto 30px;padding:0 14px}
.card{background:#fff;border-radius:10px;box-shadow:0 1.6px 3.6px rgba(0,0,0,.13),0 .3px .9px rgba(0,0,0,.11);padding:18px 18px;margin-top:14px}
.badge{display:inline-flex;align-items:center;gap:8px;padding:6px 12px;border-radius:999px;font-weight:600;font-size:14px}
.ok{background:#dff6dd;color:var(--ok)}.warn{background:#fff4ce;color:var(--warn)}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:12px;margin-top:6px}
.tile{border:1px solid var(--line);border-radius:8px;padding:12px;background:#fafafa}
.tile b{display:block;font-size:12px;color:var(--sub);font-weight:600;text-transform:uppercase;letter-spacing:.4px}
.tile span{font-size:16px;word-break:break-all}
.apps{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px}
.app{border-radius:8px;padding:14px;color:#fff;font-weight:600;min-height:74px}
table{width:100%;border-collapse:collapse;font-size:13px}td{border-top:1px solid var(--line);padding:6px 4px;vertical-align:top;word-break:break-all}
td:first-child{color:var(--sub);width:38%}h2{font-size:17px;margin:0 0 10px}
.path{display:flex;flex-wrap:wrap;gap:6px;align-items:center;font-size:13px}
.path span{background:#eff6fc;border:1px solid #c7e0f4;color:#0f548c;border-radius:6px;padding:4px 8px}
footer{color:var(--sub);font-size:12px;text-align:center;margin:18px 0 30px}
</style></head><body>
<header><div class="brand"><span class="logo"><i style="background:#f25022"></i><i style="background:#7fba00"></i><i style="background:#00a4ef"></i><i style="background:#ffb900"></i></span>Contoso</div>
<h1>Company Portal</h1><p>Private application on Azure Container Apps, reachable only through Azure Private Link.</p></header>
<main>
<div class="card">__BADGE__
<div class="path" style="margin-top:12px"><span>iPhone</span>&rarr;<span>IKEv2/IPsec + Cloud PKI certificate</span>&rarr;<span>Azure VPN Gateway</span>&rarr;<span>Private Endpoint</span>&rarr;<span>Container Apps</span></div></div>
<div class="card"><h2>Your connection</h2><div class="grid">
<div class="tile"><b>Client IP seen by the app</b><span>__IP__</span></div>
<div class="tile"><b>Host</b><span>__HOST__</span></div>
<div class="tile"><b>Protocol</b><span>__SCHEME__</span></div>
<div class="tile"><b>Region</b><span>__REGION__</span></div>
<div class="tile"><b>Replica</b><span>__REPLICA__</span></div>
<div class="tile"><b>Server time</b><span>__TIME__</span></div></div></div>
<div class="card"><h2>Employee apps</h2><div class="apps">
<div class="app" style="background:#0f6cbd">People &amp; HR</div><div class="app" style="background:#107c10">Payroll</div>
<div class="app" style="background:#8661c5">IT Help desk</div><div class="app" style="background:#c75000">Travel</div></div>
<p style="color:#616161;font-size:13px;margin:12px 0 0">Demo content only. No real data.</p></div>
<div class="card"><h2>Forwarded headers</h2><table>__ROWS__</table></div>
<footer>Revision __REV__ &middot; VPN client pool __POOL__ &middot; <a href="/api/whoami">/api/whoami</a></footer>
</main></body></html>"""

class Handler(BaseHTTPRequestHandler):
    server_version = "ContosoPortal/1.0"

    def _send(self, code, body, ctype):
        data = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path.startswith("/healthz"):
            return self._send(200, "ok", "text/plain")
        view = client_view(self.headers, self.client_address[0])
        if self.path.startswith("/api/whoami"):
            return self._send(200, json.dumps(view, indent=2), "application/json")
        if view["inVpnPool"]:
            badge = '<span class="badge ok">&#10003; Connected through the Contoso VPN (client IP from the P2S pool)</span>'
        elif view["privateLinkNat"]:
            badge = ('<span class="badge ok">&#10003; Reached through the private endpoint (Azure Private Link)</span>'
                     '<p style="color:#616161;font-size:13px;margin:10px 0 0">Private Link translates the source address, so the app sees '
                     'a 100.64.0.0/10 address instead of your VPN IP. The environment has public network access disabled: '
                     'this page only loads through the tunnel.</p>')
        elif view["privateSource"]:
            badge = '<span class="badge ok">&#10003; Reached over a private network path</span>'
        else:
            badge = '<span class="badge warn">Source address is not private</span>'
        rows = "".join("<tr><td>%s</td><td>%s</td></tr>" % (html.escape(k), html.escape(v)) for k, v in sorted(view["xHeaders"].items()))
        out = (PAGE.replace("__BADGE__", badge)
               .replace("__IP__", html.escape(view["clientIp"]))
               .replace("__HOST__", html.escape(view["host"]))
               .replace("__SCHEME__", html.escape(view["scheme"]))
               .replace("__REGION__", html.escape(view["region"]))
               .replace("__REPLICA__", html.escape(view["replica"]))
               .replace("__TIME__", html.escape(view["serverTimeUtc"]))
               .replace("__ROWS__", rows or "<tr><td colspan=2>none</td></tr>")
               .replace("__REV__", html.escape(view["revision"]))
               .replace("__POOL__", html.escape(view["vpnPool"])))
        return self._send(200, out, "text/html; charset=utf-8")

    def log_message(self, fmt, *args):
        print("%s %s" % (self.headers.get("X-Forwarded-For", self.client_address[0]), fmt % args), flush=True)

ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
