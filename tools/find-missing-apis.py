#!/usr/bin/env python3
"""
Lists the Windows APIs that the agent's JavaScript asks for by name (_GenericMarshal CreateMethod) and
that Windows XP SP3 does not export.

On XP, GetProcAddress fails for those and CreateMethod throws: if that happens outside a try/catch while
the MeshCentral core starts, the core dies and the agent stays connected but without desktop, terminal or
files (MeshCentral shows it with "caps 24"). src/xpfallback.c supplies implementations for the ones we know.

Sources scanned: <meshagent>/modules/*.js (embedded in the agent) and the MeshCentral core
(MeshCentral/agents/meshcore.js), which the server sends at connection time.

Exit code 1 when an API is missing on XP, not covered by src/xpfallback.c and not in KNOWN_OPTIONAL.

usage: find-missing-apis.py --meshagent <MeshAgent checkout> [--meshcore meshcore.js ...] [--summary file.md]
"""
import argparse
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)

# Missing on XP but known to be harmless: only used inside try/catch or by features that are optional on
# XP, or only on x64. Re-check this list when it is reported as "optional" and something stops working.
KNOWN_OPTIONAL = {
    'ClosePseudoConsole': 'win-virtual-terminal (Windows 10 ConPTY terminal); XP uses the classic one',
    'CreatePseudoConsole': 'win-virtual-terminal (Windows 10 ConPTY terminal)',
    'ResizePseudoConsole': 'win-virtual-terminal (Windows 10 ConPTY terminal)',
    'NCryptFreeObject': 'certificate store path, disabled on XP (noCertStore)',
    'NCryptOpenStorageProvider': 'certificate store path, disabled on XP (noCertStore)',
    'SetClassLongPtrA': 'x64 only; x86 maps it to SetClassLongA (win-message-pump.js)',
    'SetWindowLongPtrA': 'x64 only; x86 maps it to SetWindowLongA (win-message-pump.js)',
    'ExternalDispatchSink': 'internal name, not a Windows API',
}
CREATE_METHOD = re.compile(r"""CreateMethod\(\s*(?:\{[^}]*?method\s*:\s*)?['"]([A-Za-z_][A-Za-z0-9_]*)['"]""")


def is_windows_api(name):
    if re.match(r'^[a-z_]', name):           # libc / POSIX (close, execv...)
        return False
    if re.match(r'^X[A-Z]|^Xutf8|^XFixes', name):  # X11 (Linux desktop)
        return False
    if name.startswith('Gdip'):              # GDI+ lives in WinSxS on XP: exists, just not in system32
        return False
    if name.startswith(('Wlan', 'Wsc')):     # wifi-scanner / security center: optional, wrapped in try/catch
        return False
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--meshagent', required=True, help='MeshAgent source checkout (modules/*.js)')
    ap.add_argument('--meshcore', action='append', default=[], help='MeshCentral agents/meshcore.js (repeatable)')
    ap.add_argument('--exports', default=os.path.join(HERE, 'xp-sp3-exports.txt'))
    ap.add_argument('--fallback', default=os.path.join(REPO, 'src', 'xpfallback.c'))
    ap.add_argument('--summary', help='append a Markdown report to this file')
    a = ap.parse_args()

    xp = {l.strip() for l in open(a.exports, encoding='latin-1') if l.strip()}
    fb = open(a.fallback, encoding='utf-8').read()
    covered = set(re.findall(r'ILibXP_FB\((\w+)\)', fb)) | set(re.findall(r'ILibXP_FB_AS\("(\w+)"', fb))
    covered |= set(re.findall(r'strcmp\(name, "(\w+)"\) == 0', fb))

    used = {}
    files = sorted(glob.glob(os.path.join(a.meshagent, 'modules', '*.js'))) + a.meshcore
    for f in files:
        for n in CREATE_METHOD.findall(open(f, encoding='utf-8', errors='replace').read()):
            used.setdefault(n, set()).add(os.path.basename(f))

    missing = sorted(n for n in used if n not in xp and is_windows_api(n))
    uncovered = [n for n in missing if n not in covered and n not in KNOWN_OPTIONAL]
    optional = [n for n in missing if n not in covered and n in KNOWN_OPTIONAL]
    ok = [n for n in missing if n in covered]

    lines = ['### Windows APIs used by JavaScript and missing on XP SP3',
             f'- Scanned {len(files)} files, {len(used)} distinct CreateMethod names, {len(missing)} missing on XP.',
             f'- Covered by src/xpfallback.c ({len(ok)}): ' + (', '.join(f'`{n}`' for n in ok) or '-'),
             f'- Known optional ({len(optional)}): ' + (', '.join(f'`{n}`' for n in optional) or '-')]
    if uncovered:
        lines.append(f'- ❌ **Not covered ({len(uncovered)})** - add them to src/xpfallback.c or KNOWN_OPTIONAL:')
        lines += [f'  - `{n}` (used in {", ".join(sorted(used[n]))})' for n in uncovered]
    else:
        lines.append('- ✅ Nothing uncovered.')
    report = '\n'.join(lines)
    print(report)
    if a.summary:
        with open(a.summary, 'a', encoding='utf-8') as s:
            s.write(report + '\n')
    return 1 if uncovered else 0


if __name__ == '__main__':
    sys.exit(main())
