(* A suspension whose body raises is not updated (reading Lazy.raise):
   forcing it again runs the body again and raises again; once the body
   returns a value the cell is updated and later forces see the value. *)
datatype lazy 'a thunk = Th of 'a

exception Boom of int

val count = ref 0

val lazy bad =
  (count := !count + 1;
   print ("attempt " ^ Int.toString (!count) ^ "\n");
   if !count < 3 then raise Boom (!count) else Th (!count))

fun force (Th x) = x

fun try () =
  print (Int.toString (force bad) ^ "\n")
  handle Boom n => print ("caught " ^ Int.toString n ^ "\n")

val _ = try ()
val _ = try ()
val _ = try ()
val _ = try ()
val _ = print ("attempts " ^ Int.toString (!count) ^ "\n")
