(* Checking an export of Lean: the reader and the kernel of language/lean put
   together. Neither is written yet, so that every file is declined. *)
structure CheckLean =
struct
  val rules = "Lean " ^ Pins.lean

  fun check file : CheckReport.report =
    {verdict = Verdict.Declined, files = [file], rules = rules,
     reasons = [{declaration = NONE, why = "reading an export of Lean is not written yet"},
                {declaration = NONE, why = "the kernel for Lean is not written yet"}],
     counts = [], axioms = [], native = [], unchecked = ["every declaration"]}
end
