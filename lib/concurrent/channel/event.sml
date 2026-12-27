(* Event: a choice between channels and times.

   A synchronisation looks at its branches one after the other. Where none can
   happen it takes the locks of all its channels, looks once more and gets in
   line at each: whoever comes to one of them finds it at all or at none, and no
   fiber has to take a wait back. Every synchronisation takes the locks in the
   order of the channels' numbers, so that no two wait for each other's.

   The first look asks how many wait at a channel (`Line.none`) before it takes
   the lock, or does not take it. That races with a fiber that gets in line or
   out of it on another worker: a plain `ref` of an integer is read while
   another writes it, and the read gives some value that was written there, the
   last or an older one. It decides nothing but where to look:
   * It says that somebody waits, and nobody does any more: the lock was taken
     for nothing, and what is in the line under it is what counts.
   * It says that nobody waits, and somebody does: the branch is passed over, and
     the second look finds it. That one is under the lock, which the other fiber
     has let go after it got in line, and taking a lock is seeing what was
     written before it was let go. If the other comes only after the second
     look, it takes the lock after this fiber and finds it in line.
   So the wait is begun on what was seen under all the locks and on nothing
   else. Without the second look a fiber that came between the first and the
   locks would wait at one side of a channel while this one waits at the other.

   Implements: EVENT *)
structure Event :> EVENT where type 'a channel = 'a ChannelRep.channel =
struct
  structure C = ChannelRep
  type 'a channel = 'a C.channel

  datatype 'a branch =
      (* how many wait on the other side; for who holds the lock, what it does
         where one does, and how it gets in line with what gives this fiber
         what it is to do *)
      Meet of {lock : Lock.lock, there : Line.count, look : unit -> (unit -> 'a) option,
               enter : ((unit -> 'a) -> bool) * Line.place -> unit}
    | Now of unit -> 'a
      (* the time it comes at, of a synchronisation that begins now; none where
         that is past what a time can be *)
    | Time of {from : Time.time -> Time.time option, act : unit -> 'a}
  (* the locks in the order of their numbers, each once; the branches as they
     were given *)
  datatype 'a event = Event of {locks : (int * Lock.lock) list, branches : 'a branch list}

  fun send (C.Channel {number, lock, receivers, senders}, x) =
    Event {locks = [(number, lock)],
           branches = [Meet {lock = lock, there = Line.count receivers,
                             look = fn () => if C.give (receivers, x) then SOME (fn () => ()) else NONE,
                             enter = fn (give, place) => Line.add (senders, C.MaySend (x, fn () => give (fn () => ())), place)}]}
  fun receive (C.Channel {number, lock, receivers, senders}) =
    Event {locks = [(number, lock)],
           branches = [Meet {lock = lock, there = Line.count senders,
                             look = fn () => case C.get senders of NONE => NONE | SOME x => SOME (fn () => x),
                             enter = fn (give, place) => Line.add (receivers, C.MayReceive (fn x => give (fn () => x)), place)}]}
  fun always x = Event {locks = [], branches = [Now (fn () => x)]}
  val never = Event {locks = [], branches = []}
  fun at t = Event {locks = [], branches = [Time {from = fn _ => SOME t, act = fn () => ()}]}
  fun after d = Event {locks = [], branches = [Time {from = fn now => SOME (Time.+ (now, d)) handle Time.Time => NONE, act = fn () => ()}]}

  fun wrap (Event {locks, branches}, f) =
    let
      fun one (Meet {lock, there, look, enter}) =
            Meet {lock = lock, there = there, look = fn () => case look () of NONE => NONE | SOME act => SOME (fn () => f (act ())),
                  enter = fn (give, place) => enter (fn act => give (fn () => f (act ())), place)}
        | one (Now act) = Now (fn () => f (act ()))
        | one (Time {from, act}) = Time {from = from, act = fn () => f (act ())}
    in Event {locks = locks, branches = List.map one branches} end

  fun merge ([], locks) = locks
    | merge (locks, []) = locks
    | merge (l as (one as (i : int, _)) :: r, m as (other as (j, _)) :: s) =
        if i < j then one :: merge (r, m) else if i > j then other :: merge (l, s) else one :: merge (r, s)
  fun choose events =
    Event {locks = List.foldr (fn (Event {locks, ...}, all) => merge (locks, all)) [] events,
           branches = List.concat (List.map (fn Event {branches, ...} => branches) events)}

  fun sync (Event {locks, branches}) =
    let
      val was = Lock.mask ()
      (* the locks before that of the number n let go *)
      fun back ((i, lock) :: rest, n) = if i = n then () else (Lock.release lock; back (rest, n))
        | back ([], _) = ()
      fun acquire [] = ()
        | acquire ((n, lock) :: rest) =
            (if Lock.tryAcquire lock then ()
             else Lock.acquire (lock, true) handle e => (back (locks, n); Lock.unmask was; raise e);
             acquire rest)
      fun release [] = () | release ((_, lock) :: rest) = (Lock.release lock; release rest)
      (* the first branch that can happen, or the first time to come; each
         lock taken for its branch, but where all of them are held *)
      datatype 'a found = Act of unit -> 'a | Until of Time.time * (unit -> 'a) | Nothing
      fun look ([], _, _, found) = found
        | look (Meet {lock, there, look = meet, ...} :: rest, held, now, found) =
            if Line.none there then look (rest, held, now, found)
            else
              let
                val () = if held then () else Lock.acquire (lock, was)
                val act = meet ()
                val () = if held then () else Lock.release lock
              in case act of SOME act => Act act | NONE => look (rest, held, now, found) end
        | look (Now act :: _, _, _, _) = Act act
        | look (Time {from, act} :: rest, held, now, found) =
            let val now = case now of NONE => Runtime.clock () | SOME now => now
            in
              case from now of
                NONE => look (rest, held, SOME now, found)
              | SOME t =>
                  if Time.<= (t, now) then Act act
                  else
                    look (rest, held, SOME now,
                          case found of
                            Until (first, _) => if Time.< (t, first) then Until (t, act) else found
                          | _ => Until (t, act))
            end
      fun enter ([], _, _) = ()
        | enter (Meet {enter = add, ...} :: rest, give, place) = (add (give, place); enter (rest, give, place))
        | enter (_ :: rest, give, place) = enter (rest, give, place)
      fun wait () =
        case (acquire locks; look (branches, true, NONE, Nothing)) of
          Act act => (release locks; Lock.unmask was; act ())
        | found =>
            let
              val w = Fiber.wait () val place = Line.place ()
              val () = enter (branches, fn act => Fiber.unpark (w, act), place)
              val () = release locks
              val act =
                case found of
                  Until (t, late) => getOpt (Line.parkUntil (w, t, place, was), late)
                | _ => Line.park (w, place, was)
            in act () end
    in
      case locks of
        [] => wait ()
      | [_] => wait ()
      | _ => (case look (branches, false, NONE, Nothing) of Act act => (Lock.unmask was; act ()) | _ => wait ())
    end
  fun select events = sync (choose events)
end
