(* What the suite's concurrent programs have between fibers
   (examples/benchmarks/README.md, Concurrent programs;
   docs/plans/concurrent-runtime/concurrent-runtime.md, D60), over the
   structures Fiber and Atomic of Rune's Basis Library alone.

   It is written for fibers that may be parted from their work between any two
   instructions, and that run at the same time:
   * What is more than one word has a lock word, which is true while it is
     taken: who makes it true by an exchange and is given false has it, and
     frees it by a store. It is held over a few instructions and never while
     its holder waits. Who is given true lets the others run and tries again.
   * A fiber that is to wait begins a wait, puts it in line under the lock,
     frees the lock and parks on it. Who serves it takes it out of the line
     under the lock and gives it, once the lock is free, what it waits for. A
     wait takes one value, so that the value is the word that it was served
     and no fiber looks twice; one that is refused is of a fiber that waits no
     more, and the next in line is served in its place.
   * What several fibers add to is added to in one step. *)
structure Fibers =
struct
  structure Lock :>
  sig
    type lock
    val new : unit -> lock
    val acquire : lock -> unit
    val release : lock -> unit
  end =
  struct
    type lock = bool Atomic.t
    fun new () = Atomic.new false
    fun acquire lock = if Atomic.exchange (lock, true) then (Fiber.yield (); acquire lock) else ()
    fun release lock = Atomic.set (lock, false)
  end

  (* First in, first out, in two lists; for who holds the lock of what it is
     part of. *)
  structure Line =
  struct
    type 'a line = {front : 'a list ref, back : 'a list ref}
    fun new () : 'a line = {front = ref [], back = ref []}
    fun add ({back, ...} : 'a line, x) = back := x :: !back
    fun take ({front, back} : 'a line) =
      case !front of
        x :: rest => (front := rest; SOME x)
      | [] =>
          (case !back of
             [] => NONE
           | [x] => (back := []; SOME x)
           | l => (back := []; front := List.rev l; take {front = front, back = back}))
  end

  (* `each (n, f)` is what f i gives for every i of [0, n), each in a fiber of
     its own, once all are done *)
  fun each (n, f : int -> 'a) : 'a list =
    let
      val results = Array.array (n, NONE)
      val left = Atomic.new n
      val all = Fiber.wait ()
      fun one i () =
        (Array.update (results, i, SOME (f i));
         if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ())
      fun go i = if i = n then () else (ignore (Fiber.spawn (one i)); go (i + 1))
    in
      if n = 0 then [] else (go 0; Fiber.park all; List.tabulate (n, fn i => valOf (Array.sub (results, i))))
    end

  (* A channel without room: a send and a receive meet. *)
  structure Channel =
  struct
    datatype 'a channel =
      Channel of {lock : Lock.lock, receivers : 'a Fiber.wait Line.line, senders : ('a * unit Fiber.wait) Line.line}
    fun new () = Channel {lock = Lock.new (), receivers = Line.new (), senders = Line.new ()}
    fun send (c as Channel {lock, receivers, senders}, x) =
      (Lock.acquire lock;
       case Line.take receivers of
         SOME w => (Lock.release lock; if Fiber.unpark (w, x) then () else send (c, x))
       | NONE => let val w = Fiber.wait () in Line.add (senders, (x, w)); Lock.release lock; Fiber.park w end)
    fun receive (c as Channel {lock, receivers, senders}) =
      (Lock.acquire lock;
       case Line.take senders of
         SOME (x, w) => (Lock.release lock; if Fiber.unpark (w, ()) then x else receive c)
       | NONE => let val w = Fiber.wait () in Line.add (receivers, w); Lock.release lock; Fiber.park w end)
  end

  (* A mailbox: a send never waits. *)
  structure Mailbox =
  struct
    datatype 'a mailbox = Mailbox of {lock : Lock.lock, messages : 'a Line.line, receivers : 'a Fiber.wait Line.line}
    fun new () = Mailbox {lock = Lock.new (), messages = Line.new (), receivers = Line.new ()}
    fun send (m as Mailbox {lock, messages, receivers}, x) =
      (Lock.acquire lock;
       case Line.take receivers of
         SOME w => (Lock.release lock; if Fiber.unpark (w, x) then () else send (m, x))
       | NONE => (Line.add (messages, x); Lock.release lock))
    fun receive (Mailbox {lock, messages, receivers}) =
      (Lock.acquire lock;
       case Line.take messages of
         SOME x => (Lock.release lock; x)
       | NONE => let val w = Fiber.wait () in Line.add (receivers, w); Lock.release lock; Fiber.park w end)
  end

  (* A mutex, which who gives it back hands to the first in line. *)
  structure Mutex =
  struct
    datatype mutex = Mutex of {lock : Lock.lock, held : bool ref, line : unit Fiber.wait Line.line}
    fun new () = Mutex {lock = Lock.new (), held = ref false, line = Line.new ()}
    fun lock (Mutex {lock, held, line}) =
      (Lock.acquire lock;
       if !held then let val w = Fiber.wait () in Line.add (line, w); Lock.release lock; Fiber.park w end
       else (held := true; Lock.release lock))
    fun unlock (m as Mutex {lock, held, line}) =
      (Lock.acquire lock;
       case Line.take line of
         SOME w => (Lock.release lock; if Fiber.unpark (w, ()) then () else unlock m)
       | NONE => (held := false; Lock.release lock))
  end

  (* A condition, whose line the mutex guards that all its callers hold. *)
  structure Condition =
  struct
    datatype condition = Condition of unit Fiber.wait Line.line
    fun new () = Condition (Line.new ())
    fun wait (Condition line, mutex) =
      let val w = Fiber.wait () in Line.add (line, w); Mutex.unlock mutex; Fiber.park w; Mutex.lock mutex end
    fun signal (c as Condition line) =
      case Line.take line of
        SOME w => if Fiber.unpark (w, ()) then () else signal c
      | NONE => ()
  end

  (* A buffer of so many places, over a mutex and two conditions. *)
  structure Buffer =
  struct
    datatype 'a buffer =
      Buffer of {places : 'a option array, first : int ref, count : int ref,
                 mutex : Mutex.mutex, notFull : Condition.condition, notEmpty : Condition.condition}
    fun new places =
      Buffer {places = Array.array (places, NONE), first = ref 0, count = ref 0,
              mutex = Mutex.new (), notFull = Condition.new (), notEmpty = Condition.new ()}
    fun put (Buffer {places, first, count, mutex, notFull, notEmpty}, x) =
      let fun room () = if !count = Array.length places then (Condition.wait (notFull, mutex); room ()) else ()
      in
        Mutex.lock mutex;
        room ();
        Array.update (places, (!first + !count) mod Array.length places, SOME x);
        count := !count + 1;
        Condition.signal notEmpty;
        Mutex.unlock mutex
      end
    fun take (Buffer {places, first, count, mutex, notFull, notEmpty}) =
      let
        val () = Mutex.lock mutex
        fun some () = if !count = 0 then (Condition.wait (notEmpty, mutex); some ()) else ()
        val () = some ()
        val x = Array.sub (places, !first)
      in
        Array.update (places, !first, NONE);
        first := (!first + 1) mod Array.length places;
        count := !count - 1;
        Condition.signal notFull;
        Mutex.unlock mutex;
        valOf x
      end
  end

  (* Transactions on variables that hold ints. A variable has a version, which
     is odd while a commit holds the variable. A transaction keeps what it
     writes to itself; it reads a variable's version, its value and its version
     again, and is begun again where they do not agree. To commit it takes the
     variables it wrote in the order of their numbers, looks whether what it
     read is as it was, stores, and lets go. *)
  structure Transaction =
  struct
    datatype variable = Variable of {number : int, value : int Atomic.t, version : int Atomic.t}
    datatype log = Log of {reads : (variable * int) list ref, writes : (variable * int) list ref}
    exception Again
    val numbers = Atomic.new 0
    val commits = Atomic.new 0
    val aborts = Atomic.new 0

    fun new x = Variable {number = Atomic.fetchAdd (numbers, 1), value = Atomic.new x, version = Atomic.new 0}
    fun written (_, []) = NONE
      | written (n : int, (Variable {number, ...}, x : int) :: rest) = if n = number then SOME x else written (n, rest)
    fun read (Log {reads, writes}, v as Variable {number, value, version}) =
      case written (number, !writes) of
        SOME x => x
      | NONE =>
          let val seen = Atomic.get version val x = Atomic.get value
          in
            if seen mod 2 = 1 orelse Atomic.get version <> seen then raise Again
            else (reads := (v, seen) :: !reads; x)
          end
    fun write (Log {writes, ...}, v as Variable {number, ...}, x) =
      let
        fun put [] = [(v, x)]
          | put (all as (w as (Variable {number = n, ...}, _)) :: rest) =
              if n = number then (v, x) :: rest else if n > number then (v, x) :: all else w :: put rest
      in writes := put (!writes) end

    fun letGo by = List.app (fn (Variable {version, ...}, _) => ignore (Atomic.fetchAdd (version, by)))
    fun takeAll ([], _) = true
      | takeAll ((w as (Variable {version, ...}, _)) :: rest, taken) =
          let val k = Atomic.ticket version val seen = Atomic.value k
          in
            if seen mod 2 = 0 andalso Atomic.compareAndSet (version, k, seen + 1) then takeAll (rest, w :: taken)
            else (letGo ~1 taken; false)
          end
    fun commit (Log {reads, writes}) =
      let
        fun asItWas (Variable {number, version, ...}, seen) =
          let val now = Atomic.get version
          in now = seen orelse (now = seen + 1 andalso isSome (written (number, !writes))) end
      in
        takeAll (!writes, [])
        andalso
          if List.all asItWas (!reads) then
            (List.app (fn (Variable {value, ...}, x) => Atomic.set (value, x)) (!writes); letGo 1 (!writes); true)
          else (letGo ~1 (!writes); false)
      end
    fun atomically (body : log -> 'a) : 'a =
      let
        val log = Log {reads = ref [], writes = ref []}
        val result = SOME (body log) handle Again => NONE
      in
        if isSome result andalso commit log then (ignore (Atomic.fetchAdd (commits, 1)); valOf result)
        else (ignore (Atomic.fetchAdd (aborts, 1)); Fiber.yield (); atomically body)
      end
  end

  (* what depends on the schedule, on standard error *)
  fun tell (what, n) = TextIO.output (TextIO.stdErr, what ^ " " ^ Int.toString n ^ "\n")
end
