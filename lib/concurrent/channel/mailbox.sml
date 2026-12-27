(* Mailbox: a queue in two lists, and who waits for it to have something.

   Implements: MAILBOX *)
structure Mailbox :> MAILBOX =
struct
  datatype 'a mailbox =
    Mailbox of {lock : Lock.lock, front : 'a list ref, back : 'a list ref, receivers : 'a Fiber.wait Line.line}
  fun new () = Mailbox {lock = Lock.new (), front = ref [], back = ref [], receivers = Line.new ()}

  (* for who holds the lock *)
  fun giveOne (receivers, x) =
    case Line.take receivers of
      NONE => false
    | SOME w => Fiber.unpark (w, x) orelse giveOne (receivers, x)
  fun give (receivers, x) = not (Line.isEmpty receivers) andalso giveOne (receivers, x)
  fun get (front, back) =
    case !front of
      x :: rest => (front := rest; SOME x)
    | [] =>
        (case !back of
           [] => NONE
         | [x] => (back := []; SOME x)
         | xs => (back := []; front := List.rev xs; get (front, back)))

  fun send (Mailbox {lock, back, receivers, ...}, x) =
    let val was = Lock.mask ()
    in
      Lock.acquire (lock, was);
      if give (receivers, x) then () else back := x :: !back;
      Lock.release lock;
      Lock.unmask was
    end
  (* what is there, or what `park` makes of a wait in line for it *)
  fun next (Mailbox {lock, front, back, receivers}, there, park) =
    let val was = Lock.mask ()
    in
      Lock.acquire (lock, was);
      case get (front, back) of
        SOME x => (Lock.release lock; Lock.unmask was; there x)
      | NONE =>
          let val w = Fiber.wait () val place = Line.place ()
          in Line.add (receivers, w, place); Lock.release lock; park (w, place, was) end
    end
  fun receive m = next (m, fn x => x, Line.park)
  fun receiveUntil (m, t) = next (m, SOME, fn (w, place, was) => Line.parkUntil (w, t, place, was))
  fun tryReceive (Mailbox {lock, front, back, ...}) =
    let val was = Lock.mask () val () = Lock.acquire (lock, was) val x = get (front, back)
    in Lock.release lock; Lock.unmask was; x end
end
