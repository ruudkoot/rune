(* What fibers on several workers have in common stays one thing through the
   minor collections that the workers do together (docs/runtime.md, Workers):
   lists that several fibers make at once, whose elements all hold one ref and
   one array, of which each fiber writes a part. And then one fiber alone makes
   as much, while every other worker has nothing to do and helps nobody. An
   argument: how long the lists are. *)
val long = case CommandLine.arguments () of a :: _ => valOf (Int.fromString a) | [] => 500
val fibers = 8
val rounds = 6

val one = ref 0
val common = Array.array (fibers * rounds, 0)
fun made (0, l) = l
  | made (i, l) = made (i - 1, (one, i, common) :: l)
fun right l =
  let
    fun go (_, []) = true
      | go (i, (r, k, a) :: l) = r = one andalso k = i andalso a = common andalso go (i + 1, l)
  in length l = long andalso go (1, l) end

fun work me =
  let
    fun round (0, kept) = kept
      | round (k, kept) =
          let val l = made (long, [])
          in Array.update (common, me * rounds + k - 1, k); Fiber.yield (); round (k - 1, l :: kept) end
  in round (rounds, []) end

(* a cell that is filled once, as cells.sml has it *)
datatype state = Empty of unit Fiber.wait list | Full
fun wait c =
  let val k = Atomic.ticket c
  in case Atomic.value k of
       Full => ()
     | Empty ws =>
         let val w = Fiber.wait ()
         in if Atomic.compareAndSet (c, k, Empty (w :: ws)) then Fiber.park w else wait c end
  end
fun fill c =
  case Atomic.exchange (c, Full) of
    Empty ws => List.app (fn w => ignore (Fiber.unpark (w, ()))) ws
  | Full => ()

(* each looks through what it made once all have made theirs *)
val allMade = Atomic.new (Empty []) and gate = Atomic.new (Empty []) and looked = Atomic.new (Empty [])
val making = Atomic.new fibers and looking = Atomic.new fibers and good = Atomic.new 0
fun last (left, c) = if Atomic.fetchAdd (left, ~1) = 1 then fill c else ()
fun fiber me =
  let val kept = work me
  in
    last (making, allMade);
    wait gate;
    if List.all right kept andalso !one = 7 then ignore (Atomic.fetchAdd (good, 1)) else ();
    last (looking, looked)
  end
val () = List.app (fn me => ignore (Fiber.spawn (fn () => fiber me))) (List.tabulate (fibers, fn i => i))
val () = wait allMade
val () = one := 7
val () = fill gate
val () = wait looked
val () = print (Int.toString (Atomic.get good) ^ " of " ^ Int.toString fibers ^ " are right\n")
val () = print ("the parts: " ^ Int.toString (Array.foldl op + 0 common) ^ "\n")

(* alone *)
val kept = work 0
val () = print ("alone: " ^ Bool.toString (List.all right kept) ^ "\n")
