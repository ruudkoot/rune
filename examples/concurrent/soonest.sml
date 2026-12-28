(* The first of several things, and what becomes of the others.

   What to look at: who waits here says for what and how long in one place, and
   the work itself knows of no limit. What was not the first is over by the time
   the answer is there. A choice (`Event.select`) takes back the offers that it
   did not need. A scope (`Scope`) cancels its fibers, which raises
   `SML90.Interrupt` where they wait, so that each may put away what it has:
   here it says its name. *)
structure Soonest =
struct
  fun milliseconds n = Time.fromMilliseconds (Int.toLarge n)
  val minute = milliseconds 60000

  (* The names of those that began to wait, and of those that were told that it
     is of no use any more. Who handles the interrupt raises it again: it is not
     for this function to say that the fiber goes on. *)
  val began = Mailbox.new () and told = Mailbox.new ()
  fun waiting (name, wait) =
    (Mailbox.send (began, name); wait ()) handle SML90.Interrupt => (Mailbox.send (told, name); raise SML90.Interrupt)
  fun all mailbox = case Mailbox.tryReceive mailbox of SOME name => name :: all mailbox | NONE => []
  fun among names name = List.exists (fn n => n = name) names

  (* A choice between what comes on a channel and a time. *)
  fun next (channel, limit) =
    Event.select [Event.receive channel, Event.wrap (Event.after limit, fn () => "nothing")]

  fun choice () =
    let val basket = Channel.new ()
    in
      Scope.run (fn s =>
        (Scope.fork (s, fn () => List.app (fn fruit => Channel.send (basket, fruit)) ["an apple", "a pear"]);
         print ("within a minute: " ^ next (basket, minute) ^ "\n");
         print ("within a minute: " ^ next (basket, minute) ^ "\n");
         print ("within a fiftieth of a second: " ^ next (basket, milliseconds 20) ^ "\n");
         (* the offer of a moment ago is not there to take it *)
         Scope.fork (s, fn () => Channel.send (basket, "a plum"));
         print ("within a minute: " ^ next (basket, minute) ^ "\n")))
    end

  (* Three that wait for what does not come, each for something else, and a time
     by which they are to be done. *)
  fun deadline () =
    let
      val never = Channel.new () and promise = Promise.new ()
      val result =
        Scope.runUntil (Time.+ (Runtime.clock (), milliseconds 20), fn s =>
          (Scope.fork (s, fn () => waiting ("sleeper", fn () => OS.Process.sleep minute));
           Scope.fork (s, fn () => waiting ("receiver", fn () => Channel.receive never));
           Scope.fork (s, fn () => waiting ("reader", fn () => Promise.await promise));
           "done"))
        handle Scope.Deadline => "not done"
      val told = all told
    in
      print ("three that wait, and a fiftieth of a second: " ^ result ^ "\n");
      print ("those that had begun were told: " ^ Bool.toString (List.all (among told) (all began)) ^ "\n")
    end

  (* Three that are asked the same, and one answer is enough. The near one has it
     when the two others have been asked too. *)
  fun first () =
    let
      fun far name () = waiting (name, fn () => (OS.Process.sleep minute; name))
      fun near () = (ignore (Mailbox.receive began); ignore (Mailbox.receive began); "the near one")
      val answer = Scope.first [far "the far one", near, far "the farther one"]
      val told = all told
    in
      print ("the first answer is of " ^ answer ^ "\n");
      List.app (fn name => print (name ^ " was " ^ (if among told name then "" else "not ") ^ "told\n")) ["the far one", "the farther one"]
    end

  val () = (choice (); deadline (); first ())
end
