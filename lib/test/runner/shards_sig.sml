(* The shards of a run (docs/plans/testing/testing-time.md, D8 and M9;
   docs/testing.md, CI): its tests split into parts that as many jobs run
   at once, each test in one part with the tests it waits for, the parts
   balanced by a cost that is the same in every job, so that each job
   computes the same parts and together they run every test once.

   Area: Running tests *)
signature SHARDS =
sig
  (* `parse text` is the shard that `I/N` names: its number `I`, counted
     from 1, of `N`.

     Raises: `Fail` unless `text` is `I/N`, two numbers with
     `1 <= I <= N`.

     Example: `parse "3/8" = {index = 3, count = 8}`

     Example: `(ignore (parse "9/8"); false) handle Fail _ => true` *)
  val parse : string -> {index : int, count : int}

  (* `split {count, cost, after} tests` is `tests` in `count` shards, each
     in the order of `tests`.

     A test and the tests it waits for (`after leaf`, the paths among
     `tests`), and so every test joined to it by waiting, are one unit,
     in one shard. The units go, the costliest first by the sum of
     `cost path` of their tests, each at least 0.01 (the first in `tests`
     first of those that tie), each to the shard with the least cost so
     far (the first of those that tie): so tests of no known cost spread
     over the shards too. A test tagged `always`, a canary, is in every
     shard. *)
  val split : {count : int, cost : string -> real, after : 'a -> string list}
              -> {path : string, meta : Test.meta, leaf : 'a} list -> {path : string, meta : Test.meta, leaf : 'a} list list
end
