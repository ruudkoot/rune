# structure Posix.Process

[The Standard ML Basis Library](../README.md) &rsaquo; The operating system &rsaquo; [Structures](../structures.md) &rsaquo; **Posix.Process**

|  |  |
| --- | --- |
| Signature | [`POSIX_PROCESS`](../sig/POSIX_PROCESS.md) |
| Status | optional |
| Members | 21 |
| Tests | 63 checks |
| Source | [lib/basis/posix.sml](../../../../lib/basis/posix.sml) |

## Synopsis

```sml
structure Posix.Process : POSIX_PROCESS
```

Posix.Process: making, running, waiting for, signalling and ending
processes.

## Members

What each means is on [`POSIX_PROCESS`](../sig/POSIX_PROCESS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`exit_status`](../sig/POSIX_PROCESS.md#type-exit_status) | `W_EXITED` &#124; `W_EXITSTATUS` &#124; `W_SIGNALED` &#124; `W_STOPPED` |
| datatype | [`killpid_arg`](../sig/POSIX_PROCESS.md#type-killpid_arg) | `K_PROC` &#124; `K_SAME_GROUP` &#124; `K_GROUP` |
| type | [`pid`](../sig/POSIX_PROCESS.md#type-pid) | *a type of its own* |
| type | [`signal`](../sig/POSIX_PROCESS.md#type-signal) | `RunePosixSignal.signal` |
| datatype | [`waitpid_arg`](../sig/POSIX_PROCESS.md#type-waitpid_arg) | `W_ANY_CHILD` &#124; `W_CHILD` &#124; `W_SAME_GROUP` &#124; `W_GROUP` |
| val | [`alarm`](../sig/POSIX_PROCESS.md#val-alarm) | `Time.time -> Time.time` |
| val | [`exec`](../sig/POSIX_PROCESS.md#val-exec) | `string * string list -> 'a` |
| val | [`exece`](../sig/POSIX_PROCESS.md#val-exece) | `string * string list * string list -> 'a` |
| val | [`execp`](../sig/POSIX_PROCESS.md#val-execp) | `string * string list -> 'a` |
| val | [`exit`](../sig/POSIX_PROCESS.md#val-exit) | `Word8.word -> 'a` |
| val | [`fork`](../sig/POSIX_PROCESS.md#val-fork) | `unit -> pid option` |
| val | [`fromStatus`](../sig/POSIX_PROCESS.md#val-fromstatus) | `RuneStatus.status -> RunePosixProcess.exit_status` |
| val | [`kill`](../sig/POSIX_PROCESS.md#val-kill) | `killpid_arg * RunePosixSignal.signal -> unit` |
| val | [`pause`](../sig/POSIX_PROCESS.md#val-pause) | `unit -> unit` |
| val | [`pidToWord`](../sig/POSIX_PROCESS.md#val-pidtoword) | `pid -> SysWord.word` |
| val | [`sleep`](../sig/POSIX_PROCESS.md#val-sleep) | `Time.time -> Time.time` |
| val | [`wait`](../sig/POSIX_PROCESS.md#val-wait) | `unit -> pid * RunePosixProcess.exit_status` |
| val | [`waitpid`](../sig/POSIX_PROCESS.md#val-waitpid) | `waitpid_arg * W.flags list -> pid * RunePosixProcess.exit_status` |
| val | [`waitpid_nh`](../sig/POSIX_PROCESS.md#val-waitpid_nh) | `waitpid_arg * W.flags list -> (pid * RunePosixProcess.exit_status) option` |
| val | [`wordToPid`](../sig/POSIX_PROCESS.md#val-wordtopid) | `SysWord.word -> pid` |
| structure | [`W`](../str/Posix.Process.W.md) | [`BIT_FLAGS`](../sig/BIT_FLAGS.md) |

## Notes

### alarm

> **Reading** `Posix.Process.alarm/zero-cancels`. A time of zero asks for no
> alarm, as POSIX has it, so it cancels the outstanding one and still
> reports the time that was left of it.

> **Reading** `Posix.Process.alarm/part-of-a-second`. POSIX counts an alarm in
> whole seconds, so a part of one is a whole one: the signal never comes
> before `t` has passed, and a time that is not zero cancels nothing.

### exec

> **Reading** `Posix.Process.exec/args-and-path`. The first item of `args` is
> the new program's argument zero and is passed as it stands, not replaced
> by `path`. And `path` is a pathname: a name with no slash in it is not
> looked for along `PATH`, which is what [`execp`](../sig/POSIX_PROCESS.md#val-execp) is for.

### fork

> **Implementation** `Posix.Process.fork/one-fiber`. Of a program with
> several fibers ([`Fiber`](../str/Fiber.md)) the child has the one that called [`fork`](../sig/POSIX_PROCESS.md#val-fork), as
> the child of a process with several threads has one. To the child the
> others have ended: an `unpark` of one of their waits is `false`, and a
> lock that one of them held stays held, so that a child does best to run
> another program. It ends when its fiber does, as by [`OS.Process.exit`](../sig/OS_PROCESS.md#val-exit).

> **Implementation** `Posix.Process.fork/a-second-vm-where-there-is-none`.
> Windows has no [`fork`](../sig/POSIX_PROCESS.md#val-fork). There the VM starts a second one of itself and
> hands it this one's whole state -- the heap, the stacks, the program,
> the open files, the sockets and the directory streams -- and the child
> carries on from the [`fork`](../sig/POSIX_PROCESS.md#val-fork) as a copy of the process would. That costs
> about 12 milliseconds, and 3 more for each megabyte of live data, where
> a [`fork`](../sig/POSIX_PROCESS.md#val-fork) the kernel makes costs almost nothing.

> **Limitation** `Posix.Process.fork/read-ahead-of-a-pipe`. Where the [`fork`](../sig/POSIX_PROCESS.md#val-fork)
> is that second VM, what the C library has read ahead from a pipe or a
> terminal, and the program has not taken yet, stays with the parent
> alone: an input that can seek is put back to where the program had
> read, and a pipe cannot be. A [`fork`](../sig/POSIX_PROCESS.md#val-fork) the kernel makes gives the child a
> copy of it.

### fromStatus

> **Implementation** `Posix.Process.fromStatus/status-encoding`. An
> [`OS.Process.status`](../sig/OS_PROCESS.md#type-status) is an `int`: the exit code of a process that ended of
> itself, 256 and the number of the signal that ended it, or 512 and the
> number of the signal that stopped it.

### sleep

> **Reading** `Posix.Process.sleep/time-left`. The page does not say what the
> result is; it is POSIX's "time left", which is zero when the wait ran
> out. A signal cuts no wait short and has a rest left: one that the
> program does not catch ends the program or is passed over, and the one
> that it can catch, the user's interrupt ([`Runtime.catchInterrupt`](../sig/RUNTIME.md#val-catchinterrupt)), is
> raised here. So the result is always zero.

<details><summary>Other implementations (9)</summary>

- **MLton** &mdash; alarm of a part of a second is alarm of 0 seconds, which cancels the one that was set
- **MLKit** &mdash; exece (and so Unix.executeInEnv) with the environment \[\] passes on the environment of the process: the runtime installs the list only when it is not empty
- **Poly/ML 5.9.2** &mdash; a forked child that calls Posix.Process.exit (or OS.Process.exit) never ends
- **MLton** &mdash; fromStatus OS.Process.failure is W\_SIGNALED, not W\_EXITSTATUS of a non-zero value (docs/bugreport/mlton/OS.Process.status/two-representations)
- **Poly/ML** &mdash; fromStatus OS.Process.failure is W\_SIGNALED, not W\_EXITSTATUS of a non-zero value
- **SML/NJ** &mdash; OS.Process.system returns failure (W\_EXITSTATUS 1) for a command that a signal ended
- **MLKit** &mdash; the status of a process that did not succeed is W\_EXITSTATUS 0w255 whatever its exit status or signal: OS.Process.system and Unix.reap reduce every failure to OS.Process.failure (an int, \~1), which fromStatus maps to W\_EXITSTATUS 0wxFF
- **Poly/ML** &mdash; a forked child that pauses is not ended by the signal (alrm, usr1) that ends the same pause in the main process
- **Poly/ML** &mdash; wordToPid raises Overflow for the word that pidToWord makes of a negative number

</details>

---

<sub>Generated by runedoc from lib/basis/posix.sml; do not edit.</sub>
