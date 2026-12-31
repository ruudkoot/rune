(* val pat = exp and ... and rec f = fn ...: the plain bindings, before
   the `rec`, are elaborated in the context before the declaration (rule 25)
   and see nothing of it; the recursive functions see each other and no
   plain binding of it (rule 26) *)
val f = fn n => n + 100
val x = f 1 and rec f = fn n => n + 1
val () = print (Int.toString x ^ " " ^ Int.toString (f 1) ^ "\n")

(* the f before the declaration is of another type than the new one *)
val g = fn _ => "outer"
val (a, b) = (g 0, g 1) and rec g = fn n => n + 1 and h = fn n => g n
val () = print (a ^ " " ^ b ^ " " ^ Int.toString (h 1) ^ "\n")

(* the y in the function is the one before the declaration *)
val y = 1
val y = 50 and rec k = fn n => if n = 0 then y else k (n - 1)
val () = print (Int.toString (k 3) ^ " " ^ Int.toString y ^ "\n")

(* one type variable of both, generalised in both *)
val one = fn x => [x]
val 'a two = fn (x : 'a) => [x, x] and rec each = fn (x : 'a) => one x
val () = print (String.concat (two "a" @ each "b") ^ Int.toString (length (two 1 @ each 2)) ^ "\n")

(* in an expression, the plain bindings' effects in their order *)
val z =
  let
    val f = fn s => (print s; size s)
    val m = f "first " and n = f "second\n" and rec f = fn 0 => 0 | n => f (n - 1)
  in m + n + f 3 end
val () = print (Int.toString z ^ "\n")
