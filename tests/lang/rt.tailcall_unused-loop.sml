(* A loop that never ends is run though nothing uses what it gives and it
   does nothing else: the program does not come to its last line. The loop
   keeps what it makes, so that it ends at the heap's limit (its .vmargs) *)
fun loop (x : real, made : real list) : real =
  if x < 0.0 then (case made of m :: _ => m | [] => x)
  else loop (if x > 1000.0 then 1.0 else x + 1.0, x :: made)
fun start (x : real) : real =
  let
    val a = x * 2.0 val b = a * x + 3.0 val c = b * a - x val d = c * b + a
    val a = d * 2.0 val b = a * x + 3.0 val c = b * a - x val d = c * b + a
    val a = d * 2.0 val b = a * x + 3.0 val c = b * a - x val d = c * b + a
  in loop (d, []) end
val () = print "start\n"
val unused = start 1.5
val () = print "end\n"
