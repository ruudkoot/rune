(* div and mod in line, by divisors that no code knows: every sign, against
   the interpreter's; tests/lang/rt.div_constant.sml has more, from a ref *)
val xs = [0, 1, 2, 3, 7, 100, ~1, ~2, ~3, ~7, ~100, 4611686018427387903, ~4611686018427387904, 1073741823, ~1073741824, ~1073741825]
val ys = [1, 2, 3, 4, 7, ~1, ~2, ~3, ~4, ~7, 0, 1073741824, ~1073741824]
fun show x = Int.toString x
fun one (x, y) =
  (show (x div y) ^ " " ^ show (x mod y)) handle Div => "Div" | Overflow => "Overflow"
val () = List.app (fn x => List.app (fn y => print (show x ^ " " ^ show y ^ ": " ^ one (x, y) ^ "\n")) ys) xs
