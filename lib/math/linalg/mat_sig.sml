(* Generic exact matrices over any static `RING`/`FIELD` (`MATRIX`) or runtime
   `RingCtx`/`EuclideanCtx`/`FieldCtx` (`MAT_CTX`) following Rune's global
   Magma/GAP row-vector convention: RREF with transform, row HNF and ascending
   SNF over any `EuclideanCtx` (`Z`, `K[x]`, DVRs), left kernel, row space,
   Frobenius / PrimaryRational / Jordan canonical forms, Kronecker / Pfaffian,
   and row Howell modular linear algebra over `Z/dZ`.

   Area: Mathematics

   Equivalents: Magma `Matrix`, `EchelonForm`, `HermiteForm`, `SmithForm`,
   `Kernel`, `Image`, `FrobeniusForm`, `PrimaryRationalForm`, `JordanForm`,
   `Pfaffian`, `KroneckerProduct`; PARI/GP `matdetmod`, `matkermod`,
   `matimagemod`, `matinvmod`, `matsolvemod`, `matmodhnf`, `matreduce`;
   FLINT `fmpz_mod_mat.h`, `fq_default_mat.h`. *)

(* Static functor signature for dense matrices over a compile-time `RING`.

   Area: Mathematics *)
signature MATRIX =
sig
  (* Entry ring element type. *)
  type elem

  (* Dense immutable `m`-by-`n` matrix. *)
  type t

  (* `fromRows rows` builds a validated rectangular matrix. *)
  val fromRows : elem vector vector -> t

  (* `identity n` returns the `n`-by-`n` identity matrix. *)
  val identity : int -> t

  (* `rows m` returns the number of rows. *)
  val rows : t -> int

  (* `cols m` returns the number of columns. *)
  val cols : t -> int

  (* `sub (m, i, j)` returns entry `(i, j)`. *)
  val sub : t * int * int -> elem

  (* `transpose m` returns `m^T`. *)
  val transpose : t -> t

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `subMat (a, b)` returns `a - b`. *)
  val subMat : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `trace a` returns the trace of square `a`. *)
  val trace : t -> elem
end

(* Runtime-context exact linear algebra over any `RingCtx` / `EuclideanCtx` /
   `FieldCtx` (row-vector convention) and modular linear algebra over `Z/dZ`.

   Area: Mathematics *)
