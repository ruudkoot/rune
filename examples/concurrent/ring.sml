(* An election in a ring of actors: each has a number, knows the next actor and
   nothing else, and in the end all know who has the greatest number.

   What to look at: an actor is a function that receives a message, does what it
   says and goes on with what it knows then. It shares nothing with the others,
   so there is nothing to lock. All begin at once, and which message goes first
   no one can say; yet who wins and how many messages it takes are the same
   each time.

   Each sends its number to the next. A number goes on from an actor with a
   smaller one and stops at an actor with a greater one, so only the greatest
   comes home. Its actor has won, and says so to the next, and that goes round
   too. *)
structure Ring =
struct
  datatype message = Number of int | Winner of int

  (* what an actor of the ring does, and the winner and how many messages it had,
     which it puts into `heard` *)
  fun member (number, next, heard) self =
    let
      fun play messages =
        case Actor.receive self of
          Number n =>
            (if n > number then Actor.send (next, Number n)
             else if n = number then Actor.send (next, Winner number)
             else ();
             play (messages + 1))
        | Winner n =>
            (if n = number then () else Actor.send (next, Winner n);
             Mailbox.send (heard, (n, messages + 1)))
    in Actor.send (next, Number number); play 0 end

  (* The winner, whether all say the same, and the messages. An actor is made
     with the one after it, so the last is made first; and what comes after
     the last is the program itself, which takes part and so closes the ring. *)
  fun election numbers =
    let
      val heard = Mailbox.new ()
      val me = Actor.self ()
      val second = List.foldr (fn (number, next) => Actor.spawn (member (number, next, heard))) me (tl numbers)
      val () = member (hd numbers, second, heard) me
      val all = List.map (fn _ => Mailbox.receive heard) numbers
      val winner = #1 (hd all)
    in (winner, List.all (fn (n, _) => n = winner) all, List.foldl (fn ((_, messages), sum) => messages + sum) 0 all) end

  fun show (what, numbers) =
    let val (winner, agreed, messages) = election numbers
    in
      print (what ^ ": " ^ Int.toString winner ^ (if agreed then " wins, and all say so, after " else " wins for some, after ")
             ^ Int.toString messages ^ " messages\n")
    end

  val size = 100
  val () = show ("numbers that rise", List.tabulate (size, fn i => i))
  val () = show ("numbers that fall", List.tabulate (size, fn i => size - 1 - i))
  val () = show ("numbers in disorder", List.tabulate (size, fn i => i * 37 mod size))
end
