#!/usr/bin/env python3
"""
Zero-dependency deterministic Lua bundler for Skibi Defense.

Merges modular Lua files under src/ into a single self-contained script
at dist/skibi_defense.lua compatible with Lua 5.1 and Roblox Luau.
"""

import argparse
import hashlib
import re
import sys
from pathlib import Path
from typing import Dict, List, Set, Tuple


IMPORT_RE = re.compile(r"""\bImport\s*\(\s*(?:"([^"]+)"|'([^']+)')\s*\)""")
VERSION_RE = re.compile(r"""App\.Version\s*=\s*["']([^"']+)["']""")


def strip_lua_comments(source: str) -> str:
    """Removes Lua line and block comments while preserving string literals."""
    out: List[str] = []
    i = 0
    n = len(source)
    while i < n:
        ch = source[i]
        # Double or single quoted string literal
        if ch in ('"', "'"):
            quote = ch
            out.append(ch)
            i += 1
            while i < n:
                c = source[i]
                out.append(c)
                if c == "\\" and i + 1 < n:
                    out.append(source[i + 1])
                    i += 2
                    continue
                i += 1
                if c == quote:
                    break
            continue

        # Long bracket string literal [=[ ... ]=]
        if ch == "[":
            m = re.match(r"\[(=*)\[", source[i:])
            if m:
                eq = m.group(1)
                close_seq = "]" + eq + "]"
                end_idx = source.find(close_seq, i + len(m.group(0)))
                if end_idx == -1:
                    out.append(source[i:])
                    break
                out.append(source[i : end_idx + len(close_seq)])
                i = end_idx + len(close_seq)
                continue

        # Comments: --[[ ... ]] or -- ...
        if ch == "-" and i + 1 < n and source[i + 1] == "-":
            m = re.match(r"--\[(=*)\[", source[i:])
            if m:
                eq = m.group(1)
                close_seq = "]" + eq + "]"
                end_idx = source.find(close_seq, i + len(m.group(0)))
                if end_idx == -1:
                    break
                # Preserve newlines for readability/line counting
                block = source[i : end_idx + len(close_seq)]
                out.append("\n" * block.count("\n"))
                i = end_idx + len(close_seq)
                continue
            else:
                nl = source.find("\n", i)
                if nl == -1:
                    break
                i = nl
                continue

        out.append(ch)
        i += 1
    return "".join(out)


def normalize_module_name(name: str) -> str:
    cleaned = name.replace("\\", "/").strip()
    if cleaned.startswith("./"):
        cleaned = cleaned[2:]
    if cleaned.startswith("src/"):
        cleaned = cleaned[4:]
    if cleaned.endswith(".lua"):
        cleaned = cleaned[:-4]
    return cleaned


def collect_modules(src_dir: Path) -> Dict[str, str]:
    if not src_dir.is_dir():
        raise FileNotFoundError(f"Source directory not found: {src_dir}")

    modules: Dict[str, str] = {}
    lua_files = sorted(src_dir.rglob("*.lua"), key=lambda p: p.relative_to(src_dir).as_posix())
    for file_path in lua_files:
        rel = file_path.relative_to(src_dir).as_posix()
        mod_name = normalize_module_name(rel)
        text = file_path.read_text(encoding="utf-8")
        # Normalize line endings to LF for cross-platform determinism
        text = text.replace("\r\n", "\n").replace("\r", "\n")
        modules[mod_name] = text
    return modules


def extract_dependencies(source: str) -> List[str]:
    stripped = strip_lua_comments(source)
    deps: List[str] = []
    seen: Set[str] = set()
    for m in IMPORT_RE.finditer(stripped):
        raw = m.group(1) if m.group(1) is not None else m.group(2)
        dep = normalize_module_name(raw)
        if dep not in seen:
            seen.add(dep)
            deps.append(dep)
    return deps


def validate_graph(modules: Dict[str, str], entry: str) -> Tuple[List[str], Dict[str, List[str]]]:
    errors: List[str] = []
    deps_map: Dict[str, List[str]] = {}

    if entry not in modules:
        errors.append(f"Entry module '{entry}' not found under src/")

    for mod_name in sorted(modules.keys()):
        deps = extract_dependencies(modules[mod_name])
        deps_map[mod_name] = deps
        for dep in deps:
            if dep not in modules:
                errors.append(f"Missing dependency: '{mod_name}' imports '{dep}' (not found)")

    # 3-color DFS cycle detection (0=unvisited, 1=visiting, 2=visited)
    color: Dict[str, int] = {m: 0 for m in modules}
    stack: List[str] = []

    def dfs(node: str) -> None:
        color[node] = 1
        stack.append(node)
        for nxt in deps_map.get(node, []):
            if nxt not in modules:
                continue
            if color[nxt] == 1:
                cycle_start = stack.index(nxt)
                cycle_chain = " -> ".join(stack[cycle_start:] + [nxt])
                errors.append(f"Circular dependency detected: {cycle_chain}")
            elif color[nxt] == 0:
                dfs(nxt)
        stack.pop()
        color[node] = 2

    for mod_name in sorted(modules.keys()):
        if color[mod_name] == 0:
            dfs(mod_name)

    return errors, deps_map


