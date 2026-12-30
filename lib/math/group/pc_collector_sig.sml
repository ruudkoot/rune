(* Collection-From-The-Left (CFTL) collector and consistency verifier for
   finite power-conjugate presentations (`H70`).

   Represents elements as canonical exponent vectors `[e_0, ..., e_{n-1}]` with
   `0 <= e_i < relOrders[i]`, supporting exact CFTL multiplication, inversion,
   conjugation, commutator, element order, and Newman-Vaughan-Lee consistency
   verification.

   Area: Mathematics

   Equivalents: Magma V2.30 `H70` (`Finite Soluble Groups`), `IsConsistent`,
   `ElementToSequence`, `PCPrimes`; GAP 4.12.1 `SingleCollector`,
   `CollectWord`, `IsConfluent`. *)
signature PC_COLLECTOR =
sig
  (* ---- Types ---- *)

  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Canonical exponent vector `[e_0, ..., e_{n-1}]` with `0 <= e_i < relOrders[i]`. *)
  type exp_vec = int vector

  (* Generator power `(genIndex, exponent)` using 0-based `genIndex`. *)
  type gen_power = int * int

  (* Uncollected syllable word in the PC generators. *)
  type word = gen_power list

  (* Finite power-conjugate presentation specifying relative orders, power RHS, and conjugate RHS. *)
  type presentation = {
    relOrders : int vector,                (* Relative orders `p_i >= 2` (prime for refined PC series). *)
    powers : word vector,                  (* Tail words for `g_i^{p_i} = powers[i]` (generators `> i`). *)
    conjugates : (int * int * word) list   (* Relations `(j, i, w)` giving `g_i^-1 * g_j * g_i = w` (`i < j`). *)
  }

  (* Compiled immutable CFTL collector table. *)
  type t

  (* ---- Construction and consistency verification ---- *)

  (* `init pres` validates indices and compiles `pres` into a CFTL collector table.

     Raises: `MathError.Error` with `Domain` if any relative order is `< 2` or relation is not upper-triangular. *)
  val init : presentation -> t

  (* `isConsistent bdg col` runs the complete Newman-Vaughan-Lee consistency checks on `col`.

     Equivalents: Magma V2.30 `IsConsistent`. *)
  val isConsistent : budget -> t -> bool

  (* ---- Inspection ---- *)

  (* `numGens col` returns the number of PC generators `n`. *)
  val numGens : t -> int

  (* `relOrders col` returns the vector of relative orders `[p_0, ..., p_{n-1}]`. *)
  val relOrders : t -> int vector

  (* `order col` returns the product of relative orders (exact group order when consistent). *)
  val order : t -> IntInf.int

  (* `identity col` returns the all-zero canonical exponent vector. *)
  val identity : t -> exp_vec

  (* `generator (col, i)` returns the canonical exponent vector for 0-based generator `g_i`.

     Raises: `MathError.Error` with `Domain` if `i < 0` or `i >= numGens col`. *)
  val generator : t * int -> exp_vec

  (* ---- Collection and element arithmetic ---- *)

  (* `collectWord bdg (col, w)` reduces syllable word `w` to canonical exponent vector via CFTL.

     Raises: `MathError.Error` with `Domain` on invalid generator index or `Budget` on step overflow. *)
  val collectWord : budget -> t * word -> exp_vec

  (* `mul bdg (col, a, b)` collects `a * b` into canonical form. *)
  val mul : budget -> t * exp_vec * exp_vec -> exp_vec

  (* `inv bdg (col, a)` computes `a^-1` in canonical form. *)
  val inv : budget -> t * exp_vec -> exp_vec

  (* `pow bdg (col, a, k)` computes `a^k` for signed integer `k`. *)
  val pow : budget -> t * exp_vec * IntInf.int -> exp_vec

  (* `conjugate bdg (col, x, y)` computes `y^-1 * x * y`. *)
  val conjugate : budget -> t * exp_vec * exp_vec -> exp_vec

  (* `commutator bdg (col, x, y)` computes `x^-1 * y^-1 * x * y`. *)
  val commutator : budget -> t * exp_vec * exp_vec -> exp_vec

  (* `depth v` returns the smallest index `i` with `v[i] <> 0`, or `Vector.length v` for identity. *)
  val depth : exp_vec -> int

  (* `leadingExp v` returns the leading nonzero exponent of `v`, or `0` for identity. *)
  val leadingExp : exp_vec -> int

  (* `elemOrder bdg (col, a)` returns the exact multiplicative order of `a`. *)
  val elemOrder : budget -> t * exp_vec -> IntInf.int
end
