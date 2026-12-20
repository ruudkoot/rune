(* Valid `Equivalents:` usage across signature, specifications, structure, functor, and declaration.

   Area: Testing

   Status: optional

   Equivalents: PARI/GP `pari_t`; FLINT `fmpz_t`. *)
signature EQ =
sig
  (* An integer value.

     Equivalents: FLINT `fmpz_t`; SymPy `Integer`. *)
  type t

  (* An equality key.

     Equivalents: FLINT `ulong`. *)
  eqtype key

  (* A tree of values.

     Equivalents: PARI/GP `t_VEC`. *)
  datatype tree = Leaf | Node of tree * tree

  (* Raised on invalid input.

     Equivalents: PARI/GP `e_DOMAIN`. *)
  exception Bad

  (* `gcd (a, b)` returns the greatest common divisor of `a` and `b`.

     Equivalents: PARI/GP `gcd`; FLINT `fmpz_gcd`; SageMath `Integer.digits`. *)
  val gcd : t * t -> t
end

(* Implementation of `EQ`.

   Implements: EQ where type t = int and type key = int

   Equivalents: PARI/GP `GEN`; FLINT `fmpz`. *)
structure Eq : EQ where type t = int and type key = int =
struct
  type t = int
  type key = int
  datatype tree = Leaf | Node of tree * tree
  exception Bad
  fun gcd (a, b) = if b = 0 then a else gcd (b, a mod b)
end

(* Functor wrapper over `EQ`.

   Equivalents: FLINT `fmpz_mod_ctx_t`. *)
functor EqFn (X : EQ) : EQ =
struct
  open X
end

(* Top-level alias for `Eq.gcd`.

   Equivalents: PARI/GP `gcd`. *)
val topGcd = Eq.gcd
