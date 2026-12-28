(* Fibers, the threads of control of one program, and what one of them waits
   with for another.

   A program begins as one fiber, its top level, and `spawn` makes others.
   The runtime chooses which of those that are ready runs, and for how long:
   a program that needs an order between two of them makes it, by a wait. A
   fiber that has to wait for something parks, which leaves the machine to
   the others, until another gives it what it waits for. The program ends
   when its top level does, whatever the others are at, or when one of them
   calls `OS.Process.exit`. A child that `Posix.Process.fork` makes begins
   with the fiber that called it alone, and so does the world of an image
   (`Runtime.save`).

   Fibers share the values of the program. What two of them use at once is
   kept in the cells of `ATOMIC`, or in `ref` cells that a lock made of one
   of those guards.

   The structure is small by intent. Mutexes, conditions, channels, promises
   and scopes are Standard ML written over it and `ATOMIC`, and what all of
   them do where a fiber has to wait is this: begin a wait, put it where
   whoever serves it will look, and park. A cell that is filled once and
   read by whoever wants it, before that or after, is

       datatype 'a state = Empty of 'a wait list | Full of 'a
       fun read c =
         let val k = Atomic.ticket c
         in case Atomic.value k of
              Full x => x
            | Empty ws =>
                let val w = wait ()
                in if Atomic.compareAndSet (c, k, Empty (w :: ws)) then park w
                   else read c
                end
         end
       fun fill (c, x) =
         case Atomic.exchange (c, Full x) of
           Empty ws => List.app (fn w => ignore (unpark (w, x))) ws
         | Full _ => ()

   Area: Concurrency

   Status: extension

   Deviation: `FIBER/not-in-the-specification`. The specification has one
   thread of control. This signature is Rune's alone, and a program that uses
   it is not a portable one.

   Deviation: `FIBER/one-fiber-alone`. The program that `rune` makes by
   default runs fibers, interpreted or compiled as it runs, and so does one
   made with `--native`. One made with `--target=stack` has its first fiber
   alone, as has any on a machine of 32 bits or of the other byte order:
   `spawn` raises `Fail` there, and the rest does what it does for a fiber
   that is alone.

   Pinned by: `Fiber.*/another-*`

   See also: `ATOMIC`, `RUNTIME` *)
