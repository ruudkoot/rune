(* What a check of proofs can end with, and the exit codes that say it.

   The first three codes are those of the Lean kernel arena, where every
   other code is a failure of the checker. A runtime system may have uses of
   its own for codes 1 and 2, as Rune's has: 1 for an exception that nothing
   handles and 2 for a heap that is full. A program that answers with these
   codes has to catch both, or it would call a proof wrong for a fault of its
   own.

   Area: Compiler and languages *)
signature VERDICT =
sig
  (* An answer.

     * `Accepted`: every declaration was checked, and every check that the
       theory asks for was made.
     * `Rejected`: the file is wrong. It is not well formed, or a declaration
       does not check.
     * `Declined`: the file uses something, or needs a check, that the checker
       does not have. It says nothing about the proofs.
     * `OutOfResources`: a bound on memory, on depth or on the size of a table
       was reached first. It says nothing about the proofs either. *)
  datatype verdict = Accepted | Rejected | Declined | OutOfResources

  (* The four of them. *)
  val all : verdict list

  (* `toString v` is the verdict in words: `accepted`, `rejected`, `declined`,
     `out of resources`. *)
  val toString : verdict -> string

  (* `exitCode v` is 0, 1, 2 and 3 for the verdicts in their order.

     Example: `map Verdict.exitCode Verdict.all = [0, 1, 2, 3]` *)
  val exitCode : verdict -> int

  (* The exit code when there is no verdict: 4, for a wrong command line, a
     file that cannot be read, and a fault of the checker's own. *)
  val noAnswer : int

  (* Raised to end a check at once, with the reason in words. The verdict is
     never `Accepted`. What catches it adds which declaration was being
     checked. *)
  exception Stop of verdict * string

  (* `reject why` ends the check: the file is wrong.

     Raises: `Stop` always. *)
  val reject : string -> 'a

  (* `decline what` ends the check: it would need `what`.

     Raises: `Stop` always. *)
  val decline : string -> 'a

  (* `exhausted what` ends the check: the bound `what` was reached.

     Raises: `Stop` always. *)
  val exhausted : string -> 'a
end
