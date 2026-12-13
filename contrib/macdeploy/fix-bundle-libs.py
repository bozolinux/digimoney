#!/usr/bin/env python3
"""Copy libraries that macdeployqt missed into the app bundle.

macdeployqt does not follow @rpath references inside Homebrew libraries
(e.g. libbrotlidec -> @rpath/libbrotlicommon). This walks every Mach-O file
in the bundle, copies any missing @rpath/ or /opt/homebrew dependency into
Contents/Frameworks and rewrites the reference, until nothing is missing.
"""
import os, shutil, subprocess, sys

app = sys.argv[1]
fw = os.path.join(app, "Contents", "Frameworks")
search = ["/opt/homebrew/lib"]

def macho_files():
    for root, _, files in os.walk(app):
        for f in files:
            p = os.path.join(root, f)
            if os.path.islink(p):
                continue
            out = subprocess.run(["file", "-b", p], capture_output=True, text=True).stdout
            if "Mach-O" in out:
                yield p

def deps(p):
    out = subprocess.run(["otool", "-L", p], capture_output=True, text=True).stdout.splitlines()[1:]
    own = subprocess.run(["otool", "-D", p], capture_output=True, text=True).stdout.splitlines()[1:]
    own = own[0].strip() if own else None
    return [l.strip().split(" (")[0] for l in out if l.strip().split(" (")[0] != own]

def locate(name):
    for d in search:
        c = os.path.join(d, name)
        if os.path.exists(c):
            return os.path.realpath(c)
    return None

changed = True
while changed:
    changed = False
    for p in list(macho_files()):
        for d in deps(p):
            if d.startswith("@rpath/") and "/" not in d[len("@rpath/"):]:
                name = d[len("@rpath/"):]
            elif d.startswith("/opt/homebrew/"):
                name = os.path.basename(d)
            else:
                continue
            dest = os.path.join(fw, name)
            if not os.path.exists(dest):
                src = locate(name) if d.startswith("@rpath/") else os.path.realpath(d)
                if not src or not os.path.exists(src):
                    sys.exit(f"cannot find {d} needed by {p}")
                shutil.copy2(src, dest)
                os.chmod(dest, 0o755)
                subprocess.run(["install_name_tool", "-id", f"@executable_path/../Frameworks/{name}", dest],
                               check=True, capture_output=True)
                print(f"bundled {name}")
                changed = True
            if d.startswith("/opt/homebrew/"):
                subprocess.run(["install_name_tool", "-change", d, f"@executable_path/../Frameworks/{name}", p],
                               check=True, capture_output=True)
                changed = True

# Verify: every dependency of every Mach-O file must resolve inside the bundle
# (or to the system), using the same rules as dyld.
exe_dir = os.path.join(app, "Contents", "MacOS")

def rpaths(p):
    out = subprocess.run(["otool", "-l", p], capture_output=True, text=True).stdout.splitlines()
    r = []
    for i, l in enumerate(out):
        if "cmd LC_RPATH" in l:
            r.append(out[i + 2].split("path ")[1].split(" (offset")[0])
    return r

def expand(path, p):
    return path.replace("@executable_path", exe_dir).replace("@loader_path", os.path.dirname(p))

def resolve(d, p):
    if d.startswith("@rpath/"):
        cands = [os.path.join(expand(r, p), d[len("@rpath/"):]) for r in rpaths(p) + ["@executable_path/../Frameworks"]]
    elif d.startswith("@"):
        cands = [expand(d, p)]
    else:
        cands = [d]
    for c in cands:
        if os.path.exists(c) and os.path.realpath(c).startswith(os.path.realpath(app)):
            return os.path.realpath(c)
    return None

# Prune: remove Frameworks entries that neither the executable nor any
# plugin (plugins are loaded at runtime) can reach. macdeployqt bundles
# frameworks for plugins we delete afterwards (QML, Quick, ...).
roots = [os.path.realpath(f) for f in macho_files() if "/Contents/Frameworks/" not in f]
seen, todo = set(), list(roots)
while todo:
    f = todo.pop()
    if f in seen:
        continue
    seen.add(f)
    for d in deps(f):
        r = resolve(d, f)
        if r:
            todo.append(r)
for entry in sorted(os.listdir(fw)):
    full = os.path.realpath(os.path.join(fw, entry))
    if not any(x == full or x.startswith(full + os.sep) for x in seen):
        if os.path.isdir(full) and not os.path.islink(os.path.join(fw, entry)):
            shutil.rmtree(full)
        else:
            os.remove(os.path.join(fw, entry))
        print(f"pruned {entry}")

bad = []
for p in macho_files():
    for d in deps(p):
        if d.startswith("/usr/lib/") or d.startswith("/System/"):
            continue
        if d.startswith("@rpath/"):
            cands = [os.path.join(expand(r, p), d[len("@rpath/"):]) for r in rpaths(p) + ["@executable_path/../Frameworks"]]
        elif d.startswith("@"):
            cands = [expand(d, p)]
        else:
            cands = [d]
        if not any(os.path.exists(c) and os.path.realpath(c).startswith(os.path.realpath(app)) for c in cands):
            bad.append(f"{os.path.relpath(p, app)} -> {d}")
if bad:
    print("unresolved dependencies:\n  " + "\n  ".join(bad), file=sys.stderr)
    sys.exit(1)
print("all bundle dependencies resolve inside the app")
