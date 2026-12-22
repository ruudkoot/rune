(* What the collector keeps of a frame that waits for a call
   (runtime/heap.c, stack_roots; tests/runner/oracles.sml (register) runs this on
   runtime/register at every tier, and aot as native code at every level, whose
   frames keep what lib/native/backend/alloc.sml's liveness says). A list of 100,000 cells, 2.4 MB, whose
   last use is before the call is dropped by the collection the callee makes;
   the same list used after the call is kept, and so is one that a handler
   alone needs, since the callee may raise -- at the calls in the handler's
   scope, and at no other of the function: a list that only a handler popped
   before the call needs is dropped, and so is one that only a handler
   pushed after it does, which a loop's register holds from its last turn
   (runtime/register/live.c, inner_handlers; what kept them was the file
   that tests/lang/rt.size_read-long reads in pieces held whole at -O2).
   Within an inner handler's scope what the outer one needs is kept, the
   inner one raising again what it does not match, and what a handler needs
   is there when the callee collects and then raises. Every function here
   calls itself, so that the compiler keeps it a function with a frame of
   its own: the top level's has more registers than the 64 the liveness
   follows. *)
fun many (0, acc) = acc
  | many (n, acc) = many (n - 1, n :: acc)
fun liveNow 0 = (Runtime.collect (); #live (Runtime.stats ()))
  | liveNow n = liveNow (n - 1)
fun say l = if l < 1000000 then "dropped" else "kept"
fun deadBefore 0 = []
  | deadBefore k =
      let val xs = many (100000, [])
          val n = length xs
          val l = liveNow 3
      in (Int.toString n ^ " " ^ say l) :: deadBefore (k - 1) end
fun liveAfter 0 = []
  | liveAfter k =
      let val xs = many (100000, [])
          val l = liveNow 3
      in (Int.toString (length xs) ^ " " ^ say l) :: liveAfter (k - 1) end
fun forHandler 0 = []
  | forHandler k =
      let val xs = many (100000, [])
          val l = liveNow 3 handle Fail _ => length xs
      in say l :: forHandler (k - 1) end
val () = print (String.concatWith "\n" (deadBefore 1 @ liveAfter 1 @ forHandler 1) ^ "\n")

fun collectAndRaise 0 = (Runtime.collect (); raise Fail "raised")
  | collectAndRaise n = collectAndRaise (n - 1)
fun afterHandler 0 = []
  | afterHandler k =
      let val xs = many (100000, [])
          val inside = liveNow 3 handle Fail _ => length xs
          val after = liveNow 3
      in (say inside ^ " " ^ say after) :: afterHandler (k - 1) end
fun beforeHandler 0 = []
  | beforeHandler k =
      let val before' = liveNow 3
          val xs = many (100000, [])
          val inside = liveNow 3 handle Fail _ => length xs
      in (say before' ^ " " ^ say inside) :: beforeHandler (k - 1) end
fun outerHandler 0 = []
  | outerHandler k =
      let val xs = many (100000, [])
          val l = (liveNow 3 handle Subscript => 0) handle Fail _ => length xs
      in say l :: outerHandler (k - 1) end
fun raised 0 = []
  | raised k =
      let val xs = many (100000, [])
          val n = collectAndRaise 3 handle Fail _ => length xs
      in Int.toString n :: raised (k - 1) end
fun raisedToOuter 0 = []
  | raisedToOuter k =
      let val xs = many (100000, [])
          val n = (collectAndRaise 3 handle Subscript => 0) handle Fail _ => length xs
      in Int.toString n :: raisedToOuter (k - 1) end
fun line (what, l) = print (what ^ ": " ^ String.concatWith ", " l ^ "\n")
val () = line ("in a handler's scope and after it", afterHandler 2)
val () = line ("before a handler's scope and in it", beforeHandler 2)
val () = line ("in an inner handler's scope", outerHandler 2)
val () = line ("raised into the handler", raised 2)
val () = line ("raised into the outer handler", raisedToOuter 2)
