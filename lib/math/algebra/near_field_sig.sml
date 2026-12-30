(* Finite right nearfields: Dickson nearfields `DN(q, v)` for all valid
   Dickson pairs `(q, v)` and all seven exceptional Zassenhaus nearfields of
   orders `5^2, 7^2, 11^2, 11^2, 23^2, 29^2, 59^2`.

   Area: Mathematics

   Equivalents: Magma `DicksonNearfield`, `ZassenhausNearfield`,
   `IsDicksonPair`, `DicksonPairs`, `Kernel`, `PrimeField`. *)
signature NEAR_FIELD_MOD =
sig
  (* ---- Types ---- *)

  (* Finite right nearfield (Dickson or exceptional Zassenhaus). *)
  type t

  (* Element of a finite nearfield. *)
  eqtype elt

  (* ---- Construction and inspection ---- *)

  (* `isDicksonPair (q, v)` tests whether `(q, v)` satisfies Dickson's nearfield pair condition.

     Equivalents: Magma `IsDicksonPair`. *)
  val isDicksonPair : IntInf.int * int -> bool

  (* `dickson (q, v)` constructs the Dickson nearfield of order `q^v` from valid Dickson pair `(q, v)`.

     Raises: `MathError.Error` with `Domain` if `(q, v)` is not a valid Dickson pair.

     Equivalents: Magma `DicksonNearfield`. *)
  val dickson : IntInf.int * int -> t

  (* `zassenhaus idx` constructs the `idx`-th exceptional Zassenhaus nearfield (`1 <= idx <= 7`).

     Raises: `MathError.Error` with `Domain` if `idx` is outside `1..7`.

     Equivalents: Magma `ZassenhausNearfield`. *)
  val zassenhaus : int -> t

  (* `order nf` returns the cardinality `|nf|`. *)
  val order : t -> IntInf.int

  (* `characteristic nf` returns the prime characteristic `p` of the additive group. *)
  val characteristic : t -> IntInf.int

  (* `kernelField nf` returns the distributive kernel finite field `K(nf) = {k : k*(a+b) = k*a + k*b}`.

     Equivalents: Magma `Kernel`. *)
  val kernelField : t -> FiniteField.field

  (* `isField nf` returns `true` iff multiplication is also left-distributive. *)
  val isField : t -> bool

  (* ---- Element arithmetic ---- *)

  (* `zero nf` returns additive identity `0`. *)
  val zero : t -> elt

  (* `one nf` returns multiplicative identity `1`. *)
  val one : t -> elt

  (* `elements nf` enumerates all elements of small nearfield `nf` under `MathBudget.default`. *)
  val elements : t -> elt list

  (* `add (nf, a, b)` computes `a + b`. *)
  val add : t * elt * elt -> elt

  (* `sub (nf, a, b)` computes `a - b`. *)
  val sub : t * elt * elt -> elt

  (* `neg (nf, a)` computes `-a`. *)
  val neg : t * elt -> elt

  (* `mul (nf, a, b)` computes the nearfield right-distributive product `a * b`. *)
  val mul : t * elt * elt -> elt

  (* `inv (nf, a)` returns `a^-1` for nonzero `a`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`. *)
  val inv : t * elt -> elt

  (* `multGroupCtx nf` exposes the nonzero multiplicative group of `nf` under multiplication as a `RingCtx.group_ctx`. *)
  val multGroupCtx : t -> elt RingCtx.group_ctx

  (* `toString (nf, x)` renders `x` in canonical ASCII notation. *)
  val toString : t * elt -> string
end
