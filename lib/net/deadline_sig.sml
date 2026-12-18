(* Deadlines: instants on a clock that never goes back, by which an
   operation must be done, or never.

   The clock is the current driver's (`NET_DRIVER`): the system's monotonic
   clock (`Runtime.clock`) for the sockets of the system, a virtual one in a
   simulated network. A deadline is not a timeout: one set for a connection
   holds for every operation until it is set again, as Go's are, and an
   operation that would wait past it fails with `NetError.TimedOut`.

   Area: Networking and protocols

   See also: `NET_CONN`, `NET_DRIVER` *)
signature NET_DEADLINE =
sig
  (* A deadline: an instant of the clock, or never. *)
  type t

  (* No deadline at all.

     Example: `expired never = false` *)
  val never : t

  (* `now ()` is the present instant: a deadline that has passed.

     Example: `expired (now ()) = true` *)
  val now : unit -> t

  (* `after d` is the instant `d` from now. A negative `d` is now.

     Example: `expired (after (Time.fromSeconds 3600)) = false` *)
  val after : Time.time -> t

  (* `at i` is the instant `i` of the clock (`clock`). *)
  val at : Time.time -> t

  (* `instant d` is the instant of `d`, `NONE` for `never`. *)
  val instant : t -> Time.time option

  (* `earlier (a, b)` is whichever comes first.

     Example: `isSome (instant (earlier (never, now ())))` *)
  val earlier : t * t -> t

  (* `remaining d` is the time left until `d` (zero once it has passed), or
     `NONE` for `never`.

     Example: `remaining never = NONE` *)
  val remaining : t -> Time.time option

  (* `expired d` is whether `d` has passed. *)
  val expired : t -> bool

  (* `compare (a, b)` orders deadlines, `never` last. *)
  val compare : t * t -> order

  (* `clock ()` is the present instant of the current driver's clock. *)
  val clock : unit -> Time.time
end
