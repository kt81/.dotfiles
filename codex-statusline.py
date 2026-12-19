"""Render the Codex CLI footer over the local stdio MCP transport."""

import asyncio
import json
import os
import subprocess
import sys
import time
from datetime import datetime
from functools import lru_cache
from pathlib import Path


RESOURCE_URI = "ui://dotfiles-statusline/footer"
STATE_KEY = "com.openai/codex-statusline-state"
SERVER_NAME = "dotfiles-statusline"
TOOL_NAME = "statusline"
RESOURCE = {"uri": RESOURCE_URI, "name": "footer", "mimeType": "application/json"}


def text(value, color, *, bold=False):
    # Keep paths, thread names, and branch names on a single line.
    value = "".join(character if character.isprintable() else " " for character in value)
    return {
        "type": "text",
        "props": {"color": color, "weight": "bold" if bold else "normal"},
        "children": [value],
    }


@lru_cache(maxsize=16)
def git_branch(cwd, _refresh_slot):
    try:
        result = subprocess.run(
            ["git", "--no-optional-locks", "-C", cwd, "symbolic-ref", "--quiet", "--short", "HEAD"],
            capture_output=True,
            encoding="utf-8",
            errors="replace",
            timeout=0.5,
            creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0,
        )
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return result.stdout.strip() if result.returncode == 0 else ""


def meter(percent):
    filled = min(6, max(0, round(percent * 6 / 100)))
    return "█" * filled + "░" * (6 - filled)


def usage_color(used, default):
    if used >= 90:
        return "red"
    if used >= 75:
        return "yellow"
    return default


def format_tokens(tokens):
    if tokens >= 1_000_000:
        return f"{tokens / 1_000_000:.3g}M"
    if tokens >= 1_000:
        return f"{tokens / 1_000:.3g}k"
    return str(tokens)


def status_row(items):
    return {
        "type": "text",
        "props": {"maxLines": 1},
        "children": items,
    }


def context_item(context):
    used = context.get("used_percentage")
    segment = (
        text("CTX —", "status-metadata")
        if used is None
        else text(f"{meter(used)} {used:.0f}%", usage_color(used, "status-usage"))
    )
    used_tokens = context.get("used_tokens")
    if used_tokens is None:
        return segment
    return {
        "type": "text",
        "children": [segment, text(f" ({format_tokens(used_tokens)})", "status-metadata")],
    }


def quota_item(label, window):
    used = window["used_percent"]
    remaining = min(100, max(0, 100 - used))
    items = [text(f"{label} {remaining:.0f}%", usage_color(used, "green"), bold=label == "7d")]
    reset = window.get("resets_at")
    if reset is not None:
        reset_format = "%H:%M" if label == "5h" else "%m/%d %H:%M"
        items.append(text(f"↻{datetime.fromtimestamp(reset):{reset_format}}", "status-metadata"))
    return {"type": "text", "children": items}


