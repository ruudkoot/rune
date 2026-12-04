# SML/NJ `Posix.Process.waitpid_nh` can raise while the child is still running

**Class 1 of 4 — a runtime fault.** The C primitive decodes an
uninitialised wait status when the nonblocking wait finds no child ready.
Depending on the previous contents of that stack slot, `waitpid_nh`
returns `NONE` or raises `OS.SysErr` with `unknown child status`.

## Status

Reproduced on x86-64 Linux with SML/NJ 110.99.9 and 2026.2 and their own
Basis libraries. The patch was tested with a rebuilt 110.99.9 runtime.
The [upstream issue draft](upstream.md) is ready for filing.

## Reproducing the fault

[bug.sml](bug.sml) keeps the forked child alive in a pipe read until the
parent closes its end. The parent calls `Posix.Process.waitpid_nh` first,
then closes the pipe and reaps the child. The nonblocking wait is expected
to return `NONE`. [Standard ML Basis specification](https://smlfamily.github.io/Basis/posix-process.html#SIG:POSIX_PROCESS.waitpid_nh:VAL)

[wait-status.c](wait-status.c) makes the reproduction repeatable on Linux.
It sets the caller's status slot just before the real `waitpid` call with
`WNOHANG`. The child stays alive, so `waitpid` returns zero and leaves the
slot as supplied. A zero status word is the passing control. `0xffff`
represents a continued child in Linux's wait status encoding. The probe
uses `WNOHANG` alone.

```sh
cc -Wall -Wextra -Werror -shared -fPIC -o wait-status.so wait-status.c -ldl
WAITPID_INITIAL_STATUS=0 LD_PRELOAD="$PWD/wait-status.so" sml bug.sml
WAITPID_INITIAL_STATUS=0xffff LD_PRELOAD="$PWD/wait-status.so" sml bug.sml
```

On both releases, the program prints one of these lines, respectively.

```text
waitpid_nh returned NONE
waitpid_nh raised SysErr: unknown child status
```

## Cause and fix

`_ml_P_Process_waitpid` calls libc with a stack slot for `status`. It checks
for a negative result, then tests that slot with `WIFEXITED`, `WIFSIGNALED`
and `WIFSTOPPED`. When the call returns zero, none of those tests has a
status to decode. The SML layer already maps a returned PID of zero to
`NONE`. The C wrapper needs to return PID zero and dummy status fields
before trying the macros. [110.99.9 runtime](https://github.com/smlnj/legacy/blob/v110.99.9/base/runtime/c-libs/posix-process/waitpid.c#L20-L47) · [110.99.9 Basis wrapper](https://github.com/smlnj/legacy/blob/v110.99.9/system/Basis/Implementation/Posix/posix-process.sml#L100-L110)

[fix.diff](fix.diff) applies to the legacy runtime. I rebuilt it from the
110.99.9 sources with `make -f mk.amd64-linux` in `base/runtime/objs`.
With the installed 110.99.9 heap and the rebuilt executable, the `0xffff`
probe returned `NONE`. The patched runtime also passed all 38 checks in the
`xc1` `unix` suite with the injected status word and controlled child timing.

## What Rune's nightly saw

On 2026-12-03 the Ubuntu 24.04 nightly at `d375d8a7c` reported these five
checks in `matrix/xc1-smlnj-legacy/compare/unix`. `matrix/report` listed the
same failures as unexplained, accounting for the second failed runner
entry. [Failed job](https://github.com/ruudkoot/rune/actions/runs/47028270056/job/143986498684) · [Results artifact](https://github.com/ruudkoot/rune/actions/runs/47028270056/artifacts/15701912107)

```text
FAIL Unix.exit/status -- raised an exception, expected SOME W_EXITSTATUS 6
FAIL Unix.exit/flushes -- got "", expected "flushed"
FAIL Unix.exit/runs-atExit -- raised an exception, expected "ran"
FAIL OS.Process.exit/keeps-the-exit-code-of-a-command -- raised an exception, expected SOME W_EXITSTATUS 3
FAIL OS.Process.exit/signal-status-is-failure -- raised an exception
```

These status checks fork a child and poll with `PosixChild.waitBounded`.
In `xc1` the Rune Basis calls the host's `waitpid_nh` through
`tests/basis/host/rune-prim.sml`. If polling raises, the next two checks can
read the child's output file before the flush or look for the at-exit file
before it exists. Locally, supplying `0xffff` to the nonblocking wait and
pausing the first child just after opening its output file produced the
five lines above byte for byte. The CI artifact gives only the generic
exception message, so the original exception's identity is unknown.

The 2026-12-04 nightly passed the same test at the same Rune commit with
runner image `20261129.29.1` and the same host cache key. All 38 checks
passed in each of 20 local runs without fault injection. [Passing job](https://github.com/ruudkoot/rune/actions/runs/47258934879/job/144793257866)

`tests/basis/deviations.txt` marks the five checks `HOST-FLAKY` for
`xc1:smlnj-legacy@110.99.9`. The matrix still runs the checks and records
any failures in its explained deviations. In the focused matrix run with
fault injection, it reported 33 passing checks, five explained failures
matching the CI output, and zero unexplained failures.
