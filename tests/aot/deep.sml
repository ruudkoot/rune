(* a deep recursion, the stack grown from native code's entry checks *)
fun sum 0 = 0 | sum n = n + sum (n - 1)
fun go 0 acc = acc | go k acc = go (k - 1) (acc + sum 300000)
val () = print (Int.toString (go 3 0) ^ "\n")
