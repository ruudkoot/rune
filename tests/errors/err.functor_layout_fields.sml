(* A constructor read boxed that the argument lays out in more fields than a
   descriptor may give is refused, where the argument's datatype is behind an
   opaque ascription too *)
structure Impl = struct
  type t = int * int * int * int * int * int * int * int * int
  datatype d = C of t
end
structure S :> sig type t datatype d = C of t end = Impl
functor F (X : sig type t datatype d = C of t end) = struct fun get (X.C p) = p end
structure R = F (S)
