(* The limits a check sets itself, so that it can say that it ran out of
   something rather than be ended by the system.

   Rune's VM ends a program whose heap or stack is full with status 2, which
   is the code of the verdict *declined*, and the system ends one that takes
   too much with a signal. Neither says what happened. So a check has limits
   of its own below those. Passing one raises `Verdict.Stop (OutOfResources,
   why)` in the check, with the stack unwound to whatever catches it, and room
   left to write the report.

   How each is noticed:

   * **The heap**: when a full collection leaves more than the limit live. The
     VM does it, wherever the check is, from the first `poll` that finds the
     heap grown to half the limit. It is not asked for before, since it then
     lets garbage stand up to the limit before it collects.
   * **The stack**: `runevm --stack-size`, 1 GiB unless it is given. The VM
     does it at a call.
   * **Time**: `poll` alone looks at the clock. `KernelMemory` polls each time it has
     given some tens of thousands of identities and after each declaration;
     what computes for long without either has to poll itself.

   The exception may come at any call. What was being changed is then half
   changed, so a check that ran out is over: nothing it built is used again.

   Area: Compiler and languages *)
signature CHECK_LIMITS =
sig
  (* `heap` in bytes of live data, `time` from `start` on. `NONE` is no
     limit. *)
  type limits = {heap : int option, time : Time.time option}

  (* `start l` sets the limits of the check that begins here, the stack's
     among them, in place of any that were set. They hold until the program
     ends: the heap's and the stack's are each raised once.

     Where the VM has a limit on the heap below the one asked for, the check
     gets one a little below the VM's.

     Raises: `Domain` if `heap` is not positive. *)
  val start : limits -> unit

  (* `poll ()` looks at the clock and at the size of the heap. It costs some
     hundreds of instructions.

     Raises: `Verdict.Stop` with `OutOfResources` when the time is over. *)
  val poll : unit -> unit

  (* `reason e` is the verdict that the exception `e` stands for, and why, and
     `NONE` if it is no verdict. `Verdict.Stop` says its own, but no exception
     accepts a file: of one that says so this is `NONE`. `Size`, which the
     system raises for something too large to make, and the store's
     `TermStore.Full` are *out of resources*.

     A check is over at any exception, and the report has to say in which
     declaration it was:

     ```
     check d
     handle e =>
       case CheckLimits.reason e of
         SOME (verdict, why) => stopped (verdict, {declaration = SOME (name d), why = why})
       | NONE => raise e
     ```

     Example: `isSome (CheckLimits.reason Size) andalso not (isSome (CheckLimits.reason Div))` *)
  val reason : exn -> (Verdict.verdict * string) option
end
