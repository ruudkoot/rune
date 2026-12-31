(* What a program sees of the structures of unix.sml: the members that their
   signatures name. The library itself is compiled before this file and has
   the structures whole (docs/plans/docgen.md, the decisions of 2026-09-21). *)
(* `proc` is abstract: no other signature names it. *)
structure Unix :> UNIX where type exit_status = Posix.Process.exit_status where type signal = Posix.Signal.signal = Unix
