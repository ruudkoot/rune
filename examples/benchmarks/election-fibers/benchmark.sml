(* The election of shared/concurrent-election.sml by actors: a fiber for each
   member, with a mailbox that the one before it sends to. All members begin at
   once and are over when they have heard who won. *)
structure Benchmark =
struct
  structure Mailbox = Fibers.Mailbox

  val name = "election-fibers"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val fibers = Election.members (name, fibers)
      fun election (e, part) =
        let
          val number = Election.number (fibers, e)
          val boxes : Election.message Mailbox.mailbox vector = Vector.tabulate (fibers, fn _ => Mailbox.new ())
          fun member me =
            let
              val mine = number me
              val inp = Vector.sub (boxes, me)
              val out = Vector.sub (boxes, (me + 1) mod fibers)
              fun go part =
                let
                  val message = Mailbox.receive inp
                  val (next, part) = Election.receive (me, grain, mine, message, part)
                in
                  case next of SOME message => Mailbox.send (out, message) | NONE => ();
                  case message of Election.Winner _ => part | Election.Number _ => go part
                end
            in Mailbox.send (out, Election.Number mine); go Election.none end
        in List.foldl Election.plus part (Fibers.each (fibers, member)) end
      fun all (e, part) = if e = size then part else all (e + 1, election (e, part))
    in Election.result (fibers, size, all (0, Election.none)) end
end
