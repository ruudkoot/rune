(* IntInf.fromString of a long number, which joins blocks of digits and does
   not pass over the number for each digit; the argument is the digits. *)
val n = case CommandLine.arguments () of [a] => valOf (Int.fromString a) | _ => 20000
val x = valOf (IntInf.fromString (CharVector.tabulate (n, fn i => Char.chr (49 + i mod 9))))
val () = print (Int.toString (IntInf.log2 x) ^ " " ^ IntInf.toString (IntInf.mod (x, IntInf.fromInt 1000003)) ^ "\n")
