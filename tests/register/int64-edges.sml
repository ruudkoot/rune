(* Where 64 bits of an int are not 63 (make test-int64): an IntInf.int at
   the last of the numbers it holds in its word, 2^62 less 1, which is past
   an int's 63 bits after the sum, and Int.div and Int.mod by the least int,
   whose bits less 1 share none with its own, as a power of two's do. In
   functions of their own and in a loop, so that no constant is known. *)
fun add (a, b) = IntInf.+ (a, b)
fun sub (a, b) = IntInf.- (a, b)
fun mul (a, b) = IntInf.* (a, b)
fun half a = IntInf.div (a, IntInf.fromInt 2)
fun opposite a = IntInf.~ a
fun divided (a, b) = Int.div (a, b)
fun modulo (a, b) = Int.mod (a, b)

val top = sub (IntInf.pow (IntInf.fromInt 2, 62), IntInf.fromInt 1)
val least = valOf Int.minInt

fun say l = print (String.concatWith " " l ^ "\n")
fun loop 0 = ()
  | loop n =
      (say (List.map IntInf.toString [add (top, IntInf.fromInt 1), sub (opposite top, IntInf.fromInt 2), mul (top, IntInf.fromInt 2)]);
       say (List.map IntInf.toString [half (add (top, IntInf.fromInt 1)), opposite (add (top, IntInf.fromInt 1)), IntInf.fromInt least]);
       say (List.map Int.toString [divided (1, least), modulo (1, least), divided (~1, least), modulo (~1, least)]);
       say (List.map Int.toString [divided (least, least), modulo (least, least), modulo (least, 8), modulo (~1, 8)]);
       loop (n - 1))
val () = loop 2
