#!/usr/bin/env bash
# Checks that the English and Arabic texts of the app match: the same tables and keys, the same
# format arguments, no empty or repeated entries, and every key the Swift code asks for exists.
# Only reads files; it never edits one.
# Usage: scripts/check-strings.sh [project-dir]
#   project-dir defaults to the folder above this script. Exit 0 when all is well, 1 when a
#   problem is found, 2 on bad usage.
set -euo pipefail

if [ "$#" -gt 1 ]; then
    echo "usage: $0 [project-dir]" >&2
    exit 2
fi

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="${1:-$(dirname "$here")}"
if [ ! -d "$root/Resources" ] || [ ! -d "$root/Sources" ]; then
    echo "error: $root has no Resources and Sources folders" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"

exec /usr/bin/python3 -I - "$root" <<'PYEOF'
import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from collections import Counter

root = sys.argv[1]
RES = os.path.join(root, "Resources")
SRC = os.path.join(root, "Sources")
LANGS = ("en", "ar")
# A Swift string literal; group 1 is its raw text.
LIT = r'"((?:[^"\\\n]|\\.)*)"'
# Format specifiers, e.g. %@ %1$d %5.2lf. %% is removed before scanning.
SPEC = re.compile(r'%(?:(\d+)\$)?[-+ #0]*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:hh|h|ll|l|L|q|z|t|j)?'
                  r'([@dDiuUoOxXfeEgGaAcCsSpn])')
NORM = {"@": "@", "d": "d", "D": "d", "i": "d", "u": "u", "U": "u", "o": "o", "O": "o",
        "x": "x", "X": "x", "f": "f", "e": "f", "E": "f", "g": "f", "G": "f", "a": "f", "A": "f",
        "c": "c", "C": "c", "s": "s", "S": "s", "p": "p", "n": "n"}
FMT_VAR = re.compile(r'%#@(\w+)@')
INTERP = re.compile(r'\\\((?:[^()]|\([^()]*\))*\)')

problems = []
notes = []


def problem(check, table, key, msg):
    where = f"table {table}" if key is None else f'table {table}, key "{key}"'
    problems.append(f"error [check {check}] {where}: {msg}")


def rel(path):
    return os.path.relpath(path, root)


def specs(text):
    """Set of (position, type) for the arguments of a format string."""
    out, auto = set(), 0
    for m in SPEC.finditer(text.replace("%%", "")):
        if m.group(1) is None:
            auto += 1
            pos = auto
        else:
            pos = int(m.group(1))
        out.add((pos, NORM[m.group(2)]))
    return out


def show(args):
    return "{" + ", ".join(f"%{p}${t}" for p, t in sorted(args)) + "}" if args else "{no arguments}"


def read_json(path):
    r = subprocess.run(["plutil", "-convert", "json", "-o", "-", path],
                       capture_output=True, text=True)
    if r.returncode != 0:
        return None, r.stderr.strip() or "plutil failed"
    try:
        return json.loads(r.stdout), None
    except ValueError as e:
        return None, str(e)


def strings_keys(text):
    """Keys of an old-style .strings file in file order, so that a repeated key shows."""
    keys, n = [], len(text)

    def skip(i):
        while i < n:
            if text[i].isspace():
                i += 1
            elif text.startswith("//", i):
                j = text.find("\n", i)
                i = n if j < 0 else j + 1
            elif text.startswith("/*", i):
                j = text.find("*/", i + 2)
                i = n if j < 0 else j + 2
            else:
                break
        return i

    def quoted(i):
        j = i + 1
        while j < n and text[j] != '"':
            j += 2 if text[j] == "\\" else 1
        return text[i + 1:j], j + 1

    i = 0
    while True:
        i = skip(i)
        if i >= n:
            return keys
        if text[i] == '"':
            key, i = quoted(i)
        else:
            j = i
            while j < n and (text[j].isalnum() or text[j] in "_.$/:-"):
                j += 1
            if j == i:
                raise ValueError(f"unexpected character at offset {i}")
            key, i = text[i:j], j
        i = skip(i)
        if i >= n or text[i] != "=":
            raise ValueError(f'expected "=" after key {key}')
        i = skip(i + 1)
        if i < n and text[i] == '"':
            _, i = quoted(i)
        else:
            j = text.find(";", i)
            if j < 0:
                raise ValueError(f"no ';' after key {key}")
            i = j
        i = skip(i)
        if i >= n or text[i] != ";":
            raise ValueError(f"expected ';' after key {key}")
        keys.append(key)
        i += 1


