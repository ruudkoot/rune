# Certified ball and exact-real physical quantities

<!-- Area: Science and engineering -->

Pure Standard ML '97 certified arbitrary-precision midpoint-radius ball
(`RealBall.t`) and demand-driven exact real (`RealInf.t`) physical quantities
over `lib/units`, `lib/rational`, and `lib/math/realinf`. Evaluates symbolic
`(Rational.t * pi^p)` conversion factors at arbitrary bit precision using
certified `RealConst.pi` enclosures and wraps CODATA 2022 constants as rigorous
`[value +/- stdUnc]` balls.

`lib/units/realinf` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/units.md` (`D6`).

Modules:
- `UnitBall` (`UNIT_BALL`)
