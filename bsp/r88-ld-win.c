/* r88-ld.exe: a native launcher for bsp/r88-ld (a Python script), so
   that a native Windows r88-elf-gcc can run it. Installed in
   <sysroot>/bin, it runs  python <sysroot>/lib/bsp/r88-ld ARGS...
   Python is %R88_PYTHON%, or python.exe on PATH. */
#include <windows.h>
#include <stdio.h>
#include <wchar.h>
#include <stdlib.h>

static void append(wchar_t **buf, size_t *len, size_t *cap, const wchar_t *s, size_t n)
{
	while (*len + n + 1 > *cap) {
		*cap = *cap ? *cap * 2 : 1024;
		*buf = realloc(*buf, *cap * sizeof(wchar_t));
	}
	wmemcpy(*buf + *len, s, n);
	*len += n;
	(*buf)[*len] = 0;
}

/* Quote one argument by the MSVC runtime's rules */
static void append_arg(wchar_t **buf, size_t *len, size_t *cap, const wchar_t *a)
{
	if (*len)
		append(buf, len, cap, L" ", 1);
	if (*a && !wcspbrk(a, L" \t\n\v\"")) {
		append(buf, len, cap, a, wcslen(a));
		return;
	}
	append(buf, len, cap, L"\"", 1);
	for (const wchar_t *p = a;; p++) {
		size_t bs = 0;
		while (*p == L'\\') {
			p++;
			bs++;
		}
		if (!*p) {
			for (size_t i = 0; i < bs * 2; i++)
				append(buf, len, cap, L"\\", 1);
			break;
		}
		if (*p == L'"') {
			for (size_t i = 0; i < bs * 2 + 1; i++)
				append(buf, len, cap, L"\\", 1);
		} else {
			for (size_t i = 0; i < bs; i++)
				append(buf, len, cap, L"\\", 1);
		}
		append(buf, len, cap, p, 1);
	}
	append(buf, len, cap, L"\"", 1);
}

int wmain(int argc, wchar_t **argv)
{
	wchar_t self[MAX_PATH], script[MAX_PATH], python[MAX_PATH];
	wchar_t *cmd = NULL, *slash;
	size_t len = 0, cap = 0;
	STARTUPINFOW si = {sizeof si};
	PROCESS_INFORMATION pi;
	DWORD rc;

	GetModuleFileNameW(NULL, self, MAX_PATH);
	slash = wcsrchr(self, L'\\');
	if (slash)
		*slash = 0;
	_snwprintf(script, MAX_PATH, L"%ls\\..\\lib\\bsp\\r88-ld", self);
	if (!GetEnvironmentVariableW(L"R88_PYTHON", python, MAX_PATH)
	    && !SearchPathW(NULL, L"python.exe", NULL, MAX_PATH, python, NULL)) {
		fputws(L"r88-ld: can't find python.exe (set R88_PYTHON)\n", stderr);
		return 1;
	}
	append_arg(&cmd, &len, &cap, python);
	append_arg(&cmd, &len, &cap, script);
	for (int i = 1; i < argc; i++)
		append_arg(&cmd, &len, &cap, argv[i]);
	if (!CreateProcessW(python, cmd, NULL, NULL, TRUE, 0, NULL, NULL, &si, &pi)) {
		fwprintf(stderr, L"r88-ld: can't run %ls\n", python);
		return 1;
	}
	WaitForSingleObject(pi.hProcess, INFINITE);
	GetExitCodeProcess(pi.hProcess, &rc);
	return (int)rc;
}
