# Physical-Unit Tensors and Automatic Differentiation

<!-- Area: Science and engineering -->

Pure Standard ML '97 unit-checked N-dimensional tensors (`UnitTensor`) and
forward/reverse-mode automatic differentiation (`UnitAutograd`) bridging
`lib/units` with `lib/tensor`, `lib/autograd`, and `lib/math/float`.
Dimensional safety and ISO 80000 quantity-kind policies are enforced in O(1)
metadata operations across broadcasting, matrix multiplication, inner
products, Einstein summation, linear solvers, symmetric eigendecomposition,
first-order dual numbers, second-order hyper-dual mixed partials, and
reverse-mode `Autograd.tape` backpropagation with exact derivative units.

`lib/units/tensor` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/units.md` (`D6`, `D10`).

## Modules

- `UnitTensor` -- unit-tagged `f64`, `f32`, `c128`, and exact `q_t` N-dimensional tensors with O(1) conversions, broadcasted arithmetic, contractions (`matmul`, `dot`, `einsum`), reductions, and `Lapack` solvers (`solve`, `det`, `symEigen`).
- `UnitAutograd` -- unit-aware forward-mode (`dual_qty`, `hyper_qty`) and reverse-mode (`var_qty` on `Autograd.tape`) automatic differentiation computing exact first and second derivative units.
