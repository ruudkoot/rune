(* Witness-typed dynamic reverse-mode automatic differentiation (`'a var`)
   over lexically scoped `tape` graphs with broadcasting adjoints and custom VJPs.

   Implements: AUTOGRAD *)
structure Autograd :> AUTOGRAD =
struct
  (* ---- Tape & Variable Core Representation ---- *)

  type tape_entry = {
    tensorBackward : unit -> unit,
    graphBackward : unit -> unit
  }

  type tape = {
    seqId : int,
    createGraph : bool,
    closed : bool ref,
    entries : tape_entry DynArray.t,
    tensorGrads : DynTensor.t option DynArray.t,
    graphGrads : exn option DynArray.t
  }

  datatype 'a var =
      Const of 'a Tensor.t
    | Tracked of {
        id : int,
        tape : tape,
        primal : 'a Tensor.t,
        outer : 'a var option,
        packExn : 'a var -> exn,
        unpackExn : exn -> 'a var option
      }

  type f64 = real var
  type f32 = Real32.real var
  type f16 = TensorDtype.Float16.t var
  type bf16 = TensorDtype.BFloat16.t var
  type c128 = TensorDtype.complex128 var
  type c64 = TensorDtype.complex64 var

  val nextSeqId : int ref = ref 1
  val gradEnabled : bool ref = ref true
  val createGraphFlag : bool ref = ref false

  val twoOverSqrtPi = 1.12837916709551257390
  val invSqrt2 = 0.70710678118654752440
  val invSqrt2Pi = 0.39894228040143267794
  val halfLnTwoPi = 0.91893853320467274178
  val sqrtTwoOverPi = 0.79788456080286535588

  (* ---- Small Helpers ---- *)

  fun isDiffDtype (id : TensorDtype.dtype_id) : bool =
    TensorDtype.isFloat id orelse TensorDtype.isComplex id

  fun checkDiff (opName : string, x : 'a Tensor.t) : unit =
    if isDiffDtype (Tensor.dtypeId x) then ()
    else
      AutogradError.fail (AutogradError.UnsupportedDtype,
        opName ^ ": expected floating-point or complex tensor, got "
        ^ TensorDtype.name (Tensor.dtype x))

  fun checkRealFloat (opName : string, x : 'a Tensor.t) : unit =
    if TensorDtype.isFloat (Tensor.dtypeId x) then ()
    else
      AutogradError.fail (AutogradError.UnsupportedDtype,
        opName ^ ": expected floating-point tensor, got "
        ^ TensorDtype.name (Tensor.dtype x))

  fun checkSameDtype (opName : string, a : 'a Tensor.t, b : 'b Tensor.t) : unit =
    if Tensor.dtypeId a = Tensor.dtypeId b then ()
    else
      AutogradError.fail (AutogradError.DtypeMismatch,
        opName ^ ": dtype mismatch (" ^ TensorDtype.name (Tensor.dtype a)
        ^ " vs " ^ TensorDtype.name (Tensor.dtype b) ^ ")")

  fun checkTapeOpen (t : tape, opName : string) : unit =
    if !(#closed t) then
      AutogradError.fail (AutogradError.TapeClosed,
        opName ^ ": tape is closed")
    else ()

  fun scalarOf (dt : 'a TensorDtype.dtype, r : real) : 'a =
    case TensorDtype.id dt of
      TensorDtype.F64 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 r))
    | TensorDtype.F32 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 r))
    | TensorDtype.F16 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 r))
    | TensorDtype.BF16 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 r))
    | TensorDtype.C128 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.c128 {re = r, im = 0.0}))
    | TensorDtype.C64 => Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.c128 {re = r, im = 0.0}))
    | _ => AutogradError.fail (AutogradError.UnsupportedDtype,
             "unsupported float dtype " ^ TensorDtype.name dt)

  fun realEmbedTensor (x : 'a Tensor.t) : 'a Tensor.t =
    let val dt = Tensor.dtype x
    in
      case Tensor.dtypeId x of
        TensorDtype.C128 => Tensor.cast dt (Tensor.cast TensorDtype.f64 x)
      | TensorDtype.C64 => Tensor.cast dt (Tensor.cast TensorDtype.f32 x)
      | _ => x
    end

  fun absComplexTensor (x : 'a Tensor.t) : 'a Tensor.t =
    let val dt = Tensor.dtype x
    in
      case DynTensor.pack x of
        DynTensor.C128 z => Tensor.cast dt (Tensor.absC128 z)
      | DynTensor.C64 z => Tensor.cast dt (Tensor.absC64 z)
      | _ => Tensor.abs x
    end

  fun conjScalar (dt : 'a TensorDtype.dtype, s : 'a) : 'a =
    if TensorDtype.isComplex (TensorDtype.id dt) then
      Tensor.item (Tensor.conj (Tensor.scalar dt s))
    else s

  fun realToTensorLike (like : 'a Tensor.t, r : real) : 'a Tensor.t =
    Tensor.fullLike (like, scalarOf (Tensor.dtype like, r))

  fun realScalarLike (like : 'a Tensor.t, r : real) : 'a Tensor.t =
    Tensor.scalar (Tensor.dtype like) (scalarOf (Tensor.dtype like, r))

  fun sigmoidReal (x : real) : real =
    if x >= 0.0 then 1.0 / (1.0 + Math.exp (~x))
    else
      let val ex = Math.exp x
      in ex / (1.0 + ex) end

  fun softplusReal (x : real) : real =
    Real.max (x, 0.0) + Special.log1p (Math.exp (~(Real.abs x)))

  fun mapRealUnary (f : real -> real) (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype x
      val id = Tensor.dtypeId x
    in
      if id = TensorDtype.F64 then
        let
          val x64 = Tensor.cast TensorDtype.f64 x
          val v = Tensor.toRealVector x64
          val n = RealVector.length v
          val out = RealVector.tabulate (n, fn i => f (RealVector.sub (v, i)))
        in
          Tensor.cast dt (Tensor.fromRealVector (Tensor.shape x, out))
        end
      else
        let
          val x64 = Tensor.cast TensorDtype.f64 x
          val y64 = Tensor.map TensorDtype.f64 f x64
        in
          Tensor.cast dt y64
        end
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

  fun restoreReducedTensor (inShape : int list, axesOpt : int list option, keepdims : bool, t : 'a Tensor.t)
    : 'a Tensor.t =
    if keepdims then t
    else Tensor.reshape (t, restoreReducedShape (inShape, axesOpt, false))

  fun unbroadcastTensor (g : 'a Tensor.t, targetShape : int list) : 'a Tensor.t =
    let
      val gShape = Tensor.shape g
    in
      if gShape = targetShape then g
      else if null targetShape then Tensor.sum {axes = NONE, keepdims = false} g
      else
        let
          val rg = List.length gShape
          val rt = List.length targetShape
          val lead = rg - rt
          val () =
            if lead < 0 then
              AutogradError.fail (AutogradError.ShapeMismatch,
                "unbroadcast: target rank exceeds gradient rank")
            else ()
          val g1 =
            if lead = 0 then g
            else Tensor.sum {axes = SOME (List.tabulate (lead, fn i => i)), keepdims = false} g
          val g1Shape = Tensor.shape g1
          fun collectUnitAxes (_, [], [], acc) = List.rev acc
            | collectUnitAxes (i, dt :: dts, dg :: dgs, acc) =
                collectUnitAxes (i + 1, dts, dgs,
                  if dt = 1 andalso dg <> 1 then i :: acc else acc)
            | collectUnitAxes _ = []
          val unitAxes = collectUnitAxes (0, targetShape, g1Shape, [])
          val g2 =
            if null unitAxes then g1
            else Tensor.sum {axes = SOME unitAxes, keepdims = true} g1
        in
          if Tensor.shape g2 = targetShape then g2
          else Tensor.reshape (g2, targetShape)
        end
    end

  fun safeMulGrad (g : 'a Tensor.t, d : 'a Tensor.t, y : 'a Tensor.t) : 'a Tensor.t =
    let
      val z = Tensor.zerosLike g
      val zeroG = Tensor.logicalAnd (Tensor.eq (g, z), Tensor.logicalNot (Tensor.isNan y))
    in
      Tensor.where' (zeroG, z, Tensor.mul (g, d))
    end

  fun safeDivGrad (g : 'a Tensor.t, denom : 'a Tensor.t, y : 'a Tensor.t) : 'a Tensor.t =
    let
      val z = Tensor.zerosLike g
      val zeroG = Tensor.logicalAnd (Tensor.eq (g, z), Tensor.logicalNot (Tensor.isNan y))
    in
      Tensor.where' (zeroG, z, Tensor.div (g, denom))
    end

  (* ---- Tape Lifecycle & Gradient Context ---- *)

  fun newTape () : tape =
    let
      val s = !nextSeqId
      val () = nextSeqId := s + 1
    in
      {seqId = s,
       createGraph = !createGraphFlag,
       closed = ref false,
       entries = DynArray.new (16, {tensorBackward = fn () => (), graphBackward = fn () => ()}),
       tensorGrads = DynArray.new (16, NONE),
       graphGrads = DynArray.new (16, NONE)}
    end

  fun closeTape (t : tape) : unit =
    if !(#closed t) then ()
    else
      (#closed t := true;
       DynArray.clear (#entries t);
       DynArray.clear (#tensorGrads t);
       DynArray.clear (#graphGrads t))

  fun isClosed (t : tape) : bool = !(#closed t)

  fun nodeCount (t : tape) : int = DynArray.length (#entries t)

  fun withTape (f : tape -> 'a) : 'a =
    let
      val t = newTape ()
      val res = f t handle e => (closeTape t; raise e)
      val () = closeTape t
    in
      res
    end

  fun isGradEnabled () : bool = !gradEnabled

  fun noGrad (f : unit -> 'a) : 'a =
    let
      val prev = !gradEnabled
      val () = gradEnabled := false
      val res = f () handle e => (gradEnabled := prev; raise e)
      val () = gradEnabled := prev
    in
      res
    end

  fun enableGrad (f : unit -> 'a) : 'a =
    let
      val prev = !gradEnabled
      val () = gradEnabled := true
      val res = f () handle e => (gradEnabled := prev; raise e)
      val () = gradEnabled := prev
    in
      res
    end

  fun withCreateGraph (flag : bool) (f : unit -> 'a) : 'a =
    let
      val prev = !createGraphFlag
      val () = createGraphFlag := flag
      val res = f () handle e => (createGraphFlag := prev; raise e)
      val () = createGraphFlag := prev
    in
      res
    end

  fun isCreateGraph () : bool = !createGraphFlag

  (* ---- Variable Construction & Queries ---- *)

  fun const (x : 'a Tensor.t) : 'a var = Const x

  fun allocVar (t : tape, p : 'a Tensor.t, outer : 'a var option) : 'a var =
    let
      exception VarSlot of 'a var
      fun pack x = VarSlot x
      fun unpack (VarSlot x) = SOME x
        | unpack _ = NONE
      val id = DynArray.length (#tensorGrads t)
      val () = DynArray.push (#tensorGrads t, NONE)
      val () = DynArray.push (#graphGrads t, NONE)
    in
      Tracked {
        id = id,
        tape = t,
        primal = p,
        outer = outer,
        packExn = pack,
        unpackExn = unpack
      }
    end

  fun variable (t : tape) (x : 'a Tensor.t) : 'a var =
    let
      val () = checkTapeOpen (t, "variable")
      val () = checkDiff ("variable", x)
    in
      allocVar (t, x, NONE)
    end

  fun primal (v : 'a var) : 'a Tensor.t =
    case v of
      Const x => x
    | Tracked r => #primal r

  fun nestedVar (t : tape) (v : 'a var) : 'a var =
    let
      val () = checkTapeOpen (t, "nestedVar")
      val p = primal v
      val () = checkDiff ("nestedVar", p)
    in
      allocVar (t, p, SOME v)
    end

  fun dtype (v : 'a var) : 'a TensorDtype.dtype = Tensor.dtype (primal v)
  fun shape (v : 'a var) : int list = Tensor.shape (primal v)
  fun rank (v : 'a var) : int = Tensor.rank (primal v)
  fun size (v : 'a var) : int = Tensor.size (primal v)

  fun isTracked (v : 'a var) : bool =
    case v of
      Const _ => false
    | Tracked _ => true

  fun stopGradient (v : 'a var) : 'a var = Const (primal v)

  (* ---- Internal Tape Dispatch & Slot Accumulation ---- *)

  fun tapeOfVar (v : 'a var) : tape option =
    case v of
      Const _ => NONE
    | Tracked r =>
        let
          val t = #tape r
          val () = checkTapeOpen (t, "autograd op")
        in
          SOME t
        end

  fun pickTargetTape (ts : tape option list) : tape option =
    List.foldl (fn (NONE, acc) => acc
                 | (SOME t, NONE) => SOME t
                 | (SOME t, SOME best) =>
                     if #seqId t > #seqId best then SOME t else SOME best)
      NONE ts

  fun isOnTape (t : tape) (v : 'a var) : bool =
    case v of
      Const _ => false
    | Tracked r => #seqId (#tape r) = #seqId t

  fun outerOrSelf (t : tape) (v : 'a var) : 'a var =
    case v of
      Const _ => v
    | Tracked r =>
        if #seqId (#tape r) = #seqId t then
          (case #outer r of SOME ov => ov | NONE => Const (#primal r))
        else
          v

  fun readTensorGrad (t : tape) (v : 'a var) : 'a Tensor.t option =
    case v of
      Const _ => NONE
    | Tracked r =>
        if #seqId (#tape r) <> #seqId t then NONE
        else
          case DynArray.sub (#tensorGrads t, #id r) of
            NONE => NONE
          | SOME dynG => SOME (DynTensor.unpackExn (Tensor.dtype (#primal r)) dynG)

  fun readGraphGrad (t : tape) (v : 'a var) : 'a var option =
    case v of
      Const _ => NONE
    | Tracked r =>
        if #seqId (#tape r) <> #seqId t then NONE
        else
          case DynArray.sub (#graphGrads t, #id r) of
            NONE => NONE
          | SOME ex => #unpackExn r ex

  fun accumTensorGrad (t : tape) (v : 'a var, g : 'a Tensor.t) : unit =
    case v of
      Const _ => ()
    | Tracked r =>
        if #seqId (#tape r) <> #seqId t then ()
        else
          let
            val slots = #tensorGrads t
            val idx = #id r
            val dt = Tensor.dtype (#primal r)
          in
            case DynArray.sub (slots, idx) of
              NONE => DynArray.update (slots, idx, SOME (DynTensor.pack g))
            | SOME prevDyn =>
                let
                  val prevG = DynTensor.unpackExn dt prevDyn
                  val sumG = Tensor.add (prevG, g)
                in
                  DynArray.update (slots, idx, SOME (DynTensor.pack sumG))
                end
          end

  fun accumGraphGradWith (addVar : 'a var * 'a var -> 'a var)
                         (t : tape) (v : 'a var, gVar : 'a var) : unit =
    case v of
      Const _ => ()
    | Tracked r =>
        if #seqId (#tape r) <> #seqId t then ()
        else
          let
            val slots = #graphGrads t
            val idx = #id r
          in
            case DynArray.sub (slots, idx) of
              NONE => DynArray.update (slots, idx, SOME (#packExn r gVar))
            | SOME prevEx =>
                (case #unpackExn r prevEx of
                   SOME prevVar =>
                     DynArray.update (slots, idx, SOME (#packExn r (addVar (prevVar, gVar))))
                 | NONE =>
                     AutogradError.fail (AutogradError.DtypeMismatch,
                       "internal graph gradient slot type mismatch"))
          end

  fun pushEntry (t : tape, entry : tape_entry) : unit =
    DynArray.push (#entries t, entry)

  (* ---- Backward Execution ---- *)

  fun clearTensorGrads (t : tape) : unit =
    let
      val slots = #tensorGrads t
      val n = DynArray.length slots
      fun loop i =
        if i >= n then ()
        else (DynArray.update (slots, i, NONE); loop (i + 1))
    in
      loop 0
    end

  fun clearGraphGrads (t : tape) : unit =
    let
      val slots = #graphGrads t
      val n = DynArray.length slots
      fun loop i =
        if i >= n then ()
        else (DynArray.update (slots, i, NONE); loop (i + 1))
    in
      loop 0
    end

  fun backwardWith (t : tape) (out : 'a var, cotangent : 'a Tensor.t) : unit =
    let
      val () = checkTapeOpen (t, "backwardWith")
      val p = primal out
      val () = checkDiff ("backwardWith", p)
      val () = checkSameDtype ("backwardWith", p, cotangent)
      val () =
        if Tensor.shape p <> Tensor.shape cotangent then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "backwardWith: cotangent shape does not match output shape")
        else ()
      val () = clearTensorGrads t
    in
      if not (isOnTape t out) then ()
      else
        let
          val () = accumTensorGrad t (out, cotangent)
          val entries = #entries t
          fun loop i =
            if i < 0 then ()
            else
              let val e = DynArray.sub (entries, i)
              in #tensorBackward e (); loop (i - 1) end
        in
          loop (DynArray.length entries - 1)
        end
    end

  fun backward (t : tape) (loss : 'a var) : unit =
    let
      val () = checkTapeOpen (t, "backward")
      val p = primal loss
      val () =
        if Tensor.size p <> 1 then
          AutogradError.fail (AutogradError.NotScalarLoss,
            "backward requires scalar output of size 1, got size " ^ Int.toString (Tensor.size p))
        else ()
      val () = checkRealFloat ("backward", p)
    in
      backwardWith t (loss, Tensor.onesLike p)
    end

  fun backwardVarWith (t : tape) (out : 'a var, cotangent : 'a var) : unit =
    let
      val () = checkTapeOpen (t, "backwardVarWith")
      val p = primal out
      val pc = primal cotangent
      val () = checkDiff ("backwardVarWith", p)
      val () = checkSameDtype ("backwardVarWith", p, pc)
      val () =
        if Tensor.shape p <> Tensor.shape pc then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "backwardVarWith: cotangent shape does not match output shape")
        else ()
      val () = clearGraphGrads t
    in
      if not (isOnTape t out) then ()
      else
        let
          val () =
            case out of
              Const _ => ()
            | Tracked r =>
                DynArray.update (#graphGrads t, #id r, SOME (#packExn r cotangent))
          val entries = #entries t
          fun loop i =
            if i < 0 then ()
            else
              let val e = DynArray.sub (entries, i)
              in #graphBackward e (); loop (i - 1) end
        in
          loop (DynArray.length entries - 1)
        end
    end

  fun backwardVar (t : tape) (loss : 'a var) : unit =
    let
      val () = checkTapeOpen (t, "backwardVar")
      val p = primal loss
      val () =
        if Tensor.size p <> 1 then
          AutogradError.fail (AutogradError.NotScalarLoss,
            "backwardVar requires scalar output of size 1, got size " ^ Int.toString (Tensor.size p))
        else ()
      val () = checkRealFloat ("backwardVar", p)
    in
      backwardVarWith t (loss, Const (Tensor.onesLike p))
    end

  fun gradOf (t : tape) (v : 'a var) : 'a Tensor.t =
    let
      val () = checkTapeOpen (t, "gradOf")
    in
      case readTensorGrad t v of
        SOME g => g
      | NONE => Tensor.zerosLike (primal v)
    end

  fun gradVarOf (t : tape) (v : 'a var) : 'a var =
    let
      val () = checkTapeOpen (t, "gradVarOf")
    in
      case readGraphGrad t v of
        SOME gv => gv
      | NONE => Const (Tensor.zerosLike (primal v))
    end

  (* ---- High-Level Drivers ---- *)

  fun valueAndGradList (f : 'a var list -> 'b var) (xs : 'a Tensor.t list)
    : 'b Tensor.t * 'a Tensor.t list =
    withTape (fn t =>
      enableGrad (fn () =>
        let
          val vs = List.map (variable t) xs
          val y = f vs
          val () = backward t y
        in
          (primal y, List.map (gradOf t) vs)
        end))

  fun gradList (f : 'a var list -> 'b var) (xs : 'a Tensor.t list) : 'a Tensor.t list =
    #2 (valueAndGradList f xs)

  fun valueAndGrad (f : 'a var -> 'b var) (x : 'a Tensor.t) : 'b Tensor.t * 'a Tensor.t =
    withTape (fn t =>
      enableGrad (fn () =>
        let
          val v = variable t x
          val y = f v
          val () = backward t y
        in
          (primal y, gradOf t v)
        end))

  fun grad (f : 'a var -> 'b var) (x : 'a Tensor.t) : 'a Tensor.t =
    #2 (valueAndGrad f x)

  fun vjp (f : 'a var -> 'b var) (x : 'a Tensor.t)
    : 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t) =
    let
      val t = newTape ()
      val v = variable t x
      val y = enableGrad (fn () => f v) handle e => (closeTape t; raise e)
      val yVal = primal y
      fun pullback (cotangent : 'b Tensor.t) : 'a Tensor.t =
        (backwardWith t (y, cotangent);
         gradOf t v)
    in
      (yVal, pullback)
    end

  fun vjpList (f : 'a var list -> 'b var list) (xs : 'a Tensor.t list)
    : 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list) =
    let
      val t = newTape ()
      val vs = List.map (variable t) xs
      val ys = enableGrad (fn () => f vs) handle e => (closeTape t; raise e)
      val yVals = List.map primal ys
      val nOut = List.length ys
      fun pullback (cotangents : 'b Tensor.t list) : 'a Tensor.t list =
        let
          val () = checkTapeOpen (t, "vjpList")
          val () =
            if List.length cotangents <> nOut then
              AutogradError.fail (AutogradError.InvalidArgument,
                "vjpList pullback: expected " ^ Int.toString nOut ^ " cotangents, got "
                ^ Int.toString (List.length cotangents))
            else ()
          val () =
            ListPair.app (fn (y, c) =>
              let
                val py = primal y
                val () = checkSameDtype ("vjpList", py, c)
                val () =
                  if Tensor.shape py <> Tensor.shape c then
                    AutogradError.fail (AutogradError.ShapeMismatch,
                      "vjpList pullback: cotangent shape mismatch")
                  else ()
              in () end) (ys, cotangents)
          val () = clearTensorGrads t
          val () = ListPair.app (fn (y, c) => accumTensorGrad t (y, c)) (ys, cotangents)
          val entries = #entries t
          fun loop i =
            if i < 0 then ()
            else
              let val e = DynArray.sub (entries, i)
              in #tensorBackward e (); loop (i - 1) end
          val () = loop (DynArray.length entries - 1)
        in
          List.map (gradOf t) vs
        end
    in
      (yVals, pullback)
    end

  (* ---- Graph-Mode Unbroadcast Helper (depends on sum/reshape below via ref-free local helpers) ---- *)
  (* Note: we define `add` first so `accumGraphGradWith add` is available to all ops. *)

  (* ---- Add / Sub / Neg / Scale / Mul / Div ---- *)

  fun add (a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("add", pa, pb)
    in
      if not (!gradEnabled) then Const (Tensor.add (pa, pb))
      else
        case pickTargetTape [tapeOfVar a, tapeOfVar b] of
          NONE => Const (Tensor.add (pa, pb))
        | SOME t =>
            let
              val (yPrimal, yOuterOpt) =
                if #createGraph t then
                  let val yo = add (outerOrSelf t a, outerOrSelf t b)
                  in (primal yo, SOME yo) end
                else
                  (Tensor.add (pa, pb), NONE)
              val yVar = allocVar (t, yPrimal, yOuterOpt)
              val sa = Tensor.shape pa
              val sb = Tensor.shape pb
              fun tensorBwd () =
                case readTensorGrad t yVar of
                  NONE => ()
                | SOME gY =>
                    (if isOnTape t a then accumTensorGrad t (a, unbroadcastTensor (gY, sa)) else ();
                     if isOnTape t b then accumTensorGrad t (b, unbroadcastTensor (gY, sb)) else ())
              fun graphBwd () =
                case readGraphGrad t yVar of
                  NONE => ()
                | SOME gY =>
                    (if isOnTape t a then accumGraphGradWith add t (a, unbVar (gY, sa)) else ();
                     if isOnTape t b then accumGraphGradWith add t (b, unbVar (gY, sb)) else ())
              val () = pushEntry (t, {tensorBackward = tensorBwd, graphBackward = graphBwd})
            in
              yVar
            end
    end
  and sumAxesGraph (axesOpt : int list option, kdims : bool, gv : 'a var) : 'a var =
    if not (!gradEnabled) then Const (Tensor.sum {axes = axesOpt, keepdims = kdims} (primal gv))
    else
      case tapeOfVar gv of
        NONE => Const (Tensor.sum {axes = axesOpt, keepdims = kdims} (primal gv))
      | SOME gt =>
          let
            val saG = shape gv
            val (yP, yOutOpt) =
              if #createGraph gt then
                let val yo = sumAxesGraph (axesOpt, kdims, outerOrSelf gt gv)
                in (primal yo, SOME yo) end
              else
                (Tensor.sum {axes = axesOpt, keepdims = kdims} (primal gv), NONE)
            val yV = allocVar (gt, yP, yOutOpt)
            fun tBwd () =
              case readTensorGrad gt yV of
                NONE => ()
              | SOME gOut =>
                  accumTensorGrad gt (gv, Tensor.broadcastTo (restoreReducedTensor (saG, axesOpt, kdims, gOut), saG))
            fun gBwd () =
              case readGraphGrad gt yV of
                NONE => ()
              | SOME gOut =>
                  let
                    val gk =
                      if kdims then gOut
                      else reshapeGraph (gOut, restoreReducedShape (saG, axesOpt, false))
                  in
                    accumGraphGradWith add gt (gv, broadcastGraph (gk, saG))
                  end
            val () = pushEntry (gt, {tensorBackward = tBwd, graphBackward = gBwd})
          in
            yV
          end
  and reshapeGraph (gv : 'a var, tgt : int list) : 'a var =
    if not (!gradEnabled) then Const (Tensor.reshape (primal gv, tgt))
    else
      case tapeOfVar gv of
        NONE => Const (Tensor.reshape (primal gv, tgt))
      | SOME gt =>
          let
            val saG = shape gv
            val (yP, yOutOpt) =
              if #createGraph gt then
                let val yo = reshapeGraph (outerOrSelf gt gv, tgt)
                in (primal yo, SOME yo) end
              else
                (Tensor.reshape (primal gv, tgt), NONE)
            val yV = allocVar (gt, yP, yOutOpt)
            fun tBwd () =
              case readTensorGrad gt yV of
                NONE => ()
              | SOME gOut => accumTensorGrad gt (gv, Tensor.reshape (gOut, saG))
            fun gBwd () =
              case readGraphGrad gt yV of
                NONE => ()
              | SOME gOut => accumGraphGradWith add gt (gv, reshapeGraph (gOut, saG))
            val () = pushEntry (gt, {tensorBackward = tBwd, graphBackward = gBwd})
          in
            yV
          end
  and broadcastGraph (gv : 'a var, tgt : int list) : 'a var =
    if not (!gradEnabled) then Const (Tensor.broadcastTo (primal gv, tgt))
    else
      case tapeOfVar gv of
        NONE => Const (Tensor.broadcastTo (primal gv, tgt))
      | SOME gt =>
          let
            val saG = shape gv
            val (yP, yOutOpt) =
              if #createGraph gt then
                let val yo = broadcastGraph (outerOrSelf gt gv, tgt)
                in (primal yo, SOME yo) end
              else
                (Tensor.broadcastTo (primal gv, tgt), NONE)
            val yV = allocVar (gt, yP, yOutOpt)
            fun tBwd () =
              case readTensorGrad gt yV of
                NONE => ()
              | SOME gOut => accumTensorGrad gt (gv, unbroadcastTensor (gOut, saG))
            fun gBwd () =
              case readGraphGrad gt yV of
                NONE => ()
              | SOME gOut => accumGraphGradWith add gt (gv, unbVar (gOut, saG))
            val () = pushEntry (gt, {tensorBackward = tBwd, graphBackward = gBwd})
          in
            yV
          end
  and unbVar (gv : 'a var, tgt : int list) : 'a var =
    if shape gv = tgt then gv
    else if null tgt then sumAxesGraph (NONE, false, gv)
    else
      let
        val gs = shape gv
        val rg = List.length gs
        val rt = List.length tgt
        val lead = rg - rt
        val gv1 =
          if lead = 0 then gv
          else sumAxesGraph (SOME (List.tabulate (lead, fn i => i)), false, gv)
        val gv1s = shape gv1
        fun collect (_, [], [], acc) = List.rev acc
          | collect (i, d0 :: ds0, d1 :: ds1, acc) =
              collect (i + 1, ds0, ds1, if d0 = 1 andalso d1 <> 1 then i :: acc else acc)
          | collect _ = []
        val uax = collect (0, tgt, gv1s, [])
        val gv2 =
          if null uax then gv1
          else sumAxesGraph (SOME uax, true, gv1)
      in
        if shape gv2 = tgt then gv2
        else reshapeGraph (gv2, tgt)
      end

  fun customVjpHigherOrder
      {forward : 'a Tensor.t list -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t list),
       forwardVar : ('a var list -> 'b var * ('b var -> 'a var list)) option}
      (xs : 'a var list) : 'b var =
    if not (!gradEnabled) then
      Const (#1 (forward (List.map primal xs)))
    else
      case pickTargetTape (List.map tapeOfVar xs) of
        NONE => Const (#1 (forward (List.map primal xs)))
      | SOME t =>
          let
            val (yPrimal, yOuterOpt, pullbackTensorOpt, pullbackVarOpt) =
              if #createGraph t then
                case forwardVar of
                  SOME fv =>
                    let
                      val outerIns = List.map (outerOrSelf t) xs
                      val (yOut, pbVar) = fv outerIns
                    in
                      (primal yOut, SOME yOut, NONE, SOME pbVar)
                    end
                | NONE =>
                    let
                      val (yP, pbT) = forward (List.map primal xs)
                    in
                      (yP, SOME (Const yP), SOME pbT, NONE)
                    end
              else
                let
                  val (yP, pbT) = forward (List.map primal xs)
                in
                  (yP, NONE, SOME pbT, NONE)
                end
            val yVar = allocVar (t, yPrimal, yOuterOpt)
            fun tensorBwd () =
              case (readTensorGrad t yVar, pullbackTensorOpt) of
                (SOME gY, SOME pb) =>
                  let val gIns = pb gY
                  in
                    if List.length gIns <> List.length xs then
                      AutogradError.fail (AutogradError.InvalidArgument,
                        "customVjp: pullback returned wrong number of input gradients")
                    else
                      ListPair.app (fn (x, gx) =>
                        if isOnTape t x then accumTensorGrad t (x, gx) else ()) (xs, gIns)
                  end
              | _ => ()
            fun graphBwd () =
              case readGraphGrad t yVar of
                NONE => ()
              | SOME gY =>
                  (case pullbackVarOpt of
                     SOME pbVar =>
                       let val gIns = pbVar gY
                       in
                         if List.length gIns <> List.length xs then
                           AutogradError.fail (AutogradError.InvalidArgument,
                             "customVjpHigherOrder: forwardVar pullback returned wrong count")
                         else
                           ListPair.app (fn (x, gx) =>
                             if isOnTape t x then accumGraphGradWith add t (x, gx) else ()) (xs, gIns)
                       end
                   | NONE =>
                       (case pullbackTensorOpt of
                          SOME pb =>
                            let val gIns = pb (primal gY)
                            in
                              ListPair.app (fn (x, gx) =>
                                if isOnTape t x then accumGraphGradWith add t (x, Const gx) else ()) (xs, gIns)
                            end
                        | NONE => ()))
            val () = pushEntry (t, {tensorBackward = tensorBwd, graphBackward = graphBwd})
          in
            yVar
          end

  fun customVjp {forward} xs =
    customVjpHigherOrder {forward = forward, forwardVar = NONE} xs

  fun customVjpMultiHigherOrder
      {forward : 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list),
       forwardVar : ('a var list -> 'b var list * ('b var list -> 'a var list)) option}
      (xs : 'a var list) : 'b var list =
    if not (!gradEnabled) then
      List.map Const (#1 (forward (List.map primal xs)))
    else
      case pickTargetTape (List.map tapeOfVar xs) of
        NONE => List.map Const (#1 (forward (List.map primal xs)))
      | SOME t =>
          let
            val (yPrimals, yOuterOpts, pullbackTensorOpt, pullbackVarOpt) =
              if #createGraph t then
                case forwardVar of
                  SOME fv =>
                    let
                      val outerIns = List.map (outerOrSelf t) xs
                      val (yOuts, pbVar) = fv outerIns
                    in
                      (List.map primal yOuts, List.map SOME yOuts, NONE, SOME pbVar)
                    end
                | NONE =>
                    let
                      val (yPs, pbT) = forward (List.map primal xs)
                    in
                      (yPs, List.map (fn p => SOME (Const p)) yPs, SOME pbT, NONE)
                    end
              else
                let
                  val (yPs, pbT) = forward (List.map primal xs)
                in
                  (yPs, List.tabulate (List.length yPs, fn _ => NONE), SOME pbT, NONE)
                end
            val yVars = ListPair.map (fn (p, oOpt) => allocVar (t, p, oOpt)) (yPrimals, yOuterOpts)
            fun tensorBwd () =
              case pullbackTensorOpt of
                NONE => ()
              | SOME pb =>
                  let
                    val opts = List.map (readTensorGrad t) yVars
                    val anySome = List.exists Option.isSome opts
                  in
                    if not anySome then ()
                    else
                      let
                        val gOuts = ListPair.map (fn (yv, gOpt) =>
                          case gOpt of SOME g => g | NONE => Tensor.zerosLike (primal yv)) (yVars, opts)
                        val gIns = pb gOuts
                      in
                        if List.length gIns <> List.length xs then
                          AutogradError.fail (AutogradError.InvalidArgument,
                            "customVjpMulti: pullback returned wrong number of input gradients")
                        else
                          ListPair.app (fn (x, gx) =>
                            if isOnTape t x then accumTensorGrad t (x, gx) else ()) (xs, gIns)
                      end
                  end
            fun graphBwd () =
              let
                val opts = List.map (readGraphGrad t) yVars
                val anySome = List.exists Option.isSome opts
              in
                if not anySome then ()
                else
                  case pullbackVarOpt of
                    SOME pbVar =>
                      let
                        val gOuts = ListPair.map (fn (yv, gOpt) =>
                          case gOpt of SOME g => g | NONE => Const (Tensor.zerosLike (primal yv))) (yVars, opts)
                        val gIns = pbVar gOuts
                      in
                        if List.length gIns <> List.length xs then
                          AutogradError.fail (AutogradError.InvalidArgument,
                            "customVjpMultiHigherOrder: pullback returned wrong count")
                        else
                          ListPair.app (fn (x, gx) =>
                            if isOnTape t x then accumGraphGradWith add t (x, gx) else ()) (xs, gIns)
                      end
                  | NONE =>
                      (case pullbackTensorOpt of
                         SOME pb =>
                           let
                             val gOuts = ListPair.map (fn (yv, gOpt) =>
                               case gOpt of SOME g => primal g | NONE => Tensor.zerosLike (primal yv)) (yVars, opts)
                             val gIns = pb gOuts
                           in
                             ListPair.app (fn (x, gx) =>
                               if isOnTape t x then accumGraphGradWith add t (x, Const gx) else ()) (xs, gIns)
                           end
                       | NONE => ())
              end
            val () = pushEntry (t, {tensorBackward = tensorBwd, graphBackward = graphBwd})
          in
            yVars
          end

  fun customVjpMulti {forward} xs =
    customVjpMultiHigherOrder {forward = forward, forwardVar = NONE} xs

  (* ---- Graph-Mode Basic Ops & Higher-Order Helpers ---- *)

  fun neg (a : 'a var) : 'a var =
    customVjpHigherOrder {
      forward = (fn [pa] => (Tensor.neg pa, fn g => [Tensor.neg g])
                  | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val y = neg va
        in (y, fn g => [neg g]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun sub (a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("sub", pa, pb)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
    in
      customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          (Tensor.sub (xa, xb),
           fn g => [unbroadcastTensor (g, sa), unbroadcastTensor (Tensor.neg g, sb)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let val y = sub (va, vb)
          in (y, fn g => [unbroadcastVar (g, sa), unbroadcastVar (neg g, sb)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a, b]
    end

  and sum {axes, keepdims} (a : 'a var) : 'a var =
    let
      val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.sum {axes = axes, keepdims = keepdims} pa,
           fn g => [Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, g), sa)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = sum {axes = axes, keepdims = keepdims} va
          in
            (y, fn g =>
              let val gk = if keepdims then g else reshape (g, restoreReducedShape (sa, axes, false))
              in [broadcastTo (gk, sa)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  and reshape (a : 'a var, newShp : int list) : 'a var =
    let
      val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.reshape (pa, newShp),
           fn g => [Tensor.reshape (g, sa)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = reshape (va, newShp)
          in (y, fn g => [reshape (g, sa)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  and broadcastTo (a : 'a var, tgtShp : int list) : 'a var =
    let
      val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.broadcastTo (pa, tgtShp),
           fn g => [unbroadcastTensor (g, sa)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = broadcastTo (va, tgtShp)
          in (y, fn g => [unbroadcastVar (g, sa)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  and unbroadcastVar (g : 'a var, targetShape : int list) : 'a var =
    let
      val gShape = shape g
    in
      if gShape = targetShape then g
      else if null targetShape then sum {axes = NONE, keepdims = false} g
      else
        let
          val rg = List.length gShape
          val rt = List.length targetShape
          val lead = rg - rt
          val () =
            if lead < 0 then
              AutogradError.fail (AutogradError.ShapeMismatch,
                "unbroadcastVar: target rank exceeds gradient rank")
            else ()
          val g1 =
            if lead = 0 then g
            else sum {axes = SOME (List.tabulate (lead, fn i => i)), keepdims = false} g
          val g1Shape = shape g1
          fun collectUnitAxes (_, [], [], acc) = List.rev acc
            | collectUnitAxes (i, dt :: dts, dg :: dgs, acc) =
                collectUnitAxes (i + 1, dts, dgs,
                  if dt = 1 andalso dg <> 1 then i :: acc else acc)
            | collectUnitAxes _ = []
          val unitAxes = collectUnitAxes (0, targetShape, g1Shape, [])
          val g2 =
            if null unitAxes then g1
            else sum {axes = SOME unitAxes, keepdims = true} g1
        in
          if shape g2 = targetShape then g2
          else reshape (g2, targetShape)
        end
    end

  fun conj (a : 'a var) : 'a var =
    if not (TensorDtype.isComplex (Tensor.dtypeId (primal a))) then a
    else
      customVjpHigherOrder {
        forward = (fn [pa] => (Tensor.conj pa, fn g => [Tensor.conj g])
                    | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = conj va
          in (y, fn g => [conj g]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]

  fun realEmbedVar (v : 'a var) : 'a var =
    if not (TensorDtype.isComplex (Tensor.dtypeId (primal v))) then v
    else
      customVjpHigherOrder {
        forward = (fn [pv] => (realEmbedTensor pv, fn g => [realEmbedTensor g])
                    | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [vv] =>
          let val y = realEmbedVar vv
          in (y, fn g => [realEmbedVar g]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [v]

  fun mul (a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("mul", pa, pb)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
      val isC = TensorDtype.isComplex (Tensor.dtypeId pa)
    in
      customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          (Tensor.mul (xa, xb),
           fn g =>
             let
               val cb = if isC then Tensor.conj xb else xb
               val ca = if isC then Tensor.conj xa else xa
             in
               [unbroadcastTensor (Tensor.mul (g, cb), sa),
                unbroadcastTensor (Tensor.mul (g, ca), sb)]
             end)
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let val y = mul (va, vb)
          in
            (y, fn g =>
              let
                val cb = if isC then conj vb else vb
                val ca = if isC then conj va else va
              in
                [unbroadcastVar (mul (g, cb), sa),
                 unbroadcastVar (mul (g, ca), sb)]
              end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a, b]
    end

  fun divOp (a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("divOp", pa, pb)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
      val isC = TensorDtype.isComplex (Tensor.dtypeId pa)
    in
      customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          let val y = Tensor.div (xa, xb)
          in
            (y,
             fn g =>
               let
                 val cb = if isC then Tensor.conj xb else xb
                 val cy = if isC then Tensor.conj y else y
                 val ga = safeDivGrad (g, cb, y)
                 val gb = Tensor.neg (safeMulGrad (ga, cy, y))
               in
                 [unbroadcastTensor (ga, sa), unbroadcastTensor (gb, sb)]
               end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let val y = divOp (va, vb)
          in
            (y, fn g =>
              let
                val cb = if isC then conj vb else vb
                val cy = if isC then conj y else y
                val ga = divOp (g, cb)
                val gb = neg (mul (ga, cy))
              in
                [unbroadcastVar (ga, sa), unbroadcastVar (gb, sb)]
              end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a, b]
    end

  fun whereOp (cond : Tensor.mask, a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("whereOp", pa, pb)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
    in
      customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          let
            val y = Tensor.where' (cond, xa, xb)
            val z = Tensor.zerosLike y
          in
            (y,
             fn g =>
               [unbroadcastTensor (Tensor.where' (cond, g, z), sa),
                unbroadcastTensor (Tensor.where' (cond, z, g), sb)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let
            val y = whereOp (cond, va, vb)
            val z = Const (Tensor.zerosLike (primal y))
          in
            (y, fn g =>
              [unbroadcastVar (whereOp (cond, g, z), sa),
               unbroadcastVar (whereOp (cond, z, g), sb)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a, b]
    end

  fun abs (a : 'a var) : 'a var =
    let
      val pa0 = primal a
    in
      if TensorDtype.isComplex (Tensor.dtypeId pa0) then
        customVjpHigherOrder {
          forward = (fn [pa] =>
            let
              val r = absComplexTensor pa
              val z = Tensor.zerosLike pa
              val isZ = Tensor.eq (pa, z)
              val safeR = Tensor.where' (isZ, Tensor.onesLike r, r)
              val unitSafe = Tensor.where' (isZ, z, Tensor.div (pa, safeR))
            in
              (r, fn g => [Tensor.mul (realEmbedTensor g, unitSafe)])
            end
            | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
          forwardVar = SOME (fn [va] =>
            let
              val r = abs va
              val pa = primal va
              val z = Tensor.zerosLike pa
              val isZ = Tensor.eq (pa, z)
              val safeR = whereOp (isZ, Const (Tensor.onesLike pa), r)
              val unitSafe = whereOp (isZ, Const z, divOp (va, safeR))
            in
              (r, fn g => [mul (realEmbedVar g, unitSafe)])
            end
            | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
        } [a]
      else
        (checkRealFloat ("abs", pa0);
         customVjpHigherOrder {
           forward = (fn [pa] =>
             let val s = Tensor.sign pa
             in (Tensor.abs pa, fn g => [Tensor.mul (g, s)]) end
             | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
           forwardVar = SOME (fn [va] =>
             let
               val y = abs va
               val s = Const (Tensor.sign (primal va))
             in
               (y, fn g => [mul (g, s)])
             end
             | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
         } [a])
    end

  fun scale (c : 'a, a : 'a var) : 'a var =
    let
      val cs = Tensor.scalar (dtype a) c
    in
      mul (Const cs, a)
    end

  fun pow (a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("pow", pa, pb)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
      val isC = TensorDtype.isComplex (Tensor.dtypeId pa)
    in
      if isC then
        customVjpHigherOrder {
          forward = (fn [xa, xb] =>
            let
              val y = Tensor.pow (xa, xb)
              val zb = Tensor.zerosLike xb
              val onesB = Tensor.onesLike xb
              val bZero = Tensor.eq (xb, zb)
              val safeB = Tensor.where' (bZero, onesB, xb)
              val daRaw = Tensor.mul (xb, Tensor.pow (xa, Tensor.sub (safeB, onesB)))
              val da = Tensor.where' (bZero, zb, daRaw)
              val za = Tensor.zerosLike xa
              val onesA = Tensor.onesLike xa
              val aZero = Tensor.eq (xa, za)
              val safeA = Tensor.where' (aZero, onesA, xa)
              val db = Tensor.where' (aZero, za, Tensor.mul (y, Tensor.ln safeA))
            in
              (y,
               fn g =>
                 [unbroadcastTensor (safeMulGrad (g, Tensor.conj da, y), sa),
                  unbroadcastTensor (safeMulGrad (g, Tensor.conj db, y), sb)])
            end
            | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
          forwardVar = SOME (fn [va, vb] =>
            let
              val y = pow (va, vb)
              val pa0 = primal va
              val pb0 = primal vb
              val zb = Tensor.zerosLike pb0
              val onesB = Tensor.onesLike pb0
              val bZero = Tensor.eq (pb0, zb)
              val za = Tensor.zerosLike pa0
              val onesA = Tensor.onesLike pa0
              val aZero = Tensor.eq (pa0, za)
            in
              (y, fn g =>
                let
                  val safeB = whereOp (bZero, Const onesB, vb)
                  val daRaw = mul (vb, pow (va, sub (safeB, Const onesB)))
                  val da = whereOp (bZero, Const zb, daRaw)
                  val safeA = whereOp (aZero, Const onesA, va)
                  val db = whereOp (aZero, Const za, mul (y, ln safeA))
                in
                  [unbroadcastVar (mul (g, conj da), sa),
                   unbroadcastVar (mul (g, conj db), sb)]
                end)
            end
            | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
        } [a, b]
      else
        customVjpHigherOrder {
          forward = (fn [xa, xb] =>
            let
              val y = Tensor.pow (xa, xb)
              val z = Tensor.zerosLike xb
              val ones = Tensor.onesLike xb
              val bZero = Tensor.eq (xb, z)
              val safeB = Tensor.where' (bZero, ones, xb)
              val daRaw = Tensor.mul (xb, Tensor.pow (xa, Tensor.sub (safeB, ones)))
              val da = Tensor.where' (bZero, z, daRaw)
              val za = Tensor.zerosLike xa
              val onesA = Tensor.onesLike xa
              val posA = Tensor.gt (xa, za)
              val safeA = Tensor.where' (posA, xa, onesA)
              val db = Tensor.where' (posA, Tensor.mul (y, Tensor.ln safeA), za)
            in
              (y,
               fn g =>
                 [unbroadcastTensor (safeMulGrad (g, da, y), sa),
                  unbroadcastTensor (safeMulGrad (g, db, y), sb)])
            end
            | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
          forwardVar = SOME (fn [va, vb] =>
            let
              val y = pow (va, vb)
              val pa0 = primal va
              val pb0 = primal vb
              val zb = Tensor.zerosLike pb0
              val onesB = Tensor.onesLike pb0
              val bZero = Tensor.eq (pb0, zb)
              val za = Tensor.zerosLike pa0
              val onesA = Tensor.onesLike pa0
              val posA = Tensor.gt (pa0, za)
            in
              (y, fn g =>
                let
                  val safeB = whereOp (bZero, Const onesB, vb)
                  val daRaw = mul (vb, pow (va, sub (safeB, Const onesB)))
                  val da = whereOp (bZero, Const zb, daRaw)
                  val safeA = whereOp (posA, va, Const onesA)
                  val db = whereOp (posA, mul (y, ln safeA), Const za)
                in
                  [unbroadcastVar (mul (g, da), sa),
                   unbroadcastVar (mul (g, db), sb)]
                end)
            end
            | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
        } [a, b]
    end

  and ln (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let val y = Tensor.ln pa
          in (y, fn g => [safeDivGrad (g, if isC then Tensor.conj pa else pa, y)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = ln va
          in (y, fn g => [divOp (g, if isC then conj va else va)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun clip {min = minOpt, max = maxOpt} (a : 'a var) : 'a var =
    let
      val pa = primal a
      val () = checkRealFloat ("clip", pa)
      val dt = Tensor.dtype pa
      val shp = Tensor.shape pa
      val mLo =
        case minOpt of
          NONE => Tensor.full TensorDtype.bool (shp, true)
        | SOME lo => Tensor.ge (pa, Tensor.scalar dt lo)
      val mHi =
        case maxOpt of
          NONE => Tensor.full TensorDtype.bool (shp, true)
        | SOME hi => Tensor.le (pa, Tensor.scalar dt hi)
      val inBounds = Tensor.logicalAnd (mLo, mHi)
      val nanP = Tensor.isNan pa
    in
      customVjpHigherOrder {
        forward = (fn [xa] =>
          let
            val y = Tensor.clip {min = minOpt, max = maxOpt} xa
            val z = Tensor.zerosLike xa
          in
            (y, fn g => [Tensor.where' (nanP, xa, Tensor.where' (inBounds, g, z))])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = clip {min = minOpt, max = maxOpt} va
            val z = Const (Tensor.zerosLike (primal va))
          in
            (y, fn g => [whereOp (nanP, Const pa, whereOp (inBounds, g, z))])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun maximum (a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("maximum", pa, pb)
      val () = checkRealFloat ("maximum", pa)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
    in
      customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          let
            val y = Tensor.maximum (xa, xb)
            val half = realScalarLike (y, 0.5)
            val z = Tensor.zerosLike y
            val eqM = Tensor.eq (xa, xb)
            val gtM = Tensor.gt (xa, xb)
            val ltM = Tensor.lt (xa, xb)
            val nanY = Tensor.isNan y
          in
            (y,
             fn g =>
               let
                 val gHalf = Tensor.mul (half, g)
                 val ga = Tensor.where' (nanY, y, Tensor.where' (eqM, gHalf, Tensor.where' (gtM, g, z)))
                 val gb = Tensor.where' (nanY, y, Tensor.where' (eqM, gHalf, Tensor.where' (ltM, g, z)))
               in
                 [unbroadcastTensor (ga, sa), unbroadcastTensor (gb, sb)]
               end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let
            val y = maximum (va, vb)
            val xa = primal va
            val xb = primal vb
            val py = primal y
            val half = Const (realScalarLike (py, 0.5))
            val z = Const (Tensor.zerosLike py)
            val eqM = Tensor.eq (xa, xb)
            val gtM = Tensor.gt (xa, xb)
            val ltM = Tensor.lt (xa, xb)
            val nanY = Tensor.isNan py
          in
            (y, fn g =>
              let
                val gHalf = mul (half, g)
                val ga = whereOp (nanY, Const py, whereOp (eqM, gHalf, whereOp (gtM, g, z)))
                val gb = whereOp (nanY, Const py, whereOp (eqM, gHalf, whereOp (ltM, g, z)))
              in
                [unbroadcastVar (ga, sa), unbroadcastVar (gb, sb)]
              end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a, b]
    end

  fun minimum (a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("minimum", pa, pb)
      val () = checkRealFloat ("minimum", pa)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
    in
      customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          let
            val y = Tensor.minimum (xa, xb)
            val half = realScalarLike (y, 0.5)
            val z = Tensor.zerosLike y
            val eqM = Tensor.eq (xa, xb)
            val ltM = Tensor.lt (xa, xb)
            val gtM = Tensor.gt (xa, xb)
            val nanY = Tensor.isNan y
          in
            (y,
             fn g =>
               let
                 val gHalf = Tensor.mul (half, g)
                 val ga = Tensor.where' (nanY, y, Tensor.where' (eqM, gHalf, Tensor.where' (ltM, g, z)))
                 val gb = Tensor.where' (nanY, y, Tensor.where' (eqM, gHalf, Tensor.where' (gtM, g, z)))
               in
                 [unbroadcastTensor (ga, sa), unbroadcastTensor (gb, sb)]
               end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let
            val y = minimum (va, vb)
            val xa = primal va
            val xb = primal vb
            val py = primal y
            val half = Const (realScalarLike (py, 0.5))
            val z = Const (Tensor.zerosLike py)
            val eqM = Tensor.eq (xa, xb)
            val ltM = Tensor.lt (xa, xb)
            val gtM = Tensor.gt (xa, xb)
            val nanY = Tensor.isNan py
          in
            (y, fn g =>
              let
                val gHalf = mul (half, g)
                val ga = whereOp (nanY, Const py, whereOp (eqM, gHalf, whereOp (ltM, g, z)))
                val gb = whereOp (nanY, Const py, whereOp (eqM, gHalf, whereOp (gtM, g, z)))
              in
                [unbroadcastVar (ga, sa), unbroadcastVar (gb, sb)]
              end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a, b]
    end

  (* ---- Complex Wirtinger Primitives ---- *)

  fun realPartC128 (z : c128) : f64 =
    customVjpHigherOrder {
      forward = (fn [pz] =>
        (Tensor.realPartC128 pz,
         fn g => [Tensor.makeComplex128 (g, Tensor.zerosLike g)])
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [vz] =>
        let val y = realPartC128 vz
        in (y, fn g => [makeComplex128 (g, Const (Tensor.zerosLike (primal g)))]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [z]

  and imagPartC128 (z : c128) : f64 =
    customVjpHigherOrder {
      forward = (fn [pz] =>
        (Tensor.imagPartC128 pz,
         fn g => [Tensor.makeComplex128 (Tensor.zerosLike g, g)])
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [vz] =>
        let val y = imagPartC128 vz
        in (y, fn g => [makeComplex128 (Const (Tensor.zerosLike (primal g)), g)]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [z]

  and makeComplex128 (re : f64, im : f64) : c128 =
    let
      val sRe = shape re
      val sIm = shape im
    in
      customVjpHigherOrder {
        forward = (fn [pre, pim] =>
          (Tensor.makeComplex128 (pre, pim),
           fn g => [unbroadcastTensor (Tensor.realPartC128 g, sRe),
                    unbroadcastTensor (Tensor.imagPartC128 g, sIm)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [vre, vim] =>
          let val y = makeComplex128 (vre, vim)
          in (y, fn g => [unbroadcastVar (realPartC128 g, sRe),
                          unbroadcastVar (imagPartC128 g, sIm)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [re, im]
    end

  fun realPartC64 (z : c64) : f32 =
    customVjpHigherOrder {
      forward = (fn [pz] =>
        (Tensor.realPartC64 pz,
         fn g => [Tensor.makeComplex64 (g, Tensor.zerosLike g)])
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [vz] =>
        let val y = realPartC64 vz
        in (y, fn g => [makeComplex64 (g, Const (Tensor.zerosLike (primal g)))]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [z]

  and imagPartC64 (z : c64) : f32 =
    customVjpHigherOrder {
      forward = (fn [pz] =>
        (Tensor.imagPartC64 pz,
         fn g => [Tensor.makeComplex64 (Tensor.zerosLike g, g)])
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [vz] =>
        let val y = imagPartC64 vz
        in (y, fn g => [makeComplex64 (Const (Tensor.zerosLike (primal g)), g)]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [z]

  and makeComplex64 (re : f32, im : f32) : c64 =
    let
      val sRe = shape re
      val sIm = shape im
    in
      customVjpHigherOrder {
        forward = (fn [pre, pim] =>
          (Tensor.makeComplex64 (pre, pim),
           fn g => [unbroadcastTensor (Tensor.realPartC64 g, sRe),
                    unbroadcastTensor (Tensor.imagPartC64 g, sIm)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [vre, vim] =>
          let val y = makeComplex64 (vre, vim)
          in (y, fn g => [unbroadcastVar (realPartC64 g, sRe),
                          unbroadcastVar (imagPartC64 g, sIm)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [re, im]
    end

  fun absSqC128 (z : c128) : f64 =
    customVjpHigherOrder {
      forward = (fn [pz] =>
        let
          val re = Tensor.realPartC128 pz
          val im = Tensor.imagPartC128 pz
          val y = Tensor.add (Tensor.mul (re, re), Tensor.mul (im, im))
          val twoZ = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = 2.0, im = 0.0}, pz)
        in
          (y, fn g => [Tensor.mul (Tensor.makeComplex128 (g, Tensor.zerosLike g), twoZ)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [vz] =>
        let
          val y = absSqC128 vz
          val two = Const (Tensor.scalar TensorDtype.c128 {re = 2.0, im = 0.0})
        in
          (y, fn g =>
            [mul (makeComplex128 (g, Const (Tensor.zerosLike (primal g))), mul (two, vz))])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [z]

  fun absC128 (z : c128) : f64 =
    customVjpHigherOrder {
      forward = (fn [pz] =>
        let
          val r = Tensor.absC128 pz
          val zZero = Tensor.eq (r, Tensor.zerosLike r)
          val safeR = Tensor.where' (zZero, Tensor.onesLike r, r)
          val unitZ = Tensor.div (pz, Tensor.makeComplex128 (safeR, Tensor.zerosLike safeR))
          val unitSafe = Tensor.where' (zZero, Tensor.zerosLike pz, unitZ)
        in
          (r, fn g => [Tensor.mul (Tensor.makeComplex128 (g, Tensor.zerosLike g), unitSafe)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [vz] =>
        let
          val r = absC128 vz
          val pr = primal r
          val zZero = Tensor.eq (pr, Tensor.zerosLike pr)
          val safeR = whereOp (zZero, Const (Tensor.onesLike pr), r)
          val safeRC = makeComplex128 (safeR, Const (Tensor.zerosLike pr))
          val unitSafe = whereOp (zZero, Const (Tensor.zerosLike (primal vz)), divOp (vz, safeRC))
        in
          (r, fn g => [mul (makeComplex128 (g, Const (Tensor.zerosLike (primal g))), unitSafe)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [z]

  fun angleC128 (z : c128) : f64 =
    customVjpHigherOrder {
      forward = (fn [pz] =>
        let
          val y = Tensor.angleC128 pz
          val zZero = Tensor.eq (pz, Tensor.zerosLike pz)
          val safeZ = Tensor.where' (zZero, Tensor.onesLike pz, pz)
          val iT = Tensor.scalar TensorDtype.c128 {re = 0.0, im = 1.0}
          val factor = Tensor.where' (zZero, Tensor.zerosLike pz, Tensor.div (iT, Tensor.conj safeZ))
        in
          (y, fn g => [Tensor.mul (Tensor.makeComplex128 (g, Tensor.zerosLike g), factor)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [vz] =>
        let
          val y = angleC128 vz
          val pv = primal vz
          val zZero = Tensor.eq (pv, Tensor.zerosLike pv)
          val safeZ = whereOp (zZero, Const (Tensor.onesLike pv), vz)
          val iC = Const (Tensor.scalar TensorDtype.c128 {re = 0.0, im = 1.0})
          val factor = whereOp (zZero, Const (Tensor.zerosLike pv), divOp (iC, conj safeZ))
        in
          (y, fn g => [mul (makeComplex128 (g, Const (Tensor.zerosLike (primal g))), factor)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [z]

  fun absSqC64 (z : c64) : f32 =
    let
      val r32 = Real32.fromLarge IEEEReal.TO_NEAREST
      val two64 : TensorDtype.complex64 = {re = r32 2.0, im = r32 0.0}
    in
      customVjpHigherOrder {
        forward = (fn [pz] =>
          let
            val re = Tensor.realPartC64 pz
            val im = Tensor.imagPartC64 pz
            val y = Tensor.add (Tensor.mul (re, re), Tensor.mul (im, im))
            val twoZ = Tensor.mul (Tensor.scalar TensorDtype.c64 two64, pz)
          in
            (y, fn g => [Tensor.mul (Tensor.makeComplex64 (g, Tensor.zerosLike g), twoZ)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [vz] =>
          let
            val y = absSqC64 vz
            val two = Const (Tensor.scalar TensorDtype.c64 two64)
          in
            (y, fn g =>
              [mul (makeComplex64 (g, Const (Tensor.zerosLike (primal g))), mul (two, vz))])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [z]
    end

  fun absC64 (z : c64) : f32 =
    customVjpHigherOrder {
      forward = (fn [pz] =>
        let
          val r = Tensor.absC64 pz
          val zZero = Tensor.eq (r, Tensor.zerosLike r)
          val safeR = Tensor.where' (zZero, Tensor.onesLike r, r)
          val unitZ = Tensor.div (pz, Tensor.makeComplex64 (safeR, Tensor.zerosLike safeR))
          val unitSafe = Tensor.where' (zZero, Tensor.zerosLike pz, unitZ)
        in
          (r, fn g => [Tensor.mul (Tensor.makeComplex64 (g, Tensor.zerosLike g), unitSafe)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [vz] =>
        let
          val r = absC64 vz
          val pr = primal r
          val zZero = Tensor.eq (pr, Tensor.zerosLike pr)
          val safeR = whereOp (zZero, Const (Tensor.onesLike pr), r)
          val safeRC = makeComplex64 (safeR, Const (Tensor.zerosLike pr))
          val unitSafe = whereOp (zZero, Const (Tensor.zerosLike (primal vz)), divOp (vz, safeRC))
        in
          (r, fn g => [mul (makeComplex64 (g, Const (Tensor.zerosLike (primal g))), unitSafe)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [z]

  fun angleC64 (z : c64) : f32 =
    let
      val r32 = Real32.fromLarge IEEEReal.TO_NEAREST
      val i64Val : TensorDtype.complex64 = {re = r32 0.0, im = r32 1.0}
    in
      customVjpHigherOrder {
        forward = (fn [pz] =>
          let
            val y = Tensor.angleC64 pz
            val zZero = Tensor.eq (pz, Tensor.zerosLike pz)
            val safeZ = Tensor.where' (zZero, Tensor.onesLike pz, pz)
            val iT = Tensor.scalar TensorDtype.c64 i64Val
            val factor = Tensor.where' (zZero, Tensor.zerosLike pz, Tensor.div (iT, Tensor.conj safeZ))
          in
            (y, fn g => [Tensor.mul (Tensor.makeComplex64 (g, Tensor.zerosLike g), factor)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [vz] =>
          let
            val y = angleC64 vz
            val pv = primal vz
            val zZero = Tensor.eq (pv, Tensor.zerosLike pv)
            val safeZ = whereOp (zZero, Const (Tensor.onesLike pv), vz)
            val iC = Const (Tensor.scalar TensorDtype.c64 i64Val)
            val factor = whereOp (zZero, Const (Tensor.zerosLike pv), divOp (iC, conj safeZ))
          in
            (y, fn g => [mul (makeComplex64 (g, Const (Tensor.zerosLike (primal g))), factor)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [z]
    end

  (* ---- Elementary Transcendentals & Activations ---- *)

  fun exp (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let val y = Tensor.exp pa
          in (y, fn g => [safeMulGrad (g, if isC then Tensor.conj y else y, y)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = exp va
          in (y, fn g => [mul (g, if isC then conj y else y)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun expm1 (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let val y = Tensor.expm1 pa
          in (y, fn g => [safeMulGrad (g, if isC then Tensor.conj (Tensor.exp pa) else Tensor.exp pa, y)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = expm1 va
          in (y, fn g => [mul (g, if isC then conj (exp va) else exp va)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun log1p (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.log1p pa
            val denom = Tensor.add (Tensor.onesLike pa, pa)
          in (y, fn g => [safeDivGrad (g, if isC then Tensor.conj denom else denom, y)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = log1p va
            val ones = Const (Tensor.onesLike (primal va))
            val denom = add (ones, va)
          in (y, fn g => [divOp (g, if isC then conj denom else denom)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun sqrt (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.sqrt pa
            val two = realScalarLike (y, 2.0)
            val denom = Tensor.mul (two, y)
          in (y, fn g => [safeDivGrad (g, if isC then Tensor.conj denom else denom, y)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = sqrt va
            val two = Const (realScalarLike (primal y, 2.0))
            val denom = mul (two, y)
          in (y, fn g => [divOp (g, if isC then conj denom else denom)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun sin (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.sin pa, fn g => [Tensor.mul (g, if isC then Tensor.conj (Tensor.cos pa) else Tensor.cos pa)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = sin va
          in (y, fn g => [mul (g, if isC then conj (cos va) else cos va)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  and cos (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.cos pa, fn g => [Tensor.neg (Tensor.mul (g, if isC then Tensor.conj (Tensor.sin pa) else Tensor.sin pa))])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = cos va
          in (y, fn g => [neg (mul (g, if isC then conj (sin va) else sin va))]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun tan (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.tan pa
            val c = Tensor.cos pa
            val c2 = Tensor.mul (c, c)
          in (y, fn g => [safeDivGrad (g, if isC then Tensor.conj c2 else c2, y)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = tan va
            val c = cos va
            val c2 = mul (c, c)
          in (y, fn g => [divOp (g, if isC then conj c2 else c2)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun tanh (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.tanh pa
            val ones = Tensor.onesLike y
            val d =
              if isC then Tensor.conj (Tensor.sub (ones, Tensor.mul (y, y)))
              else
                let
                  val negTwo = realScalarLike (pa, ~2.0)
                  val four = realScalarLike (pa, 4.0)
                  val e = Tensor.exp (Tensor.mul (negTwo, Tensor.abs pa))
                  val denom = Tensor.add (ones, e)
                in
                  Tensor.div (Tensor.mul (four, e), Tensor.mul (denom, denom))
                end
          in (y, fn g => [Tensor.mul (g, d)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = tanh va
            val pa = primal va
            val ones = Const (Tensor.onesLike pa)
            val d =
              if isC then conj (sub (ones, mul (y, y)))
              else
                let
                  val z = Tensor.zerosLike pa
                  val nonNeg = Tensor.ge (pa, z)
                  val negAbs = whereOp (nonNeg, neg va, va)
                  val two = Const (realScalarLike (pa, 2.0))
                  val four = Const (realScalarLike (pa, 4.0))
                  val e = exp (mul (two, negAbs))
                  val denom = add (ones, e)
                in
                  divOp (mul (four, e), mul (denom, denom))
                end
          in (y, fn g => [mul (g, d)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun sinh (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let val y = Tensor.sinh pa
          in (y, fn g => [safeMulGrad (g, if isC then Tensor.conj (Tensor.cosh pa) else Tensor.cosh pa, y)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = sinh va
          in (y, fn g => [mul (g, if isC then conj (cosh va) else cosh va)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  and cosh (a : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let val y = Tensor.cosh pa
          in (y, fn g => [safeMulGrad (g, if isC then Tensor.conj (Tensor.sinh pa) else Tensor.sinh pa, y)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = cosh va
          in (y, fn g => [mul (g, if isC then conj (sinh va) else sinh va)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun erf (a : 'a var) : 'a var =
    let val () = checkRealFloat ("erf", primal a)
    in
      customVjpHigherOrder {
      forward = (fn [pa] =>
        let
          val y = mapRealUnary Special.erf pa
          val c = realScalarLike (pa, twoOverSqrtPi)
          val d = Tensor.mul (c, Tensor.exp (Tensor.neg (Tensor.mul (pa, pa))))
        in
          (y, fn g => [Tensor.mul (g, d)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let
          val y = erf va
          val c = Const (realScalarLike (primal va, twoOverSqrtPi))
        in
          (y, fn g => [mul (g, mul (c, exp (neg (mul (va, va)))))])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]
    end

  fun erfc (a : 'a var) : 'a var =
    let val () = checkRealFloat ("erfc", primal a)
    in
      customVjpHigherOrder {
      forward = (fn [pa] =>
        let
          val y = mapRealUnary Special.erfc pa
          val c = realScalarLike (pa, ~twoOverSqrtPi)
          val d = Tensor.mul (c, Tensor.exp (Tensor.neg (Tensor.mul (pa, pa))))
        in
          (y, fn g => [Tensor.mul (g, d)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let
          val y = erfc va
          val c = Const (realScalarLike (primal va, ~twoOverSqrtPi))
        in
          (y, fn g => [mul (g, mul (c, exp (neg (mul (va, va)))))])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]
    end

  fun polygammaVar (n : int) (a : 'a var) : 'a var =
    customVjpHigherOrder {
      forward = (fn [pa] =>
        let
          val y = mapRealUnary (fn x => Special.polygamma (n, x)) pa
          val d = mapRealUnary (fn x => Special.polygamma (n + 1, x)) pa
        in
          (y, fn g => [safeMulGrad (g, d, y)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val y = polygammaVar n va
        in (y, fn g => [mul (g, polygammaVar (n + 1) va)]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun digamma (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("digamma", primal a)
    in
      polygammaVar 0 a
    end

  fun lgamma (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("lgamma", primal a)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = mapRealUnary Special.lgamma pa
            val d = mapRealUnary Special.digamma pa
          in
            (y, fn g => [safeMulGrad (g, d, y)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = lgamma va
          in (y, fn g => [mul (g, digamma va)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun lbeta (a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkRealFloat ("lbeta", pa)
      val () = checkSameDtype ("lbeta", pa, pb)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
      val outShp = Tensor.broadcastShapes (sa, sb)
    in
      customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          let
            val ba = Tensor.broadcastTo (xa, outShp)
            val bb = Tensor.broadcastTo (xb, outShp)
            val dt = Tensor.dtype ba
            val y =
              if Tensor.dtypeId ba = TensorDtype.F64 then
                let
                  val va = Tensor.toRealVector (Tensor.cast TensorDtype.f64 ba)
                  val vb = Tensor.toRealVector (Tensor.cast TensorDtype.f64 bb)
                  val n = RealVector.length va
                  val out = RealVector.tabulate (n, fn i =>
                    Special.lbeta (RealVector.sub (va, i), RealVector.sub (vb, i)))
                in
                  Tensor.cast dt (Tensor.fromRealVector (outShp, out))
                end
              else
                Tensor.cast dt (Tensor.map2 TensorDtype.f64 Special.lbeta
                  (Tensor.cast TensorDtype.f64 ba, Tensor.cast TensorDtype.f64 bb))
            val dab = mapRealUnary Special.digamma (Tensor.add (ba, bb))
            val da = Tensor.sub (mapRealUnary Special.digamma ba, dab)
            val db = Tensor.sub (mapRealUnary Special.digamma bb, dab)
          in
            (y,
             fn g =>
               [unbroadcastTensor (safeMulGrad (g, da, y), sa),
                unbroadcastTensor (safeMulGrad (g, db, y), sb)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let
            val y = lbeta (va, vb)
            val dab = digamma (add (va, vb))
            val da = sub (digamma va, dab)
            val db = sub (digamma vb, dab)
          in
            (y, fn g =>
              [unbroadcastVar (mul (g, da), sa),
               unbroadcastVar (mul (g, db), sb)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a, b]
    end

  fun logit (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("logit", primal a)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = mapRealUnary Special.logit pa
            val ones = Tensor.onesLike pa
            val denom = Tensor.mul (pa, Tensor.sub (ones, pa))
          in
            (y, fn g => [safeDivGrad (g, denom, y)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = logit va
            val ones = Const (Tensor.onesLike (primal va))
          in
            (y, fn g => [divOp (g, mul (va, sub (ones, va)))])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun logNdtrDerivReal (x : real) : real =
    if Real.isNan x then x
    else if x < ~10.0 then sqrtTwoOverPi / Special.erfcx (~x * invSqrt2)
    else if x > 38.0 then 0.0
    else Math.exp (~halfLnTwoPi - 0.5 * x * x - Special.logNdtr x)

  fun logNdtrDerivVar (a : 'a var) : 'a var =
    customVjpHigherOrder {
      forward = (fn [pa] =>
        let
          val r = mapRealUnary logNdtrDerivReal pa
          val d = Tensor.neg (Tensor.mul (r, Tensor.add (pa, r)))
        in
          (r, fn g => [safeMulGrad (g, d, r)])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val r = logNdtrDerivVar va
        in (r, fn g => [mul (g, neg (mul (r, add (va, r))))]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun logNdtr (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("logNdtr", primal a)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = mapRealUnary Special.logNdtr pa
            val d = mapRealUnary logNdtrDerivReal pa
          in
            (y, fn g => [safeMulGrad (g, d, y)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = logNdtr va
          in (y, fn g => [mul (g, logNdtrDerivVar va)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun sigmoidAndDerivTensor (pa : 'a Tensor.t) : 'a Tensor.t * 'a Tensor.t =
    if Tensor.dtypeId pa = TensorDtype.F64 then
      let
        val dt = Tensor.dtype pa
        val v = Tensor.toRealVector (Tensor.cast TensorDtype.f64 pa)
        val n = RealVector.length v
        val sArr = RealArray.array (n, 0.0)
        val dArr = RealArray.array (n, 0.0)
        fun loop i =
          if i >= n then ()
          else
            let
              val x = RealVector.sub (v, i)
              val s = sigmoidReal x
              val ds = s * sigmoidReal (~x)
            in
              RealArray.update (sArr, i, s);
              RealArray.update (dArr, i, ds);
              loop (i + 1)
            end
        val () = loop 0
        val shp = Tensor.shape pa
      in
        (Tensor.cast dt (Tensor.fromRealVector (shp, RealArray.vector sArr)),
         Tensor.cast dt (Tensor.fromRealVector (shp, RealArray.vector dArr)))
      end
    else
      let
        val z = Tensor.zerosLike pa
        val ones = Tensor.onesLike pa
        val pos = Tensor.ge (pa, z)
        val expNeg = Tensor.exp (Tensor.neg (Tensor.abs pa))
        val denom = Tensor.add (ones, expNeg)
        val s = Tensor.where' (pos, Tensor.div (ones, denom), Tensor.div (expNeg, denom))
        val ds = Tensor.div (expNeg, Tensor.mul (denom, denom))
      in
        (s, ds)
      end

  fun sigmoidTensor (pa : 'a Tensor.t) : 'a Tensor.t =
    #1 (sigmoidAndDerivTensor pa)

  fun sigmoid (a : 'a var) : 'a var =
    let val () = checkRealFloat ("sigmoid", primal a)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let val (s, ds) = sigmoidAndDerivTensor pa
          in (s, fn g => [Tensor.mul (g, ds)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val s = sigmoid va
            val ds = mul (s, sigmoid (neg va))
          in (s, fn g => [mul (g, ds)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun softplus (a : 'a var) : 'a var =
    let val () = checkRealFloat ("softplus", primal a)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y =
              if Tensor.dtypeId pa = TensorDtype.F64 then mapRealUnary softplusReal pa
              else
                let val z = Tensor.zerosLike pa
                in Tensor.add (Tensor.maximum (pa, z), Tensor.log1p (Tensor.exp (Tensor.neg (Tensor.abs pa)))) end
            val s = sigmoidTensor pa
          in (y, fn g => [Tensor.mul (g, s)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = softplus va
          in (y, fn g => [mul (g, sigmoid va)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun relu (a : 'a var) : 'a var =
    let val () = checkRealFloat ("relu", primal a)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val z = Tensor.zerosLike pa
            val y = Tensor.maximum (pa, z)
            val pos = Tensor.gt (pa, z)
            val nanP = Tensor.isNan pa
          in (y, fn g => [Tensor.where' (nanP, pa, Tensor.where' (pos, g, z))]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = relu va
            val pa = primal va
            val z = Tensor.zerosLike pa
            val pos = Tensor.gt (pa, z)
            val nanP = Tensor.isNan pa
          in (y, fn g => [whereOp (nanP, Const pa, whereOp (pos, g, Const z))]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun gelu (a : 'a var) : 'a var =
    let val () = checkRealFloat ("gelu", primal a)
    in
      customVjpHigherOrder {
      forward = (fn [pa] =>
        if Tensor.dtypeId pa = TensorDtype.F64 then
          let
            val dt = Tensor.dtype pa
            val v = Tensor.toRealVector (Tensor.cast TensorDtype.f64 pa)
            val n = RealVector.length v
            val yArr = RealArray.array (n, 0.0)
            val dArr = RealArray.array (n, 0.0)
            fun loop i =
              if i >= n then ()
              else
                let
                  val x = RealVector.sub (v, i)
                  val cdf = 0.5 * Special.erfc (~x * invSqrt2)
                  val pdf = invSqrt2Pi * Math.exp (~0.5 * x * x)
                in
                  RealArray.update (yArr, i, x * cdf);
                  RealArray.update (dArr, i, cdf + x * pdf);
                  loop (i + 1)
                end
            val () = loop 0
            val shp = Tensor.shape pa
            val y = Tensor.cast dt (Tensor.fromRealVector (shp, RealArray.vector yArr))
            val d = Tensor.cast dt (Tensor.fromRealVector (shp, RealArray.vector dArr))
          in
            (y, fn g => [Tensor.mul (g, d)])
          end
        else
          let
            val half = realScalarLike (pa, 0.5)
            val s1 = realScalarLike (pa, invSqrt2)
            val s2 = realScalarLike (pa, invSqrt2Pi)
            val cdf = Tensor.mul (half, mapRealUnary Special.erfc (Tensor.mul (Tensor.neg pa, s1)))
            val pdf = Tensor.mul (s2, Tensor.exp (Tensor.mul (Tensor.neg half, Tensor.mul (pa, pa))))
            val y = Tensor.mul (pa, cdf)
            val d = Tensor.add (cdf, Tensor.mul (pa, pdf))
          in
            (y, fn g => [Tensor.mul (g, d)])
          end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let
          val pa = primal va
          val half = Const (realScalarLike (pa, 0.5))
          val s1 = Const (realScalarLike (pa, invSqrt2))
          val s2 = Const (realScalarLike (pa, invSqrt2Pi))
          val cdf = mul (half, erfc (mul (neg va, s1)))
          val pdf = mul (s2, exp (mul (neg half, mul (va, va))))
          val y = mul (va, cdf)
        in
          (y, fn g => [mul (g, add (cdf, mul (va, pdf)))])
        end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]
    end

  fun silu (a : 'a var) : 'a var =
    let val () = checkRealFloat ("silu", primal a)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val (s, ds) = sigmoidAndDerivTensor pa
            val y = Tensor.mul (pa, s)
            val d = Tensor.add (s, Tensor.mul (pa, ds))
          in (y, fn g => [Tensor.mul (g, d)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val s = sigmoid va
            val ds = mul (s, sigmoid (neg va))
            val y = mul (va, s)
            val d = add (s, mul (va, ds))
          in (y, fn g => [mul (g, d)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun logsumexp {axes, keepdims} (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("logsumexp", primal a)
      val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.logsumexp {axes = axes, keepdims = keepdims} pa
            val yk = restoreReducedTensor (sa, axes, keepdims, y)
            val w = Tensor.exp (Tensor.sub (pa, yk))
          in
            (y, fn g =>
              let val gk = restoreReducedTensor (sa, axes, keepdims, g)
              in [Tensor.mul (gk, w)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = logsumexp {axes = axes, keepdims = keepdims} va
            val yk = if keepdims then y else reshape (y, restoreReducedShape (sa, axes, false))
            val w = exp (sub (va, yk))
          in
            (y, fn g =>
              let val gk = if keepdims then g else reshape (g, restoreReducedShape (sa, axes, false))
              in [mul (gk, w)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun softmax {axis} (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("softmax", primal a)
      val rk = rank a
      val ax = if axis < 0 then rk + axis else axis
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let val s = Tensor.softmax {axis = axis} pa
          in
            (s, fn g =>
              let
                val gs = Tensor.mul (g, s)
                val dot = Tensor.sum {axes = SOME [ax], keepdims = true} gs
              in
                [Tensor.mul (s, Tensor.sub (g, dot))]
              end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val s = softmax {axis = axis} va
          in
            (s, fn g =>
              let val dot = sum {axes = SOME [ax], keepdims = true} (mul (g, s))
              in [mul (s, sub (g, dot))] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun logSoftmax {axis} (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("logSoftmax", primal a)
      val rk = rank a
      val ax = if axis < 0 then rk + axis else axis
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.logSoftmax {axis = axis} pa
            val p = Tensor.exp y
          in
            (y, fn g =>
              let val sumG = Tensor.sum {axes = SOME [ax], keepdims = true} g
              in [Tensor.sub (g, Tensor.mul (p, sumG))] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = logSoftmax {axis = axis} va
            val p = exp y
          in
            (y, fn g =>
              let val sumG = sum {axes = SOME [ax], keepdims = true} g
              in [sub (g, mul (p, sumG))] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  (* ---- Reductions ---- *)

  fun mean {axes, keepdims} (a : 'a var) : 'a var =
    let
      val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.mean {axes = axes, keepdims = keepdims} pa
            val nOut = Tensor.size y
            val nIn = Tensor.size pa
            val count = if nOut = 0 then 1.0 else Real.fromInt (nIn div nOut)
            val invN = realScalarLike (pa, 1.0 / count)
          in
            (y, fn g =>
              let val gk = restoreReducedTensor (sa, axes, keepdims, g)
              in [Tensor.mul (Tensor.broadcastTo (gk, sa), invN)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = mean {axes = axes, keepdims = keepdims} va
            val nOut = size y
            val nIn = size va
            val count = if nOut = 0 then 1.0 else Real.fromInt (nIn div nOut)
            val invN = Const (realScalarLike (primal va, 1.0 / count))
          in
            (y, fn g =>
              let val gk = if keepdims then g else reshape (g, restoreReducedShape (sa, axes, false))
              in [mul (broadcastTo (gk, sa), invN)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun variance {axes, keepdims, ddof} (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("variance", primal a)
      val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.variance {axes = axes, keepdims = keepdims, ddof = ddof} pa
            val nOut = Tensor.size y
            val nIn = Tensor.size pa
            val nSlice = if nOut = 0 then 0 else nIn div nOut
            val denom = Real.fromInt (nSlice - ddof)
            val scaleT = realScalarLike (pa, 2.0 / denom)
            val mu = Tensor.mean {axes = axes, keepdims = true} pa
          in
            (y, fn g =>
              let val gk = restoreReducedTensor (sa, axes, keepdims, g)
              in [Tensor.mul (Tensor.mul (scaleT, Tensor.sub (pa, mu)), gk)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = variance {axes = axes, keepdims = keepdims, ddof = ddof} va
            val nOut = size y
            val nIn = size va
            val nSlice = if nOut = 0 then 0 else nIn div nOut
            val denom = Real.fromInt (nSlice - ddof)
            val scaleV = Const (realScalarLike (primal va, 2.0 / denom))
            val mu = mean {axes = axes, keepdims = true} va
          in
            (y, fn g =>
              let val gk = if keepdims then g else reshape (g, restoreReducedShape (sa, axes, false))
              in [mul (mul (scaleV, sub (va, mu)), gk)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun std {axes, keepdims, ddof} (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("std", primal a)
      val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.std {axes = axes, keepdims = keepdims, ddof = ddof} pa
            val nOut = Tensor.size y
            val nIn = Tensor.size pa
            val nSlice = if nOut = 0 then 0 else nIn div nOut
            val denom = Real.fromInt (nSlice - ddof)
            val denomT = realScalarLike (pa, denom)
            val mu = Tensor.mean {axes = axes, keepdims = true} pa
            val yk = Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, y), sa)
            val z = Tensor.zerosLike yk
            val ones = Tensor.onesLike yk
            val isZero = Tensor.eq (yk, z)
            val safeYk = Tensor.where' (isZero, ones, yk)
          in
            (y, fn g =>
              let
                val gk = restoreReducedTensor (sa, axes, keepdims, g)
                val num = Tensor.mul (Tensor.sub (pa, mu), gk)
              in
                [Tensor.where' (isZero, z, Tensor.div (num, Tensor.mul (denomT, safeYk)))]
              end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = std {axes = axes, keepdims = keepdims, ddof = ddof} va
            val nOut = size y
            val nIn = size va
            val nSlice = if nOut = 0 then 0 else nIn div nOut
            val denom = Real.fromInt (nSlice - ddof)
            val denomV = Const (realScalarLike (primal va, denom))
            val mu = mean {axes = axes, keepdims = true} va
            val yk = broadcastTo (if keepdims then y else reshape (y, restoreReducedShape (sa, axes, false)), sa)
            val z = Tensor.zerosLike (primal va)
            val ones = Tensor.onesLike (primal va)
            val isZero = Tensor.eq (primal yk, z)
            val safeYk = whereOp (isZero, Const ones, yk)
          in
            (y, fn g =>
              let
                val gk = if keepdims then g else reshape (g, restoreReducedShape (sa, axes, false))
                val num = mul (sub (va, mu), gk)
              in
                [whereOp (isZero, Const z, divOp (num, mul (denomV, safeYk)))]
              end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun norm {kind, axes, keepdims} (a : 'a var) : 'a var =
    let
      val pa0 = primal a
      val () = checkDiff ("norm", pa0)
      val sa = shape a
      val dt = dtype a
      val isC = TensorDtype.isComplex (Tensor.dtypeId pa0)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.cast dt (Tensor.norm {kind = kind, axes = axes, keepdims = keepdims} pa)
            val yk = Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, y), sa)
            val z = Tensor.zerosLike pa
            val ones = Tensor.onesLike pa
            val isZero = Tensor.eq (yk, z)
            val safeYk = Tensor.where' (isZero, ones, yk)
            val absPa = if isC then absComplexTensor pa else Tensor.abs pa
            val isZeroEl = Tensor.eq (absPa, z)
            val safeAbs = Tensor.where' (isZeroEl, ones, absPa)
            val unitPa =
              if isC then Tensor.where' (isZeroEl, z, Tensor.div (pa, safeAbs))
              else Tensor.sign pa
            fun tieAbsMask () =
              let
                val eqM = Tensor.eq (absPa, yk)
                val mF = Tensor.where' (eqM, ones, z)
                val cnt = Tensor.broadcastTo (Tensor.sum {axes = axes, keepdims = true} mF, sa)
              in
                (mF, cnt)
              end
          in
            (y, fn g =>
              let
                val gkRaw = Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, g), sa)
                val gk = if isC then realEmbedTensor gkRaw else gkRaw
              in
                case kind of
                  Tensor.NormL1 => [Tensor.mul (gk, unitPa)]
                | Tensor.NormInf =>
                    let val (mF, cnt) = tieAbsMask ()
                    in [Tensor.div (Tensor.mul (Tensor.mul (gk, unitPa), mF), cnt)] end
                | Tensor.NormNegInf =>
                    let val (mF, cnt) = tieAbsMask ()
                    in [Tensor.div (Tensor.mul (Tensor.mul (gk, unitPa), mF), cnt)] end
                | Tensor.NormLp p =>
                    if Real.== (p, 0.0) then [z]
                    else if Real.== (p, 1.0) then [Tensor.mul (gk, unitPa)]
                    else if not (Real.isFinite p) then
                      let val (mF, cnt) = tieAbsMask ()
                      in [Tensor.div (Tensor.mul (Tensor.mul (gk, unitPa), mF), cnt)] end
                    else
                      let
                        val pM1 = realScalarLike (pa, p - 1.0)
                        val ratio = Tensor.div (absPa, safeYk)
                        val safeRatio = Tensor.where' (isZeroEl, ones, ratio)
                        val gradRaw = Tensor.where' (isZeroEl, z,
                          Tensor.mul (gk, Tensor.mul (unitPa, Tensor.pow (safeRatio, pM1))))
                      in
                        [Tensor.where' (isZero, z, gradRaw)]
                      end
                | _ =>
                    [Tensor.where' (isZero, z, Tensor.div (Tensor.mul (gk, pa), safeYk))]
              end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val y = norm {kind = kind, axes = axes, keepdims = keepdims} va
            val yk = broadcastTo (if keepdims then y else reshape (y, restoreReducedShape (sa, axes, false)), sa)
            val pa = primal va
            val z = Tensor.zerosLike pa
            val ones = Tensor.onesLike pa
            val isZero = Tensor.eq (primal yk, z)
            val safeYk = whereOp (isZero, Const ones, yk)
            val absPa = if isC then absComplexTensor pa else Tensor.abs pa
            val isZeroEl = Tensor.eq (absPa, z)
            val absVa = abs va
            val safeAbsVar = whereOp (isZeroEl, Const ones, absVa)
            val unitVa =
              if isC then whereOp (isZeroEl, Const z, divOp (va, safeAbsVar))
              else Const (Tensor.sign pa)
          in
            (y, fn g =>
              let
                val gkRaw = broadcastTo (if keepdims then g else reshape (g, restoreReducedShape (sa, axes, false)), sa)
                val gk = if isC then realEmbedVar gkRaw else gkRaw
                fun tieAbsMaskVar () =
                  let
                    val eqM = Tensor.eq (absPa, primal yk)
                    val mF = Tensor.where' (eqM, ones, z)
                    val cnt = Tensor.broadcastTo (Tensor.sum {axes = axes, keepdims = true} mF, sa)
                  in
                    [divOp (mul (mul (gk, unitVa), Const mF), Const cnt)]
                  end
              in
                case kind of
                  Tensor.NormL1 => [mul (gk, unitVa)]
                | Tensor.NormInf => tieAbsMaskVar ()
                | Tensor.NormNegInf => tieAbsMaskVar ()
                | Tensor.NormLp p =>
                    if Real.== (p, 0.0) then [Const z]
                    else if Real.== (p, 1.0) then [mul (gk, unitVa)]
                    else if not (Real.isFinite p) then tieAbsMaskVar ()
                    else
                      let
                        val pM1 = Const (realScalarLike (pa, p - 1.0))
                        val ratio = divOp (absVa, safeYk)
                        val safeRatio = whereOp (isZeroEl, Const ones, ratio)
                        val gradRaw = whereOp (isZeroEl, Const z,
                          mul (gk, mul (unitVa, pow (safeRatio, pM1))))
                      in
                        [whereOp (isZero, Const z, gradRaw)]
                      end
                | _ =>
                    [whereOp (isZero, Const z, divOp (mul (gk, va), safeYk))]
              end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun max {axes, keepdims} (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("max", primal a)
      val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.max {axes = axes, keepdims = keepdims} pa
            val yk = Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, y), sa)
            val eqM = Tensor.eq (pa, yk)
            val mF = Tensor.where' (eqM, Tensor.onesLike pa, Tensor.zerosLike pa)
            val cnt = Tensor.broadcastTo (Tensor.sum {axes = axes, keepdims = true} mF, sa)
            val weights = Tensor.div (mF, cnt)
          in
            (y, fn g =>
              let val gk = Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, g), sa)
              in [Tensor.mul (gk, weights)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val pa = primal va
            val y = max {axes = axes, keepdims = keepdims} va
            val yk = Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, primal y), sa)
            val eqM = Tensor.eq (pa, yk)
            val mF = Tensor.where' (eqM, Tensor.onesLike pa, Tensor.zerosLike pa)
            val cnt = Tensor.broadcastTo (Tensor.sum {axes = axes, keepdims = true} mF, sa)
            val weights = Const (Tensor.div (mF, cnt))
          in
            (y, fn g =>
              let val gk = broadcastTo (if keepdims then g else reshape (g, restoreReducedShape (sa, axes, false)), sa)
              in [mul (gk, weights)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun min {axes, keepdims} (a : 'a var) : 'a var =
    let
      val () = checkRealFloat ("min", primal a)
      val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          let
            val y = Tensor.min {axes = axes, keepdims = keepdims} pa
            val yk = Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, y), sa)
            val eqM = Tensor.eq (pa, yk)
            val mF = Tensor.where' (eqM, Tensor.onesLike pa, Tensor.zerosLike pa)
            val cnt = Tensor.broadcastTo (Tensor.sum {axes = axes, keepdims = true} mF, sa)
            val weights = Tensor.div (mF, cnt)
          in
            (y, fn g =>
              let val gk = Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, g), sa)
              in [Tensor.mul (gk, weights)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val pa = primal va
            val y = min {axes = axes, keepdims = keepdims} va
            val yk = Tensor.broadcastTo (restoreReducedTensor (sa, axes, keepdims, primal y), sa)
            val eqM = Tensor.eq (pa, yk)
            val mF = Tensor.where' (eqM, Tensor.onesLike pa, Tensor.zerosLike pa)
            val cnt = Tensor.broadcastTo (Tensor.sum {axes = axes, keepdims = true} mF, sa)
            val weights = Const (Tensor.div (mF, cnt))
          in
            (y, fn g =>
              let val gk = broadcastTo (if keepdims then g else reshape (g, restoreReducedShape (sa, axes, false)), sa)
              in [mul (gk, weights)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  (* ---- Views, Structural, Indexing, Casting & Conv Patch Ops ---- *)

  fun transpose (a : 'a var) : 'a var =
    customVjpHigherOrder {
      forward = (fn [pa] => (Tensor.transpose pa, fn g => [Tensor.transpose g])
                  | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val y = transpose va
        in (y, fn g => [transpose g]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun transpose2d (a : 'a var) : 'a var =
    customVjpHigherOrder {
      forward = (fn [pa] => (Tensor.transpose2d pa, fn g => [Tensor.transpose2d g])
                  | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val y = transpose2d va
        in (y, fn g => [transpose2d g]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun permute (a : 'a var, axes : int list) : 'a var =
    let
      val rk = rank a
      val () =
        if List.length axes <> rk then
          AutogradError.fail (AutogradError.InvalidArgument,
            "permute: expected " ^ Int.toString rk ^ " axes, got " ^ Int.toString (List.length axes))
        else ()
      val norm = List.map (fn ax => if ax < 0 then rk + ax else ax) axes
      val invArr = Array.array (rk, 0)
      val seen = Array.array (rk, false)
      fun fillInv (_, []) = ()
        | fillInv (pos, ax :: rest) =
            if ax < 0 orelse ax >= rk then
              AutogradError.fail (AutogradError.InvalidArgument, "permute: axis out of bounds")
            else if Array.sub (seen, ax) then
              AutogradError.fail (AutogradError.InvalidArgument, "permute: duplicate axis")
            else
              (Array.update (seen, ax, true);
               Array.update (invArr, ax, pos);
               fillInv (pos + 1, rest))
      val () = fillInv (0, norm)
      val invAxes = List.tabulate (rk, fn i => Array.sub (invArr, i))
    in
      customVjpHigherOrder {
        forward = (fn [pa] => (Tensor.permute (pa, axes), fn g => [Tensor.permute (g, invAxes)])
                    | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = permute (va, axes)
          in (y, fn g => [permute (g, invAxes)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun squeeze (a : 'a var, axesOpt : int list option) : 'a var =
    let val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] => (Tensor.squeeze (pa, axesOpt), fn g => [Tensor.reshape (g, sa)])
                    | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = squeeze (va, axesOpt)
          in (y, fn g => [reshape (g, sa)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun unsqueeze (a : 'a var, axis : int) : 'a var =
    let val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] => (Tensor.unsqueeze (pa, axis), fn g => [Tensor.reshape (g, sa)])
                    | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = unsqueeze (va, axis)
          in (y, fn g => [reshape (g, sa)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun sliceAdjointTensor (targetShape : int list, items : Tensor.slice_item list, dY : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype dY
      val m = Tensor.Mut.zeros dt targetShape
      val () =
        if Tensor.size dY = 0 then ()
        else
          let val mSlice = Tensor.Mut.sliceView (m, items)
          in Tensor.Mut.copyInto {src = dY, dst = mSlice} end
    in
      Tensor.Mut.freeze m
    end

  fun sliceAdjointVar (targetShape : int list, items : Tensor.slice_item list, dY : 'a var) : 'a var =
    customVjpHigherOrder {
      forward = (fn [gArg] =>
        (sliceAdjointTensor (targetShape, items, gArg),
         fn dx => [Tensor.slice (dx, items)])
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [gVar] =>
        let val y = sliceAdjointVar (targetShape, items, gVar)
        in (y, fn dx => [slice (dx, items)]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [dY]

  and slice (a : 'a var, items : Tensor.slice_item list) : 'a var =
    let val sa = shape a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.slice (pa, items),
           fn g => [sliceAdjointTensor (sa, items, g)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = slice (va, items)
          in (y, fn g => [sliceAdjointVar (sa, items, g)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun flip (a : 'a var, axes : int list) : 'a var =
    customVjpHigherOrder {
      forward = (fn [pa] => (Tensor.flip (pa, axes), fn g => [Tensor.flip (g, axes)])
                  | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val y = flip (va, axes)
        in (y, fn g => [flip (g, axes)]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun concat {axis} (xs : 'a var list) : 'a var =
    case xs of
      [] => AutogradError.fail (AutogradError.InvalidArgument, "concat: empty list")
    | x0 :: _ =>
        let
          val rk = rank x0
          val ax = if axis < 0 then rk + axis else axis
          val sizes = List.map (fn x => Tensor.dim (primal x, ax)) xs
        in
          customVjpHigherOrder {
            forward = fn pxs =>
              (Tensor.concat {axis = axis} pxs,
               fn g => Tensor.split {axis = axis, sizes = sizes} g),
            forwardVar = SOME (fn vxs =>
              let val y = concat {axis = axis} vxs
              in (y, fn g => split {axis = axis, sizes = sizes} g) end)
          } xs
        end

  and split {axis, sizes} (a : 'a var) : 'a var list =
    customVjpMultiHigherOrder {
      forward = (fn [pa] =>
        (Tensor.split {axis = axis, sizes = sizes} pa,
         fn gs => [Tensor.concat {axis = axis} gs])
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val ys = split {axis = axis, sizes = sizes} va
        in (ys, fn gs => [concat {axis = axis} gs]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun stack {axis} (xs : 'a var list) : 'a var =
    case xs of
      [] => AutogradError.fail (AutogradError.InvalidArgument, "stack: empty list")
    | _ =>
        let
          val k = List.length xs
          val sizes = List.tabulate (k, fn _ => 1)
          val origShp = shape (hd xs)
        in
          customVjpHigherOrder {
            forward = fn pxs =>
              (Tensor.stack {axis = axis} pxs,
               fn g =>
                 List.map (fn piece => Tensor.reshape (piece, origShp))
                   (Tensor.split {axis = axis, sizes = sizes} g)),
            forwardVar = SOME (fn vxs =>
              let val y = stack {axis = axis} vxs
              in
                (y, fn g =>
                  List.map (fn piece => reshape (piece, origShp))
                    (split {axis = axis, sizes = sizes} g))
              end)
          } xs
        end

  fun chunk {axis, chunks} (a : 'a var) : 'a var list =
    customVjpMultiHigherOrder {
      forward = (fn [pa] =>
        (Tensor.chunk {axis = axis, chunks = chunks} pa,
         fn gs => [Tensor.concat {axis = axis} gs])
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val ys = chunk {axis = axis, chunks = chunks} va
        in (ys, fn gs => [concat {axis = axis} gs]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun padConstant {widths, value} (a : 'a var) : 'a var =
    let
      val sa = shape a
      val () =
        if List.length widths <> List.length sa then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "padConstant: widths length " ^ Int.toString (List.length widths)
            ^ " does not match tensor rank " ^ Int.toString (List.length sa))
        else ()
      val sliceItems =
        ListPair.map (fn (d, (lo, _)) =>
          Tensor.Range {start = SOME lo, stop = SOME (lo + d), step = NONE}) (sa, widths)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.padConstant {widths = widths, value = value} pa,
           fn g => [Tensor.slice (g, sliceItems)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = padConstant {widths = widths, value = value} va
          in (y, fn g => [slice (g, sliceItems)]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun gather {axis} (a : 'a var, indices : Tensor.i64) : 'a var =
    let
      val sa = shape a
      val dt = dtype a
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.gather {axis = axis} (pa, indices),
           fn g =>
             [Tensor.scatterAdd {axis = axis}
                {dst = Tensor.zeros dt sa, index = indices, src = g}])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = gather {axis = axis} (va, indices)
          in
            (y, fn g =>
              [scatterAdd {axis = axis}
                 {dst = Const (Tensor.zeros dt sa), index = indices, src = g}])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  and scatterAdd {axis} {dst : 'a var, index : Tensor.i64, src : 'a var} : 'a var =
    let
      val sSrc = shape src
    in
      customVjpHigherOrder {
        forward = (fn [pDst, pSrc] =>
          (Tensor.scatterAdd {axis = axis} {dst = pDst, index = index, src = pSrc},
           fn g =>
             [g,
              unbroadcastTensor (Tensor.gather {axis = axis} (g, index), sSrc)])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [vDst, vSrc] =>
          let val y = scatterAdd {axis = axis} {dst = vDst, index = index, src = vSrc}
          in
            (y, fn g =>
              [g,
               unbroadcastVar (gather {axis = axis} (g, index), sSrc)])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [dst, src]
    end

  fun indexSelect {axis} (a : 'a var, indices : int vector) : 'a var =
    let
      val pa = primal a
      val rk = Tensor.rank pa
      val ax = if axis < 0 then rk + axis else axis
      val () =
        if ax < 0 orelse ax >= rk then
          AutogradError.fail (AutogradError.InvalidArgument, "indexSelect: axis out of bounds")
        else ()
      val m = Vector.length indices
      val sa = Tensor.shape pa
      val idxShp = List.tabulate (rk, fn i => if i = ax then m else 1)
      val outShp = List.tabulate (rk, fn i => if i = ax then m else List.nth (sa, i))
      val i64Vec = Vector.tabulate (m, fn i => Int64.fromInt (Vector.sub (indices, i)))
      val idxT = Tensor.broadcastTo (Tensor.fromVector TensorDtype.i64 (idxShp, i64Vec), outShp)
      val dt = Tensor.dtype pa
    in
      customVjpHigherOrder {
        forward = (fn [xa] =>
          (Tensor.indexSelect {axis = axis} (xa, indices),
           fn g =>
             if Tensor.size g = 0 then [Tensor.zerosLike xa]
             else [Tensor.scatterAdd {axis = axis}
                     {dst = Tensor.zeros dt sa, index = idxT, src = g}])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = indexSelect {axis = axis} (va, indices)
          in
            (y, fn g =>
              if size g = 0 then [Const (Tensor.zeros dt sa)]
              else [scatterAdd {axis = axis}
                      {dst = Const (Tensor.zeros dt sa), index = idxT, src = g}])
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  fun triu (a : 'a var, k : int) : 'a var =
    customVjpHigherOrder {
      forward = (fn [pa] => (Tensor.triu (pa, k), fn g => [Tensor.triu (g, k)])
                  | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val y = triu (va, k)
        in (y, fn g => [triu (g, k)]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun tril (a : 'a var, k : int) : 'a var =
    customVjpHigherOrder {
      forward = (fn [pa] => (Tensor.tril (pa, k), fn g => [Tensor.tril (g, k)])
                  | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
      forwardVar = SOME (fn [va] =>
        let val y = tril (va, k)
        in (y, fn g => [tril (g, k)]) end
        | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
    } [a]

  fun cast (targetDt : 'b TensorDtype.dtype) (a : 'a var) : 'b var =
    let
      val srcDt = dtype a
      val targetIsDiff = isDiffDtype (TensorDtype.id targetDt)
      fun goFwd (x : 'a var) : 'b var =
        customVjpHigherOrder {
          forward = (fn [px] => (Tensor.cast targetDt px, fn g => [Tensor.cast srcDt g])
                      | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
          forwardVar = SOME (fn [vx] => (goFwd vx, fn g => [goBwd g])
                              | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
        } [x]
      and goBwd (g : 'b var) : 'a var =
        customVjpHigherOrder {
          forward = (fn [pg] => (Tensor.cast srcDt pg, fn dx => [Tensor.cast targetDt dx])
                      | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
          forwardVar = SOME (fn [vg] => (goBwd vg, fn dx => [goFwd dx])
                              | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
        } [g]
    in
      if not targetIsDiff then Const (Tensor.cast targetDt (primal a))
      else goFwd a
    end

  fun im2col1d (params as {kernel, stride, padding, dilation}) (a : 'a var) : 'a var =
    let
      val sa = shape a
      val rk = List.length sa
      val () =
        if rk <> 2 andalso rk <> 3 then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "im2col1d expects 2-D [C,L] or 3-D [N,C,L], got rank " ^ Int.toString rk)
        else ()
      val outLen = List.nth (sa, rk - 1)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.im2col1d params pa,
           fn g => [Tensor.col2im1d {outputLen = outLen, kernel = kernel, stride = stride,
                                       padding = padding, dilation = dilation} g])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = im2col1d params va
          in (y, fn g => [col2im1d {outputLen = outLen, kernel = kernel, stride = stride,
                                    padding = padding, dilation = dilation} g]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  and col2im1d (params as {outputLen, kernel, stride, padding, dilation}) (col : 'a var) : 'a var =
    let
      val _ = outputLen
      val rk = rank col
      val () =
        if rk <> 2 andalso rk <> 3 then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "col2im1d expects rank 2 or 3, got rank " ^ Int.toString rk)
        else ()
    in
      customVjpHigherOrder {
        forward = (fn [pCol] =>
          (Tensor.col2im1d params pCol,
           fn g => [Tensor.im2col1d {kernel = kernel, stride = stride,
                                       padding = padding, dilation = dilation} g])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [vCol] =>
          let val y = col2im1d params vCol
          in (y, fn g => [im2col1d {kernel = kernel, stride = stride,
                                    padding = padding, dilation = dilation} g]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [col]
    end

  fun im2col (params as {kernel, stride, padding, dilation}) (a : 'a var) : 'a var =
    let
      val sa = shape a
      val rk = List.length sa
      val () =
        if rk <> 3 andalso rk <> 4 then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "im2col expects 3-D [C,H,W] or 4-D [N,C,H,W], got rank " ^ Int.toString rk)
        else ()
      val outH = List.nth (sa, rk - 2)
      val outW = List.nth (sa, rk - 1)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.im2col params pa,
           fn g => [Tensor.col2im {outputSize = (outH, outW), kernel = kernel, stride = stride,
                                     padding = padding, dilation = dilation} g])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = im2col params va
          in (y, fn g => [col2im {outputSize = (outH, outW), kernel = kernel, stride = stride,
                                  padding = padding, dilation = dilation} g]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  and col2im (params as {outputSize, kernel, stride, padding, dilation}) (col : 'a var) : 'a var =
    let
      val _ = outputSize
      val rk = rank col
      val () =
        if rk <> 2 andalso rk <> 3 then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "col2im expects rank 2 or 3, got rank " ^ Int.toString rk)
        else ()
    in
      customVjpHigherOrder {
        forward = (fn [pCol] =>
          (Tensor.col2im params pCol,
           fn g => [Tensor.im2col {kernel = kernel, stride = stride,
                                     padding = padding, dilation = dilation} g])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [vCol] =>
          let val y = col2im params vCol
          in (y, fn g => [im2col {kernel = kernel, stride = stride,
                                  padding = padding, dilation = dilation} g]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [col]
    end

  fun im2col3d (params as {kernel, stride, padding, dilation}) (a : 'a var) : 'a var =
    let
      val sa = shape a
      val rk = List.length sa
      val () =
        if rk <> 4 andalso rk <> 5 then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "im2col3d expects 4-D [C,D,H,W] or 5-D [N,C,D,H,W], got rank " ^ Int.toString rk)
        else ()
      val outD = List.nth (sa, rk - 3)
      val outH = List.nth (sa, rk - 2)
      val outW = List.nth (sa, rk - 1)
    in
      customVjpHigherOrder {
        forward = (fn [pa] =>
          (Tensor.im2col3d params pa,
           fn g => [Tensor.col2im3d {outputSize = (outD, outH, outW), kernel = kernel, stride = stride,
                                       padding = padding, dilation = dilation} g])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va] =>
          let val y = im2col3d params va
          in (y, fn g => [col2im3d {outputSize = (outD, outH, outW), kernel = kernel, stride = stride,
                                    padding = padding, dilation = dilation} g]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a]
    end

  and col2im3d (params as {outputSize, kernel, stride, padding, dilation}) (col : 'a var) : 'a var =
    let
      val _ = outputSize
      val rk = rank col
      val () =
        if rk <> 2 andalso rk <> 3 then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "col2im3d expects rank 2 or 3, got rank " ^ Int.toString rk)
        else ()
    in
      customVjpHigherOrder {
        forward = (fn [pCol] =>
          (Tensor.col2im3d params pCol,
           fn g => [Tensor.im2col3d {kernel = kernel, stride = stride,
                                       padding = padding, dilation = dilation} g])
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [vCol] =>
          let val y = col2im3d params vCol
          in (y, fn g => [im2col3d {kernel = kernel, stride = stride,
                                    padding = padding, dilation = dilation} g]) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [col]
    end

  (* ---- Linear Algebra & Tensor Contractions ---- *)

  fun matmul (a : 'a var, b : 'a var) : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("matmul", pa, pb)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
      val ra = List.length sa
      val rb = List.length sb
      val isC = TensorDtype.isComplex (Tensor.dtypeId pa)
      fun conjT x = if isC then Tensor.conj x else x
      fun conjV x = if isC then conj x else x
      fun bwdTensor (xa, xb, g) =
        if ra = 1 andalso rb = 1 then
          [Tensor.mul (g, conjT xb), Tensor.mul (g, conjT xa)]
        else if ra = 1 andalso rb >= 2 then
          let
            val xa1 = Tensor.unsqueeze (xa, 0)
            val g1 = Tensor.unsqueeze (g, ~2)
            val da1 = Blas.matmul (g1, conjT (Tensor.transpose2d xb))
            val da = unbroadcastTensor (Tensor.squeeze (da1, SOME [~2]), sa)
            val db = unbroadcastTensor (Blas.matmul (conjT (Tensor.transpose2d xa1), g1), sb)
          in [da, db] end
        else if ra >= 2 andalso rb = 1 then
          let
            val xb1 = Tensor.unsqueeze (xb, 1)
            val g1 = Tensor.unsqueeze (g, ~1)
            val da = unbroadcastTensor (Blas.matmul (g1, conjT (Tensor.transpose2d xb1)), sa)
            val db1 = Blas.matmul (conjT (Tensor.transpose2d xa), g1)
            val db = unbroadcastTensor (Tensor.squeeze (db1, SOME [~1]), sb)
          in [da, db] end
        else
          let
            val da = unbroadcastTensor (Blas.matmul (g, conjT (Tensor.transpose2d xb)), sa)
            val db = unbroadcastTensor (Blas.matmul (conjT (Tensor.transpose2d xa), g), sb)
          in [da, db] end
      fun bwdVar (va, vb, g) =
        if ra = 1 andalso rb = 1 then
          [mul (g, conjV vb), mul (g, conjV va)]
        else if ra = 1 andalso rb >= 2 then
          let
            val va1 = unsqueeze (va, 0)
            val g1 = unsqueeze (g, ~2)
            val da = unbroadcastVar (squeeze (matmul (g1, conjV (transpose2d vb)), SOME [~2]), sa)
            val db = unbroadcastVar (matmul (conjV (transpose2d va1), g1), sb)
          in [da, db] end
        else if ra >= 2 andalso rb = 1 then
          let
            val vb1 = unsqueeze (vb, 1)
            val g1 = unsqueeze (g, ~1)
            val da = unbroadcastVar (matmul (g1, conjV (transpose2d vb1)), sa)
            val db = unbroadcastVar (squeeze (matmul (conjV (transpose2d va), g1), SOME [~1]), sb)
          in [da, db] end
        else
          [unbroadcastVar (matmul (g, conjV (transpose2d vb)), sa),
           unbroadcastVar (matmul (conjV (transpose2d va), g), sb)]
    in
      customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          (Blas.matmul (xa, xb), fn g => bwdTensor (xa, xb, g))
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let val y = matmul (va, vb)
          in (y, fn g => bwdVar (va, vb, g)) end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a, b]
    end

  fun bmm (a : 'a var, b : 'a var) : 'a var =
    let val isC = TensorDtype.isComplex (Tensor.dtypeId (primal a))
    in
      customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          (Blas.bmm (xa, xb),
           fn g =>
             let
               val xbH = if isC then Tensor.conj (Tensor.transpose2d xb) else Tensor.transpose2d xb
               val xaH = if isC then Tensor.conj (Tensor.transpose2d xa) else Tensor.transpose2d xa
             in [Blas.bmm (g, xbH), Blas.bmm (xaH, g)] end)
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let val y = bmm (va, vb)
          in
            (y, fn g =>
              let
                val vbH = if isC then conj (transpose2d vb) else transpose2d vb
                val vaH = if isC then conj (transpose2d va) else transpose2d va
              in [bmm (g, vbH), bmm (vaH, g)] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
      } [a, b]
    end

  fun gemm {transA : Blas.trans, transB : Blas.trans, alpha : 'a,
            a : 'a var, b : 'a var, beta : 'a, c : 'a var option} : 'a var =
    let
      val pa = primal a
      val pb = primal b
      val () = checkSameDtype ("gemm", pa, pb)
      val dt = Tensor.dtype pa
      val isC = TensorDtype.isComplex (TensorDtype.id dt)
      val zeroVal = scalarOf (dt, 0.0)
      val conjAlpha = if isC then conjScalar (dt, alpha) else alpha
      val conjBeta = if isC then conjScalar (dt, beta) else beta
      fun conjT x = if isC then Tensor.conj x else x
      fun conjV x = if isC then conj x else x
      fun bwdABTensor (xa, xb, g) =
        let
          val da =
            case transA of
              Blas.NoTrans =>
                let
                  val (tb, xb') =
                    case transB of
                      Blas.NoTrans => (Blas.ConjTrans, xb)
                    | Blas.Trans => (Blas.NoTrans, conjT xb)
                    | Blas.ConjTrans => (Blas.NoTrans, xb)
                in
                  Blas.gemm {transA = Blas.NoTrans, transB = tb,
                             alpha = conjAlpha, a = g, b = xb', beta = zeroVal, c = NONE}
                end
            | Blas.Trans =>
                let
                  val (ta, xb') =
                    case transB of
                      Blas.NoTrans => (Blas.NoTrans, conjT xb)
                    | Blas.Trans => (Blas.ConjTrans, xb)
                    | Blas.ConjTrans => (Blas.Trans, xb)
                in
                  Blas.gemm {transA = ta, transB = Blas.Trans,
                             alpha = conjAlpha, a = xb', b = g, beta = zeroVal, c = NONE}
                end
            | Blas.ConjTrans =>
                Blas.gemm {transA = transB, transB = Blas.ConjTrans,
                           alpha = alpha, a = xb, b = g, beta = zeroVal, c = NONE}
          val db =
            case transB of
              Blas.NoTrans =>
                let
                  val (ta, xa') =
                    case transA of
                      Blas.NoTrans => (Blas.ConjTrans, xa)
                    | Blas.Trans => (Blas.NoTrans, conjT xa)
                    | Blas.ConjTrans => (Blas.NoTrans, xa)
                in
                  Blas.gemm {transA = ta, transB = Blas.NoTrans,
                             alpha = conjAlpha, a = xa', b = g, beta = zeroVal, c = NONE}
                end
            | Blas.Trans =>
                let
                  val (tb, xa') =
                    case transA of
                      Blas.NoTrans => (Blas.NoTrans, conjT xa)
                    | Blas.Trans => (Blas.ConjTrans, xa)
                    | Blas.ConjTrans => (Blas.Trans, xa)
                in
                  Blas.gemm {transA = Blas.Trans, transB = tb,
                             alpha = conjAlpha, a = g, b = xa', beta = zeroVal, c = NONE}
                end
            | Blas.ConjTrans =>
                Blas.gemm {transA = Blas.ConjTrans, transB = transA,
                           alpha = alpha, a = g, b = xa, beta = zeroVal, c = NONE}
        in
          (da, db)
        end
      fun bwdABVar (va, vb, g) =
        let
          val da =
            case transA of
              Blas.NoTrans =>
                let
                  val (tb, vb') =
                    case transB of
                      Blas.NoTrans => (Blas.ConjTrans, vb)
                    | Blas.Trans => (Blas.NoTrans, conjV vb)
                    | Blas.ConjTrans => (Blas.NoTrans, vb)
                in
                  gemm {transA = Blas.NoTrans, transB = tb,
                        alpha = conjAlpha, a = g, b = vb', beta = zeroVal, c = NONE}
                end
            | Blas.Trans =>
                let
                  val (ta, vb') =
                    case transB of
                      Blas.NoTrans => (Blas.NoTrans, conjV vb)
                    | Blas.Trans => (Blas.ConjTrans, vb)
                    | Blas.ConjTrans => (Blas.Trans, vb)
                in
                  gemm {transA = ta, transB = Blas.Trans,
                        alpha = conjAlpha, a = vb', b = g, beta = zeroVal, c = NONE}
                end
            | Blas.ConjTrans =>
                gemm {transA = transB, transB = Blas.ConjTrans,
                      alpha = alpha, a = vb, b = g, beta = zeroVal, c = NONE}
          val db =
            case transB of
              Blas.NoTrans =>
                let
                  val (ta, va') =
                    case transA of
                      Blas.NoTrans => (Blas.ConjTrans, va)
                    | Blas.Trans => (Blas.NoTrans, conjV va)
                    | Blas.ConjTrans => (Blas.NoTrans, va)
                in
                  gemm {transA = ta, transB = Blas.NoTrans,
                        alpha = conjAlpha, a = va', b = g, beta = zeroVal, c = NONE}
                end
            | Blas.Trans =>
                let
                  val (tb, va') =
                    case transA of
                      Blas.NoTrans => (Blas.NoTrans, conjV va)
                    | Blas.Trans => (Blas.ConjTrans, va)
                    | Blas.ConjTrans => (Blas.Trans, va)
                in
                  gemm {transA = Blas.Trans, transB = tb,
                        alpha = conjAlpha, a = g, b = va', beta = zeroVal, c = NONE}
                end
            | Blas.ConjTrans =>
                gemm {transA = Blas.ConjTrans, transB = transA,
                      alpha = alpha, a = g, b = va, beta = zeroVal, c = NONE}
        in
          (da, db)
        end
    in
      case c of
        NONE =>
          customVjpHigherOrder {
            forward = (fn [xa, xb] =>
              (Blas.gemm {transA = transA, transB = transB, alpha = alpha,
                          a = xa, b = xb, beta = beta, c = NONE},
               fn g => let val (da, db) = bwdABTensor (xa, xb, g) in [da, db] end)
              | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
            forwardVar = SOME (fn [va, vb] =>
              let val y = gemm {transA = transA, transB = transB, alpha = alpha,
                                a = va, b = vb, beta = beta, c = NONE}
              in (y, fn g => let val (da, db) = bwdABVar (va, vb, g) in [da, db] end) end
              | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
          } [a, b]
      | SOME cv =>
          customVjpHigherOrder {
            forward = (fn [xa, xb, xc] =>
              (Blas.gemm {transA = transA, transB = transB, alpha = alpha,
                          a = xa, b = xb, beta = beta, c = SOME xc},
               fn g =>
                 let
                   val (da, db) = bwdABTensor (xa, xb, g)
                   val dc = Tensor.mul (Tensor.scalar (Tensor.dtype xc) conjBeta, g)
                 in [da, db, dc] end)
              | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
            forwardVar = SOME (fn [va, vb, vc] =>
              let
                val y = gemm {transA = transA, transB = transB, alpha = alpha,
                              a = va, b = vb, beta = beta, c = SOME vc}
                val betaC = Const (Tensor.scalar (dtype vc) conjBeta)
              in
                (y, fn g =>
                  let val (da, db) = bwdABVar (va, vb, g)
                  in [da, db, mul (betaC, g)] end)
              end
              | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
          } [a, b, cv]
    end

  (* ---- Einsum Subscript Resolution & General Adjoint ---- *)

  local
    datatype es_term = ELabel of int | EEllipsis

    fun memInt (x : int, xs : int list) : bool = List.exists (fn y => y = x) xs

    fun uniqueInts (xs : int list) : int list =
      let
        fun go ([], acc) = List.rev acc
          | go (y :: ys, acc) = if memInt (y, acc) then go (ys, acc) else go (ys, y :: acc)
      in go (xs, []) end

    fun sortInts (xs : int list) : int list =
      let
        fun merge ([], ys) = ys
          | merge (xs, []) = xs
          | merge (x :: xs', y :: ys') =
              if x <= y then x :: merge (xs', y :: ys') else y :: merge (x :: xs', ys')
        fun msort [] = []
          | msort [x] = [x]
          | msort ys =
              let val m = List.length ys div 2
              in merge (msort (List.take (ys, m)), msort (List.drop (ys, m))) end
      in msort xs end

    fun parseTerms (s : string) : es_term list * bool =
      let
        val n = String.size s
        fun loop (i, seenEll, acc) =
          if i >= n then (List.rev acc, seenEll)
          else
            let val c = String.sub (s, i)
            in
              if Char.isSpace c then loop (i + 1, seenEll, acc)
              else if c = #"." then loop (i + 3, true, EEllipsis :: acc)
              else loop (i + 1, seenEll, ELabel (Char.ord c) :: acc)
            end
      in loop (0, false, []) end

    fun splitArrow (s : string) : string * string option =
      let
        val n = String.size s
        fun find i =
          if i >= n - 1 then NONE
          else if String.sub (s, i) = #"-" andalso String.sub (s, i + 1) = #">" then SOME i
          else find (i + 1)
      in
        case find 0 of
          NONE => (s, NONE)
        | SOME idx => (String.substring (s, 0, idx), SOME (String.extract (s, idx + 2, NONE)))
      end

    fun splitCommas (s : string) : string list =
      let
        val n = String.size s
        fun go (st, i, acc) =
          if i >= n then List.rev (String.substring (s, st, i - st) :: acc)
          else if String.sub (s, i) = #"," then
            go (i + 1, i + 1, String.substring (s, st, i - st) :: acc)
          else go (st, i + 1, acc)
      in go (0, 0, []) end
  in
    fun resolveEinsumLabels (expr : string, shapes : int list list)
      : int list list * int list * (int -> int) * int list list =
      let
        val (lhsStr, rhsOpt) = splitArrow expr
        val inParsed = List.map parseTerms (splitCommas lhsStr)
        val inTerms = List.map #1 inParsed
        val hasEll = List.exists #2 inParsed
        fun ellShp (terms, shp) =
          let
            val nNonEll = List.foldl (fn (ELabel _, c) => c + 1 | (EEllipsis, c) => c) 0 terms
            val ellLen = List.length shp - nNonEll
            fun find ([], _) = []
              | find (EEllipsis :: _, pos) = List.take (List.drop (shp, pos), ellLen)
              | find (ELabel _ :: rest, pos) = find (rest, pos + 1)
          in
            if List.exists (fn EEllipsis => true | _ => false) terms then find (terms, 0)
            else []
          end
        val ellShapes = ListPair.map ellShp (inTerms, shapes)
        val ellBcast =
          if hasEll then List.foldl Tensor.broadcastShapes [] ellShapes else []
        val ellRank = List.length ellBcast
        val ellLabels = List.tabulate (ellRank, fn i => ~(i + 1))

        fun expOp (terms, shp) =
          let
            val nNonEll = List.foldl (fn (ELabel _, c) => c + 1 | (EEllipsis, c) => c) 0 terms
            val ellLen = List.length shp - nNonEll
            val padCount = ellRank - ellLen
            fun go ([], _) = ([], [])
              | go (ELabel l :: rest, s :: ss) =
                  let val (ls, ds) = go (rest, ss) in (l :: ls, s :: ds) end
              | go (EEllipsis :: rest, ss) =
                  let
                    val myDims = List.take (ss, ellLen)
                    val restShp = List.drop (ss, ellLen)
                    val (ls, ds) = go (rest, restShp)
                  in (List.drop (ellLabels, padCount) @ ls, myDims @ ds) end
              | go _ = ([], [])
          in go (terms, shp) end

        val expPairs = ListPair.map expOp (inTerms, shapes)
        val inLabels = List.map #1 expPairs
        val allOccs = List.concat (List.map (fn (ls, ds) => ListPair.zip (ls, ds)) expPairs)
        val extentMap =
          List.foldl (fn ((l, d), acc) =>
            let
              fun ins [] = [(l, d)]
                | ins ((k0, d0) :: rest) =
                    if k0 = l then (k0, if d0 = 1 then d else d0) :: rest
                    else (k0, d0) :: ins rest
            in ins acc end) [] allOccs
        fun getExt l =
          case List.find (fn (k0, _) => k0 = l) extentMap of
            SOME (_, d) => d
          | NONE => 1
        val outLabels =
          case rhsOpt of
            SOME rhsStr =>
              let
                val (oTerms, _) = parseTerms rhsStr
                fun exp [] = []
                  | exp (ELabel l :: rest) = l :: exp rest
                  | exp (EEllipsis :: rest) = ellLabels @ exp rest
              in exp oTerms end
          | NONE =>
              let
                val flatNonEll = List.concat (List.map (List.filter (fn l => l >= 0)) inLabels)
                fun cnt l = List.foldl (fn (x, c) => if x = l then c + 1 else c) 0 flatNonEll
                val free = sortInts (List.filter (fn l => cnt l = 1) (uniqueInts flatNonEll))
              in ellLabels @ free end
        val bcastShapes = List.map (List.map getExt) inLabels
      in
        (inLabels, outLabels, getExt, bcastShapes)
      end

    fun einsumOperandGrad (xs : 'a Tensor.t list, inLabelsList : int list list,
                           outLabels : int list, getExt : int -> int,
                           bcastShapes : int list list, dY : 'a Tensor.t, idx : int) : 'a Tensor.t =
      let
        val xI = List.nth (xs, idx)
        val isC = TensorDtype.isComplex (Tensor.dtypeId xI)
        val origShp = Tensor.shape xI
        val bShp = List.nth (bcastShapes, idx)
        val labelsI = List.nth (inLabelsList, idx)
        val uniqueI = uniqueInts labelsI
        fun collectOthers (_, [], [], acc) = List.rev acc
          | collectOthers (j, x :: xr, ls :: lr, acc) =
              if j = idx then collectOthers (j + 1, xr, lr, acc)
              else collectOthers (j + 1, xr, lr, ((if isC then Tensor.conj x else x), ls) :: acc)
          | collectOthers (_, _, _, acc) = List.rev acc
        val otherPairs = collectOthers (0, xs, inLabelsList, []) @ [(dY, outLabels)]
        val otherLabelSet = List.concat (List.map #2 otherPairs)
        val keptLabels = List.filter (fn l => memInt (l, otherLabelSet)) uniqueI
        val sp = Einsum.makeSpec {inputs = List.map #2 otherPairs, output = keptLabels}
        val g0 = Einsum.contract {strategy = Einsum.Greedy} (sp, List.map #1 otherPairs)
      in
        if List.length uniqueI = List.length labelsI then
          (* No repeated labels in operand idx *)
          let
            val expandedShp =
              List.map (fn l => if memInt (l, keptLabels) then getExt l else 1) labelsI
            val g1 = Tensor.reshape (g0, expandedShp)
            val g2 = Tensor.broadcastTo (g1, bShp)
          in
            unbroadcastTensor (g2, origShp)
          end
        else
          (* Diagonal / repeated label scatter onto bShp *)
          let
            val dt = Tensor.dtype xI
            val bSize = List.foldl op * 1 bShp
          in
            if bSize = 0 then Tensor.zeros dt origShp
            else
              let
                val expandedUniqueShp =
                  List.map (fn l => if memInt (l, keptLabels) then getExt l else 1) uniqueI
                val gUnique = Tensor.broadcastTo (Tensor.reshape (g0, expandedUniqueShp),
                                                List.map getExt uniqueI)
                val outM = Tensor.Mut.zeros dt bShp
                val nU = List.length uniqueI
                val uDims = Vector.fromList (List.map getExt uniqueI)
                fun findUIdx (l, k) =
                  if List.nth (uniqueI, k) = l then k else findUIdx (l, k + 1)
                val mapIdx = List.map (fn l => findUIdx (l, 0)) labelsI
                val coords = Array.array (nU, 0)
                val totalU = Tensor.size gUnique
                fun bump k =
                  if k < 0 then ()
                  else
                    let val next = Array.sub (coords, k) + 1
                    in
                      if next < Vector.sub (uDims, k) then Array.update (coords, k, next)
                      else (Array.update (coords, k, 0); bump (k - 1))
                    end
                fun loop i =
                  if i >= totalU then ()
                  else
                    let
                      val uCoords = List.tabulate (nU, fn k => Array.sub (coords, k))
                      val v = Tensor.get (gUnique, uCoords)
                      val dstCoords = List.map (fn k => Array.sub (coords, k)) mapIdx
                    in
                      Tensor.Mut.set (outM, dstCoords, v);
                      bump (nU - 1);
                      loop (i + 1)
                    end
                val () = loop 0
              in
                unbroadcastTensor (Tensor.Mut.freeze outM, origShp)
              end
          end
      end
  end

  fun diagScatterTensor (gUnique : 'a Tensor.t, dt : 'a TensorDtype.dtype,
                         bShp : int list, nU : int, uDims : int vector,
                         mapIdx : int list) : 'a Tensor.t =
    let
      val bSize = List.foldl op * 1 bShp
    in
      if bSize = 0 then Tensor.zeros dt bShp
      else
        let
          val outM = Tensor.Mut.zeros dt bShp
          val coords = Array.array (nU, 0)
          val totalU = Tensor.size gUnique
          fun bump k =
            if k < 0 then ()
            else
              let val next = Array.sub (coords, k) + 1
              in
                if next < Vector.sub (uDims, k) then Array.update (coords, k, next)
                else (Array.update (coords, k, 0); bump (k - 1))
              end
          fun loop i =
            if i >= totalU then ()
            else
              let
                val uCoords = List.tabulate (nU, fn k => Array.sub (coords, k))
                val v = Tensor.get (gUnique, uCoords)
                val dstCoords = List.map (fn k => Array.sub (coords, k)) mapIdx
              in
                Tensor.Mut.set (outM, dstCoords, v);
                bump (nU - 1);
                loop (i + 1)
              end
          val () = loop 0
        in
          Tensor.Mut.freeze outM
        end
    end

  fun einsum (expr : string, xs : 'a var list) : 'a var =
    case xs of
      [] => AutogradError.fail (AutogradError.InvalidArgument, "einsum: empty operand list")
    | x0 :: _ =>
        let
          val () = List.app (fn x => checkSameDtype ("einsum", primal x0, primal x)) xs
          val pxs = List.map primal xs
        in
          if not (!gradEnabled) then Const (Einsum.einsum (expr, pxs))
          else
            case pickTargetTape (List.map tapeOfVar xs) of
              NONE => Const (Einsum.einsum (expr, pxs))
            | SOME _ =>
                let
                  val y0 = Einsum.einsum (expr, pxs)
                  val shapes = List.map Tensor.shape pxs
                  val (inLabelsList, outLabels, getExt, bcastShapes) = resolveEinsumLabels (expr, shapes)
                  val k = List.length xs
                  val alphaChars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
                  fun allLabels [] acc = acc
                    | allLabels (ls :: rest) acc = allLabels rest (ls @ acc)
                  val uniqAll =
                    let
                      val raw = allLabels (outLabels :: inLabelsList) []
                      fun dedup ([], acc) = List.rev acc
                        | dedup (l :: ls, acc) =
                            if List.exists (fn u => u = l) acc then dedup (ls, acc)
                            else dedup (ls, l :: acc)
                    in dedup (raw, []) end
                  val canVarGrad = List.length uniqAll <= String.size alphaChars
                  fun labelChar l =
                    let
                      fun find (i, u :: us) =
                            if u = l then String.str (String.sub (alphaChars, i))
                            else find (i + 1, us)
                        | find _ = "a"
                    in find (0, uniqAll) end
                  fun labelsStr ls = String.concat (List.map labelChar ls)
                  fun hasDup [] = false
                    | hasDup (l :: ls) = List.exists (fn u => u = l) ls orelse hasDup ls
                  fun memIntLocal (x : int, ls : int list) = List.exists (fn y => y = x) ls
                  fun uniqueLocal ls =
                    let
                      fun go ([], acc) = List.rev acc
                        | go (y :: ys, acc) = if memIntLocal (y, acc) then go (ys, acc) else go (ys, y :: acc)
                    in go (ls, []) end
                  fun einsumGradVar (vxs : 'a var list, gY : 'a var, idx : int) : 'a var =
                    let
                      val vI = List.nth (vxs, idx)
                      val isC = TensorDtype.isComplex (Tensor.dtypeId (primal vI))
                      val origShp = shape vI
                      val bShp = List.nth (bcastShapes, idx)
                      val labelsI = List.nth (inLabelsList, idx)
                    in
                      if not canVarGrad then
                        Const (einsumOperandGrad (List.map primal vxs, inLabelsList, outLabels,
                                                  getExt, bcastShapes, primal gY, idx))
                      else
                        let
                          val uniqueI = uniqueLocal labelsI
                          fun collectOthers (_, [], [], acc) = List.rev acc
                            | collectOthers (j, v :: vr, ls :: lr, acc) =
                                if j = idx then collectOthers (j + 1, vr, lr, acc)
                                else collectOthers (j + 1, vr, lr, ((if isC then conj v else v), ls) :: acc)
                            | collectOthers (_, _, _, acc) = List.rev acc
                          val otherPairs = collectOthers (0, vxs, inLabelsList, []) @ [(gY, outLabels)]
                          val otherLabelSet = List.concat (List.map #2 otherPairs)
                          val keptLabels = List.filter (fn l => memIntLocal (l, otherLabelSet)) uniqueI
                          val subExpr =
                            String.concatWith "," (List.map (labelsStr o #2) otherPairs) ^ "->" ^ labelsStr keptLabels
                          val g0 = einsum (subExpr, List.map #1 otherPairs)
                        in
                          if not (hasDup labelsI) then
                            let
                              val expandedShp =
                                List.map (fn l => if memIntLocal (l, keptLabels) then getExt l else 1) labelsI
                              val g1 = reshape (g0, expandedShp)
                              val g2 = broadcastTo (g1, bShp)
                            in
                              unbroadcastVar (g2, origShp)
                            end
                          else if List.foldl op * 1 bShp = 0 then
                            Const (Tensor.zeros (dtype vI) origShp)
                          else
                            let
                              val dt = dtype vI
                              val expandedUniqueShp =
                                List.map (fn l => if memIntLocal (l, keptLabels) then getExt l else 1) uniqueI
                              val uniqueShp = List.map getExt uniqueI
                              val gUnique = broadcastTo (reshape (g0, expandedUniqueShp), uniqueShp)
                              val nU = List.length uniqueI
                              val uDims = Vector.fromList uniqueShp
                              fun findUIdx (l, pos) =
                                if List.nth (uniqueI, pos) = l then pos else findUIdx (l, pos + 1)
                              val mapIdx = List.map (fn l => findUIdx (l, 0)) labelsI
                              val extractExpr = labelsStr labelsI ^ "->" ^ labelsStr uniqueI
                              val extractSp = Einsum.makeSpec {inputs = [labelsI], output = uniqueI}
                              fun diagScatterVar (vg : 'a var) : 'a var =
                                customVjpHigherOrder {
                                  forward = (fn [pg] =>
                                    (diagScatterTensor (pg, dt, bShp, nU, uDims, mapIdx),
                                     fn dM => [Einsum.contract {strategy = Einsum.Greedy} (extractSp, [dM])])
                                    | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity")),
                                  forwardVar = SOME (fn [vvg] =>
                                    (diagScatterVar vvg, fn dM => [einsum (extractExpr, [dM])])
                                    | _ => AutogradError.fail (AutogradError.InvalidArgument, "internal arity"))
                                } [vg]
                            in
                              unbroadcastVar (diagScatterVar gUnique, origShp)
                            end
                        end
                    end
                in
                  customVjpHigherOrder {
                    forward = fn curPxs =>
                      (y0,
                       fn g =>
                         List.tabulate (k, fn i =>
                           einsumOperandGrad (curPxs, inLabelsList, outLabels, getExt, bcastShapes, g, i))),
                    forwardVar = SOME (fn curVxs =>
                      let val y = einsum (expr, curVxs)
                      in (y, fn g => List.tabulate (k, fn i => einsumGradVar (curVxs, g, i))) end)
                  } xs
                end
        end

  (* ---- Higher-Order AD & Checkpointing ---- *)

  fun gradWithGraph (f : 'a var -> 'b var) (x : 'a var) : 'a var =
    let
      val () = checkDiff ("gradWithGraph", primal x)
    in
      enableGrad (fn () =>
        withCreateGraph true (fn () =>
          withTape (fn tInner =>
            let
              val xInner = nestedVar tInner x
              val yInner = f xInner
              val () = backwardVar tInner yInner
            in
              gradVarOf tInner xInner
            end)))
    end

  fun vjpWithGraph (f : 'a var list -> 'b var list) (xs : 'a var list)
    : 'b var list * ('b var list -> 'a var list) =
    let
      val () = List.app (fn x => checkDiff ("vjpWithGraph", primal x)) xs
      val tInner = withCreateGraph true newTape
      val xsInner = List.map (nestedVar tInner) xs
      val ysInner =
        enableGrad (fn () => withCreateGraph true (fn () => f xsInner))
          handle e => (closeTape tInner; raise e)
      val ysOuter = List.map (outerOrSelf tInner) ysInner
      val nOut = List.length ysInner
      fun pullback (cotangents : 'b var list) : 'a var list =
        enableGrad (fn () =>
          let
          val () = checkTapeOpen (tInner, "vjpWithGraph")
          val () =
            if List.length cotangents <> nOut then
              AutogradError.fail (AutogradError.InvalidArgument,
                "vjpWithGraph pullback: expected " ^ Int.toString nOut ^ " cotangents, got "
                ^ Int.toString (List.length cotangents))
            else ()
          val () =
            ListPair.app (fn (y, c) =>
              let
                val py = primal y
                val pc = primal c
                val () = checkSameDtype ("vjpWithGraph", py, pc)
                val () =
                  if Tensor.shape py <> Tensor.shape pc then
                    AutogradError.fail (AutogradError.ShapeMismatch,
                      "vjpWithGraph pullback: cotangent shape mismatch")
                  else ()
              in () end) (ysInner, cotangents)
          val () = clearGraphGrads tInner
          val () =
            ListPair.app (fn (y, c) =>
              accumGraphGradWith add tInner (y, c)) (ysInner, cotangents)
          val entries = #entries tInner
          fun loop i =
            if i < 0 then ()
            else
              let val e = DynArray.sub (entries, i)
              in #graphBackward e (); loop (i - 1) end
          val () = loop (DynArray.length entries - 1)
        in
          List.map (gradVarOf tInner) xsInner
        end)
    in
      (ysOuter, pullback)
    end

  fun jacrev (f : 'a var -> 'a var) (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkDiff ("jacrev", x)
      val dt = Tensor.dtype x
      val inShp = Tensor.shape x
      val n = Tensor.size x
      val (yVal, pb) = vjp f x
      val () = checkSameDtype ("jacrev", x, yVal)
      val outShp = Tensor.shape yVal
      val m = Tensor.size yVal
      val fullShp = outShp @ inShp
    in
      if m = 0 orelse n = 0 then Tensor.zeros dt fullShp
      else
        let
          val one = scalarOf (dt, 1.0)
          val z = scalarOf (dt, 0.0)
          val jacArr = Tensor.Mut.zeros dt [m, n]
          fun basisOut i =
            let
              val arr = Array.array (m, z)
              val () = Array.update (arr, i, one)
            in
              Tensor.fromVector dt (outShp, Array.vector arr)
            end
          fun fillRow i =
            if i >= m then ()
            else
              let
                val rowGrad = pb (basisOut i)
                val gFlat = Tensor.toVector (Tensor.ravel rowGrad)
                fun fillCol j =
                  if j >= n then ()
                  else (Tensor.Mut.set (jacArr, [i, j], Vector.sub (gFlat, j));
                        fillCol (j + 1))
              in
                fillCol 0;
                fillRow (i + 1)
              end
          val () = fillRow 0
        in
          Tensor.reshape (Tensor.Mut.freeze jacArr, fullShp)
        end
    end

  fun hvp (f : 'a var -> 'b var) (x : 'a Tensor.t, v : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkDiff ("hvp", x)
      val () = checkSameDtype ("hvp", x, v)
      val () =
        if Tensor.shape x <> Tensor.shape v then
          AutogradError.fail (AutogradError.ShapeMismatch,
            "hvp: primal and tangent vector shapes must match")
        else ()
      val isC = TensorDtype.isComplex (Tensor.dtypeId x)
    in
      if isC then
        let val vConj = Tensor.conj v
        in
          grad (fn xVar =>
            let
              val gVar = gradWithGraph f xVar
            in
              sum {axes = NONE, keepdims = false} (cast TensorDtype.f64 (mul (gVar, Const vConj)))
            end) x
        end
      else
        grad (fn xVar =>
          let
            val gVar = gradWithGraph f xVar
          in
            sum {axes = NONE, keepdims = false} (mul (gVar, Const v))
          end) x
    end

  fun hessian (f : 'a var -> 'b var) (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkDiff ("hessian", x)
      val dt = Tensor.dtype x
      val shp = Tensor.shape x
      val n = Tensor.size x
      val fullShp = shp @ shp
      val yCheck = noGrad (fn () => f (Const x))
      val py = primal yCheck
      val () =
        if Tensor.size py <> 1 then
          AutogradError.fail (AutogradError.NotScalarLoss,
            "hessian requires scalar output of size 1, got size " ^ Int.toString (Tensor.size py))
        else ()
      val () = checkRealFloat ("hessian", py)
    in
      if n = 0 then Tensor.zeros dt fullShp
      else
        withTape (fn tOuter =>
          let
            val xVar = variable tOuter x
            val gVar = gradWithGraph f xVar
            val () = checkSameDtype ("hessian", x, primal gVar)
            val one = scalarOf (dt, 1.0)
            val z = scalarOf (dt, 0.0)
            val hessArr = Tensor.Mut.zeros dt [n, n]
            fun basisGrad i =
              let
                val arr = Array.array (n, z)
                val () = Array.update (arr, i, one)
              in
                Tensor.fromVector dt (shp, Array.vector arr)
              end
            fun fillRow i =
              if i >= n then ()
              else
                let
                  val () = backwardWith tOuter (gVar, basisGrad i)
                  val rowGrad = gradOf tOuter xVar
                  val gFlat = Tensor.toVector (Tensor.ravel rowGrad)
                  fun fillCol j =
                    if j >= n then ()
                    else (Tensor.Mut.set (hessArr, [i, j], Vector.sub (gFlat, j));
                          fillCol (j + 1))
                in
                  fillCol 0;
                  fillRow (i + 1)
                end
            val () = fillRow 0
          in
            Tensor.reshape (Tensor.Mut.freeze hessArr, fullShp)
          end)
    end

  fun checkpoint (f : 'a var list -> Random.gen -> 'a var list)
                 (xs : 'a var list) (gen : Random.gen) : 'a var list =
    if not (!gradEnabled) orelse not (List.exists isTracked xs) then
      f xs gen
    else
      customVjpMultiHigherOrder {
        forward = fn pxs =>
          let
            val ys0 = noGrad (fn () => f (List.map Const pxs) gen)
            val yPrimals = List.map primal ys0
            fun pullback gOuts =
              withTape (fn tLocal =>
                let
                  val xsLocal = List.map (variable tLocal) pxs
                  val ysLocal = enableGrad (fn () => f xsLocal gen)
                  val () =
                    if List.length ysLocal <> List.length gOuts then
                      AutogradError.fail (AutogradError.InvalidArgument,
                        "checkpoint: output count mismatch on rematerialization")
                    else ()
                  val () = clearTensorGrads tLocal
                  val () = ListPair.app (fn (yL, g) => accumTensorGrad tLocal (yL, g)) (ysLocal, gOuts)
                  val entries = #entries tLocal
                  fun loop i =
                    if i < 0 then ()
                    else (#tensorBackward (DynArray.sub (entries, i)) (); loop (i - 1))
                  val () = loop (DynArray.length entries - 1)
                in
                  List.map (gradOf tLocal) xsLocal
                end)
          in
            (yPrimals, pullback)
          end,
        forwardVar = SOME (fn vxs =>
          let
            val ysOut = f vxs gen
            fun pbVar gOuts =
              withCreateGraph true (fn () =>
                withTape (fn tLocal =>
                  let
                    val xsLocal = List.map (nestedVar tLocal) vxs
                    val ysLocal = enableGrad (fn () => f xsLocal gen)
                    val () =
                      if List.length ysLocal <> List.length gOuts then
                        AutogradError.fail (AutogradError.InvalidArgument,
                          "checkpoint: output count mismatch on graph rematerialization")
                      else ()
                    val () = clearGraphGrads tLocal
                    val () = ListPair.app (fn (yL, g) =>
                      accumGraphGradWith add tLocal (yL, g)) (ysLocal, gOuts)
                    val entries = #entries tLocal
                    fun loop i =
                      if i < 0 then ()
                      else (#graphBackward (DynArray.sub (entries, i)) (); loop (i - 1))
                    val () = loop (DynArray.length entries - 1)
                  in
                    List.map (gradVarOf tLocal) xsLocal
                  end))
          in
            (ysOut, pbVar)
          end)
      } xs
end
