(* dump: --passes= --dump-after=lower *)
(* The functions of an open constructor (docs/ir.md, Functors compiled once),
   which see its object as one whose parts are of a type not known there: a
   part that Low would call a unit, and that is an int or a tuple, native code
   would store with no write barrier. A of Sig's t is read boxed, and is flat
   where Open's argument makes u a pair: f makes one and takes one apart. *)
signature SIG = sig type u datatype t = A of u | B val u : u end
functor Open (X : SIG) =
struct
  fun f (X.A v) = X.A v
    | f X.B = X.A X.u
end
structure Y = struct type u = int * int datatype t = A of u | B val u = (1, 2) end
structure Z = Open (Y)
val r = Z.f Y.B
