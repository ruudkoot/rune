(* Binary quadratic forms `a*x^2 + b*x*y + c*y^2` of positive or negative
   discriminant: Gauss composition, Shanks NUCOMP/NUDUPL, reduction with
   `SL_2(Z)` transforms, class numbers, Hurwitz class numbers, Cornacchia's
   algorithm, and representation solving.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Qfb`, `qfbcomp`, `qfbcompraw`, `qfbnucomp`,
   `qfbnupow`, `qfbpow`, `qfbpowraw`, `qfbred`, `qfbredsl2`, `qfbprimeform`,
   `qfbclassno`, `qfbhclassno`, `qfbcornacchia`, `qfbsolve`; FLINT `qfb.h`;
   SageMath `BinaryQF`. *)
signature QFB =
sig
  (* ---- Types ---- *)

  (* Binary quadratic form `a*x^2 + b*x*y + c*y^2` of discriminant `D = b^2 - 4*a*c`. *)
  eqtype t

  (* Unimodular `2x2` integer matrix in `SL_2(Z)`. *)
  type sl2 = {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int}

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
end
