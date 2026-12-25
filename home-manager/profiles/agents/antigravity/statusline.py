from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import time
from pathlib import Path
from typing import Any
from urllib.parse import quote, unquote, urlparse

RESET = "\033[0m"
BOLD = "\033[1m"
ANSI_RE = re.compile(r"\033\[[0-9;]*m")

# Fallback Catppuccin Mocha RGB values when AGY_STATUSLINE_PALETTE is not set.
DEFAULT_PALETTE: dict[str, dict[str, int]] = {
    "mauve": {"r": 203, "g": 166, "b": 247},
    "pink": {"r": 245, "g": 194, "b": 231},
    "blue": {"r": 137, "g": 180, "b": 250},
    "sapphire": {"r": 116, "g": 199, "b": 236},
    "sky": {"r": 137, "g": 220, "b": 235},
    "teal": {"r": 148, "g": 226, "b": 213},
    "lavender": {"r": 180, "g": 190, "b": 254},
    "green": {"r": 166, "g": 227, "b": 161},
    "yellow": {"r": 249, "g": 226, "b": 175},
    "peach": {"r": 250, "g": 179, "b": 135},
    "red": {"r": 243, "g": 139, "b": 168},
    "text": {"r": 205, "g": 214, "b": 244},
    "subtext0": {"r": 166, "g": 173, "b": 200},
    "overlay2": {"r": 147, "g": 153, "b": 178},
    "overlay1": {"r": 127, "g": 132, "b": 156},
}

GIT_TIMEOUT_S = 0.25
GH_TIMEOUT_S = 4.0
PR_CACHE_HIT_TTL_S = 120.0
PR_CACHE_MISS_TTL_S = 60.0
PR_REFRESH_COOLDOWN_S = 15.0


def load_palette() -> dict[str, dict[str, int]]:
    palette_path = os.environ.get("AGY_STATUSLINE_PALETTE")
    if not palette_path:
        return DEFAULT_PALETTE
    try:
        loaded = json.loads(Path(palette_path).read_text(encoding="utf-8"))
        if isinstance(loaded, dict):
            return {**DEFAULT_PALETTE, **loaded}
    except Exception:
        pass
    return DEFAULT_PALETTE


def fg(palette: dict[str, dict[str, int]], name: str, text: str, *, bold: bool = False) -> str:
    rgb = palette.get(name) or DEFAULT_PALETTE.get(name)
    if not rgb:
        return text
    prefix = f"{BOLD}" if bold else ""
    return f"{prefix}\033[38;2;{rgb['r']};{rgb['g']};{rgb['b']}m{text}{RESET}"


def visible_len(text: str) -> int:
    return len(ANSI_RE.sub("", text))


