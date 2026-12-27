(* Things that may happen, of which a fiber waits for the first: the events of
   Concurrent ML, for channels and times.

   An event is a value. It says what a fiber offers to do, `sync` does it, and
   `choose` makes one offer of several, of which one is done and the others are
   not. So a server that reads from two channels until it is told to stop, or
   until nothing came for a second, is

       fun serve () =
         select [wrap (receive requests, fn r => (answer r; serve ())),
                 wrap (receive updates, fn u => (learn u; serve ())),
                 receive stop,
                 wrap (after (Time.fromSeconds 1), fn () => print "nothing\n")]

   *Which one.* Where several can happen as `sync` is called it is the first of
   them in the order they were given. A loop that is to serve all its channels
   evenly gives them in another order each time. Where none can the fiber waits,
   and it is the one that comes first.

   *Times.* A time is an event that can happen from then on. So where it has
   passed as `sync` is called, it is taken if it stands before the others that
   can happen, and not if it stands after them; where a value and the time come
   together while the fiber waits, it is the value.

   A choice may name one channel several times, to receive from it and to send
   to it even; it never meets itself.

   A fiber that waits here is interrupted as one that waits at a `CHANNEL` is,
   and then none of the events has happened. Nor has one where `sync` raises
   `Fail`, as it may in a function that foreign code has called back (`CHANNEL`).

   Of Concurrent ML's there is no `guard`, no `withNack`, and no event for the
   end of a fiber.

   Area: Concurrency

   Status: extension

   See also: `CHANNEL` *)
signature EVENT =
sig
  (* The channels of `CHANNEL`. *)
  type 'a channel

  (* Something that may happen, and that gives a value of type `'a` when it
     does. *)
  type 'a event

  (* `send (c, x)` is the event of `x` being given to a fiber that receives
     from `c`. *)
  val send : 'a channel * 'a -> unit event

  (* `receive c` is the event of a value being taken from a fiber that sends to
     `c`.

     Example: `let val c = Channel.new () in ignore (Fiber.spawn (fn () =>
     sync (send (c, 1)))); sync (receive c) end = 1` *)
  val receive : 'a channel -> 'a event

  (* `always x` can happen at any time, and gives `x`. At the end of a choice it
     is what is done where nothing before it can happen now.

     Example: `select [never, always 1, always 2] = 1`

     Example: `select [receive (Channel.new ()), always "nobody"] = "nobody"` *)
  val always : 'a -> 'a event

  (* `never` does not happen. *)
  val never : 'a event

  (* `at t` can happen once the clock of `Runtime.clock` has reached `t`.

     Example: `select [wrap (at Time.zeroTime, fn () => "late"), always "now"]
     = "late"` *)
  val at : Time.time -> unit event

  (* `after d` can happen once `d` has gone by since the `sync` that waits for
     it was called. One that would end past the last time there is does not
     happen.

     Example: `select [wrap (receive (Channel.new ()), fn () => "a value"), wrap
     (after (Time.fromMilliseconds 1), fn () => "too late")] = "too late"` *)
  val after : Time.time -> unit event

  (* `wrap (e, f)` is `e`, giving `f x` where `e` gives `x`. The function runs in
     the fiber that synchronised, after the event has happened, and may wait
     itself.

     Example: `sync (wrap (always 6, fn n => 7 * n)) = 42` *)
  val wrap : 'a event * ('a -> 'b) -> 'b event

  (* `choose es` is the event of one of `es` happening. Of none it is `never`.

     Example: `sync (choose [choose [], always 1]) = 1` *)
  val choose : 'a event list -> 'a event

  (* `sync e` waits until `e` can happen, does it, and is what it gives.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits, and what
     a function given to `wrap` raises.

     Complexity: in the number of the events of a choice, and no more where
     none can happen than where one can. *)
  val sync : 'a event -> 'a

  (* `select es` is `sync (choose es)`. *)
  val select : 'a event list -> 'a
end