def strip_line_comment(line):
    in_str, i = False, 0
    while i < len(line):
        c = line[i]
        if in_str:
            if c == "\\":
                i += 2
                continue
            if c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif line.startswith("//", i):
            return line[:i]
        i += 1
    return line


# 1. Tables and their files.
files = {lang: {} for lang in LANGS}
for lang in LANGS:
    folder = os.path.join(RES, lang + ".lproj")
    if not os.path.isdir(folder):
        print(f"error: missing folder {rel(folder)}")
        sys.exit(1)
    for name in sorted(os.listdir(folder)):
        base, ext = os.path.splitext(name)
        if ext in (".strings", ".stringsdict"):
            files[lang].setdefault(base, []).append(os.path.join(folder, name))

tables = sorted(set(files["en"]) | set(files["ar"]))
for t in tables:
    present = [l for l in LANGS if t in files[l]]
    for lang in LANGS:
        if t not in files[lang]:
            problem(1, t, None, f"in {', '.join(l + '.lproj' for l in present)} only, "
                                f"missing from {lang}.lproj")

# Entries per (language, table); also checks 4 for empty and repeated entries.
entries = {}
for lang in LANGS:
    for t, paths in files[lang].items():
        ent = entries.setdefault((lang, t), {})
        for path in paths:
            where = rel(path)
            data, err = read_json(path)
            if data is None:
                problem("read", t, None, f"cannot read {where}: {err}")
                continue
            if path.endswith(".stringsdict"):
                try:
                    tree = ET.parse(path)
                except ET.ParseError as e:
                    problem("read", t, None, f"cannot parse {where}: {e}")
                    tree = None
                if tree is not None:
                    for d in tree.iter("dict"):
                        seen = Counter(k.text for k in d if k.tag == "key")
                        for k, c in seen.items():
                            if c > 1:
                                problem(4, t, k, f"repeated in {where}")
                for k, d in data.items():
                    if not isinstance(d, dict):
                        continue
                    fmt = d.get("NSStringLocalizedFormatKey", "")
                    if not str(fmt).strip():
                        problem(4, t, k, f"empty text in {where}")
                    variables = {}
                    for vname, vd in d.items():
                        if vname == "NSStringLocalizedFormatKey" or not isinstance(vd, dict):
                            continue
                        forms = {f: v for f, v in vd.items()
                                 if not f.startswith("NSString") and isinstance(v, str)}
                        for f, v in forms.items():
                            if not v.strip():
                                problem(4, t, k, f"empty {f} form of {vname} in {where}")
                        variables[vname] = {"valuetype": vd.get("NSStringFormatValueTypeKey", ""),
                                            "forms": forms}
                    if k not in ent:
                        ent[k] = {"kind": "stringsdict", "format": fmt, "vars": variables,
                                  "file": where}
            else:
                try:
                    order = strings_keys(open(path, encoding="utf-8").read())
                except (ValueError, UnicodeDecodeError) as e:
                    problem("read", t, None, f"cannot scan {where} for repeated keys: {e}")
                    order = []
                for k, c in Counter(order).items():
                    if c > 1:
                        problem(4, t, k, f"repeated in {where}")
                for k, v in data.items():
                    if not isinstance(v, str) or not v.strip():
                        problem(4, t, k, f"empty text in {where}")
                    if k not in ent:
                        ent[k] = {"kind": "strings", "value": v, "file": where}