def render(state):
    thread = state.get("thread", {})
    title = thread.get("name")
    location = [text(f"📛 {title or '(untitled)'}", "status-thread", bold=bool(title))]
    if cwd := thread.get("workspace", {}).get("cwd"):
        location.extend((" · ", text(f"📁 {Path(cwd).name or cwd}", "status-path")))
        if branch := git_branch(cwd, int(time.monotonic() // 3)):
            location.extend((" · ", text(f"⎇ {branch}", "status-branch")))

    model = thread.get("model", {})
    model_name = model.get("display_name") or "Codex"
    if reasoning := model.get("reasoning_level"):
        model_name += f" ({reasoning})"
    context = thread.get("usage", {}).get("context", {})
    usage = [text(model_name, "status-model", bold=True), " · ", context_item(context)]

    windows = {}
    for snapshot in state.get("account", {}).get("rate_limits", []):
        if snapshot.get("limit_id") == "codex":
            for window in (snapshot.get("primary_limit"), snapshot.get("secondary_limit")):
                if window and window.get("used_percent") is not None:
                    windows[window.get("window_minutes")] = window
            break

    quotas = []
    if 300 in windows:
        quotas.append(quota_item("5h", windows[300]))
    if 10080 in windows:
        if quotas:
            quotas.append(" / ")
        quotas.append(quota_item("7d", windows[10080]))
    if quotas:
        usage.extend((" · ", *quotas))
    return {
        "type": "col",
        "props": {"gap": 0},
        "children": [status_row(location), status_row(usage)],
    }


def respond(method, params):
    if method == "initialize":
        return {
            "protocolVersion": "2025-06-18",
            "capabilities": {"tools": {}, "resources": {}},
            "serverInfo": {"name": SERVER_NAME, "version": "1.0.0"},
        }
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [{
            "name": TOOL_NAME,
            "title": "Dotfiles statusline",
            "description": "Display the model, Git branch, context, and quota in the Codex footer.",
            "inputSchema": {"type": "object", "properties": {}},
            "_meta": {"openai/ui": {"entrypoints": [{"type": "statusline", "resourceUri": RESOURCE_URI}]}},
        }]}
    if method == "tools/call" and params.get("name") == TOOL_NAME:
        return {"content": [{"type": "text", "text": RESOURCE_URI}]}
    if method == "resources/list":
        return {"resources": [RESOURCE]}
    if method == "resources/templates/list":
        return {"resourceTemplates": []}
    if method == "resources/read" and params.get("uri") == RESOURCE_URI:
        state = params.get("_meta", {}).get(STATE_KEY, {})
        return {"contents": [{
            "uri": RESOURCE_URI,
            "mimeType": "application/json",
            "text": json.dumps(render(state)),
        }]}
    raise KeyError(method)


def main():
    for line in sys.stdin.buffer:
        reply = {"jsonrpc": "2.0", "id": None}
        try:
            request = json.loads(line)
            if not isinstance(request, dict) or not isinstance(request.get("method"), str):
                reply["error"] = {"code": -32600, "message": "Invalid request"}
            elif "id" not in request:
                continue
            else:
                reply["id"] = request["id"]
                reply["result"] = respond(request["method"], request.get("params", {}))
        except json.JSONDecodeError:
            reply["error"] = {"code": -32700, "message": "Parse error"}
        except KeyError:
            reply["error"] = {"code": -32601, "message": "Method or resource not found"}
        except (TypeError, ValueError, AttributeError, OSError, OverflowError):
            reply["error"] = {"code": -32602, "message": "Invalid parameters"}
        print(json.dumps(reply), flush=True)


async def install(codex):
    """Register the renderer and select it in one Codex config edit."""
    settings = {
        f"mcp_servers.{SERVER_NAME}.command": sys.executable,
        f"mcp_servers.{SERVER_NAME}.args": ["-u", str(Path(__file__).resolve())],
        "tui.status_line_provider": {"server": SERVER_NAME, "tool": TOOL_NAME},
        "tui.status_line": ["model-with-reasoning", "context-remaining", "current-dir", "git-branch"],
        "tui.terminal_title": ["spinner", "project", "git-branch"],
    }
    params = {
        "edits": [
            {"keyPath": key, "value": value, "mergeStrategy": "replace"}
            for key, value in settings.items()
        ]
    }
    server = await asyncio.create_subprocess_exec(
        codex, "app-server", stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE
    )

    async def send(message):
        server.stdin.write((json.dumps(message) + "\n").encode("utf-8"))
        await server.stdin.drain()

    async def reply_to(identifier):
        while line := await server.stdout.readline():
            message = json.loads(line)
            if message.get("id") == identifier:
                if error := message.get("error"):
                    raise RuntimeError(error["message"])
                return message["result"]
        raise RuntimeError("Codex app-server closed before applying the configuration.")

    try:
        await send({"id": 1, "method": "initialize", "params": {
            "clientInfo": {"name": SERVER_NAME, "title": "Dotfiles statusline", "version": "1.0.0"}
        }})
        await asyncio.wait_for(reply_to(1), timeout=20)
        await send({"method": "initialized", "params": {}})
        await send({"id": 2, "method": "config/batchWrite", "params": params})
        return await asyncio.wait_for(reply_to(2), timeout=20)
    finally:
        server.stdin.close()
        try:
            await asyncio.wait_for(server.wait(), timeout=2)
        except asyncio.TimeoutError:
            server.kill()
            await server.wait()


if __name__ == "__main__":
    if len(sys.argv) == 1:
        main()
    else:
        import argparse

        parser = argparse.ArgumentParser(description="Register the dotfiles Codex statusline.")
        parser.add_argument("--install", metavar="CODEX", required=True)
        args = parser.parse_args()
        try:
            result = asyncio.run(install(args.install))
        except (OSError, RuntimeError, ValueError, asyncio.TimeoutError) as error:
            parser.exit(1, f"Codex statusline setup failed: {error or 'request timed out'}\n")
        if result["status"] == "okOverridden":
            parser.exit(1, f"Codex statusline setting was overridden: {result['filePath']}\n")
        print(f"Configured Codex statusline in {result['filePath']}")
