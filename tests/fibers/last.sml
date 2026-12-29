(* The only thing that is to come from outside comes to one worker while another
   is about to sleep, having seen all others asleep: from then on nothing is to
   come, and yet a fiber will run, since the one that heard has still to make it
   ready. The other may not say that no fiber can run: it asks again while all
   stand still. One fiber sleeps, for so short a time that what it has woken
   before that is over at about the same time, and the other waits for it. *)
val times = 20000
val told = Atomic.new 0 and waits : unit Fiber.wait option Atomic.t = Atomic.new NONE
fun gives () = case Atomic.exchange (waits, NONE) of SOME w => ignore (Fiber.unpark (w, ())) | NONE => ()
fun tells k = if k = times then () else
  (ignore (Atomic.fetchAdd (told, 1)); gives (); OS.Process.sleep (Time.fromMicroseconds (IntInf.fromInt (k mod 50))); tells (k + 1))
fun hears k = if k = times then () else if Atomic.get told > k then hears (k + 1) else
  let val w = Fiber.wait () in Atomic.set (waits, SOME w); if Atomic.get told > k then gives () else (); Fiber.park w; hears k end
val _ = Fiber.spawn (fn () => tells 0)
val () = (hears 0; print (Int.toString (Atomic.get told) ^ " times\n"))
