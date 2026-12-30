(* Binary quadratic forms `a*x^2 + b*x*y + c*y^2` of positive or negative
   discriminant: Gauss composition, Shanks NUCOMP/NUDUPL, reduction with
   `SL_2(Z)` transforms, class numbers, class groups, ambiguous forms, genus
   characters, Hurwitz class numbers, Cornacchia's algorithm, prime
   representation, Hilbert/Weber class polynomials, and representation solving.

   Area: Mathematics

   Equivalents: Magma V2.30 `H35` (`QuadraticForms`, `IsFundamentalDiscriminant`,
   `Conductor`, `FundamentalDiscriminant`, `PrincipalForm`, `IsEquivalent`,
   `ClassGroup`, `AmbiguousForms`, `GenusCharacters`, `HilbertClassPolynomial`,
   `WeberClassPolynomial`); PARI/GP `Qfb`, `qfbcomp`, `qfbcompraw`,
   `qfbnucomp`, `qfbnupow`, `qfbpow`, `qfbpowraw`, `qfbred`, `qfbredsl2`,
   `qfbprimeform`, `qfbclassno`, `qfbhclassno`, `qfbcornacchia`, `qfbsolve`,
   `polclass`; FLINT `qfb.h`; SageMath `BinaryQF`. *)
signature QFB =
sig
  (* ---- Types ---- *)

  (* Binary quadratic form `a*x^2 + b*x*y + c*y^2` of discriminant `D = b^2 - 4*a*c`. *)
  eqtype t

  (* Unimodular `2x2` integer matrix in `SL_2(Z)`. *)
  type sl2 = {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int}

  (* Canonical form class group structure paired with independent generator forms. *)
  type class_group_result = {
    group : AbelianGroup.t,     (* Finite abelian group in ascending invariant order `d_1 | ... | d_k`. *)
    generators : t list         (* Canonical reduced primitive generator forms of orders `d_1, ..., d_k`. *)
  }

  (* ---- Construction and inspection ---- *)

  (* `make (a, b, c)` constructs the binary quadratic form `a*x^2 + b*x*y + c*y^2`.

     Raises: `MathError.Error` with `Domain` if `b^2 - 4*a*c` is a perfect square or `0`.

     Equivalents: PARI/GP `Qfb`; FLINT `qfb_t`; SageMath `BinaryQF`. *)
  val make : IntInf.int * IntInf.int * IntInf.int -> t

  (* `coeffs q` returns `(a, b, c)`. *)
  val coeffs : t -> IntInf.int * IntInf.int * IntInf.int

  (* `disc q` returns `D = b^2 - 4*a*c`. *)
  val disc : t -> IntInf.int

  (* `isPositiveDefinite q` returns `true` iff `disc q < 0` and `a > 0`. *)
  val isPositiveDefinite : t -> bool

  (* `eval (q, x, y)` evaluates `a*x^2 + b*x*y + c*y^2`. *)
  val eval : t * IntInf.int * IntInf.int -> IntInf.int

  (* ---- Reduction and `SL_2(Z)` equivalence ---- *)

  (* `red q` reduces `q` to its canonical reduced form (or one cycle step for indefinite `D > 0`).

     Equivalents: PARI/GP `qfbred`; FLINT `qfb_reduce`. *)
  val red : t -> t

  (* `redSl2 q` reduces `q` and returns `(reducedForm, M)` where `M in SL_2(Z)` transforms `q` to `reducedForm`.

     Equivalents: PARI/GP `qfbredsl2`. *)
  val redSl2 : t -> t * sl2

  (* ---- Composition and exponentiation ---- *)

  (* `comp (q1, q2)` computes the reduced Gauss composition of forms `q1` and `q2` of equal discriminant.

     Raises: `MathError.Error` with `RingMismatch` if discriminants differ.

     Equivalents: PARI/GP `qfbcomp`; FLINT `qfb_nucomp`. *)
  val comp : t * t -> t

  (* `compRaw (q1, q2)` computes unreduced Dirichlet/Gauss composition of `q1` and `q2`.

     Equivalents: PARI/GP `qfbcompraw`. *)
  val compRaw : t * t -> t

  (* `nucomp (q1, q2, l)` computes Shanks's NUCOMP composition with reduction bound `l = floor(|D/4|^(1/4))`.

     Equivalents: PARI/GP `qfbnucomp`; FLINT `qfb_nucomp`. *)
  val nucomp : t * t * IntInf.int -> t

  (* `pow (q, n)` computes the reduced `n`-th power of `q` in the form class group (`n in Z`).

     Equivalents: PARI/GP `qfbpow`; FLINT `qfb_pow`. *)
  val pow : t * IntInf.int -> t

  (* `powRaw (q, n)` computes the unreduced `n`-th power of `q`.

     Equivalents: PARI/GP `qfbpowraw`. *)
  val powRaw : t * IntInf.int -> t

  (* `nupow (q, n, l)` computes the `n`-th power of `q` via Shanks's NUDUPL/NUCOMP.

     Equivalents: PARI/GP `qfbnupow`. *)
  val nupow : t * IntInf.int * IntInf.int -> t

  (* `primeForm (d, p)` constructs a primitive form of discriminant `d` with leading coefficient `p`, or `NONE` if `(d/p) = ~1`.

     Equivalents: PARI/GP `qfbprimeform`; FLINT `qfb_prime_form`. *)
  val primeForm : IntInf.int * IntInf.int -> t option

  (* ---- Class numbers and Diophantine equations ---- *)

  (* `classNo d` computes the class number `h(d)` of discriminant `d` (Shanks baby-step giant-step for `d < 0`, regulator/cycles for `d > 0`).

     Raises: `MathError.Error` with `Domain` if `d` is not a valid non-square discriminant (`d mod 4 in {0, 1}`).

     Equivalents: PARI/GP `qfbclassno`. *)
  val classNo : IntInf.int -> IntInf.int

  (* `hurwitzClassNo n` computes the exact rational Hurwitz class number `H(n)` for `n >= 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `qfbhclassno`. *)
  val hurwitzClassNo : IntInf.int -> Rational.t

  (* `cornacchia (d, n)` solves `x^2 + d*y^2 = n` (or `4*n` with `cornacchia4`) in positive coprime integers for `d > 0`.

     Equivalents: PARI/GP `qfbcornacchia`. *)
  val cornacchia : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option

  (* `cornacchia4 (d, n)` solves `x^2 + d*y^2 = 4*n` in positive coprime integers (`d > 0`). *)
  val cornacchia4 : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option

  (* `solve (q, n, allFlag)` solves `q(x, y) = n` in integers (returning one solution or all primitive solutions up to units when `allFlag = true`).

     Equivalents: PARI/GP `qfbsolve`. *)
  val solve : t * IntInf.int * bool -> (IntInf.int * IntInf.int) list

  (* ---- Discriminants, equivalence, class groups, genus theory, and class polynomials (H35) ---- *)

  (* `isFundamentalDiscriminant d` returns `true` iff `d` is a non-square fundamental quadratic field discriminant (`d <> 1`).

     Equivalents: Magma V2.30 `H35` `IsFundamentalDiscriminant`; PARI/GP `isfundamental`. *)
  val isFundamentalDiscriminant : IntInf.int -> bool

  (* `conductor d` returns the positive conductor `f` such that `d = d_0 * f^2` with `d_0` fundamental.

     Raises: `MathError.Error` with `Domain` if `d` is not a valid non-square discriminant (`d mod 4 in {0, 1}`).

     Equivalents: Magma V2.30 `H35` `Conductor`. *)
  val conductor : IntInf.int -> IntInf.int

  (* `fundamentalDiscriminant n` returns the fundamental discriminant `d_0` of the quadratic field `Q(sqrt n)`.

     Raises: `MathError.Error` with `Domain` if `n = 0` or `n` is a perfect square.

     Equivalents: Magma V2.30 `H35` `FundamentalDiscriminant`; PARI/GP `coredisc`. *)
  val fundamentalDiscriminant : IntInf.int -> IntInf.int

  (* `principalForm d` returns the reduced principal binary quadratic form of discriminant `d`.

     Raises: `MathError.Error` with `Domain` if `d` is not a valid non-square discriminant (`d mod 4 in {0, 1}`).

     Equivalents: Magma V2.30 `H35` `PrincipalForm`. *)
  val principalForm : IntInf.int -> t

  (* `equivalentTransform (q1, q2)` returns `SOME M` in `SL_2(Z)` transforming `q1` to `q2`, or `NONE` if not properly equivalent.

     Satisfies `eval (q2, x, y) = eval (q1, u00*x + u01*y, u10*x + u11*y)` and `u00*u11 - u01*u10 = 1`.

     Equivalents: Magma V2.30 `H35` `IsEquivalent`. *)
  val equivalentTransform : t * t -> sl2 option

  (* `isEquivalent (q1, q2)` returns `true` iff `q1` and `q2` are properly `SL_2(Z)`-equivalent.

     Equivalents: Magma V2.30 `H35` `IsEquivalent`. *)
  val isEquivalent : t * t -> bool

  (* `classGroup d` computes the narrow form class group `Cl^+(d)` as canonical ascending `AbelianGroup.t` with generator forms.

     For `d < 0` this is the full class group `Cl(d)`; for `d > 0` it is the narrow proper-equivalence form class group.

     Raises: `MathError.Error` with `Domain` if `d` is invalid, or `Budget` if class order exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `H35` `ClassGroup`; PARI/GP `quadclassunit`. *)
  val classGroup : IntInf.int -> class_group_result

  (* `ambiguousForms d` returns canonical reduced representatives of the `2`-torsion subgroup `Cl^+(d)[2]`.

     Raises: `MathError.Error` with `Domain` if `d` is not a valid non-square discriminant.

     Equivalents: Magma V2.30 `H35` `AmbiguousForms`. *)
  val ambiguousForms : IntInf.int -> t list

  (* `genusCharacters q` returns the tuple of assigned Kronecker genus character values in `{~1, 1}` for primitive form `q`.

     Evaluates odd-prime characters `(n / p)` and applicable `2`-adic characters `(-4 / n)`, `(8 / n)`, `(-8 / n)` on a represented integer coprime to `disc q`.

     Raises: `MathError.Error` with `Domain` if `q` is not primitive (or negative definite).

     Equivalents: Magma V2.30 `H35` `GenusCharacters`. *)
  val genusCharacters : t -> int list

  (* `representPrime (q, p)` finds an integer solution `(x, y)` to `q(x, y) = p` for prime `p`, or `NONE` if none exists.

     Uses Cornacchia's algorithm and `SL_2(Z)` equivalence against prime forms.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 `H35` `Representations`; PARI/GP `qfbsolve`. *)
  val representPrime : t * IntInf.int -> (IntInf.int * IntInf.int) option

  (* `hilbertClassPoly d` computes ascending monic integer coefficients `#[c_0, ..., c_h]` of the Hilbert class polynomial `H_d(x)` (`d < 0`).

     Raises: `MathError.Error` with `Domain` if `d >= 0` or `d` is not a valid discriminant, or `Precision` if certification fails.

     Equivalents: Magma V2.30 `H35` `HilbertClassPolynomial`; PARI/GP `polclass`. *)
  val hilbertClassPoly : IntInf.int -> IntInf.int vector

  (* `weberClassPoly d` computes ascending monic integer coefficients `#[c_0, ..., c_h]` of the Weber class polynomial `W_d(x)` (`d < 0`, `d == 1 mod 8`).

     Uses Weber `f` when `3` does not divide `d` and Weber `f^3` when `3` divides `d`.

     Raises: `MathError.Error` with `Domain` if `d >= 0`, `d mod 8 <> 1`, or `d` is square, or `Precision` if certification fails.

     Equivalents: Magma V2.30 `H35` `WeberClassPolynomial`; PARI/GP `polclass(d, 1)`. *)
  val weberClassPoly : IntInf.int -> IntInf.int vector
end
