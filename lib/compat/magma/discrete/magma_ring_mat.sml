(* Magma V2.30 typed compatibility facades for Basic Rings (`H18`-`H22`,
   `H26`), Dense Matrices (`H27`), and Sparse Matrices (`H28`).

   Implements: MAGMA_RING where type ff = FiniteField.field and type ff_elt = FiniteField.elt and type ff_morphism = FiniteField.morphism and type zn_ring = Zn.ring and type zn_elt = Zn.elem *)
structure MagmaRing :>
  MAGMA_RING
    where type ff = FiniteField.field
    and type ff_elt = FiniteField.elt
    and type ff_morphism = FiniteField.morphism
    and type zn_ring = Zn.ring
    and type zn_elt = Zn.elem =
struct
  type real_field = {
    prec : int,
    zero : RealBall.t,
    one : RealBall.t,
    fromInt : IntInf.int -> RealBall.t,
    fromRat : Rational.t -> RealBall.t,
    add : RealBall.t * RealBall.t -> RealBall.t,
    sub : RealBall.t * RealBall.t -> RealBall.t,
    mul : RealBall.t * RealBall.t -> RealBall.t,
    divide : RealBall.t * RealBall.t -> RealBall.t,
    sqrt : RealBall.t -> RealBall.t
  }

  type complex_field = {
    prec : int,
    zero : ComplexBall.t,
    one : ComplexBall.t,
    i : ComplexBall.t,
    fromInt : IntInf.int -> ComplexBall.t,
    fromRat : Rational.t -> ComplexBall.t,
    add : ComplexBall.t * ComplexBall.t -> ComplexBall.t,
    sub : ComplexBall.t * ComplexBall.t -> ComplexBall.t,
    mul : ComplexBall.t * ComplexBall.t -> ComplexBall.t,
    divide : ComplexBall.t * ComplexBall.t -> ComplexBall.t,
    conj : ComplexBall.t -> ComplexBall.t
  }

  type prime_ring = {
    characteristic : IntInf.int,
    isZeroChar : bool,
    intRing : IntInf.int RingCtx.ring_ctx,
    modRing : Zn.ring option
  }

  type ff = FiniteField.field
  type ff_elt = FiniteField.elt
  type ff_morphism = FiniteField.morphism
  type zn_ring = Zn.ring
  type zn_elt = Zn.elem
  type factorization = FactorInt.factorization

  fun Integers () : IntInf.int RingCtx.euclidean_ctx = RingCtx.intEuclideanCtx
  fun IntegerRing () : IntInf.int RingCtx.ring_ctx = RingCtx.intRingCtx
  val IntegerRingMod = Zn.make
  val ResidueRingContext = Zn.ringCtx
  val ResidueFieldContext = Zn.fieldCtxOpt
  fun Rationals () : Rational.t RingCtx.field_ctx = RingCtx.ratFieldCtx
  fun OrderedRationals () : Rational.t RingCtx.ordered_field_ctx = RingCtx.ratOrderedFieldCtx

  fun RealField (prec : int) : real_field =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "MagmaRing.RealField", "precision must be positive")
    else
      {
        prec = prec,
        zero = RealBall.zero,
        one = RealBall.one,
        fromInt = RealBall.fromIntInf,
        fromRat = RealBall.fromRational prec,
        add = RealBall.add prec,
        sub = RealBall.sub prec,
        mul = RealBall.mul prec,
        divide = RealBall.divide prec,
        sqrt = RealBall.sqrt prec
      }

  fun ComplexField (prec : int) : complex_field =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "MagmaRing.ComplexField", "precision must be positive")
    else
      {
        prec = prec,
        zero = ComplexBall.zero,
        one = ComplexBall.one,
        i = ComplexBall.i,
        fromInt = ComplexBall.fromIntInf,
        fromRat = ComplexBall.fromRational prec,
        add = ComplexBall.add prec,
        sub = ComplexBall.sub prec,
        mul = ComplexBall.mul prec,
        divide = ComplexBall.divide prec,
        conj = ComplexBall.conj
      }

  val FiniteField = FiniteField.init
  val GF = FiniteField.init
  fun GFPrime (p : IntInf.int) : ff = FiniteField.init (p, 1)
  val GFWithPoly = FiniteField.fromPoly
  val GFWithHook = FiniteField.initWithHook
  val FieldContext = FiniteField.fieldCtx
  val FiniteFieldContext = FiniteField.finiteFieldCtx

  fun PrimeRing (ctx : 'a RingCtx.ring_ctx) : prime_ring =
    let
      val c = #characteristic ctx
    in
      if c = 0 then
        {characteristic = 0, isZeroChar = true, intRing = RingCtx.intRingCtx, modRing = NONE}
      else
        {characteristic = c, isZeroChar = false, intRing = RingCtx.intRingCtx, modRing = SOME (Zn.make c)}
    end

  fun PrimeField (f : ff) : ff = FiniteField.init (FiniteField.prime f, 1)
  fun Characteristic (ctx : 'a RingCtx.ring_ctx) : IntInf.int = #characteristic ctx

  val IsPrime = Prime.isPrime
  val IsPrimePower = Prime.isPrimePower
  val NextPrime = Prime.nextPrime
  val PreviousPrime = Prime.precPrime
  val Factorization = FactorInt.factorInt
  val Divisors = FactorInt.divisors
  val EulerPhi = ArithFn.eulerPhi
  val MoebiusMu = ArithFn.moebius
  val KroneckerSymbol = ArithFn.kronecker
  val GCD = FactorInt.gcd
  val XGCD = FactorInt.gcdExt
  val LCM = FactorInt.lcm

  fun ExactQuotient (a : IntInf.int, b : IntInf.int) : IntInf.int =
    case #exactDiv RingCtx.intEuclideanCtx (a, b) of
      SOME q => q
    | NONE => MathError.raiseError (MathError.Domain, "MagmaRing.ExactQuotient", "inexact integer quotient")

  fun ExactQuotientCtx (ctx : 'a RingCtx.euclidean_ctx) (a : 'a, b : 'a) : 'a option =
    #exactDiv ctx (a, b)

  val DivRem = FactorInt.divRem

  fun Modexp (a : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val r = Zn.make m
    in
      Zn.lift (Zn.pow (r, Zn.ofInt (r, a), e))
    end

  fun CRT ((a1 : IntInf.int, m1 : IntInf.int), (a2 : IntInf.int, m2 : IntInf.int)) : (IntInf.int * IntInf.int) option =
    let
      val r1 = Zn.make m1
      val r2 = Zn.make m2
    in
      Option.map (fn (r, x) => (Zn.lift x, Zn.modulus r))
        (Zn.chinese ((r1, Zn.ofInt (r1, a1)), (r2, Zn.ofInt (r2, a2))))
    end

  val PrimitiveRoot = ZnStar.primRoot
  fun PrimitiveElement (f : ff) : ff_elt = #gen (FiniteField.primRoot f)

  fun ConwayPolynomial (p : IntInf.int, n : int) : IntInf.int vector option =
    let
      val f = FiniteField.init (p, n)
    in
      if FiniteField.isConway f then SOME (FiniteField.modulusPoly f) else NONE
    end

  fun ExistsConwayPolynomial (p : IntInf.int, n : int) : bool =
    FiniteField.isConway (FiniteField.init (p, n))

  val DefiningPolynomial = FiniteField.modulusPoly
  val Embed = FiniteField.embed
  val Frobenius = FiniteField.frobenius
  fun Log (f : ff, x : ff_elt, base : ff_elt) : IntInf.int option =
    FiniteField.dlog (f, x, base, NONE)
  fun ElementOrder (f : ff, x : ff_elt) : IntInf.int =
    FiniteField.elemOrder (f, x, NONE)
  val TraceFF = FiniteField.trace
  val NormFF = FiniteField.norm
  val MinimalPolynomialFF = FiniteField.minPoly
end

(* Magma V2.30 typed Dense Matrices compatibility facade (`H27`).

   Implements: MAGMA_MAT where type int_mat = IntMat.t and type rat_mat = RatMat.t and type real_mat = BallLinAlg.real_mat and type complex_mat = BallLinAlg.complex_mat *)
structure MagmaMat :>
  MAGMA_MAT
    where type int_mat = IntMat.t
    and type rat_mat = RatMat.t
    and type real_mat = BallLinAlg.real_mat
    and type complex_mat = BallLinAlg.complex_mat =
struct
  type 'a mat = 'a MatCtx.mat
  type int_mat = IntMat.t
  type rat_mat = RatMat.t
  type real_mat = BallLinAlg.real_mat
  type complex_mat = BallLinAlg.complex_mat

  fun Matrix (rows : 'a vector vector) : 'a mat = rows

  fun IdentityMatrix (ctx : 'a RingCtx.ring_ctx) (n : int) : 'a mat =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "MagmaMat.IdentityMatrix", "negative dimension")
    else
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then #one ctx else #zero ctx))

  fun ZeroMatrix (ctx : 'a RingCtx.ring_ctx) (r : int, c : int) : 'a mat =
    if r < 0 orelse c < 0 then
      MathError.raiseError (MathError.Domain, "MagmaMat.ZeroMatrix", "negative dimension")
    else
      Vector.tabulate (r, fn _ => Vector.tabulate (c, fn _ => #zero ctx))

  val Add = MatCtx.add
  val Sub = MatCtx.subMat
  val Mul = MatCtx.mul
  val Transpose = MatCtx.transpose
  val DiagonalJoin = MatCtx.directSum
  val KroneckerProduct = MatCtx.kronecker
  val Pfaffian = MatCtx.pfaffian

  fun Trace (ctx : 'a RingCtx.ring_ctx) (a : 'a mat) : 'a =
    let
      val r = Vector.length a
    in
      if r = 0 then #zero ctx
      else if Vector.length (Vector.sub (a, 0)) <> r then
        MathError.raiseError (MathError.DimensionMismatch, "MagmaMat.Trace", "matrix must be square")
      else
        RingCtx.sum ctx (List.tabulate (r, fn i => Vector.sub (Vector.sub (a, i), i)))
    end

  val Determinant = MatCtx.det
  val Rank = MatCtx.rank
  val Inverse = MatCtx.invOpt
  val EchelonForm = MatCtx.echelonForm
  val HermiteForm = MatCtx.hnfEuclidean
  val SmithForm = MatCtx.snfEuclidean
  val Kernel = MatCtx.ker
  val Nullspace = MatCtx.ker
  val RowSpace = MatCtx.image
  val Solution = MatCtx.inverseImage
  val CharacteristicPolynomial = MatCtx.charPoly
  val MinimalPolynomial = MatCtx.minPoly
  val FrobeniusForm = MatCtx.frobenius
  val PrimaryRationalForm = MatCtx.primaryRationalForm
  val JordanForm = MatCtx.jordanFormOpt
  val HowellForm = MatCtx.modHnf

  val IntMatrix = IntMat.fromRows
  val IntIdentityMatrix = IntMat.identity
  val IntZeroMatrix = IntMat.zero
  val IntDeterminant = IntMat.det
  val IntTrace = IntMat.trace
  val IntRank = IntMat.rank
  val IntTranspose = IntMat.transpose
  val IntHermiteForm = IntMat.hnfWithTransform
  val IntSmithForm = IntMat.snfWithTransforms
  val IntElementaryDivisors = IntMat.elementaryDivisors
  val IntKernel = IntMat.kerInt
  val IntCharacteristicPolynomial = IntMat.charPoly
  val IntMinimalPolynomial = IntMat.minPoly

  val RatMatrix = RatMat.fromRows
  val RatIdentityMatrix = RatMat.identity
  val RatDeterminant = RatMat.det
  val RatRank = RatMat.rank
  val RatInverse = RatMat.invOpt
  val RatEchelonForm = RatMat.echelonForm
  val RatKernel = RatMat.ker
  val RatSolution = RatMat.inverseImage
  val RatCharacteristicPolynomial = RatMat.charPoly
  val RatMinimalPolynomial = RatMat.minPoly
  val RatFrobeniusForm = RatMat.frobenius
  val RatJordanForm = RatMat.jordanFormOpt

  val RealMatrix = BallLinAlg.realFromRows
  val RealDeterminant = BallLinAlg.realDet
  val RealEigenvaluesSym = BallLinAlg.realEigenvaluesSym
  val ComplexMatrix = BallLinAlg.complexFromRows
  val ComplexDeterminant = BallLinAlg.complexDet
  val ComplexEigenvalues = BallLinAlg.complexEigenvalues
end

(* Magma V2.30 typed Sparse Matrices compatibility facade (`H28`).

   Implements: MAGMA_SMAT where type 'a smat = 'a SparseExactCore.csr *)
structure MagmaSMat :>
  MAGMA_SMAT
    where type 'a smat = 'a SparseExactCore.csr =
struct
  type 'a smat = 'a SparseExactCore.csr
  type budget = SparseExactCore.budget
  type 'a lu_result = 'a SparseExactCore.lu_result

  val DefaultBudget = SparseExactCore.defaultBudget
  val SparseMatrix = SparseExactCore.fromTriplets
  val FromDense = SparseMatBridge.matCtxToCsr
  val FromIntMat = SparseMatBridge.intMatToCsr
  val FromRatMat = SparseMatBridge.ratMatToCsr
  val Matrix = SparseMatBridge.csrToMatCtx
  val ToIntMat = SparseMatBridge.csrToIntMat
  val ToRatMat = SparseMatBridge.csrToRatMat
  val NumberOfRows = SparseExactCore.rows
  val NumberOfColumns = SparseExactCore.cols
  val NumberOfNonZeroEntries = SparseExactCore.nnz
  val Density = SparseMatBridge.density
  val Entry = SparseExactCore.sub
  val Triplets = SparseExactCore.toTriplets
  val ZeroMatrix = SparseMatBridge.zero
  val ScalarMatrix = SparseMatBridge.identity
  val DiagonalMatrix = SparseMatBridge.diagonal
  val Transpose = SparseExactCore.transpose
  val Add = SparseExactCore.add
  val Sub = SparseExactCore.subMat
  val Scale = SparseExactCore.scale
  val Mul = SparseExactCore.mul
  val DiagonalJoin = SparseMatBridge.directSum
  val KroneckerProduct = SparseMatBridge.kronecker
  val VerticalJoin = SparseMatBridge.verticalJoin
  val HorizontalJoin = SparseMatBridge.horizontalJoin
  val Submatrix = SparseMatBridge.submatrix
  val Determinant = SparseExactCore.det
  val Rank = SparseMatBridge.rank
  val EchelonForm = SparseMatBridge.echelonForm
  val RowSpace = SparseMatBridge.rowSpace
  val Nullspace = SparseMatBridge.leftKernel
  val NullspaceVectors = SparseExactCore.leftNullspace
  val Solution = SparseMatBridge.solveLeft
  val SolutionAll = SparseMatBridge.solveAllLeft
  val SolutionMatrix = SparseMatBridge.solveMatLeft
  val HermiteForm = SparseMatBridge.hnfInt
  val SmithForm = SparseMatBridge.snfInt
  val ElementaryDivisors = SparseMatBridge.snfInt
  val NullspaceInt = SparseMatBridge.leftKernelInt
  val ModularSolution = SparseMatBridge.modularSolution
end
