(* A soft heap limit the program names with Runtime.catchHeapLimit (2 MiB,
   below the --heap-limit of its .vmargs, 8 MiB, which also starts the heap
   at 1 MiB, below the soft limit) raises the exception it
   asked for at the next call once a full collection leaves more than that
   live (docs/runtime.md, Limits a program catches). A loop conses live
   data onto a ref; the handler drops it, checks values made before, and the
   program arms the limit again: six rounds. Then a round under
   Runtime.maskInterrupt true, which holds the exception until the mask
   goes, and one not armed, which goes past the soft limit. The loop stops
   of itself at 4,000 rounds, about 10 MB, so that a run where the limit is
   not caught ends. *)
exception HeapLimit
val soft = 2 * 1024 * 1024
val bad = ref 0
fun check (name, got, want) =
  if got = want then () else (bad := !bad + 1; print ("FAIL " ^ name ^ ": " ^ got ^ " want " ^ want ^ "\n"))
val hoard = ref ([] : int list list)
fun grow (i, n) = if i = n then () else (hoard := List.tabulate (100, fn j => i + j) :: !hoard; grow (i + 1, n))
fun round k =
  let
    val keep = (k, "k" ^ Int.toString k, List.tabulate (10, fn j => j * k), real k + 0.25)
    val armed = Runtime.catchHeapLimit (soft, HeapLimit)
    val got = (grow (0, 4000); "not caught") handle HeapLimit =>
                (hoard := [];
                 "caught " ^ #2 keep ^ " " ^ Int.toString (List.foldl op+ 0 (#3 keep)) ^ " " ^ Real.toString (#4 keep))
  in
    hoard := [];
    Runtime.collect ();
    check ("round " ^ Int.toString k, Bool.toString armed ^ " " ^ got,
           "true caught k" ^ Int.toString k ^ " " ^ Int.toString (45 * k) ^ " " ^ Real.toString (real k + 0.25))
  end
val () = List.app round (List.tabulate (6, fn k => k))
(* masked: the limit passed at a full collection, the exception held, and raised as the mask goes *)
val reached = ref false
val masked =
  let val armed = Runtime.catchHeapLimit (soft, HeapLimit)
      val was = Runtime.maskInterrupt true
  in
    (grow (0, 1200); Runtime.collect (); reached := true;
     ignore (Runtime.maskInterrupt was); "not raised by the mask")
    handle HeapLimit => (hoard := []; Bool.toString armed ^ " raised as the mask went: " ^ Bool.toString (!reached))
  end
val () = check ("masked", masked, "true raised as the mask went: true")
val () = check ("the mask gone", Bool.toString (Runtime.maskInterrupt false), "false")
(* not armed: the program goes on past the soft limit *)
val () = (hoard := []; grow (0, 1200); Runtime.collect (); check ("not armed", Int.toString (length (!hoard)), "1200"); hoard := [])
val () = check ("refused: nothing", Bool.toString (Runtime.catchHeapLimit (0, HeapLimit)), "false")
val () = print ("7 soft heap limits caught, " ^ Int.toString (!bad) ^ " wrong\n")
