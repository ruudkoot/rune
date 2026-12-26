(* `rtt check --read-only`: reads a file as `rtt check` does, checks nothing of
   it, and says what it holds.

   The report is that of a check that declined, since a verdict on the proofs
   needs a kernel, and what the file holds comes after it. *)
structure ReadOnly =
struct
  val why = "nothing is checked with --read-only"

  fun lean file =
    let val census = CheckLean.withExport file LeanCensus.lines
    in (CheckLean.report (file, Verdict.Declined, why, []), census)
    end
    handle Verdict.Stop (v, why) => (CheckLean.report (file, v, why, []), [])

  fun rocq (options : Check.options) =
    let val (files, census) = RocqCensus.lines options
    in (CheckRocq.report (files, Verdict.Declined, why, []), census)
    end
    handle Verdict.Stop (v, why) => (CheckRocq.report ([#file options], v, why, []), [])

  fun run options =
    let
      val (report, census) =
        case Check.theory options of
          Check.Rocq => rocq options
        | Check.Lean => lean (#file options)
    in
      app (fn l => print (l ^ "\n")) (CheckReport.lines report @ census);
      Verdict.exitCode (#verdict report)
    end
end
