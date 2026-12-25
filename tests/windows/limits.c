/* limits.c: starts a program that may use a part of the machine, for
   tests/runner/windowschecks.sml (windows/limits). limits.exe LIMIT PROGRAM
   ARGS... runs the program with its own standard streams, its limit and
   everything it starts under it, and exits as it does. LIMIT is mask:HEX, an
   affinity mask, or rate:N, a job that has N hundredths of a percent of the
   machine's time and no more. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fail(const char *what) {
    fprintf(stderr, "limits: %s (%lu)\n", what, (unsigned long)GetLastError());
    return 125;
}

int main(int argc, char **argv) {
    char line[8192];
    size_t n = 0;
    HANDLE job = NULL;
    STARTUPINFOA start;
    PROCESS_INFORMATION child;
    DWORD status;
    if (argc < 3) { fputs("usage: limits.exe mask:HEX|rate:N PROGRAM ARGS...\n", stderr); return 125; }
    for (int i = 2; i < argc; i++) {
        int k = snprintf(line + n, sizeof line - n, "%s\"%s\"", i > 2 ? " " : "", argv[i]);
        if (k < 0 || (size_t)k >= sizeof line - n) { fputs("limits: too long a command\n", stderr); return 125; }
        n += (size_t)k;
    }
    if (strncmp(argv[1], "mask:", 5) == 0) {
        if (!SetProcessAffinityMask(GetCurrentProcess(), (DWORD_PTR)strtoull(argv[1] + 5, NULL, 16))) return fail("the mask");
    } else if (strncmp(argv[1], "rate:", 5) == 0) {
        JOBOBJECT_CPU_RATE_CONTROL_INFORMATION rate;
        memset(&rate, 0, sizeof rate);
        rate.ControlFlags = JOB_OBJECT_CPU_RATE_CONTROL_ENABLE | JOB_OBJECT_CPU_RATE_CONTROL_HARD_CAP;
        rate.CpuRate = (DWORD)strtoul(argv[1] + 5, NULL, 10);
        job = CreateJobObjectA(NULL, NULL);
        if (!job || !SetInformationJobObject(job, JobObjectCpuRateControlInformation, &rate, sizeof rate)) return fail("the job's rate");
    } else { fputs("limits: mask:HEX or rate:N\n", stderr); return 125; }
    memset(&start, 0, sizeof start);
    start.cb = sizeof start;
    if (!CreateProcessA(NULL, line, NULL, NULL, TRUE, CREATE_SUSPENDED, NULL, NULL, &start, &child)) return fail(argv[2]);
    if (job && !AssignProcessToJobObject(job, child.hProcess)) {
        TerminateProcess(child.hProcess, 125);
        return fail("the job");
    }
    ResumeThread(child.hThread);
    WaitForSingleObject(child.hProcess, INFINITE);
    return GetExitCodeProcess(child.hProcess, &status) ? (int)status : fail("the exit status");
}
