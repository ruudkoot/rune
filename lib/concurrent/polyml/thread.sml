(* Thread: Poly/ML's threads, each a fiber with what Poly/ML has of it.

   What a thread's interrupt state is, the mask of its fiber is as well: on
   where interrupts are deferred.

   Implements: THREAD *)
structure Thread :> THREAD =
struct
  exception Thread of string
  structure Mutexes = Mutex
  structure Conditions = Condition

  structure Thread =
  struct
    exception Interrupt = SML90.Interrupt
    datatype interruptState = InterruptDefer | InterruptSynch | InterruptAsynch | InterruptAsynchOnce
    datatype threadAttribute =
        EnableBroadcastInterrupt of bool
      | InterruptState of interruptState
      | MaximumMLStack of int option

    (* `fiber` is set by whichever comes first, the thread or the one that forks
       it, and to the same. `hears` is read by who broadcasts; `attributes` and
       `store` are the thread's own. *)
    type attributes = {broadcast : bool, state : interruptState, stack : int option}
    datatype thread =
      T of {fiber : Fiber.fiber option ref, active : bool ref, hears : bool ref, attributes : attributes ref,
            store : Universal.universal list ref}
    val initial = {broadcast = false, state = InterruptSynch, stack = NONE}

    fun changed (attributes, list) =
      let
        fun twice () = raise Thread "The same attribute appears more than once in the list"
        fun go ([], a, _, _) = a
          | go (EnableBroadcastInterrupt b :: rest, {state, stack, ...} : attributes, once, other) =
              if once then twice () else go (rest, {broadcast = b, state = state, stack = stack}, true, other)
          | go (InterruptState s :: rest, {broadcast, stack, ...}, other, once) =
              if once then twice () else go (rest, {broadcast = broadcast, state = s, stack = stack}, other, true)
          | go (MaximumMLStack n :: rest, {broadcast, state, ...}, b, s) =
              if getOpt (n, 1) <= 0 then raise Thread "The stack size must be greater than zero"
              else go (rest, {broadcast = broadcast, state = state, stack = n}, b, s)
      in go (list, attributes, false, false) end

    (* those that a broadcast is for *)
    val lock = Lock.new ()
    val listening = ref ([] : thread list)
    fun locked f =
      let val was = Lock.mask () val () = Lock.acquire (lock, was) val x = f () in Lock.release lock; Lock.unmask was; x end
    fun listen (t as T {hears, ...}, b) =
      if !hears = b then ()
      else locked (fn () => (hears := b; listening := (if b then t :: !listening else List.filter (fn u => u <> t) (!listening))))

    val here : thread Fiber.key = Fiber.key ()
    fun make fiber = T {fiber = ref fiber, active = ref true, hears = ref false, attributes = ref initial, store = ref []}
    (* of a fiber that `fork` did not make, as it first asks *)
    fun self () =
      case Fiber.getLocal here of
        SOME t => t
      | NONE => let val t = make (SOME (Fiber.self ())) in Fiber.setLocal (here, t); t end
    val equal : thread * thread -> bool = op =
    fun isActive (T {active, ...}) = !active

    fun testInterrupt () = Fiber.yield ()
    fun apply (t as T {attributes, ...}, a as {broadcast, state, ...} : attributes) =
      let val was = Runtime.maskInterrupt true
      in
        listen (t, broadcast) handle e => (ignore (Runtime.maskInterrupt was); raise e);
        attributes := a;
        ignore (Runtime.maskInterrupt (state = InterruptDefer))
      end
    fun setAttributes list =
      let
        val t as T {attributes, ...} = self ()
        val a = changed (!attributes, list)
      in apply (t, a); case #state a of InterruptAsynch => testInterrupt () | InterruptAsynchOnce => testInterrupt () | _ => () end
    fun getAttributes () =
      let val T {attributes = ref {broadcast, state, stack}, ...} = self ()
      in [MaximumMLStack stack, EnableBroadcastInterrupt broadcast, InterruptState state] end

    exception Exit
    fun exit () = raise Exit
    fun fork (f, list) =
      let
        val a = changed (initial, list)
        val t as T {fiber, active, ...} = make NONE
        fun body () =
          (fiber := SOME (Fiber.self ());
           Fiber.setLocal (here, t);
           (apply (t, a); f ()) handle _ => ();
           ignore (Runtime.maskInterrupt true);
           active := false;
           listen (t, false))
      in fiber := SOME (Fiber.spawn body handle Fail why => raise Thread why); t end

    (* `fiber` is there: whoever has the thread has it from it or from `fork` *)
    fun send (T {fiber, ...}) = Option.app Fiber.interrupt (!fiber)
    fun interrupt t = if isActive t then send t else raise Thread "Thread does not exist"
    fun broadcastInterrupt () = List.app send (locked (fn () => !listening))

    fun getLocal t =
      let val T {store, ...} = self ()
      in Option.map (Universal.tagProject t) (List.find (Universal.tagIs t) (!store)) end
    fun setLocal (t, x) =
      let val T {store, ...} = self ()
      in store := Universal.tagInject t x :: List.filter (not o Universal.tagIs t) (!store) end

    val numProcessors = Fiber.workers
    fun numPhysicalProcessors () = SOME (Runtime.processors ())
  end

  structure Mutex =
  struct
    type mutex = Mutexes.mutex
    val mutex = Mutexes.new
    val trylock = Mutexes.tryLock
    val unlock = Mutexes.unlock
    (* no interrupt ends it *)
    fun wait m =
      let val was = Runtime.maskInterrupt true
      in
        Mutexes.lock m handle e => (ignore (Runtime.maskInterrupt was); raise e);
        ignore (Runtime.maskInterrupt was) handle e => (Mutexes.unlock m; raise e)
      end
    fun lock m = if Mutexes.tryLock m then () else wait m
  end

  structure ConditionVar =
  struct
    type conditionVar = Conditions.condition
    val conditionVar = Conditions.new
    val wait = Conditions.wait
    (* a time of the day, on the clock that is never set *)
    fun waitUntil (c, m, t) =
      let val now = Time.now ()
      in Conditions.waitUntil (c, m, if Time.<= (t, now) then Time.zeroTime else Time.+ (Runtime.clock (), Time.- (t, now))) end
    val signal = Conditions.signal
    val broadcast = Conditions.broadcast
  end
end
