(* Actor: a cell with the messages that came, the newest first, or with the wait
   of the actor where it waits for one; and the messages that the actor has
   taken from there, which no other fiber comes near.

   Nobody needs a lock: a sender changes the cell in one step, and so does the
   actor. A wait that has ended may be left in the cell, by an interrupt or a
   time. Who sends to it takes it out, is refused, and sends again.

   An actor that catches the user's interrupt may have it raised at any call. So
   there is none between where it takes messages out of the cell, or one of
   those it has, and where it puts them down or returns with them.

   Implements: ACTOR *)
structure Actor :> ACTOR =
struct
  datatype 'm inbox = Came of 'm list | Waits of 'm Fiber.wait
  datatype 'm actor =
    Actor of {inbox : 'm inbox Atomic.t, owner : Fiber.fiber option ref,
              newest : 'm list ref, taken : 'm list ref}   (* the newest first, after all that are taken; the oldest first *)
  fun new owner = Actor {inbox = Atomic.new (Came []), owner = ref owner, newest = ref [], taken = ref []}
  fun self () = new (SOME (Fiber.self ()))
  fun spawn behaviour =
    let val actor as Actor {owner, ...} = new NONE
    in ignore (Fiber.spawn (fn () => (owner := SOME (Fiber.self ()); behaviour actor))); actor end

  fun send (actor as Actor {inbox, ...}, m) =
    let val seen = Atomic.ticket inbox
    in
      case Atomic.value seen of
        Came ms => if Atomic.compareAndSet (inbox, seen, Came (m :: ms)) then () else send (actor, m)
      | Waits w =>
          (* the actor is out of the cell, and has to be given the message *)
          let
            val was = Runtime.maskInterrupt true
            val given = Atomic.compareAndSet (inbox, seen, Came []) andalso Fiber.unpark (w, m)
          in if given then () else send (actor, m); ignore (Runtime.maskInterrupt was) end
    end

  (* a message that was given as an exception came stays *)
  fun sleep (taken, w, until) =
    (case until of NONE => SOME (Fiber.park w) | SOME t => Fiber.parkUntil (w, t))
    handle e =>
      ((case Fiber.parkUntil (w, Time.zeroTime) of SOME m => taken := [m] | NONE => ()) handle Fail _ => (); raise e)
  (* the next message where `taken` has none, NONE where the time came *)
  fun next (actor as Actor {inbox, newest, taken, ...}, until) =
    case !newest of
      [] =>
        let val seen = Atomic.ticket inbox
        in
          case Atomic.value seen of
            Came (_ :: _) =>
              (case Atomic.exchange (inbox, Came []) of
                 Came [m] => SOME m
               | Came ms => (newest := ms; next (actor, until))
               | Waits _ => next (actor, until))
          | _ =>
              let val w = Fiber.wait ()
              in if Atomic.compareAndSet (inbox, seen, Waits w) then sleep (taken, w, until) else next (actor, until) end
        end
    | ms =>
        (case List.rev ms of
           m :: rest => (newest := []; taken := rest; SOME m)
         | [] => next (actor, until))
  fun mine owner = case !owner of SOME f => f = Fiber.self () | NONE => false
  fun receiving (actor as Actor {owner, taken, ...}, until) =
    if mine owner then case !taken of m :: rest => (taken := rest; SOME m) | [] => next (actor, until)
    else raise Fail "Actor.receive: the actor is another fiber"

  fun receive actor = case receiving (actor, NONE) of SOME m => m | NONE => raise Fail "Actor.receive"
  fun receiveUntil (actor, t) = receiving (actor, SOME t)
end
