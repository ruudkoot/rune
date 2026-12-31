(* The fibers of the runtime (docs/runtime.md, Fibers) by its primitives,
   which are given the exceptions they raise. A wait is an object of the
   runtime's that names its fiber until it is over, which the types make a
   `ref` of because they have to make it something: nothing reads or writes
   it as one. What makes a value fit the park it goes to is that both have
   the wait's type.

   The runtime keeps one value a fiber, () until it is set, which is the word
   that nil is. It is the list of what the fiber has under each key: a key is
   an exception of its own, so that the values lie in one list, each under
   its type, and only the key they were put in with takes them out.

   Implements: FIBER

   Status: extension *)
structure Fiber =
struct
  type fiber = unit ref

  local
    val alone = Fail "Fiber.spawn: this program runs one fiber alone"
    val yieldInCallback = Fail "Fiber.yield: in a function that foreign code called back"
    (* what park refuses, in the order of fiber_wait_park *)
    val refused = (Fail "Fiber.park: not the present wait of this fiber",
                   Fail "Fiber.park: in a function that foreign code called back")
    val refusedUntil = (Fail "Fiber.parkUntil: not the present wait of this fiber",
                        Fail "Fiber.parkUntil: in a function that foreign code called back")
  in
    (* from here on the library locks its own state (RuneLock) *)
    fun spawn f = (RuneLock.fibers := true; (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, alone))
    fun yield () = (_prim "fiber_yield" : exn -> unit) yieldInCallback
    fun park w = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, refused)
    (* the wait first, for its value or the time; a value that came is there
       for the park, which is what gives it its type *)
    fun parkUntil (w, t) =
      if (_prim "fiber_wait_until" : 'a ref * int * (exn * exn) -> bool) (w, Time.micros t, refusedUntil) then SOME (park w)
      else NONE
  end
  val self = _prim "fiber_self" : unit -> unit ref
  fun interrupt f = (_prim "fiber_interrupt" : unit ref * exn -> unit) (f, RuneInterrupt.Interrupt)
  val workers = _prim "fiber_workers" : unit -> int

  datatype place = Main | Own
  local
    val bind = _prim "fiber_bind" : int -> int
    val mask = _prim "rt_interrupt_mask" : bool -> bool
    fun refused ~1 = Fail "Fiber.bound: this fiber is bound to the other thread"
      | refused ~2 = Fail "Fiber.bound: in a function that foreign code called back"
      | refused _ = Fail "Fiber.bound: the system gives no more threads"
  in
    (* No interrupt comes between a binding and the handler that ends it *)
    fun bound (p, f) =
      let
        val wanted = case p of Main => 1 | Own => 2
        val was = mask true
        val had = bind wanted
        fun ends () = (ignore (bind 0); ignore (mask was))
      in
        if had = 0 then
          let val x = (ignore (mask was); f () before ignore (mask true)) handle e => (ignore (mask true); ends (); raise e)
          in ends (); x end
        else (ignore (mask was); if had = wanted then f () else raise refused had)
      end
  end

  type 'a wait = 'a ref
  val wait = _prim "fiber_wait" : unit -> 'a ref
  val unpark = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool

  datatype 'a key = Key of {pack : 'a -> exn, unpack : exn -> 'a option}
  local
    val locals = _prim "fiber_local" : unit -> exn ref list
    val setLocals = _prim "fiber_local_set" : exn ref list -> unit
  in
    fun 'a key () : 'a key =
      let exception Local of 'a
      in Key {pack = Local, unpack = fn Local x => SOME x | _ => NONE} end
    fun getLocal (Key {unpack, ...}) =
      let
        fun find [] = NONE
          | find (r :: rest) = case unpack (!r) of NONE => find rest | found => found
      in find (locals ()) end
    fun setLocal (Key {pack, unpack}, x) =
      let
        fun put [] = setLocals (ref (pack x) :: locals ())
          | put (r :: rest) = if isSome (unpack (!r)) then r := pack x else put rest
      in put (locals ()) end
  end
end
