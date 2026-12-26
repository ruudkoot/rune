(* The command `rtt check`: which theory a file is of, its check, the report.

   Whatever happens, the exit code says what `Verdict` says it does. *)
structure Check =
struct
  type options = {file : string, json : bool, limits : CheckLimits.limits}

  (* A file that is of neither theory: there is no verdict on it. *)
  exception Unknown of string

  fun unknown file = Unknown (file ^ " is neither an export of Lean nor a .vo of Rocq")

  (* Enough of a file to tell what it is. *)
  fun startOf file =
    let val f = BinIO.openIn file
    in
      (Byte.bytesToString (BinIO.inputN (f, 256)) before BinIO.closeIn f)
      handle e => (BinIO.closeIn f; raise e)
    end

  (* The rules that a file is held to, and its check. *)
  fun theoryOf file =
    let val start = startOf file
    in
      if RocqVo.recognise start then (CheckRocq.rules, fn () => CheckRocq.check {file = file, start = start})
      else if LeanExport.recognise start then (CheckLean.rules, fn () => CheckLean.check file)
      else raise unknown file
    end

  (* The report on a check that an exception ended, if that says a verdict. A
     check of a theory reports for itself what happens within a declaration,
     since it knows which it was in; this is for what happens elsewhere. *)
  fun stopped (file, rules) e : CheckReport.report =
    case CheckLimits.reason e of
      SOME (verdict, why) =>
        {verdict = verdict, files = [file], rules = rules, reasons = [{declaration = NONE, why = why}],
         counts = [], axioms = [], native = [], unchecked = ["whatever was left when the check ended"]}
    | NONE => raise e

  (* Prints the report and is the exit code. *)
  fun run ({file, json, limits} : options) =
    let
      val () = CheckLimits.start limits
      val (rules, check) = theoryOf file
      val r = check () handle e => stopped (file, rules) e
    in
      app (fn l => print (l ^ "\n")) (if json then [CheckReport.json r] else CheckReport.lines r);
      Verdict.exitCode (#verdict r)
    end
end
