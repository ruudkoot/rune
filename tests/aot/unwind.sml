(* The machine stack's pointer moved by native code: reals kept below it
   across a call into C (an allocation that collects, under --gc-stress), a
   division's register pushed, a handler and a raise. The checks of an
   executable's frames step through it (NativeChecks.exeDebugger). *)
fun loop (0, x : real, y : real, acc : int list) = (x, y, acc)
  | loop (i, x, y, acc) = loop (i - 1, x * 1.0625 + 0.5, y + x, (if i mod 3 = 0 then i div 7 else i) :: acc)
fun divide (a, b) = a div b handle Div => ~1
val (x, y, acc) = loop (40, 1.0, 0.5, [])
val () = print (Real.toString x ^ " " ^ Real.toString y ^ " " ^ Int.toString (List.foldl op+ 0 acc) ^ "\n")
val () = print (Int.toString (divide (7, 2) + divide (7, length acc - 40)) ^ "\n")
