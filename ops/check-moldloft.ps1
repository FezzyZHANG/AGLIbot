# Read-only Moldloft governance gate for pre-push, code review, and weekly hygiene.
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File ops/check-moldloft.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File ops/check-moldloft.ps1 -Scope all
#   powershell -NoProfile -ExecutionPolicy Bypass -File ops/check-moldloft.ps1 -Target "#118" -Strict
[CmdletBinding()]
param(
    [ValidateSet('active', 'all')]
    [string]$Scope = 'active',
    [string]$Target = '',
    [switch]$SkipArchiveSync,
    [switch]$Strict
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$venv = Join-Path $root '.tools\moldloft'
$pythonExe = Join-Path $venv 'Scripts\python.exe'
$moldloftExe = Join-Path $venv 'Scripts\moldloft.exe'
$dbPath = Join-Path $root 'workspace\moldloft\data\moldloft.db'
$archiveDir = Join-Path $root 'workspace\moldloft\archive'

if (-not (Test-Path -LiteralPath $dbPath -PathType Leaf)) {
    Write-Host "[MOLDLOFT GATE] WARN: Live DB not found at $dbPath."
    Write-Host "  Initialize from tracked archive: ops/moldloft.ps1 import workspace/moldloft/archive"
    exit 0
}

if (-not (Test-Path -LiteralPath $moldloftExe -PathType Leaf) -or -not (Test-Path -LiteralPath $pythonExe -PathType Leaf)) {
    Write-Host "[MOLDLOFT GATE] ERROR: Moldloft CLI not installed at $venv."
    Write-Host "  Bootstrap once with: ops/moldloft.ps1 ready --json"
    exit 2
}

$pyCode = @'
import hashlib
import json
import os
import pathlib
import sqlite3
import subprocess
import sys
import urllib.parse
import yaml

root = pathlib.Path(os.environ["ML_CHECK_ROOT"])
moldloft_exe = os.environ["ML_CHECK_EXE"]
db_path = pathlib.Path(os.environ["ML_CHECK_DB"])
archive_dir = pathlib.Path(os.environ["ML_CHECK_ARCHIVE"])
scope = os.environ["ML_CHECK_SCOPE"]
target = os.environ.get("ML_CHECK_TARGET", "").strip()
skip_archive_sync = os.environ.get("ML_CHECK_SKIP_ARCHIVE", "false").lower() == "true"
strict = os.environ.get("ML_CHECK_STRICT", "false").lower() == "true"

ACTIVE_TICKET_STATES = {"open", "in_progress"}
ACTIVE_NOTE_KINDS = {"decision", "assumption", "question", "evidence"}
ACTIVE_NOTE_STATES = {"proposed", "accepted", "adopted", "open", "recorded"}

def git_ok(args):
    res = subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True)
    return res.returncode == 0, res.stdout.strip()

ok_head, head_sha = git_ok(["rev-parse", "HEAD"])

def is_historical_snapshot(pinned_sha, claim):
    if not pinned_sha or not claim:
        return False
    if ok_head and pinned_sha == head_sha:
        return False
    # Require explicit citation of the pinned commit's short SHA (>=7 hex chars) in claim
    # so live anchors cannot accidentally bypass drift checks.
    short7 = pinned_sha[:7].lower()
    if short7 not in claim.lower():
        return False
    is_anc, _ = git_ok(["merge-base", "--is-ancestor", pinned_sha, "HEAD"])
    return is_anc

# 1. Run read-only moldloft verify --json
verify_cmd = [moldloft_exe, "--db", str(db_path), "--repo", f"aglibot={root}", "verify", "--json"]
if target:
    verify_cmd.extend(["--target", target])
verify_proc = subprocess.run(verify_cmd, capture_output=True, text=True, encoding="utf-8")
if verify_proc.returncode not in (0, 2):
    print(f"[MOLDLOFT GATE] ERROR: moldloft verify failed (exit {verify_proc.returncode})")
    if verify_proc.stderr:
        print(verify_proc.stderr.strip())
    sys.exit(2)

