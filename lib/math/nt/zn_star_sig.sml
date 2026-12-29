(* Multiplicative groups `(Z/NZ)^*`, primitive roots, discrete logarithms,
   Coppersmith small-root attack, and Conrey Dirichlet characters with Gauss
   sums and conductor decomposition.

   Area: Mathematics

   Equivalents: PARI/GP `znstar`, `znprimroot`, `znorder`, `znlog`,
   `zncoppersmith`, `znsubgroupgenerators`, `znchar`, `znconreychar`,
   `znconreyexp`, `znconreylog`, `znconreyconductor`, `znchardecompose`,
   `zncharconductor`, `zncharinduce`, `zncharisodd`, `znchartokronecker`,
   `znchartoprimitive`, `znchargauss`; FLINT `dirichlet.h`; SageMath
   `DirichletGroup`. *)
signature ZN_STAR =
sig
  (* ---- Types ---- *)

  (* Precomputed structure of `(Z/NZ)^*` (`G = {modulus, order, invariants, gens}`). *)
  type group

  (* Dirichlet character modulo `N` in canonical `group` coordinates. *)
  type dchar

  (* ---- Structure of `(Z/NZ)^*` ---- *)

  (* `init n` computes the abelian group structure of `(Z/nZ)^*` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: PARI/GP `znstar`; FLINT `dirichlet_group_init`. *)
  val init : IntInf.int -> group

  (* `modulus g` returns `N`. *)
  val modulus : group -> IntInf.int

  (* `abelianGroup g` returns the abstract finite abelian group invariants of `g`. *)
  val abelianGroup : group -> AbelianGroup.t

  (* `gens g` returns the canonical generators `[g_1, ..., g_r]` of `(Z/NZ)^*` as residues in `[0, N)`, aligned with ascending `AbelianGroup.invariants (abelianGroup g)`. *)
  val gens : group -> IntInf.int list

  (* `primRoot n` returns the smallest primitive root modulo `n`, or `NONE` if `(Z/nZ)^*` is not cyclic.

     Equivalents: PARI/GP `znprimroot`; FLINT `n_primitive_root_prime`; SymPy `primitive_root`. *)
  val primRoot : IntInf.int -> IntInf.int option

  (* `elemOrder (a, n, orderOpt)` returns the multiplicative order of `a` in `(Z/nZ)^*`.

     Raises: `MathError.Error` with `Domain` if `gcd (a, n) <> 1`.

     Equivalents: PARI/GP `znorder`; SymPy `n_order`. *)
  val elemOrder : IntInf.int * IntInf.int * (IntInf.int * int) list option -> IntInf.int

  (* `dlog (x, base, n, orderOpt)` solves `base^e = x (mod n)` for minimal `e >= 0`, or `NONE` if no solution exists.

     Equivalents: PARI/GP `znlog`; FLINT `dlog.h`; SymPy `discrete_log`. *)
  val dlog : IntInf.int * IntInf.int * IntInf.int * (IntInf.int * int) list option -> IntInf.int option

  (* `subgroupGenerators (g, hnfSubgroup)` returns residue generators of a subgroup of `(Z/NZ)^*`.

     Equivalents: PARI/GP `znsubgroupgenerators`. *)
  val subgroupGenerators : group * AbelianGroup.subgroup -> IntInf.int list

  (* `coppersmith {polyCoeffs, modulus, xBound, betaOpt}` finds small integer roots of `P(x) = 0 (mod b)` via Coppersmith's LLL method.

     Returns all integer roots `|x| <= xBound` modulo divisors `b | modulus` satisfying `b >= modulus^beta`.

     Equivalents: PARI/GP `zncoppersmith`. *)
  val coppersmith : {polyCoeffs : IntInf.int vector, modulus : IntInf.int, xBound : IntInf.int, betaOpt : Rational.t option} -> IntInf.int list

  (* ---- Dirichlet characters and Conrey numbering ---- *)

  (* `charFromVec (g, exps)` constructs a Dirichlet character from exponent coordinates relative to `gens g`.

     Equivalents: PARI/GP `znchar`. *)
  val charFromVec : group * IntInf.int list -> dchar

  (* `conreyChar (g, m)` converts Conrey label `m` (`gcd (m, N) = 1`) into a `dchar`.

     Raises: `MathError.Error` with `Domain` if `gcd (m, N) <> 1`.

     Equivalents: PARI/GP `znconreychar`; FLINT `dirichlet_char_index`. *)
  val conreyChar : group * IntInf.int -> dchar

  (* `conreyExp (g, chi)` converts `chi` back to its canonical Conrey integer label `m in [1, N]`.

     Equivalents: PARI/GP `znconreyexp`. *)
  val conreyExp : group * dchar -> IntInf.int

  (* `conreyLog (g, m)` returns the discrete-log coordinate vector of `m` in `(Z/NZ)^*`.

     Equivalents: PARI/GP `znconreylog`. *)
  val conreyLog : group * IntInf.int -> IntInf.int list

  (* `conreyFromLog (g, logs)` reconstructs the Conrey integer `m in [1, N]` from primary Conrey coordinates `logs`.

     Raises: `MathError.Error` with `DimensionMismatch` if `logs` length does not match `g`.

     Equivalents: PARI/GP `znconreyexp`. *)
  val conreyFromLog : group * IntInf.int list -> IntInf.int

  (* `conreyConductor (g, m)` returns the exact conductor of Conrey character `m`.

     Equivalents: PARI/GP `znconreyconductor`. *)
  val conreyConductor : group * IntInf.int -> IntInf.int

  (* `charConductor (g, chi)` returns the minimal conductor `f | N` of `chi`.

     Equivalents: PARI/GP `zncharconductor`; FLINT `dirichlet_conductor_char`. *)
  val charConductor : group * dchar -> IntInf.int

  (* `charToPrimitive (g, chi)` returns `(g0, chi0)` where `g0 = (Z/fZ)^*` and `chi0` is the primitive character inducing `chi`.

     Equivalents: PARI/GP `znchartoprimitive`. *)
  val charToPrimitive : group * dchar -> group * dchar

  (* `charInduce (g, chi, newMod)` induces `chi` to a multiple `newMod` of `modulus g`.

     Raises: `MathError.Error` with `Domain` if `modulus g` does not divide `newMod`.

     Equivalents: PARI/GP `zncharinduce`. *)
  val charInduce : group * dchar * IntInf.int -> group * dchar

  (* `charDecompose (g, chi, q)` splits `chi` into its `q`-part and coprime part (`q | N`).

     Equivalents: PARI/GP `znchardecompose`. *)
  val charDecompose : group * dchar * IntInf.int -> dchar * dchar

  (* `charIsOdd (g, chi)` returns `true` iff `chi(~1) = ~1`.

     Equivalents: PARI/GP `zncharisodd`; FLINT `dirichlet_parity_char`. *)
  val charIsOdd : group * dchar -> bool

  (* `charToKronecker (g, chi)` returns `SOME D` (fundamental discriminant) if `chi` is quadratic (`order <= 2`), else `NONE`.

     Equivalents: PARI/GP `znchartokronecker`. *)
  val charToKronecker : group * dchar -> IntInf.int option

  (* `charEval prec (g, chi, x)` evaluates `chi(x)` as a `ComplexBall.t` (`0` when `gcd (x, N) > 1`).

     Equivalents: PARI/GP `chareval`; FLINT `acb_dirichlet_chi`. *)
  val charEval : int -> group * dchar * IntInf.int -> ComplexBall.t

  (* `charEvalRat (g, chi, x)` returns `r in Q cap [0, 1)` with `chi(x) = exp(2*pi*i*r)` for `gcd (x, N) = 1`.

     Raises: `MathError.Error` with `Domain` if `gcd (x, N) <> 1`.

     Equivalents: PARI/GP `chareval`. *)
  val charEvalRat : group * dchar * IntInf.int -> Rational.t

  (* `charExps (g, chi)` returns the canonical exponent coordinates of `chi` relative to `gens g`.

     Raises: `MathError.Error` with `DimensionMismatch` if `chi` rank does not match `g`.

     Equivalents: PARI/GP `znchar`. *)
  val charExps : group * dchar -> IntInf.int list

  (* `charGauss prec (g, chi, a)` computes the Gauss sum `tau_a(chi) = sum_{x mod N} chi(x) exp(2*pi*i*a*x/N)`.

     Equivalents: PARI/GP `znchargauss`; FLINT `acb_dirichlet_gauss_sum`. *)
  val charGauss : int -> group * dchar * IntInf.int -> ComplexBall.t

  (* `charMul (g, c1, c2)` multiplies two Dirichlet characters modulo `N`. *)
  val charMul : group * dchar * dchar -> dchar

  (* `charDiv (g, c1, c2)` computes `c1 * c2^-1`. *)
  val charDiv : group * dchar * dchar -> dchar

  (* `charConj (g, c)` returns the conjugate character `c^-1`. *)
  val charConj : group * dchar -> dchar

  (* `charPow (g, c, k)` raises `c` to signed power `k`. *)
  val charPow : group * dchar * IntInf.int -> dchar

  (* `charOrder (g, c)` returns the exact multiplicative order of `c`. *)
  val charOrder : group * dchar -> IntInf.int

  (* `charKer (g, c)` returns the HNF kernel subgroup `ker(c) <= (Z/NZ)^*`. *)
  val charKer : group * dchar -> AbelianGroup.subgroup

  (* `charGalois (g, c)` returns the Galois orbit of `c`. *)
  val charGalois : group * dchar -> dchar list
end
