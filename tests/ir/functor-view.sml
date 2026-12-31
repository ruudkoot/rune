(* dump: --dump-after=mid *)
(* A structure's record is a tuple of its slots' own types (docs/ir.md,
   Functors compiled once): id's is a forall in Both's parameter (g2), and
   t -> t in Mono's (g1). Both gives its parameter to Mono as it lies, a
   record of less general slots, by functor_view. The record made for M has
   id at int. A use of a functor's function says what t is there. *)
signature MONO = sig type t val id : t -> t val x : t end
functor Mono (X : MONO) = struct val y = X.id X.x end
functor Both (X : sig type t val id : 'a -> 'a val x : t end) = struct structure Y = Mono (X) val z = X.id 7 end
structure A = struct type t = int fun id x = x val x = 5 end
structure B = Both (A)
structure M = Mono (A)
val n = B.Y.y + M.y
