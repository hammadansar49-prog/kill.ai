"""Build a fine-tuning dataset (JSONL, chat format) from your own git repos.

Usage:
    python collect_dataset.py C:/code/repo1 C:/code/repo2 --out dataset.jsonl

Makes three kinds of examples:
  1. commit  -> "Make this change: <commit message>" + file before  => file after
  2. file    -> "Write <path> for this project"                    => file content
  3. readme  -> "Describe this project"                            => README
Skips secrets, .env, node_modules, build output, lockfiles, binaries and big files.
"""
from __future__ import annotations

import argparse
import json
import random
import re
import subprocess
from pathlib import Path

CODE_EXT = {".ts", ".tsx", ".js", ".jsx", ".mjs", ".py", ".php", ".sql", ".css", ".scss",
            ".html", ".prisma", ".md", ".json", ".yml", ".yaml"}
SKIP_DIRS = {"node_modules", ".git", ".next", "dist", "build", "out", "coverage", ".venv",
             "venv", "__pycache__", ".turbo", ".vercel", "vendor", ".cache"}
SKIP_FILES = re.compile(r"(^\.env|\.pem$|\.key$|id_rsa|lock\.json$|\.lock$|-lock\.yaml$|\.min\.(js|css)$)", re.I)
SECRET = re.compile(
    r"(sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,}|xox[bap]-[A-Za-z0-9-]{10,}|"
    r"-----BEGIN [A-Z ]*PRIVATE KEY-----|(password|secret|api[_-]?key|token)\s*[:=]\s*['\"][^'\"]{8,})",
    re.I,
)
MAX_CHARS = 12_000
SYSTEM = "You are my senior full-stack engineer. Follow the project's existing style."


def git(repo: Path, *args: str) -> str:
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True,
                          encoding="utf-8", errors="replace").stdout


def is_ok_path(rel: str) -> bool:
    parts = Path(rel).parts
    return (not any(p in SKIP_DIRS for p in parts)
            and not SKIP_FILES.search(Path(rel).name)
            and Path(rel).suffix.lower() in CODE_EXT)


def is_clean(text: str) -> bool:
    return 0 < len(text) <= MAX_CHARS and not SECRET.search(text) and "\x00" not in text


def example(user: str, assistant: str) -> dict:
    return {"messages": [{"role": "system", "content": SYSTEM},
                         {"role": "user", "content": user},
                         {"role": "assistant", "content": assistant}]}


def from_commits(repo: Path, limit: int) -> list[dict]:
    out = []
    log = git(repo, "log", "--no-merges", f"-n{limit}", "--pretty=format:%H%x09%s")
    for line in log.splitlines():
        sha, _, msg = line.partition("\t")
        files = [f for f in git(repo, "diff-tree", "--no-commit-id", "--name-only", "-r", sha).splitlines() if is_ok_path(f)]
        if not files or len(files) > 3:
            continue  # small focused commits teach best
        for f in files:
            before = git(repo, "show", f"{sha}~1:{f}")
            after = git(repo, "show", f"{sha}:{f}")
            if before and after and before != after and is_clean(before) and is_clean(after):
                out.append(example(f"Make this change in `{f}`: {msg}\n\nCurrent file:\n```\n{before}\n```",
                                   f"```\n{after}\n```"))
    return out


def from_files(repo: Path) -> list[dict]:
    out = []
    for rel in git(repo, "ls-files").splitlines():
        if not is_ok_path(rel) or rel.lower().endswith(("readme.md", ".json")):
            continue
        p = repo / rel
        try:
            text = p.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        if is_clean(text) and len(text) > 200:
            out.append(example(f"In the `{repo.name}` project, write the file `{rel}`.", f"```\n{text}\n```"))
    return out


def from_readme(repo: Path) -> list[dict]:
    for name in ("README.md", "readme.md"):
        p = repo / name
        if p.exists():
            text = p.read_text(encoding="utf-8", errors="replace")
            if is_clean(text):
                return [example(f"Write a README for the `{repo.name}` project.", text)]
    return []


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("repos", nargs="+", type=Path)
    ap.add_argument("--out", type=Path, default=Path("dataset.jsonl"))
    ap.add_argument("--commits", type=int, default=500)
    ap.add_argument("--max-files", type=int, default=400, help="per repo, to keep commits the main signal")
    args = ap.parse_args()

    data: list[dict] = []
    for repo in args.repos:
        if not (repo / ".git").exists():
            print(f"skip {repo}: not a git repo")
            continue
        c, f, r = from_commits(repo, args.commits), from_files(repo), from_readme(repo)
        random.shuffle(f)
        data += c + f[: args.max_files] + r
        print(f"{repo.name}: {len(c)} commit, {min(len(f), args.max_files)} file, {len(r)} readme examples")

    random.shuffle(data)
    with args.out.open("w", encoding="utf-8") as fh:
        for d in data:
            fh.write(json.dumps(d, ensure_ascii=False) + "\n")
    print(f"Wrote {len(data)} examples to {args.out}. Open it and spot-check for anything private before uploading.")


if __name__ == "__main__":
    main()
