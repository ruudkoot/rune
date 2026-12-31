(* Scope: a count of the fibers that have not ended, and a word that says
   whether what is left of them is wanted.

   A cancellation is that word and an interrupt for each fiber. The word is what
   tells it from an interrupt that somebody else sends.

   The fiber that runs the scope is interrupted as well while it does the body,
   and it may be over with that before the interrupt is raised. It takes it
   itself then, so that none is raised in what the program does afterwards.

   Implements: SCOPE *)
structure Scope :> SCOPE =
struct
  exception Cancelled
  exception Deadline

  type flag = bool Atomic.t
  (* the scopes that a fiber is in, from the inmost *)
  datatype context = Outside | Within of flag * context
  datatype scope =
    Scope of {cancelled : flag, context : context, owner : Fiber.fiber,
              lock : Lock.lock,   (* of what follows *)
              cause : exn option ref,   (* what it was cancelled by, but for `cancel` *)
              members : (Fiber.fiber * Line.place) Line.line, live : int ref,
              inBody : bool ref, told : bool ref,   (* whether the owner does the body, and was interrupted *)
              waiter : unit Fiber.wait option ref, over : bool ref}
  val here : context Fiber.key = Fiber.key ()
  fun context () = case Fiber.getLocal here of NONE => Outside | SOME c => c
  fun gone Outside = false
    | gone (Within (cancelled, outer)) = Atomic.get cancelled orelse gone outer
  fun check () = if gone (context ()) then raise SML90.Interrupt else ()

  (* f raises nothing *)
  fun locked (Scope {lock, ...}, f) =
    let val was = Lock.mask () val () = Lock.acquire (lock, was) val x = f ()
    in Lock.release lock; Lock.unmask was; x end

  (* For who holds the lock: every fiber interrupted but the one that asks *)
  fun tell (Scope {members, owner, inBody, told, ...}) =
    let
      val me = Fiber.self ()
      fun all () = case Line.take members of NONE => [] | SOME m => m :: all ()
    in
      List.app (fn m as (f, place) => (Line.add (members, m, place); if f = me then () else Fiber.interrupt f)) (all ());
      if !inBody andalso owner <> me then (told := true; Fiber.interrupt owner) else ()
    end
  fun cancel (s as Scope {cancelled, over, ...}) =
    locked (s, fn () => if !over then () else (Atomic.set (cancelled, true); tell s))
  (* cancelled by what an exception says, unless it was before *)
  fun close (s as Scope {cancelled, cause, over, ...}, e) =
    locked (s, fn () =>
      if !over orelse Atomic.get cancelled then () else (cause := SOME e; Atomic.set (cancelled, true); tell s))

  (* f in a fiber of its own. In a scope that was cancelled that interrupts
     itself as it begins, since another worker may have begun it before this one
     could; or, where `late` is false, it is not begun. *)
  fun start (s as Scope {cancelled, context, members, live, waiter, over, ...}, f, late) =
    let
      val place = Line.place ()
      fun ended () =
        (Line.leave place;
         live := !live - 1;
         case (!live, !waiter) of (0, SOME w) => (waiter := NONE; ignore (Fiber.unpark (w, ()))) | _ => ())
      fun body told () =
        (Fiber.setLocal (here, Within (cancelled, context));
         (if told then Fiber.interrupt (Fiber.self ()) else (); f ())
         handle SML90.Interrupt => if Atomic.get cancelled then () else close (s, SML90.Interrupt)
              | e => close (s, e);
         locked (s, ended))
      (* it finds the lock taken until it is in line *)
      fun begin () =
        if !over then SOME (Fail "Scope.fork: the scope is over")
        else if Atomic.get cancelled andalso not late then NONE
        else
          let val fiber = Fiber.spawn (body (Atomic.get cancelled))
          in
            Line.add (members, (fiber, place), place);
            live := !live + 1;
            NONE
          end
          handle e => SOME e
    in case locked (s, begin) of NONE => () | SOME e => raise e end
  fun fork (s, f) = start (s, f, true)

  (* What became of the body: a value, an exception, or that the scope was
     cancelled and it did not get to one. *)
  datatype 'a result = Value of 'a | Raised of exn | Cut

  (* The mask is on but for the body and the wait for the fibers. `begin` is done
     before the body and `done` after everything. *)
  fun scoped (begin, body) =
    let
      val outer = context ()
      val cancelled = Atomic.new false and lock = Lock.new () and cause = ref NONE and live = ref 0
      val told = ref false and inBody = ref true and waiter = ref NONE and over = ref false
      val within = Within (cancelled, outer)
      val s = Scope {cancelled = cancelled, context = within, owner = Fiber.self (), lock = lock, cause = cause,
                     members = Line.new (), live = live, inBody = inBody, told = told, waiter = waiter, over = over}
      val was = Lock.mask ()
      val done = begin s handle e => (Lock.unmask was; raise e)
      val () = Fiber.setLocal (here, within)
      val result =
        (Lock.unmask was; let val x = body s in ignore (Lock.mask ()); Value x end)
        handle e =>
          (ignore (Lock.mask ());
           case e of
             SML90.Interrupt => if Atomic.get cancelled then Cut else (close (s, e); Raised e)
           | _ => (close (s, e); Raised e))
      val () = locked (s, fn () => inBody := false)
      (* the interrupt that the body did not come to *)
      val () =
        if !told then ((ignore (Runtime.maskInterrupt false); Fiber.yield ()) handle SML90.Interrupt => () | Fail _ => (); ignore (Lock.mask ()))
        else ()
      (* one that comes now is somebody else's, and goes on to the fibers *)
      fun finish raised =
        (Lock.acquire (lock, true);
         if !live = 0 then (over := true; Lock.release lock; raised)
         else
           let val w = Fiber.wait ()
           in
             waiter := SOME w;
             Lock.release lock;
             case Line.hold (w, NONE, Line.place (), was) of
               (_, NONE) => finish raised
             | (_, SOME (e as Fail _)) =>
                 (* foreign code has called this back: none of the fibers runs
                    before it returns, and they hear then that they are
                    cancelled *)
                 (cancel s;
                  locked (s, fn () => over := true);
                  case (raised, !cause, result) of (NONE, NONE, Value _) => SOME e | _ => raised)
             | (_, SOME e) =>
                 (* told as often as it has a turn, it would have the lock at the
                    end of each, and no fiber of the scope could ever leave *)
                 (cancel s; Fiber.yield () handle Fail _ => (); finish (SOME e))
           end)
      val raised = finish NONE
    in
      done ();
      Fiber.setLocal (here, outer);
      (* what was taken above may have been a cancellation of a scope around
         this one as well *)
      if !told andalso gone outer then Fiber.interrupt (Fiber.self ()) else ();
      Lock.unmask was;
      case (raised, !cause, result) of
        (SOME e, _, _) => raise e
      | (NONE, SOME e, _) => raise e
      | (NONE, NONE, Value x) => x
      | (NONE, NONE, Raised e) => raise e
      | (NONE, NONE, Cut) => raise Cancelled
    end

  fun run body = scoped (fn _ => fn () => (), body)
  fun runUntil (t, body) =
    let
      fun begin s =
        let
          val timer = Fiber.spawn (fn () =>
            (ignore (Fiber.parkUntil (Fiber.wait () : unit Fiber.wait, t)); close (s, Deadline)) handle SML90.Interrupt => ())
        in fn () => Fiber.interrupt timer end
    in if Time.<= (t, Runtime.clock ()) then raise Deadline else scoped (begin, body) end

  fun first [] = raise Empty
    | first fs =
        let
          val won = ref NONE
          fun win (s as Scope {cancelled, over, ...}, x) =
            locked (s, fn () =>
              if !over orelse Atomic.get cancelled then () else (won := SOME x; Atomic.set (cancelled, true); tell s))
          fun body s = (List.app (fn f => start (s, fn () => win (s, f ()), false)) fs; Fiber.park (Fiber.wait ()))
        in run body handle Cancelled => (case !won of SOME x => x | NONE => raise Cancelled) end
end
