(* Unit-aware forward-mode (`Dual`), second-order hyper-dual (`hyper_qty`), and
   reverse-mode (`Autograd`) automatic differentiation automatically computing
   exact derivative units `d(y)/d(x) : unit(y) / unit(x)` and second-derivative
   units `d^2(y)/(d(x1) d(x2)) : unit(y) / (unit(x1) * unit(x2))`.

   Area: Science and engineering *)
signature UNIT_AUTOGRAD =
sig
  (* First-order forward-mode dual physical quantity tracking primal unit and tangent unit. *)
  type dual_qty

  (* Second-order hyper-dual physical quantity tracking primal, first, and mixed second derivative units. *)
  type hyper_qty

  (* Reverse-mode traced tensor variable paired with its physical `Unit.t`. *)
  type var_qty

  (* ---- Forward-Mode Scalar Dual Quantities ---- *)

  (* `dualVar q` seeds an independent differentiable scalar `q` with primal unit `u` and derivative unit `u / u = 1`. *)
  val dualVar : Quantity.t -> dual_qty

  (* `dualConst q` lifts a constant quantity `q` with zero derivative. *)
  val dualConst : Quantity.t -> dual_qty

  (* `dualPrimal d` extracts the primal `Quantity.t` of `d`. *)
  val dualPrimal : dual_qty -> Quantity.t

  (* `dualDeriv d` extracts the first derivative `Quantity.t` (in `unit(primal) / seedUnit`). *)
  val dualDeriv : dual_qty -> Quantity.t

  (* `dualRaw d` returns the underlying `Dual.t` in primal/tangent units. *)
  val dualRaw : dual_qty -> Dual.t

  (* `dualAdd (a, b)` adds dual quantities `a` and `b` verifying compatible primal and seed units. *)
  val dualAdd : dual_qty * dual_qty -> dual_qty

  (* `dualSub (a, b)` subtracts dual quantity `b` from `a`. *)
  val dualSub : dual_qty * dual_qty -> dual_qty

  (* `dualMul (a, b)` multiplies dual quantities via the unit-checked product rule. *)
  val dualMul : dual_qty * dual_qty -> dual_qty

  (* `dualDiv (a, b)` divides dual quantity `a` by `b` via the unit-checked quotient rule. *)
  val dualDiv : dual_qty * dual_qty -> dual_qty

  (* `dualScale (k, d)` scales `d` by dimensionless constant `k`. *)
  val dualScale : real * dual_qty -> dual_qty

  (* `dualNeg d` negates `d`. *)
  val dualNeg : dual_qty -> dual_qty

  (* `dualPow (d, n)` raises `d` to integer power `n`. *)
  val dualPow : dual_qty * int -> dual_qty

  (* `dualSqrt d` computes `sqrt(d)` halving primal unit exponents. *)
  val dualSqrt : dual_qty -> dual_qty

  (* `dualSin d` computes `sin(d)` for an angular or plain dimensionless dual quantity. *)
  val dualSin : dual_qty -> dual_qty

  (* `dualCos d` computes `cos(d)` for an angular or plain dimensionless dual quantity. *)
  val dualCos : dual_qty -> dual_qty

  (* `dualExp d` computes `exp(d)` for a plain dimensionless dual quantity. *)
  val dualExp : dual_qty -> dual_qty

  (* `dualLn d` computes `ln(d)` for a plain dimensionless dual quantity. *)
  val dualLn : dual_qty -> dual_qty

  (* `diffScalar f x` evaluates `f` at `x` returning `{value : Quantity.t, deriv : Quantity.t}` where `unit(deriv) = unit(value) / unit(x)`. *)
  val diffScalar : (dual_qty -> dual_qty) -> Quantity.t -> {value : Quantity.t, deriv : Quantity.t}

  (* ---- Second-Order Hyper-Dual Quantities ---- *)

  (* `hyperConst q` lifts a constant physical quantity `q` with zero first and second derivatives. *)
  val hyperConst : Quantity.t -> hyper_qty

  (* `hyperScale (k, h)` scales `h` by dimensionless constant `k`. *)
  val hyperScale : real * hyper_qty -> hyper_qty

  (* `hyperNeg h` negates `h`. *)
  val hyperNeg : hyper_qty -> hyper_qty

  (* `hyperAdd (a, b)` adds two hyper-dual quantities. *)
  val hyperAdd : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperSub (a, b)` subtracts two hyper-dual quantities. *)
  val hyperSub : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperMul (a, b)` multiplies two hyper-dual quantities. *)
  val hyperMul : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperDiv (a, b)` divides two hyper-dual quantities. *)
  val hyperDiv : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperPow (h, n)` raises hyper-dual quantity `h` to integer power `n`. *)
  val hyperPow : hyper_qty * int -> hyper_qty

  (* `hyperSqrt h` computes `sqrt(h)` halving primal unit exponents. *)
  val hyperSqrt : hyper_qty -> hyper_qty

  (* `hyperSin h` computes `sin(h)` for an angular or dimensionless hyper-dual quantity. *)
  val hyperSin : hyper_qty -> hyper_qty

  (* `hyperCos h` computes `cos(h)` for an angular or dimensionless hyper-dual quantity. *)
  val hyperCos : hyper_qty -> hyper_qty

  (* `hyperExp h` computes `exp(h)` for a plain dimensionless hyper-dual quantity. *)
  val hyperExp : hyper_qty -> hyper_qty

  (* `hyperLn h` computes `ln(h)` for a plain dimensionless hyper-dual quantity. *)
  val hyperLn : hyper_qty -> hyper_qty

  (* `hyperDiff2 f (x, y)` evaluates mixed second partial `d^2 f / (dx dy)` with exact unit `unit(f) / (unit(x) * unit(y))`. *)
  val hyperDiff2 : (hyper_qty * hyper_qty -> hyper_qty) -> Quantity.t * Quantity.t -> {
    value : Quantity.t,
    dfDx : Quantity.t,
    dfDy : Quantity.t,
    d2fDxDy : Quantity.t
  }

  (* ---- Reverse-Mode Traced Unit Tensors ---- *)

  (* `varConst ut` wraps `ut` as an untracked constant variable. *)
  val varConst : UnitTensor.f64 -> var_qty

  (* `varPrimal v` extracts the primal `UnitTensor.f64` of `v`. *)
  val varPrimal : var_qty -> UnitTensor.f64

  (* `varUnit v` returns the physical `Unit.t` of `v`. *)
  val varUnit : var_qty -> Unit.t

  (* `varAdd (a, b)` adds two traced unit tensor variables. *)
  val varAdd : var_qty * var_qty -> var_qty

  (* `varSub (a, b)` subtracts two traced unit tensor variables. *)
  val varSub : var_qty * var_qty -> var_qty

  (* `varMul (a, b)` multiplies two traced unit tensor variables. *)
  val varMul : var_qty * var_qty -> var_qty

  (* `varDiv (a, b)` divides two traced unit tensor variables. *)
  val varDiv : var_qty * var_qty -> var_qty

  (* `varMatmul (a, b)` computes differentiable matrix multiplication with product units. *)
  val varMatmul : var_qty * var_qty -> var_qty

  (* `varSum v` sums all elements of `v` into a rank-0 scalar `var_qty`. *)
  val varSum : var_qty -> var_qty

  (* `gradTensor f x` runs reverse-mode AD on scalar-valued `f` returning `{loss, grad}` with `unit(grad) = unit(loss) / unit(x)`.

     Hides internal `Autograd.tape` handles from user callbacks. *)
  val gradTensor : (var_qty -> var_qty) -> UnitTensor.f64 -> {
    loss : Quantity.t,
    grad : UnitTensor.f64
  }
end
