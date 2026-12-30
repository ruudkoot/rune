(* Unified cross-domain Magma V2.30 polymorphic intrinsic dispatcher (`MAGMA`).

   Dispatches Magma's 25 heavily overloaded cross-domain intrinsics over
   `MagmaVal.t` directly into the nine typed domain facades under
   `lib/compat/magma/*` with zero mathematical algorithms implemented in the
   compatibility layer.

   Area: Mathematics

   Equivalents: Magma V2.30 `Order`, `Dimension`, `Rank`, `Basis`, `Generators`,
   `Kernel`, `Image`, `Quotient`, `Substructure`, `Ideal`, `Factorization`,
   `Roots`, `MinimalPolynomial`, `CharacteristicPolynomial`, `Discriminant`,
   `Norm`, `Trace`, `AutomorphismGroup`, `IsIsomorphic`, `Evaluate`, `Points`,
   `Divisor`, `LSeries`, `HeckeOperator`, `WeightDistribution`. *)
signature MAGMA =
sig
  (* ---- Cardinality, dimension, rank, bases, and generators ---- *)

  (* `Order (ctx, v)` returns the order or cardinality of group, element, code, graph, tableau, character table, or container `v`.

     Raises: `MathError.Error` with `Domain` if `Order` is not defined on `v` or `Budget` if bounded enumeration hits `ctx` ceilings.

     Equivalents: Magma V2.30 `Order`. *)
  val Order : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Dimension (ctx, v)` returns the algebraic, vector-space, Krull, affine, or Riemann-Roch dimension of `v`.

     Raises: `MathError.Error` with `Domain` if `Dimension` is not defined on `v` or `Budget` on budget exhaustion.

     Equivalents: Magma V2.30 `Dimension`. *)
  val Dimension : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Rank (ctx, v)` returns the matrix, lattice, root-datum, Coxeter, torsion-free abelian, or analytic L-series rank of `v`.

     Raises: `MathError.Error` with `Domain` if `Rank` is not defined on `v`.

     Equivalents: Magma V2.30 `Rank`. *)
  val Rank : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Basis (ctx, v)` returns a canonical basis of ideal, lattice, code, modular-form space, number field, matrix row space, or algebra `v`.

     Raises: `MathError.Error` with `Domain` if `Basis` is not defined on `v` or `Budget` on budget exhaustion.

     Equivalents: Magma V2.30 `Basis`. *)
  val Basis : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Generators (ctx, v)` returns the defining generators, vertices, or equations of `v`.

     Raises: `MathError.Error` with `Domain` if `Generators` is not defined on `v`.

     Equivalents: Magma V2.30 `Generators`. *)
  val Generators : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* ---- Subspaces, morphisms, quotients, substructures, and ideals ---- *)

  (* `Kernel (ctx, v)` returns the left nullspace, dual code, or character kernel of `v`.

     Raises: `MathError.Error` with `Domain` if `Kernel` is not defined on `v`.

     Equivalents: Magma V2.30 `Kernel`. *)
  val Kernel : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Image (ctx, f, x)` computes the image of `x` under map, matrix, permutation, group action, or code encoder `f`.

     Raises: `MathError.Error` with `Domain` if `(f, x)` is not a supported image pair.

     Equivalents: Magma V2.30 `Image`. *)
  val Image : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t

  (* `Quotient (ctx, a, b)` computes the quotient group, colon ideal, Lie quotient, exact scalar/polynomial quotient, or L-function quotient `a / b`.

     Raises: `MathError.Error` with `Domain`, `DivByZero`, or `Budget` on invalid quotient arguments.

     Equivalents: Magma V2.30 `quo`, `ColonIdeal`, `ExactQuotient`. *)
  val Quotient : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t

  (* `Substructure (ctx, parent, gens)` builds the subgroup, sublattice, subcode, Lie subalgebra, subscheme, or enlarged ideal spanned by `gens` in `parent`.

     Raises: `MathError.Error` with `Domain` if `(parent, gens)` is unsupported or invalid.

     Equivalents: Magma V2.30 `sub`. *)
  val Substructure : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t

  (* `Ideal (ctx, v)` builds a polynomial ideal from generators, a polynomial, or a scheme's defining equations.

     Raises: `MathError.Error` with `Domain` if `v` cannot define a polynomial ideal.

     Equivalents: Magma V2.30 `ideal`. *)
  val Ideal : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* ---- Factorization, roots, polynomials, and algebraic invariants ---- *)

  (* `Factorization (ctx, v)` computes the exact prime or irreducible factorization of integer or polynomial `v`.

     Raises: `MathError.Error` with `Domain` if `v` is zero or unsupported.

     Equivalents: Magma V2.30 `Factorization`. *)
  val Factorization : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Roots (ctx, v)` returns exact roots with multiplicities for polynomials, embeddings for number fields, or simple roots for root data.

     Raises: `MathError.Error` with `Domain` if `Roots` is not defined on `v`.

     Equivalents: Magma V2.30 `Roots`. *)
  val Roots : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `MinimalPolynomial (ctx, v)` returns the monic minimal polynomial of a matrix, finite-field element, number field, number-field element, or algebra element.

     Raises: `MathError.Error` with `Domain` if `MinimalPolynomial` is not defined on `v`.

     Equivalents: Magma V2.30 `MinimalPolynomial`. *)
  val MinimalPolynomial : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `CharacteristicPolynomial (ctx, v)` returns the characteristic polynomial of a matrix, graph, finite-field element, number-field element, or algebra element.

     Raises: `MathError.Error` with `Domain` if `CharacteristicPolynomial` is not defined on `v`.

     Equivalents: Magma V2.30 `CharacteristicPolynomial`. *)
  val CharacteristicPolynomial : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Discriminant (ctx, v)` returns the exact discriminant of a polynomial, number field, lattice, elliptic curve, hyperelliptic curve, or Brandt module.

     Raises: `MathError.Error` with `Domain` if `Discriminant` is not defined on `v`.

     Equivalents: Magma V2.30 `Discriminant`. *)
  val Discriminant : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Norm (ctx, v)` returns the absolute norm of a scalar, finite-field element, Galois-ring element, or number-field element.

     Raises: `MathError.Error` with `Domain` if `Norm` is not defined on `v`.

     Equivalents: Magma V2.30 `Norm`. *)
  val Norm : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Trace (ctx, v)` returns the trace of a scalar, square matrix, finite-field element, Galois-ring element, or number-field element.

     Raises: `MathError.Error` with `Domain` if `Trace` is not defined on `v`.

     Equivalents: Magma V2.30 `Trace`. *)
  val Trace : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* ---- Symmetries, evaluation, geometry, arithmetic, and coding ---- *)

  (* `AutomorphismGroup (ctx, v)` computes the automorphism group of a group, lattice, linear code, or algebraic graph.

     Raises: `MathError.Error` with `Domain` if `AutomorphismGroup` is not defined on `v`.

     Equivalents: Magma V2.30 `AutomorphismGroup`. *)
  val AutomorphismGroup : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `IsIsomorphic (ctx, a, b)` tests isomorphism, isometry, or code equivalence of two objects of the same domain.

     Raises: `MathError.Error` with `Domain` if `(a, b)` is not a supported isomorphism pair.

     Equivalents: Magma V2.30 `IsIsomorphic`, `IsIsometric`, `IsEquivalent`. *)
  val IsIsomorphic : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t

  (* `Evaluate (ctx, f, x)` evaluates polynomial, L-function, modular form, or dynamic map `f` at argument `x`.

     Raises: `MathError.Error` with `Domain` if `(f, x)` is not a supported evaluation pair.

     Equivalents: Magma V2.30 `Evaluate`. *)
  val Evaluate : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t

  (* `Points (ctx, v)` enumerates lattice points of a polytope or rational points of a scheme or elliptic curve.

     Raises: `MathError.Error` with `Domain` or `Budget` if `Points` is unsupported or exceeds `ctx` ceilings.

     Equivalents: Magma V2.30 `Points`, `RationalPoints`, `PointSearch`. *)
  val Points : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `Divisor (ctx, v)` returns the canonical divisor of a function field, passes through a divisor, or returns integer divisors of an integer.

     Raises: `MathError.Error` with `Domain` if `Divisor` is not defined on `v`.

     Equivalents: Magma V2.30 `Divisor`, `CanonicalDivisor`, `Divisors`. *)
  val Divisor : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `LSeries (ctx, v)` attaches the motivic L-function to an elliptic curve, hyperelliptic curve, modular form, number field, or even lattice.

     Raises: `MathError.Error` with `Domain` if `LSeries` is not defined on `v`.

     Equivalents: Magma V2.30 `LSeries`. *)
  val LSeries : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t

  (* `HeckeOperator (ctx, v, n)` applies or builds the `n`-th Hecke operator matrix `T_n` on a modular-form space, modular form, or Brandt module.

     Raises: `MathError.Error` with `Domain` if `v` is unsupported or `n < 1`.

     Equivalents: Magma V2.30 `HeckeOperator`. *)
  val HeckeOperator : MagmaVal.ctx * MagmaVal.t * IntInf.int -> MagmaVal.t

  (* `WeightDistribution (ctx, v)` computes the exact Hamming weight distribution `[ <w, A_w>, ... ]` of linear code `v`.

     Raises: `MathError.Error` with `Domain` if `v` is not a linear code.

     Equivalents: Magma V2.30 `WeightDistribution`. *)
  val WeightDistribution : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
end
