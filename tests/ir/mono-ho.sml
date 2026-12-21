(* dump: --passes=shake,lift,mono,workers,simplify,inline,specialise --dump-after=mono --dump-after=simplify *)
(* The pass mono (ir-and-optimization M3, D13 B), zebra's shape: count
   takes a function, so it is copied at int, where it is used; in the copy
   it calls fold at closed types, so fold, which takes a function too, is
   copied at them as well, and simplify's specialisation, which copies
   only at closed types, copies fold's copy for the local function count
   gives it, whose call is then known and put in place. In the polymorphic
   count, fold is called at 'a, and given a function of a type that names
   'a, which specialisation leaves. *)
fun fold f acc l = case l of [] => acc | x :: r => fold f (f (x, acc)) r
fun count p l = fold (fn (x, n) => if p x then n + 1 else n) 0 l
val r = count (fn x => x > 2) [1, 2, 3, 4]
