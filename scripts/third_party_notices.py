"""Writes or checks rust/CRATES.md and THIRD-PARTY-LICENSES.txt for the built C2PA library.

Usage: third_party_notices.py <repo-root> --c2pa-work <dir> --rust-sysroot <dir> [--write]
                              [--skip-object-check]

  --c2pa-work <dir>        the folder scripts/build.sh used, after a build: the prepared c2pa-rs
                           checkout and its target/<target>/release/libc2pa_c.a. Fails if an
                           object in a built library belongs to no listed crate and to no crate
                           of the Rust standard library.
  --rust-sysroot <dir>     the pinned Rust toolchain (`rustc --print sysroot` in the checkout):
                           its share/doc/rust notice and license files, and its standard library.
  --write                  update the files instead of checking them.
  --skip-object-check      don't read the built libraries (for regenerating the two files on a
                           machine that can't build for iOS); CI always runs the object check.

scripts/check-licenses.sh runs it. Reads only, apart from --write; makes no network requests
itself (cargo may, unless it runs offline). Run with python3 -I.
"""
import argparse
import hashlib
import html
import json
import os
import re
import subprocess
import sys

RULE = "=" * 72
LICENCE_FILE = re.compile(r"(?i)^(licen[cs]e|copying|unlicense|notice|copyright)")
# Crates of the Rust standard library compiled into libc2pa_c.a beside std, core and alloc
# (`ar t` on the 1.99.1 build). Named without versions: the toolchain's notice doesn't state
# the versions std is built with.
STD_CRATES = ["addr2line", "adler2", "cfg-if", "compiler_builtins", "gimli", "hashbrown", "libc", "memchr",
              "miniz_oxide", "object", "panic_unwind", "rustc-demangle", "rustc-std-workspace-alloc",
              "rustc-std-workspace-core", "std_detect", "unwind"]
# A crate whose package holds no license file and names no license printed here as a standard text
# (the Apache License 2.0): the crate whose license file covers it, and that crate must have the
# same repository in its Cargo.toml. Any other crate without a license file fails the check.
LICENCE_FROM_SIBLING = {"alloc-stdlib": "alloc-no-stdlib"}


def read(path):
    with open(path, encoding="utf-8", errors="replace") as handle:
        return handle.read().replace("\r\n", "\n")


def run(args, cwd=None):
    return subprocess.run(args, cwd=cwd, check=True, capture_output=True, text=True).stdout


class Texts:
    """License texts, each printed once and referred to by number."""

    def __init__(self):
        self.order, self.by_key = [], {}

    def add(self, text, origin):
        key = hashlib.sha256(" ".join(text.split()).encode()).hexdigest()
        if key not in self.by_key:
            self.by_key[key] = (len(self.order) + 1, text.strip("\n"), origin)
            self.order.append(key)
        return self.by_key[key][0]

    def render(self):
        out = []
        for key in self.order:
            number, text, origin = self.by_key[key]
            out += [RULE, f"[{number}] from {origin}", RULE, "", text, ""]
        return out


# A line shorter than this always takes the next word, so a long word (a URL) never leaves a
# short line behind it.
SHORT_LINE = 60


def prose(text, width=96):
    """The text wrapped to lines of at most `width` characters where a word fits; a line shorter
    than SHORT_LINE always takes the next word."""
    lines = []
    for word in text.split():
        if lines and (len(lines[-1]) + 1 + len(word) <= width or len(lines[-1]) < SHORT_LINE):
            lines[-1] += " " + word
        else:
            lines.append(word)
    return lines


def numbered(numbers):
    return ", ".join(f"[{n}]" for n in numbers)


def finish(path, lines, write, hint):
    new = "\n".join(lines).rstrip("\n") + "\n"
    name = os.path.relpath(path, ROOT)
    if write:
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(new)
        print(f"notices: updated {name} ({len(new.encode())} bytes)")
        return 0
    if not os.path.exists(path) or read(path) != new:
        print(f"notices: {name} is out of date; {hint}")
        return 1
    print(f"notices: {name} matches")
    return 0


def versions_env():
    values = {}
    for line in read(os.path.join(ROOT, "rust/versions.env")).splitlines():
        match = re.match(r'^([A-Z0-9_]+)="?([^"]*)"?$', line)
        if match:
            values[match.group(1)] = match.group(2)
    return values


