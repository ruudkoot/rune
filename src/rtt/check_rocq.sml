(* Checking a compiled library of Rocq: the reader and the kernel of
   language/rocq put together. Neither is written yet, so that every file is
   declined. One that another version of Rocq wrote always will be: its rules
   are not those of the kernel, and 9.3.0 accepted what 9.3.1 refuses. *)
structure CheckRocq =
struct
  val rules = "Rocq " ^ Pins.rocq

  fun declined (file, whys) : CheckReport.report =
    {verdict = Verdict.Declined, files = [file], rules = rules,
     reasons = map (fn why => {declaration = NONE, why = why}) whys,
     counts = [], axioms = [], native = [], unchecked = ["every declaration"]}

  (* `start` is the file's first bytes. *)
  fun check {file, start} =
    let
      fun named v = "Rocq " ^ RocqVo.release v ^ " (" ^ Int.toString v ^ ")"
      val ours = named Pins.rocqVo
    in
      case RocqVo.version start of
        NONE => declined (file, ["the file does not say which version of Rocq wrote it, and rtt reads those of "
                                 ^ ours ^ " alone"])
      | SOME v =>
          if v <> Pins.rocqVo
          then declined (file, ["the file was written by " ^ named v ^ ", and rtt reads those of "
                                ^ ours ^ " alone"])
          else declined (file, ["reading a .vo of Rocq is not written yet",
                                "the kernel for Rocq is not written yet"])
    end
end
