(* Traces of a curried function given its arguments one after another: the
   frame of the caller is at the line of the argument that the function was
   given last, whether or not the two calls are made as one (docs/ir.md,
   uncurry), and the function that runs is the one its last argument
   entered. A trace is shown as far as this file's top level. *)
fun show ([] : Runtime.frame list) = print "\n"
  | show ({function, line, ...} :: rest) =
      (print (function ^ ":" ^ Int.toString line ^ " "); show (if function = "<toplevel>" then [] else rest))
fun trace () = show (Runtime.trace ())
fun add (x : int) : int -> int =
  fn y => (trace (); x + y)
fun first (x : int) =
  (trace (); fn (y : int) => x * y)
(* the functions called, which the compiler does not see *)
val given = ref [add, first]
fun apart (f : int -> int -> int) : int =
  let
    val g = f 10
    val r = g 5
  in
    r + 1
  end
fun split (f : int -> int -> int) : int =
  let
    val r =
      (f 10)
        5
  in
    r + 1
  end
fun one (f : int -> int -> int) : int =
  let val r = f 10 5 in r + 1 end
fun last (f : int -> int -> int) : int =
  let
    val g = f 10
  in
    g 5
  end
fun each (_, []) = ()
  | each (g, f :: fs) = (print (Int.toString (g f) ^ "\n"); each (g, fs))
val () = each (apart, !given)
val () = each (last, !given)
val () = each (split, [hd (!given)])
val () = each (one, [hd (!given)])
