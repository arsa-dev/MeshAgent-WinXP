# MeshAgent for Windows XP

Unofficial build of the [MeshCentral](https://github.com/Ylianst/MeshCentral) agent
([MeshAgent](https://github.com/Ylianst/MeshAgent)) that runs on **Windows XP SP3 (32-bit)**.

The official agent no longer starts on Windows XP or Server 2003: it has been built since 2022 with
toolchains that dropped XP, and the maintainers do not support it
([#18](https://github.com/Ylianst/MeshCentral/issues/18), [#6694](https://github.com/Ylianst/MeshCentral/issues/6694)).
This repository keeps a small set of patches on top of the upstream source, builds it in GitHub Actions
and publishes the result in [Releases](../../releases).

> **Not affiliated with the MeshCentral project.** Windows XP has had no security updates since 2014 and
> this agent uses OpenSSL 1.1.1 (end of life, as in the official agent). Keep XP machines isolated and only
> allow outbound HTTPS to your MeshCentral server. Use at your own risk.

## Status

Tested on Windows XP Professional SP3 (x86) against a MeshCentral 1.3.1 server:

| Feature | Status |
|---|---|
| Connects, runs the MeshCentral core (full capabilities) | ✅ |
| Remote desktop (Desktop tab) | ✅ (since v1.1.0 also on 256-color screens, e.g. no graphics driver) |
| File transfer | ✅ (upload tested) |
| Run commands (`cmd`) | ✅ |
| Install / update / uninstall with `install-xp.bat` | ✅ |
| Terminal tab | not tested |
| PowerShell | ❌ XP has none: use `cmd` |
| Automatic agent updates | ❌ disabled on purpose (see below) |
| Hardware details from SMBIOS | ❌ not available |

Only the Windows service build for x86 (`MeshService.exe`, agent type 3) is produced. Windows XP x64 and
Server 2003 have not been tried.

## Install

1. Download `MeshAgent-WinXP-<version>.zip` from [Releases](../../releases) and unzip it on the XP machine.
2. In MeshCentral, open the device group, choose **Add Agent** and download the **settings file (`.msh`)**
   of that group. Put it in the same folder (any name ending in `.msh`).
3. Run **`install-xp.bat` as Administrator**. It:
   - runs `xpcheck.exe` first: it checks that every function the agent imports exists on that machine and
     installs nothing if one is missing;
   - copies the agent to `%ProgramFiles%\Mesh Agent\MeshAgent.exe` (+ `MeshAgent.msh`);
   - creates or updates the `Mesh Agent` service (LocalSystem, automatic start, restart on failure),
     starts it and checks that it is running. When updating, it first makes sure that the old agent is really
     gone, and ends its process if it hangs while stopping.

The device appears in MeshCentral within 1–2 minutes. Other options:

```bat
install-xp.bat /debug       :: same, and the agent writes MeshAgent.log next to MeshAgent.exe
install-xp.bat /uninstall   :: removes the service and the folder
```

After `/uninstall` the agent identity (`MeshAgent.db`) is deleted, so a reinstall shows up as a new device.
`MeshAgent.exe -fullinstall` (the agent's own installer) has not been tested on XP: use the script.

Running commands remotely: XP has no PowerShell, so use `cmd` (for example `meshctrl runcommand` **without**
`--powershell`).

## Known issues

- On a brand new install the agent may exit once shortly after its first connection (crash in `memmove` while
  starting the MeshCentral core). The service restarts by itself after one minute. Seen with v1.0.0.
- The agent was once seen not answering commands for about three minutes during a recursive `findstr` over
  `C:\`; it recovered by itself. Cause unknown.

## Differences from the official agent

- **No automatic updates.** The agent reports a null hash, so the server never replaces it with the official
  binary (which would not start on XP). Updating means installing a newer release of this repository.
- **Agent certificates live in the agent database**, not in the Windows certificate store (it needs CNG,
  which XP lacks).
- Windows APIs that XP lacks are emulated or reported as "not supported" (see below).

## How it works

| Piece | Choice |
|---|---|
| Source | `Ylianst/MeshAgent` at the commit pinned in [`upstream.json`](upstream.json) |
| Compiler | Visual Studio 2022, toolset v143, Windows 10/11 SDK |
| Vista+ APIs | [YY-Thunks](https://github.com/Chuyu-Team/YY-Thunks) (`YY_Thunks_for_WinXP.obj`, linked before `kernel32.lib`) |
| PE header | `/SUBSYSTEM:CONSOLE,5.01`; without it the XP loader refuses the file |
| OpenSSL | the static OpenSSL 1.1.1 libraries shipped in the MeshAgent repository |
| MSBuild settings | [`build/xp.props`](build/xp.props), injected with `ForceImportAfterCppTargets`: the upstream project is not edited |

### Patches (`patches/`, code enabled by `MESHAGENT_XP` unless noted)

1. **`0001-ILibParsers-winxp.patch`**
   - `ILibInet_pton()` *(upstream bug, not guarded)*: the IPv4 fallback used when `inet_pton` is missing
     (XP) ignored the `sscanf` result and returned "valid IP" for any host **name**, built from uninitialized
     memory. The agent connected to a garbage address and never resolved the server name.
   - `ILibGetUptime()`: real `GetTickCount64` when present, otherwise `GetTickCount()` extended to 64 bits
     (a 32-bit tick count wraps every 49.7 days and would break every timer).
   - Crash handler: also logs `Eip` and the stack values pointing into the agent code. XP's `dbghelp` cannot
     walk the stack; resolve the addresses with the `.map` file from the `-symbols.zip` of the release
     (XP has no ASLR, so the program always loads at `0x00400000`).
   - `ILibChain_Continue()` and `ILibGetTimeStamp()` *(not guarded)*: timeouts are measured with the uptime, not
     the wall clock, so setting the clock back cannot leave the agent waiting (dead CMOS batteries are common).
2. **`0002-ScriptContainer-winxp.patch`**: `os.networkInterfaces()` reads `IP_ADAPTER_*` fields that only
   exist in the Vista layout (`FirstGatewayAddress`, `OnLinkPrefixLength`); XP returns shorter structures.
   Checks `Length`, retries without `GAA_FLAG_INCLUDE_GATEWAYS` and computes the netmask itself
   (`ConvertLengthToIpv4Mask` is Vista+). `os.uptime()` falls back to `GetTickCount`.
3. **`0003-agentcore-winxp.patch`**: `disableUpdate` and `noCertStore` always on (see above); core load
   errors and uncaught core exceptions are also written to `MeshAgent.log` (as a service, stdout is lost).
4. **`0004-GenericMarshal-winxp-fallback.patch`** + [`src/xpfallback.c`](src/xpfallback.c): the agent's
   JavaScript and the core sent by the server ask for Windows APIs by name (`_GenericMarshal.CreateMethod`).
   When `GetProcAddress` fails, the YY-Thunks implementation (or a "not supported" stub) is used. Without
   this, the MeshCentral 1.3.x core dies on XP with `CreateMethod Error: Method Name
   [RegisterPowerSettingNotification] Not Found` and the agent stays online with no desktop, terminal or
   files (`caps 24` in MeshCentral). `SHCreateMemStream` is resolved by ordinal 12 (XP's shlwapi exports it
   only that way). `GetSystemFirmwareTable` is a stub: YY-Thunks' emulation crashed in `memcpy` on XP.
5. **`0005-kvm-input-low-color-depth.patch`** and **`0006-kvm-tile-low-color-depth.patch`** *(upstream bug, not
   guarded)*: on a 4/8/16 bpp screen (e.g. no graphics driver) `GetDIBits()` writes a color table or masks past
   the end of a `BITMAPINFO` on the stack; the desktop process died in `KVM_GetCursorHash` with `c0000409` and
   the remote desktop stayed black. The capture is also converted to 32 bpp.
6. **`0007-WebRTC-monotonic-time.patch`** *(not guarded)*: consent freshness and TURN refresh use the uptime.
7. **`0008-Crypto-fixed-cert-validity.patch`**: agent certificates are valid from 2000 to 2049 whatever the
   clock says when they are created.
8. **`0009-ProcessPipe-unique-pipe-name.patch`** *(upstream bug, not guarded)*: pipe names were only the object
   address, which is reused after a free. If a detached process still held the old pipe, the next command got
   `ERROR_PIPE_BUSY` and the agent exited (`ILibProcessPipe.c (254,231)`). A process-wide serial is added.

`src/xpcheck.c` builds `xpcheck.exe`, shipped with every release.

## Building

**GitHub Actions** ([`.github/workflows/build.yml`](.github/workflows/build.yml)) on `windows-2022`: every
push builds and uploads an artifact; a `v*` tag publishes a release. The build fails if any import of the
agent is missing from the Windows XP SP3 system DLLs ([`tools/xp-sp3-exports.txt`](tools/xp-sp3-exports.txt),
export names taken from a real XP SP3 installation; GDI+ is accepted because XP keeps it in WinSxS).

**Locally** on Windows 10/11 with Visual Studio 2022 or its Build Tools ("MSVC v143 x86/x64" and a Windows
SDK) and Git, from a path without spaces:

```bat
powershell -ExecutionPolicy Bypass -File build\build.ps1 -OutDir dist
```

Output in `dist\`: `meshagent-xp32.exe`, `xpcheck.exe`, `install-xp.bat`, `.pdb`, `.map`, `SHA256SUMS.txt`.

## Keeping up with upstream

See [UPDATING.md](UPDATING.md). A weekly workflow ([`upstream-check.yml`](.github/workflows/upstream-check.yml))
checks that the patches still apply to the latest MeshAgent and that the latest MeshCentral core does not ask
for XP-missing APIs that `src/xpfallback.c` does not cover.

## Troubleshooting

- **The device never appears**: run `install-xp.bat /debug` and read `MeshAgent.log`. "Network Timeout"
  with no request reaching your server means connectivity, DNS or a proxy.
- **Online but no Desktop/Terminal/Files**: the core is not running. `MeshAgent.log` shows
  `Error Executing MeshCore: ...` or `UncaughtException: ...`; usually a Windows API to add to
  `src/xpfallback.c` (run `tools/find-missing-apis.py`).
- **`FATAL EXCEPTION @ [FuncAddr: ...]`** in the log: resolve the `XP: Eip=... stack: ...` addresses with
  the `.map` file of the same release.

## License

The patches and the files in this repository are licensed under the Apache License 2.0, like MeshAgent.
See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for the components included in
the binaries.
