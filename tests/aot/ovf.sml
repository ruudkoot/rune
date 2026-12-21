(* the overflow paths of add and sub with a constant, the operand's register reused by the result *)
val r = ref (valOf Int.maxInt)
fun up (x, 0) = x + 3 | up (x, n) = up (x, n - 1)
fun down (x, 0) = x - 5 | down (x, n) = down (x, n - 1)
fun tryUp x = (ignore (up (x, 2)); "no") handle Overflow => "Overflow"
fun tryDown x = (ignore (down (x, 2)); "no") handle Overflow => "Overflow"
fun go 0 = () | go n = go (n - 1)
val () = print (tryUp (!r) ^ " " ^ tryUp (!r - 3) ^ " " ^ Int.toString (up (!r - 3, 1)) ^ "\n")
val () = r := valOf Int.minInt
val () = print (tryDown (!r) ^ " " ^ tryDown (!r + 5) ^ " " ^ Int.toString (down (!r + 5, 1)) ^ "\n")
