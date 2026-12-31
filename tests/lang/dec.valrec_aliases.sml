(* Every name of a val rec's pattern is the function, inside the function
   too and in the others that are bound with it, in a function's body as at
   the top; and a wildcard among them binds nothing (dec.valrec_patterns has
   each where no other name is used inside) *)
val rec f as g = fn 0 => 0 | x => x + g (x - 1)
fun local1 n =
  let val rec f as g as (h : int -> int) = fn 0 => n | x => if x mod 2 = 0 then g (x - 1) + 1 else h (x - 1) + 10
  in (f 4, g 3, h 0) end
fun local2 n =
  let
    val rec even as ev = fn 0 => true | x => od (x - 1)
    and odd as od = fn 0 => false | x => ev (x - 1)
    and _ = fn () => ev n
  in (even n, odd n, ev (n + 1), od (n + 1)) end
val rec up = fn x => x + 1 and _ = fn (y : int) => y
val rec _ = fn 0 => 1 | _ => 2 and _ = fn () => ()
fun poly (x : 'a) = let val rec size as len = fn [] => 0 | _ :: r => 1 + len r in size [x, x] + len ["one"] end
val () = print (Int.toString (g 4) ^ " " ^ Int.toString (up (f 3)) ^ " " ^ Int.toString (poly true) ^ "\n")
val (a, b, c) = local1 100
val () = print (Int.toString a ^ " " ^ Int.toString b ^ " " ^ Int.toString c ^ "\n")
val (p, q, r, s) = local2 6
val () = print (String.concatWith " " (map Bool.toString [p, q, r, s]) ^ "\n")
