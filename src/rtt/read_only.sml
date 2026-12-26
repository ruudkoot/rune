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
    handle e => (CheckLean.ended file e, [])

  fun run {file, limits} =
    let
      val () = CheckLimits.start limits
      val start = Check.startOf file
      val (report, census) =
        if RocqVo.recognise start then (CheckRocq.check {file = file, start = start}, [])
        else if LeanExport.recognise start then lean file
        else raise Check.unknown file
    in
      app (fn l => print (l ^ "\n")) (CheckReport.lines report @ census);
      Verdict.exitCode (#verdict report)
    end
end
