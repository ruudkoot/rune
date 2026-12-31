(* The first time that the program's first fiber waits, it sleeps: its worker
   has had it from the start, though no queue has given it to that one
   (runtime/world.c, world_make), and so nobody has woken it as it lets go
   (runtime/scheduler.c, sched_leaves). A first wait of Fiber.park's would not
   ask (parks_at_once): alone_waits.sml. *)
val _ = Fiber.spawn (fn () => ())
val from = Runtime.clock ()
val () = OS.Process.sleep (Time.fromMilliseconds 50)
val slept = Time.- (Runtime.clock (), from)
val () = print (if Time.< (slept, Time.fromMilliseconds 50) then "WRONG: woken after " ^ Time.toString slept ^ " s\n" else "slept as long as it asked\n")
