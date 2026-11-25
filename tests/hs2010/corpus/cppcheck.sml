(* The CPP of rhc on files of the corpus (the haskell2010 roadmap's M20; the
   job hs2010-corpus/cpp-samples of tests/runner/hsoracles2010.sml): for
   each pair of arguments FILE OUT, HsCpp's text of FILE written to OUT,
   every line where it stood, or a line `ERROR LINE: MESSAGE`. A literate
   file is unlit first as GHC's unlit does it for CPP: a line that begins
   with `>` keeps its text, `>` a space; a line of a code block stays; a
   line that begins with `#` stays, for CPP; every other line is empty. *)
structure CppCheck =
struct
  fun read f = let val s = TextIO.openIn f in TextIO.inputAll s before TextIO.closeIn s end
  fun write (f, t) = let val s = TextIO.openOut f in TextIO.output (s, t); TextIO.closeOut s end
  fun unlit t =
    let
      fun go ([], _, acc) = rev acc
        | go (l :: rest, inCode, acc) =
            if String.isPrefix "\\begin{code}" l then go (rest, true, "" :: acc)
            else if String.isPrefix "\\end{code}" l then go (rest, false, "" :: acc)
            else if inCode orelse String.isPrefix "#" l then go (rest, inCode, l :: acc)
            else if String.isPrefix ">" l then go (rest, inCode, (" " ^ String.extract (l, 1, NONE)) :: acc)
            else go (rest, inCode, "" :: acc)
    in String.concatWith "\n" (go (String.fields (fn c => c = #"\n") t, false, [])) end
  fun one (f, out) =
    let val t = read f
        val t = if String.isSuffix ".lhs" f then unlit t else t
    in write (out, #text (HsCpp.run {file = f, text = t, predefined = [], resolve = fn _ => NONE})) end
    handle Cpp.Error ({line, ...}, m) => write (out, "ERROR " ^ Int.toString line ^ ": " ^ m ^ "\n")
  fun pairs (a :: b :: rest) = (a, b) :: pairs rest
    | pairs _ = []
  val () = List.app one (pairs (CommandLine.arguments ()))
end