verify_rows = json.loads(verify_proc.stdout or "[]")

# 2. Read-only SQLite metadata inspection
uri = "file:" + urllib.parse.quote(str(db_path).replace("\\", "/")) + "?mode=ro"
conn = sqlite3.connect(uri, uri=True)
conn.row_factory = sqlite3.Row

graphs = {r["id"]: dict(r) for r in conn.execute("SELECT id, name, revision FROM graphs")}
tickets = {r["id"]: dict(r) for r in conn.execute("SELECT id, graph_id, status, title FROM tickets")}
notes = {
    r["id"]: dict(r)
    for r in conn.execute(
        "SELECT id, graph_id, kind, state, title, body, in_graph, adopted_body_hash FROM notes"
    )
}
anchors_meta = {
    r["id"]: dict(r)
    for r in conn.execute(
        "SELECT id, target_type, target_id, kind, ref, pinned_sha, path, start_line, end_line, symbol, claim FROM anchors"
    )
}
pending_proposals = conn.execute(
    "SELECT COUNT(*) FROM proposals WHERE status = 'pending'"
).fetchone()[0]

# Check active assumptions (unadopted or modified) linked to active tickets
assumption_warnings = []
for row in conn.execute(
    """
    SELECT nl.source_note_id, nl.target_id, n.title, n.body, n.state, n.adopted_body_hash, t.status AS ticket_status
    FROM note_links nl
    JOIN notes n ON n.id = nl.source_note_id
    JOIN tickets t ON nl.target_type = 'ticket' AND CAST(nl.target_id AS INTEGER) = t.id
    WHERE nl.relation = 'assumes' AND n.kind = 'assumption' AND n.in_graph = 1
    """
):
    if row["ticket_status"] not in ACTIVE_TICKET_STATES:
        continue
    if target and target.lstrip("#").replace("ticket:", "") != str(row["target_id"]):
        continue
    digest = hashlib.sha256(
        json.dumps([row["title"], row["body"]], ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    ).hexdigest()
    if row["state"] != "adopted":
        assumption_warnings.append(
            f"ticket#{row['target_id']} assumes {row['source_note_id']} (state={row['state']}, not adopted)"
        )
    elif row["adopted_body_hash"] != digest:
        assumption_warnings.append(
            f"ticket#{row['target_id']} assumes {row['source_note_id']} (body changed since adoption; re-adopt required)"
        )

conn.close()

def in_scope(row):
    if target or scope == "all":
        return True
    tt = row["target_type"]
    tid = row["target_id"]
    if tt == "ticket":
        t = tickets.get(int(tid))
        return bool(t and t["status"] in ACTIVE_TICKET_STATES)
    n = notes.get(tid)
    return bool(n and n["kind"] in ACTIVE_NOTE_KINDS and n["state"] in ACTIVE_NOTE_STATES)

blockers = []
warnings = []
counts = {"fresh": 0, "moved": 0, "drifted": 0, "missing": 0, "dirty": 0, "historical": 0, "out_of_scope": 0}

for row in verify_rows:
    if not in_scope(row):
        counts["out_of_scope"] += 1
        continue
    aid = row["anchor_id"]
    st = row["status"]
    meta = anchors_meta.get(aid, {})
    tt = row["target_type"]
    tid = row["target_id"]
    label = f"ticket#{tid}" if tt == "ticket" else f"note:{tid}"
    path_span = f"{meta.get('path') or ''}:{meta.get('start_line')}-{meta.get('end_line')}" if meta.get("path") else (meta.get("ref") or "")

    if st in ("drifted", "missing", "moved") and is_historical_snapshot(meta.get("pinned_sha"), meta.get("claim")):
        counts["historical"] += 1
        continue

    counts[st] = counts.get(st, 0) + 1
    if st in ("drifted", "missing"):
        blockers.append(
            f"  - Anchor #{aid} [{st.upper()}] on {label} ({path_span}) | claim: {(meta.get('claim') or '')[:80]}"
        )
    elif st == "moved":
        sug = row.get("suggested_pin") or {}
        sug_lines = f"{sug.get('start_line')}-{sug.get('end_line')}" if sug.get("start_line") else "START-END"
        msg = (
            f"  - Anchor #{aid} [MOVED] on {label} ({path_span} -> {sug_lines}) | "
            f"fix: ops/moldloft.ps1 anchor reanchor {aid} --ref HEAD --lines {sug_lines}"
        )
        if strict:
            blockers.append(msg)
        else:
            warnings.append(msg)
    elif st == "dirty":
        msg = f"  - Anchor #{aid} [DIRTY] on {label} ({path_span}) | commit or stash edits before final verify"
        if strict:
            blockers.append(msg)
        else:
            warnings.append(msg)

# 3. Live DB <-> Archive export revision sync check
archive_issues = []
if not skip_archive_sync:
    manifest_path = archive_dir / "manifest.yaml"
    if not manifest_path.is_file():
        archive_issues.append("  - Archive manifest missing: workspace/moldloft/archive/manifest.yaml")
    else:
        manifest = yaml.safe_load(manifest_path.read_text(encoding="utf-8")) or {}
        manifest_graphs = {g["id"]: g.get("revision") for g in manifest.get("graphs", [])}
        for gid, g in graphs.items():
            m_rev = manifest_graphs.get(gid)
            if m_rev != g["revision"]:
                archive_issues.append(
                    f"  - Graph '{gid}' out of sync: live DB revision={g['revision']}, archive manifest revision={m_rev}. "
                    "Fix: ops/moldloft.ps1 export workspace/moldloft/archive"
                )
if archive_issues:
    blockers.extend(archive_issues)

for aw in assumption_warnings:
    msg = f"  - Assumption review needed: {aw}"
    if strict:
        blockers.append(msg)
    else:
        warnings.append(msg)

# Print concise, agent-readable summary
scope_desc = f"target={target}" if target else f"scope={scope}"
mode_desc = "strict" if strict else "standard"
print(
    f"[MOLDLOFT GATE] ({scope_desc}, {mode_desc}) "
    f"fresh={counts['fresh']} moved={counts['moved']} drifted={counts['drifted']} "
    f"missing={counts['missing']} dirty={counts['dirty']} historical={counts['historical']} "
    f"skipped_inactive={counts['out_of_scope']} pending_proposals={pending_proposals}"
)

if warnings:
    print("Warnings:")
    for w in warnings:
        print(w)

if blockers:
    print("BLOCKED -- resolve the following before pushing or merging (see docs/MOLDLOFT_WORKFLOW.md):")
    for b in blockers:
        print(b)
    sys.exit(2)

print("[MOLDLOFT GATE] PASS")
sys.exit(0)
'@

$env:ML_CHECK_ROOT = $root
$env:ML_CHECK_EXE = $moldloftExe
$env:ML_CHECK_DB = $dbPath
$env:ML_CHECK_ARCHIVE = $archiveDir
$env:ML_CHECK_SCOPE = $Scope
$env:ML_CHECK_TARGET = $Target
$env:ML_CHECK_SKIP_ARCHIVE = $SkipArchiveSync.IsPresent.ToString()
$env:ML_CHECK_STRICT = $Strict.IsPresent.ToString()
# Piped Python stdout otherwise uses the GBK locale code page; verify JSON can hold characters GBK cannot
# encode, which crashed the moldloft subprocess and blocked every push (#124). Inherited by that subprocess.
$env:PYTHONIOENCODING = 'utf-8'

$pyCode | & $pythonExe -
exit $LASTEXITCODE
