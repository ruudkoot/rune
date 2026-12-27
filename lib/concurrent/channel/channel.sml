(* Channel: a rendezvous.

   Implements: CHANNEL *)
structure Channel :> CHANNEL where type 'a channel = 'a ChannelRep.channel =
struct
  open ChannelRep
  fun send (Channel {lock, receivers, senders, ...}, x) =
    let val was = Lock.mask ()
    in
      Lock.acquire lock;
      if give (receivers, x) then (Lock.release lock; Lock.unmask was)
      else
        let val w = Fiber.wait () val place = Line.place ()
        in
          Line.add (senders, (x, fn () => Fiber.unpark (w, ())), place);
          Lock.release lock;
          Line.park (w, place, was)
        end
    end
  fun receive (Channel {lock, receivers, senders, ...}) =
    let val was = Lock.mask ()
    in
      Lock.acquire lock;
      case get senders of
        SOME x => (Lock.release lock; Lock.unmask was; x)
      | NONE =>
          let val w = Fiber.wait () val place = Line.place ()
          in
            Line.add (receivers, fn x => Fiber.unpark (w, x), place);
            Lock.release lock;
            Line.park (w, place, was)
          end
    end
end
