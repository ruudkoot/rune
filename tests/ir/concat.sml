(* dump: --passes=shake,simplify,concat --dump-after=simplify *)
(* A chain of ^ joined at once (the part concat of simplify;
   ir-and-optimization M6, D19 A): three strings by string_concat3, four
   by string_concat4, and more four at a time from the left, seven by two
   of them and nine by three. In right the chain is on the right. *)
fun three (a, b, c) = a ^ b ^ c
fun four (a, b) = a ^ ", " ^ b ^ "\n"
fun seven (a, b) = a ^ b ^ a ^ b ^ a ^ b ^ a
fun nine (a, b) = a ^ b ^ a ^ b ^ a ^ b ^ a ^ b ^ a
fun right (a, b, c) = a ^ (b ^ c)
val r = [three ("x", "y", "z"), four ("x", "y"), seven ("x", "y"), nine ("x", "y"), right ("x", "y", "z")]
