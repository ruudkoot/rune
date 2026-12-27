(* Task: a fiber and one cell, of who waits for the task or of what became of
   it.

   Whoever comes second, the task with its outcome or a fiber that joins it,
   finds in the cell what the first has put there, each in one step: so neither
   misses the other, on one worker or on several. The outcome stays, so a wait
   whose fiber has left takes nothing from anybody.

   Implements: TASK *)
structure Task :> TASK =
struct
  structure O = Outcome
  datatype 'a state = Awaited of 'a O.outcome Fiber.wait list | Over of 'a O.outcome
  datatype 'a task = Task of {state : 'a state Atomic.t, fiber : Fiber.fiber}

  (* `ended` is what is to be done before the task is over *)
  fun start (f, ended) =
    let
      val state = Atomic.new (Awaited [])
      fun body () =
        let
          val outcome = O.of' f
          val () = ended ()
        in
          case Atomic.exchange (state, Over outcome) of
            Awaited [] => ()
          | Awaited [w] => ignore (Fiber.unpark (w, outcome))
          | Awaited ws => List.app (fn w => ignore (Fiber.unpark (w, outcome))) (List.rev ws)
          | Over _ => ()
        end
      val fiber = Fiber.spawn body
    in Task {state = state, fiber = fiber} end
  fun fork f = start (f, fn () => ())

  fun outcome (task as Task {state, ...}) =
    let val seen = Atomic.ticket state
    in
      case Atomic.value seen of
        Over outcome => outcome
      | Awaited ws =>
          let val w = Fiber.wait ()
          in if Atomic.compareAndSet (state, seen, Awaited (w :: ws)) then Fiber.park w else outcome task end
    end
  fun join task = O.get (outcome task)

  (* how many tasks par may have under way, and how many more it may begin *)
  val most = Atomic.new 1000
  val room = Atomic.new 1000
  fun limit n =
    let val was = Atomic.exchange (most, n)
    in ignore (Atomic.fetchAdd (room, n - was)); was end
  fun left () = ignore (Atomic.fetchAdd (room, 1))
  fun enter () = Atomic.get room > 0 andalso (Atomic.fetchAdd (room, ~1) > 0 orelse (left (); false))

  (* g begun, where there is room for it and the program can have a fiber *)
  fun begin g =
    if enter () then (SOME (start (g, left)) handle Fail _ => (left (); NONE)) else NONE

  (* The mask is on until what `f` raises is handled: a fiber that catches the
     user's interrupt could else leave between that and the beginning of g. *)
  fun par (f, g) =
    let val was = Lock.mask ()
    in
      case begin g of
        NONE => (Lock.unmask was; let val x = f () in (x, g ()) end)
      | SOME (task as Task {fiber, ...}) =>
          let
            (* g is over after it, but where foreign code has called this back
               and nothing can be waited for *)
            fun ended () = ignore (outcome task) handle Fail _ => ()
            (* an interrupt goes on to the other half, which ends as well *)
            fun told () = (Fiber.interrupt fiber; ended (); raise SML90.Interrupt)
            fun failed SML90.Interrupt = told ()
              | failed e = (ended () handle SML90.Interrupt => told (); raise e)
            val x = (Lock.unmask was; f ()) handle e => failed e
            val y = outcome task handle SML90.Interrupt => told ()
          in (x, O.get y) end
    end

  fun parFor (lo, hi, grain, f) =
    let
      val grain = Int.max (grain, 1)
      fun each (i, hi) = if i < hi then (f i; each (i + 1, hi)) else ()
      fun go (lo, hi) =
        if hi - lo <= grain then each (lo, hi)
        else let val mid = lo + (hi - lo) div 2 in ignore (par (fn () => go (lo, mid), fn () => go (mid, hi))) end
    in go (lo, hi) end
  fun parReduce (lo, hi, grain, piece, both) =
    let
      val grain = Int.max (grain, 1)
      fun go (lo, hi) =
        if hi - lo <= grain then piece (lo, hi)
        else let val mid = lo + (hi - lo) div 2 in both (par (fn () => go (lo, mid), fn () => go (mid, hi))) end
    in go (lo, hi) end
end
