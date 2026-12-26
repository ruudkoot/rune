(* Fork and join with a fiber for a task (shared/task-sequential.sml has what
   the names mean). A task is one cell: nothing yet, the wait of who joins it,
   or its result. Whoever comes second finds there what the first put, so that
   a result and a joiner cannot miss each other. *)
structure Task :>
sig
  type 'a task
  val limit : int -> unit
  val fork : (unit -> 'a) -> 'a task
  val join : 'a task -> 'a
  val par : (unit -> 'a) * (unit -> 'b) -> 'a * 'b
end =
struct
  datatype 'a result = Value of 'a | Raised of exn
  datatype 'a state = Running | Joined of 'a result Fiber.wait | Done of 'a result
  type 'a task = 'a state Atomic.t

  (* how many fibers more may be made *)
  val left = Atomic.new 0
  fun limit n = Atomic.set (left, n)
  fun another () = Atomic.get left > 0 andalso Atomic.fetchAdd (left, ~1) > 0

  fun outcome f = Value (f ()) handle e => Raised e
  fun fiber f =
    let val task = Atomic.new Running
    in
      ignore (Fiber.spawn (fn () =>
        let val r = outcome f
        in case Atomic.exchange (task, Done r) of
             Joined w => ignore (Fiber.unpark (w, r))
           | _ => ()
        end));
      task
    end
  fun fork f = if another () then fiber f else Atomic.new (Done (outcome f))
  fun result task =
    let val k = Atomic.ticket task
    in case Atomic.value k of
         Done r => r
       | _ => let val w = Fiber.wait () in if Atomic.compareAndSet (task, k, Joined w) then Fiber.park w else result task end
    end
  fun join task = case result task of Value x => x | Raised e => raise e
  fun par (f, g) =
    if another () then let val task = fiber g val a = f () in (a, join task) end
    else let val a = f () in (a, g ()) end
end
