(* A mutex: at most one fiber holds it at a time.

   It is for what takes a while, or waits for something, while no other fiber may
   come near what it guards:

       fun transfer (from, to, n) =
         protect (bank, fn () => (from := !from - n; to := !to + n))

   Who finds it held waits in line and leaves the machine to the others. It is
   handed on in the order in which they came: nobody who comes later has it
   before one that waits.

   A fiber that holds a mutex and locks it again waits for itself, for good. A
   mutex has no owner: any fiber may unlock it.

   In a function that foreign code has called back, no other fiber of its worker
   runs until it returns. So `lock` and `protect` raise `Fail` there where another
   fiber holds the mutex, and `unlock` may, of a mutex that was locked before the
   call, which is held still then: who called the foreign function unlocks it.

   Area: Concurrency

   Status: extension

   See also: `CONDITION`, `MVAR` *)
signature MUTEX =
sig
  (* A mutex, held or free. *)
  type mutex

  (* `new ()` is a mutex that nobody holds. *)
  val new : unit -> mutex

  (* `protect (m, f)` is `f ()`, done while the caller holds `m`, which it
     unlocks before it returns or raises an exception, whatever comes in between.

     It raises what `f` raises.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits for `m`;
     `f` is not done then.

     Example: `let val m = new () in ((protect (m, fn () => hd [])) handle Empty =>
     0, protect (m, fn () => 1)) end = (0, 1)` *)
  val protect : mutex * (unit -> 'a) -> 'a

  (* `lock m` waits until nobody else holds `m`, and has the caller hold it.

     Where it raises an exception the caller does not hold it. After it has
     returned the next one that comes leaves `m` locked, unless it is
     handled: `protect` sees to that.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits. *)
  val lock : mutex -> unit

  (* `tryLock m` is whether the caller holds `m` now, which it does where
     nobody held it.

     Example: `let val m = new () val a = tryLock m val b = tryLock m in unlock m;
     (a, b, tryLock m) end = (true, false, true)` *)
  val tryLock : mutex -> bool

  (* `unlock m` hands `m` to the first who waits for it, or leaves it to
     whoever comes.

     Raises: `Fail` where nobody holds `m`. *)
  val unlock : mutex -> unit
end
