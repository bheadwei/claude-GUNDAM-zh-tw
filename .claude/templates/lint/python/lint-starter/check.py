# ruff: noqa -- 檢查包提供的程式，不受專案的 lint 管
"""擋不必要的註解。用法：python lint-starter/check.py [--register | --prune]

結束碼：0 通過，1 有違規或登記問題，2 檢查本身跑不起來。
"""

import argparse
import ast
import io
import json
import os
import re
import subprocess
import sys
import tokenize
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REGISTRY = "lint-starter/comments.json"
COMMAND = "uv run python lint-starter/check.py"
SKIP_DIRS = {
    ".claude",
    ".git",
    ".venv",
    "__pycache__",
    "lint-starter",
    "node_modules",
    "site-packages",
    "venv",
}
MESSAGE = (
    "不准新增註解。先刪掉；想說明程式在做什麼就改名或抽函式；"
    "真的有程式表達不了的原因，才寫「why: 原因」（最多 2 行）。"
)

CODES = r"[A-Z]+[0-9]+(?:[ \t,]+[A-Z]+[0-9]+)*"
REASON = r"[ \t]+--[ \t]*\S"
DIRECTIVES = [
    re.compile(pattern)
    for pattern in (
        rf"#\s*(?i:noqa)\s*:\s*{CODES}{REASON}",
        rf"#\s*ruff\s*:\s*(?i:noqa)\s*:\s*{CODES}{REASON}",
        rf"#\s*ruff\s*:\s*(?:ignore|file-ignore|disable)\[[\w\-, ]+\]{REASON}",
        rf"#\s*ruff\s*:\s*enable\[[\w\-, ]+\](?:\s*$|{REASON})",
        # why: mypy 只接受在 ignore[...] 後面用第二個 # 接文字，否則判為無效
        rf"#\s*type\s*:\s*ignore\[[\w\-, ]+\](?:[ \t]+#)?{REASON}",
    )
]
# why: ruff 與 mypy 會讀註解中段的指令，每一段都要單獨查
HIDDEN = re.compile(r"#\s*(?:noqa|ruff\s*:|flake8\s*:|type\s*:\s*ignore)", re.I)
WHY = re.compile(r"#\s*why:\s*\S")
CODING = re.compile(r"#\s*(?:-\*-\s*)?coding[:=]\s*[-A-Za-z0-9_.]+(?:\s*-\*-)?\s*$")
LICENSE = re.compile(r"SPDX-License-Identifier|Copyright")


class CannotRun(Exception):
    pass


def git(*args):
    return subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True)


def git_line(*args):
    result = git(*args)
    return os.fsdecode(result.stdout).strip() if result.returncode == 0 else None


def in_repo():
    try:
        result = git("rev-parse", "--is-inside-work-tree")
        error = result.stderr.decode(errors="replace").strip()
    except FileNotFoundError:
        result, error = None, "找不到 git"
    if result is not None and result.stdout.strip() == b"true":
        return True
    if any((folder / ".git").exists() for folder in (ROOT, *ROOT.parents)):
        raise CannotRun(f"這裡是 git repo，但 git 跑不起來：{error}")
    return False


def walk_files():
    for folder, dirs, names in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in names:
            if name.endswith((".py", ".pyi")):
                yield (Path(folder) / name).relative_to(ROOT).as_posix()


def source_files(repo):
    if repo:
        result = git("ls-files", "-z", "-co", "--exclude-standard", "--", "*.py", "*.pyi")
        if result.returncode != 0:
            raise CannotRun(result.stderr.decode(errors="replace").strip())
        names = [os.fsdecode(n) for n in result.stdout.split(b"\0") if n]
    else:
        names = walk_files()
    return sorted(
        name
        for name in set(names)
        if not SKIP_DIRS.intersection(name.split("/")[:-1]) and (ROOT / name).is_file()
    )


def header_license_lines(tokens):
    blocks = []
    for token in tokens:
        if token.type == tokenize.COMMENT:
            line = token.start[0]
            if blocks and blocks[-1][-1].start[0] == line - 1:
                blocks[-1].append(token)
            else:
                blocks.append([token])
        elif token.type != tokenize.NL:
            break
    return {
        token.start[0]
        for block in blocks
        if any(LICENSE.search(token.string) for token in block)
        for token in block
    }