def run_cmd(
    args: list[str], *, cwd: str | None = None, timeout: float = GIT_TIMEOUT_S
) -> str | None:
    try:
        proc = subprocess.run(
            args,
            cwd=cwd,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except Exception:
        return None
    if proc.returncode != 0:
        return None
    return proc.stdout


def shorten_dir(path_str: str, *, compact: bool = False) -> str:
    if not path_str:
        return ""
    home = os.path.expanduser("~")
    if path_str == home:
        display = "~"
    elif path_str.startswith(home + os.sep):
        display = "~" + path_str[len(home) :]
    else:
        display = path_str

    if not compact:
        return display

    parts = display.split(os.sep)
    if len(parts) <= 3:
        return display
    prefix = parts[0] if parts[0] else os.sep
    if prefix == os.sep:
        return f"{os.sep}…{os.sep}{os.sep.join(parts[-2:])}"
    return f"{prefix}{os.sep}…{os.sep}{os.sep.join(parts[-2:])}"


def cache_dir() -> Path:
    xdg = os.environ.get("XDG_CACHE_HOME")
    base = Path(xdg) if xdg else Path.home() / ".cache"
    return base / "agy-statusline"


def pr_cache_file(repo_root: str, branch: str) -> Path:
    key = hashlib.sha256(f"{repo_root}\0{branch}".encode("utf-8")).hexdigest()[:16]
    return cache_dir() / f"pr-{key}.json"


def refresh_pr_cache(repo_root: str, branch: str, cache_path: Path) -> None:
    number: int | None = None
    out = run_cmd(
        ["gh", "pr", "view", "--json", "number", "-q", ".number"],
        cwd=repo_root,
        timeout=GH_TIMEOUT_S,
    )
    if out:
        raw = out.strip()
        if raw.isdigit():
            number = int(raw)

    cache_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = cache_path.with_suffix(f".tmp.{os.getpid()}")
    payload = {
        "repo": repo_root,
        "branch": branch,
        "number": number,
        "ts": time.time(),
    }
    tmp_path.write_text(json.dumps(payload), encoding="utf-8")
    os.replace(tmp_path, cache_path)


def spawn_pr_refresh(repo_root: str, branch: str, cache_path: Path) -> None:
    if not shutil.which("gh"):
        return
    remote = run_cmd(["git", "-C", repo_root, "config", "--get", "remote.origin.url"])
    if not remote or "github.com" not in remote.lower():
        return

    lock_path = cache_path.with_suffix(".lock")
    now = time.time()
    try:
        cache_path.parent.mkdir(parents=True, exist_ok=True)
        if lock_path.exists() and (now - lock_path.stat().st_mtime) < PR_REFRESH_COOLDOWN_S:
            return
        lock_path.touch()
    except Exception:
        return

    try:
        subprocess.Popen(
            [
                sys.executable,
                os.path.abspath(__file__),
                "--refresh-pr",
                repo_root,
                branch,
                str(cache_path),
            ],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except Exception:
        pass


def lookup_pr_number(repo_root: str, branch: str) -> int | None:
    if not repo_root or not branch:
        return None
    path = pr_cache_file(repo_root, branch)
    now = time.time()
    cached_num: int | None = None
    stale = True

    try:
        if path.exists():
            entry = json.loads(path.read_text(encoding="utf-8"))
            if entry.get("repo") == repo_root and entry.get("branch") == branch:
                num = entry.get("number")
                if isinstance(num, int):
                    cached_num = num
                ts = float(entry.get("ts", 0))
                ttl = PR_CACHE_HIT_TTL_S if cached_num is not None else PR_CACHE_MISS_TTL_S
                if (now - ts) < ttl:
                    stale = False
    except Exception:
        pass

    if stale:
        spawn_pr_refresh(repo_root, branch, path)

    return cached_num


def parse_numstat(output: str | None) -> tuple[int, int]:
    added = 0
    deleted = 0
    if not output:
        return added, deleted
    for line in output.splitlines():
        parts = line.split("\t", 2)
        if len(parts) < 2:
            continue
        if parts[0].isdigit():
            added += int(parts[0])
        if parts[1].isdigit():
            deleted += int(parts[1])
    return added, deleted


def get_git_info(cwd: str, vcs: dict[str, Any]) -> dict[str, Any]:
    info: dict[str, Any] = {
        "repo_root": "",
        "branch": (vcs.get("branch") or "").strip(),
        "detached": False,
        "pr_number": None,
        "added": 0,
        "deleted": 0,
        "untracked": 0,
        "dirty": bool(vcs.get("dirty")),
    }
    if not cwd or not os.path.isdir(cwd):
        return info

    root = run_cmd(["git", "-C", cwd, "rev-parse", "--show-toplevel"])
    if not root:
        return info
    repo_root = root.strip()
    info["repo_root"] = repo_root

    if not info["branch"]:
        sym = run_cmd(["git", "-C", cwd, "symbolic-ref", "--short", "HEAD"])
        if sym and sym.strip():
            info["branch"] = sym.strip()
        else:
            sha = run_cmd(["git", "-C", cwd, "rev-parse", "--short", "HEAD"])
            if sha and sha.strip():
                info["branch"] = f"@{sha.strip()}"
                info["detached"] = True

    if info["branch"] and not info["detached"]:
        info["pr_number"] = lookup_pr_number(repo_root, info["branch"])

    porcelain = run_cmd(["git", "-C", cwd, "status", "--porcelain=v1"])
    if porcelain is not None:
        lines = [line for line in porcelain.splitlines() if line]
        if lines:
            info["dirty"] = True
            info["untracked"] = sum(1 for line in lines if line.startswith("?? "))

    u_add, u_del = parse_numstat(run_cmd(["git", "-C", cwd, "diff", "--numstat"]))
    s_add, s_del = parse_numstat(run_cmd(["git", "-C", cwd, "diff", "--cached", "--numstat"]))
    info["added"] = u_add + s_add
    info["deleted"] = u_del + s_del

    return info


def format_duration(seconds: float | int | None) -> str:
    if not isinstance(seconds, (int, float)) or seconds <= 0:
        return ""
    total = int(seconds)
    if total < 60:
        return "<1m"
    days, rem = divmod(total, 86400)
    hours, rem = divmod(rem, 3600)
    mins = rem // 60
    if days > 0:
        return f"{days}d{hours}h" if (hours > 0 and days < 3) else f"{days}d"
    if hours > 0:
        return f"{hours}h{mins}m" if mins > 0 else f"{hours}h"
    return f"{mins}m"


def format_model(data: dict[str, Any], palette: dict[str, dict[str, int]]) -> str:
    model = data.get("model") or {}
    if not isinstance(model, dict):
        return ""
    name = (model.get("display_name") or model.get("id") or "").strip()
    if not name:
        return ""
    effort = (model.get("effort") or "").strip()
    if effort and effort.lower() not in name.lower():
        name = f"{name} ({effort})"
    return fg(palette, "mauve", name, bold=True)


def format_changes(git_info: dict[str, Any], palette: dict[str, dict[str, int]]) -> str:
    parts: list[str] = []
    added = git_info["added"]
    deleted = git_info["deleted"]
    untracked = git_info["untracked"]
    if added > 0:
        parts.append(fg(palette, "green", f"+{added}"))
    if deleted > 0:
        parts.append(fg(palette, "red", f"-{deleted}"))
    if untracked > 0:
        parts.append(fg(palette, "yellow", f"?{untracked}"))
    if not parts and git_info["dirty"]:
        parts.append(fg(palette, "yellow", "*"))
    return " ".join(parts)


def format_run_state(data: dict[str, Any], palette: dict[str, dict[str, int]]) -> str:
    if data.get("tool_confirmation_pending"):
        base = fg(palette, "yellow", "● needs input", bold=True)
    else:
        state = (data.get("agent_state") or "idle").strip().lower()
        mapping = {
            "idle": ("overlay2", "● idle", False),
            "working": ("sky", "⚙ working", False),
            "tool_use": ("pink", "⚙ tool", False),
            "reviewing": ("yellow", "● reviewing", False),
            "authenticating": ("yellow", "● auth", False),
            "initializing": ("overlay2", "● init", False),
            "error": ("red", "✖ error", True),
        }
        color, label, is_bold = mapping.get(state, ("subtext0", f"● {state}", False))
        base = fg(palette, color, label, bold=is_bold)

    extras: list[str] = []
    subagents = data.get("subagents")
    if isinstance(subagents, list):
        running = sum(
            1
            for item in subagents
            if isinstance(item, dict) and item.get("status") in {"running", "waiting"}
        )
        if running > 0:
            extras.append(fg(palette, "sapphire", f"sub:{running}"))

    task_count = data.get("task_count")
    if isinstance(task_count, int) and task_count > 0:
        extras.append(fg(palette, "sapphire", f"tasks:{task_count}"))

    pending = data.get("pending_input_count")
    if isinstance(pending, int) and pending > 0:
        extras.append(fg(palette, "yellow", f"q:{pending}"))

    if extras:
        return f"{base} {' '.join(extras)}"
    return base


def format_permissions(data: dict[str, Any], palette: dict[str, dict[str, int]]) -> str:
    mode = (data.get("cycle_mode") or "").strip().lower()
    mode_colors = {
        "accept-edits": "sapphire",
        "auto": "peach",
        "plan": "lavender",
    }
    label = mode or "default"
    color = mode_colors.get(mode, "subtext0")
    rendered = fg(palette, color, label)

    sandbox = data.get("sandbox")
    if isinstance(sandbox, dict) and sandbox.get("enabled") is True:
        rendered += fg(palette, "teal", "+sandbox")
    return rendered


def format_context(
    data: dict[str, Any], palette: dict[str, dict[str, int]], *, compact: bool = False
) -> str:
    ctx = data.get("context_window")
    if not isinstance(ctx, dict):
        return ""
    remaining = ctx.get("remaining_percentage")
    if not isinstance(remaining, (int, float)):
        used = ctx.get("used_percentage")
        if isinstance(used, (int, float)):
            remaining = max(0.0, 100.0 - float(used))
        else:
            return ""
    pct = max(0, min(100, round(float(remaining))))
    is_critical = pct < 20
    value_color = "lavender" if pct > 40 else ("yellow" if pct >= 20 else "red")
    value = f"{pct}%" if compact else f"{pct}% left"
    return f"{fg(palette, 'subtext0', 'ctx ')}{fg(palette, value_color, value, bold=is_critical)}"


def pick_weekly_bucket(
    quota: dict[str, Any], preferred_key: str, *, include_3p: bool
) -> dict[str, Any] | None:
    def valid(bucket: Any) -> bool:
        return (
            isinstance(bucket, dict)
            and not bucket.get("disabled")
            and isinstance(bucket.get("remaining_fraction"), (int, float))
        )

    preferred = quota.get(preferred_key)
    if valid(preferred):
        return preferred

    for key, bucket in quota.items():
        lower = key.lower()
        if not lower.endswith("weekly") or not valid(bucket):
            continue
        is_3p = any(tok in lower for tok in ("3p", "claude", "anthropic"))
        if is_3p == include_3p:
            return bucket
    return None


def format_quota(
    data: dict[str, Any],
    palette: dict[str, dict[str, int]],
    *,
    compact: bool = False,
) -> tuple[str, str]:
    quota = data.get("quota")
    if not isinstance(quota, dict) or not quota:
        return "", ""

    def render(label: str, bucket: dict[str, Any] | None, normal_color: str) -> str:
        if not bucket:
            return ""
        pct = max(0, min(100, round(float(bucket["remaining_fraction"]) * 100)))
        is_critical = pct < 15
        value_color = normal_color if pct >= 40 else ("yellow" if pct >= 15 else "red")
        head = f"{fg(palette, 'subtext0', f'{label} ')}{fg(palette, value_color, f'{pct}%', bold=is_critical)}"
        reset = "" if compact else format_duration(bucket.get("reset_in_seconds"))
        if reset:
            return f"{head} {fg(palette, 'overlay2', f'({reset})')}"
        return head

    gemini_weekly = pick_weekly_bucket(quota, "gemini-weekly", include_3p=False)
    claude_weekly = pick_weekly_bucket(quota, "3p-weekly", include_3p=True)
    gem_label = "gem" if compact else "gemini"
    cld_label = "cld" if compact else "claude"
    return render(gem_label, gemini_weekly, "peach"), render(cld_label, claude_weekly, "green")


def resolve_app_data_dir(data: dict[str, Any]) -> Path:
    transcript = data.get("transcript_path")
    if isinstance(transcript, str) and transcript:
        path = Path(transcript)
        for parent in path.parents:
            if parent.name == "brain":
                return parent.parent
    return Path.home() / ".gemini" / "antigravity-cli"


def lookup_conversation_cwd(data: dict[str, Any]) -> str:
    conv_id = data.get("conversation_id") or data.get("session_id")
    if not isinstance(conv_id, str) or not conv_id.strip():
        return ""

    db_path = resolve_app_data_dir(data) / "conversation_summaries.db"
    if not db_path.is_file():
        return ""

    uri = f"file:{quote(str(db_path))}?mode=ro"
    con: sqlite3.Connection | None = None
    try:
        con = sqlite3.connect(uri, uri=True, timeout=0.1)
        row = con.execute(
            "SELECT workspace_uris FROM conversation_summaries WHERE conversation_id = ?",
            (conv_id.strip(),),
        ).fetchone()
    except Exception:
        return ""
    finally:
        if con is not None:
            try:
                con.close()
            except Exception:
                pass

    if not row or not row[0]:
        return ""

    try:
        uris = json.loads(row[0])
    except Exception:
        return ""
    if not isinstance(uris, list):
        return ""

    candidates: list[str] = []
    for item in uris:
        if not isinstance(item, str) or not item:
            continue
        if item.startswith("file://"):
            parsed = urlparse(item)
            path_str = unquote(parsed.path)
            if path_str:
                candidates.append(path_str)
        elif os.path.isabs(item):
            candidates.append(item)

    for candidate in candidates:
        if os.path.isdir(candidate):
            return candidate
    return candidates[0] if candidates else ""


def resolve_effective_cwd(data: dict[str, Any]) -> tuple[str, bool]:
    workspace = data.get("workspace") or {}
    payload_cwd = str(
        (workspace.get("current_dir") if isinstance(workspace, dict) else None)
        or (workspace.get("project_dir") if isinstance(workspace, dict) else None)
        or data.get("cwd")
        or ""
    )
    conv_cwd = lookup_conversation_cwd(data)
    if conv_cwd:
        same = bool(payload_cwd and os.path.normpath(conv_cwd) == os.path.normpath(payload_cwd))
        return conv_cwd, not same
    return payload_cwd, False


def build_lines(
    data: dict[str, Any],
    cwd: str,
    git_info: dict[str, Any],
    palette: dict[str, dict[str, int]],
    *,
    compact: bool = False,
) -> tuple[list[str], list[str]]:
    group1: list[str] = []
    model_seg = format_model(data, palette)
    if model_seg:
        group1.append(model_seg)

    dir_text = shorten_dir(cwd, compact=compact)
    if dir_text:
        group1.append(fg(palette, "blue", dir_text))

    if git_info["branch"]:
        group1.append(fg(palette, "teal", git_info["branch"]))

    if git_info["pr_number"] is not None:
        group1.append(fg(palette, "peach", f"#{git_info['pr_number']}"))

    changes_seg = format_changes(git_info, palette)
    if changes_seg:
        group1.append(changes_seg)

    group2: list[str] = [
        format_run_state(data, palette),
        format_permissions(data, palette),
    ]
    ctx_seg = format_context(data, palette, compact=compact)
    if ctx_seg:
        group2.append(ctx_seg)

    five_h_seg, weekly_seg = format_quota(data, palette, compact=compact)
    if five_h_seg:
        group2.append(five_h_seg)
    if weekly_seg:
        group2.append(weekly_seg)

    return group1, group2


def render_statusline(data: dict[str, Any], palette: dict[str, dict[str, int]]) -> str:
    cwd, overridden = resolve_effective_cwd(data)
    vcs = {} if overridden else (data.get("vcs") if isinstance(data.get("vcs"), dict) else {})
    git_info = get_git_info(cwd, vcs)

    cols_raw = data.get("terminal_width")
    cols = int(cols_raw) if isinstance(cols_raw, (int, float)) and cols_raw > 0 else 120
    sep = fg(palette, "overlay1", " · ")

    group1, group2 = build_lines(data, cwd, git_info, palette, compact=False)
    all_parts = group1 + group2
    single_line = sep.join(all_parts)
    if visible_len(single_line) <= cols - 2:
        return single_line

    line1 = sep.join(group1)
    line2 = sep.join(group2)
    if visible_len(line1) <= cols - 2 and visible_len(line2) <= cols - 2:
        return "\n".join(line for line in (line1, line2) if line)

    group1, group2 = build_lines(data, cwd, git_info, palette, compact=True)
    return "\n".join(line for line in (sep.join(group1), sep.join(group2)) if line)


def main() -> int:
    if len(sys.argv) == 5 and sys.argv[1] == "--refresh-pr":
        try:
            refresh_pr_cache(sys.argv[2], sys.argv[3], Path(sys.argv[4]))
        except Exception:
            pass
        return 0

    try:
        raw = sys.stdin.read()
        data = json.loads(raw) if raw.strip() else {}
        if not isinstance(data, dict):
            data = {}
    except Exception:
        data = {}

    try:
        palette = load_palette()
        output = render_statusline(data, palette)
        if output:
            sys.stdout.write(output + "\n")
    except Exception:
        pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
