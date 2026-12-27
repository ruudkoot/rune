(* Implements: NET_LOOP

   A loop keeps, for each socket it waits on, the operations waiting to
   read and to write, in order; the socket is watched by the driver's
   poller for the directions that have one, and only while they have one,
   so that the poller is changed only when a queue empties or fills
   (docs/plans/lib/net.md, D5). An operation is tried when it is begun, if
   none is ahead of it, and again whenever its socket is ready; readiness
   is a hint, and an operation that would wait waits again. Timers are a
   binary heap on the driver's clock. *)
structure NetLoop :> NET_LOOP =
struct
  structure E = NetError

  datatype ticket = Ticket of unit -> unit

  (* an operation waiting on a socket: `try` attempts it and says whether
     it finished (having said so to its function); `fail` ends it with an
     error; a paused one wants no readiness *)
  type work = {alive : bool ref, paused : bool ref, eager : bool, try : unit -> bool, fail : E.error -> unit}

  type entry = {sock : int, token : int, readers : work Queue.t ref, writers : work Queue.t ref, interest : int ref}

  (* tables keyed by an int *)
  structure Table =
  struct
    type 'a t = {buckets : (int * 'a) list array ref, count : int ref}
    fun new () : 'a t = {buckets = ref (Array.array (64, [])), count = ref 0}
    fun slot (b, k) = (k mod Array.length b + Array.length b) mod Array.length b
    fun find ({buckets, ...} : 'a t, k) =
      Option.map #2 (List.find (fn (k', _) => k' = k) (Array.sub (!buckets, slot (!buckets, k))))
    fun remove ({buckets, count} : 'a t, k) =
      let val i = slot (!buckets, k)
          val l = Array.sub (!buckets, i)
          val l' = List.filter (fn (k', _) => k' <> k) l
      in if length l' < length l then (Array.update (!buckets, i, l'); count := !count - 1) else () end
    fun insert (t as {buckets, count} : 'a t, k, v) =
      let
        val () = remove (t, k)
        val () =
          if !count >= 2 * Array.length (!buckets) then
            let
              val old = !buckets
              val bigger = Array.array (2 * Array.length old, [])
            in
              Array.app (List.app (fn (k', v') => Array.update (bigger, slot (bigger, k'), (k', v') :: Array.sub (bigger, slot (bigger, k')))))
                        old;
              buckets := bigger
            end
          else ()
        val i = slot (!buckets, k)
      in Array.update (!buckets, i, (k, v) :: Array.sub (!buckets, i)); count := !count + 1 end
  end

  type timer = {at : Time.time, seq : int, alive : bool ref, fire : unit -> unit}

  datatype loop = Loop of {driver : NetDriver.t,
                           poller : NetDriver.poller option ref,
                           byHandle : entry Table.t,
                           byToken : entry Table.t,
                           nextToken : int ref,
                           heap : timer array ref,
                           heapSize : int ref,
                           seq : int ref,
                           liveTimers : int ref,
                           ops : int ref,
                           front : (unit -> unit) list ref,
                           back : (unit -> unit) list ref,
                           watched : int ref,
                           stopped : bool ref}

  val dummyTimer : timer = {at = Time.zeroTime, seq = 0, alive = ref false, fire = fn () => ()}

  fun create () =
    Loop {driver = NetDriver.current (), poller = ref NONE, byHandle = Table.new (), byToken = Table.new (),
          nextToken = ref 0, heap = ref (Array.array (16, dummyTimer)), heapSize = ref 0, seq = ref 0,
          liveTimers = ref 0, ops = ref 0, front = ref [], back = ref [], watched = ref 0, stopped = ref false}

  fun stop (Loop {stopped, ...}) = stopped := true
  fun pending (Loop {liveTimers, ops, ...}) = !liveTimers + !ops

  fun defer (Loop {back, ...}, f) = back := f :: !back

  fun pollerOf (Loop {driver, poller, ...}) =
    case !poller of
      SOME p => p
    | NONE => let val p = #poller driver () in poller := SOME p; p end

  (* The loop's time is its driver's (R8), whichever driver is current when
     it is asked. *)
  fun clock (Loop {driver, ...}) = #now driver ()
  fun later (l, d) = Time.+ (clock l, d)
  fun passed (l, deadline) =
    case NetDeadline.instant deadline of
      NONE => false
    | SOME i => not (Time.< (clock l, i))

  (* ---- timers *)
  fun before' (a : timer, b : timer) = Time.< (#at a, #at b) orelse (#at a = #at b andalso #seq a < #seq b)
  fun heapPush (Loop {heap, heapSize, ...}, t) =
    let
      val () = if !heapSize = Array.length (!heap) then
                 let val bigger = Array.array (2 * !heapSize, dummyTimer)
                 in Array.copy {src = !heap, dst = bigger, di = 0}; heap := bigger end
               else ()
      val h = !heap
      fun up i =
        if i = 0 then Array.update (h, 0, t)
        else
          let val parent = (i - 1) div 2
          in if before' (t, Array.sub (h, parent)) then (Array.update (h, i, Array.sub (h, parent)); up parent)
             else Array.update (h, i, t)
          end
    in up (!heapSize); heapSize := !heapSize + 1 end
  fun heapPop (Loop {heap, heapSize, ...}) =
    let
      val h = !heap
      val top = Array.sub (h, 0)
      val n = !heapSize - 1
      val last = Array.sub (h, n)
      fun down i =
        let
          val l = 2 * i + 1 and r = 2 * i + 2
          val smallest = if l < n andalso before' (Array.sub (h, l), last) then l else ~1
          val smallest = if r < n andalso before' (Array.sub (h, r), if smallest < 0 then last else Array.sub (h, smallest))
                         then r else smallest
        in
          if smallest < 0 then Array.update (h, i, last)
          else (Array.update (h, i, Array.sub (h, smallest)); down smallest)
        end
    in heapSize := n; Array.update (h, n, dummyTimer); if n > 0 then down 0 else (); top end
  fun heapTop (Loop {heap, heapSize, ...}) = if !heapSize = 0 then NONE else SOME (Array.sub (!heap, 0))

  fun addTimer (l as Loop {seq, liveTimers, ...}, at, fire) =
    let val alive = ref true
    in
      seq := !seq + 1;
      liveTimers := !liveTimers + 1;
      heapPush (l, {at = at, seq = !seq, alive = alive, fire = fire});
      alive
    end
  fun killTimer (Loop {liveTimers, ...}, alive) = if !alive then (alive := false; liveTimers := !liveTimers - 1) else ()

  fun after (l, d, f) =
    let
      val at = later (l, d)
      val a = addTimer (l, at, fn () => f ())
    in Ticket (fn () => killTimer (l, a)) end

  fun every (l, d, f) =
    let
      val current = ref (ref false)
      fun arm () =
        let val at = later (l, d)
        in current := addTimer (l, at, fn () => (arm (); f ())) end
    in arm (); Ticket (fn () => killTimer (l, !current)) end

  (* the timers due now, fired *)
  fun fireTimers (l as Loop {liveTimers, ...}) =
    case heapTop l of
      NONE => ()
    | SOME t =>
        if not (!(#alive t)) then (ignore (heapPop l); fireTimers l)
        else if Time.< (clock l, #at t) then ()
        else (ignore (heapPop l); #alive t := false; liveTimers := !liveTimers - 1; #fire t (); fireTimers l)

  fun nextTimer l =
    case heapTop l of
      NONE => NONE
    | SOME t => if !(#alive t) then SOME (#at t) else (ignore (heapPop l); nextTimer l)

  (* ---- entries *)
  fun alive (op' : work) = !(#alive op')
  fun queueWants (q : work Queue.t) =
    case Queue.dequeue q of
      NONE => false
    | SOME (w, rest) => if alive w andalso not (!(#paused w)) then true else queueWants rest
  fun queueHasAlive (q : work Queue.t) =
    case Queue.dequeue q of
      NONE => false
    | SOME (w, rest) => if alive w then true else queueHasAlive rest

  fun updateInterest (l as Loop {watched, ...}, e : entry) =
    let
      val want = (if queueWants (!(#readers e)) then NetDriver.readable else 0)
                 + (if queueWants (!(#writers e)) then NetDriver.writable else 0)
    in
      if want <> !(#interest e) then
        (if !(#interest e) = 0 then watched := !watched + 1 else ();
         if want = 0 then watched := !watched - 1 else ();
         #interest e := want;
         #update (pollerOf l) (#sock e, want, #token e))
      else ()
    end

  (* the queue's operations tried in order, until one would wait *)
  fun processQueue (queue : work Queue.t ref) =
    let
      fun go (q, pausedRev) =
        case Queue.dequeue q of
          NONE => queue := Queue.fromList (List.rev pausedRev)
        | SOME (w, rest) =>
            if not (alive w) then go (rest, pausedRev)
            else if !(#paused w) then go (rest, w :: pausedRev)
            else if #try w () then go (rest, pausedRev)
            else
              case pausedRev of
                [] => queue := q
              | _ => queue := Queue.fromList (List.revAppend (pausedRev, Queue.toList q))
    in go (!queue, []) end

  fun process (l, e : entry, readerSide) =
    (processQueue (if readerSide then #readers e else #writers e); updateInterest (l, e))

  fun removeEntry (l as Loop {byHandle, byToken, watched, ...}, e : entry) =
    (if !(#interest e) <> 0 then ((#update (pollerOf l) (#sock e, 0, #token e) handle E.Error _ => ());
                                  watched := !watched - 1; #interest e := 0)
     else ();
     Table.remove (byHandle, #sock e);
     Table.remove (byToken, #token e))

  fun closedError () = {kind = E.Closed, operation = "loop", address = NONE, transferred = 0}

  (* the entry of a handle; `hook` registers what closing the socket does *)
  fun entryOf (l as Loop {byHandle, byToken, nextToken, ...}, h, hook) =
    case Table.find (byHandle, h) of
      SOME e => e
    | NONE =>
        let
          val token = !nextToken
          val () = nextToken := (token + 1) mod 1073741824
          val e = {sock = h, token = token, readers = ref Queue.empty, writers = ref Queue.empty, interest = ref 0}
          fun onClose () =
            let val ops = Queue.toList (!(#readers e)) @ Queue.toList (!(#writers e))
            in removeEntry (l, e); List.app (fn w => if alive w then #fail w (closedError ()) else ()) ops end
        in
          Table.insert (byHandle, h, e);
          Table.insert (byToken, token, e);
          hook onClose;
          e
        end

  (* A request of the function k: it completes once (its function called
     in run); cleanup runs where it fails. *)
  fun newRequest (l as Loop {ops, ...}, k : 'a E.outcome -> unit, cleanup : unit -> unit) =
    let
      val live = ref true
      val () = ops := !ops + 1
      fun complete outcome =
        if !live then (live := false; ops := !ops - 1; defer (l, fn () => k outcome)) else ()
      fun fail e = if !live then (cleanup (); complete (E.Failed e)) else ()
    in (live, complete, fail) end

  (* an operation of a request: attempt gives SOME result when done, NONE
     where it would wait *)
  fun opOf ((live, complete, fail), eager, attempt) : work =
    {alive = live, paused = ref false, eager = eager,
     try = fn () => ((case attempt () of
                        SOME v => (complete (E.Done v); true)
                      | NONE => false)
                     handle E.Error e => (fail e; true)),
     fail = fail}

  fun newOp (l, eager, k, attempt, cleanup) =
    let val request as (_, _, fail) = newRequest (l, k, cleanup)
    in (opOf (request, eager, attempt), fail) end

  (* begin op on the handle's queue, with a deadline *)
  fun enqueue (l, e : entry, readerSide, op' : work, fail, deadline) =
    let
      val queue = if readerSide then #readers e else #writers e
      val first = not (queueHasAlive (!queue))
      val timer =
        case NetDeadline.instant deadline of
          NONE => ref false
        | SOME at => addTimer (l, at, fn () => (fail {kind = E.TimedOut, operation = "loop", address = NONE, transferred = 0};
                                                updateInterest (l, e)))
      (* the deadline's timer ends with the operation, so that `run` does
         not wait for it *)
      val op' = {alive = #alive op', paused = #paused op', eager = #eager op',
                 try = fn () => (#try op' () before (if alive op' then () else killTimer (l, timer))),
                 fail = fn err => (killTimer (l, timer); #fail op' err)}
      val () = queue := Queue.enqueue (!queue, op')
      (* a deadline that has passed ends the operation untried, as the
         driver's blocking calls do (R4) *)
      val () = if passed (l, deadline)
               then (#fail op' {kind = E.TimedOut, operation = "loop", address = NONE, transferred = 0}; updateInterest (l, e))
               else if first andalso #eager op' then process (l, e, readerSide) else updateInterest (l, e)
    in
      Ticket (fn () => (killTimer (l, timer);
                        fail {kind = E.Cancelled, operation = "loop", address = NONE, transferred = 0};
                        updateInterest (l, e)))
    end

  fun ticket f =
    let val called = ref false
    in Ticket (fn () => if !called then () else (called := true; f ())) end

  fun cancel (Ticket f) = f ()

  (* ---- running *)
  fun runReady (Loop {front, back, stopped, ...}) =
    let
      fun go () =
        if !stopped then ()
        else
          case !front of
            f :: rest => (front := rest; f (); go ())
          | [] => (case !back of [] => () | b => (front := List.rev b; back := []; go ()))
    in go () end

  fun idle (l as Loop {front, back, ops, liveTimers, ...}) =
    null (!front) andalso null (!back) andalso !ops = 0 andalso !liveTimers = 0

  fun turn (l as Loop {driver, byToken, front, back, watched, ...}, cap) =
    let
      val deadline =
        NetDeadline.earlier
          (cap,
           if not (null (!front) andalso null (!back)) then NetDeadline.at (clock l)
           else case nextTimer l of SOME at => NetDeadline.at at | NONE => NetDeadline.never)
      val () =
        if !watched = 0 then (if NetDeadline.instant deadline = NONE then () else #sleep driver deadline)
        else
          List.app (fn (token, ev) =>
                      case Table.find (byToken, token) of
                        NONE => ()
                      | SOME e =>
                          (if Word.andb (Word.fromInt ev, Word.fromInt (NetDriver.readable + NetDriver.hangup + NetDriver.failed)) <> 0w0
                           then process (l, e, true) else ();
                           if Word.andb (Word.fromInt ev, Word.fromInt (NetDriver.writable + NetDriver.failed)) <> 0w0
                           then process (l, e, false) else ()))
                   (#wait (pollerOf l) (deadline, 128))
    in fireTimers l end

  (* run until nothing is left, stop, or the deadline d: the deadline caps
     each wait and is no timer, which would keep the loop from being idle *)
  fun runWithin (l as Loop {stopped, ...}, d) =
    let
      fun go () =
        (runReady l;
         if !stopped orelse idle l orelse passed (l, d) then () else (turn (l, d); go ()))
    in stopped := false; go () end

  fun run l = runWithin (l, NetDeadline.never)
  fun runUntil (l, d) = runWithin (l, d)

  fun runOnce (l as Loop {stopped, ...}, d) =
    (stopped := false;
     runReady l;
     if !stopped orelse idle l then () else (turn (l, d); runReady l))

  (* ---- operations *)
  fun connHook c = fn f => NetConnImpl.whenClosed (c, f)
  fun udpHook s = fn f => UdpImpl.whenClosed (s, f)

  fun read (l as Loop {driver, ...}, c, sl, k) =
    let
      val h = NetConnImpl.handleOf (c, "read")
      val d = NetConnImpl.driverOf c
      val e = entryOf (l, h, connHook c)
      val (op', fail) = newOp (l, true, k, fn () => if Word8ArraySlice.length sl = 0 then SOME 0 else #tryRecv d (h, sl),
                               fn () => ())
    in enqueue (l, e, true, op', fail, NetConnImpl.readDeadlineOf c) end

  fun drop (slices, 0) = slices
    | drop ([], _) = []
    | drop (sl :: rest, n) =
        let val k = Word8VectorSlice.length sl
        in if n >= k then drop (rest, n - k) else Word8VectorSlice.subslice (sl, n, NONE) :: rest end
  fun firstPieces (slices, k) = if k = 0 then [] else case slices of [] => [] | s :: r => s :: firstPieces (r, k - 1)

  fun write (l, c, slices, k) =
    let
      val h = NetConnImpl.handleOf (c, "write")
      val d = NetConnImpl.driverOf c
      val e = entryOf (l, h, connHook c)
      val left = ref (List.filter (fn sl => Word8VectorSlice.length sl > 0) slices)
      val moved = ref 0
      fun attempt () =
        case !left of
          [] => SOME ()
        | pieces =>
            (case #trySend d (h, firstPieces (pieces, 1024)) of
               NONE => NONE
             | SOME n => (left := drop (pieces, n); moved := !moved + n; attempt ()))
            handle E.Error {kind, operation, address, ...} =>
              raise E.Error {kind = kind, operation = operation, address = address, transferred = !moved}
      val ({alive, paused, eager, try, fail}, _) = newOp (l, true, k, attempt, fn () => ())
      (* a write that is cancelled, or ends by its deadline or a close, may
         have written a part *)
      fun fail' {kind, operation, address, transferred = _} =
        fail {kind = kind, operation = operation, address = address, transferred = !moved}
      val op' = {alive = alive, paused = paused, eager = eager, try = try, fail = fail'}
    in enqueue (l, e, false, op', fail', NetConnImpl.writeDeadlineOf c) end

  fun recvFrom (l, s, sl, k) =
    let
      val h = UdpImpl.handleOf (s, "receive")
      val d = UdpImpl.driverOf s
      val e = entryOf (l, h, udpHook s)
      val (op', fail) = newOp (l, true, k, fn () => #tryRecvFrom d (h, sl), fn () => ())
    in enqueue (l, e, true, op', fail, UdpImpl.readDeadlineOf s) end

  fun sendTo (l, s, a, sl, k) =
    let
      val h = UdpImpl.handleOf (s, "send")
      val d = UdpImpl.driverOf s
      val e = entryOf (l, h, udpHook s)
      fun attempt () =
        case #trySendTo d (h, a, sl) of
          NONE => NONE
        | SOME n => if n < Word8VectorSlice.length sl
                    then raise E.Error {kind = E.MessageTooLong, operation = "send", address = SOME a, transferred = n}
                    else SOME ()
      val (op', fail) = newOp (l, true, k, attempt, fn () => ())
    in enqueue (l, e, false, op', fail, UdpImpl.writeDeadlineOf s) end

  fun acceptOn (l, listener, k, each) =
    let
      val d = NetConnImpl.listenerDriver listener
      val handles = NetConnImpl.listenerHandles listener
      val () = if null handles then E.raiseKind (E.Closed, "accept", NONE) else ()
      (* one request for every socket of the listener: one accept *)
      val request as (_, _, fail) = newRequest (l, k, fn () => ())
      val backoff = ref (Time.fromMilliseconds 1)
      fun hook f = NetConnImpl.whenListenerClosed (listener, f)
      fun one h =
        let
          val e = entryOf (l, h, hook)
          val paused = ref false
          fun pause () =
            (paused := true;
             updateInterest (l, e);
             ignore (addTimer (l, later (l, !backoff),
                               fn () => (paused := false; process (l, e, true))));
             backoff := (if Time.< (!backoff, Time.fromSeconds 1)
                         then Time.fromMilliseconds (2 * Time.toMilliseconds (!backoff)) else Time.fromSeconds 1))
          fun attempt () =
            if not each then Option.map (fn (c, peer) => NetConnImpl.make (d, c, SOME peer)) (#tryAccept d h)
            else
              let
                fun loop () =
                  case #tryAccept d h of
                    SOME (c, peer) =>
                      (backoff := Time.fromMilliseconds 1;
                       defer (l, fn () => k (E.Done (NetConnImpl.make (d, c, SOME peer))));
                       loop ())
                  | NONE => NONE
              in
                loop ()
                handle E.Error (err as {kind = E.TooManyOpen, ...}) => (defer (l, fn () => k (E.Failed err)); pause (); NONE)
              end
          val base = opOf (request, true, attempt)
          val op' = {alive = #alive base, paused = paused, eager = true, try = #try base, fail = #fail base}
        in enqueue (l, e, true, op', fail, NetDeadline.never) end
      val tickets = List.map one handles
    in
      Ticket (fn () => List.app cancel tickets)
    end

  fun accept (l, listener, k) = acceptOn (l, listener, k, false)
  fun acceptEach (l, listener, k) = acceptOn (l, listener, k, true)

  fun domainOf (SockAddr.Ip {addr, ...}) = (case IpAddr.version addr of IpAddr.V4 => NetDriver.Inet | IpAddr.V6 => NetDriver.Inet6)
    | domainOf _ = NetDriver.Local

  (* a connection made by the driver d: the current one when the operation
     was begun *)
  fun connectBy (l, d : NetDriver.t, {remote, deadline, settings}, k) =
    let
      val h = #socket d (domainOf remote, NetDriver.Stream, case remote of SockAddr.Ip _ => 6 | _ => 0)
      val () = (List.app (fn s => SockOpt.apply (s, d, h)) settings) handle ex => (#close d h handle _ => (); raise ex)
      val started = (#startConnect d (h, remote)) handle ex => (#close d h handle _ => (); raise ex)
    in
      if started then (let val c = NetConnImpl.make (d, h, SOME remote) in defer (l, fn () => k (E.Done c)) end; Ticket (fn () => ()))
      else
        let
          val e = entryOf (l, h, fn _ => ())
          fun finish () = (removeEntry (l, e); NetConnImpl.make (d, h, SOME remote))
          fun attempt () = (#finishConnect d (h, remote); SOME (finish ()))
          val (op', fail) = newOp (l, false, k, attempt, fn () => (removeEntry (l, e); #close d h handle _ => ()))
        in enqueue (l, e, false, op', fail, deadline) end
    end

  fun connect (l, args, k) = connectBy (l, NetDriver.current (), args, k)

  fun connectHost (l, {host, port, resolver, deadline}, k) =
    let
      (* every attempt is the current driver's at the call, though the
         timer that begins it fires later, when another may be current *)
      val d = NetDriver.current ()
      val lookupError = ref NONE
      val addrs =
        let
          val found = NetResolver.lookup (resolver, {host = host, family = NetResolver.AnyFamily, deadline = deadline})
          val v = IpAddr.version (hd found)
          val (same, other) = List.partition (fn a => IpAddr.version a = v) found
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (x :: xs, y :: ys) = x :: y :: merge (xs, ys)
        in merge (same, other) end
        handle E.Error err => (lookupError := SOME err; [])
      val pendingAddrs = ref addrs
      val finished = ref false
      val flying = ref 0
      val lastError = ref NONE
      val tickets = ref []
      val timer = ref (ref false)
      fun stopAll () = (killTimer (l, !timer); List.app cancel (!tickets); tickets := [])
      fun conclude outcome = if !finished then () else (finished := true; stopAll (); k outcome)
      fun startNext () =
        case !pendingAddrs of
          [] => ()
        | a :: rest =>
            (pendingAddrs := rest;
             flying := !flying + 1;
             (tickets := connectBy (l, d, {remote = SockAddr.ip (a, port), deadline = deadline, settings = []}, attempted) :: !tickets)
             handle E.Error err => (flying := !flying - 1; lastError := SOME err; afterFailure ());
             armTimer ())
      and attempted (E.Done c) = if !finished then NetConnImpl.close c else conclude (E.Done c)
        | attempted (E.Failed err) =
            (flying := !flying - 1;
             if #kind err <> E.Cancelled then lastError := SOME err else ();
             afterFailure ())
      and afterFailure () =
        if !finished then ()
        else if not (null (!pendingAddrs)) then startNext ()
        else if !flying = 0 then
          conclude (E.Failed (getOpt (!lastError, {kind = E.Refused, operation = "connect " ^ host, address = NONE, transferred = 0})))
        else ()
      and armTimer () =
        (killTimer (l, !timer);
         if null (!pendingAddrs) orelse !finished then ()
         else timer := addTimer (l, later (l, Tcp.defaultAttemptDelay),
                                 fn () => if !finished then () else startNext ()))
    in
      case !lookupError of
        SOME err => (finished := true; defer (l, fn () => k (E.Failed err)))
      | NONE => startNext ();
      Ticket (fn () => if !finished then ()
                       else (finished := true; stopAll ();
                             defer (l, fn () => k (E.Failed {kind = E.Cancelled, operation = "connect " ^ host,
                                                              address = NONE, transferred = 0}))))
    end

  fun watch (l as Loop {ops, ...}, iod, {read = r, write = w}, f) =
    let
      val fd = case Posix.FileSys.iodToFD iod of
                 SOME fd => SysWord.toInt (Posix.FileSys.fdToWord fd)
               | NONE => E.raiseKind (E.Unsupported, "watch", NONE)
      val e = entryOf (l, fd, fn _ => ())
      fun add readerSide =
        let
          val live = ref true
          val () = ops := !ops + 1
          val op' = {alive = live, paused = ref false, eager = false,
                     try = fn () => (f (); false),
                     fail = fn _ => if !live then (live := false; ops := !ops - 1) else ()}
          val queue = if readerSide then #readers e else #writers e
        in queue := Queue.enqueue (!queue, op'); op' end
      val added = (if r then [add true] else []) @ (if w then [add false] else [])
      val () = updateInterest (l, e)
    in
      Ticket (fn () => (List.app (fn w => #fail w (closedError ())) added; updateInterest (l, e)))
    end
end