def is_directive(text):
    starts = [match.start() for match in HIDDEN.finditer(text)]
    if not starts or starts[0] != 0:
        return False
    segments = [text[a:b].rstrip() for a, b in zip(starts, [*starts[1:], len(text)], strict=True)]
    return all(any(p.match(segment) for p in DIRECTIVES) for segment in segments)


def comment_violations(tokens):
    licensed = header_license_lines(tokens)
    last_why, run = 0, 0
    for token in tokens:
        if token.type != tokenize.COMMENT:
            continue
        line, column = token.start
        text = token.string
        whole_line = not token.line[:column].strip()
        if is_directive(text):
            continue
        allowed = False
        if whole_line and WHY.match(text):
            run = run + 1 if line == last_why + 1 else 1
            last_why = line
            allowed = run <= 2 and len(text) <= 120
        elif line in licensed:
            allowed = True
        elif line == 1 and column == 0 and text.startswith("#!"):
            allowed = True
        elif line <= 2 and whole_line and CODING.match(text):
            allowed = True
        if not allowed or HIDDEN.search(text, 1):
            yield line, text


def is_string(node):
    if not isinstance(node, ast.Expr):
        return False
    value = node.value
    if isinstance(value, ast.JoinedStr):
        return True
    return isinstance(value, ast.Constant) and isinstance(value.value, (str, bytes))


def string_violations(tree):
    stack = [(tree, False, False)]
    while stack:
        node, inside_function, in_body = stack.pop()
        for child in ast.iter_child_nodes(node):
            if isinstance(child, (ast.FunctionDef, ast.AsyncFunctionDef)):
                if ast.get_docstring(child, clean=False) is not None:
                    dunder = child.name.startswith("__") and child.name.endswith("__")
                    if inside_function or (child.name.startswith("_") and not dunder):
                        yield child.body[0].lineno, f"{child.name}() 的 docstring"
                stack.append((child, True, True))
            elif isinstance(child, ast.ClassDef):
                stack.append((child, inside_function, False))
            else:
                docstring = (
                    isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef))
                    and child is node.body[0]
                    and ast.get_docstring(node, clean=False) is not None
                )
                if in_body and is_string(child) and not docstring:
                    yield child.lineno, "單獨一行的字串"
                stack.append((child, inside_function, in_body))


def violations(name):
    try:
        with tokenize.open(ROOT / name) as file:
            source = file.read()
        tree = ast.parse(source)
        tokens = list(tokenize.generate_tokens(io.StringIO(source).readline))
    except (OSError, SyntaxError, ValueError, tokenize.TokenError) as error:
        raise CannotRun(f"{name} 讀不了或解析不了：{error}") from error
    return sorted([*comment_violations(tokens), *string_violations(tree)])


def parse_registry(text, where):
    try:
        data = json.loads(text)
        if not all(type(count) is int and count >= 0 for count in data.values()):
            raise ValueError("數量要是 0 以上的整數")
    except (ValueError, AttributeError) as error:
        raise CannotRun(f"{where} 的 {REGISTRY} 格式不對：{error}") from error
    return data


def read_registry():
    path = ROOT / REGISTRY
    if not path.exists():
        return None
    return parse_registry(path.read_text(encoding="utf-8"), "目前")


def write_registry(counts):
    text = json.dumps(counts, ensure_ascii=False, indent=2, sort_keys=True)
    (ROOT / REGISTRY).write_text(text + "\n", encoding="utf-8", newline="\n")


def resolve(ref):
    return git_line("rev-parse", "--verify", "--quiet", "--end-of-options", f"{ref}^{{commit}}")


def default_branch():
    candidates = []
    remotes = (git_line("remote") or "").split()
    if remotes:
        remote = "origin" if "origin" in remotes else remotes[0]
        prefix = f"refs/remotes/{remote}"
        head = git_line("symbolic-ref", "--quiet", f"{prefix}/HEAD")
        candidates += [head, f"{prefix}/main", f"{prefix}/master"]
    configured = git_line("config", "init.defaultBranch")
    candidates += [f"refs/heads/{n}" for n in (configured, "main", "master") if n]
    return next((ref for ref in candidates if ref and resolve(ref)), None)


