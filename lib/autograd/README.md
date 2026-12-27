# Automatic Differentiation

<!-- Area: Numerical computing and statistics -->

Pure Standard ML forward-mode dual numbers, witness-typed dynamic reverse-mode
tapes, higher-order differentiation, and differentiable linear algebra.

Provides `AutogradError` for structured differentiation diagnostics; `Dual` for
first- and second-order scalar dual and hyper-dual numbers; `TensorDual` for
forward-mode Jacobian-vector products (`jvp`) and forward-mode Jacobians
(`jacfwd`) over `'a Tensor.t`; and `Autograd` for witness-typed `'a var`
(`F64`, `F32`, `F16`, `BF16`) dynamic reverse-mode and higher-order
differentiation (`grad`, `valueAndGrad`, `vjp`, `gradWithGraph`, `hvp`,
`hessian`, `noGrad`, `stopGradient`, `customVjp`, and special-function adjoints
`lgamma`, `digamma`, `lbeta`, `erfc`, `logit`, `logNdtr`).

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
