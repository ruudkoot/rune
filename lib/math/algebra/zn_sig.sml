(* Modular integer rings `Z/nZ` with runtime modulus `n >= 1`, Chinese
   Remainder Theorem, centered lifting, and first-class `RingCtx` / `FieldCtx`
   adapters.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Mod`, `lift`, `liftint`, `centerlift`, `chinese`,
   `characteristic`; FLINT `fmpz_mod`; SageMath `IntegerModRing`. *)
signature ZN =
sig
  (* ---- Types ---- *)

  (* Handle for the residue ring `Z/nZ` (`n >= 1`). *)
  type ring

  (* Canonical residue class in `[0, n)` relative to a `ring`. *)
  eqtype elem

  (* ---- Ring construction and inspection ---- *)

  (* `make n` constructs the residue ring `Z/nZ` for `n >= 1`.

     Raises: `MathError.Error` with `Domain` if `n <= 0`.

     Equivalents: PARI/GP `Mod`; FLINT `fmpz_mod_ctx_init`; SageMath `Zmod`. *)
  val make : IntInf.int -> ring

  (* `modulus r` returns the positive modulus `n` of `r`.

     Equivalents: PARI/GP `characteristic`, `.mod`; SageMath `IntegerModRing.order`. *)
  val modulus : ring -> IntInf.int

  (* `characteristic r` returns `modulus r` (with `Z/1Z` having characteristic `1`). *)
  val characteristic : ring -> IntInf.int

  (* ---- Elements and lifting ---- *)

  (* `ofInt (r, a)` reduces `a` to its canonical residue in `[0, modulus r)`.

     Equivalents: PARI/GP `Mod(a, n)`; FLINT `fmpz_mod_set_fmpz`. *)
  val ofInt : ring * IntInf.int -> elem

  (* `lift x` returns the canonical non-negative representative in `[0, n)`.

     Equivalents: PARI/GP `lift`, `liftint`; SageMath `IntegerMod.lift`. *)
  val lift : elem -> IntInf.int

  (* `centerLift (r, x)` returns the unique representative in `(-n/2, n/2]`.

     Equivalents: PARI/GP `centerlift`; SageMath `IntegerMod.lift_centered`. *)
  val centerLift : ring * elem -> IntInf.int

  (* ---- Arithmetic ---- *)

  (* `zero r` returns `0 mod n`. *)
  val zero : ring -> elem

  (* `one r` returns `1 mod n`. *)
  val one : ring -> elem

  (* `isZero x` returns `true` iff `x` represents `0 mod n`. *)
  val isZero : elem -> bool

  (* `add (r, a, b)` returns `(a + b) mod n`. *)
  val add : ring * elem * elem -> elem

  (* `sub (r, a, b)` returns `(a - b) mod n`. *)
  val sub : ring * elem * elem -> elem

  (* `neg (r, a)` returns `(-a) mod n`. *)
  val neg : ring * elem -> elem

  (* `mul (r, a, b)` returns `(a * b) mod n`. *)
  val mul : ring * elem * elem -> elem

  (* `invOpt (r, a)` returns `SOME (a^-1 mod n)` if `gcd (a, n) = 1`, or `NONE` otherwise. *)
  val invOpt : ring * elem -> elem option

  (* `divOpt (r, a, b)` returns `SOME (a * b^-1 mod n)` when `b` is a unit, or `NONE`. *)
  val divOpt : ring * elem * elem -> elem option

  (* `pow (r, a, e)` computes `a^e mod n` for any signed integer `e`.

     Raises: `MathError.Error` with `DivByZero` if `e < 0` and `a` is not a unit. *)
  val pow : ring * elem * IntInf.int -> elem

  (* ---- Chinese Remainder Theorem ---- *)

  (* `chinese ((r1, a1), (r2, a2))` solves `x = a1 (mod n1)` and `x = a2 (mod n2)`, returning `SOME (Z/lcm, x)` when consistent or `NONE` if incompatible.

     Equivalents: PARI/GP `chinese`; FLINT `fmpz_CRT`; SageMath `crt`; Mathematica `ChineseRemainder`; SymPy `crt`. *)
  val chinese : (ring * elem) * (ring * elem) -> (ring * elem) option

  (* `chineseList eqs` solves a list of simultaneous congruences `(r_i, a_i)`, returning `NONE` if inconsistent. *)
  val chineseList : (ring * elem) list -> (ring * elem) option

  (* ---- Runtime algebraic contexts ---- *)

  (* `ringCtx r` exposes `Z/nZ` as a first-class `RingCtx.ring_ctx`. *)
  val ringCtx : ring -> elem RingCtx.ring_ctx

  (* `fieldCtxOpt r` returns `SOME ctx` if `modulus r` is prime (checked via BPSW/trial), else `NONE`. *)
  val fieldCtxOpt : ring -> elem RingCtx.field_ctx option
end
