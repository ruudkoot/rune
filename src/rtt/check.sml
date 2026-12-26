(* The command `rtt check`: which theory a file is of, its check, the report.

   Whatever happens, the exit code says what `Verdict` says it does. *)
structure Check =
struct
  type options = {file : string}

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

  fun report ({file} : options) =
    let val start = startOf file
    in
      if RocqVo.recognise start then CheckRocq.check {file = file, start = start}
      else if LeanExport.recognise start then CheckLean.check file
      else raise unknown file
    end

  (* Prints the report and is the exit code. *)
  fun run options =
    let val r = report options
    in
      app (fn l => print (l ^ "\n")) (CheckReport.lines r);
      Verdict.exitCode (#verdict r)
    end
end
