# Updating to a newer MeshAgent

The patches are small and touch four upstream files. To move to a newer upstream commit:

1. **Check** (Linux, macOS or Git Bash):
   ```sh
   tools/prepare-source.sh /tmp/meshagent <new-commit>
   ```
   It checks out that commit and applies `patches/*.patch`. The weekly *Upstream check* workflow does the
   same against `master`.

2. **If a patch does not apply**, the script retries with `--reject`: fix the `*.rej` hunks by hand in
   `/tmp/meshagent`, delete the `.rej`/`.orig` files and rewrite the patches from that tree:
   ```sh
   tools/refresh-patches.sh /tmp/meshagent
   ```
   If upstream fixed something itself (for example the `ILibInet_pton` fallback), drop that part of the patch.

3. **Pin the new commit** in `upstream.json` (`meshagent.commit` and `meshagent.commitDate`) and push.
   The *Build* workflow compiles it and fails if any import is missing on Windows XP SP3.
   You can also build any commit without pinning it: *Actions → Build → Run workflow → meshagent_commit*.

4. **Check the MeshCentral core.** The core is not part of the agent: the server sends it, so a MeshCentral
   upgrade alone can break XP agents (that is how `RegisterPowerSettingNotification` showed up). Run:
   ```sh
   curl -fsSL -o /tmp/meshcore.js https://raw.githubusercontent.com/Ylianst/MeshCentral/master/agents/meshcore.js
   python3 tools/find-missing-apis.py --meshagent /tmp/meshagent --meshcore /tmp/meshcore.js
   ```
   For each API reported as *not covered*: if YY-Thunks implements it, add `ILibXP_FB(Name)` to
   `src/xpfallback.c`; otherwise add a stub returning "not supported" (`ILibXP_FB_AS`), or, if it is only used
   inside `try/catch` or by an optional feature, add it to `KNOWN_OPTIONAL` in the script.

5. **Test on a real XP SP3** (a VM is enough): install with `install-xp.bat /debug`, check that the device
   shows the Desktop, Terminal and Files tabs, and read `MeshAgent.log` for `Error Executing MeshCore` or
   `UncaughtException`.

6. **Release**: tag and push, e.g. `git tag v1.1.0 && git push origin v1.1.0`. The workflow publishes the
   release with the zip, the symbols and `SHA256SUMS.txt`.

## Updating YY-Thunks

Change `yythunks.version` and `yythunks.sha256` in `upstream.json` (SHA-256 of `YY-Thunks-Objs.zip` from the
YY-Thunks release). Re-test on XP: `src/xpfallback.c` takes the address of YY-Thunks functions, and a newer
YY-Thunks may emulate them differently (its `GetSystemFirmwareTable` crashed on XP and is stubbed for that
reason).

## Regenerating `tools/xp-sp3-exports.txt`

It lists the functions exported by the system DLLs of a Windows XP Professional SP3 installation (kernel32,
user32, advapi32, gdi32, ws2_32, iphlpapi, wtsapi32, shell32, ole32, crypt32, winhttp, dbghelp, setupapi,
...). Copy those DLLs from `C:\WINDOWS\system32` of an XP machine and list their export names; only the
names are stored in this repository.
