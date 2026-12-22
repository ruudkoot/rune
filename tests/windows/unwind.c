/* unwind.c: how Windows' own unwinder walks the stack of a native
   executable (rune --native=x86_64-windows), for tests/runner/windowschecks.sml
   (windows/exe/unwind). unwind.exe RVA N PROGRAM ARGS... runs the program
   as its debugger, stops it the N-th time it reaches the code at RVA (a
   hexadecimal distance from the image's base) and writes a line for each
   frame, the innermost first: the distance of the code it is at from the
   image's base, or @ and the name of the DLL. The program then ends. */
#include <windows.h>
#include <dbghelp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fail(const char *what) {
    fprintf(stderr, "unwind: %s (%lu)\n", what, (unsigned long)GetLastError());
    return 1;
}
static int put(HANDLE process, void *at, unsigned char byte, unsigned char *old) {
    SIZE_T n;
    if (old && !ReadProcessMemory(process, at, old, 1, &n)) return 0;
    if (!WriteProcessMemory(process, at, &byte, 1, &n)) return 0;
    return FlushInstructionCache(process, at, 1);
}
static void walk(HANDLE process, HANDLE thread, CONTEXT *context, DWORD64 base, DWORD64 size) {
    STACKFRAME64 frame;
    memset(&frame, 0, sizeof frame);
    frame.AddrPC.Offset = context->Rip; frame.AddrPC.Mode = AddrModeFlat;
    frame.AddrFrame.Offset = context->Rbp; frame.AddrFrame.Mode = AddrModeFlat;
    frame.AddrStack.Offset = context->Rsp; frame.AddrStack.Mode = AddrModeFlat;
    for (int i = 0; i < 64; i++) {
        if (!StackWalk64(IMAGE_FILE_MACHINE_AMD64, process, thread, &frame, context, NULL, SymFunctionTableAccess64, SymGetModuleBase64, NULL)
            || frame.AddrPC.Offset == 0) break;
        DWORD64 pc = frame.AddrPC.Offset;
        IMAGEHLP_MODULE64 module;
        module.SizeOfStruct = sizeof module;
        if (pc >= base && pc < base + size) printf("%llx\n", (unsigned long long)(pc - base));
        else if (SymGetModuleInfo64(process, pc, &module)) printf("@%s\n", module.ModuleName);
        else printf("?\n");
    }
}

int main(int argc, char **argv) {
    if (argc < 4) { fprintf(stderr, "usage: unwind RVA N PROGRAM ARGS...\n"); return 2; }
    DWORD64 rva = strtoull(argv[1], NULL, 16);
    int left = atoi(argv[2]);
    char line[4096] = "";
    for (int i = 3; i < argc; i++) {
        if (strlen(line) + strlen(argv[i]) + 4 > sizeof line) return fail("a command line too long");
        strcat(line, "\""); strcat(line, argv[i]); strcat(line, "\" ");
    }
    STARTUPINFOA si;
    PROCESS_INFORMATION pi;
    memset(&si, 0, sizeof si);
    si.cb = sizeof si;
    if (!CreateProcessA(argv[3], line, NULL, NULL, FALSE, DEBUG_ONLY_THIS_PROCESS, NULL, NULL, &si, &pi)) return fail("the program does not start");
    DWORD64 base = 0, size = 0;
    unsigned char old = 0;
    int begun = 0, stepping = 0, done = 1;
    for (;;) {
        DEBUG_EVENT event;
        if (!WaitForDebugEvent(&event, 60000)) { TerminateProcess(pi.hProcess, 1); return fail("no event"); }
        DWORD how = DBG_CONTINUE;
        if (event.dwDebugEventCode == CREATE_PROCESS_DEBUG_EVENT) {
            base = (DWORD64)(uintptr_t)event.u.CreateProcessInfo.lpBaseOfImage;
            if (event.u.CreateProcessInfo.hFile) CloseHandle(event.u.CreateProcessInfo.hFile);
        } else if (event.dwDebugEventCode == LOAD_DLL_DEBUG_EVENT) {
            if (event.u.LoadDll.hFile) CloseHandle(event.u.LoadDll.hFile);
        } else if (event.dwDebugEventCode == EXIT_PROCESS_DEBUG_EVENT) {
            ContinueDebugEvent(event.dwProcessId, event.dwThreadId, DBG_CONTINUE);
            break;
        } else if (event.dwDebugEventCode == EXCEPTION_DEBUG_EVENT) {
            DWORD code = event.u.Exception.ExceptionRecord.ExceptionCode;
            void *at = (void *)(uintptr_t)(base + rva);
            if (code == EXCEPTION_BREAKPOINT && !begun) {
                /* Windows' own, once the DLLs are in */
                begun = 1;
                if (!put(pi.hProcess, at, 0xCC, &old)) return fail("no such address");
            } else if (code == EXCEPTION_BREAKPOINT && event.u.Exception.ExceptionRecord.ExceptionAddress == at) {
                CONTEXT context;
                HANDLE thread = OpenThread(THREAD_ALL_ACCESS, FALSE, event.dwThreadId);
                context.ContextFlags = CONTEXT_FULL;
                if (!thread || !GetThreadContext(thread, &context)) return fail("no context");
                context.Rip = base + rva;
                put(pi.hProcess, at, old, NULL);
                if (--left <= 0) {
                    IMAGE_DOS_HEADER dos; IMAGE_NT_HEADERS64 nt; SIZE_T n;
                    if (!ReadProcessMemory(pi.hProcess, (void *)(uintptr_t)base, &dos, sizeof dos, &n)
                        || !ReadProcessMemory(pi.hProcess, (void *)(uintptr_t)(base + (DWORD64)dos.e_lfanew), &nt, sizeof nt, &n)) return fail("no headers");
                    size = nt.OptionalHeader.SizeOfImage;
                    if (!SymInitialize(pi.hProcess, NULL, TRUE)) return fail("SymInitialize");
                    walk(pi.hProcess, thread, &context, base, size);
                    done = 0;
                    TerminateProcess(pi.hProcess, 0);
                } else {
                    context.EFlags |= 0x100;
                    SetThreadContext(thread, &context);
                    stepping = 1;
                }
                CloseHandle(thread);
            } else if (code == EXCEPTION_SINGLE_STEP && stepping) {
                stepping = 0;
                put(pi.hProcess, at, 0xCC, NULL);
            } else how = DBG_EXCEPTION_NOT_HANDLED;
        }
        ContinueDebugEvent(event.dwProcessId, event.dwThreadId, how);
    }
    if (done) fprintf(stderr, "unwind: the program ended before it was there\n");
    return done;
}
