(* Which backend serves the operations that wait (runevm --io): it is ready
   once it is asked after, and a fiber that sleeps wakes by it. *)
val () = print ((_prim "rt_io_backend" : unit -> string) ())
val slept = ref false
val woken = (let val w = Fiber.wait ()
             in ignore (Fiber.spawn (fn () => (OS.Process.sleep (Time.fromMilliseconds 1); slept := true; ignore (Fiber.unpark (w, ()))))); Fiber.park w end)
            handle Fail _ => (OS.Process.sleep (Time.fromMilliseconds 1); slept := true)   (* where the program has one fiber *)
val () = print (if !slept then ", and it slept\n" else ", and it did not sleep\n")