def base_commit(repo):
    value = os.environ.get("LINT_BASE", "").strip()
    if value and set(value) == {"0"}:
        print("LINT_BASE 全是 0，略過偷登記比對")
        return None
    if value:
        commit = resolve(value) if repo else None
        if not commit:
            raise CannotRun(
                f"LINT_BASE={value} 取不到這個 commit，無法比對登記檔。"
                "CI 要抓完整歷史與目標分支。"
            )
        fork = git_line("merge-base", commit, "HEAD")
        if not fork:
            raise CannotRun(
                f"找不到 LINT_BASE={value} 與 HEAD 的分岔點，無法比對登記檔。"
                "CI 要抓完整歷史。"
            )
        return fork
    if not repo or not resolve("HEAD"):
        print("不是 git repo 或還沒有任何 commit，略過偷登記比對")
        return None
    branch = default_branch()
    commit = git_line("merge-base", "HEAD", branch) if branch else None
    if not commit:
        raise CannotRun("找不到跟預設分支的分岔點，請用 LINT_BASE 指定基底")
    return commit


def registry_at(commit):
    listing = git("ls-tree", commit, "--", REGISTRY)
    if listing.returncode != 0:
        raise CannotRun(listing.stderr.decode(errors="replace").strip())
    if not listing.stdout:
        return None
    content = git("show", f"{commit}:./{REGISTRY}")
    if content.returncode != 0:
        raise CannotRun(content.stderr.decode(errors="replace").strip())
    return parse_registry(content.stdout.decode("utf-8", errors="replace"), "基底")


def check_counts(found, registry):
    over = False
    stale = False
    for name in sorted(found.keys() | registry.keys()):
        lines = found.get(name, [])
        allowed = registry.get(name, 0)
        if len(lines) > allowed:
            over = True
            print(f"{name}：{len(lines)} 個違規註解，登記 {allowed} 個")
            for line, text in lines:
                print(f"  {name}:{line}: {text}")
        elif len(lines) < allowed:
            stale = True
            print(f"{name}：登記 {allowed} 個，實際 {len(lines)} 個")
    if over:
        print(MESSAGE)
    if stale:
        print(f"收回多出的名額：{COMMAND} --prune")
    return not (over or stale)


def check_base(repo, registry):
    commit = base_commit(repo)
    if not commit:
        return True
    base = registry_at(commit)
    if base is None:
        if registry is not None:
            total = sum(registry.values())
            print(f"基底沒有登記檔，視為第一次安裝：登記了 {total} 個")
        return True
    if registry is None:
        print(f"基底有 {REGISTRY}，現在不見了。請還原，不能刪。")
        return False
    before, after = sum(base.values()), sum(registry.values())
    if after > before:
        print(f"登記總數從 {before} 增加到 {after}，只能減少不能增加")
        return False
    return True


def run(args):
    repo = in_repo()
    found = {name: lines for name in source_files(repo) if (lines := violations(name))}
    registry = read_registry()
    if args.register:
        registry = {name: len(lines) for name, lines in found.items()}
        write_registry(registry)
        print(f"已登記 {sum(registry.values())} 個舊註解到 {REGISTRY}")
    elif args.prune and registry is not None:
        kept = {n: min(c, len(found.get(n, []))) for n, c in registry.items()}
        registry = {name: count for name, count in kept.items() if count}
        write_registry(registry)
    counts_ok = check_counts(found, registry or {})
    base_ok = check_base(repo, registry)
    return 0 if counts_ok and base_ok else 1


def main():
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description="擋不必要的註解")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--register", action="store_true", help="登記現有的舊註解")
    mode.add_argument("--prune", action="store_true", help="收回已清掉的名額")
    args = parser.parse_args()
    try:
        return run(args)
    except (CannotRun, OSError) as error:
        sys.stdout.flush()
        print(f"檢查跑不起來：{error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
