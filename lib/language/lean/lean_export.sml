(* Telling an export by its start.

   Implements: LEAN_EXPORT *)
structure LeanExport : LEAN_EXPORT =
struct
  fun recognise start =
    let val rest = Substring.dropl Char.isSpace (Substring.full start)
    in Substring.isPrefix "{" rest
    end
end
