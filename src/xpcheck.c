/*
 * xpcheck: lists the imports of an executable that do NOT exist on the Windows it runs on.
 * Run it on the target machine before installing:  xpcheck.exe meshagent-xp32.exe
 *
 * Maps the image without resolving its imports (DONT_RESOLVE_DLL_REFERENCES) and checks every
 * imported function (normal and delay-loaded) with LoadLibrary + GetProcAddress.
 * Exit code: 0 = every normal import exists; 1 = something is missing; 2 = error.
 * Missing delay-loaded imports are listed but do not count: they only fail if they are used.
 */
#include <windows.h>
#include <stdio.h>

#define RVA(base, rva) ((BYTE*)(base) + (rva))

static int check_thunks(BYTE *base, const char *dll, PIMAGE_THUNK_DATA names, const char *kind, int *total)
{
	int missing = 0;
	HMODULE h = LoadLibraryA(dll);
	if (h == NULL)
	{
		printf("MISSING DLL %-8s %s (error %lu)\n", kind, dll, GetLastError());
	}
	for (; names->u1.AddressOfData != 0; ++names)
	{
		FARPROC p = NULL;
		char label[300];
		++(*total);
		if (IMAGE_SNAP_BY_ORDINAL(names->u1.Ordinal))
		{
			WORD ord = (WORD)IMAGE_ORDINAL(names->u1.Ordinal);
			_snprintf_s(label, sizeof(label), _TRUNCATE, "#%u", ord);
			if (h != NULL) { p = GetProcAddress(h, (LPCSTR)(ULONG_PTR)ord); }
		}
		else
		{
			PIMAGE_IMPORT_BY_NAME ibn = (PIMAGE_IMPORT_BY_NAME)RVA(base, names->u1.AddressOfData);
			_snprintf_s(label, sizeof(label), _TRUNCATE, "%s", (char*)ibn->Name);
			if (h != NULL) { p = GetProcAddress(h, (LPCSTR)ibn->Name); }
		}
		if (p == NULL)
		{
			printf("MISSING     %-8s %s!%s\n", kind, dll, label);
			++missing;
		}
	}
	return(missing);
}

int main(int argc, char **argv)
{
	BYTE *base;
	PIMAGE_DOS_HEADER dos;
	PIMAGE_NT_HEADERS nt;
	IMAGE_DATA_DIRECTORY dir;
	int total = 0, missingNormal = 0, missingDelay = 0;
	OSVERSIONINFOA osv;

	if (argc != 2) { printf("usage: xpcheck.exe program.exe\n"); return(2); }

	ZeroMemory(&osv, sizeof(osv)); osv.dwOSVersionInfoSize = sizeof(osv);
#pragma warning(suppress: 4996)
	GetVersionExA(&osv);
	printf("Windows %lu.%lu build %lu %s\n", osv.dwMajorVersion, osv.dwMinorVersion, osv.dwBuildNumber, osv.szCSDVersion);

	base = (BYTE*)LoadLibraryExA(argv[1], NULL, DONT_RESOLVE_DLL_REFERENCES);
	if (base == NULL) { printf("Cannot map %s (error %lu)\n", argv[1], GetLastError()); return(2); }
	base = (BYTE*)((ULONG_PTR)base & ~(ULONG_PTR)3); // in case the loader tags the handle as a datafile
	dos = (PIMAGE_DOS_HEADER)base;
	nt = (PIMAGE_NT_HEADERS)RVA(base, dos->e_lfanew);
	if (dos->e_magic != IMAGE_DOS_SIGNATURE || nt->Signature != IMAGE_NT_SIGNATURE) { printf("Not a valid PE file\n"); return(2); }
	printf("Subsystem %u, minimum version %u.%02u\n", nt->OptionalHeader.Subsystem,
		nt->OptionalHeader.MajorSubsystemVersion, nt->OptionalHeader.MinorSubsystemVersion);

	dir = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
	if (dir.VirtualAddress != 0)
	{
		PIMAGE_IMPORT_DESCRIPTOR d = (PIMAGE_IMPORT_DESCRIPTOR)RVA(base, dir.VirtualAddress);
		for (; d->Name != 0; ++d)
		{
			DWORD namesRva = d->OriginalFirstThunk != 0 ? d->OriginalFirstThunk : d->FirstThunk;
			missingNormal += check_thunks(base, (char*)RVA(base, d->Name), (PIMAGE_THUNK_DATA)RVA(base, namesRva), "normal", &total);
		}
	}

	dir = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT];
	if (dir.VirtualAddress != 0)
	{
		PIMAGE_DELAYLOAD_DESCRIPTOR d = (PIMAGE_DELAYLOAD_DESCRIPTOR)RVA(base, dir.VirtualAddress);
		for (; d->DllNameRVA != 0; ++d)
		{
			missingDelay += check_thunks(base, (char*)RVA(base, d->DllNameRVA), (PIMAGE_THUNK_DATA)RVA(base, d->ImportNameTableRVA), "delay", &total);
		}
	}

	printf("Imports checked: %d. Missing: %d normal, %d delay-loaded.\n", total, missingNormal, missingDelay);
	printf(missingNormal == 0 ? "RESULT: OK, this Windows can load the program\n" : "RESULT: it will NOT start on this Windows\n");
	return(missingNormal == 0 ? 0 : 1);
}
