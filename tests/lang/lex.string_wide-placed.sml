(* A constant of a type whose literals go through a function (_overload ...
   via; the library's WideString) is made where the declaration that holds
   it runs, after those before it in its structure, which the function may
   need, as parse needs prefix *)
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
  val prefix = String.concat ["<", ">"]
  fun parse s = (calls := !calls + 1; Text (String.^ (prefix, s)))
  _overload string M via parse
  val greeting : M.string = "hello"
end
val () = case S.greeting of Text s => print (s ^ " " ^ Int.toString (!calls) ^ "\n")
