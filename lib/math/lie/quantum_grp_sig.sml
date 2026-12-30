(* Quantized universal enveloping algebras `U_q(g)` (`H112`) over `Q(q)` using
   de Graaf's algorithms: Lusztig PBW bases, Lusztig canonical bases, bar
   involution, Lusztig braid automorphisms `T_i`, crystals, and `R`-matrices.

   Represents coefficients exactly in `Rational.t RatFunc.rfrac` (`Q(q)`) and
   enforces `#maxPbwDegree` and `#maxWeightDim` from `LIE_BUDGET.t`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H112` (`Quantum Groups`), `QuantizedUEA`,
   `BarMap`, `BraidGroupAction`, `CanonicalElements`,
   `HighestWeightRepresentation`, `CrystalGraph`, `RMatrix`; GAP 4.12.1
   `QuaGroup`. *)
signature QUANTUM_GRP =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_datum

  (* Exact quantum scalar in the rational function field `Q(q)`. *)
  type q_scalar = Rational.t RatFunc.rfrac

  (* Sparse Laurent polynomial in `Z[q, q^-1]` as strictly ascending `(exponent, nonzeroCoeff)` pairs. *)
  type laurent_poly = (int * IntInf.int) list

  (* Single divided-power Lusztig root generator `F_alpha^(power)` or `E_alpha^(power)`. *)
  type pbw_gen = {
    rootIdx : int,     (* 0-based positive root index ordered by the reduced expression of `w_0`. *)
    power : int,       (* Positive divided-power exponent `>= 1`. *)
    isPositive : bool  (* `false` for `F_alpha^(k)`, `true` for `E_alpha^(k)`. *)
  }

  (* Toral Cartan part `prod K_i^{kExps[i]} * prod [K_i; c]_n` of a Lusztig PBW monomial. *)
  type toral_part = {
    kExps : IntInf.int vector,
    binomials : (int * int * int) list
  }

  (* Lusztig PBW monomial `F_part * K_part * E_part` in `U_q(g)`. *)
  type pbw_mono = {
    fPart : pbw_gen list,
    kPart : toral_part,
    ePart : pbw_gen list
  }

  (* Quantized universal enveloping algebra `U_q(g)` over `Q(q)` with fixed reduced expression of `w_0`. *)
  type t

  (* Canonical sparse `Q(q)`-linear combination of Lusztig PBW monomials in `U_q(g)`. *)
  type elt

  (* Element of Lusztig's canonical basis of `U_q^-(g)` indexed by its leading PBW monomial and weight. *)
  type canonical_elt = {
    monomial : pbw_gen list,
    element : elt,
    weight : IntInf.int vector
  }

  (* Finite-dimensional irreducible type-1 `U_q(g)`-representation `V_q(highestWeight)` over `Q(q)`. *)
  type q_rep = {
    highestWeight : IntInf.int vector,
    dim : int,
    weights : IntInf.int vector vector,
    eMatrices : q_scalar MatCtx.mat vector,
    fMatrices : q_scalar MatCtx.mat vector,
    kMatrices : q_scalar MatCtx.mat vector
  }

  (* Vertex of a Kashiwara crystal basis graph `B(lambda)` extracted from Lusztig's canonical basis. *)
  type crystal_node = {
    id : int,
    weight : IntInf.int vector,
    pbwLabel : pbw_gen list,
    eEdges : (int * int) list,
    fEdges : (int * int) list
  }

  (* Complete Kashiwara crystal basis graph `B(highestWeight)` with raising/lowering arrows `e_i`, `f_i`. *)
  type crystal_graph = {
    highestWeight : IntInf.int vector,
    nodes : crystal_node vector
  }

  (* ---- Construction and quantum scalar arithmetic ---- *)

  (* `make bdg (rd, w0Opt)` constructs `U_q(g)` for semisimple `rd` with optional reduced expression `w0Opt` of `w_0`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `rd` is not semisimple or `w0Opt` is not reduced for `w_0`.

     Equivalents: Magma V2.30 `QuantizedUEA`. *)
  val make : budget -> root_datum * int vector option -> t

  (* `fromName bdg name` constructs `U_q(g)` for finite semisimple Cartan name `name`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val fromName : budget -> string -> t

  (* `rootDatum uq` returns the underlying `ROOT_DATUM.t` of `uq`. *)
  val rootDatum : t -> root_datum

  (* `rank uq` returns the semisimple rank of `uq`. *)
  val rank : t -> int

  (* `w0Word uq` returns the fixed 1-based reduced expression of `w_0` defining the Lusztig PBW basis. *)
  val w0Word : t -> int vector

  (* Exact runtime field context for `Q(q)` (`Rational.t RatFunc.rfrac`). *)
  val qFieldCtx : q_scalar RingCtx.field_ctx

  (* Quantum indeterminate `q` in `Q(q)`. *)
  val qVar : q_scalar

  (* `qInteger (n, d)` evaluates `[n]_{q^d} = (q^{d*n} - q^{-d*n}) / (q^d - q^{-d})` in `Q(q)`.

     Raises: `MathError.Error` with `Domain` if `d <= 0`. *)
  val qInteger : int * int -> q_scalar

  (* `qFactorial (n, d)` evaluates `[n]!_{q^d}` for `n >= 0`, `d > 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `d <= 0`. *)
  val qFactorial : int * int -> q_scalar

  (* `qBinomial (n, k, d)` evaluates Gaussian binomial `[n choose k]_{q^d}` for `d > 0`.

     Raises: `MathError.Error` with `Domain` if `d <= 0`. *)
  val qBinomial : int * int * int -> q_scalar

  (* ---- PBW elements and Lusztig multiplication ---- *)

  (* `zero uq` returns `0` in `uq`. *)
  val zero : t -> elt

  (* `one uq` returns `1` in `uq`. *)
  val one : t -> elt

  (* `fromScalar (uq, c)` embeds scalar `c in Q(q)` into `uq`. *)
  val fromScalar : t * q_scalar -> elt

  (* `genE (uq, i)` returns simple Chevalley generator `E_i` (`1 <= i <= rank uq`).

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val genE : t * int -> elt

  (* `genF (uq, i)` returns simple Chevalley generator `F_i` (`1 <= i <= rank uq`).

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val genF : t * int -> elt

  (* `genK (uq, i)` returns toral generator `K_i` (`1 <= i <= rank uq`).

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val genK : t * int -> elt

  (* `genKInv (uq, i)` returns inverse toral generator `K_i^-1` (`1 <= i <= rank uq`).

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val genKInv : t * int -> elt

  (* `dividedF (uq, rootIdx, k)` constructs divided power `F_alpha^(k)` (`k >= 0`) for 0-based `rootIdx`.

     Raises: `MathError.Error` with `Domain` if `rootIdx` is out of range or `k < 0`. *)
  val dividedF : t * int * int -> elt

  (* `dividedE (uq, rootIdx, k)` constructs divided power `E_alpha^(k)` (`k >= 0`) for 0-based `rootIdx`.

     Raises: `MathError.Error` with `Domain` if `rootIdx` is out of range or `k < 0`. *)
  val dividedE : t * int * int -> elt

  (* `toTerms x` extracts canonical sorted `(q_scalar, pbw_mono)` terms of `x`. *)
  val toTerms : elt -> (q_scalar * pbw_mono) list

  (* `equal (uq, x, y)` tests exact PBW equality `x = y` in `uq`. *)
  val equal : t * elt * elt -> bool

  (* `add (uq, x, y)` computes `x + y` in `uq`. *)
  val add : t * elt * elt -> elt

  (* `sub (uq, x, y)` computes `x - y` in `uq`. *)
  val sub : t * elt * elt -> elt

  (* `neg (uq, x)` computes `-x` in `uq`. *)
  val neg : t * elt -> elt

  (* `scale (uq, c, x)` computes `c * x` in `uq`. *)
  val scale : t * q_scalar * elt -> elt

  (* `mul bdg (uq, x, y)` computes `x * y` via Levendorskii-Soibelman / de Graaf PBW straightening.

     Raises: `MathError.Error` with `Budget` if degree exceeds `#maxPbwDegree bdg`. *)
  val mul : budget -> t * elt * elt -> elt

  (* `toString (uq, x)` formats `x` in readable ASCII Lusztig PBW notation. *)
  val toString : t * elt -> string

  (* ---- Bar involution, braid automorphisms, canonical bases, crystals, and R-matrices ---- *)

  (* `barInvolution bdg (uq, x)` applies the `Q`-linear ring automorphism `q |-> q^-1`, `E_i |-> E_i`, `F_i |-> F_i`, `K_i |-> K_i^-1`.

     Equivalents: Magma V2.30 `BarMap`. *)
  val barInvolution : budget -> t * elt -> elt

  (* `isBarInvariant bdg (uq, x)` returns `true` iff `barInvolution bdg (uq, x) = x`. *)
  val isBarInvariant : budget -> t * elt -> bool

  (* `braidAuto bdg (uq, i, x)` applies Lusztig braid group automorphism `T_i` (`1 <= i <= rank uq`) to `x`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `BraidGroupAction`. *)
  val braidAuto : budget -> t * int * elt -> elt

  (* `braidAutoInv bdg (uq, i, x)` applies inverse Lusztig braid automorphism `T_i^-1` (`1 <= i <= rank uq`) to `x`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val braidAutoInv : budget -> t * int * elt -> elt

  (* `canonicalElements bdg (uq, beta)` computes Lusztig's canonical basis of `U_q^-(g)` at non-negative root-lattice weight `beta`.

     Equivalents: Magma V2.30 `CanonicalElements`. *)
  val canonicalElements :
      budget -> t * IntInf.int vector -> (canonical_elt list, canonical_elt list) MathError.decision

  (* `highestWeightRep bdg (uq, lambda)` builds finite-dimensional irreducible `U_q(g)`-module `V_q(lambda)` over `Q(q)`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `HighestWeightRepresentation`. *)
  val highestWeightRep : budget -> t * IntInf.int vector -> (q_rep, int) MathError.decision

  (* `crystalBasis bdg (uq, lambda)` extracts the Kashiwara crystal graph `B(lambda)` from the canonical basis.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `CrystalGraph`. *)
  val crystalBasis : budget -> t * IntInf.int vector -> (crystal_graph, int) MathError.decision

  (* `rMatrix bdg (uq, rep1, rep2)` evaluates the quantum `R`-matrix `R_{V,W} : rep1 (x) rep2 -> rep1 (x) rep2` over `Q(q)`.

     Equivalents: Magma V2.30 `RMatrix`. *)
  val rMatrix : budget -> t * q_rep * q_rep -> (q_scalar MatCtx.mat, int) MathError.decision

  (* `checkYangBaxter bdg (uq, r1, r2, r3)` verifies `R_{12} R_{13} R_{23} = R_{23} R_{13} R_{12}` on `r1 (x) r2 (x) r3`. *)
  val checkYangBaxter : budget -> t * q_rep * q_rep * q_rep -> bool
end
