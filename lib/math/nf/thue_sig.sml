(* Thue Diophantine equation solver `F(x, y) = a` (`deg F >= 3`, irreducible)
   using Baker's linear forms in logarithms, Bilu-Hanrot reduction, LLL, and
   `Bnf` unit/norm computations.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `thueinit`, `thue`. *)
signature THUE =
sig
  (* Precomputed Thue solver context carrying `Bnf.t`, Baker bounds, and explicit GRH status. *)
  type t

  (* `init {poly, unconditional}` initializes the Thue solver for binary form `y^d * poly(x/y)` (`unconditional = true` runs `Bnf.certify`).

     Raises: `MathError.Error` with `Domain` if `deg poly < 1`.

     Equivalents: PARI/GP `thueinit`. *)
  val init : {poly : IntPoly.t, unconditional : bool} -> t

  (* `status th` returns `Unconditional` or `AssumedGRH`. *)
  val status : t -> MathError.grh_status

  (* `solve (th, rhs, rhsFactorOpt)` finds all integer solutions `(x, y)` to `F(x, y) = rhs`.

     Equivalents: PARI/GP `thue`. *)
  val solve : t * IntInf.int * FactorInt.factorization option -> (IntInf.int * IntInf.int) list
end
