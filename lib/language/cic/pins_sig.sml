(* The versions of Lean and Rocq whose files are read and whose rules are
   followed: one of each at a time.

   Both systems change their rules between versions, so a proof is checked by
   the rules of the version named here and of no other. Moving a pin is a
   change of its own, which runs the corpora and the comparisons with the
   official checkers again (`docs/rtt.md`).

   Area: Compiler and languages *)
signature PINS =
sig
  (* The version of Lean. *)
  val lean : string

  (* The versions of `lean4export`'s format that are read. *)
  val leanExport : string list

  (* The version of Rocq. It is not 9.3.0, whose guard for recursive functions
     accepts closed proofs of `False` that 9.3.1 refuses. *)
  val rocq : string

  (* The number after the magic word of that version's `.vo` files, which no
     other version writes: 10000 for each major version, 100 for each minor one
     and 1 for each patch. *)
  val rocqVo : int

  (* What to print of them, a string a line. *)
  val lines : string list
end
