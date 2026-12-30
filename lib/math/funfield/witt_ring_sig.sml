(* Finite-length `p`-typical Witt rings `W_n(R)` over any commutative
   `RingCtx.ring_ctx`, Witt addition and multiplication polynomials,
   Verschiebung `V`, Frobenius `F`, Teichmuller lifts, ghost components,
   `RingCtx.ring_ctx` adapters, and Artin-Schreier-Witt cyclic `p^n`-extensions
   of function fields in characteristic `p`.

   Area: Mathematics

   Equivalents: Magma V2.30 H47 `WittRing`, `WittVector`, `Frobenius`,
   `Verschiebung`, `TeichmullerLift`, `ArtinSchreierExtension`, `RngWitt`. *)
signature WITT_RING =
sig
  (* ---- Types ---- *)

  (* Handle for the length-`n` `p`-typical Witt ring `W_n(R)`. *)
  type 'a ring

  (* Length-`n` Witt vector `(a_0, ..., a_{n-1}) in W_n(R)`. *)
  type 'a vec

  (* ---- Construction and inspection ---- *)

  (* `create (bdg, baseCtx, p, len)` constructs the length-`len` `p`-typical Witt ring `W_len(R)` over commutative `baseCtx`.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `Budget` if `p` is not prime, `baseCtx` is non-commutative, or `len` exceeds `bdg`.

     Equivalents: Magma V2.30 H47 `WittRing(R, len)`. *)
  val create : FunFieldBudget.t * 'a RingCtx.ring_ctx * IntInf.int * int -> 'a ring

  (* `prime w` returns the Witt prime `p`. *)
  val prime : 'a ring -> IntInf.int

  (* `length w` returns the Witt truncation length `n`. *)
  val length : 'a ring -> int

  (* `baseCtx w` returns the underlying commutative ring context `R`. *)
  val baseCtx : 'a ring -> 'a RingCtx.ring_ctx

  (* `zero w` returns `(0, ..., 0)` in `W_n(R)`. *)
  val zero : 'a ring -> 'a vec

  (* `one w` returns `(1, 0, ..., 0)` in `W_n(R)`. *)
  val one : 'a ring -> 'a vec

  (* `fromVector (w, cs)` constructs a Witt vector from length-`n` component vector `cs`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length cs <> length w`. *)
  val fromVector : 'a ring * 'a vector -> 'a vec

  (* `toVector v` returns the component vector `(a_0, ..., a_{n-1})` of `v`. *)
  val toVector : 'a vec -> 'a vector

  (* `teichmuller (w, a)` returns the Teichmuller lift `[a] = (a, 0, ..., 0)` in `W_n(R)`.

     Equivalents: Magma V2.30 H47 `TeichmullerLift`. *)
  val teichmuller : 'a ring * 'a -> 'a vec

  (* `ghostComponents (w, v)` computes the ghost vector `(w_0, ..., w_{n-1})` where `w_k = sum_{i=0}^k p^i * a_i^(p^(k-i))`. *)
  val ghostComponents : 'a ring * 'a vec -> 'a vector

  (* `isZero (w, v)` returns `true` iff every component of `v` is zero. *)
  val isZero : 'a ring * 'a vec -> bool

  (* `equal (w, a, b)` tests componentwise equality `a = b` in `W_n(R)`. *)
  val equal : 'a ring * 'a vec * 'a vec -> bool

  (* `compare (w, a, b)` returns a canonical lexicographic ordering on `W_n(R)`. *)
  val compare : 'a ring * 'a vec * 'a vec -> order

  (* `toString (w, v)` formats `v` in ASCII tuple notation. *)
  val toString : 'a ring * 'a vec -> string

  (* ---- Witt arithmetic, Verschiebung, Frobenius, and polynomials ---- *)

  (* `add (w, a, b)` computes Witt vector addition `a + b` using exact `p`-typical Witt sum polynomials `S_k`. *)
  val add : 'a ring * 'a vec * 'a vec -> 'a vec

  (* `sub (w, a, b)` computes Witt vector subtraction `a - b` in `W_n(R)`. *)
  val sub : 'a ring * 'a vec * 'a vec -> 'a vec

  (* `neg (w, a)` computes the additive inverse `-a` in `W_n(R)`. *)
  val neg : 'a ring * 'a vec -> 'a vec

  (* `mul (w, a, b)` computes Witt vector multiplication `a * b` using exact `p`-typical Witt product polynomials `P_k`. *)
  val mul : 'a ring * 'a vec * 'a vec -> 'a vec

  (* `invOpt (w, a)` computes `a^-1` in `W_n(R)` iff the leading component `a_0` is a unit in `R`. *)
  val invOpt : 'a ring * 'a vec -> 'a vec option

  (* `verschiebung (w, a)` applies the Verschiebung shift `V(a_0, ..., a_{n-1}) = (0, a_0, ..., a_{n-2})`.

     Equivalents: Magma V2.30 H47 `Verschiebung`. *)
  val verschiebung : 'a ring * 'a vec -> 'a vec

  (* `frobenius (w, a)` applies the Witt Frobenius `F` (componentwise `p`-th power when `char R = p`, or universal `F_k` in general).

     Equivalents: Magma V2.30 H47 `Frobenius`. *)
  val frobenius : 'a ring * 'a vec -> 'a vec

  (* `artinSchreierOp (w, a)` computes the Artin-Schreier-Witt operator `F(a) - a` in `W_n(R)`. *)
  val artinSchreierOp : 'a ring * 'a vec -> 'a vec

  (* `wittSumPoly (p, k)` returns the universal integer Witt addition polynomial `S_k(X_0, ..., X_k, Y_0, ..., Y_k)`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if `p` is not prime or `k < 0`. *)
  val wittSumPoly : IntInf.int * int -> IntInf.int MPoly.mpoly

  (* `wittProdPoly (p, k)` returns the universal integer Witt product polynomial `P_k(X_0, ..., X_k, Y_0, ..., Y_k)`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if `p` is not prime or `k < 0`. *)
  val wittProdPoly : IntInf.int * int -> IntInf.int MPoly.mpoly

  (* `ringCtx w` exposes `W_n(R)` as a first-class commutative `RingCtx.ring_ctx`. *)
  val ringCtx : 'a ring -> 'a vec RingCtx.ring_ctx

  (* ---- Artin-Schreier-Witt cyclic `p^n`-extensions ---- *)

  (* `artinSchreierWittExtension (f, a, genName)` builds the cyclic `p^n`-extension `F(y_0, ..., y_{n-1})` defined by `F(y) - y = a` in `W_n(F)`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, `Unsupported`, or `Budget` on char `0`, reducible `a`, or budget overflow.

     Equivalents: Magma V2.30 H47 `FunctionField(a)` on Witt vectors. *)
  val artinSchreierWittExtension : 'a AlgFunField.field * 'a AlgFunField.elt vec * string -> 'a AlgFunField.tower_ext
end
