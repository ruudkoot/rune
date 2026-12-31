(* The fibers that wait for something that a lock guards, first come, first
   served.

   A fiber that has to wait begins a wait, puts it in the line under the lock,
   lets the lock go and parks. Whoever has what it waits for takes it out of the
   line under the lock and gives it that:

       (* wait for the next value *)
       let
         val was = Lock.mask ()
         val () = Lock.acquire (lock, was)
         val w = Fiber.wait ()
         val p = place ()
       in add (line, w, p); Lock.release lock; park (w, p, was) end

       (* serve the first who still waits *)
       fun serve x =
         case take line of
           NONE => false
         | SOME w => Fiber.unpark (w, x) orelse serve x

   A fiber may be in several lines at once with one wait, and may leave them
   unserved, as its time comes or an interrupt does. It has a place in them, by
   which it says that it has left. Who takes such an entry all the same is told
   by `Fiber.unpark`, which is false, and serves the next. Those that nobody
   takes out go as the line grows, so that a line in which fibers come and give
   up holds no more than some multiple of those that wait.

   Area: Concurrency

   Status: extension

   See also: `LOCK`, `FIBER` *)
signature LINE =
sig
  (* A line of entries, each what somebody waits with: a wait, or a wait and
     a value. *)
  type 'a line

  (* What says whether a fiber that got in line has left. *)
  type place

  (* `new ()` is a line with nobody in it. *)
  val new : unit -> 'a line

  (* `place ()` is the place of a fiber that is about to get in line, in as
     many lines as it likes. *)
  val place : unit -> place

  (* `add (l, x, p)` puts `x` at the end of `l`, for who has the place `p`.
     The caller holds the lock that guards `l`.

     Complexity: constant, but for one call in as many as a multiple of the
     line's length, which goes through the line. *)
  val add : 'a line * 'a * place -> unit

  (* `isEmpty l` is whether `l` has no entry, one of a fiber that has left
     included.

     It is quicker than a `take` that finds nothing. The caller holds the lock
     that guards `l`. *)
  val isEmpty : 'a line -> bool

  (* How many entries a line has, whatever they are. *)
  type count

  (* `count l` is the count of `l`, which follows it from then on. *)
  val count : 'a line -> count

  (* `none (count l)` is `isEmpty l`, and may be asked by who does not hold the
     lock as well.

     To such a one it is a hint: another fiber may be about to change it, and
     what one did at the same time on another worker may not be seen yet. So
     it says where a look is worth taking the lock for, and before a fiber
     waits it looks once more under the lock.

     Example: `let val l = new () val c = count l val first = none c in
     add (l, 1, place ()); (first, none c) end = (true, false)` *)
  val none : count -> bool

  (* `take l` takes the first entry out of `l` whose fiber has not left. The
     caller holds the lock that guards `l`.

     Example: `let val l = new () val p = place () in add (l, 1, p);
     add (l, 2, place ()); leave p; (take l, take l) end = (SOME 2, NONE)` *)
  val take : 'a line -> 'a option

  (* `leave p` says that who has the place `p` waits no more. *)
  val leave : place -> unit

  (* `park (w, p, was)` is `Fiber.park w`, after the mask was given back that
     `Lock.mask` gave as `was`.

     The caller, in line with the wait `w` at the place `p`, has let the lock go.

     An exception that comes instead, an interrupt, ends the wait and leaves
     the line, wherever between the two it is raised: a value that is given to
     the wait afterwards is refused.

     In a function that foreign code has called back nothing waits, and `Fail`
     is raised where nothing has been given to the wait by its end. What another
     worker's fiber gave it just before that is the result: whoever gave it was
     told that it was taken.

     Raises: `SML90.Interrupt` where an interrupt comes first. `Fail` where the
     fiber cannot wait. *)
  val park : 'a Fiber.wait * place * bool -> 'a

  (* `parkUntil (w, t, p, was)` is `Fiber.parkUntil (w, t)`, as `park (w, p,
     was)` is `Fiber.park w`.

     Raises: `SML90.Interrupt` where an interrupt comes first. `Fail` where the
     fiber cannot wait and `t` has not come. *)
  val parkUntil : 'a Fiber.wait * Time.time * place * bool -> 'a option

  (* `hold (w, until, p, was)` is `park (w, p, was)`, or `parkUntil (w, t, p,
     was)` where `until` is `SOME t`, without raising an exception.

     It is for who has to know whether it was given something though an exception
     came: a mutex that was handed to a fiber as it was interrupted has to be
     handed on.

     It gives what was given, `NONE` where nothing was, and the exception that
     came, in place of raising it, `NONE` where none did; and as it returns the
     mask is on again, for the caller to give back as `was`. Neither is there
     where the time came. *)
  val hold : 'a Fiber.wait * Time.time option * place * bool -> 'a option * exn option
end
