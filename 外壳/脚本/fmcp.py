"""Tiny client for Fusion's local MCP server (streamable HTTP, JSON-RPC).
usage: python fmcp.py list            -> tool names + descriptions + input schemas
       python fmcp.py call <tool> <json-args-file-or-inline>
       python fmcp.py script <file.py>   -> run a Fusion API script (must define run(_context))
       python fmcp.py shot <out.png> [direction] [w] [h] -> save a viewport screenshot
"""
import base64
import json
import sys
import urllib.request

URL = "http://127.0.0.1:27190/mcp"
HDR = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream"}


def rpc(method, params=None, sid=None, rid=1, timeout=600):
    body = {"jsonrpc": "2.0", "method": method}
    if rid is not None:
        body["id"] = rid
    if params is not None:
        body["params"] = params
    h = dict(HDR)
    if sid:
        h["Mcp-Session-Id"] = sid
    req = urllib.request.Request(URL, data=json.dumps(body).encode(), headers=h, method="POST")
    with urllib.request.urlopen(req, timeout=timeout) as r:
        sid = r.headers.get("Mcp-Session-Id", sid)
        raw = r.read().decode("utf-8", "replace")
    if raw.lstrip().startswith("event:") or raw.lstrip().startswith("data:"):
        datas = [ln[5:].strip() for ln in raw.splitlines() if ln.startswith("data:")]
        raw = datas[-1] if datas else "{}"
    return (json.loads(raw) if raw.strip() else {}), sid


def session():
    res, sid = rpc("initialize", {"protocolVersion": "2025-03-26", "capabilities": {},
                                  "clientInfo": {"name": "claude-code-fmcp", "version": "0.1"}})
    rpc("notifications/initialized", None, sid, rid=None)
    return sid


if __name__ == "__main__":
    sid = session()
    if sys.argv[1] == "list":
        res, _ = rpc("tools/list", {}, sid, rid=2)
        for t in res.get("result", {}).get("tools", []):
            print("==", t["name"])
            print("  ", (t.get("description") or "")[:1500].replace("\n", "\n   "))
            print("   schema:", json.dumps(t.get("inputSchema", {}))[:1500])
    elif sys.argv[1] in ("script", "shot"):
        if sys.argv[1] == "script":
            args = {"featureType": "script", "object": {"script": open(sys.argv[2], encoding="utf-8").read()}}
            res, _ = rpc("tools/call", {"name": "fusion_mcp_execute", "arguments": args}, sid, rid=3)
        else:
            q = {"queryType": "screenshot", "direction": sys.argv[3] if len(sys.argv) > 3 else "current"}
            if len(sys.argv) > 5:
                q.update(width=int(sys.argv[4]), height=int(sys.argv[5]))
            res, _ = rpc("tools/call", {"name": "fusion_mcp_read", "arguments": q}, sid, rid=3)
        out = res.get("result", res)
        for c in out.get("content", []):
            if c.get("type") == "text":
                print(c["text"][:20000])
            elif c.get("type") == "image":
                open(sys.argv[2], "wb").write(base64.b64decode(c["data"]))
                print("saved image", sys.argv[2])
        if out.get("isError"):
            print("isError: true")
            sys.exit(1)
    elif sys.argv[1] == "call":
        arg = sys.argv[3]
        args = json.load(open(arg, encoding="utf-8")) if arg.endswith(".json") else json.loads(arg)
        res, _ = rpc("tools/call", {"name": sys.argv[2], "arguments": args}, sid, rid=3)
        out = res.get("result", res)
        for c in out.get("content", []) if isinstance(out, dict) else []:
            if c.get("type") == "text":
                print(c["text"])
            else:
                print("[%s content, %d chars]" % (c.get("type"), len(json.dumps(c))))
        if isinstance(out, dict) and out.get("isError"):
            print("isError: true")
        if not (isinstance(out, dict) and out.get("content")):
            print(json.dumps(res)[:3000])
