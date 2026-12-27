(* Poly/ML's threads, mutexes and condition variables, for programs that were
   written with them.

   A thread is a fiber, with what Poly/ML's have beside it: attributes, among
   them what an interrupt does, and a store of its own. An exception that a
   thread does not handle ends that thread alone. What a program is to have
   that is new is better written with `Task`, `Scope`, `Mutex` and `Channel`.

   Deviation: `THREAD/no-asynchronous-interrupts`. An interrupt is raised where
   its thread waits, or next comes to wait, and nowhere else, whatever the
   interrupt state: `InterruptAsynch` and `InterruptAsynchOnce` are remembered,
   and do what `InterruptSynch` does. A thread that computes hears of one where
   it calls `testInterrupt`. The thread that catches the user's interrupt
   (`Runtime.catchInterrupt`) is the one that has interrupts raised while it
   computes.

   Deviation: `THREAD/no-kill`. There is no `kill`: a thread that is ended
   anywhere leaves what it holds locked and what it changes half changed.

   In a function that foreign code has called back what waits raises `Fail`, since
   no other thread runs until it returns.

   Area: Concurrency

   Status: extension

   See also: `UNIVERSAL`, `FIBER` *)
signature THREAD =
sig
  (* What the functions here raise where something is wrong, with what it is. *)
  exception Thread of string

  (* Threads. *)
  structure Thread :
  sig
    (* A thread. Two are equal where they are one. *)
    eqtype thread

    (* What a thread has set.

       `EnableBroadcastInterrupt` says whether `broadcastInterrupt` is for it as
       well, and `InterruptState` what an interrupt does. `MaximumMLStack` is
       remembered and does nothing: `runevm --stack-size` is the limit of
       every fiber's stack. *)
    datatype threadAttribute =
        EnableBroadcastInterrupt of bool
      | InterruptState of interruptState
      | MaximumMLStack of int option
    (* What an interrupt does: with `InterruptDefer` it waits until the thread
       has another state, and else it is raised where the thread waits. *)
    and interruptState = InterruptDefer | InterruptSynch | InterruptAsynch | InterruptAsynchOnce

    (* `fork (f, attributes)` is a new thread that does `f ()`. It is over as `f`
       returns or raises an exception.

       What is not among the attributes is `EnableBroadcastInterrupt false`,
       `InterruptState InterruptSynch` and `MaximumMLStack NONE`.

       Raises: `Thread` where an attribute is there twice, and where the program
       runs one fiber alone. *)
    val fork : (unit -> unit) * threadAttribute list -> thread

    (* `exit ()` ends the calling thread.

       It raises an exception for that, which a handler for every exception
       takes; and it does not end the thread that the program began with,
       where nothing handles it, but the program.

       It raises an exception that has no name here. *)
    val exit : unit -> unit

    (* `isActive t` is whether `t` is not over. One that `fork` did not make is
       active for good. *)
    val isActive : thread -> bool

    (* `equal (t, u)` is `t = u`.

       Example: `equal (self (), self ())` *)
    val equal : thread * thread -> bool

    (* `self ()` is the calling thread. A fiber that `fork` did not make is one
       as well. *)
    val self : unit -> thread

    (* `SML90.Interrupt`, by the name that Poly/ML has for it here. *)
    exception Interrupt

    (* `interrupt t` has `Interrupt` raised in `t`, as its state says.

       Raises: `Thread` where `t` is over. *)
    val interrupt : thread -> unit

    (* `broadcastInterrupt ()` is `interrupt t` for every thread `t` that has set
       `EnableBroadcastInterrupt true`. *)
    val broadcastInterrupt : unit -> unit

    (* `testInterrupt ()` raises `Interrupt` where one waits for the calling
       thread and is not deferred. It lets others that are ready run.

       Raises: `Interrupt`.

       Example: `(interrupt (self ()); testInterrupt (); false) handle Interrupt =>
       true` *)
    val testInterrupt : unit -> unit

    (* `getLocal t` is `SOME` of what the calling thread keeps under the tag `t`,
       and `NONE` where it has set nothing. *)
    val getLocal : 'a Universal.tag -> 'a option

    (* `setLocal (t, x)` has the calling thread keep `x` under the tag `t`.

       Example: `let val t = Universal.tag () in setLocal (t, 1); setLocal (t, 2);
       getLocal t end = SOME 2` *)
    val setLocal : 'a Universal.tag * 'a -> unit

    (* `setAttributes attributes` changes those attributes of the calling
       thread, and leaves the others as they are.

       Raises: `Thread` where one is there twice, and then changes none.

       Raises: `Interrupt` where one waits and the state asks for it at once. *)
    val setAttributes : threadAttribute list -> unit

    (* `getAttributes ()` is the attributes of the calling thread, each once. *)
    val getAttributes : unit -> threadAttribute list

    (* `numProcessors ()` is how many threads run at the same moment
       (`Fiber.workers`). *)
    val numProcessors : unit -> int

    (* `numPhysicalProcessors ()` is `SOME` of how many processors the program may
       use (`Runtime.processors`). *)
    val numPhysicalProcessors : unit -> int option
  end

  (* Mutexes. They are those of the structure `Mutex` of `concurrent/sync`, by
     Poly/ML's names. *)
  structure Mutex :
  sig
    (* What one thread at a time holds. *)
    type mutex

    (* `mutex ()` is a mutex that nobody holds. *)
    val mutex : unit -> mutex

    (* `lock m` waits until nobody else holds `m`, and has the caller hold it. No
       interrupt ends that wait. A thread that holds `m` waits for itself, for
       good. *)
    val lock : mutex -> unit

    (* `unlock m` hands `m` to the first who waits for it, or leaves it to
       whoever comes.

       Raises: `Fail` where nobody holds `m`. *)
    val unlock : mutex -> unit

    (* `trylock m` is whether the caller holds `m` now, which it does where nobody
       held it.

       Example: `let val m = mutex () in (trylock m, trylock m) end = (true,
       false)` *)
    val trylock : mutex -> bool
  end

  (* Condition variables. They are the conditions of `concurrent/sync`, by
     Poly/ML's names. *)
  structure ConditionVar :
  sig
    (* Where threads wait for what a mutex guards to change. *)
    type conditionVar

    (* `conditionVar ()` is one that nobody waits at. *)
    val conditionVar : unit -> conditionVar

    (* `wait (c, m)` unlocks `m`, waits for a signal at `c`, and locks `m`
       again.

       The caller holds `m` as it returns, and as it raises an exception.

       Raises: `Thread.Interrupt` where an interrupt comes before the signal.

       Raises: `Fail` where nobody holds `m`. *)
    val wait : conditionVar * Mutex.mutex -> unit

    (* `waitUntil (c, m, t)` is `wait (c, m)`, but for no longer than until
       `Time.now ()` is `t`, and is whether a signal came.

       The time that is left is worked out as it begins, and setting the
       system's clock does not change it.

       It raises what `wait (c, m)` does. *)
    val waitUntil : conditionVar * Mutex.mutex * Time.time -> bool

    (* `signal c` wakes the first who waits at `c`, where anybody does. *)
    val signal : conditionVar -> unit

    (* `broadcast c` wakes all who wait at `c`. *)
    val broadcast : conditionVar -> unit
  end
end