def toolchain():
    text = read(os.path.join(ROOT, "rust/rust-toolchain.toml"))
    return re.search(r'^channel = "([^"]+)"', text, re.M).group(1)


def compiled_crates(source, versions):
    """The packages compiled into the library: the normal dependencies of c2pa-c-ffi for each
    target with the build's features, matched to cargo metadata run with the same features."""
    wanted = set()
    for target in versions["C2PA_TARGETS"].split():
        tree = run(["cargo", "tree", "--locked", "-p", "c2pa-c-ffi", "--target", target, "--no-default-features",
                    "--features", versions["C2PA_FEATURES"], "-e", "normal", "--prefix", "none", "--format", "{p}"],
                   cwd=source)
        wanted |= {" ".join(line.split()[:2]) for line in tree.splitlines() if line.strip()}
    meta = json.loads(run(["cargo", "metadata", "--locked", "--format-version", "1", "--manifest-path",
                           "c2pa_c_ffi/Cargo.toml", "--no-default-features", "--features", versions["C2PA_FEATURES"]],
                          cwd=source))
    packages = {p["name"] + " v" + p["version"]: p for p in meta["packages"]}
    missing = sorted(wanted - set(packages))
    if missing:
        sys.exit("notices: cargo metadata has no package for: " + ", ".join(missing))
    return sorted((packages[k] for k in wanted), key=lambda p: (p["name"], p["version"]))


def std_crate_names(sysroot, target):
    folder = os.path.join(sysroot, "lib/rustlib", target, "lib")
    rlibs = [f for f in os.listdir(folder) if f.endswith(".rlib")]
    return {re.sub(r"^lib|-[0-9a-f]+\.rlib$", "", f) for f in rlibs}, [os.path.join(folder, f) for f in rlibs]


def check_objects(source, sysroot, versions, crates):
    """Every object in each built libc2pa_c.a is a listed crate's, or the standard library's."""
    lib_names = {t["name"].replace("-", "_") for p in crates for t in p["targets"]}
    listed_std = {"std", "core", "alloc"} | {c.replace("-", "_") for c in STD_CRATES}
    failures = []
    for target in versions["C2PA_TARGETS"].split():
        archive = os.path.join(source, "target", target, "release/libc2pa_c.a")
        if not os.path.isfile(archive):
            failures.append(f"{archive} is missing; build the library first (scripts/build.sh)")
            continue
        std_names, rlibs = std_crate_names(sysroot, target)
        std_members = set()
        for rlib in rlibs:
            std_members |= set(run(["ar", "t", rlib]).splitlines())
        for member in run(["ar", "t", archive]).splitlines():
            if member.startswith("__.SYMDEF"):
                continue
            match = re.match(r"([A-Za-z0-9_]+)[-.].*\.rcgu\.o$", member)
            if match:
                name = match.group(1)
                if name in lib_names:
                    continue
                if name not in std_names:
                    failures.append(f"{target}: {member} belongs to no crate in CRATES.md and none of the standard library")
                elif name not in listed_std:
                    failures.append(f"{target}: {member} is of the standard library's {name}, which "
                                    "THIRD-PARTY-LICENSES.txt doesn't list (STD_CRATES)")
            elif member not in std_members:
                failures.append(f"{target}: {member} is not a Rust object of a listed crate or a standard library object")
    for failure in failures:
        print("notices: " + failure)
    return 1 if failures else 0


def llvm_entry(rust_doc):
    """The toolchain's notice entry for src/llvm-project (share/doc/rust/COPYRIGHT.html): its license
    and copyright lines. The standard library's compiler_builtins holds compiler-rt objects from it;
    COPYRIGHT-library.html has no entry for them."""
    page = read(os.path.join(rust_doc, "COPYRIGHT.html"))
    match = re.search(r"<code>src/llvm-project</code>(.*?)</div>", page, re.S)
    if not match:
        sys.exit("notices: share/doc/rust/COPYRIGHT.html has no entry for src/llvm-project")
    fields = [(k, html.unescape(re.sub(r"\s+", " ", v)).strip())
              for k, v in re.findall(r"<b>(License|Copyright):</b>(.*?)</p>", match.group(1), re.S)]
    licences = [v for k, v in fields if k == "License"]
    copyrights = [v for k, v in fields if k == "Copyright"]
    if len(licences) != 1 or not copyrights:
        sys.exit("notices: the src/llvm-project entry in share/doc/rust/COPYRIGHT.html has no single "
                 "license or no copyright line")
    return licences[0], copyrights


