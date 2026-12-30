#!/bin/zsh
# Fails when a language misses a string used in the source, or keeps one that is unused.
# Pass language codes to check only those: tools/check-strings.sh de fr
# The keys come from the compiler, so custom LocalizedStringKey parameters count too.
set -euo pipefail
cd "${0:A:h:h}"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

# The app sources need the KarecikKit module to type-check; an earlier build usually has it.
# Older toolchains keep it in a Modules folder.
swift build --target KarecikKit >/dev/null
products=$(swift build --show-bin-path)
# Emitting a module is the cheapest compiler run that still writes the string keys.
mkdir "$out/kit" "$out/app"
flags=(-emit-module -wmo -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -emit-localized-strings -emit-localized-strings-path)
xcrun swiftc $flags "$out/kit" -module-name KarecikKit -emit-module-path "$out/KarecikKit.swiftmodule" Sources/KarecikKit/**/*.swift
xcrun swiftc $flags "$out/app" -module-name Karecik -emit-module-path "$out/Karecik.swiftmodule" \
  -default-isolation MainActor -I "$products" -I "$products/Modules" Sources/Karecik/**/*.swift

python3 -I - "$out" "$@" <<'PY'
import glob, json, os, re, subprocess, sys

def table(language, name):
    path = f"Resources/{language}.lproj/{name}.strings"
    text = subprocess.check_output(["plutil", "-convert", "json", "-o", "-", path])
    keys = re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=', open(path).read(), re.M)
    twice = sorted({k for k in keys if keys.count(k) > 1})
    return json.loads(text), [f"{language} {name}: listed twice: {k}" for k in twice]

used = set()
for path in glob.glob(sys.argv[1] + "/*/*.stringsdata"):
    for entries in json.load(open(path))["tables"].values():
        used.update(e["key"] for e in entries)

names = set(re.findall(r'\("([^"]+)", 0x', open("Sources/KarecikKit/Text/ColorNames.swift").read()))
presets = re.findall(r'\.init\(id: "([a-z]+)", colors', open("Sources/KarecikKit/Model/Shot.swift").read())
names.update(p.capitalize() for p in presets)

# Format specifiers must survive translation, in the same order unless numbered.
spec = re.compile(r"%(?:\d+\$)?(lld|@)")
shipped = re.findall(r"<string>([\w-]+)</string>", re.search(r"CFBundleLocalizations</key><array>(.*?)</array>", open("Info.plist.in").read()).group(1))
shipped.remove("en")
languages = sys.argv[2:] or shipped
problems = []
for language in languages:
    strings, twice = table(language, "Localizable")
    colors, more = table(language, "Colors")
    problems += twice + more
    if not os.path.exists(f"Resources/{language}.lproj/InfoPlist.strings"):
        problems.append(f"{language}: no InfoPlist.strings")
    for label, wanted, have in (("Localizable", used, strings), ("Colors", names, colors)):
        problems += [f"{language} {label}: missing: {k}" for k in sorted(wanted - set(have))]
        problems += [f"{language} {label}: unused: {k}" for k in sorted(set(have) - wanted)]
    for key, value in strings.items():
        a, b = spec.findall(key), spec.findall(value)
        if sorted(a) != sorted(b) or (a != b and "$" not in value):
            problems.append(f"{language} Localizable: specifiers differ: {key} -> {value}")

if problems:
    sys.exit("\n".join(problems))
print(f"{len(used)} strings and {len(names)} color names in {', '.join(languages)}")
PY