signature MAT_CTX =
sig
  (* Rectangular row-major matrix over `'a` (0-based indexing). *)
  type 'a mat = 'a vector vector

  (* ---- Generic ring operations ---- *)

  (* `add ctx (a, b)` computes `a + b` over `ctx`. *)
  val add : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `subMat ctx (a, b)` computes `a - b` over `ctx`. *)
  val subMat : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `mul ctx (a, b)` computes `a * b` over `ctx`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `transpose m` transposes rectangular matrix `m`. *)
  val transpose : 'a mat -> 'a mat

  (* `directSum ctx mats` builds the block-diagonal direct sum of `mats` over `ctx`. *)
  val directSum : 'a RingCtx.ring_ctx -> 'a mat list -> 'a mat

  (* `kronecker ctx (a, b)` computes `a (x) b` over `ctx`. *)
  val kronecker : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `pfaffian ctx a` computes the exact Pfaffian of skew-symmetric square `a` over commutative ring `ctx`.

     Raises: `MathError.Error` with `Domain` if `a` is not skew-symmetric. *)
  val pfaffian : 'a RingCtx.ring_ctx -> 'a mat -> 'a

  (* ---- Generic Euclidean-domain normal forms (unlocks `K[x]`-matrices and PID modules) ---- *)

  (* `hnfEuclidean ctx a` computes row HNF `{h, t}` (`t * a = h`, `t` unimodular) over Euclidean domain `ctx`.

     Equivalents: Magma `HermiteForm` over `K[x]` / Euclidean rings. *)
  val hnfEuclidean : 'a RingCtx.euclidean_ctx -> 'a mat -> {h : 'a mat, t : 'a mat}

  (* `snfEuclidean ctx a` computes ascending Smith Normal Form `{u, v, d}` (`u * a * v = diag(d)`, `d_1 | ... | d_k`) over Euclidean domain `ctx`.

     Equivalents: Magma `SmithForm` over `K[x]` / Euclidean rings. *)
  val snfEuclidean : 'a RingCtx.euclidean_ctx -> 'a mat -> {u : 'a mat, v : 'a mat, d : 'a vector}

  (* ---- Generic field linear algebra (Magma row-vector convention) ---- *)

  (* `det ctx a` computes `det(a)` over field `ctx`. *)
  val det : 'a RingCtx.field_ctx -> 'a mat -> 'a

  (* `rank ctx a` computes `rank(a)` over field `ctx`. *)
  val rank : 'a RingCtx.field_ctx -> 'a mat -> int

  (* `invOpt ctx a` computes `a^(-1)` over field `ctx`, or `NONE` if singular. *)
  val invOpt : 'a RingCtx.field_ctx -> 'a mat -> 'a mat option

  (* `echelonForm ctx a` computes RREF `{echelon, transform, pivots, rank}` with `transform * a = echelon` over field `ctx`.

     Equivalents: Magma `EchelonForm`. *)
  val echelonForm : 'a RingCtx.field_ctx -> 'a mat -> {echelon : 'a mat, transform : 'a mat, pivots : int vector, rank : int}

  (* `solveOpt ctx (a, b)` solves `X * a = b` over field `ctx`, or `NONE` if singular.

     Equivalents: Magma `Solution`. *)
  val solveOpt : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `solveRightOpt ctx (a, b)` solves `a * X = b` over field `ctx`, or `NONE` (explicit PARI helper). *)
  val solveRightOpt : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `inverseImage ctx (a, b)` finds one `X` with `X * a = b` over field `ctx`, or `NONE`. *)
  val inverseImage : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `ker ctx a` returns a row basis of the left kernel `{v : v * a = 0}` over field `ctx`.

     Equivalents: Magma `Kernel`, `NullspaceMatrix`. *)
  val ker : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `rightKer ctx a` returns a column basis of `{x : a * x = 0}` over field `ctx` (explicit PARI helper). *)
  val rightKer : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `image ctx a` returns a row basis of the row space `im(v |-> v * a)` over field `ctx`.

     Equivalents: Magma `Image`, `RowSpace`. *)
  val image : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `colSpace ctx a` returns a column basis of `im(x |-> a * x)` over field `ctx` (explicit PARI helper). *)
  val colSpace : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `intersect ctx (a, b)` computes a row basis of `rowSpace(a) cap rowSpace(b)` over field `ctx`. *)
  val intersect : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat

  (* `supplement ctx a` extends linearly independent rows of `a` to a square basis over `ctx`. *)
  val supplement : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `charPoly ctx a` computes `det(x * I - a)` in `K[x]`. *)
  val charPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `minPoly ctx a` computes the monic minimal polynomial of `a` in `K[x]`. *)
  val minPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `frobenius ctx a` computes the Frobenius rational canonical form `{form, basis, invariantFactors}` with `basis * a * basis^-1 = form`.

     Equivalents: Magma `FrobeniusForm`. *)
  val frobenius : 'a RingCtx.field_ctx -> 'a mat -> {form : 'a mat, basis : 'a mat, invariantFactors : 'a PolyCtx.poly list}

  (* `primaryRationalForm ctx a` computes primary rational canonical form over `ctx` given an irreducible-factorization callback for `K[x]`.

     Equivalents: Magma `PrimaryRationalForm`. *)
  val primaryRationalForm :
      'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
      -> 'a mat
      -> {form : 'a mat, basis : 'a mat, elementaryDivisors : ('a PolyCtx.poly * int) list}

  (* `jordanFormOpt ctx factorPoly a` returns `SOME {form, basis, blocks}` if `charPoly a` splits into linear factors over `ctx`, else `NONE`.

     Equivalents: Magma `JordanForm`. *)
  val jordanFormOpt :
      'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
      -> 'a mat
      -> {form : 'a mat, basis : 'a mat, blocks : ('a * int) list} option

  (* ---- Modular integer matrix operations over `Z/dZ` (arbitrary `d >= 1`, row convention) ---- *)

  (* `detMod (a, d)` computes `det(a) mod d` for arbitrary `d >= 1`.

     Equivalents: PARI/GP `matdetmod`. *)
  val detMod : IntMat.t * IntInf.int -> IntInf.int

  (* `kerMod (a, d)` computes a row-Howell generating matrix of `{v mod d : v * a = 0 (mod d)}`.

     Equivalents: Magma `KernelMatrix` over `Z/dZ`; PARI/GP `matkermod` (row form). *)
  val kerMod : IntMat.t * IntInf.int -> IntMat.t

  (* `imageMod (a, d)` computes a row-Howell basis of the row span of `a` in `(Z/dZ)^n`.

     Equivalents: Magma `RowSpace` over `Z/dZ`; PARI/GP `matimagemod` (row form). *)
  val imageMod : IntMat.t * IntInf.int -> IntMat.t

  (* `invMod (a, d)` computes `a^(-1) mod d`, or `NONE` if `gcd (det a, d) <> 1`.

     Equivalents: PARI/GP `matinvmod`. *)
  val invMod : IntMat.t * IntInf.int -> IntMat.t option

  (* `solveMod (a, d, b, allFlag)` solves `x * a = b (mod d)` returning `NONE` if inconsistent or `SOME (x0, leftKerBasis)`.

     Equivalents: Magma `Solution` over `Z/dZ`; PARI/GP `matsolvemod` (row form). *)
  val solveMod : IntMat.t * IntInf.int vector * IntInf.int vector * bool -> (IntInf.int vector * IntMat.t) option

  (* `modHnf (a, d)` computes the row Howell normal form of `a` modulo `d`.

     Equivalents: Magma `HowellForm`; PARI/GP `matmodhnf` (row form). *)
  val modHnf : IntMat.t * IntInf.int -> IntMat.t

  (* `matReduce cmp pairs` collects and merges `(key, multiplicity)` entries into canonical sorted reduced form (PARI `matreduce`).

     Equivalents: PARI/GP `matreduce`. *)
  val matReduce : ('a * 'a -> order) -> ('a * IntInf.int) list -> ('a * IntInf.int) list
end