def crates_md(versions, crates, rust, llvm_licence):
    rows = []
    for p in crates:
        licence = p.get("license") or "(see " + str(p.get("license_file")) + ")"
        rows.append(f"| {p['name']} | {p['version']} | {licence} | {p.get('repository') or ''} |")
    return [
        "# Rust crates in the C2PA library",
        "",
        f"Every Rust crate compiled into `C2PAC.xcframework` (c2pa-rs {versions['C2PA_RS_TAG']}, features",
        f"`{versions['C2PA_FEATURES']}`, targets {versions['C2PA_TARGETS']}), with its license as published on crates.io,",
        "and, last, the Rust standard library compiled in with them.",
        "Generated by `scripts/check-licenses.sh`; every license is checked against",
        "`rust/deny.toml`. Build scripts and cbindgen aren't linked into the library and aren't",
        "listed; procedural macros run only at build time but are listed with the crates that use them.",
        "The license texts are in `THIRD-PARTY-LICENSES.txt`, which ships with every release.",
        "",
        "| Crate | Version | License | Source |",
        "|---|---|---|---|",
    ] + rows + [
        f"| Rust standard library (std, core, alloc and the crates they are built with) | {rust} | MIT OR Apache-2.0; "
        "Unicode tables Unicode-3.0 (share/doc/rust/COPYRIGHT-library.html); LLVM compiler-rt parts "
        f"{llvm_licence} (share/doc/rust/COPYRIGHT.html) | https://github.com/rust-lang/rust |"]