# 2 to 3. Keys and format arguments, per table, when both languages have the table.
for t in tables:
    if not all((l, t) in entries for l in LANGS):
        continue
    en, ar = entries[("en", t)], entries[("ar", t)]
    for k in sorted(set(en) | set(ar)):
        if k not in ar:
            problem(2, t, k, "in en.lproj only, missing from ar.lproj")
            continue
        if k not in en:
            problem(2, t, k, "in ar.lproj only, missing from en.lproj")
            continue
        a, b = en[k], ar[k]
        if a["kind"] != b["kind"]:
            plural = [l for l, e in (("en", a), ("ar", b)) if e["kind"] == "stringsdict"]
            plain = [l for l, e in (("en", a), ("ar", b)) if e["kind"] == "strings"]
            problem(3, t, k, f"plural rules are in {plural[0]}.lproj only, not in "
                             f"{plain[0]}.lproj")
            continue
        if a["kind"] == "strings":
            if specs(a["value"]) != specs(b["value"]):
                problem(3, t, k, f"format arguments differ: en.lproj {show(specs(a['value']))}, "
                                 f"ar.lproj {show(specs(b['value']))}")
            continue
        # .stringsdict: the format key, then the arguments each variable's plural forms use.
        for lang, e in (("en", a), ("ar", b)):
            refs = set(FMT_VAR.findall(e["format"]))
            if refs != set(e["vars"]):
                problem(3, t, k, f"{lang}.lproj format key uses {sorted(refs)} "
                                 f"but defines {sorted(e['vars'])}")
        if specs(FMT_VAR.sub("", a["format"])) != specs(FMT_VAR.sub("", b["format"])):
            problem(3, t, k, "format key arguments differ between en.lproj and ar.lproj")
        for v in sorted(set(a["vars"]) | set(b["vars"])):
            if v not in a["vars"] or v not in b["vars"]:
                problem(3, t, k, f"plural variable {v} is missing from "
                                 f"{'ar' if v in a['vars'] else 'en'}.lproj")
                continue
            va, vb = a["vars"][v], b["vars"][v]
            if NORM.get(va["valuetype"], va["valuetype"]) != NORM.get(vb["valuetype"], vb["valuetype"]):
                problem(3, t, k, f"plural variable {v} has value type {va['valuetype']} in en "
                                 f"but {vb['valuetype']} in ar")
            args_a, args_b = set(), set()
            for form in va["forms"].values():
                args_a |= specs(form)
            for form in vb["forms"].values():
                args_b |= specs(form)
            if args_a != args_b:
                problem(3, t, k, f"plural arguments of {v} differ: en.lproj {show(args_a)}, "
                                 f"ar.lproj {show(args_b)}")

# 5. Keys the Swift code asks for. Gather the Swift files first.
swift = []
for dp, dn, fn in os.walk(SRC):
    dn.sort()
    for f in sorted(fn):
        if f.endswith(".swift"):
            path = os.path.join(dp, f)
            with open(path, encoding="utf-8") as fh:
                text = "\n".join(strip_line_comment(line) for line in fh.read().split("\n"))
            swift.append((path, text))

literals = set()
for _, text in swift:
    literals.update(m.group(1) for m in re.finditer(LIT, text))

# Helpers: a function whose first (or a labelled) parameter is a `key: String`. Its table is the
# one its own folder looks keys up in, so `text("x")` in Modules/Timer means the Timer table.
FUNC = re.compile(r'\bfunc\s+(\w+)\s*(?:<[^>]*>)?\s*\(([^)]*)\)')
L10N_IDENT = re.compile(r'\bl10n\(\s*\w+\s*,\s*table:\s*"([^"\\\n]+)"')
def body_of(text, pos):
    """The brace-matched body of the function whose signature ends before `pos`."""
    start = text.find("{", pos)
    if start < 0:
        return ""
    depth = 0
    for j in range(start, len(text)):
        if text[j] == "{":
            depth += 1
        elif text[j] == "}":
            depth -= 1
            if depth == 0:
                return text[start:j + 1]
    return text[start:]


helpers, plain_defs, folder_tables = {}, {}, {}
candidates = []  # (path, folder, name, mode, body) for each function taking a `key: String`
for path, text in swift:
    folder = os.path.dirname(path)
    for m in L10N_IDENT.finditer(text):
        folder_tables.setdefault(folder, set()).add(m.group(1))
    for m in FUNC.finditer(text):
        name, params = m.group(1), m.group(2)
        if re.match(r'\s*(?:_\s+)?key\s*:\s*String', params):
            mode = "pos"
        elif re.search(r'\bkey\s*:\s*String', params):
            mode = "named"
        else:
            plain_defs.setdefault(path, set()).add(name)
            continue
        if name in plain_defs.get(path, set()):
            continue
        candidates.append((path, folder, name, mode, body_of(text, m.end())))
        plain_defs.setdefault(path, set())  # set up; names with key params are filtered below

