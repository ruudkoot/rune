(* The command `rtt compile`. It knows its inputs, an export of Lean, a .vo of
   Rocq and an .ast of Peregrine, and compiles none of them yet. *)
structure Compile =
struct
  fun missing start =
    if RocqVo.recognise start then SOME "erasing a program of Rocq is not written yet"
    else if LeanExport.recognise start then SOME "erasing a program of Lean is not written yet"
    else if PeregrineAst.recognise start then SOME "reading an .ast of Peregrine is not written yet"
    else NONE

  fun run {file, output = _ : string option} =
    case missing (Check.startOf file) of
      SOME why =>
        (app (fn l => print (l ^ "\n"))
             [Verdict.toString Verdict.Declined, "  " ^ why, "  making Mid from Box is not written yet"];
         Verdict.exitCode Verdict.Declined)
    | NONE => raise Check.Unknown (file ^ " is no export of Lean, no .vo of Rocq and no .ast of Peregrine")
end
