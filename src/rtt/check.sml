(* The command `rtt check`: which theory a file is of, its check, the report.

   Whatever happens, the exit code says what `Verdict` says it does. *)
structure Check =
struct
  type options = CheckRocq.options

  (* A file that is of neither theory, or was asked for as if it were of the
     other: there is no verdict on it. *)
  exception Unknown of string

  fun unknown file = Unknown (file ^ " is neither an export of Lean nor a .vo of Rocq")

  (* Enough of a file to tell what it is. *)
  fun startOf file =
    let val f = BinIO.openIn file
    in
      (Byte.bytesToString (BinIO.inputN (f, 256)) before BinIO.closeIn f)
      handle e => (BinIO.closeIn f; raise e)
    end

  datatype theory =
      Lean
    | Rocq

  (* Which theory a file is of. *)
  fun theory ({file, roots} : options) =
    let val start = startOf file
    in
      if RocqVo.recognise start then Rocq
      else if not (LeanExport.recognise start) then raise unknown file
      else if null roots then Lean
      else raise Unknown (file ^ " is an export of Lean, which requires no library: -Q and -R are for a .vo of Rocq")
    end

  fun report (options : options) =
    case theory options of
      Rocq => CheckRocq.check options
    | Lean => CheckLean.check (#file options)

  (* Prints the report and is the exit code. *)
  fun run options =
    let val r = report options
    in
      app (fn l => print (l ^ "\n")) (CheckReport.lines r);
      Verdict.exitCode (#verdict r)
    end
end
