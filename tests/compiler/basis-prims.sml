(* A program of what the Basis Library says in SML though there is a primitive
   of it, which compiled code would call in C: compiler/basis-prims holds its
   code to none of them. What it prints is the same either way, the values of
   no number and of the least ones among them. *)
val n = List.length (CommandLine.arguments ())
fun overflows f = (ignore (f ()); false) handle Overflow => true
val zero = Real.fromInt n
fun say b = print (Bool.toString b ^ "\n")
val () = say (Int.abs (n - 3) = 3 andalso Int.abs (n + 3) = 3 andalso Int.abs n = 0)
val () = say (overflows (fn () => Int.abs (valOf Int.minInt + n)))
val () = say (Int64.abs (Int64.fromInt (n - 3)) = 3 andalso Int64.abs (Int64.fromInt (n + 3)) = 3)
val () = say (overflows (fn () => Int64.abs (valOf Int64.minInt + Int64.fromInt n)))
val () = say (Real.isNan (zero / zero) andalso not (Real.isNan (1.0 / zero)) andalso not (Real.isNan zero))
val () = say (Real.isFinite zero andalso Real.isFinite Real.maxFinite andalso not (Real.isFinite (zero / zero)))
val () = say (not (Real.isFinite (1.0 / zero)) andalso not (Real.isFinite (~1.0 / zero)))
