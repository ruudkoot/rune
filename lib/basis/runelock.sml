(* What the library's own state is kept whole by once a program has fibers
   (docs/runtime.md, The library's locks): locks, at which a fiber waits
   alone, and changes of a cell that another fiber may change too. While no
   fiber was spawned nothing is locked, and all this costs is a look at
   `fibers`. *)
structure RuneLock =
struct
  (* a fiber was spawned: Fiber.spawn says so before the first *)
  val fibers = ref false

  (* A lock is the runtime's word (runtime/fiber.c, The library's locks), 0
     while nobody has it. One fiber has it at a time, and hands it on to the
     one that has waited for it longest. *)
  type lock = int ref
  fun lock () : lock = ref 0
  (* what a fiber raises that would wait where no other can run, and one that
     would wait for itself *)
  val refused = (Fail "a stream that another fiber is using, in a function that foreign code called back",
                 Fail "a stream used by its own reader or writer")

  (* f () by the fiber that has the lock; where that is not to be had at once,
     and there is an `other`, that; `refused` is what it raises as above, in
     the words of what the lock is of. `mine` says that the lock is had. The
     primitives set it and unset it, with no call between them and those that
     take the lock and give it, and so no poll: an exception that comes at a
     poll finds the lock had and `mine` true, or neither. *)
  fun run (l : lock, refused : exn * exn, f, other) =
    let val mine = ref false
    in
      (if (_prim "lock_try" : int ref -> bool) l then (_prim "ref_set" : bool ref * bool -> unit) (mine, true)
       else
         case other of
           NONE =>
             ((_prim "lock_take" : int ref * (exn * exn) -> unit) (l, refused);
              (_prim "ref_set" : bool ref * bool -> unit) (mine, true))
         | SOME _ => ();
       if !mine then
         let val r = f ()
         in (_prim "lock_give" : int ref -> unit) l; (_prim "ref_set" : bool ref * bool -> unit) (mine, false); r end
       else valOf other)
      handle e => (if !mine then (_prim "lock_give" : int ref -> unit) l else (); raise e)
    end
  fun holdingElse (l, refused, f) = if !fibers then run (l, refused, f, NONE) else f ()
  fun holding (l, f) = holdingElse (l, refused, f)
  fun trying (l, f, other) = if !fibers then run (l, refused, f, SOME other) else f ()

  (* change (r, f): what r holds becomes what f gives of it, and the answer is
     what f gives beside; f is applied again where another fiber changed r
     meanwhile *)
  type 'a ticket = 'a _prim "ticket"
  fun ticket (r : 'a ref) = (_prim "atomic_ticket" : 'a ref -> 'a ticket) r
  fun value (t : 'a ticket) = (_prim "ticket_value" : 'a ticket -> 'a) t
  fun swap (r : 'a ref, t, x) = (_prim "atomic_swap" : 'a ref * 'a ticket * 'a -> bool) (r, t, x)
  fun change (r, f) =
    if !fibers then
      let val t = ticket r val (x, y) = f (value t)
      in if swap (r, t, x) then y else change (r, f) end
    else let val (x, y) = f (!r) in r := x; y end
  (* r made true: whether it was *)
  fun set r = change (r, fn was => (true, was))
end