signature FIBER =
sig
  (* A fiber. Two are equal when they are one fiber; the name of one that
     has ended is never given to another. *)
  eqtype fiber

  (* ---- Making fibers ---- *)

  (* `spawn f` makes a fiber that does `f ()`, and is that fiber.

     It is ready to run at once, and whether it does so before `spawn`
     returns or later is the runtime's choice.

     An exception that `f` does not handle ends the program, as one that the
     top level does not handle does. A library that wants it otherwise
     handles it in the function it gives.

     Raises: `Fail` where the program runs one fiber alone.

     Example: `let val w = wait () in ignore (spawn (fn () =>
     ignore (unpark (w, 6 * 7)))); park w end = 42` *)
  val spawn : (unit -> unit) -> fiber

  (* `self ()` is the fiber that calls it.

     Example: `self () = self ()` *)
  val self : unit -> fiber

  (* `yield ()` lets the other fibers that are ready run before the caller
     goes on; where there are none it does nothing.

     The runtime ends the turn of a fiber that computes for long by itself,
     so nothing has to say `yield` for the others' sake.

     Raises: `Fail` in a function that foreign code has called back, which
     cannot leave its worker to another fiber; `SML90.Interrupt` where an
     `interrupt` waits for the caller. *)
  val yield : unit -> unit

  (* `interrupt f` makes `SML90.Interrupt` wait for the fiber `f`.

     It is raised once, from the wait that `f` is in or next comes to: `park`,
     `parkUntil`, `yield`, a sleep, an operation of the system's that waits,
     or the force of a suspension that another fiber evaluates. A wait so
     ended is over, and an `unpark` of it is `false`. A fiber that waits for
     nothing is let be until it does, and one that has ended for good, or
     that has only to end the program (`OS.Process.exit`).

     In the fiber that catches the user's interrupt (`Runtime.catchInterrupt`)
     it is raised where that is: where the fiber next calls a function or
     jumps back, too. Several that wait are one.

     It is a request: `f` may handle it and go on, as it may any exception,
     and may put it off, `Runtime.maskInterrupt` being each fiber's own.
     Where `f` does not handle it, it ends the program as any other does.

     Example: `let val w : int wait = wait ()
     in interrupt (self ()); (park w) handle SML90.Interrupt => 0 end = 0` *)
  val interrupt : fiber -> unit

  (* `workers ()` is how many of the program's fibers may run at the same
     moment, at least 1.

     Each worker of the runtime runs one. It is not `Runtime.processors`,
     which is what the machine has.

     Example: `workers () >= 1` *)
  val workers : unit -> int

  (* ---- The thread of a fiber ---- *)

  (* A thread of the process: the one that it began with, or one that is there
     for a fiber alone. *)
  datatype place = Main | Own

  (* `bound (p, f)` is `f ()`, for which the calling fiber runs on one thread
     of the process and on no other.

     Any of the runtime's workers runs a fiber, and after each wait it may be
     another, which is another thread. Standard ML does not show it, but a
     foreign library may keep something for the thread that calls it, as a
     context that is current, or be one that has to be called on the thread
     that the program began with, as those of windows and their events are on some systems.
     For the second there is `Main`, where other fibers run too while this one
     waits; for the first `Own`, a thread that no other fiber runs on until
     `f` is done, and that is gone then.

     Where the program has one worker (`workers`) it has one thread, on which
     all its fibers run, the calling one's `Own` too: what a library keeps
     there is for them all. So it is in the child that a fork makes in `f`.

     A fiber that `f` spawns is bound to nothing. Inside `f`, `bound` with the
     same place is the call alone. Each time that the fiber waits and goes on
     another thread is woken, which takes longer than to go on with the next
     fiber: this is for the calls that need it, and not to make anything
     faster. A foreign call that is declared to wait is made on this thread
     too, and holds up no other worker.

     Raises: `Fail` where the fiber is bound to the other place, in a
     function that foreign code has called back, and where the system gives no
     more threads; and what `f` raises.

     Example: `bound (Own, fn () => bound (Own, fn () => 6 * 7)) = 42`

     Example: `bound (Main, fn () => bound (Own, fn () => 0) handle Fail _ =>
     1) = 1` *)
  val bound : place * (unit -> 'a) -> 'a

  (* ---- Waiting ---- *)

  (* One wait of one fiber for one value of type `'a`.

     It is over once a value was given to it, once its fiber began another,
     and once its fiber ended. A wait that is over stays so, and does no harm
     where it is still held: what is given to it is refused. *)
  type 'a wait

  (* `wait ()` begins a wait of the calling fiber.

     A fiber has one wait at a time: beginning another ends the one before
     it, and a value that was given to that and not yet taken is lost. *)
  val wait : unit -> 'a wait

  (* `park w` is the value that `unpark (w, x)` gives.

     Where that was done already it returns at once; where it was not, the
     other fibers run until it is. Either way it takes the value, and a
     second `park w` raises `Fail`.

     Where no fiber is ready to run either, and none waits for anything from
     outside the program -- a time, an operation of the system's -- nothing
     can give the value any more, and the program ends with the error
     "deadlock: no fiber can run". A fiber that is parked on a wait that nothing else holds
     is in the same place, though the others go on: it never runs again,
     none of its handlers either, and its memory is taken back.

     Raises: `Fail` where `w` is not the present wait of the calling fiber,
     and where it would have to wait in a function that foreign code has
     called back; `SML90.Interrupt` where an `interrupt` comes first.

     Example: `let val w = wait () in ignore (unpark (w, "early")); park w
     end = "early"` *)
  val park : 'a wait -> 'a

  (* `parkUntil (w, t)` is `SOME x` as `park w` is `x`, and `NONE` where
     the clock of `Runtime.clock` reached `t` first.

     The wait is over either way: an `unpark` of it that comes after the time
     is `false`.

     A time that has passed asks only whether the value is there. Several
     fibers whose times come wake in the order of their times.

     Raises: `Fail` where `park w` does.

     Example: `let val w = wait () in ignore (unpark (w, 1)); parkUntil (w,
     Time.zeroTime) end = SOME 1`

     Example: `let val w : int wait = wait () in (parkUntil (w, Time.+
     (Runtime.clock (), Time.fromMilliseconds 1)), unpark (w, 1)) end =
     (NONE, false)` *)
  val parkUntil : 'a wait * Time.time -> 'a option

  (* `unpark (w, x)` gives `x` to the wait `w`, whose fiber is ready to run
     then, and is `true`; it is `false`, and does nothing, where `w` is over.

     So of several fibers that hold `w` and each give it a value, the one
     that is told `true` gave the value that the wait took: a fiber that
     waits for whichever of several things comes first puts one wait in all
     their places.

     Example: `let val w = wait () in (unpark (w, 1), unpark (w, 2), park w)
     end = (true, false, 1)`

     Example: `let val old = wait () val new = wait () in (unpark (old, 1),
     unpark (new, #"n"), park new) end = (false, true, #"n")` *)
  val unpark : 'a wait * 'a -> bool

  (* ---- A fiber's own values ---- *)

  (* A key, under which every fiber has a value of type `'a` of its own, or
     none. *)
  type 'a key

  (* `key ()` is a new key, under which no fiber has a value yet.

     A library makes the keys it needs once, as it is loaded: what a fiber
     has under a key stays with the fiber for as long as that lives. *)
  val key : unit -> 'a key

  (* `getLocal k` is `SOME` of the calling fiber's value under `k`, and
     `NONE` where it has set none. A new fiber has none, whatever the one
     that made it has.

     Example: `getLocal (key () : int key) = NONE` *)
  val getLocal : 'a key -> 'a option

  (* `setLocal (k, x)` makes `x` the calling fiber's value under `k`. No
     other fiber reads it or changes it.

     Example: `let val k = key () and l = key () in setLocal (k, 1);
     setLocal (l, "one"); setLocal (k, 2); (getLocal k, getLocal l) end =
     (SOME 2, SOME "one")` *)
  val setLocal : 'a key * 'a -> unit
end
