(* handlers pushed and raises taken in line: in the same function, from callees, nested, re-raised, with payloads *)
exception E of int
exception F of string
fun deep 0 = raise E 0
  | deep n = 1 + deep (n - 1)
fun f n = (if n mod 3 = 0 then raise E n else if n mod 3 = 1 then raise F (Int.toString n) else n) handle E k => k * 2
fun g n = (f n handle F s => size s) + (deep (n mod 5) handle E k => k + 100)
fun h n = ((g n; raise F "x") handle F s => n + size s) handle E _ => ~1
fun nested n = (((if n > 2 then raise E n else n) handle F _ => 0) handle E k => (if k > 5 then raise F "big" else k)) handle F s => size s * 1000
fun loop (0, acc) = acc
  | loop (n, acc) = loop (n - 1, acc + g n + h n + nested (n mod 9) + (List.nth ([1, 2], n mod 3) handle Subscript => 7))
val () = print (Int.toString (loop (20000, 0)) ^ "\n")