# A candidate is a text helper when its body asks l10n(, directly or through another helper.
is_helper = [False] * len(candidates)
changed = True
while changed:
    changed = False
    active = {candidates[i][2] for i in range(len(candidates)) if is_helper[i]}
    for i, (_, _, name, _, body) in enumerate(candidates):
        if not is_helper[i] and (re.search(r'\bl10n\(', body) or
                                 any(re.search(r'\b' + a + r'\(', body) for a in active)):
            is_helper[i] = True
            changed = True
for i, (path, folder, name, mode, body) in enumerate(candidates):
    if is_helper[i]:
        helpers.setdefault(name, []).append((folder, mode))
    else:
        plain_defs.setdefault(path, set()).add(name)  # a same-named local function shadows helpers


def helper_table(name, path):
    """(mode, table) of the helper `name` that a call in `path` means, or None."""
    best = None
    for folder, mode in helpers.get(name, []):
        if path.startswith(folder + os.sep) and (best is None or len(folder) > len(best[0])):
            best = (folder, mode)
    if best is None or name in plain_defs.get(path, set()):
        return None
    tabs = folder_tables.get(best[0], set())
    return (best[1], next(iter(tabs))) if len(tabs) == 1 else None


usages = []  # dicts: table, key (raw), dynamic, where


def add_usage(path, text, pos, table, raw):
    usages.append({"table": table, "key": raw, "dynamic": "\\(" in raw,
                   "where": f"{rel(path)}:{text.count(chr(10), 0, pos) + 1}"})


for path, text in swift:
    for m in re.finditer(r'\bl10n\(\s*' + LIT + r'\s*,\s*table:\s*"([^"\\\n]+)"', text):
        add_usage(path, text, m.start(), m.group(2), m.group(1))
    for m in re.finditer(r'\btitleKey:\s*' + LIT + r'\s*,\s*table:\s*"([^"\\\n]+)"', text):
        add_usage(path, text, m.start(), m.group(2), m.group(1))
    for name in set(helpers) | set(plain_defs.get(path, set())):
        found = helper_table(name, path)
        if found is None:
            continue
        mode, table = found
        if mode == "pos":
            pat = r'(?:\b([A-Za-z_]\w*)\.)?\b' + name + r'\(\s*' + LIT
            for m in re.finditer(pat, text):
                if m.group(1) and m.group(1)[0].isupper():
                    continue  # SnapshotScene.text and the like, not a helper
                add_usage(path, text, m.start(), table, m.group(2))
        else:
            for m in re.finditer(r'\b' + name + r'\(([^()]*)\)', text):
                k = re.search(r'\bkey:\s*' + LIT, m.group(1))
                if k:
                    add_usage(path, text, m.start(), table, k.group(1))

key_names = {t: set() for t in tables}
for (lang, t), ent in entries.items():
    key_names.setdefault(t, set()).update(ent)

for u in usages:
    t, raw = u["table"], u["key"]
    if t not in key_names:
        problem(5, t, raw, f"used at {u['where']} but no table {t} exists")
    elif u["dynamic"]:
        pat = re.compile(".*".join(re.escape(p) for p in INTERP.split(raw)))
        if not any(pat.fullmatch(k) for k in key_names[t]):
            problem(5, t, raw, f"key built at {u['where']} matches no key of the table")
    elif raw not in key_names[t]:
        problem(5, t, raw, f"used at {u['where']} but in no table {t} for either language")

# Note: keys that no Swift code seems to use. InfoPlist is read by macOS, so it is skipped.
literals.update(u["key"] for u in usages)
for t in sorted(key_names):
    if t == "InfoPlist":
        continue
    patterns = [re.compile(".*".join(re.escape(p) for p in INTERP.split(u["key"])))
                for u in usages if u["table"] == t and u["dynamic"]]
    for k in sorted(key_names[t]):
        if k in literals or any(p.fullmatch(k) for p in patterns):
            continue
        notes.append(f'note: key "{k}" in table {t} seems unused by the Swift code')

for line in problems:
    print(line)
for line in notes:
    print(line)
total_keys = sum(len(v) for v in key_names.values())
if problems:
    print(f"check-strings: {len(problems)} problem(s) in {len(tables)} table(s); fix the texts or the code")
    sys.exit(1)
print(f"check-strings: OK, {len(tables)} tables, {total_keys} keys, {len(usages)} Swift key uses, "
      f"{len(notes)} unused note(s)")
PYEOF
