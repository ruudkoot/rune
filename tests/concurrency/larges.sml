(* Large objects that fibers on several workers make at the same time: each
   takes its own from the system and hangs it on the list that all have
   (runtime/gc/los.c). A fiber fills its arrays and strings with a number of
   its own, keeps the last few and reads them again; how many it found
   otherwise is added to one count, which the last to end hands over. *)
datatype state = Empty of unit Fiber.wait list | Full
val fibers = 12 and rounds = 12
val bad = Atomic.new 0 and left = Atomic.new fibers and over = Atomic.new (Empty [])
fun ended () =
  if Atomic.fetchAdd (left, ~1) > 1 then ()
  else case Atomic.exchange (over, Full) of Empty ws => List.app (fn w => ignore (Fiber.unpark (w, ()))) ws | Full => ()
fun wait () =
  let val k = Atomic.ticket over
  in case Atomic.value k of
       Full => ()
     | Empty ws => let val w = Fiber.wait () in if Atomic.compareAndSet (over, k, Empty (w :: ws)) then Fiber.park w else wait () end
  end

fun mine (n, (a, s)) =
  Array.length a = 2000 andalso Array.all (fn x => x = [n]) a
  andalso size s = 10000 andalso CharVector.all (fn c => c = Char.chr (n mod 256)) s
fun make n = (Array.tabulate (2000, fn _ => [n]), CharVector.tabulate (10000, fn _ => Char.chr (n mod 256)))
fun work k =
  let
    fun go (i, kept) =
      if i = rounds then ()
      else
        let
          val n = k * rounds + i
          val kept = (n, make n) :: (if length kept = 3 then List.take (kept, 2) else kept)
        in
          if List.all mine kept then () else ignore (Atomic.fetchAdd (bad, 1));
          go (i + 1, kept)
        end
  in go (0, []); ended () end
val () = List.app (fn k => ignore (Fiber.spawn (fn () => work k))) (List.tabulate (fibers, fn k => k))
val () = wait ()
val () = print (Int.toString (Atomic.get bad) ^ " of " ^ Int.toString (fibers * rounds) ^ " broken\n")
