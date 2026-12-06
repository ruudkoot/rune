# Draft issue for smlnj/legacy

## `Posix.Process.waitpid_nh` reads an uninitialised status when `waitpid` returns zero

I reproduced this on 64-bit Linux with SML/NJ 110.99.9 and 2026.2. While a
forked child is still alive and waiting on a pipe, the parent's
`Posix.Process.waitpid_nh` should return `NONE`. It can instead raise
`OS.SysErr` with `unknown child status`.

With the attached `bug.sml` and `wait-status.c`, this command gives a
repeatable result. The helper sets the initial contents of the status slot
and calls libc's real `waitpid`. The pipe keeps the child from exiting until
after the call, so libc leaves the slot untouched.

```sh
cc -Wall -Wextra -Werror -shared -fPIC -o wait-status.so wait-status.c -ldl
WAITPID_INITIAL_STATUS=0xffff LD_PRELOAD="$PWD/wait-status.so" sml bug.sml
```

```text
waitpid_nh raised SysErr: unknown child status
```

Setting `WAITPID_INITIAL_STATUS=0` prints `waitpid_nh returned NONE`.

`_ml_P_Process_waitpid` decodes the output status for any nonnegative
return from libc. A zero return under `WNOHANG` means no status is
available. The attached `fix.diff` returns a tuple with PID zero without
reading the status slot. The SML wrapper already maps that PID to `NONE`.
After rebuilding the 110.99.9 runtime with the patch, the probe returned
`NONE` with `WAITPID_INITIAL_STATUS=0xffff`. [Legacy runtime](https://github.com/smlnj/legacy/blob/v110.99.9/base/runtime/c-libs/posix-process/waitpid.c#L20-L47) · [Development runtime](https://github.com/smlnj/smlnj/blob/main/runtime/c-libs/posix-process/waitpid.c#L20-L47)
