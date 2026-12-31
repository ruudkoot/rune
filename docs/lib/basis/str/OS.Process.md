# structure OS.Process

[The Standard ML Basis Library](../README.md) &rsaquo; The operating system &rsaquo; [Structures](../structures.md) &rsaquo; **OS.Process**

|  |  |
| --- | --- |
| Signature | [`OS_PROCESS`](../sig/OS_PROCESS.md) |
| Status | required |
| Members | 10 |
| Tests | 40 checks |
| Source | [lib/basis/os.sml](../../../../lib/basis/os.sml) |

## Synopsis

```sml
structure OS.Process : OS_PROCESS
```

OS.Process: the status a program ends with, running a command, the
environment, and ending the program.

## Members

What each means is on [`OS_PROCESS`](../sig/OS_PROCESS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`status`](../sig/OS_PROCESS.md#type-status) | `RuneStatus.status` |
| val | [`atExit`](../sig/OS_PROCESS.md#val-atexit) | `(unit -> unit) -> unit` |
| val | [`exit`](../sig/OS_PROCESS.md#val-exit) | `RuneStatus.status -> 'a` |
| val | [`failure`](../sig/OS_PROCESS.md#val-failure) | `RuneStatus.status` |
| val | [`getEnv`](../sig/OS_PROCESS.md#val-getenv) | `string -> string option` |
| val | [`isSuccess`](../sig/OS_PROCESS.md#val-issuccess) | `RuneStatus.status -> bool` |
| val | [`sleep`](../sig/OS_PROCESS.md#val-sleep) | `Time.time -> unit` |
| val | [`success`](../sig/OS_PROCESS.md#val-success) | `RuneStatus.status` |
| val | [`system`](../sig/OS_PROCESS.md#val-system) | `string -> RuneStatus.status` |
| val | [`terminate`](../sig/OS_PROCESS.md#val-terminate) | `RuneStatus.status -> 'a` |

## Notes

### atExit

> **Implementation** `OS.Process.atExit/how-actions-run`. The actions run in
> the reverse of the order they were given in, at a normal end and at
> [`exit`](../sig/OS_PROCESS.md#val-exit) but not at [`terminate`](../sig/OS_PROCESS.md#val-terminate) and not after an uncaught exception. The
> exception of an action that raises is dropped and the others run, and
> an action that calls [`atExit`](../sig/OS_PROCESS.md#val-atexit) registers nothing. One that calls [`exit`](../sig/OS_PROCESS.md#val-exit)
> has the actions after it run first, and the program ends with the status
> that it gives. Of a program with
> several fibers ([`Fiber`](../str/Fiber.md)) the one that calls [`exit`](../sig/OS_PROCESS.md#val-exit) runs them, or the
> first where that comes to its end, once: another that calls [`exit`](../sig/OS_PROCESS.md#val-exit)
> while they run waits for the end.

### exit

> **Reading** `OS.Process.exit/what-is-flushed`. "Flushes and closes all I/O
> streams" reaches the streams the library still holds output for, over
> writers a program supplied; what a stream on a file holds the VM writes
> itself, whatever ends the program.

> **Implementation** `OS.Process.exit/other-fibers`. In a program with
> several fibers ([`Fiber`](../str/Fiber.md)) the others go on until what was written by the
> time that the actions were over has been taken, as by a fiber that reads
> a pipe of the program's own. What they write later is dropped where it
> would have to wait. The same holds where the first fiber comes to its
> end. An uncaught exception waits for the standard output and error
> alone, and the others run no more.

> **Implementation** `OS.Process.exit/status-of-a-command`. The status of a
> command that [`system`](../sig/OS_PROCESS.md#val-system) ran keeps its exit code, and one of a command that
> a signal ended, which no exit code can express, ends the program as
> [`failure`](../sig/OS_PROCESS.md#val-failure) does, as the specification's implementation note asks.

### getEnv

> **Reading** `OS.Process.getEnv/the-whole-name`. The whole name must match:
> a name that merely begins with one that is set does not, and neither
> does a name with `"=value"` attached. A command run by [`system`](../sig/OS_PROCESS.md#val-system) inherits
> this environment and cannot change it.

### isSuccess

> **Reading** `OS.Process.isSuccess/killed-is-not-success`. A command that a
> signal ended has not succeeded: from [`UNIX`](../sig/UNIX.md), this is true only where
> [`Posix.Process.fromStatus`](../sig/POSIX_PROCESS.md#val-fromstatus) gives `W_EXITED`.

### status

> **Implementation** `OS.Process.status/of-a-command`. The status of a
> command that [`system`](../sig/OS_PROCESS.md#val-system) ran is its exit code, or 256 plus the number of
> the signal that ended it, which [`Posix.Process.fromStatus`](../sig/POSIX_PROCESS.md#val-fromstatus) decodes.

### system

> **Reading** `OS.Process.system/a-real-shell`. A shell runs the command, so
> redirection, sequencing and variables work; it runs in the current
> directory, and [`system`](../sig/OS_PROCESS.md#val-system) returns only once the command is done. What the
> process has buffered is neither lost nor written twice by running one.

> **Limitation** `OS.Process.system/a-wait-for-any-child`. Of a program with
> several fibers ([`Fiber`](../str/Fiber.md)) the others run while the command does, and it
> is a child of the process like any other: a fiber that waits for any
> child meanwhile ([`Posix.Process.wait`](../sig/POSIX_PROCESS.md#val-wait)) waits for this one too, and may
> be given its end, of which [`system`](../sig/OS_PROCESS.md#val-system) then hears nothing and raises
> [`OS.SysErr`](../sig/OS.md#exn-syserr) (`ECHILD`). One that waits for a child of its own by its
> number does not.

<details><summary>Other implementations (3)</summary>

- **MLKit** &mdash; the status that OS.Process.system gives is success or failure (\~1) and nothing else, so exit ends the child with 255 whatever the command ended with (docs/bugreport/mlkit/Unix.reap/status-lost)
- **MLton** &mdash; exit of the status of a command raises (the exit code must be below 256), where the specification's implementation note asks that the command's exit code be passed on, and failure for a command that a signal ended (docs/bugreport/mlton/OS.Process.status/two-representations)
- **Poly/ML** &mdash; a child that calls exit with the status of a command has not ended after 5 seconds, when the check kills it (docs/bugreport/polyml/OS.Process.exit/status-of-system)

</details>

---

<sub>Generated by runedoc from lib/basis/os.sml; do not edit.</sub>
