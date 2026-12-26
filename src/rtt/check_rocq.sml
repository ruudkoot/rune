(* Checking a compiled library of Rocq: the reader and the kernel of
   language/rocq put together. Neither is written yet, so that every file is
   declined. One of another version than the pin's always will be. *)
structure CheckRocq =
struct
  val rules = "Rocq " ^ Pins.rocq

  fun declined (file, whys) : Report.report =
    {verdict = Verdict.Declined, files = [file], rules = rules,
     reasons = map (fn why => {declaration = NONE, why = why}) whys,
     counts = [], axioms = [], native = [], unchecked = ["every declaration"]}

  (* `start` is the file's first bytes. *)
  fun check {file, start} =
    let
      val ours = Int.toString Pins.rocqVo
      fun other v = declined (file, ["the file is of version " ^ v ^ " of the format, not " ^ ours])
    in
      case RocqVo.version start of
        NONE => other "unknown"
      | SOME v =>
          if v <> Pins.rocqVo then other (Int.toString v)
          else declined (file, ["reading a .vo of Rocq is not written yet",
                                "the kernel for Rocq is not written yet"])
    end
end
