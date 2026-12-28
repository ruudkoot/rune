(* Fork and join: a function done in a fiber of its own, and its value once
   somebody asks.

   A task that raises an exception keeps it for `join`, and does not end the
   program.

       fun sum (Leaf x) = x
         | sum (Node (l, r)) =
             if small l then sum l + sum r
             else op + (par (fn () => sum l, fn () => sum r))

   When one half raises an exception, the other is not stopped. `par` waits
   until both are over, and raises the exception then: that of its first half
   arrives only once the second has ended, however long that takes, and never
   where the second never ends. So what is raised is the same in whatever order
   the two run, and nothing that `par` began outlives it, but in two cases that
   are told of there: a second interrupt, and a function that foreign code has
   called back. `parFor` and `parReduce` do the same for their pieces. Where the
   rest is to be given up as soon as one part fails, use a scope (`SCOPE`),
   which cancels it.

   How big does a task have to be? `par` costs what some 90 calls of a small function
   do. A task that is worth a thousand of them pays a tenth for being one, and
   one that is worth less pays more: so a function that divides its work goes on
   without `par` below some size, which `parFor` and `parReduce` are given as the
   grain. Where the program has one worker (`Fiber.workers`) nothing is won by a
   task, and it is that share that is lost.

   In a function that foreign code has called back, no other fiber of its worker
   runs until it returns. So `join` raises `Fail` there where the task is not
   over, and so does `par` once it has done its first half, unless another worker
   has done the second meanwhile: it is done later then. `limit 0` before the call
   has `par` do both itself.

   Area: Concurrency

   Status: extension

   See also: `SCOPE`, `PROMISE`, `FIBER` *)
signature TASK =
sig
  (* A function under way in a fiber of its own, or what became of it. *)
  type 'a task

  (* `fork f` has `f ()` done in a fiber of its own.

     Raises: `Fail` where the program runs one fiber alone (`Fiber.spawn`). *)
  val fork : (unit -> 'a) -> 'a task

  (* `join t` is what the function of `t` gives, once it has, or raises what
     it raised. Any number of fibers may join a task, as often as they like.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits; the task
     goes on.

     Example: `let val t = fork (fn () => 6 * 7) in join t + join t end = 84`

     Example: `(join (fork (fn () => hd [])) handle Empty => 0) = 0` *)
  val join : 'a task -> 'a

  (* `par (f, g)` is `(f (), g ())`, the second done in a fiber of its own while
     the first is done in the caller's.

     Where one of them raises an exception, the other is not stopped. `par` waits
     until both are over and raises it then. Where both raise one, it raises that
     of `f`, and that of `g` is lost.

     Where many tasks are under way (`limit`), and in a program that runs one
     fiber alone, both are done in the caller, the first and then the second. If
     `f` raises an exception there, `g` is not begun. And neither may wait for
     something that the other does.

     An interrupt that ends `f`, or that comes while `par` waits for `g`, is
     given to `g` as well (`Fiber.interrupt`), so that `g` ends where it next
     waits; `par` waits for that and raises `SML90.Interrupt`, whatever the two
     have raised. A second interrupt ends this wait: but for a function that
     foreign code has called back that is the one case in which `par` raises an
     exception while `g` may still run.

     It raises what `f` or `g` raises.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits.

     Raises: `Fail` in a function that foreign code has called back, where `g` is
     not over once `f` is. With several workers (`Fiber.workers`) another may have
     done it by then, and `par` gives both values there as it does elsewhere.

     Example: `par (fn () => 1, fn () => "two") = (1, "two")`

     Example: `(#1 (par (fn () => hd [], fn () => raise Fail "later")) handle Empty => 0) = 0`

     Example: `let val over = Atomic.new false in (par (fn () => raise Fail "f",
     fn () => (Fiber.yield (); Atomic.set (over, true))); ()) handle Fail _ => ();
     Atomic.get over end` *)
  val par : (unit -> 'a) * (unit -> 'b) -> 'a * 'b

  (* `parFor (lo, hi, grain, f)` does `f i` for every `i` from `lo` up to but
     not `hi`, in pieces of at most `grain` of them, each piece in order and
     the pieces in any.

     A grain below 1 is 1. A piece that raises an exception ends there, and the
     others are not stopped: as with `par`, the exception is raised once all are
     over, that of the first piece where several raise one.

     Example: `let val sum = Atomic.new 0 in parFor (0, 100, 10, fn i => ignore
     (Atomic.fetchAdd (sum, i))); Atomic.get sum end = 4950` *)
  val parFor : int * int * int * (int -> unit) -> unit

  (* `parReduce (lo, hi, grain, piece, both)` is what `piece` gives for the parts
     of the integers from `lo` up to but not `hi`, put together with `both`.

     Each part has at most `grain` of them, and `piece (i, j)` is for those from
     `i` up to but not `j`. Two neighbours are put together, the lower first, so
     that `both` need be associative and no more. Of no integers it is `piece
     (lo, hi)`. A grain below 1 is 1.

     It raises what `piece` or `both` raises, once all the parts are over, as
     `par` does.

     Example: `parReduce (0, 26, 4, fn (i, j) => CharVector.tabulate (j - i, fn
     k => chr (97 + i + k)), op ^) = "abcdefghijklmnopqrstuvwxyz"` *)
  val parReduce : int * int * int * (int * int -> 'a) * ('a * 'a -> 'a) -> 'a

  (* `limit n` lets `par`, and what is made of it, have at most `n` tasks under
     way at a time in the whole program, and is what the limit was before.

     Past it `par` does both of its functions itself. It is 1000 at first: a
     bound on what a program takes that divides its work too finely, and no care
     for the grain. With 0 nothing is done in a fiber of its own but what `fork`
     is given.

     Example: `let val was = limit 0 val both = par (fn () => 1, fn () => 2) in
     (limit was, both) end = (0, (1, 2))` *)
  val limit : int -> int
end
