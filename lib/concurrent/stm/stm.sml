(* Stm: transactions that commit one at a time, under one lock, and otherwise
   run beside each other.

   A clock counts the commits, and is odd while one is under way. A
   transaction has the time at which all that it has read was so; whatever it
   reads is of that time as well where the clock still says it. Where the
   clock has gone on, the stamps of what was read, each the time of the
   variable's last commit, say whether that is still so at the new time. So a
   transaction never sees half of another's, and one that writes nothing has
   nothing to do at its end.

   The clock is set before the variables and after them, and read after them,
   and so are cells of `Atomic` all three.

   Implements: STM *)
structure Stm :> STM =
struct
  type base = {number : int, stamp : int Atomic.t, waiting : unit Fiber.wait Line.line}
  (* a value of a variable's type in a list of values of every type *)
  datatype 'a tvar = TVar of {base : base, value : 'a Atomic.t, inject : 'a -> exn, project : exn -> 'a option}
  type write = {base : base, value : exn, store : unit -> unit}
  datatype fate = Goes | Conflicts | Waits
  datatype tx = Tx of {time : int ref, reads : base list ref, writes : write list ref, fate : fate ref}
  (* what leaves the transaction's function; what is to become of the
     transaction is in its fate, also where a handler of the function takes this *)
  exception Again

  val numbers = Atomic.new (valOf Int.minInt)
  val clock = Atomic.new 0
  val lock = Lock.new ()

  fun 'a new (x : 'a) =
    let exception E of 'a
    in
      TVar {base = {number = Atomic.fetchAdd (numbers, 1), stamp = Atomic.new 0, waiting = Line.new ()}, value = Atomic.new x,
            inject = E, project = fn E x => SOME x | _ => NONE}
    end

  fun now () =
    let val c = Atomic.get clock in if c mod 2 = 0 then c else (Fiber.yield (); now ()) end
  fun unchanged (reads : base list, time : int) = List.all (fn {stamp, ...} => Atomic.get stamp <= time) reads

  (* the same transaction at a later time, or none *)
  fun later (Tx {time, reads, fate, ...}) =
    let val c = now ()
    in if unchanged (!reads, !time) then time := c else (fate := Conflicts; raise Again) end
  fun fresh (tx as Tx {time, reads, ...}, base, value) =
    let val x = Atomic.get value
    in if Atomic.get clock = !time then (reads := base :: !reads; x) else (later tx; fresh (tx, base, value)) end
  fun written ([] : write list, _ : int) = NONE
    | written ({base = {number, ...}, value, ...} :: rest, n) = if number = n then SOME value else written (rest, n)
  fun read (tx as Tx {writes, ...}, TVar {base, value, project, ...}) =
    case written (!writes, #number base) of
      NONE => fresh (tx, base, value)
    | SOME e => valOf (project e)
  fun write (Tx {writes, ...}, TVar {base, value, inject, ...}, x) =
    let
      val n = #number base
      val others = case written (!writes, n) of NONE => !writes | SOME _ => List.filter (fn w => #number (#base w) <> n) (!writes)
    in writes := {base = base, value = inject x, store = fn () => Atomic.set (value, x)} :: others end

  fun retry (Tx {fate, ...}) = (fate := Waits; raise Again)
  fun orElse (tx as Tx {writes, fate, ...}, f, g) =
    let val before' = !writes
    in f tx handle Again => (case !fate of Waits => (fate := Goes; writes := before'; g tx) | _ => raise Again) end

  fun serve ({base = {waiting, ...}, ...} : write) =
    let fun all () = case Line.take waiting of NONE => () | SOME w => (ignore (Fiber.unpark (w, ())); all ())
    in if Line.isEmpty waiting then () else all () end
  (* whether nothing of what was read has changed, and so all was written *)
  fun commit (Tx {time, reads, writes, ...}) =
    case !writes of
      [] => true
    | ws =>
        let
          val was = Lock.mask ()
          val () = Lock.acquire (lock, was)
          val c = Atomic.get clock
          val good = c = !time orelse unchanged (!reads, !time)
        in
          if good then
            (Atomic.set (clock, c + 1);
             List.app (fn {base = {stamp, ...}, store, ...} => (Atomic.set (stamp, c + 2); store ())) ws;
             Atomic.set (clock, c + 2);
             List.app serve ws)
          else ();
          Lock.release lock;
          Lock.unmask was;
          good
        end
  (* in line at all that was read, unless some of it has changed already *)
  fun wait (Tx {time, reads, ...}) =
    let
      val was = Lock.mask ()
      val () = Lock.acquire (lock, was)
    in
      if unchanged (!reads, !time) then
        let val w = Fiber.wait () val place = Line.place ()
        in List.app (fn {waiting, ...} => Line.add (waiting, w, place)) (!reads); Lock.release lock; Line.park (w, place, was) end
      else (Lock.release lock; Lock.unmask was)
    end

  fun atomically f =
    let
      val tx as Tx {fate, ...} = Tx {time = ref (now ()), reads = ref [], writes = ref [], fate = ref Goes}
      (* an interrupt is heard whatever is to become of the transaction *)
      val x = SOME (f tx) handle e as SML90.Interrupt => raise e | e => (case !fate of Goes => raise e | _ => NONE)
    in
      case (!fate, x) of
        (Goes, SOME x) => if commit tx then x else atomically f
      | (Waits, _) => (wait tx; atomically f)
      | _ => atomically f
    end
end
