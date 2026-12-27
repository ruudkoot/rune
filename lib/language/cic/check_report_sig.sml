(* What a check of proofs reports beside its verdict.

   A report is made from what the kernel recorded as it went, never from what
   the file says of itself. A yes is worth as much as what it rests on, so the
   report on an accepted file always has its lines on the axioms, on the
   operations done by the checker's own arithmetic in place of their
   definitions and on what was not checked, and says `none` where there are
   none. After another verdict a line without anything is left out, since the
   check did not get to the end.

   Area: Compiler and languages *)
signature CHECK_REPORT =
sig
  (* Why a verdict is not *accepted*. `declaration` is the one that was being
     checked, if it was one. *)
  type reason = {declaration : string option, why : string}

  (* A report.

     * `files`: what was read, in order.
     * `rules`: whose rules were followed and at which version, as `Pins`
       writes it.
     * `reasons`: one for a rejection, and for *declined* the list of what
       would be needed; none for *accepted*.
     * `counts`: how many of what was checked, in the order to print them.
     * `axioms`: those that the theorems use.
     * `native`: the constants computed by arithmetic of the checker's own.
     * `unchecked`: what the theory asks for and nobody checked. A report that
       has any is not of an accepted file. *)
  type report =
    {verdict : Verdict.verdict, files : string list, rules : string, reasons : reason list,
     counts : (string * int) list, axioms : string list, native : string list,
     unchecked : string list}

  (* `lines r` is the report as text for people, a string a line, without its
     end. The first is the verdict alone. Each part after it has its name on
     its first line, and one thing a line. *)
  val lines : report -> string list

  (* `json r` is the report as one object of JSON, for programs, on one line
     without its end. It has the members of the record, all of them always, in
     the record's order and `exitCode` after the verdict:

     ```
     {"verdict":"rejected","exitCode":1,"files":["a.ndjson"],"rules":"Lean 4",
      "reasons":[{"declaration":"f","why":"it has another type"}],
      "counts":{"theorems":12},"axioms":[],"native":[],"unchecked":[]}
     ```

     A `declaration` that is not there is `null`. The strings are written as
     they are, so the object is in UTF-8 where they are. *)
  val json : report -> string
end
