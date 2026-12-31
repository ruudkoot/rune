(* A constant of a type whose literals go through a function (_overload ...
   via; the library's WideString) is made once, also in a match that is made
   rule by rule after a decision tree grew too big for its rules, and with
   it the constants made for the tree *)
datatype text = Text of string
val calls = ref 0
structure S =
struct
  structure M =
  struct
    type string = text
    fun on f (Text a, Text b) = f (a, b)
    val op ^ = fn (Text a, Text b) => Text (String.^ (a, b))
    fun size (Text a) = String.size a
    fun concat l = Text (String.concat (map (fn Text a => a) l))
    fun substring (Text a, i, n) = Text (String.substring (a, i, n))
    val op < = on String.< val op > = on String.> val op <= = on String.<= val op >= = on String.>=
  end
  fun parse s = (calls := !calls + 1; Text s)
  _overload string M via parse
end
fun diagonal (s : S.M.string, a, b, c, d, e, f, g, h) =
  case (s, a, b, c, d, e, f, g, h) of
    ("a", SOME 1, _, _, _, _, _, _, _) => 1
  | ("b", _, SOME 1, _, _, _, _, _, _) => 2
  | ("c", _, _, SOME 1, _, _, _, _, _) => 3
  | ("d", _, _, _, SOME 1, _, _, _, _) => 4
  | ("e", _, _, _, _, SOME 1, _, _, _) => 5
  | ("f", _, _, _, _, _, SOME 1, _, _) => 6
  | (_, _, _, _, _, _, _, SOME 1, SOME 1) => 7
  | _ => 0
val () = print (Int.toString (!calls) ^ " " ^ Int.toString (diagonal (Text "c", NONE, NONE, SOME 1, NONE, NONE, NONE, NONE, NONE)) ^ "\n")
