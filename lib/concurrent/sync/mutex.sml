(* Mutex: a lock that a fiber may hold for long and wait under, over the word
   and the line of MutexRep.

   Implements: MUTEX *)
structure Mutex :> MUTEX where type mutex = MutexRep.mutex =
struct
  structure M = MutexRep
  type mutex = M.mutex
  val new = M.new
  val tryLock = M.take
  fun unlock m = if M.leave m then () else raise Fail "Mutex.unlock: nobody holds the mutex"

  (* what waited for the mask is raised as it goes: the mutex goes back *)
  fun wait m =
    let val was = Lock.mask ()
    in M.enterWanted (m, was); Lock.unmask was handle e => (unlock m; raise e) end
  fun lock m = if M.take m then () else wait m

  (* The mask is on between the mutex and the handler that gives it back, on
     either side of `f`. *)
  fun protect (m, f) =
    let
      val was = Lock.mask ()
      val () = M.enter (m, was)
      val x = (Lock.unmask was; let val x = f () in ignore (Lock.mask ()); x end)
              handle e => (ignore (Lock.mask ()); ignore (M.leave m); Lock.unmask was; raise e)
    in ignore (M.leave m); Lock.unmask was; x end
end