def compute_source_hash(modules: Dict[str, str]) -> str:
    h = hashlib.sha256()
    for mod_name in sorted(modules.keys()):
        h.update(mod_name.encode("utf-8"))
        h.update(b"\0")
        h.update(modules[mod_name].encode("utf-8"))
        h.update(b"\0")
    return h.hexdigest()[:12]


def detect_version(modules: Dict[str, str], entry: str, override: str = "") -> str:
    if override:
        return override
    entry_src = modules.get(entry, "")
    m = VERSION_RE.search(entry_src)
    if m:
        return m.group(1)
    return "0.1.0"


def indent_block(code: str, spaces: int = 4) -> str:
    prefix = " " * spaces
    lines = code.rstrip("\n").split("\n")
    return "\n".join((prefix + line) if line != "" else "" for line in lines)


def build_bundle(modules: Dict[str, str], entry: str, version: str) -> str:
    source_hash = compute_source_hash(modules)
    sorted_names = sorted(modules.keys())

    header = "\n".join([
        "--[[",
        "    Skibi Defense Automation Suite (Bundled Single-File Distribution)",
        "    AUTO-GENERATED FILE - DO NOT EDIT DIRECTLY.",
        "    Edit modular sources under src/ and rebuild with: python3 tools/bundle.py",
        f"    Version: {version}",
        f"    Entry: {entry}",
        f"    Modules: {len(sorted_names)}",
        f"    Source-SHA256: {source_hash}",
        "]]--",
        "",
        "local function __SKIBI_DEFENSE_BUNDLE__()",
        "    local __MODULES = {}",
        "    local __CACHE = {}",
        "    local __LOADING = {}",
        "    local __NIL_SENTINEL = {}",
        "",
        "    local function normalizeModuleName(name)",
        "        local cleaned = tostring(name):gsub(\"\\\\\", \"/\")",
        "        cleaned = cleaned:gsub(\"^%./\", \"\"):gsub(\"^src/\", \"\"):gsub(\"%.lua$\", \"\")",
        "        return cleaned",
        "    end",
        "",
        "    local function Import(name)",
        "        local key = normalizeModuleName(name)",
        "        local cached = __CACHE[key]",
        "        if cached ~= nil then",
        "            if cached == __NIL_SENTINEL then",
        "                return nil",
        "            end",
        "            return cached",
        "        end",
        "        if __LOADING[key] then",
        "            error(\"[SkibiDefense] Circular dependency detected while importing '\" .. key .. \"'\", 0)",
        "        end",
        "        local loader = __MODULES[key]",
        "        if type(loader) ~= \"function\" then",
        "            error(\"[SkibiDefense] Module not found: '\" .. key .. \"'\", 0)",
        "        end",
        "        __LOADING[key] = true",
        "        local ok, result = pcall(loader, Import)",
        "        __LOADING[key] = nil",
        "        if not ok then",
        "            error(result, 0)",
        "        end",
        "        if result == nil then",
        "            __CACHE[key] = __NIL_SENTINEL",
        "            return nil",
        "        end",
        "        __CACHE[key] = result",
        "        return result",
        "    end",
        "",
    ])

    module_blocks: List[str] = []
    for mod_name in sorted_names:
        body = indent_block(modules[mod_name], 8)
        block = "\n".join([
            f"    -- Module: {mod_name}",
            f'    __MODULES["{mod_name}"] = function(Import)',
            body,
            "    end",
            "",
        ])
        module_blocks.append(block)

    footer = "\n".join([
        f'    return Import("{entry}")',
        "end",
        "",
        "return __SKIBI_DEFENSE_BUNDLE__()",
        "",
    ])

    return header + "\n".join(module_blocks) + footer


def main(argv: List[str] = None) -> int:
    parser = argparse.ArgumentParser(description="Bundle src/*.lua into dist/skibi_defense.lua")
    parser.add_argument("--src", default="src", help="Source directory (default: src)")
    parser.add_argument("--entry", default="init", help="Entry module name (default: init)")
    parser.add_argument("--output", default="dist/skibi_defense.lua", help="Output file path")
    parser.add_argument("--version", default="", help="Override version string in bundle header")
    parser.add_argument("--check", action="store_true", help="Validate modules and dependency graph only")
    args = parser.parse_args(argv)

    src_dir = Path(args.src)
    entry = normalize_module_name(args.entry)

    try:
        modules = collect_modules(src_dir)
    except Exception as exc:
        print(f"[bundle] ERROR: {exc}", file=sys.stderr)
        return 1

    if not modules:
        print(f"[bundle] ERROR: No .lua files found under {src_dir}", file=sys.stderr)
        return 1

    errors, deps_map = validate_graph(modules, entry)
    if errors:
        for err in errors:
            print(f"[bundle] ERROR: {err}", file=sys.stderr)
        return 1

    version = detect_version(modules, entry, args.version)
    source_hash = compute_source_hash(modules)

    if args.check:
        print(
            f"[bundle] CHECK OK: {len(modules)} modules validated "
            f"(entry={entry}, version={version}, sha256={source_hash})"
        )
        return 0

    bundled = build_bundle(modules, entry, version)
    out_path = Path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(bundled, encoding="utf-8", newline="\n")

    print(
        f"[bundle] Built {out_path.as_posix()} "
        f"({len(modules)} modules, {len(bundled.encode('utf-8'))} bytes, "
        f"version={version}, sha256={source_hash})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
