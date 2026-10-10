(* Call-by-need against call-by-name.  A suspension runs its body once and
   keeps the value (need); a function of unit runs its body at every call
   (name); the counter tells the two apart. *)
datatype lazy 'a thunk = Th of 'a

fun force (Th x) = x

val counter = ref 0
fun tick () = (counter := !counter + 1; !counter)

val lazy need = Th (tick ())
val name = fn () => tick ()

val _ = print "start\n"
val a = force need
val b = force need
val c = force need
val _ = print ("need: " ^ Int.toString a ^ " " ^ Int.toString b ^ " " ^ Int.toString c ^ "\n")
val d = name ()
val e = name ()
val f = name ()
val _ = print ("name: " ^ Int.toString d ^ " " ^ Int.toString e ^ " " ^ Int.toString f ^ "\n")
val _ = print ("ticks " ^ Int.toString (!counter) ^ "\n")
