(* Fork and join without fibers: a task is done where it is forked, and joined
   by its value. The programs that fork and join (task-*.sml) are written
   against this structure alone, so that another in its place gives them
   fibers.

     limit n   at most n tasks are fibers; one forked after them is done at once
     fork f    a task that does f
     join t    what t gave, once it is done; asked for once
     par (f, g)   what f and g give, g in a task of its own *)
structure Task :>
sig
  type 'a task
  val limit : int -> unit
  val fork : (unit -> 'a) -> 'a task
  val join : 'a task -> 'a
  val par : (unit -> 'a) * (unit -> 'b) -> 'a * 'b
end =
struct
  type 'a task = 'a
  fun limit (_ : int) = ()
  fun fork f = f ()
  fun join t = t
  fun par (f, g) = let val a = f () val b = g () in (a, b) end
end
