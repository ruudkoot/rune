(* Forward-mode dual tensors pairing primal and tangent `'a Tensor.t` values
   for exact Jacobian-vector products (`jvp`) and forward-mode Jacobians (`jacfwd`).

   Implements: TENSOR_DUAL *)
structure TensorDual :> TENSOR_DUAL =
struct
  type 'a t = {primal : 'a Tensor.t, tangent : 'a Tensor.t}

  type f64 = real t
  type f32 = Real32.real t
  type f16 = TensorDtype.Float16.t t
  type bf16 = TensorDtype.BFloat16.t t

  val twoOverSqrtPi = 1.12837916709551257390
  val invSqrt2 = 0.70710678118654752440
  val invSqrt2Pi = 0.39894228040143267794

  fun checkFloat (opName : string, x : 'a Tensor.t) : unit =
    if TensorDtype.isFloat (Tensor.dtypeId x) then ()
    else
      AutogradError.fail (AutogradError.UnsupportedDtype,
        opName ^ ": expected floating-point tensor, got "
        ^ TensorDtype.name (Tensor.dtype x))

  fun checkPair (opName : string, a : 'a Tensor.t, b : 'a Tensor.t) : unit =
    if Tensor.dtypeId a = Tensor.dtypeId b then ()
    else
      AutogradError.fail (AutogradError.DtypeMismatch,
        opName ^ ": dtype mismatch (" ^ TensorDtype.name (Tensor.dtype a)
        ^ " vs " ^ TensorDtype.name (Tensor.dtype b) ^ ")")

  fun scalarOf (dt : 'a TensorDtype.dtype, r : real) : 'a =
    case TensorDtype.id dt of
      TensorDtype.F64 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 r))
    | TensorDtype.F32 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 r))
    | TensorDtype.F16 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 r))
    | TensorDtype.BF16 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 r))
    | _ => AutogradError.fail (AutogradError.UnsupportedDtype,
             "unsupported float dtype " ^ TensorDtype.name dt)

  fun realToTensorLike (like : 'a Tensor.t, r : real) : 'a Tensor.t =
    Tensor.fullLike (like, scalarOf (Tensor.dtype like, r))

  fun mapRealUnary (f : real -> real) (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype x
      val x64 = Tensor.cast TensorDtype.f64 x
      val y64 = Tensor.map TensorDtype.f64 f x64
    in
      Tensor.cast dt y64
    end

  fun safeMulTangent (d : 'a Tensor.t, t : 'a Tensor.t, y : 'a Tensor.t) : 'a Tensor.t =
    let
      val z = Tensor.zerosLike t
      val zeroT = Tensor.logicalAnd (Tensor.eq (t, z), Tensor.isFinite y)
    in
      Tensor.where' (zeroT, z, Tensor.mul (d, t))
    end

  fun safeDivTangent (t : 'a Tensor.t, denom : 'a Tensor.t, y : 'a Tensor.t) : 'a Tensor.t =
    let
      val z = Tensor.zerosLike t
      val zeroT = Tensor.logicalAnd (Tensor.eq (t, z), Tensor.isFinite y)
    in
      Tensor.where' (zeroT, z, Tensor.div (t, denom))
    end

  fun bcastPair (opName : string, a : 'a t, b : 'a t) : ('a Tensor.t * 'a Tensor.t) * ('a Tensor.t * 'a Tensor.t) =
    let
      val () = checkPair (opName, #primal a, #primal b)
      val outShp = Tensor.broadcastShapes (Tensor.shape (#primal a), Tensor.shape (#primal b))
        handle TensorError.TensorError {message, ...} =>
          AutogradError.fail (AutogradError.ShapeMismatch, opName ^ ": " ^ message)
      val pa = Tensor.broadcastTo (#primal a, outShp)
      val ta = Tensor.broadcastTo (#tangent a, outShp)
      val pb = Tensor.broadcastTo (#primal b, outShp)
      val tb = Tensor.broadcastTo (#tangent b, outShp)
    in
      ((pa, ta), (pb, tb))
    end

  (* ---- Constructors & Accessors ---- *)

  fun const (x : 'a Tensor.t) : 'a t =
    let val () = checkFloat ("const", x)
    in {primal = x, tangent = Tensor.zerosLike x} end

  fun make (p : 'a Tensor.t, t : 'a Tensor.t) : 'a t =
    let
      val () = checkFloat ("make", p)
      val () = checkPair ("make", p, t)
      val () =
        if Tensor.shape p <> Tensor.shape t then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "make: primal and tangent shapes differ")
        else ()
    in
      {primal = p, tangent = t}
    end

  fun primal (d : 'a t) : 'a Tensor.t = #primal d
  fun tangent (d : 'a t) : 'a Tensor.t = #tangent d
  fun dtype (d : 'a t) : 'a TensorDtype.dtype = Tensor.dtype (#primal d)
  fun shape (d : 'a t) : int list = Tensor.shape (#primal d)

  (* ---- Elementwise Arithmetic & Comparisons ---- *)

  fun add (a : 'a t, b : 'a t) : 'a t =
    let val ((pa, ta), (pb, tb)) = bcastPair ("add", a, b)
    in {primal = Tensor.add (pa, pb), tangent = Tensor.add (ta, tb)} end

  fun sub (a : 'a t, b : 'a t) : 'a t =
    let val ((pa, ta), (pb, tb)) = bcastPair ("sub", a, b)
    in {primal = Tensor.sub (pa, pb), tangent = Tensor.sub (ta, tb)} end

  fun mul (a : 'a t, b : 'a t) : 'a t =
    let val ((pa, ta), (pb, tb)) = bcastPair ("mul", a, b)
    in
      {primal = Tensor.mul (pa, pb),
       tangent = Tensor.add (Tensor.mul (ta, pb), Tensor.mul (pa, tb))}
    end

  fun divOp (a : 'a t, b : 'a t) : 'a t =
    let
      val ((pa, ta), (pb, tb)) = bcastPair ("divOp", a, b)
      val q = Tensor.div (pa, pb)
      val t = Tensor.div (Tensor.sub (ta, Tensor.mul (q, tb)), pb)
    in
      {primal = q, tangent = t}
    end

  fun neg ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.neg p, tangent = Tensor.neg t}

  fun abs ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.abs p, tangent = Tensor.mul (t, Tensor.sign p)}

  fun scale (c : 'a, {primal = p, tangent = t} : 'a t) : 'a t =
    let val cs = Tensor.scalar (Tensor.dtype p) c
    in {primal = Tensor.mul (cs, p), tangent = Tensor.mul (cs, t)} end

  fun pow (a : 'a t, b : 'a t) : 'a t =
    let
      val ((pa, ta), (pb, tb)) = bcastPair ("pow", a, b)
      val z = Tensor.zerosLike pa
      val ones = Tensor.onesLike pa
      val p = Tensor.pow (pa, pb)
      val bZero = Tensor.eq (pb, z)
      val safeB = Tensor.where' (bZero, ones, pb)
      val daRaw = Tensor.mul (pb, Tensor.pow (pa, Tensor.sub (safeB, ones)))
      val da = Tensor.where' (bZero, z, daRaw)
      val zeroPos = Tensor.logicalAnd (Tensor.eq (pa, z), Tensor.gt (pb, z))
      val safeA = Tensor.where' (zeroPos, ones, pa)
      val db = Tensor.where' (zeroPos, z, Tensor.mul (p, Tensor.ln safeA))
      val tA = safeMulTangent (da, ta, p)
      val tB = safeMulTangent (db, tb, p)
    in
      {primal = p, tangent = Tensor.add (tA, tB)}
    end

  fun clip {min = minOpt, max = maxOpt} ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val y = Tensor.clip {min = minOpt, max = maxOpt} p
      val z = Tensor.zerosLike p
      val mLo =
        case minOpt of
          NONE => Tensor.full TensorDtype.bool (Tensor.shape p, true)
        | SOME lo => Tensor.ge (p, Tensor.scalar (Tensor.dtype p) lo)
      val mHi =
        case maxOpt of
          NONE => Tensor.full TensorDtype.bool (Tensor.shape p, true)
        | SOME hi => Tensor.le (p, Tensor.scalar (Tensor.dtype p) hi)
      val inRange = Tensor.logicalAnd (mLo, mHi)
      val nanP = Tensor.isNan p
    in
      {primal = y, tangent = Tensor.where' (nanP, p, Tensor.where' (inRange, t, z))}
    end

  fun maximum (a : 'a t, b : 'a t) : 'a t =
    let
      val ((pa, ta), (pb, tb)) = bcastPair ("maximum", a, b)
      val p = Tensor.maximum (pa, pb)
      val half = realToTensorLike (pa, 0.5)
      val eqMask = Tensor.eq (pa, pb)
      val gtMask = Tensor.gt (pa, pb)
      val nanMask = Tensor.logicalOr (Tensor.isNan pa, Tensor.isNan pb)
      val tieVal = Tensor.mul (half, Tensor.add (ta, tb))
      val t = Tensor.where' (nanMask, p, Tensor.where' (eqMask, tieVal, Tensor.where' (gtMask, ta, tb)))
    in
      {primal = p, tangent = t}
    end

  fun minimum (a : 'a t, b : 'a t) : 'a t =
    let
      val ((pa, ta), (pb, tb)) = bcastPair ("minimum", a, b)
      val p = Tensor.minimum (pa, pb)
      val half = realToTensorLike (pa, 0.5)
      val eqMask = Tensor.eq (pa, pb)
      val ltMask = Tensor.lt (pa, pb)
      val nanMask = Tensor.logicalOr (Tensor.isNan pa, Tensor.isNan pb)
      val tieVal = Tensor.mul (half, Tensor.add (ta, tb))
      val t = Tensor.where' (nanMask, p, Tensor.where' (eqMask, tieVal, Tensor.where' (ltMask, ta, tb)))
    in
      {primal = p, tangent = t}
    end

  fun whereOp (cond : Tensor.mask, a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPair ("whereOp", #primal a, #primal b)
      val outShp = Tensor.broadcastShapes (Tensor.shape cond,
                     Tensor.broadcastShapes (Tensor.shape (#primal a), Tensor.shape (#primal b)))
        handle TensorError.TensorError {message, ...} =>
          AutogradError.fail (AutogradError.ShapeMismatch, "whereOp: " ^ message)
      val pa = Tensor.broadcastTo (#primal a, outShp)
      val ta = Tensor.broadcastTo (#tangent a, outShp)
      val pb = Tensor.broadcastTo (#primal b, outShp)
      val tb = Tensor.broadcastTo (#tangent b, outShp)
      val c = Tensor.broadcastTo (cond, outShp)
    in
      {primal = Tensor.where' (c, pa, pb),
       tangent = Tensor.where' (c, ta, tb)}
    end

  (* ---- Elementary Transcendentals & Activations ---- *)

  fun exp ({primal = p, tangent = t} : 'a t) : 'a t =
    let val y = Tensor.exp p
    in {primal = y, tangent = Tensor.mul (y, t)} end

  fun expm1 ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.expm1 p, tangent = Tensor.mul (Tensor.exp p, t)}

  fun ln ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.ln p, tangent = Tensor.div (t, p)}

  fun log1p ({primal = p, tangent = t} : 'a t) : 'a t =
    let val oneP = Tensor.add (Tensor.onesLike p, p)
    in {primal = Tensor.log1p p, tangent = Tensor.div (t, oneP)} end

  fun sqrt ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val s = Tensor.sqrt p
      val two = realToTensorLike (p, 2.0)
    in
      {primal = s, tangent = safeDivTangent (t, Tensor.mul (two, s), s)}
    end

  fun sin ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.sin p, tangent = Tensor.mul (Tensor.cos p, t)}

  fun cos ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.cos p, tangent = Tensor.neg (Tensor.mul (Tensor.sin p, t))}

  fun tan ({primal = p, tangent = t} : 'a t) : 'a t =
    let val c = Tensor.cos p
    in {primal = Tensor.tan p, tangent = Tensor.div (t, Tensor.mul (c, c))} end

  fun asin ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val ones = Tensor.onesLike p
      val denom = Tensor.sqrt (Tensor.mul (Tensor.sub (ones, p), Tensor.add (ones, p)))
    in
      {primal = Tensor.asin p, tangent = Tensor.div (t, denom)}
    end

  fun acos ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val ones = Tensor.onesLike p
      val denom = Tensor.sqrt (Tensor.mul (Tensor.sub (ones, p), Tensor.add (ones, p)))
    in
      {primal = Tensor.acos p, tangent = Tensor.neg (Tensor.div (t, denom))}
    end

  fun atan ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val ones = Tensor.onesLike p
      val denom = Tensor.add (ones, Tensor.mul (p, p))
    in
      {primal = Tensor.atan p, tangent = Tensor.div (t, denom)}
    end

  fun sinh ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.sinh p, tangent = Tensor.mul (Tensor.cosh p, t)}

  fun cosh ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.cosh p, tangent = Tensor.mul (Tensor.sinh p, t)}

  fun tanh ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val th = Tensor.tanh p
      val ones = Tensor.onesLike p
      val negTwo = realToTensorLike (p, ~2.0)
      val four = realToTensorLike (p, 4.0)
      val e = Tensor.exp (Tensor.mul (negTwo, Tensor.abs p))
      val d = Tensor.add (ones, e)
      val sech2 = Tensor.div (Tensor.mul (four, e), Tensor.mul (d, d))
    in
      {primal = th, tangent = Tensor.mul (sech2, t)}
    end

  fun erf ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val y = mapRealUnary Special.erf p
      val c = realToTensorLike (p, twoOverSqrtPi)
      val d = Tensor.mul (c, Tensor.exp (Tensor.neg (Tensor.mul (p, p))))
    in
      {primal = y, tangent = Tensor.mul (d, t)}
    end

  fun sigmoidAndDerivTensor (p : 'a Tensor.t) : 'a Tensor.t * 'a Tensor.t =
    let
      val z = Tensor.zerosLike p
      val ones = Tensor.onesLike p
      val pos = Tensor.ge (p, z)
      val expNeg = Tensor.exp (Tensor.neg (Tensor.abs p))
      val denom = Tensor.add (ones, expNeg)
      val posVal = Tensor.div (ones, denom)
      val negVal = Tensor.div (expNeg, denom)
      val s = Tensor.where' (pos, posVal, negVal)
      val ds = Tensor.div (expNeg, Tensor.mul (denom, denom))
    in
      (s, ds)
    end

  fun sigmoid ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val (s, ds) = sigmoidAndDerivTensor p
    in
      {primal = s, tangent = Tensor.mul (ds, t)}
    end

  fun softplus ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val z = Tensor.zerosLike p
      val sp = Tensor.add (Tensor.maximum (p, z), Tensor.log1p (Tensor.exp (Tensor.neg (Tensor.abs p))))
      val (s, _) = sigmoidAndDerivTensor p
    in
      {primal = sp, tangent = Tensor.mul (s, t)}
    end

  fun relu ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val z = Tensor.zerosLike p
      val y = Tensor.maximum (p, z)
      val pos = Tensor.gt (p, z)
      val nanP = Tensor.isNan p
    in
      {primal = y, tangent = Tensor.where' (nanP, p, Tensor.where' (pos, t, z))}
    end

  fun gelu ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val half = realToTensorLike (p, 0.5)
      val s1 = realToTensorLike (p, invSqrt2)
      val s2 = realToTensorLike (p, invSqrt2Pi)
      val erfcArg = Tensor.mul (Tensor.neg p, s1)
      val cdf = Tensor.mul (half, mapRealUnary Special.erfc erfcArg)
      val pdf = Tensor.mul (s2, Tensor.exp (Tensor.mul (Tensor.neg half, Tensor.mul (p, p))))
      val y = Tensor.mul (p, cdf)
      val dy = Tensor.add (cdf, Tensor.mul (p, pdf))
    in
      {primal = y, tangent = Tensor.mul (dy, t)}
    end

  fun silu ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val (s, ds) = sigmoidAndDerivTensor p
      val y = Tensor.mul (p, s)
      val dy = Tensor.add (s, Tensor.mul (p, ds))
    in
      {primal = y, tangent = Tensor.mul (dy, t)}
    end

  (* ---- Linear Algebra, Reductions & Views ---- *)

  fun matmul (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPair ("matmul", #primal a, #primal b)
      val p = Blas.matmul (#primal a, #primal b)
      val t = Tensor.add (Blas.matmul (#tangent a, #primal b),
                          Blas.matmul (#primal a, #tangent b))
    in
      {primal = p, tangent = t}
    end

  fun bmm (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPair ("bmm", #primal a, #primal b)
      val p = Blas.bmm (#primal a, #primal b)
      val t = Tensor.add (Blas.bmm (#tangent a, #primal b),
                          Blas.bmm (#primal a, #tangent b))
    in
      {primal = p, tangent = t}
    end

  fun einsum (expr : string, xs : 'a t list) : 'a t =
    case xs of
      [] => AutogradError.fail (AutogradError.InvalidArgument, "einsum: empty operand list")
    | x0 :: _ =>
        let
          val () = List.app (fn x => checkPair ("einsum", #primal x0, #primal x)) xs
          val primals = List.map #primal xs
          val p = Einsum.einsum (expr, primals)
          val k = List.length xs
          fun term i =
            let
              fun build (_, []) = []
                | build (j, x :: rest) =
                    (if i = j then #tangent x else #primal x) :: build (j + 1, rest)
            in
              Einsum.einsum (expr, build (0, xs))
            end
          fun sumTerms (i, acc) =
            if i >= k then acc
            else sumTerms (i + 1, Tensor.add (acc, term i))
          val t = sumTerms (1, term 0)
        in
          {primal = p, tangent = t}
        end

  fun restoreReducedShape (inShape : int list, axesOpt : int list option, keepdims : bool) : int list =
    if keepdims then []
    else
      let
        val rk = List.length inShape
        fun normAx ax =
          let val a = if ax < 0 then rk + ax else ax
          in
            if a < 0 orelse a >= rk then
              AutogradError.fail (AutogradError.InvalidArgument, "reduction axis out of bounds")
            else a
          end
        val flags = Array.array (rk, false)
        val () =
          case axesOpt of
            NONE => Array.modify (fn _ => true) flags
          | SOME axs => List.app (fn ax => Array.update (flags, normAx ax, true)) axs
      in
        List.tabulate (rk, fn i => if Array.sub (flags, i) then 1 else List.nth (inShape, i))
      end

  fun sum opts ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.sum opts p, tangent = Tensor.sum opts t}

  fun mean opts ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.mean opts p, tangent = Tensor.mean opts t}

  fun logsumexp {axes, keepdims} ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val y = Tensor.logsumexp {axes = axes, keepdims = keepdims} p
      val yk =
        if keepdims then y
        else Tensor.reshape (y, restoreReducedShape (Tensor.shape p, axes, false))
      val w = Tensor.exp (Tensor.sub (p, yk))
      val dt = Tensor.sum {axes = axes, keepdims = keepdims} (Tensor.mul (t, w))
    in
      {primal = y, tangent = dt}
    end

  fun softmax {axis} ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val s = Tensor.softmax {axis = axis} p
      val rk = Tensor.rank p
      val ax = if axis < 0 then rk + axis else axis
      val dot = Tensor.sum {axes = SOME [ax], keepdims = true} (Tensor.mul (s, t))
      val dt = Tensor.mul (s, Tensor.sub (t, dot))
    in
      {primal = s, tangent = dt}
    end

  fun logSoftmax {axis} ({primal = p, tangent = t} : 'a t) : 'a t =
    let
      val y = Tensor.logSoftmax {axis = axis} p
      val rk = Tensor.rank p
      val ax = if axis < 0 then rk + axis else axis
      val w = Tensor.exp y
      val dot = Tensor.sum {axes = SOME [ax], keepdims = true} (Tensor.mul (w, t))
    in
      {primal = y, tangent = Tensor.sub (t, dot)}
    end

  fun reshape ({primal = p, tangent = t} : 'a t, shp : int list) : 'a t =
    {primal = Tensor.reshape (p, shp), tangent = Tensor.reshape (t, shp)}

  fun transpose ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.transpose p, tangent = Tensor.transpose t}

  fun transpose2d ({primal = p, tangent = t} : 'a t) : 'a t =
    {primal = Tensor.transpose2d p, tangent = Tensor.transpose2d t}

  fun permute ({primal = p, tangent = t} : 'a t, axes : int list) : 'a t =
    {primal = Tensor.permute (p, axes), tangent = Tensor.permute (t, axes)}

  fun squeeze ({primal = p, tangent = t} : 'a t, axesOpt : int list option) : 'a t =
    {primal = Tensor.squeeze (p, axesOpt), tangent = Tensor.squeeze (t, axesOpt)}

  fun unsqueeze ({primal = p, tangent = t} : 'a t, axis : int) : 'a t =
    {primal = Tensor.unsqueeze (p, axis), tangent = Tensor.unsqueeze (t, axis)}

  fun broadcastTo ({primal = p, tangent = t} : 'a t, shp : int list) : 'a t =
    {primal = Tensor.broadcastTo (p, shp), tangent = Tensor.broadcastTo (t, shp)}

  fun slice ({primal = p, tangent = t} : 'a t, items : Tensor.slice_item list) : 'a t =
    {primal = Tensor.slice (p, items), tangent = Tensor.slice (t, items)}

  fun flip ({primal = p, tangent = t} : 'a t, axes : int list) : 'a t =
    {primal = Tensor.flip (p, axes), tangent = Tensor.flip (t, axes)}

  fun concat {axis} (xs : 'a t list) : 'a t =
    case xs of
      [] => AutogradError.fail (AutogradError.InvalidArgument, "concat: empty list")
    | x0 :: _ =>
        let
          val () = List.app (fn x => checkPair ("concat", #primal x0, #primal x)) xs
        in
          {primal = Tensor.concat {axis = axis} (List.map #primal xs),
           tangent = Tensor.concat {axis = axis} (List.map #tangent xs)}
        end

  fun stack {axis} (xs : 'a t list) : 'a t =
    case xs of
      [] => AutogradError.fail (AutogradError.InvalidArgument, "stack: empty list")
    | x0 :: _ =>
        let
          val () = List.app (fn x => checkPair ("stack", #primal x0, #primal x)) xs
        in
          {primal = Tensor.stack {axis = axis} (List.map #primal xs),
           tangent = Tensor.stack {axis = axis} (List.map #tangent xs)}
        end

  fun cast (dt : 'b TensorDtype.dtype) ({primal = p, tangent = t} : 'a t) : 'b t =
    let
      val id = TensorDtype.id dt
      val () =
        if TensorDtype.isFloat id then ()
        else AutogradError.fail (AutogradError.UnsupportedDtype,
               "cast: target dtype " ^ TensorDtype.name dt ^ " is not floating-point")
    in
      {primal = Tensor.cast dt p, tangent = Tensor.cast dt t}
    end

  (* ---- Forward-Mode Differentiation Drivers ---- *)

  fun jvp (f : 'a t -> 'b t) (x : 'a Tensor.t, v : 'a Tensor.t) : 'b Tensor.t * 'b Tensor.t =
    let
      val y = f (make (x, v))
    in
      (#primal y, #tangent y)
    end

  fun jvpList (f : 'a t list -> 'b t list) (pairs : ('a Tensor.t * 'a Tensor.t) list)
    : ('b Tensor.t * 'b Tensor.t) list =
    let
      val ins = List.map make pairs
      val outs = f ins
    in
      List.map (fn y => (#primal y, #tangent y)) outs
    end

  fun jacfwd (f : 'a t -> 'b t) (x : 'a Tensor.t) : 'b Tensor.t =
    let
      val () = checkFloat ("jacfwd", x)
      val dtIn = Tensor.dtype x
      val inShp = Tensor.shape x
      val n = Tensor.size x
      val y0 = f (const x)
      val dtOut = Tensor.dtype (#primal y0)
      val outShp = Tensor.shape (#primal y0)
      val m = Tensor.size (#primal y0)
      val fullShp = outShp @ inShp
    in
      if n = 0 orelse m = 0 then Tensor.zeros dtOut fullShp
      else
        let
          val one = scalarOf (dtIn, 1.0)
          val z = scalarOf (dtIn, 0.0)
          val jacArr = Tensor.Mut.zeros dtOut [m, n]
          fun basisVec j =
            let
              val arr = Array.array (n, z)
              val () = Array.update (arr, j, one)
            in
              Tensor.fromVector dtIn (inShp, Array.vector arr)
            end
          fun fillCol j =
            if j >= n then ()
            else
              let
                val yj = f (make (x, basisVec j))
                val tFlat = Tensor.toVector (Tensor.ravel (#tangent yj))
                fun fillRow i =
                  if i >= m then ()
                  else (Tensor.Mut.set (jacArr, [i, j], Vector.sub (tFlat, i));
                        fillRow (i + 1))
              in
                fillRow 0;
                fillCol (j + 1)
              end
          val () = fillCol 0
        in
          Tensor.reshape (Tensor.Mut.freeze jacArr, fullShp)
        end
    end

  fun customJvp {forward : 'a Tensor.t * 'a Tensor.t -> 'b Tensor.t * 'b Tensor.t}
                ({primal = p, tangent = t} : 'a t) : 'b t =
    let
      val (yP, yT) = forward (p, t)
    in
      make (yP, yT)
    end

  fun customJvpList {forward : 'a Tensor.t list * 'a Tensor.t list -> 'b Tensor.t list * 'b Tensor.t list}
                    (xs : 'a t list) : 'b t list =
    let
      val ps = List.map #primal xs
      val ts = List.map #tangent xs
      val (yPs, yTs) = forward (ps, ts)
      val () =
        if List.length yPs <> List.length yTs then
          AutogradError.fail (AutogradError.InvalidArgument,
            "customJvpList: primal and tangent output counts differ")
        else ()
    in
      ListPair.map make (yPs, yTs)
    end
end
