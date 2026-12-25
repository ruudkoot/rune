(* Generic exact matrices over any static `RING`/`FIELD` (`MATRIX`) or runtime
   `RingCtx`/`FieldCtx` (`MAT_CTX`), including modular linear algebra over
   `Z/nZ` and `F_q` (`matdetmod`, `matkermod`, `matimagemod`, `matinvmod`,
   `matsolvemod`, `matmodhnf`, `matreduce`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `matdetmod`, `matkermod`, `matimagemod`, `matinvmod`,
   `matsolvemod`, `matmodhnf`, `matreduce`; FLINT `fmpz_mod_mat.h`,
   `fq_default_mat.h`. *)

(* Static functor signature for dense matrices over a compile-time `RING`.

   Area: Mathematics, time, and finance *)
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

(* Runtime-context exact linear algebra over any `RingCtx` / `FieldCtx` and
   modular linear algebra over `Z/dZ`.

   Area: Mathematics, time, and finance *)
signature MAT_CTX =
sig
  (* Rectangular row-major matrix over `'a`. *)
  type 'a mat = 'a vector vector

  (* ---- Generic field linear algebra ---- *)

  (* `add ctx (a, b)` computes `a + b` over `ctx`. *)
  val add : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `subMat ctx (a, b)` computes `a - b` over `ctx`. *)
  val subMat : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `mul ctx (a, b)` computes `a * b` over `ctx`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `transpose m` transposes rectangular matrix `m`. *)
  val transpose : 'a mat -> 'a mat

  (* `det ctx a` computes `det(a)` over field `ctx`. *)
  val det : 'a RingCtx.field_ctx -> 'a mat -> 'a

  (* `rank ctx a` computes `rank(a)` over field `ctx`. *)
  val rank : 'a RingCtx.field_ctx -> 'a mat -> int

  (* `invOpt ctx a` computes `a^(-1)` over field `ctx`, or `NONE` if singular. *)
  val invOpt : 'a RingCtx.field_ctx -> 'a mat -> 'a mat option

  (* `solveOpt ctx (a, b)` solves `a * X = b` over field `ctx`, or `NONE`. *)
  val solveOpt : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `inverseImage ctx (a, b)` finds one `X` with `a * X = b` over field `ctx`, or `NONE`. *)
  val inverseImage : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `ker ctx a` returns a column basis of `ker(a)` over field `ctx`. *)
  val ker : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `image ctx a` returns a column basis of `im(a)` over field `ctx`. *)
  val image : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `intersect ctx (a, b)` computes a basis of `im(a) cap im(b)` over field `ctx`. *)
  val intersect : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat

  (* `supplement ctx a` extends linearly independent columns of `a` to a square basis over `ctx`. *)
  val supplement : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `charPoly ctx a` computes `det(x * I - a)` in `K[x]`. *)
  val charPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `minPoly ctx a` computes the monic minimal polynomial of `a` in `K[x]`. *)
  val minPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `frobenius ctx a` computes the Frobenius rational canonical form over field `ctx`. *)
  val frobenius : 'a RingCtx.field_ctx -> 'a mat -> {form : 'a mat, basis : 'a mat, invariantFactors : 'a PolyCtx.poly list}

  (* ---- Modular integer matrix operations over `Z/dZ` (arbitrary `d >= 1`) ---- *)

  (* `detMod (a, d)` computes `det(a) mod d` for arbitrary `d >= 1`.

     Equivalents: PARI/GP `matdetmod`. *)
  val detMod : IntMat.t * IntInf.int -> IntInf.int

  (* `kerMod (a, d)` computes a Howell-form generating matrix of `{x mod d : a * x = 0 (mod d)}`.

     Equivalents: PARI/GP `matkermod`. *)
  val kerMod : IntMat.t * IntInf.int -> IntMat.t

  (* `imageMod (a, d)` computes a Howell-form basis of the column span of `a` in `(Z/dZ)^m`.

     Equivalents: PARI/GP `matimagemod`. *)
  val imageMod : IntMat.t * IntInf.int -> IntMat.t

  (* `invMod (a, d)` computes `a^(-1) mod d`, or `NONE` if `gcd (det a, d) <> 1`.

     Equivalents: PARI/GP `matinvmod`. *)
  val invMod : IntMat.t * IntInf.int -> IntMat.t option

  (* `solveMod (a, d, b, allFlag)` solves `a * x = b (mod d)` returning `NONE` if inconsistent or `SOME (x0, kerBasis)`.

     Equivalents: PARI/GP `matsolvemod`. *)
  val solveMod : IntMat.t * IntInf.int vector * IntInf.int vector * bool -> (IntInf.int vector * IntMat.t) option

  (* `modHnf (a, d)` computes the Howell normal form of `a` modulo `d`.

     Equivalents: PARI/GP `matmodhnf`. *)
  val modHnf : IntMat.t * IntInf.int -> IntMat.t

  (* `matReduce cmp pairs` collects and merges `(key, multiplicity)` entries into canonical sorted reduced form (PARI `matreduce`).

     Equivalents: PARI/GP `matreduce`. *)
  val matReduce : ('a * 'a -> order) -> ('a * IntInf.int) list -> ('a * IntInf.int) list
end
