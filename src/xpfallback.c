/*
 * Windows XP: the JavaScript modules and the meshcore the server sends ask for Windows APIs by
 * name through _GenericMarshal.CreateMethod() (GetProcAddress). Several of them do not exist on
 * XP, and the core dies at startup with "CreateMethod Error: Method Name [X] Not Found"
 * (first one hit: RegisterPowerSettingNotification, from user-sessions.js).
 *
 * When GetProcAddress fails, ILibDuktape_GenericMarshal_CreateMethod() asks this table:
 *  - Functions YY-Thunks implements: taking their address here links YY-Thunks' version
 *    (which uses the real API when it exists and emulates it otherwise).
 *  - SHCreateMemStream: XP's shlwapi exports it, but only by ordinal 12.
 *  - Small stubs returning "not supported" for the ones nobody emulates.
 * List built by crossing every CreateMethod() name of modules/*.js and meshcore.js with the
 * exports of the XP SP3 system DLLs.
 */
#include <winsock2.h>
#include <windows.h>
#include <shellscalingapi.h>
#include <bcrypt.h>
#include <setupapi.h>
#include <devpropdef.h>
#include <string.h>

// netioapi.h only declares it for some targets; same signature (one pointer, __stdcall @4) so the
// linker resolves it to YY-Thunks' __imp__GetIfEntry2@4
__declspec(dllimport) DWORD WINAPI GetIfEntry2(void *Row);

static UINT WINAPI xp_EnumSystemFirmwareTables(DWORD sig, PVOID buf, DWORD size)
{
	UNREFERENCED_PARAMETER(sig); UNREFERENCED_PARAMETER(buf); UNREFERENCED_PARAMETER(size);
	SetLastError(ERROR_NOT_SUPPORTED);
	return 0;
}

// YY-Thunks' emulation (reads SMBIOS from \Device\PhysicalMemory) crashed the agent inside memcpy on
// XP SP3 (smbios.js). SMBIOS data is optional: report "not supported" instead.
static UINT WINAPI xp_GetSystemFirmwareTable(DWORD sig, DWORD id, PVOID buf, DWORD size)
{
	UNREFERENCED_PARAMETER(sig); UNREFERENCED_PARAMETER(id); UNREFERENCED_PARAMETER(buf); UNREFERENCED_PARAMETER(size);
	SetLastError(ERROR_NOT_SUPPORTED);
	return 0;
}

static BOOL WINAPI xp_SetupDiGetDevicePropertyKeys(HDEVINFO h, PSP_DEVINFO_DATA d, DEVPROPKEY *keys, DWORD count, PDWORD required, DWORD flags)
{
	UNREFERENCED_PARAMETER(h); UNREFERENCED_PARAMETER(d); UNREFERENCED_PARAMETER(keys);
	UNREFERENCED_PARAMETER(count); UNREFERENCED_PARAMETER(flags);
	if (required != NULL) { *required = 0; }
	SetLastError(ERROR_NOT_SUPPORTED);
	return FALSE;
}

// Resolved at run time: in C the address of an imported function is not a compile-time constant
#define ILibXP_FB(fn) if (strcmp(name, #fn) == 0) { return((void*)fn); }
#define ILibXP_FB_AS(api, fn) if (strcmp(name, api) == 0) { return((void*)fn); }

void* ILibXP_FallbackProc(void *module, const char *name)
{
	if (name == NULL || ((ULONG_PTR)name >> 16) == 0) { return(NULL); }	// ordinal lookups: nothing to add

	if (strcmp(name, "SHCreateMemStream") == 0 && module != NULL)
	{
		// notifybar-desktop.js (bar shown to the user during remote desktop): XP exports it only as ordinal 12
		return((void*)GetProcAddress((HMODULE)module, (LPCSTR)(ULONG_PTR)12));
	}

	// user32 (user-sessions.js): YY-Thunks pretends success, there are no power notifications on XP
	ILibXP_FB(RegisterPowerSettingNotification)
	ILibXP_FB(UnregisterPowerSettingNotification)
	// kernel32
	ILibXP_FB(QueryFullProcessImageNameW)
	ILibXP_FB(QueryFullProcessImageNameA)
	ILibXP_FB(GetThreadId)
	ILibXP_FB(CancelIoEx)
	ILibXP_FB(InitializeProcThreadAttributeList)
	ILibXP_FB(UpdateProcThreadAttribute)
	ILibXP_FB(DeleteProcThreadAttributeList)
	ILibXP_FB_AS("GetSystemFirmwareTable", xp_GetSystemFirmwareTable)
	ILibXP_FB_AS("EnumSystemFirmwareTables", xp_EnumSystemFirmwareTables)
	ILibXP_FB(GetTickCount64)
	// iphlpapi (meshcore 1.3.x: getDefaultRouteAddresses / link speeds)
	ILibXP_FB(GetIfEntry2)
	// shcore (DPI)
	ILibXP_FB(GetDpiForMonitor)
	// bcrypt
	ILibXP_FB(BCryptOpenAlgorithmProvider)
	ILibXP_FB(BCryptCloseAlgorithmProvider)
	ILibXP_FB(BCryptGenRandom)
	// setupapi (DeviceManager.js)
	ILibXP_FB(SetupDiGetDevicePropertyW)
	ILibXP_FB_AS("SetupDiGetDevicePropertyKeys", xp_SetupDiGetDevicePropertyKeys)
	return(NULL);
}