def c2pa_library(versions, source, sysroot, crates, rust):
    rust_doc = os.path.join(sysroot, "share/doc/rust")
    llvm_licence, llvm_copyrights = llvm_entry(rust_doc)
    texts, index = Texts(), []
    by_name = {p["name"]: p for p in crates}
    first_number = {}
    for package in crates:
        folder = os.path.dirname(package["manifest_path"])
        label = f"{package['name']} {package['version']}"
        files = sorted(f for f in os.listdir(folder)
                       if LICENCE_FILE.match(f) and os.path.isfile(os.path.join(folder, f)))
        if not files and os.path.realpath(folder).startswith(os.path.realpath(source)):
            folder, files = source, ["LICENSE-APACHE", "LICENSE-MIT"]  # a c2pa-rs member: the repository's files
        numbers = [texts.add(read(os.path.join(folder, f)), f"{label}, {f}") for f in files]
        if numbers:
            first_number[package["name"]] = numbers[0]
        licence = package.get("license") or ""
        line = f"{label}: {licence or 'see its license file'}."
        if numbers:
            line += f" Texts {numbered(numbers)}."
        else:
            authors = "; ".join(package.get("authors") or []) or "not stated"
            line += " The package holds no license file."
            sibling = by_name.get(LICENCE_FROM_SIBLING.get(package["name"], ""))
            if "Apache-2.0" in re.split(r"\s+OR\s+|/", licence):
                apache = texts.add(read(os.path.join(rust_doc, "licenses/Apache-2.0.txt")),
                                   f"Rust {rust}, share/doc/rust/licenses/Apache-2.0.txt")
                line += f" Of the licenses it names, the Apache License 2.0 is text [{apache}]."
            elif sibling and sibling["name"] in first_number and package.get("repository") \
                    and package.get("repository") == sibling.get("repository") \
                    and licence == sibling.get("license"):
                line += (f" It comes from the same repository as {sibling['name']} ({package['repository']}),"
                         f" whose {licence} license is text [{first_number[sibling['name']]}].")
            else:
                sys.exit(f"notices: {label} has no license file and names no license printed here; "
                         "add the text it is under (LICENCE_FROM_SIBLING) after checking its source")
            line += f" Authors, from its Cargo.toml: {authors}."
        index.append(line)
    page = html.unescape(re.sub(r"<[^>]+>", "\n", read(os.path.join(rust_doc, "COPYRIGHT-library.html"))))
    words = [w.strip() for w in page.split("\n") if w.strip()]
    std_rows = []
    for crate in STD_CRATES:
        pattern = r"https://crates\.io/crates/" + "[-_]".join(map(re.escape, re.split("[-_]", crate))) + r"/[^/]+"
        licences = []
        for i, word in enumerate(words):
            if re.fullmatch(pattern, word):
                after = words[i + 1:i + 8]
                if "License:" in after:
                    licence = after[after.index("License:") + 1]
                    if licence not in licences:
                        licences.append(licence)
        if licences:
            std_rows.append(f"{crate}: {' or '.join(licences)} (toolchain's notice)")
        else:
            std_rows.append(f"{crate}: not in the toolchain's notice")
    std_numbers = [texts.add(read(os.path.join(rust_doc, "licenses", f)), f"Rust {rust}, share/doc/rust/licenses/{f}")
                   for f in ["Apache-2.0.txt", "MIT.txt", "Unicode-3.0.txt", "LLVM-exception.txt", "NCSA.txt"]]
    return [
        "Licenses of the C2PA library",
        "",
        "C2PAC.xcframework, from c2pa-swift-offline, is c2pa-rs "
        f"{versions['C2PA_RS_TAG'].removeprefix('c2pa-v')} (https://github.com/contentauth/c2pa-rs), built from source",
        "with its network features off. The Rust crates below and the Rust standard library are",
        "compiled into it. Each line gives a crate, its version, its license as its package states it,",
        "and the numbers of its license files, which follow the list in full. A text that several",
        "crates share is printed once.",
        "",
        "Rust crates", "-----------", ""] + index + [
        "",
        f"The Rust standard library {rust}", "-------------------------------", "",
    ] + prose(
        f"Rust {rust} (https://www.rust-lang.org): its standard library (std, core, alloc and the crates "
        "they are built with) is compiled into the C2PA library. From the toolchain's own notice "
        "(share/doc/rust/COPYRIGHT-library.html): \"Copyrights in the Rust Standard Library are retained by "
        "their contributors.\" \"Except as otherwise noted (below and/or in individual files), the Rust "
        "Standard Library is licensed under the Apache License, Version 2.0 or the MIT license, at your "
        "option.\" Its Unicode tables (library/core/src/unicode) are under Unicode-3.0, Copyright "
        "1991-2024 Unicode, Inc. Its compiler support routines (compiler_builtins) include code from the "
        "LLVM Project's compiler-rt. The toolchain's other notice (share/doc/rust/COPYRIGHT.html) gives the "
        f"LLVM Project (src/llvm-project) under {llvm_licence}, with these copyright lines: "
        + "; ".join("Copyright " + line for line in llvm_copyrights) + ". "
        f"Texts {numbered(std_numbers)}. The NCSA text [{std_numbers[-1]}] is the toolchain's template; for "
        "the LLVM code its copyright lines are those above.") + [
        "",
        "The crates it is built with, beside std, core and alloc, and the license the toolchain's notice",
        "gives each. Where the notice does not list a crate, it gives no separate terms for it, only its",
        "general statement quoted above.",
        ""] + std_rows + ["", "License texts", "-------------", ""] + texts.render()


def main():
    global ROOT
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("root")
    parser.add_argument("--c2pa-work", required=True)
    parser.add_argument("--rust-sysroot", required=True)
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--skip-object-check", action="store_true")
    args = parser.parse_args()
    ROOT = os.path.abspath(args.root)
    status = 0
    if args.c2pa_work:
        if not args.rust_sysroot:
            parser.error("--c2pa-work needs --rust-sysroot")
        versions, rust = versions_env(), toolchain()
        source = os.path.abspath(os.path.join(args.c2pa_work, "c2pa-rs"))
        crates = compiled_crates(source, versions)
        print(f"notices: {len(crates)} crates compiled into the C2PA library")
        hint = "run scripts/check-licenses.sh <work-dir> --write"
        llvm_licence = llvm_entry(os.path.join(args.rust_sysroot, "share/doc/rust"))[0]
        status |= finish(os.path.join(ROOT, "rust/CRATES.md"), crates_md(versions, crates, rust, llvm_licence),
                         args.write, hint)
        status |= finish(os.path.join(ROOT, "THIRD-PARTY-LICENSES.txt"),
                         c2pa_library(versions, source, args.rust_sysroot, crates, rust), args.write, hint)
        if not args.skip_object_check:
            status |= check_objects(source, args.rust_sysroot, versions, crates)
    return status


ROOT = "."

if __name__ == "__main__":
    sys.exit(main())
