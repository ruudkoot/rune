(* dump: --allow-prim --passes=shake,simplify,concat --dump-after=simplify *)
(* The ^ that the part concat of simplify leaves as they are
   (ir-and-optimization M6, D19 A). Those with a step between them, which
   is made after the first and before the second: in unknown a call of a
   function it does not know, in raises chr, which may raise Chr where the
   first ^ would have raised Size before it, in writes a ref set, and in
   between a call that only makes a string, the ^ on either side of which
   are joined to what is beside them. In twice the string made
   first is used again. In named the ^ made first is at another place of
   the source than the one that uses it, where a trace of its Size would
   show it. And mine is a ^ of the program's own, which joins nothing. *)
val chr = _prim "int_to_char" : int -> char
val str = _prim "string_from_char" : char -> string
val toString = _prim "int_to_string" : int -> string
fun unknown (a, b, k : unit -> string) = a ^ b ^ k ()
fun raises (a, b, n) = a ^ b ^ str (chr n)
fun writes (a, b, r) = a ^ b ^ (r := a; "!")
fun between (a, b, n) = a ^ b ^ ":" ^ toString n ^ b ^ "."
fun twice (a, b) = let val s = a ^ b in s ^ s end
fun named (a, b, c) = let val s = a ^ b in s ^ c end
fun mine (a, b, c) = let fun x ^ y = if x = "" then y else x in a ^ b ^ c end
val r = [unknown ("x", "y", fn () => "z"), raises ("x", "y", 65), writes ("x", "y", ref ""), between ("x", "y", 1), twice ("x", "y"),
         named ("x", "y", "z"), mine ("x", "y", "z")]
