(* Bounded pure-SML binary Protobuf wire codecs for Google OR-Tools v10.0
   `MPModelProto`, `MPModelRequest`, `MPSolutionResponse`, `GlopParameters`,
   `PrimalDualHybridGradientParams`, and MathOpt `ModelProto`,
   `ModelUpdateProto`, `SolveResultProto`, and
   `ComputeInfeasibleSubsystemResultProto` over `ProtoWire` and `ByteBuf`.

   Implements: OPT_PROTO *)
structure OptProto :> OPT_PROTO =
struct
  structure E = OptError
  structure L = OptLimits
  structure M = OptModel
  structure PW = ProtoWire

  datatype solver_type =
      SolverGlop
    | SolverPdlp
    | SolverSat
    | SolverScip
    | SolverHighs

  val ii = IntInf.fromInt
  val zeroInf : IntInf.int = ii 0
  val oneInf : IntInf.int = ii 1
  val twoPow31 : IntInf.int = IntInf.<< (oneInf, 0w31)
  val twoPow63 : IntInf.int = IntInf.<< (oneInf, 0w63)
  val twoPow64 : IntInf.int = IntInf.<< (oneInf, 0w64)
  val minI32Inf : IntInf.int = IntInf.~ twoPow31
  val maxI32Inf : IntInf.int = IntInf.- (twoPow31, oneInf)

  val maxPlatformInt : IntInf.int =
    case Int.maxInt of
      SOME m => ii m
    | NONE => IntInf.- (IntInf.<< (oneInf, 0w30), oneInf)

  val maxSafeInt : int =
    case Int.maxInt of
      SOME m => m
    | NONE => 1073741823

  fun isPosInf (x : real) : bool =
    not (Real.isNan x) andalso not (Real.isFinite x) andalso x > 0.0

  fun isNegInf (x : real) : bool =
    not (Real.isNan x) andalso not (Real.isFinite x) andalso x < 0.0

  fun checkFinite (ctx : string, x : real) : unit =
    if Real.isFinite x then ()
    else E.fail (E.NonFiniteInput, ctx ^ " must be finite")

  fun checkNotNan (ctx : string, x : real) : unit =
    if not (Real.isNan x) then ()
    else E.fail (E.NonFiniteInput, ctx ^ " must not be NaN")

  fun checkBoundPair (ctx : string, lo : real, hi : real) : unit =
    if Real.isNan lo orelse Real.isNan hi then
      E.fail (E.NonFiniteInput, ctx ^ " bound contains NaN")
    else if isPosInf lo then
      E.fail (E.InvalidModel, ctx ^ " lower bound cannot be +inf")
    else if isNegInf hi then
      E.fail (E.InvalidModel, ctx ^ " upper bound cannot be -inf")
    else ()

  fun mapPwErr (ctx : string) (PW.Error {code, message}) : 'a =
      (case code of
         PW.LimitExceeded => E.fail (E.LimitExceeded, ctx ^ ": " ^ message)
       | _ => E.fail (E.CodecError, ctx ^ ": " ^ message))
    | mapPwErr _ ex = raise ex

  fun withPw (ctx : string) (f : unit -> 'a) : 'a =
    f () handle e as PW.Error _ => mapPwErr ctx e

  fun mkPwLimits (lim : L.t, maxRep : int) : PW.limits =
    {maxBytes = #maxBytes lim,
     maxDepth = 32,
     maxFieldBytes = #maxBytes lim,
     maxRepeated = Int.max (1, maxRep),
     allowGroups = false}

  fun expectWire (ctx : string, got : PW.wire_type, want : PW.wire_type) : unit =
    if got = want then ()
    else E.fail (E.CodecError, ctx ^ ": unexpected Protobuf wire type")

  fun varintToSigned64 (u : IntInf.int) : IntInf.int =
    if IntInf.>= (u, twoPow63) then IntInf.- (u, twoPow64) else u

  fun varintToInt32 (ctx : string, u : IntInf.int) : int =
    let
      val s = varintToSigned64 u
    in
      if IntInf.< (s, minI32Inf) orelse IntInf.> (s, maxI32Inf) then
        E.fail (E.CodecError, ctx ^ ": int32 out of range")
      else if IntInf.> (s, maxPlatformInt) then
        maxSafeInt
      else if IntInf.< (s, IntInf.~ maxPlatformInt) then
        ~maxSafeInt
      else
        IntInf.toInt s
    end

  fun pushSignedVarint (buf : ByteBuf.t, n : IntInf.int) : unit =
    if IntInf.>= (n, zeroInf) then
      PW.pushVarint (buf, n)
    else
      PW.pushVarint (buf, IntInf.+ (twoPow64, n))

  fun pushFieldSigned (buf : ByteBuf.t, fnum : int, n : IntInf.int) : unit =
    if IntInf.>= (n, zeroInf) then
      PW.pushFieldVarint (buf, ii fnum, n)
    else
      PW.pushFieldVarint (buf, ii fnum, IntInf.+ (twoPow64, n))

  fun pushPackedInt32 (buf : ByteBuf.t, fnum : int, xs : int list) : unit =
    case xs of
      [] => ()
    | _ =>
        let
          val sub = ByteBuf.new (Int.max (16, List.length xs * 2))
          val () = List.app (fn k => pushSignedVarint (sub, ii k)) xs
        in
          PW.pushFieldBytes (buf, ii fnum, ByteBuf.toVector sub)
        end

  fun pushPackedDoubleList (buf : ByteBuf.t, fnum : int, xs : real list) : unit =
    case xs of
      [] => ()
    | _ =>
        let
          val sub = ByteBuf.new (Int.max (16, List.length xs * 8))
          val () = List.app (fn x => ByteBuf.pushF64LE (sub, x)) xs
        in
          PW.pushFieldBytes (buf, ii fnum, ByteBuf.toVector sub)
        end

  fun pushPackedDoubleVec (buf : ByteBuf.t, fnum : int, ctx : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
    in
      if n = 0 then ()
      else
        let
          val sub = ByteBuf.new (n * 8)
          fun loop i =
            if i >= n then ()
            else
              let val x = RealVector.sub (v, i)
              in
                checkNotNan (ctx, x);
                ByteBuf.pushF64LE (sub, x);
                loop (i + 1)
              end
          val () = loop 0
        in
          PW.pushFieldBytes (buf, ii fnum, ByteBuf.toVector sub)
        end
    end

  fun readSubCursor (pwLim : PW.limits, c : PW.cursor) : PW.cursor * PW.cursor =
    let
      val (sl, rest) = PW.readBytesSlice pwLim c
      val sub = PW.fromSlice pwLim sl
    in
      (sub, rest)
    end

  (* ================================================================
     1. MPModelProto (linear_solver.proto)
     ================================================================ *)

  fun encodeMpVariable (name : string, lo : real, hi : real, obj : real, kind : M.var_kind)
      : Word8Vector.vector =
    let
      val () = checkBoundPair ("MPVariableProto " ^ name, lo, hi)
      val () = checkFinite ("MPVariableProto objective_coefficient", obj)
      val isInt = (kind = M.Integer orelse kind = M.Binary)
      val buf = ByteBuf.new 64
      (* Field 1: lower_bound [default = -inf] *)
      val () = if not (isNegInf lo) then PW.pushFieldFloat64 (buf, ii 1, lo) else ()
      (* Field 2: upper_bound [default = +inf] *)
      val () = if not (isPosInf hi) then PW.pushFieldFloat64 (buf, ii 2, hi) else ()
      (* Field 3: objective_coefficient [default = 0.0] *)
      val () = if Real.!= (obj, 0.0) then PW.pushFieldFloat64 (buf, ii 3, obj) else ()
      (* Field 4: is_integer [default = false] *)
      val () = if isInt then PW.pushFieldBool (buf, ii 4, true) else ()
      (* Field 5: name [default = ""] *)
      val () = if name <> "" then PW.pushFieldString (buf, ii 5, name) else ()
    in
      ByteBuf.toVector buf
    end

  fun encodeMpConstraint (con : M.lin_con) : Word8Vector.vector =
    let
      val () = checkBoundPair ("MPConstraintProto " ^ #name con, #lower con, #upper con)
      val buf = ByteBuf.new 64
      val (idxsRev, coeffsRev) =
        List.foldl (fn ((j, c), (is, cs)) =>
          (checkFinite ("MPConstraintProto coefficient", c);
           if Real.!= (c, 0.0) then (j :: is, c :: cs) else (is, cs)))
          ([], []) (#coeffs con)
      val idxs = List.rev idxsRev
      val coeffs = List.rev coeffsRev
      (* Field 2: lower_bound [default = -inf] *)
      val () = if not (isNegInf (#lower con)) then PW.pushFieldFloat64 (buf, ii 2, #lower con) else ()
      (* Field 3: upper_bound [default = +inf] *)
      val () = if not (isPosInf (#upper con)) then PW.pushFieldFloat64 (buf, ii 3, #upper con) else ()
      (* Field 4: name [default = ""] *)
      val () = if #name con <> "" then PW.pushFieldString (buf, ii 4, #name con) else ()
      (* Field 6: repeated int32 var_index [packed = true] *)
      val () = pushPackedInt32 (buf, 6, idxs)
      (* Field 7: repeated double coefficient [packed = true] *)
      val () = pushPackedDoubleList (buf, 7, coeffs)
    in
      ByteBuf.toVector buf
    end

  fun encodeMpQuadObjective (qMat : SparseMat.f64) : Word8Vector.vector option =
    let
      val csr = SparseMat.toCsr qMat
      val m = SparseMat.rows csr
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val vv = SparseMat.valuesReal csr
      val buf = ByteBuf.new 64
      val hasAny = ref false
      (* OptModel stores symmetric Q for 0.5 x^T Q x;
         MPQuadraticObjective evaluates sum_k coeff[k] * x[v1[k]] * x[v2[k]]:
         - i = j: 0.5 * Q_{ii} * x_i^2  => coeff = 0.5 * Q_{ii}
         - i < j: 0.5 * (Q_{ij} + Q_{ji}) * x_i x_j = Q_{ij} * x_i x_j => coeff = Q_{ij} *)
      fun rowLoop r =
        if r >= m then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun colLoop p =
              if p >= e then ()
              else
                let
                  val c = Vector.sub (ci, p)
                  val v = RealVector.sub (vv, p)
                in
                  checkFinite ("MPQuadraticObjective coefficient", v);
                  if r <= c andalso Real.!= (v, 0.0) then
                    let val termCoeff = if r = c then 0.5 * v else v
                    in
                      hasAny := true;
                      PW.pushFieldVarint (buf, ii 1, ii r);
                      PW.pushFieldVarint (buf, ii 2, ii c);
                      PW.pushFieldFloat64 (buf, ii 3, termCoeff)
                    end
                  else ();
                  colLoop (p + 1)
                end
          in
            colLoop s;
            rowLoop (r + 1)
          end
      val () = rowLoop 0
    in
      if !hasAny then SOME (ByteBuf.toVector buf) else NONE
    end

  fun encodeMpModel (model : M.t) : Word8Vector.vector =
    let
      val v = M.inspect model
      val () =
        if Vector.length (#quadCons v) > 0 orelse Vector.length (#socCons v) > 0 orelse
           Vector.length (#sdpCons v) > 0 orelse isSome (#nonlinObj v) orelse
           Vector.length (#nonlinCons v) > 0 then
          E.fail (E.UnsupportedProblemClass,
            "MPModelProto supports only LP, MILP, QP, and MIQP models")
        else ()
      val () = checkFinite ("MPModelProto objective_offset", #objOffset v)
      val buf = ByteBuf.new 256
      (* Field 1: maximize [default = false] *)
      val () =
        if #sense v = OptLp.Maximize then PW.pushFieldBool (buf, ii 1, true)
        else ()
      (* Field 2: objective_offset [default = 0.0] *)
      val () =
        if Real.!= (#objOffset v, 0.0) then PW.pushFieldFloat64 (buf, ii 2, #objOffset v)
        else ()
      (* Field 3: repeated MPVariableProto variable *)
      val n = Vector.length (#varNames v)
      val () =
        let
          fun loop j =
            if j >= n then ()
            else
              let
                val vb = encodeMpVariable (
                  Vector.sub (#varNames v, j),
                  RealVector.sub (#varLower v, j),
                  RealVector.sub (#varUpper v, j),
                  RealVector.sub (#linObj v, j),
                  Vector.sub (#varKinds v, j))
              in
                PW.pushFieldBytes (buf, ii 3, vb);
                loop (j + 1)
              end
        in loop 0 end
      (* Field 4: repeated MPConstraintProto constraint *)
      val () = Vector.app (fn con =>
        PW.pushFieldBytes (buf, ii 4, encodeMpConstraint con)) (#linCons v)
      (* Field 5: name [default = ""] *)
      val () =
        if #name v <> "" then PW.pushFieldString (buf, ii 5, #name v)
        else ()
      (* Field 8: optional MPQuadraticObjective quadratic_objective *)
      val () =
        case #quadObj v of
          NONE => ()
        | SOME qMat =>
            (case encodeMpQuadObjective qMat of
               NONE => ()
             | SOME qb => PW.pushFieldBytes (buf, ii 8, qb))
    in
      ByteBuf.toVector buf
    end

  type raw_var = {
    name : string,
    lo : real,
    hi : real,
    obj : real,
    isInt : bool
  }

  type raw_con = {
    name : string,
    lo : real,
    hi : real,
    idxs : int list,
    coeffs : real list
  }

  fun decodeMpVariable (pwLim : PW.limits, depth : int, c0 : PW.cursor) : raw_var =
    let
      val loRef = ref Real.negInf
      val hiRef = ref Real.posInf
      val objRef = ref 0.0
      val intRef = ref false
      val nameRef = ref ""
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire ("MPVariableProto.lower_bound", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1 in loRef := x; loop c2 end)
              | 2 => (expectWire ("MPVariableProto.upper_bound", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1 in hiRef := x; loop c2 end)
              | 3 => (expectWire ("MPVariableProto.objective_coefficient", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1 in objRef := x; loop c2 end)
              | 4 => (expectWire ("MPVariableProto.is_integer", wt, PW.Varint);
                      let val (b, c2) = PW.readBool c1 in intRef := b; loop c2 end)
              | 5 => (expectWire ("MPVariableProto.name", wt, PW.Bytes);
                      let val (s, c2) = PW.readString pwLim c1 in nameRef := s; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
      val () = checkBoundPair ("MPVariableProto", !loRef, !hiRef)
      val () = checkFinite ("MPVariableProto objective_coefficient", !objRef)
    in
      {name = !nameRef, lo = !loRef, hi = !hiRef, obj = !objRef, isInt = !intRef}
    end

  fun decodeMpConstraint (lim : L.t, remNnz : int, depth : int, c0 : PW.cursor) : raw_con * int =
    let
      val baseLim = mkPwLimits (lim, Int.max (1, remNnz))
      val loRef = ref Real.negInf
      val hiRef = ref Real.posInf
      val nameRef = ref ""
      val idxsRev = ref ([] : int list)
      val idxCount = ref 0
      val coeffsRev = ref ([] : real list)
      val coeffCount = ref 0

      fun checkIdxCap addN =
        if !idxCount + addN > remNnz then
          E.fail (E.LimitExceeded, "MPConstraintProto var_index exceeds maxNnz")
        else ()

      fun checkCoeffCap addN =
        if !coeffCount + addN > remNnz then
          E.fail (E.LimitExceeded, "MPConstraintProto coefficient exceeds maxNnz")
        else ()

      fun loop c =
        case PW.readTag baseLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                2 => (expectWire ("MPConstraintProto.lower_bound", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1 in loRef := x; loop c2 end)
              | 3 => (expectWire ("MPConstraintProto.upper_bound", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1 in hiRef := x; loop c2 end)
              | 4 => (expectWire ("MPConstraintProto.name", wt, PW.Bytes);
                      let val (s, c2) = PW.readString baseLim c1 in nameRef := s; loop c2 end)
              | 6 =>
                  (case wt of
                     PW.Bytes =>
                       let
                         val capLim = mkPwLimits (lim, Int.max (1, remNnz - !idxCount))
                         val (vs, c2) = PW.readPackedVarints capLim c1
                         val k = Vector.length vs
                         val () = checkIdxCap k
                         val () = Vector.app (fn u =>
                           let val j = varintToInt32 ("MPConstraintProto.var_index", u)
                           in idxsRev := j :: !idxsRev end) vs
                       in
                         idxCount := !idxCount + k;
                         loop c2
                       end
                   | PW.Varint =>
                       let
                         val () = checkIdxCap 1
                         val (u, c2) = PW.readVarint c1
                         val j = varintToInt32 ("MPConstraintProto.var_index", u)
                       in
                         idxsRev := j :: !idxsRev;
                         idxCount := !idxCount + 1;
                         loop c2
                       end
                   | _ => E.fail (E.CodecError, "MPConstraintProto.var_index: invalid wire type"))
              | 7 =>
                  (case wt of
                     PW.Bytes =>
                       let
                         val capLim = mkPwLimits (lim, Int.max (1, remNnz - !coeffCount))
                         val (vs, c2) = PW.readPackedFloat64 capLim c1
                         val k = Vector.length vs
                         val () = checkCoeffCap k
                         val () = Vector.app (fn x =>
                           (checkFinite ("MPConstraintProto.coefficient", x);
                            coeffsRev := x :: !coeffsRev)) vs
                       in
                         coeffCount := !coeffCount + k;
                         loop c2
                       end
                   | PW.Fixed64 =>
                       let
                         val () = checkCoeffCap 1
                         val (x, c2) = PW.readFloat64 c1
                         val () = checkFinite ("MPConstraintProto.coefficient", x)
                       in
                         coeffsRev := x :: !coeffsRev;
                         coeffCount := !coeffCount + 1;
                         loop c2
                       end
                   | _ => E.fail (E.CodecError, "MPConstraintProto.coefficient: invalid wire type"))
              | _ => loop (PW.skipField (baseLim, depth, wt, c1))
            end
      val () = loop c0
      val () = checkBoundPair ("MPConstraintProto", !loRef, !hiRef)
      val () =
        if !idxCount <> !coeffCount then
          E.fail (E.CodecError,
            "MPConstraintProto var_index length (" ^ Int.toString (!idxCount)
            ^ ") does not match coefficient length (" ^ Int.toString (!coeffCount) ^ ")")
        else ()
    in
      ({name = !nameRef, lo = !loRef, hi = !hiRef,
        idxs = List.rev (!idxsRev), coeffs = List.rev (!coeffsRev)},
       !idxCount)
    end

  fun decodeMpQuadObjective (lim : L.t, remNnz : int, depth : int, c0 : PW.cursor,
                             q1Rev : int list ref, q1Cnt : int ref,
                             q2Rev : int list ref, q2Cnt : int ref,
                             qcRev : real list ref, qcCnt : int ref) : unit =
    let
      val baseLim = mkPwLimits (lim, Int.max (1, remNnz))
      fun checkCap (cnt : int ref, addN : int, lbl : string) =
        if !cnt + addN > remNnz then
          E.fail (E.LimitExceeded, "MPQuadraticObjective " ^ lbl ^ " exceeds maxNnz")
        else ()

      fun readIdxField (lbl : string, wt : PW.wire_type, c1 : PW.cursor,
                        outRev : int list ref, cnt : int ref) : PW.cursor =
        case wt of
          PW.Bytes =>
            let
              val capLim = mkPwLimits (lim, Int.max (1, remNnz - !cnt))
              val (vs, c2) = PW.readPackedVarints capLim c1
              val k = Vector.length vs
              val () = checkCap (cnt, k, lbl)
              val () = Vector.app (fn u =>
                outRev := varintToInt32 ("MPQuadraticObjective." ^ lbl, u) :: !outRev) vs
            in
              cnt := !cnt + k;
              c2
            end
        | PW.Varint =>
            let
              val () = checkCap (cnt, 1, lbl)
              val (u, c2) = PW.readVarint c1
            in
              outRev := varintToInt32 ("MPQuadraticObjective." ^ lbl, u) :: !outRev;
              cnt := !cnt + 1;
              c2
            end
        | _ => E.fail (E.CodecError, "MPQuadraticObjective." ^ lbl ^ ": invalid wire type")

      fun loop c =
        case PW.readTag baseLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => loop (readIdxField ("qvar1_index", wt, c1, q1Rev, q1Cnt))
              | 2 => loop (readIdxField ("qvar2_index", wt, c1, q2Rev, q2Cnt))
              | 3 =>
                  (case wt of
                     PW.Bytes =>
                       let
                         val capLim = mkPwLimits (lim, Int.max (1, remNnz - !qcCnt))
                         val (vs, c2) = PW.readPackedFloat64 capLim c1
                         val k = Vector.length vs
                         val () = checkCap (qcCnt, k, "coefficient")
                         val () = Vector.app (fn x =>
                           (checkFinite ("MPQuadraticObjective.coefficient", x);
                            qcRev := x :: !qcRev)) vs
                       in
                         qcCnt := !qcCnt + k;
                         loop c2
                       end
                   | PW.Fixed64 =>
                       let
                         val () = checkCap (qcCnt, 1, "coefficient")
                         val (x, c2) = PW.readFloat64 c1
                         val () = checkFinite ("MPQuadraticObjective.coefficient", x)
                       in
                         qcRev := x :: !qcRev;
                         qcCnt := !qcCnt + 1;
                         loop c2
                       end
                   | _ => E.fail (E.CodecError, "MPQuadraticObjective.coefficient: invalid wire type"))
              | _ => loop (PW.skipField (baseLim, depth, wt, c1))
            end
    in
      loop c0
    end

  fun decodeMpModelFromCursor (lim : L.t, depth : int, c0 : PW.cursor) : M.t =
    let
      val maxRep = Int.max (#maxNnz lim, Int.max (#maxVars lim, #maxCons lim))
      val pwLim = mkPwLimits (lim, maxRep)
      val maxRef = ref false
      val offsetRef = ref 0.0
      val nameRef = ref ""
      val varsRev = ref ([] : raw_var list)
      val varCount = ref 0
      val consRev = ref ([] : raw_con list)
      val conCount = ref 0
      val totalNnz = ref 0
      val q1Rev = ref ([] : int list)
      val q1Cnt = ref 0
      val q2Rev = ref ([] : int list)
      val q2Cnt = ref 0
      val qcRev = ref ([] : real list)
      val qcCnt = ref 0

      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire ("MPModelProto.maximize", wt, PW.Varint);
                      let val (b, c2) = PW.readBool c1 in maxRef := b; loop c2 end)
              | 2 => (expectWire ("MPModelProto.objective_offset", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1
                          val () = checkFinite ("MPModelProto.objective_offset", x)
                      in offsetRef := x; loop c2 end)
              | 3 => (expectWire ("MPModelProto.variable", wt, PW.Bytes);
                      if !varCount >= #maxVars lim then
                        E.fail (E.LimitExceeded, "MPModelProto variable count exceeds maxVars")
                      else
                        let
                          val (sub, c2) = readSubCursor (pwLim, c1)
                          val rv = decodeMpVariable (pwLim, depth + 1, sub)
                        in
                          varsRev := rv :: !varsRev;
                          varCount := !varCount + 1;
                          loop c2
                        end)
              | 4 => (expectWire ("MPModelProto.constraint", wt, PW.Bytes);
                      if !conCount >= #maxCons lim then
                        E.fail (E.LimitExceeded, "MPModelProto constraint count exceeds maxCons")
                      else
                        let
                          val (sub, c2) = readSubCursor (pwLim, c1)
                          val (rc, usedNnz) = decodeMpConstraint (lim, #maxNnz lim - !totalNnz, depth + 1, sub)
                        in
                          consRev := rc :: !consRev;
                          conCount := !conCount + 1;
                          totalNnz := !totalNnz + usedNnz;
                          loop c2
                        end)
              | 5 => (expectWire ("MPModelProto.name", wt, PW.Bytes);
                      let val (s, c2) = PW.readString pwLim c1 in nameRef := s; loop c2 end)
              | 8 => (expectWire ("MPModelProto.quadratic_objective", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val rem = #maxNnz lim - !totalNnz
                        val () = decodeMpQuadObjective (lim, rem, depth + 1, sub,
                                   q1Rev, q1Cnt, q2Rev, q2Cnt, qcRev, qcCnt)
                      in
                        loop c2
                      end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end

      val () = loop c0
      val () =
        if !q1Cnt <> !q2Cnt orelse !q1Cnt <> !qcCnt then
          E.fail (E.CodecError, "MPQuadraticObjective parallel array lengths do not match")
        else if !totalNnz + !q1Cnt > #maxNnz lim then
          E.fail (E.LimitExceeded, "MPModelProto total nonzeros exceed maxNnz")
        else ()

      val n = !varCount
      val vars = Vector.fromList (List.rev (!varsRev))
      val varNames = List.tabulate (n, fn j =>
        let val s = #name (Vector.sub (vars, j))
        in if s = "" then "x" ^ Int.toString j else s end)
      val loVec = RealVector.tabulate (n, fn j => #lo (Vector.sub (vars, j)))
      val hiVec = RealVector.tabulate (n, fn j => #hi (Vector.sub (vars, j)))
      val objVec = RealVector.tabulate (n, fn j => #obj (Vector.sub (vars, j)))
      val sense = if !maxRef then OptLp.Maximize else OptLp.Minimize
      val modelName = if !nameRef = "" then "unnamed" else !nameRef

      val m0 = M.withLimits (lim, M.setSense (sense, M.withName (modelName, M.empty ())))
      val m1 = M.addVars {
        count = n, names = SOME varNames,
        lower = Real.negInf, upper = Real.posInf, kind = M.Continuous
      } m0
      val m2 = M.setAllBounds {lower = loVec, upper = hiVec} m1
      val m3 =
        let
          fun setKinds (j, acc) =
            if j >= n then acc
            else
              let val rv = Vector.sub (vars, j)
              in
                if #isInt rv then
                  let
                    val k =
                      if Real.== (#lo rv, 0.0) andalso Real.== (#hi rv, 1.0) then M.Binary
                      else M.Integer
                  in setKinds (j + 1, M.setVarKind {idx = j, kind = k} acc) end
                else setKinds (j + 1, acc)
              end
        in setKinds (0, m2) end
      val m4 = M.setLinObj {coeffs = objVec, offset = !offsetRef} m3

      (* Add linear constraints *)
      fun zipTerms (idxs, coeffs, acc) =
        case (idxs, coeffs) of
          ([], []) => List.rev acc
        | (j :: js, c :: cs) =>
            if j < 0 orelse j >= n then
              E.fail (E.CodecError, "MPConstraintProto var_index " ^ Int.toString j ^ " out of bounds")
            else zipTerms (js, cs, (j, c) :: acc)
        | _ => E.fail (E.CodecError, "MPConstraintProto var_index/coefficient length mismatch")

      val cons = List.rev (!consRev)
      val m5 =
        let
          fun addAll ([], _, acc) = acc
            | addAll (rc :: rest, ci, acc) =
                let
                  val cname = if #name rc = "" then "c" ^ Int.toString ci else #name rc
                  val terms = zipTerms (#idxs rc, #coeffs rc, [])
                in
                  addAll (rest, ci + 1,
                    M.addLinCon {name = cname, coeffs = terms, lower = #lo rc, upper = #hi rc} acc)
                end
        in addAll (cons, 0, m4) end

      (* Optional quadratic objective: convert c * x_i * x_j to symmetric Hessian Q for 0.5 x^T Q x *)
      val m6 =
        if !q1Cnt = 0 then m5
        else
          let
            fun buildQ ([], [], [], acc) = acc
              | buildQ (i :: is, j :: js, c :: cs, acc) =
                  if i < 0 orelse i >= n orelse j < 0 orelse j >= n then
                    E.fail (E.CodecError, "MPQuadraticObjective variable index out of bounds")
                  else if i = j then
                    buildQ (is, js, cs, (i, i, 2.0 * c) :: acc)
                  else
                    buildQ (is, js, cs, (i, j, c) :: (j, i, c) :: acc)
              | buildQ _ = E.fail (E.CodecError, "MPQuadraticObjective length mismatch")
            val trips = buildQ (List.rev (!q1Rev), List.rev (!q2Rev), List.rev (!qcRev), [])
            val qMat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = trips}
          in
            M.setQuadObj qMat m5
          end
    in
      m6
    end

  fun decodeMpModel (lim : L.t) (bytes : Word8Vector.vector) : M.t =
    let
      val () = L.validate lim
      val maxRep = Int.max (#maxNnz lim, Int.max (#maxVars lim, #maxCons lim))
      val pwLim = mkPwLimits (lim, maxRep)
    in
      withPw "decodeMpModel" (fn () =>
        decodeMpModelFromCursor (lim, 1, PW.fromVector pwLim bytes))
    end

  (* ================================================================
     2. MPModelRequest (linear_solver.proto)
     ================================================================ *)

  fun solverTypeToInt (st : solver_type) : int =
    case st of
      SolverGlop => 2
    | SolverScip => 3
    | SolverPdlp => 8
    | SolverSat => 14
    | SolverHighs => 15

  fun intToSolverType (k : int) : solver_type =
    case k of
      0 => SolverGlop
    | 1 => SolverGlop
    | 2 => SolverGlop
    | 3 => SolverScip
    | 4 => SolverScip
    | 5 => SolverScip
    | 7 => SolverScip
    | 8 => SolverPdlp
    | 14 => SolverSat
    | 15 => SolverHighs
    | 16 => SolverHighs
    | _ => SolverGlop

  fun encodeMpModelRequest ({model, solverType, timeLimitSec, enableOutput, solverSpecificParams} : {
        model : M.t,
        solverType : solver_type,
        timeLimitSec : real option,
        enableOutput : bool,
        solverSpecificParams : string
      }) : Word8Vector.vector =
    let
      val modelBytes = encodeMpModel model
      val buf = ByteBuf.new (Word8Vector.length modelBytes + 64)
      (* Field 1: optional MPModelProto model *)
      val () = PW.pushFieldBytes (buf, ii 1, modelBytes)
      (* Field 2: optional SolverType solver_type [default = GLOP_LINEAR_PROGRAMMING = 2] *)
      val () = PW.pushFieldVarint (buf, ii 2, ii (solverTypeToInt solverType))
      (* Field 3: optional double solver_time_limit_seconds *)
      val () =
        case timeLimitSec of
          NONE => ()
        | SOME t =>
            (checkFinite ("MPModelRequest.solver_time_limit_seconds", t);
             PW.pushFieldFloat64 (buf, ii 3, t))
      (* Field 4: optional bool enable_internal_solver_output [default = false] *)
      val () = if enableOutput then PW.pushFieldBool (buf, ii 4, true) else ()
      (* Field 5: optional string solver_specific_parameters *)
      val () =
        if solverSpecificParams <> "" then PW.pushFieldString (buf, ii 5, solverSpecificParams)
        else ()
    in
      ByteBuf.toVector buf
    end

  fun decodeMpModelRequest (lim : L.t) (bytes : Word8Vector.vector) : {
        model : M.t,
        solverType : solver_type,
        timeLimitSec : real option,
        enableOutput : bool,
        solverSpecificParams : string
      } =
    let
      val () = L.validate lim
      val maxRep = Int.max (#maxNnz lim, Int.max (#maxVars lim, #maxCons lim))
      val pwLim = mkPwLimits (lim, maxRep)
    in
      withPw "decodeMpModelRequest" (fn () =>
        let
          val modelRef = ref (NONE : M.t option)
          val stRef = ref SolverGlop
          val timeRef = ref (NONE : real option)
          val outRef = ref false
          val specRef = ref ""
          fun loop c =
            case PW.readTag pwLim c of
              NONE => ()
            | SOME (fnum, wt, c1) =>
                let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                in
                  case fnInt of
                    1 => (expectWire ("MPModelRequest.model", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val m = decodeMpModelFromCursor (lim, 2, sub)
                          in modelRef := SOME m; loop c2 end)
                  | 2 => (expectWire ("MPModelRequest.solver_type", wt, PW.Varint);
                          let
                            val (u, c2) = PW.readVarint c1
                            val k = varintToInt32 ("MPModelRequest.solver_type", u)
                          in stRef := intToSolverType k; loop c2 end)
                  | 3 => (expectWire ("MPModelRequest.solver_time_limit_seconds", wt, PW.Fixed64);
                          let
                            val (t, c2) = PW.readFloat64 c1
                            val () = checkNotNan ("MPModelRequest.solver_time_limit_seconds", t)
                          in timeRef := SOME t; loop c2 end)
                  | 4 => (expectWire ("MPModelRequest.enable_internal_solver_output", wt, PW.Varint);
                          let val (b, c2) = PW.readBool c1 in outRef := b; loop c2 end)
                  | 5 => (expectWire ("MPModelRequest.solver_specific_parameters", wt, PW.Bytes);
                          let val (s, c2) = PW.readString pwLim c1 in specRef := s; loop c2 end)
                  | _ => loop (PW.skipField (pwLim, 1, wt, c1))
                end
          val () = loop (PW.fromVector pwLim bytes)
          val mFinal =
            case !modelRef of
              SOME m => m
            | NONE => M.withLimits (lim, M.empty ())
        in
          {model = mFinal,
           solverType = !stRef,
           timeLimitSec = !timeRef,
           enableOutput = !outRef,
           solverSpecificParams = !specRef}
        end)
    end

  (* ================================================================
     3. MPSolutionResponse (linear_solver.proto)
     ================================================================ *)

  fun statusToMpCode (st : OptLp.status) : int =
    case st of
      OptLp.Optimal => 0                 (* MPSOLVER_OPTIMAL *)
    | OptLp.Suboptimal => 1              (* MPSOLVER_FEASIBLE *)
    | OptLp.Infeasible => 2              (* MPSOLVER_INFEASIBLE *)
    | OptLp.Unbounded => 3               (* MPSOLVER_UNBOUNDED *)
    | OptLp.InfeasibleOrUnbounded => 4   (* MPSOLVER_ABNORMAL *)
    | OptLp.Stalled => 4                 (* MPSOLVER_ABNORMAL *)
    | OptLp.MaxIter => 6                 (* MPSOLVER_NOT_SOLVED *)
    | OptLp.MaxEvals => 6                (* MPSOLVER_NOT_SOLVED *)
    | OptLp.MaxNodes => 6                (* MPSOLVER_NOT_SOLVED *)

  fun mpCodeToStatus (code : int, statusStr : string) : OptLp.status =
    case code of
      0 => OptLp.Optimal
    | 1 => OptLp.Suboptimal
    | 2 => OptLp.Infeasible
    | 3 => OptLp.Unbounded
    | 4 =>
        if statusStr = "InfeasibleOrUnbounded" then OptLp.InfeasibleOrUnbounded
        else OptLp.Stalled
    | 6 =>
        if statusStr = "MaxEvals" then OptLp.MaxEvals
        else if statusStr = "MaxNodes" then OptLp.MaxNodes
        else OptLp.MaxIter
    | 0x62 => OptLp.MaxIter (* MPSOLVER_CANCELLED_BY_USER *)
    | _ => OptLp.Stalled

  fun encodeMpSolution (sol : OptLp.solution) : Word8Vector.vector =
    let
      val () = checkNotNan ("MPSolutionResponse.objective_value", #objVal sol)
      val buf = ByteBuf.new 128
      (* Field 1: status [default = MPSOLVER_UNKNOWN_STATUS = 0x63] - always emit! *)
      val () = PW.pushFieldVarint (buf, ii 1, ii (statusToMpCode (#status sol)))
      (* Field 2: objective_value *)
      val () = PW.pushFieldFloat64 (buf, ii 2, #objVal sol)
      (* Field 3: repeated double variable_value [packed = true] *)
      val () = pushPackedDoubleVec (buf, 3, "MPSolutionResponse.variable_value", #x sol)
      (* Field 4: repeated double dual_value [packed = true] *)
      val () = pushPackedDoubleVec (buf, 4, "MPSolutionResponse.dual_value", #y sol)
      (* Field 6: repeated double reduced_cost [packed = true] *)
      val () = pushPackedDoubleVec (buf, 6, "MPSolutionResponse.reduced_cost", #z sol)
      (* Field 7: status_str *)
      val () = PW.pushFieldString (buf, ii 7, OptLp.statusToString (#status sol))
    in
      ByteBuf.toVector buf
    end

  fun decodeMpSolution (lim : L.t) (bytes : Word8Vector.vector) : {
        status : OptLp.status,
        objVal : real,
        x : RealVector.vector,
        y : RealVector.vector,
        z : RealVector.vector
      } =
    let
      val () = L.validate lim
      val maxRep = Int.max (#maxVars lim, #maxCons lim)
      val pwLim = mkPwLimits (lim, maxRep)
    in
      withPw "decodeMpSolution" (fn () =>
        let
          (* Proto2 default for MPSolutionResponse.status is MPSOLVER_UNKNOWN_STATUS = 0x63 *)
          val statusCode = ref 0x63
          val statusStr = ref ""
          val objValRef = ref 0.0
          val xRev = ref ([] : real list)
          val xCnt = ref 0
          val yRev = ref ([] : real list)
          val yCnt = ref 0
          val zRev = ref ([] : real list)
          val zCnt = ref 0

          fun readDoubles (lbl : string, cap : int, wt : PW.wire_type, c1 : PW.cursor,
                           outRev : real list ref, cnt : int ref) : PW.cursor =
            case wt of
              PW.Bytes =>
                let
                  val rem = cap - !cnt
                  val capLim = mkPwLimits (lim, Int.max (1, rem))
                  val (vs, c2) = PW.readPackedFloat64 capLim c1
                  val k = Vector.length vs
                in
                  if !cnt + k > cap then
                    E.fail (E.LimitExceeded, "MPSolutionResponse." ^ lbl ^ " exceeds limit")
                  else
                    (Vector.app (fn x =>
                       (checkNotNan ("MPSolutionResponse." ^ lbl, x);
                        outRev := x :: !outRev)) vs;
                     cnt := !cnt + k;
                     c2)
                end
            | PW.Fixed64 =>
                if !cnt + 1 > cap then
                  E.fail (E.LimitExceeded, "MPSolutionResponse." ^ lbl ^ " exceeds limit")
                else
                  let
                    val (x, c2) = PW.readFloat64 c1
                    val () = checkNotNan ("MPSolutionResponse." ^ lbl, x)
                  in
                    outRev := x :: !outRev;
                    cnt := !cnt + 1;
                    c2
                  end
            | _ => E.fail (E.CodecError, "MPSolutionResponse." ^ lbl ^ ": invalid wire type")

          fun loop c =
            case PW.readTag pwLim c of
              NONE => ()
            | SOME (fnum, wt, c1) =>
                let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                in
                  case fnInt of
                    1 => (expectWire ("MPSolutionResponse.status", wt, PW.Varint);
                          let
                            val (u, c2) = PW.readVarint c1
                            val k = varintToInt32 ("MPSolutionResponse.status", u)
                          in statusCode := k; loop c2 end)
                  | 2 => (expectWire ("MPSolutionResponse.objective_value", wt, PW.Fixed64);
                          let
                            val (x, c2) = PW.readFloat64 c1
                            val () = checkNotNan ("MPSolutionResponse.objective_value", x)
                          in objValRef := x; loop c2 end)
                  | 3 => loop (readDoubles ("variable_value", #maxVars lim, wt, c1, xRev, xCnt))
                  | 4 => loop (readDoubles ("dual_value", #maxCons lim, wt, c1, yRev, yCnt))
                  | 6 => loop (readDoubles ("reduced_cost", #maxVars lim, wt, c1, zRev, zCnt))
                  | 7 => (expectWire ("MPSolutionResponse.status_str", wt, PW.Bytes);
                          let val (s, c2) = PW.readString pwLim c1 in statusStr := s; loop c2 end)
                  | _ => loop (PW.skipField (pwLim, 1, wt, c1))
                end

          val () = loop (PW.fromVector pwLim bytes)
        in
          {status = mpCodeToStatus (!statusCode, !statusStr),
           objVal = !objValRef,
           x = RealVector.fromList (List.rev (!xRev)),
           y = RealVector.fromList (List.rev (!yRev)),
           z = RealVector.fromList (List.rev (!zRev))}
        end)
    end

  (* ================================================================
     4. PDLP PrimalDualHybridGradientParams (pdlp/solvers.proto)
     ================================================================ *)

  fun checkNonNeg (ctx : string, x : real) : unit =
    if Real.isFinite x andalso x >= 0.0 then ()
    else if not (Real.isFinite x) then E.fail (E.NonFiniteInput, ctx ^ " must be finite")
    else E.fail (E.InvalidConfig, ctx ^ " must be non-negative")

  fun encodePdlpParams (opts : OptPdlp.options) : Word8Vector.vector =
    let
      val () = checkNonNeg ("epsPrimalAbs", #epsPrimalAbs opts)
      val () = checkNonNeg ("epsPrimalRel", #epsPrimalRel opts)
      val () = checkNonNeg ("epsDualAbs", #epsDualAbs opts)
      val () = checkNonNeg ("epsDualRel", #epsDualRel opts)
      val () = checkNonNeg ("epsGapAbs", #epsGapAbs opts)
      val () = checkNonNeg ("epsGapRel", #epsGapRel opts)
      val () = checkNonNeg ("epsPrimalInfeas", #epsPrimalInfeas opts)
      val () = checkNonNeg ("epsDualInfeas", #epsDualInfeas opts)
      val () =
        if #ruizIters opts < 0 then
          E.fail (E.InvalidConfig, "ruizIters must be non-negative")
        else if #maxIter opts <= 0 then
          E.fail (E.InvalidConfig, "maxIter must be positive")
        else if #maxKktPasses opts <= 0 then
          E.fail (E.InvalidConfig, "maxKktPasses must be positive")
        else if #checkInterval opts <= 0 then
          E.fail (E.InvalidConfig, "checkInterval must be positive")
        else ()
      val (restartEnum, majorFreq) =
        case #restartScheme opts of
          OptPdlp.NoRestart => (1, #checkInterval opts)
        | OptPdlp.FixedFrequency k =>
            if k <= 0 then E.fail (E.InvalidConfig, "FixedFrequency period must be positive")
            else (2, k)
        | OptPdlp.AdaptiveRestart => (3, #checkInterval opts)

      (* Build TerminationCriteria sub-message (field 1) *)
      val tcBuf = ByteBuf.new 128
      val normCode =
        case #norm opts of
          OptPdlp.LInf => 1
        | OptPdlp.L2 => 2
        | OptPdlp.LInfComponentwise => 3
      val () = PW.pushFieldVarint (tcBuf, ii 1, ii normCode)
      val () = PW.pushFieldFloat64 (tcBuf, ii 4, #epsPrimalInfeas opts)
      val () = PW.pushFieldFloat64 (tcBuf, ii 5, #epsDualInfeas opts)
      val iter32 = IntInf.min (ii (#maxIter opts), maxI32Inf)
      val () = PW.pushFieldVarint (tcBuf, ii 7, iter32)
      val () = PW.pushFieldFloat64 (tcBuf, ii 8, Real.fromInt (#maxKktPasses opts))

      val uniformTol =
        Real.== (#epsPrimalAbs opts, #epsDualAbs opts) andalso
        Real.== (#epsPrimalAbs opts, #epsGapAbs opts) andalso
        Real.== (#epsPrimalRel opts, #epsDualRel opts) andalso
        Real.== (#epsPrimalRel opts, #epsGapRel opts)
      val () =
        if uniformTol then
          let
            val sBuf = ByteBuf.new 32
            val () = PW.pushFieldFloat64 (sBuf, ii 1, #epsPrimalAbs opts)
            val () = PW.pushFieldFloat64 (sBuf, ii 2, #epsPrimalRel opts)
          in
            PW.pushFieldBytes (tcBuf, ii 9, ByteBuf.toVector sBuf)
          end
        else
          let
            val dBuf = ByteBuf.new 64
            val () = PW.pushFieldFloat64 (dBuf, ii 1, #epsPrimalAbs opts)
            val () = PW.pushFieldFloat64 (dBuf, ii 2, #epsPrimalRel opts)
            val () = PW.pushFieldFloat64 (dBuf, ii 3, #epsDualAbs opts)
            val () = PW.pushFieldFloat64 (dBuf, ii 4, #epsDualRel opts)
            val () = PW.pushFieldFloat64 (dBuf, ii 5, #epsGapAbs opts)
            val () = PW.pushFieldFloat64 (dBuf, ii 6, #epsGapRel opts)
          in
            PW.pushFieldBytes (tcBuf, ii 10, ByteBuf.toVector dBuf)
          end

      (* Build PrimalDualHybridGradientParams *)
      val buf = ByteBuf.new 256
      (* Field 1: termination_criteria *)
      val () = PW.pushFieldBytes (buf, ii 1, ByteBuf.toVector tcBuf)
      (* Field 2: num_threads = 1 *)
      val () = PW.pushFieldVarint (buf, ii 2, ii 1)
      (* Field 4: major_iteration_frequency *)
      val () = PW.pushFieldVarint (buf, ii 4, IntInf.min (ii majorFreq, maxI32Inf))
      (* Field 5: termination_check_frequency *)
      val () = PW.pushFieldVarint (buf, ii 5, IntInf.min (ii (#checkInterval opts), maxI32Inf))
      (* Field 6: restart_strategy *)
      val () = PW.pushFieldVarint (buf, ii 6, ii restartEnum)
      (* Field 9: l_inf_ruiz_iterations *)
      val () = PW.pushFieldVarint (buf, ii 9, IntInf.min (ii (#ruizIters opts), maxI32Inf))
      (* Field 10: l2_norm_rescaling *)
      val () = PW.pushFieldBool (buf, ii 10, #usePockChambolle opts)
      (* Field 12: linesearch_rule *)
      val lsCode =
        case #stepRule opts of
          OptPdlp.AdaptiveLinesearch => 1
        | OptPdlp.MalitskyPock => 2
        | OptPdlp.ConstantStep => 3
      val () = PW.pushFieldVarint (buf, ii 12, ii lsCode)
    in
      ByteBuf.toVector buf
    end

  fun decodePdlpParams (lim : L.t) (bytes : Word8Vector.vector) : OptPdlp.options =
    let
      val () = L.validate lim
      val pwLim = mkPwLimits (lim, 1024)
      val d = OptPdlp.defaultOptions
    in
      withPw "decodePdlpParams" (fn () =>
        let
          val normRef = ref (#norm d)
          val epsPAbs = ref (#epsPrimalAbs d)
          val epsPRel = ref (#epsPrimalRel d)
          val epsDAbs = ref (#epsDualAbs d)
          val epsDRel = ref (#epsDualRel d)
          val epsGAbs = ref (#epsGapAbs d)
          val epsGRel = ref (#epsGapRel d)
          val epsPInf = ref (#epsPrimalInfeas d)
          val epsDInf = ref (#epsDualInfeas d)
          val maxIterRef = ref (#maxIter d)
          val maxKktRef = ref (#maxKktPasses d)
          val majorFreqRef = ref (#checkInterval d)
          val checkFreqRef = ref (#checkInterval d)
          val restartCodeRef = ref 3 (* ADAPTIVE_HEURISTIC *)
          val ruizRef = ref (#ruizIters d)
          val l2Ref = ref (#usePockChambolle d)
          val stepRuleRef = ref (#stepRule d)

          fun decodeSimple (c0 : PW.cursor) : unit =
            let
              val aRef = ref 1.0e~6
              val rRef = ref 1.0e~6
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("SimpleOptimalityCriteria.eps_optimal_absolute", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_optimal_absolute", x)
                              in aRef := x; go c2 end)
                      | 2 => (expectWire ("SimpleOptimalityCriteria.eps_optimal_relative", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_optimal_relative", x)
                              in rRef := x; go c2 end)
                      | _ => go (PW.skipField (pwLim, 3, wt, c1))
                    end
              val () = go c0
            in
              epsPAbs := !aRef; epsDAbs := !aRef; epsGAbs := !aRef;
              epsPRel := !rRef; epsDRel := !rRef; epsGRel := !rRef
            end

          fun decodeDetailed (c0 : PW.cursor) : unit =
            let
              val pa = ref 1.0e~6
              val pr = ref 1.0e~6
              val da = ref 1.0e~6
              val dr = ref 1.0e~6
              val ga = ref 1.0e~6
              val gr = ref 1.0e~6
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("DetailedOptimalityCriteria.eps_primal_abs", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_optimal_primal_residual_absolute", x)
                              in pa := x; go c2 end)
                      | 2 => (expectWire ("DetailedOptimalityCriteria.eps_primal_rel", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_optimal_primal_residual_relative", x)
                              in pr := x; go c2 end)
                      | 3 => (expectWire ("DetailedOptimalityCriteria.eps_dual_abs", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_optimal_dual_residual_absolute", x)
                              in da := x; go c2 end)
                      | 4 => (expectWire ("DetailedOptimalityCriteria.eps_dual_rel", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_optimal_dual_residual_relative", x)
                              in dr := x; go c2 end)
                      | 5 => (expectWire ("DetailedOptimalityCriteria.eps_gap_abs", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_optimal_objective_gap_absolute", x)
                              in ga := x; go c2 end)
                      | 6 => (expectWire ("DetailedOptimalityCriteria.eps_gap_rel", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_optimal_objective_gap_relative", x)
                              in gr := x; go c2 end)
                      | _ => go (PW.skipField (pwLim, 3, wt, c1))
                    end
              val () = go c0
            in
              epsPAbs := !pa; epsPRel := !pr;
              epsDAbs := !da; epsDRel := !dr;
              epsGAbs := !ga; epsGRel := !gr
            end

          fun decodeTermination (c0 : PW.cursor) : unit =
            let
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("TerminationCriteria.optimality_norm", wt, PW.Varint);
                              let
                                val (u, c2) = PW.readVarint c1
                                val k = varintToInt32 ("TerminationCriteria.optimality_norm", u)
                                val () =
                                  case k of
                                    0 => ()
                                  | 1 => normRef := OptPdlp.LInf
                                  | 2 => normRef := OptPdlp.L2
                                  | 3 => normRef := OptPdlp.LInfComponentwise
                                  | _ => E.fail (E.CodecError, "unknown OptimalityNorm enum " ^ Int.toString k)
                              in go c2 end)
                      | 4 => (expectWire ("TerminationCriteria.eps_primal_infeasible", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_primal_infeasible", x)
                              in epsPInf := x; go c2 end)
                      | 5 => (expectWire ("TerminationCriteria.eps_dual_infeasible", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                                  val () = checkNonNeg ("eps_dual_infeasible", x)
                              in epsDInf := x; go c2 end)
                      | 7 => (expectWire ("TerminationCriteria.iteration_limit", wt, PW.Varint);
                              let
                                val (u, c2) = PW.readVarint c1
                                val k = varintToInt32 ("TerminationCriteria.iteration_limit", u)
                              in
                                if k <= 0 then
                                  E.fail (E.InvalidConfig, "TerminationCriteria.iteration_limit must be positive")
                                else (maxIterRef := k; go c2)
                              end)
                      | 8 => (expectWire ("TerminationCriteria.kkt_matrix_pass_limit", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                              in
                                if Real.isNan x then
                                  E.fail (E.NonFiniteInput, "kkt_matrix_pass_limit is NaN")
                                else if isPosInf x then go c2
                                else if not (Real.isFinite x) orelse x < 1.0 then
                                  E.fail (E.InvalidConfig, "kkt_matrix_pass_limit must be >= 1.0 or +inf")
                                else
                                  let
                                    val maxR = Real.fromInt maxSafeInt
                                    val k = if x >= maxR then maxSafeInt else Real.round x
                                  in
                                    maxKktRef := Int.max (1, k);
                                    go c2
                                  end
                              end)
                      | 9 => (expectWire ("TerminationCriteria.simple_optimality_criteria", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in decodeSimple sub; go c2 end)
                      | 10 => (expectWire ("TerminationCriteria.detailed_optimality_criteria", wt, PW.Bytes);
                               let val (sub, c2) = readSubCursor (pwLim, c1)
                               in decodeDetailed sub; go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
            in
              go c0
            end

          fun loop c =
            case PW.readTag pwLim c of
              NONE => ()
            | SOME (fnum, wt, c1) =>
                let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                in
                  case fnInt of
                    1 => (expectWire ("PrimalDualHybridGradientParams.termination_criteria", wt, PW.Bytes);
                          let val (sub, c2) = readSubCursor (pwLim, c1)
                          in decodeTermination sub; loop c2 end)
                  | 4 => (expectWire ("PrimalDualHybridGradientParams.major_iteration_frequency", wt, PW.Varint);
                          let
                            val (u, c2) = PW.readVarint c1
                            val k = varintToInt32 ("major_iteration_frequency", u)
                          in
                            if k <= 0 then E.fail (E.InvalidConfig, "major_iteration_frequency must be positive")
                            else (majorFreqRef := k; loop c2)
                          end)
                  | 5 => (expectWire ("PrimalDualHybridGradientParams.termination_check_frequency", wt, PW.Varint);
                          let
                            val (u, c2) = PW.readVarint c1
                            val k = varintToInt32 ("termination_check_frequency", u)
                          in
                            if k <= 0 then E.fail (E.InvalidConfig, "termination_check_frequency must be positive")
                            else (checkFreqRef := k; loop c2)
                          end)
                  | 6 => (expectWire ("PrimalDualHybridGradientParams.restart_strategy", wt, PW.Varint);
                          let
                            val (u, c2) = PW.readVarint c1
                            val k = varintToInt32 ("restart_strategy", u)
                          in
                            if k < 0 orelse k > 4 then
                              E.fail (E.CodecError, "unknown RestartStrategy enum " ^ Int.toString k)
                            else (restartCodeRef := k; loop c2)
                          end)
                  | 9 => (expectWire ("PrimalDualHybridGradientParams.l_inf_ruiz_iterations", wt, PW.Varint);
                          let
                            val (u, c2) = PW.readVarint c1
                            val k = varintToInt32 ("l_inf_ruiz_iterations", u)
                          in
                            if k < 0 then E.fail (E.InvalidConfig, "l_inf_ruiz_iterations must be non-negative")
                            else (ruizRef := k; loop c2)
                          end)
                  | 10 => (expectWire ("PrimalDualHybridGradientParams.l2_norm_rescaling", wt, PW.Varint);
                           let val (b, c2) = PW.readBool c1 in l2Ref := b; loop c2 end)
                  | 12 => (expectWire ("PrimalDualHybridGradientParams.linesearch_rule", wt, PW.Varint);
                           let
                             val (u, c2) = PW.readVarint c1
                             val k = varintToInt32 ("linesearch_rule", u)
                             val () =
                               case k of
                                 0 => ()
                               | 1 => stepRuleRef := OptPdlp.AdaptiveLinesearch
                               | 2 => stepRuleRef := OptPdlp.MalitskyPock
                               | 3 => stepRuleRef := OptPdlp.ConstantStep
                               | _ => E.fail (E.CodecError, "unknown LinesearchRule enum " ^ Int.toString k)
                           in loop c2 end)
                  | _ => loop (PW.skipField (pwLim, 1, wt, c1))
                end

          val () = loop (PW.fromVector pwLim bytes)
          val restartScheme =
            case !restartCodeRef of
              1 => OptPdlp.NoRestart
            | 2 => OptPdlp.FixedFrequency (!majorFreqRef)
            | _ => OptPdlp.AdaptiveRestart
        in
          {norm = !normRef,
           epsPrimalAbs = !epsPAbs,
           epsPrimalRel = !epsPRel,
           epsDualAbs = !epsDAbs,
           epsDualRel = !epsDRel,
           epsGapAbs = !epsGAbs,
           epsGapRel = !epsGRel,
           epsPrimalInfeas = !epsPInf,
           epsDualInfeas = !epsDInf,
           stepRule = !stepRuleRef,
           restartScheme = restartScheme,
           ruizIters = !ruizRef,
           usePockChambolle = !l2Ref,
           pockChambolleAlpha = #pockChambolleAlpha d,
           halpernWeight = #halpernWeight d,
           maxIter = !maxIterRef,
           maxKktPasses = !maxKktRef,
           checkInterval = !checkFreqRef,
           limits = lim}
        end)
    end

  (* ================================================================
     5. GlopParameters (glop/parameters.proto)
     ================================================================ *)

  fun checkPosFinite (ctx : string, x : real) : unit =
    if Real.isFinite x andalso x > 0.0 then ()
    else if not (Real.isFinite x) then E.fail (E.NonFiniteInput, ctx ^ " must be finite")
    else E.fail (E.InvalidConfig, ctx ^ " must be positive")

  fun encodeGlopParams (opts : OptLp.options) : Word8Vector.vector =
    let
      val () = checkPosFinite ("tolFeas", #tolFeas opts)
      val () = checkPosFinite ("tolOpt", #tolOpt opts)
      val () = checkPosFinite ("tolGap", #tolGap opts)
      val () =
        if #maxIter opts <= 0 then E.fail (E.InvalidConfig, "maxIter must be positive")
        else if #refactorFreq opts <= 0 then E.fail (E.InvalidConfig, "refactorFreq must be positive")
        else ()
      val (useDual, allowChange, siftingCode) =
        case #method opts of
          OptLp.Sifting => (true, false, 0)        (* ALWAYS_DO *)
        | OptLp.DualSimplex => (true, false, 1)    (* NEVER_DO *)
        | OptLp.PrimalSimplex => (false, false, 1) (* NEVER_DO *)
        | OptLp.Auto => (true, true, 2)            (* LET_SOLVER_DECIDE *)
        | OptLp.Ipm => (false, true, 1)            (* NEVER_DO *)
      val buf = ByteBuf.new 128
      (* Field 10: primal_feasibility_tolerance *)
      val () = PW.pushFieldFloat64 (buf, ii 10, #tolFeas opts)
      (* Field 11: dual_feasibility_tolerance *)
      val () = PW.pushFieldFloat64 (buf, ii 11, #tolOpt opts)
      (* Field 16: use_scaling *)
      val () = PW.pushFieldBool (buf, ii 16, #scale opts)
      (* Field 19: basis_refactorization_period *)
      val () = PW.pushFieldVarint (buf, ii 19, IntInf.min (ii (#refactorFreq opts), maxI32Inf))
      (* Field 22: solution_feasibility_tolerance *)
      val () = PW.pushFieldFloat64 (buf, ii 22, #tolGap opts)
      (* Field 27: max_number_of_iterations (int64) *)
      val () = pushFieldSigned (buf, 27, ii (#maxIter opts))
      (* Field 31: use_dual_simplex *)
      val () = PW.pushFieldBool (buf, ii 31, useDual)
      (* Field 32: allow_simplex_algorithm_change *)
      val () = PW.pushFieldBool (buf, ii 32, allowChange)
      (* Field 34: use_preprocessing *)
      val () = PW.pushFieldBool (buf, ii 34, #presolve opts)
      (* Field 57: scaling_method (RUIZ = 3 when scaling enabled) *)
      val () = if #scale opts then PW.pushFieldVarint (buf, ii 57, ii 3) else ()
      (* Field 65: push_to_vertex *)
      val () = PW.pushFieldBool (buf, ii 65, #crossover opts)
      (* Field 90: use_sifting (SolverBehavior: ALWAYS_DO=0, NEVER_DO=1, LET_SOLVER_DECIDE=2) *)
      val () = PW.pushFieldVarint (buf, ii 90, ii siftingCode)
    in
      ByteBuf.toVector buf
    end

  fun decodeGlopParams (lim : L.t) (bytes : Word8Vector.vector) : OptLp.options =
    let
      val () = L.validate lim
      val pwLim = mkPwLimits (lim, 1024)
      val d = OptLp.defaultOptions
    in
      withPw "decodeGlopParams" (fn () =>
        let
          val tolFeasRef = ref (#tolFeas d)
          val tolOptRef = ref (#tolOpt d)
          val tolGapRef = ref (#tolGap d)
          val scaleRef = ref (#scale d)
          val presolveRef = ref (#presolve d)
          val crossoverRef = ref (#crossover d)
          val maxIterRef = ref (#maxIter d)
          val refactorRef = ref (#refactorFreq d)
          val sawUseDual = ref false
          val useDualRef = ref false
          val allowChangeRef = ref false
          val siftingRef = ref 2 (* LET_SOLVER_DECIDE *)

          fun loop c =
            case PW.readTag pwLim c of
              NONE => ()
            | SOME (fnum, wt, c1) =>
                let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                in
                  case fnInt of
                    10 => (expectWire ("GlopParameters.primal_feasibility_tolerance", wt, PW.Fixed64);
                           let val (x, c2) = PW.readFloat64 c1
                               val () = checkPosFinite ("primal_feasibility_tolerance", x)
                           in tolFeasRef := x; loop c2 end)
                  | 11 => (expectWire ("GlopParameters.dual_feasibility_tolerance", wt, PW.Fixed64);
                           let val (x, c2) = PW.readFloat64 c1
                               val () = checkPosFinite ("dual_feasibility_tolerance", x)
                           in tolOptRef := x; loop c2 end)
                  | 16 => (expectWire ("GlopParameters.use_scaling", wt, PW.Varint);
                           let val (b, c2) = PW.readBool c1 in scaleRef := b; loop c2 end)
                  | 19 => (expectWire ("GlopParameters.basis_refactorization_period", wt, PW.Varint);
                           let
                             val (u, c2) = PW.readVarint c1
                             val k = varintToInt32 ("basis_refactorization_period", u)
                           in
                             if k < 0 then
                               E.fail (E.InvalidConfig, "basis_refactorization_period must be non-negative")
                             else (refactorRef := (if k = 0 then 1 else k); loop c2)
                           end)
                  | 22 => (expectWire ("GlopParameters.solution_feasibility_tolerance", wt, PW.Fixed64);
                           let val (x, c2) = PW.readFloat64 c1
                               val () = checkPosFinite ("solution_feasibility_tolerance", x)
                           in tolGapRef := x; loop c2 end)
                  | 27 => (expectWire ("GlopParameters.max_number_of_iterations", wt, PW.Varint);
                           let val (s, c2) = PW.readSigned64 c1
                           in
                             if IntInf.< (s, zeroInf) then loop c2 (* -1 means no limit *)
                             else if s = zeroInf then (maxIterRef := 1; loop c2)
                             else if IntInf.> (s, maxPlatformInt) then (maxIterRef := maxSafeInt; loop c2)
                             else (maxIterRef := IntInf.toInt s; loop c2)
                           end)
                  | 31 => (expectWire ("GlopParameters.use_dual_simplex", wt, PW.Varint);
                           let val (b, c2) = PW.readBool c1
                           in sawUseDual := true; useDualRef := b; loop c2 end)
                  | 32 => (expectWire ("GlopParameters.allow_simplex_algorithm_change", wt, PW.Varint);
                           let val (b, c2) = PW.readBool c1 in allowChangeRef := b; loop c2 end)
                  | 34 => (expectWire ("GlopParameters.use_preprocessing", wt, PW.Varint);
                           let val (b, c2) = PW.readBool c1 in presolveRef := b; loop c2 end)
                  | 65 => (expectWire ("GlopParameters.push_to_vertex", wt, PW.Varint);
                           let val (b, c2) = PW.readBool c1 in crossoverRef := b; loop c2 end)
                  | 90 => (expectWire ("GlopParameters.use_sifting", wt, PW.Varint);
                           let
                             val (u, c2) = PW.readVarint c1
                             val k = varintToInt32 ("use_sifting", u)
                           in
                             if k < 0 orelse k > 2 then
                               E.fail (E.CodecError, "unknown GlopParameters.SolverBehavior enum " ^ Int.toString k)
                             else (siftingRef := k; loop c2)
                           end)
                  | _ => loop (PW.skipField (pwLim, 1, wt, c1))
                end

          val () = loop (PW.fromVector pwLim bytes)
          val method =
            if !siftingRef = 0 then OptLp.Sifting
            else if !allowChangeRef andalso !siftingRef = 2 then OptLp.Auto
            else if !allowChangeRef andalso not (!useDualRef) andalso !siftingRef = 1 then OptLp.Ipm
            else if !sawUseDual then
              (if !useDualRef then OptLp.DualSimplex else OptLp.PrimalSimplex)
            else OptLp.Auto
        in
          {method = method,
           presolve = !presolveRef,
           scale = !scaleRef,
           crossover = !crossoverRef,
           tolFeas = !tolFeasRef,
           tolOpt = !tolOptRef,
           tolGap = !tolGapRef,
           maxIter = !maxIterRef,
           refactorFreq = !refactorRef,
           limits = lim}
        end)
    end

  (* ================================================================
     6. MathOpt Proto3 Types & Shared Sparse Container Helpers
     ================================================================ *)

  datatype mathopt_feasibility =
      FeasUnspecified
    | FeasUndetermined
    | FeasFeasible
    | FeasInfeasible

  datatype mathopt_limit =
      LimitUnspecified
    | LimitUndetermined
    | LimitIteration
    | LimitTime
    | LimitNode
    | LimitSolution
    | LimitMemory
    | LimitObjective
    | LimitNorm
    | LimitInterrupted
    | LimitSlowProgress
    | LimitOther
    | LimitCutoff

  type mathopt_new_var = {
    id : int,
    name : string,
    lower : real,
    upper : real,
    kind : M.var_kind
  }

  type mathopt_new_lin_con = {
    id : int,
    name : string,
    lower : real,
    upper : real
  }

  type mathopt_quad_con_raw = {
    name : string,
    lower : real,
    upper : real,
    lin : (int * real) list,
    quad : (int * int * real) list
  }

  type mathopt_soc_con_raw = {
    name : string,
    upperBound : (int * real) list * real,
    args : ((int * real) list * real) list
  }

  type mathopt_aux_obj_update = {
    senseUpdate : M.sense option,
    offsetUpdate : real option,
    linUpdates : (int * real) list,
    priorityUpdate : int option
  }

  type mathopt_update = {
    deletedVars : int list,
    deletedLinCons : int list,
    varLowerUpdates : (int * real) list,
    varUpperUpdates : (int * real) list,
    varIntUpdates : (int * bool) list,
    linConLowerUpdates : (int * real) list,
    linConUpperUpdates : (int * real) list,
    newVars : mathopt_new_var list,
    newLinCons : mathopt_new_lin_con list,
    objSenseUpdate : M.sense option,
    objOffsetUpdate : real option,
    objLinUpdates : (int * real) list,
    objQuadUpdates : (int * int * real) list,
    objPriorityUpdate : int option,
    matrixUpdates : (int * int * real) list,
    deletedQuadCons : int list,
    newQuadCons : (int * mathopt_quad_con_raw) list,
    deletedSocCons : int list,
    newSocCons : (int * mathopt_soc_con_raw) list,
    deletedSos1Cons : int list,
    newSos1Cons : (int * M.sos_con) list,
    deletedSos2Cons : int list,
    newSos2Cons : (int * M.sos_con) list,
    deletedIndicatorCons : int list,
    newIndicatorCons : (int * M.indicator_con) list,
    deletedAuxObjs : int list,
    newAuxObjs : (int * M.aux_objective) list,
    auxObjUpdates : (int * mathopt_aux_obj_update) list
  }

  type mathopt_primal_solution = {
    variableValues : (int * real) list,
    objectiveValue : real,
    auxObjectiveValues : (int * real) list,
    feasibilityStatus : mathopt_feasibility
  }

  type mathopt_dual_solution = {
    dualValues : (int * real) list,
    reducedCosts : (int * real) list,
    quadDualValues : (int * real) list,
    objectiveValue : real option,
    feasibilityStatus : mathopt_feasibility
  }

  type mathopt_basis = {
    constraintStatus : (int * OptLp.basis_status) list,
    variableStatus : (int * OptLp.basis_status) list,
    basicDualFeasibility : mathopt_feasibility
  }

  type mathopt_solution = {
    primal : mathopt_primal_solution option,
    dual : mathopt_dual_solution option,
    basis : mathopt_basis option
  }

  type mathopt_dual_ray = {
    dualValues : (int * real) list,
    reducedCosts : (int * real) list
  }

  type mathopt_result = {
    status : M.status,
    limit : mathopt_limit,
    detail : string,
    primalStatus : mathopt_feasibility,
    dualStatus : mathopt_feasibility,
    primalOrDualInfeasible : bool,
    primalBound : real,
    dualBound : real,
    solutions : mathopt_solution list,
    primalRays : ((int * real) list) list,
    dualRays : mathopt_dual_ray list,
    solveTimeSec : real,
    simplexIterations : int,
    barrierIterations : int,
    firstOrderIterations : int,
    nodeCount : int
  }

  type mathopt_model_subset = {
    varBounds : (int * OptIis.bound_side) list,
    varIntegrality : int list,
    linCons : (int * OptIis.bound_side) list,
    quadCons : (int * OptIis.bound_side) list,
    socCons : int list,
    sos1Cons : int list,
    sos2Cons : int list,
    indicatorCons : int list
  }

  type mathopt_iis = {
    feasibility : mathopt_feasibility,
    subset : mathopt_model_subset,
    isMinimal : bool
  }

  val emptyMathOptUpdate : mathopt_update = {
    deletedVars = [],
    deletedLinCons = [],
    varLowerUpdates = [],
    varUpperUpdates = [],
    varIntUpdates = [],
    linConLowerUpdates = [],
    linConUpperUpdates = [],
    newVars = [],
    newLinCons = [],
    objSenseUpdate = NONE,
    objOffsetUpdate = NONE,
    objLinUpdates = [],
    objQuadUpdates = [],
    objPriorityUpdate = NONE,
    matrixUpdates = [],
    deletedQuadCons = [],
    newQuadCons = [],
    deletedSocCons = [],
    newSocCons = [],
    deletedSos1Cons = [],
    newSos1Cons = [],
    deletedSos2Cons = [],
    newSos2Cons = [],
    deletedIndicatorCons = [],
    newIndicatorCons = [],
    deletedAuxObjs = [],
    newAuxObjs = [],
    auxObjUpdates = []
  }

  val maxI64Inf : IntInf.int = IntInf.- (twoPow63, oneInf)

  fun checkNonNegId (ctx : string, id : int) : unit =
    if id < 0 then E.fail (E.InvalidModel, ctx ^ " id must be non-negative")
    else ()

  fun varintToMathOptId (ctx : string, u : IntInf.int) : IntInf.int =
    let val s = varintToSigned64 u
    in
      if IntInf.< (s, zeroInf) orelse IntInf.>= (s, maxI64Inf) then
        E.fail (E.CodecError, ctx ^ ": id out of [0, max(int64)) range")
      else s
    end

  fun idInfToInt (ctx : string, id : IntInf.int) : int =
    if IntInf.< (id, zeroInf) orelse IntInf.> (id, maxPlatformInt) then
      E.fail (E.CodecError, ctx ^ ": id exceeds platform int range")
    else IntInf.toInt id

  fun varintToNonNegInt (ctx : string, u : IntInf.int) : int =
    let val s = varintToSigned64 u
    in
      if IntInf.< (s, zeroInf) then
        E.fail (E.CodecError, ctx ^ ": expected non-negative int64")
      else if IntInf.> (s, maxPlatformInt) then maxSafeInt
      else IntInf.toInt s
    end

  fun checkLowerBoundVal (ctx : string, x : real) : unit =
    if Real.isNan x then E.fail (E.NonFiniteInput, ctx ^ " contains NaN")
    else if isPosInf x then E.fail (E.InvalidModel, ctx ^ " lower bound cannot be +inf")
    else ()

  fun checkUpperBoundVal (ctx : string, x : real) : unit =
    if Real.isNan x then E.fail (E.NonFiniteInput, ctx ^ " contains NaN")
    else if isNegInf x then E.fail (E.InvalidModel, ctx ^ " upper bound cannot be -inf")
    else ()

  fun findIdInf (ids : IntInf.int vector, target : IntInf.int) : int option =
    let
      fun go (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val v = Vector.sub (ids, mid)
          in
            case IntInf.compare (target, v) of
              EQUAL => SOME mid
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length ids - 1)
    end

  fun resolveIdInf (ctx : string, ids : IntInf.int vector, target : IntInf.int) : int =
    case findIdInf (ids, target) of
      SOME idx => idx
    | NONE => E.fail (E.CodecError, ctx ^ ": unknown id " ^ IntInf.toString target)

  fun checkStrictlyIncreasingIds (ctx : string, ids : IntInf.int list) : unit =
    let
      fun go [] = ()
        | go [_] = ()
        | go (a :: (rest as b :: _)) =
            if IntInf.<= (b, a) then
              E.fail (E.CodecError, ctx ^ ": ids must be strictly increasing")
            else go rest
    in
      go ids
    end

  fun checkRowMajorTriples (ctx : string, upperTri : bool,
                            trips : (IntInf.int * IntInf.int * real) list) : unit =
    let
      fun checkOne (r, c) =
        if upperTri andalso IntInf.> (r, c) then
          E.fail (E.CodecError, ctx ^ ": quadratic matrix must be upper triangular (row <= col)")
        else ()
      fun go [] = ()
        | go [(r, c, _)] = checkOne (r, c)
        | go ((r1, c1, _) :: (rest as (r2, c2, _) :: _)) =
            (checkOne (r1, c1);
             if IntInf.< (r1, r2) orelse (r1 = r2 andalso IntInf.< (c1, c2)) then go rest
             else E.fail (E.CodecError, ctx ^ ": matrix entries must be in strict row-major order"))
    in
      go trips
    end

  fun pushPackedInt64 (buf : ByteBuf.t, fnum : int, xs : int list) : unit =
    case xs of
      [] => ()
    | _ =>
        let
          val sub = ByteBuf.new (Int.max (16, List.length xs * 2))
          val () = List.app (fn k => pushSignedVarint (sub, ii k)) xs
        in
          PW.pushFieldBytes (buf, ii fnum, ByteBuf.toVector sub)
        end

  fun pushPackedBoolList (buf : ByteBuf.t, fnum : int, xs : bool list) : unit =
    case xs of
      [] => ()
    | _ =>
        let
          val sub = ByteBuf.new (Int.max (16, List.length xs))
          val () = List.app (fn b => PW.pushVarint (sub, if b then oneInf else zeroInf)) xs
        in
          PW.pushFieldBytes (buf, ii fnum, ByteBuf.toVector sub)
        end

  fun pushMapEntryBytes (buf : ByteBuf.t, mapField : int, key : int, valBytes : Word8Vector.vector) : unit =
    let
      val () = checkNonNegId ("map key", key)
      val sub = ByteBuf.new (Word8Vector.length valBytes + 16)
      val () = PW.pushFieldVarint (sub, ii 1, ii key)
      val () = PW.pushFieldBytes (sub, ii 2, valBytes)
    in
      PW.pushFieldBytes (buf, ii mapField, ByteBuf.toVector sub)
    end

  fun pushMapEntryDouble (buf : ByteBuf.t, mapField : int, key : int, x : real) : unit =
    let
      val () = checkNonNegId ("map key", key)
      val () = checkFinite ("map value", x)
      val sub = ByteBuf.new 20
      val () = PW.pushFieldVarint (sub, ii 1, ii key)
      val () = PW.pushFieldFloat64 (sub, ii 2, x)
    in
      PW.pushFieldBytes (buf, ii mapField, ByteBuf.toVector sub)
    end

  fun readRepIds (lim : L.t, cap : int, ctx : string, wt : PW.wire_type, c1 : PW.cursor,
                  outRev : IntInf.int list ref, cnt : int ref) : PW.cursor =
    case wt of
      PW.Bytes =>
        let
          val capLim = mkPwLimits (lim, Int.max (1, cap - !cnt))
          val (vs, c2) = PW.readPackedVarints capLim c1
          val k = Vector.length vs
        in
          if !cnt + k > cap then
            E.fail (E.LimitExceeded, ctx ^ " exceeds limit")
          else
            (Vector.app (fn u => outRev := varintToMathOptId (ctx, u) :: !outRev) vs;
             cnt := !cnt + k;
             c2)
        end
    | PW.Varint =>
        if !cnt + 1 > cap then
          E.fail (E.LimitExceeded, ctx ^ " exceeds limit")
        else
          let
            val (u, c2) = PW.readVarint c1
          in
            outRev := varintToMathOptId (ctx, u) :: !outRev;
            cnt := !cnt + 1;
            c2
          end
    | _ => E.fail (E.CodecError, ctx ^ ": invalid wire type for repeated int64")

  fun readRepDoubles (lim : L.t, cap : int, ctx : string, requireFinite : bool,
                      wt : PW.wire_type, c1 : PW.cursor,
                      outRev : real list ref, cnt : int ref) : PW.cursor =
    let
      fun chk x = if requireFinite then checkFinite (ctx, x) else checkNotNan (ctx, x)
    in
      case wt of
        PW.Bytes =>
          let
            val capLim = mkPwLimits (lim, Int.max (1, cap - !cnt))
            val (vs, c2) = PW.readPackedFloat64 capLim c1
            val k = Vector.length vs
          in
            if !cnt + k > cap then
              E.fail (E.LimitExceeded, ctx ^ " exceeds limit")
            else
              (Vector.app (fn x => (chk x; outRev := x :: !outRev)) vs;
               cnt := !cnt + k;
               c2)
          end
      | PW.Fixed64 =>
          if !cnt + 1 > cap then
            E.fail (E.LimitExceeded, ctx ^ " exceeds limit")
          else
            let
              val (x, c2) = PW.readFloat64 c1
              val () = chk x
            in
              outRev := x :: !outRev;
              cnt := !cnt + 1;
              c2
            end
      | _ => E.fail (E.CodecError, ctx ^ ": invalid wire type for repeated double")
    end

  fun readRepBools (lim : L.t, cap : int, ctx : string, wt : PW.wire_type, c1 : PW.cursor,
                    outRev : bool list ref, cnt : int ref) : PW.cursor =
    case wt of
      PW.Bytes =>
        let
          val capLim = mkPwLimits (lim, Int.max (1, cap - !cnt))
          val (vs, c2) = PW.readPackedVarints capLim c1
          val k = Vector.length vs
        in
          if !cnt + k > cap then
            E.fail (E.LimitExceeded, ctx ^ " exceeds limit")
          else
            (Vector.app (fn u => outRev := (u <> zeroInf) :: !outRev) vs;
             cnt := !cnt + k;
             c2)
        end
    | PW.Varint =>
        if !cnt + 1 > cap then
          E.fail (E.LimitExceeded, ctx ^ " exceeds limit")
        else
          let
            val (b, c2) = PW.readBool c1
          in
            outRev := b :: !outRev;
            cnt := !cnt + 1;
            c2
          end
    | _ => E.fail (E.CodecError, ctx ^ ": invalid wire type for repeated bool")

  fun readRepEnums (lim : L.t, cap : int, ctx : string, wt : PW.wire_type, c1 : PW.cursor,
                    outRev : int list ref, cnt : int ref) : PW.cursor =
    case wt of
      PW.Bytes =>
        let
          val capLim = mkPwLimits (lim, Int.max (1, cap - !cnt))
          val (vs, c2) = PW.readPackedVarints capLim c1
          val k = Vector.length vs
        in
          if !cnt + k > cap then
            E.fail (E.LimitExceeded, ctx ^ " exceeds limit")
          else
            (Vector.app (fn u => outRev := varintToInt32 (ctx, u) :: !outRev) vs;
             cnt := !cnt + k;
             c2)
        end
    | PW.Varint =>
        if !cnt + 1 > cap then
          E.fail (E.LimitExceeded, ctx ^ " exceeds limit")
        else
          let
            val (u, c2) = PW.readVarint c1
          in
            outRev := varintToInt32 (ctx, u) :: !outRev;
            cnt := !cnt + 1;
            c2
          end
    | _ => E.fail (E.CodecError, ctx ^ ": invalid wire type for repeated enum")

  (* Protobuf map entries: last duplicate key wins; return sorted ascending by key. *)
  fun sortAndDedupMapEntries (entriesRev : (IntInf.int * 'a) list) : (IntInf.int * 'a) list =
    let
      val indexed =
        let
          fun tag ([], _, acc) = acc
            | tag ((k, v) :: rest, seq, acc) = tag (rest, seq + 1, (k, seq, v) :: acc)
        in tag (List.rev entriesRev, 0, []) end
      val sorted =
        ListSort.sort (fn ((k1, s1, _), (k2, s2, _)) =>
          case IntInf.compare (k1, k2) of
            EQUAL => Int.compare (s1, s2)
          | ord => ord) indexed
      fun keepLast ([], acc) = List.rev acc
        | keepLast ([(k, _, v)], acc) = List.rev ((k, v) :: acc)
        | keepLast ((k1, _, v1) :: (rest as (k2, _, _) :: _), acc) =
            if k1 = k2 then keepLast (rest, acc)
            else keepLast (rest, (k1, v1) :: acc)
    in
      keepLast (sorted, [])
    end

  fun decodeMapEntrySub (pwLim : PW.limits, ctx : string, depth : int, c0 : PW.cursor,
                         decodeVal : PW.cursor -> 'a) : IntInf.int * 'a =
    let
      val keyRef = ref zeroInf
      val valOpt = ref (NONE : 'a option)
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire (ctx ^ ".key", wt, PW.Varint);
                      let val (u, c2) = PW.readVarint c1
                      in keyRef := varintToMathOptId (ctx ^ ".key", u); loop c2 end)
              | 2 => (expectWire (ctx ^ ".value", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val v = decodeVal sub
                      in valOpt := SOME v; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
      val v =
        case !valOpt of
          SOME x => x
        | NONE => decodeVal (PW.fromVector pwLim (Word8Vector.fromList []))
    in
      (!keyRef, v)
    end

  fun decodeMapEntryDouble (pwLim : PW.limits, ctx : string, depth : int, c0 : PW.cursor) : IntInf.int * real =
    let
      val keyRef = ref zeroInf
      val valRef = ref 0.0
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire (ctx ^ ".key", wt, PW.Varint);
                      let val (u, c2) = PW.readVarint c1
                      in keyRef := varintToMathOptId (ctx ^ ".key", u); loop c2 end)
              | 2 => (expectWire (ctx ^ ".value", wt, PW.Fixed64);
                      let
                        val (x, c2) = PW.readFloat64 c1
                        val () = checkFinite (ctx ^ ".value", x)
                      in valRef := x; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
    in
      (!keyRef, !valRef)
    end

  fun canonicalizeDoublePairs (ctx : string, requireFinite : bool, keepZeros : bool,
                               pairs : (int * real) list) : (int * real) list =
    let
      val m =
        List.foldl (fn ((j, v), acc) =>
          (checkNonNegId (ctx, j);
           if requireFinite then checkFinite (ctx, v) else checkNotNan (ctx, v);
           if keepZeros then IntMap.insert (acc, j, v)
           else IntMap.insertWith (fn (a, b) => a + b) (acc, j, v)))
          IntMap.empty pairs
      val ls = IntMap.toList m
    in
      if keepZeros then ls
      else List.filter (fn (_, v) => Real.!= (v, 0.0)) ls
    end

  fun encodeSparseDoubleVec (ctx : string, requireFinite : bool, keepZeros : bool,
                             pairs : (int * real) list) : Word8Vector.vector =
    let
      val canon = canonicalizeDoublePairs (ctx, requireFinite, keepZeros, pairs)
      val buf = ByteBuf.new (Int.max (16, List.length canon * 12))
      val ids = List.map #1 canon
      val vals = List.map #2 canon
      val () = pushPackedInt64 (buf, 1, ids)
      val () = pushPackedDoubleList (buf, 2, vals)
    in
      ByteBuf.toVector buf
    end

  fun decodeSparseDoubleVec (lim : L.t, cap : int, ctx : string, requireFinite : bool,
                             depth : int, c0 : PW.cursor) : (IntInf.int * real) list * int =
    let
      val baseLim = mkPwLimits (lim, Int.max (1, cap))
      val idsRev = ref ([] : IntInf.int list)
      val idCnt = ref 0
      val valsRev = ref ([] : real list)
      val valCnt = ref 0
      fun loop c =
        case PW.readTag baseLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => loop (readRepIds (lim, cap, ctx ^ ".ids", wt, c1, idsRev, idCnt))
              | 2 => loop (readRepDoubles (lim, cap, ctx ^ ".values", requireFinite, wt, c1, valsRev, valCnt))
              | _ => loop (PW.skipField (baseLim, depth, wt, c1))
            end
      val () = loop c0
      val () =
        if !idCnt <> !valCnt then
          E.fail (E.CodecError, ctx ^ ": ids length does not match values length")
        else ()
      val ids = List.rev (!idsRev)
      val vals = List.rev (!valsRev)
      val () = checkStrictlyIncreasingIds (ctx, ids)
      fun zipPair ([], [], acc) = List.rev acc
        | zipPair (i :: is, v :: vs, acc) = zipPair (is, vs, (i, v) :: acc)
        | zipPair _ = E.fail (E.CodecError, ctx ^ ": length mismatch")
    in
      (zipPair (ids, vals, []), !idCnt)
    end

  fun encodeSparseBoolVec (ctx : string, pairs : (int * bool) list) : Word8Vector.vector =
    let
      val m =
        List.foldl (fn ((j, b), acc) => (checkNonNegId (ctx, j); IntMap.insert (acc, j, b)))
          IntMap.empty pairs
      val ls = IntMap.toList m
      val buf = ByteBuf.new (Int.max (16, List.length ls * 4))
      val () = pushPackedInt64 (buf, 1, List.map #1 ls)
      val () = pushPackedBoolList (buf, 2, List.map #2 ls)
    in
      ByteBuf.toVector buf
    end

  fun decodeSparseBoolVec (lim : L.t, cap : int, ctx : string, depth : int,
                           c0 : PW.cursor) : (IntInf.int * bool) list * int =
    let
      val baseLim = mkPwLimits (lim, Int.max (1, cap))
      val idsRev = ref ([] : IntInf.int list)
      val idCnt = ref 0
      val valsRev = ref ([] : bool list)
      val valCnt = ref 0
      fun loop c =
        case PW.readTag baseLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => loop (readRepIds (lim, cap, ctx ^ ".ids", wt, c1, idsRev, idCnt))
              | 2 => loop (readRepBools (lim, cap, ctx ^ ".values", wt, c1, valsRev, valCnt))
              | _ => loop (PW.skipField (baseLim, depth, wt, c1))
            end
      val () = loop c0
      val () =
        if !idCnt <> !valCnt then
          E.fail (E.CodecError, ctx ^ ": ids length does not match values length")
        else ()
      val ids = List.rev (!idsRev)
      val vals = List.rev (!valsRev)
      val () = checkStrictlyIncreasingIds (ctx, ids)
      fun zipPair ([], [], acc) = List.rev acc
        | zipPair (i :: is, v :: vs, acc) = zipPair (is, vs, (i, v) :: acc)
        | zipPair _ = E.fail (E.CodecError, ctx ^ ": length mismatch")
    in
      (zipPair (ids, vals, []), !idCnt)
    end

  fun canonicalizeMatrixTriples (ctx : string, keepZeros : bool, upperTri : bool,
                                 trips : (int * int * real) list) : (int * int * real) list =
    let
      val rowsMap =
        List.foldl (fn ((r, c, v), acc) =>
          (checkNonNegId (ctx ^ " row", r);
           checkNonNegId (ctx ^ " col", c);
           if upperTri andalso r > c then
             E.fail (E.InvalidModel, ctx ^ " quadratic entry must satisfy row <= col")
           else ();
           checkFinite (ctx, v);
           let
             val row = case IntMap.find (acc, r) of SOME rm => rm | NONE => IntMap.empty
             val row' =
               if keepZeros then IntMap.insert (row, c, v)
               else IntMap.insertWith (fn (a, b) => a + b) (row, c, v)
           in
             IntMap.insert (acc, r, row')
           end))
          IntMap.empty trips
      val outRev =
        IntMap.foldli (fn (r, row, acc) =>
          IntMap.foldli (fn (c, v, acc2) =>
            if keepZeros orelse Real.!= (v, 0.0) then (r, c, v) :: acc2 else acc2)
            acc row)
          [] rowsMap
    in
      List.rev outRev
    end

  fun encodeSparseDoubleMat (ctx : string, keepZeros : bool, upperTri : bool,
                             trips : (int * int * real) list) : Word8Vector.vector =
    let
      val canon = canonicalizeMatrixTriples (ctx, keepZeros, upperTri, trips)
      val buf = ByteBuf.new (Int.max (16, List.length canon * 14))
      val () = pushPackedInt64 (buf, 1, List.map #1 canon)
      val () = pushPackedInt64 (buf, 2, List.map #2 canon)
      val () = pushPackedDoubleList (buf, 3, List.map #3 canon)
    in
      ByteBuf.toVector buf
    end

  fun decodeSparseDoubleMat (lim : L.t, cap : int, ctx : string, upperTri : bool,
                             depth : int, c0 : PW.cursor) : (IntInf.int * IntInf.int * real) list * int =
    let
      val baseLim = mkPwLimits (lim, Int.max (1, cap))
      val rRev = ref ([] : IntInf.int list)
      val rCnt = ref 0
      val cRev = ref ([] : IntInf.int list)
      val cCnt = ref 0
      val vRev = ref ([] : real list)
      val vCnt = ref 0
      fun loop c =
        case PW.readTag baseLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => loop (readRepIds (lim, cap, ctx ^ ".row_ids", wt, c1, rRev, rCnt))
              | 2 => loop (readRepIds (lim, cap, ctx ^ ".column_ids", wt, c1, cRev, cCnt))
              | 3 => loop (readRepDoubles (lim, cap, ctx ^ ".coefficients", true, wt, c1, vRev, vCnt))
              | _ => loop (PW.skipField (baseLim, depth, wt, c1))
            end
      val () = loop c0
      val () =
        if !rCnt <> !cCnt orelse !rCnt <> !vCnt then
          E.fail (E.CodecError, ctx ^ ": row_ids/column_ids/coefficients lengths do not match")
        else ()
      fun zip3 ([], [], [], acc) = List.rev acc
        | zip3 (r :: rs, col :: cols, v :: vs, acc) = zip3 (rs, cols, vs, (r, col, v) :: acc)
        | zip3 _ = E.fail (E.CodecError, ctx ^ ": matrix length mismatch")
      val trips = zip3 (List.rev (!rRev), List.rev (!cRev), List.rev (!vRev), [])
      val () = checkRowMajorTriples (ctx, upperTri, trips)
    in
      (trips, !rCnt)
    end

  fun encodeLinearExpr (ctx : string, terms : (int * real) list, offset : real) : Word8Vector.vector =
    let
      val () = checkFinite (ctx ^ ".offset", offset)
      val canon = canonicalizeDoublePairs (ctx, true, false, terms)
      val buf = ByteBuf.new (Int.max (16, List.length canon * 12 + 12))
      val () = pushPackedInt64 (buf, 1, List.map #1 canon)
      val () = pushPackedDoubleList (buf, 2, List.map #2 canon)
      val () = if Real.!= (offset, 0.0) then PW.pushFieldFloat64 (buf, ii 3, offset) else ()
    in
      ByteBuf.toVector buf
    end

  fun decodeLinearExpr (lim : L.t, cap : int, ctx : string, depth : int,
                        c0 : PW.cursor) : ((IntInf.int * real) list * real) * int =
    let
      val baseLim = mkPwLimits (lim, Int.max (1, cap))
      val idsRev = ref ([] : IntInf.int list)
      val idCnt = ref 0
      val valsRev = ref ([] : real list)
      val valCnt = ref 0
      val offRef = ref 0.0
      fun loop c =
        case PW.readTag baseLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => loop (readRepIds (lim, cap, ctx ^ ".ids", wt, c1, idsRev, idCnt))
              | 2 => loop (readRepDoubles (lim, cap, ctx ^ ".coefficients", true, wt, c1, valsRev, valCnt))
              | 3 => (expectWire (ctx ^ ".offset", wt, PW.Fixed64);
                      let
                        val (x, c2) = PW.readFloat64 c1
                        val () = checkFinite (ctx ^ ".offset", x)
                      in offRef := x; loop c2 end)
              | _ => loop (PW.skipField (baseLim, depth, wt, c1))
            end
      val () = loop c0
      val () =
        if !idCnt <> !valCnt then
          E.fail (E.CodecError, ctx ^ ": ids length does not match coefficients length")
        else ()
      val ids = List.rev (!idsRev)
      val vals = List.rev (!valsRev)
      val () = checkStrictlyIncreasingIds (ctx, ids)
      fun zipPair ([], [], acc) = List.rev acc
        | zipPair (i :: is, v :: vs, acc) = zipPair (is, vs, (i, v) :: acc)
        | zipPair _ = E.fail (E.CodecError, ctx ^ ": length mismatch")
    in
      ((zipPair (ids, vals, []), !offRef), !idCnt)
    end

  (* Convert symmetric OptModel Hessian Q (0.5 x^T Q x) to upper-triangular MathOpt terms *)
  fun symMatToUpperTerms (ctx : string, qMat : SparseMat.f64) : (int * int * real) list =
    let
      val csr = SparseMat.toCsr qMat
      val m = SparseMat.rows csr
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val vv = SparseMat.valuesReal csr
      val acc = ref ([] : (int * int * real) list)
      fun rowLoop r =
        if r >= m then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun colLoop p =
              if p >= e then ()
              else
                let
                  val c = Vector.sub (ci, p)
                  val v = RealVector.sub (vv, p)
                in
                  checkFinite (ctx, v);
                  if r <= c andalso Real.!= (v, 0.0) then
                    let val tc = if r = c then 0.5 * v else v
                    in acc := (r, c, tc) :: !acc end
                  else ();
                  colLoop (p + 1)
                end
          in
            colLoop s;
            rowLoop (r + 1)
          end
      val () = rowLoop 0
    in
      List.rev (!acc)
    end

  (* Convert upper-triangular MathOpt terms (i <= j) to symmetric OptModel SparseMat Q for 0.5 x^T Q x *)
  fun upperTermsToSymMat (n : int, terms : (int * int * real) list) : SparseMat.f64 =
    let
      val trips =
        List.foldl (fn ((i, j, c), acc) =>
          if i = j then (i, i, 2.0 * c) :: acc
          else (i, j, c) :: (j, i, c) :: acc)
          [] terms
    in
      SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = trips}
    end

  (* ================================================================
     7. MathOpt ModelProto (ortools/math_opt/model.proto)
     ================================================================ *)

  type raw_mo_vars = {
    ids : IntInf.int list,
    lowers : real list,
    uppers : real list,
    ints : bool list,
    names : string list
  }

  type raw_mo_lin_cons = {
    ids : IntInf.int list,
    lowers : real list,
    uppers : real list,
    names : string list
  }

  type raw_mo_obj = {
    maximize : bool,
    offset : real,
    lin : (IntInf.int * real) list,
    quad : (IntInf.int * IntInf.int * real) list,
    name : string,
    priority : int
  }

  type raw_mo_quad_con = {
    lin : (IntInf.int * real) list,
    quad : (IntInf.int * IntInf.int * real) list,
    lower : real,
    upper : real,
    name : string
  }

  type raw_mo_soc_con = {
    upperBound : (IntInf.int * real) list * real,
    args : ((IntInf.int * real) list * real) list,
    name : string
  }

  type raw_mo_sos_con = {
    exprs : ((IntInf.int * real) list * real) list,
    weights : real list,
    name : string
  }

  type raw_mo_ind_con = {
    indicatorId : IntInf.int option,
    expr : (IntInf.int * real) list,
    lower : real,
    upper : real,
    name : string,
    activateOnZero : bool
  }

  fun encodeVariablesProto (vars : {id : int, name : string, lower : real, upper : real, isInt : bool} list)
      : Word8Vector.vector =
    case vars of
      [] => Word8Vector.fromList []
    | _ =>
        let
          val buf = ByteBuf.new (Int.max (32, List.length vars * 24))
          val ids = List.map #id vars
          val los = List.map (fn v => (checkBoundPair ("VariablesProto", #lower v, #upper v); #lower v)) vars
          val his = List.map #upper vars
          val ints = List.map #isInt vars
          val hasNames = List.exists (fn v => #name v <> "") vars
          val () = pushPackedInt64 (buf, 1, ids)
          val () = pushPackedDoubleList (buf, 2, los)
          val () = pushPackedDoubleList (buf, 3, his)
          val () = pushPackedBoolList (buf, 4, ints)
          val () =
            if hasNames then
              List.app (fn v => PW.pushFieldString (buf, ii 5, #name v)) vars
            else ()
        in
          ByteBuf.toVector buf
        end

  fun decodeVariablesProto (lim : L.t, cap : int, ctx : string, depth : int,
                            c0 : PW.cursor) : raw_mo_vars =
    let
      val baseLim = mkPwLimits (lim, Int.max (1, cap))
      val idsRev = ref ([] : IntInf.int list)
      val idCnt = ref 0
      val loRev = ref ([] : real list)
      val loCnt = ref 0
      val hiRev = ref ([] : real list)
      val hiCnt = ref 0
      val intRev = ref ([] : bool list)
      val intCnt = ref 0
      val nameRev = ref ([] : string list)
      val nameCnt = ref 0
      fun loop c =
        case PW.readTag baseLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => loop (readRepIds (lim, cap, ctx ^ ".ids", wt, c1, idsRev, idCnt))
              | 2 => loop (readRepDoubles (lim, cap, ctx ^ ".lower_bounds", false, wt, c1, loRev, loCnt))
              | 3 => loop (readRepDoubles (lim, cap, ctx ^ ".upper_bounds", false, wt, c1, hiRev, hiCnt))
              | 4 => loop (readRepBools (lim, cap, ctx ^ ".integers", wt, c1, intRev, intCnt))
              | 5 => (expectWire (ctx ^ ".names", wt, PW.Bytes);
                      if !nameCnt + 1 > cap then
                        E.fail (E.LimitExceeded, ctx ^ ".names exceeds maxVars")
                      else
                        let val (s, c2) = PW.readString baseLim c1
                        in nameRev := s :: !nameRev; nameCnt := !nameCnt + 1; loop c2 end)
              | _ => loop (PW.skipField (baseLim, depth, wt, c1))
            end
      val () = loop c0
      val n = !idCnt
      val () =
        if !loCnt <> n orelse !hiCnt <> n orelse !intCnt <> n then
          E.fail (E.CodecError, ctx ^ ": parallel variable arrays must match ids length")
        else if !nameCnt <> 0 andalso !nameCnt <> n then
          E.fail (E.CodecError, ctx ^ ": names length must be 0 or match ids length")
        else ()
      val ids = List.rev (!idsRev)
      val los = List.rev (!loRev)
      val his = List.rev (!hiRev)
      val () = checkStrictlyIncreasingIds (ctx, ids)
      fun chkBounds ([], []) = ()
        | chkBounds (l :: ls, h :: hs) = (checkBoundPair (ctx, l, h); chkBounds (ls, hs))
        | chkBounds _ = ()
      val () = chkBounds (los, his)
    in
      {ids = ids, lowers = los, uppers = his,
       ints = List.rev (!intRev), names = List.rev (!nameRev)}
    end

  fun encodeLinConsProto (cons : {id : int, name : string, lower : real, upper : real} list)
      : Word8Vector.vector =
    case cons of
      [] => Word8Vector.fromList []
    | _ =>
        let
          val buf = ByteBuf.new (Int.max (32, List.length cons * 24))
          val ids = List.map #id cons
          val los = List.map (fn c => (checkBoundPair ("LinearConstraintsProto", #lower c, #upper c); #lower c)) cons
          val his = List.map #upper cons
          val hasNames = List.exists (fn c => #name c <> "") cons
          val () = pushPackedInt64 (buf, 1, ids)
          val () = pushPackedDoubleList (buf, 2, los)
          val () = pushPackedDoubleList (buf, 3, his)
          val () =
            if hasNames then
              List.app (fn c => PW.pushFieldString (buf, ii 4, #name c)) cons
            else ()
        in
          ByteBuf.toVector buf
        end

  fun decodeLinConsProto (lim : L.t, cap : int, ctx : string, depth : int,
                          c0 : PW.cursor) : raw_mo_lin_cons =
    let
      val baseLim = mkPwLimits (lim, Int.max (1, cap))
      val idsRev = ref ([] : IntInf.int list)
      val idCnt = ref 0
      val loRev = ref ([] : real list)
      val loCnt = ref 0
      val hiRev = ref ([] : real list)
      val hiCnt = ref 0
      val nameRev = ref ([] : string list)
      val nameCnt = ref 0
      fun loop c =
        case PW.readTag baseLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => loop (readRepIds (lim, cap, ctx ^ ".ids", wt, c1, idsRev, idCnt))
              | 2 => loop (readRepDoubles (lim, cap, ctx ^ ".lower_bounds", false, wt, c1, loRev, loCnt))
              | 3 => loop (readRepDoubles (lim, cap, ctx ^ ".upper_bounds", false, wt, c1, hiRev, hiCnt))
              | 4 => (expectWire (ctx ^ ".names", wt, PW.Bytes);
                      if !nameCnt + 1 > cap then
                        E.fail (E.LimitExceeded, ctx ^ ".names exceeds maxCons")
                      else
                        let val (s, c2) = PW.readString baseLim c1
                        in nameRev := s :: !nameRev; nameCnt := !nameCnt + 1; loop c2 end)
              | _ => loop (PW.skipField (baseLim, depth, wt, c1))
            end
      val () = loop c0
      val m = !idCnt
      val () =
        if !loCnt <> m orelse !hiCnt <> m then
          E.fail (E.CodecError, ctx ^ ": parallel linear constraint arrays must match ids length")
        else if !nameCnt <> 0 andalso !nameCnt <> m then
          E.fail (E.CodecError, ctx ^ ": names length must be 0 or match ids length")
        else ()
      val ids = List.rev (!idsRev)
      val los = List.rev (!loRev)
      val his = List.rev (!hiRev)
      val () = checkStrictlyIncreasingIds (ctx, ids)
      fun chkBounds ([], []) = ()
        | chkBounds (l :: ls, h :: hs) = (checkBoundPair (ctx, l, h); chkBounds (ls, hs))
        | chkBounds _ = ()
      val () = chkBounds (los, his)
    in
      {ids = ids, lowers = los, uppers = his, names = List.rev (!nameRev)}
    end

  fun encodeObjectiveProto ({maximize, offset, lin, quad, name, priority} : {
        maximize : bool,
        offset : real,
        lin : (int * real) list,
        quad : (int * int * real) list,
        name : string,
        priority : int
      }) : Word8Vector.vector =
    let
      val () = checkFinite ("ObjectiveProto.offset", offset)
      val () =
        if priority < 0 then E.fail (E.InvalidModel, "ObjectiveProto.priority must be non-negative")
        else ()
      val buf = ByteBuf.new 64
      val () = if maximize then PW.pushFieldBool (buf, ii 1, true) else ()
      val () = if Real.!= (offset, 0.0) then PW.pushFieldFloat64 (buf, ii 2, offset) else ()
      val linBytes = encodeSparseDoubleVec ("ObjectiveProto.linear_coefficients", true, false, lin)
      val () =
        if Word8Vector.length linBytes > 0 then PW.pushFieldBytes (buf, ii 3, linBytes)
        else ()
      val quadBytes = encodeSparseDoubleMat ("ObjectiveProto.quadratic_coefficients", false, true, quad)
      val () =
        if Word8Vector.length quadBytes > 0 then PW.pushFieldBytes (buf, ii 4, quadBytes)
        else ()
      val () = if name <> "" then PW.pushFieldString (buf, ii 5, name) else ()
      val () = if priority <> 0 then PW.pushFieldVarint (buf, ii 6, ii priority) else ()
    in
      ByteBuf.toVector buf
    end

  fun decodeObjectiveProto (lim : L.t, remNnz : int ref, ctx : string, depth : int,
                            c0 : PW.cursor) : raw_mo_obj =
    let
      val pwLim = mkPwLimits (lim, Int.max (1, !remNnz))
      val maxRef = ref false
      val offRef = ref 0.0
      val linRef = ref ([] : (IntInf.int * real) list)
      val quadRef = ref ([] : (IntInf.int * IntInf.int * real) list)
      val nameRef = ref ""
      val prioRef = ref 0
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire (ctx ^ ".maximize", wt, PW.Varint);
                      let val (b, c2) = PW.readBool c1 in maxRef := b; loop c2 end)
              | 2 => (expectWire (ctx ^ ".offset", wt, PW.Fixed64);
                      let
                        val (x, c2) = PW.readFloat64 c1
                        val () = checkFinite (ctx ^ ".offset", x)
                      in offRef := x; loop c2 end)
              | 3 => (expectWire (ctx ^ ".linear_coefficients", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val (xs, used) = decodeSparseDoubleVec (lim, !remNnz, ctx ^ ".linear_coefficients", true, depth + 1, sub)
                      in remNnz := !remNnz - used; linRef := xs; loop c2 end)
              | 4 => (expectWire (ctx ^ ".quadratic_coefficients", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val (qs, used) = decodeSparseDoubleMat (lim, !remNnz, ctx ^ ".quadratic_coefficients", true, depth + 1, sub)
                      in remNnz := !remNnz - used; quadRef := qs; loop c2 end)
              | 5 => (expectWire (ctx ^ ".name", wt, PW.Bytes);
                      let val (s, c2) = PW.readString pwLim c1 in nameRef := s; loop c2 end)
              | 6 => (expectWire (ctx ^ ".priority", wt, PW.Varint);
                      let
                        val (u, c2) = PW.readVarint c1
                        val p = varintToNonNegInt (ctx ^ ".priority", u)
                      in prioRef := p; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
    in
      {maximize = !maxRef, offset = !offRef, lin = !linRef, quad = !quadRef,
       name = !nameRef, priority = !prioRef}
    end

  fun encodeQuadConProto ({name, lower, upper, lin, quad} : mathopt_quad_con_raw) : Word8Vector.vector =
    let
      val () = checkBoundPair ("QuadraticConstraintProto " ^ name, lower, upper)
      val buf = ByteBuf.new 64
      val linBytes = encodeSparseDoubleVec ("QuadraticConstraintProto.linear_terms", true, false, lin)
      val () = if Word8Vector.length linBytes > 0 then PW.pushFieldBytes (buf, ii 1, linBytes) else ()
      val quadBytes = encodeSparseDoubleMat ("QuadraticConstraintProto.quadratic_terms", false, true, quad)
      val () = if Word8Vector.length quadBytes > 0 then PW.pushFieldBytes (buf, ii 2, quadBytes) else ()
      (* Proto3 double default is 0.0: emit whenever != 0.0 (including -inf / +inf) *)
      val () = if Real.!= (lower, 0.0) then PW.pushFieldFloat64 (buf, ii 3, lower) else ()
      val () = if Real.!= (upper, 0.0) then PW.pushFieldFloat64 (buf, ii 4, upper) else ()
      val () = if name <> "" then PW.pushFieldString (buf, ii 5, name) else ()
    in
      ByteBuf.toVector buf
    end

  fun decodeQuadConProto (lim : L.t, remNnz : int ref, depth : int, c0 : PW.cursor) : raw_mo_quad_con =
    let
      val pwLim = mkPwLimits (lim, Int.max (1, !remNnz))
      val linRef = ref ([] : (IntInf.int * real) list)
      val quadRef = ref ([] : (IntInf.int * IntInf.int * real) list)
      val loRef = ref 0.0
      val hiRef = ref 0.0
      val nameRef = ref ""
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire ("QuadraticConstraintProto.linear_terms", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val (xs, used) = decodeSparseDoubleVec (lim, !remNnz, "QuadraticConstraintProto.linear_terms", true, depth + 1, sub)
                      in remNnz := !remNnz - used; linRef := xs; loop c2 end)
              | 2 => (expectWire ("QuadraticConstraintProto.quadratic_terms", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val (qs, used) = decodeSparseDoubleMat (lim, !remNnz, "QuadraticConstraintProto.quadratic_terms", true, depth + 1, sub)
                      in remNnz := !remNnz - used; quadRef := qs; loop c2 end)
              | 3 => (expectWire ("QuadraticConstraintProto.lower_bound", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1 in loRef := x; loop c2 end)
              | 4 => (expectWire ("QuadraticConstraintProto.upper_bound", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1 in hiRef := x; loop c2 end)
              | 5 => (expectWire ("QuadraticConstraintProto.name", wt, PW.Bytes);
                      let val (s, c2) = PW.readString pwLim c1 in nameRef := s; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
      val () = checkBoundPair ("QuadraticConstraintProto", !loRef, !hiRef)
    in
      {lin = !linRef, quad = !quadRef, lower = !loRef, upper = !hiRef, name = !nameRef}
    end

  fun encodeSocConRawProto ({name, upperBound, args} : mathopt_soc_con_raw) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 64
      val ubBytes = encodeLinearExpr ("SecondOrderConeConstraintProto.upper_bound", #1 upperBound, #2 upperBound)
      val () = if Word8Vector.length ubBytes > 0 then PW.pushFieldBytes (buf, ii 1, ubBytes) else ()
      val () = List.app (fn (ts, off) =>
        PW.pushFieldBytes (buf, ii 2,
          encodeLinearExpr ("SecondOrderConeConstraintProto.arguments_to_norm", ts, off))) args
      val () = if name <> "" then PW.pushFieldString (buf, ii 3, name) else ()
    in
      ByteBuf.toVector buf
    end

  fun socConToRaw (sc : M.soc_con) : mathopt_soc_con_raw =
    let
      val aCsr = SparseMat.toCsr (#a sc)
      val (dim, _) = SparseMat.shape aCsr
      val b = #b sc
    in
      case #kind sc of
        M.StandardSoc =>
          let
            val ub = (SparseMat.rowEntries (aCsr, 0), RealVector.sub (b, 0))
            val args = List.tabulate (dim - 1, fn i =>
              (SparseMat.rowEntries (aCsr, i + 1), RealVector.sub (b, i + 1)))
          in
            {name = #name sc, upperBound = ub, args = args}
          end
      | M.RotatedSoc =>
          (* Exact Lorentz cone equivalence: 2 u0 u1 >= ||w||_2^2, u0,u1 >= 0
             <=> ||(u0 - u1, sqrt(2) w)||_2 <= u0 + u1 *)
          let
            val r0 = SparseMat.rowEntries (aCsr, 0)
            val r1 = SparseMat.rowEntries (aCsr, 1)
            val b0 = RealVector.sub (b, 0)
            val b1 = RealVector.sub (b, 1)
            val s2 = Math.sqrt 2.0
            val ub = (r0 @ r1, b0 + b1)
            val arg0 = (r0 @ List.map (fn (j, v) => (j, ~v)) r1, b0 - b1)
            val restArgs = List.tabulate (dim - 2, fn i =>
              (List.map (fn (j, v) => (j, s2 * v)) (SparseMat.rowEntries (aCsr, i + 2)),
               s2 * RealVector.sub (b, i + 2)))
          in
            {name = #name sc, upperBound = ub, args = arg0 :: restArgs}
          end
    end

  fun decodeSocConProto (lim : L.t, remNnz : int ref, depth : int, c0 : PW.cursor) : raw_mo_soc_con =
    let
      val maxArgs = Int.max (1, Int.max (#maxNnz lim, #maxVars lim + #maxCons lim))
      val pwLim = mkPwLimits (lim, maxArgs)
      val ubRef = ref (([] : (IntInf.int * real) list), 0.0)
      val argsRev = ref ([] : ((IntInf.int * real) list * real) list)
      val argCnt = ref 0
      val nameRef = ref ""
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire ("SecondOrderConeConstraintProto.upper_bound", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val (e, used) = decodeLinearExpr (lim, !remNnz, "SecondOrderConeConstraintProto.upper_bound", depth + 1, sub)
                      in remNnz := !remNnz - used; ubRef := e; loop c2 end)
              | 2 => (expectWire ("SecondOrderConeConstraintProto.arguments_to_norm", wt, PW.Bytes);
                      if !argCnt + 1 > maxArgs then
                        E.fail (E.LimitExceeded, "SecondOrderConeConstraintProto arguments exceed limit")
                      else
                        let
                          val (sub, c2) = readSubCursor (pwLim, c1)
                          val (e, used) = decodeLinearExpr (lim, !remNnz, "SecondOrderConeConstraintProto.arguments_to_norm", depth + 1, sub)
                        in
                          remNnz := !remNnz - used;
                          argsRev := e :: !argsRev;
                          argCnt := !argCnt + 1;
                          loop c2
                        end)
              | 3 => (expectWire ("SecondOrderConeConstraintProto.name", wt, PW.Bytes);
                      let val (s, c2) = PW.readString pwLim c1 in nameRef := s; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
    in
      {upperBound = !ubRef, args = List.rev (!argsRev), name = !nameRef}
    end

  fun encodeSosConProto (sc : M.sos_con) : Word8Vector.vector =
    let
      val k = Vector.length (#vars sc)
      val kw = Vector.length (#weights sc)
      val () =
        if kw <> 0 andalso kw <> k then
          E.fail (E.InvalidModel, "SosConstraintProto weights length must be 0 or match vars length")
        else ()
      val buf = ByteBuf.new (Int.max (32, k * 18))
      val () = Vector.app (fn j =>
        (checkNonNegId ("SosConstraintProto var", j);
         PW.pushFieldBytes (buf, ii 1, encodeLinearExpr ("SosConstraintProto.expressions", [(j, 1.0)], 0.0)))) (#vars sc)
      val () =
        if kw > 0 then
          let
            val ws = List.tabulate (kw, fn i =>
              let val w = Vector.sub (#weights sc, i)
              in checkFinite ("SosConstraintProto.weights", w); w end)
          in
            pushPackedDoubleList (buf, 2, ws)
          end
        else ()
      val () = if #name sc <> "" then PW.pushFieldString (buf, ii 3, #name sc) else ()
    in
      ByteBuf.toVector buf
    end

  fun decodeSosConProto (lim : L.t, remNnz : int ref, depth : int, c0 : PW.cursor) : raw_mo_sos_con =
    let
      val capExprs = Int.max (1, Int.max (#maxVars lim, #maxNnz lim))
      val pwLim = mkPwLimits (lim, capExprs)
      val exprsRev = ref ([] : ((IntInf.int * real) list * real) list)
      val exprCnt = ref 0
      val wRev = ref ([] : real list)
      val wCnt = ref 0
      val nameRef = ref ""
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire ("SosConstraintProto.expressions", wt, PW.Bytes);
                      if !exprCnt + 1 > capExprs then
                        E.fail (E.LimitExceeded, "SosConstraintProto expressions exceed limit")
                      else
                        let
                          val (sub, c2) = readSubCursor (pwLim, c1)
                          val (e, used) = decodeLinearExpr (lim, !remNnz, "SosConstraintProto.expressions", depth + 1, sub)
                        in
                          remNnz := !remNnz - used;
                          exprsRev := e :: !exprsRev;
                          exprCnt := !exprCnt + 1;
                          loop c2
                        end)
              | 2 => loop (readRepDoubles (lim, capExprs, "SosConstraintProto.weights", true, wt, c1, wRev, wCnt))
              | 3 => (expectWire ("SosConstraintProto.name", wt, PW.Bytes);
                      let val (s, c2) = PW.readString pwLim c1 in nameRef := s; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
      val () =
        if !wCnt <> 0 andalso !wCnt <> !exprCnt then
          E.fail (E.CodecError, "SosConstraintProto weights length must be 0 or match expressions length")
        else ()
    in
      {exprs = List.rev (!exprsRev), weights = List.rev (!wRev), name = !nameRef}
    end

  fun rawSosToOptSos (ctx : string, resolveVar : IntInf.int -> int, defaultName : string,
                      rs : raw_mo_sos_con) : M.sos_con =
    let
      val vars =
        List.map (fn (terms, offset) =>
          if Real.!= (offset, 0.0) then
            E.fail (E.UnsupportedProblemClass, ctx ^ ": affine SOS expressions with nonzero offset are unsupported")
          else
            case List.filter (fn (_, c) => Real.!= (c, 0.0)) terms of
              [(vid, _)] => resolveVar vid
            | _ =>
                E.fail (E.UnsupportedProblemClass,
                  ctx ^ ": only single-variable SOS expressions are supported in OptModel")) (#exprs rs)
      val nm = if #name rs = "" then defaultName else #name rs
    in
      {name = nm, vars = Vector.fromList vars, weights = Vector.fromList (#weights rs)}
    end

  fun encodeIndConProto (ic : M.indicator_con) : Word8Vector.vector =
    let
      val () = checkNonNegId ("IndicatorConstraintProto.indicator_id", #indicatorVar ic)
      val () = checkBoundPair ("IndicatorConstraintProto " ^ #name ic, #lower ic, #upper ic)
      val buf = ByteBuf.new 64
      (* Field 1: optional int64 indicator_id (ALWAYS emit, even for 0) *)
      val () = PW.pushFieldVarint (buf, ii 1, ii (#indicatorVar ic))
      (* Field 2: SparseDoubleVectorProto expression *)
      val exprBytes = encodeSparseDoubleVec ("IndicatorConstraintProto.expression", true, false, #coeffs ic)
      val () = if Word8Vector.length exprBytes > 0 then PW.pushFieldBytes (buf, ii 2, exprBytes) else ()
      (* Field 3 & 4: double lower_bound & upper_bound (proto3 default 0.0) *)
      val () = if Real.!= (#lower ic, 0.0) then PW.pushFieldFloat64 (buf, ii 3, #lower ic) else ()
      val () = if Real.!= (#upper ic, 0.0) then PW.pushFieldFloat64 (buf, ii 4, #upper ic) else ()
      (* Field 5: string name *)
      val () = if #name ic <> "" then PW.pushFieldString (buf, ii 5, #name ic) else ()
      (* Field 6: bool activate_on_zero *)
      val () = if #activateOnZero ic then PW.pushFieldBool (buf, ii 6, true) else ()
    in
      ByteBuf.toVector buf
    end

  fun decodeIndConProto (lim : L.t, remNnz : int ref, depth : int, c0 : PW.cursor) : raw_mo_ind_con =
    let
      val pwLim = mkPwLimits (lim, Int.max (1, !remNnz))
      val indIdRef = ref (NONE : IntInf.int option)
      val exprRef = ref ([] : (IntInf.int * real) list)
      val loRef = ref 0.0
      val hiRef = ref 0.0
      val nameRef = ref ""
      val actZeroRef = ref false
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire ("IndicatorConstraintProto.indicator_id", wt, PW.Varint);
                      let val (u, c2) = PW.readVarint c1
                      in indIdRef := SOME (varintToMathOptId ("IndicatorConstraintProto.indicator_id", u));
                         loop c2 end)
              | 2 => (expectWire ("IndicatorConstraintProto.expression", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val (xs, used) = decodeSparseDoubleVec (lim, !remNnz, "IndicatorConstraintProto.expression", true, depth + 1, sub)
                      in remNnz := !remNnz - used; exprRef := xs; loop c2 end)
              | 3 => (expectWire ("IndicatorConstraintProto.lower_bound", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1 in loRef := x; loop c2 end)
              | 4 => (expectWire ("IndicatorConstraintProto.upper_bound", wt, PW.Fixed64);
                      let val (x, c2) = PW.readFloat64 c1 in hiRef := x; loop c2 end)
              | 5 => (expectWire ("IndicatorConstraintProto.name", wt, PW.Bytes);
                      let val (s, c2) = PW.readString pwLim c1 in nameRef := s; loop c2 end)
              | 6 => (expectWire ("IndicatorConstraintProto.activate_on_zero", wt, PW.Varint);
                      let val (b, c2) = PW.readBool c1 in actZeroRef := b; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
      val () = checkBoundPair ("IndicatorConstraintProto", !loRef, !hiRef)
    in
      {indicatorId = !indIdRef, expr = !exprRef, lower = !loRef, upper = !hiRef,
       name = !nameRef, activateOnZero = !actZeroRef}
    end

  fun encodeMathOptModel (model : M.t) : Word8Vector.vector =
    let
      val v = M.inspect model
      val () =
        if Vector.length (#sdpCons v) > 0 orelse isSome (#nonlinObj v) orelse
           Vector.length (#nonlinCons v) > 0 then
          E.fail (E.UnsupportedProblemClass,
            "MathOpt ModelProto does not support SDP or general nonlinear models")
        else ()
      val n = Vector.length (#varNames v)
      val mLin = Vector.length (#linCons v)
      val buf = ByteBuf.new 256

      (* Field 1: name *)
      val () = if #name v <> "" then PW.pushFieldString (buf, ii 1, #name v) else ()

      (* Field 2: VariablesProto variables *)
      val () =
        if n > 0 then
          let
            val varsList = List.tabulate (n, fn j =>
              let val k = Vector.sub (#varKinds v, j)
              in {id = j, name = Vector.sub (#varNames v, j),
                  lower = RealVector.sub (#varLower v, j),
                  upper = RealVector.sub (#varUpper v, j),
                  isInt = (k = M.Integer orelse k = M.Binary)} end)
          in
            PW.pushFieldBytes (buf, ii 2, encodeVariablesProto varsList)
          end
        else ()

      (* Field 3: ObjectiveProto objective *)
      val () =
        let
          val linList =
            let
              fun go (j, acc) =
                if j >= n then List.rev acc
                else
                  let val c = RealVector.sub (#linObj v, j)
                  in
                    checkFinite ("ModelProto.objective.linear_coefficients", c);
                    if Real.!= (c, 0.0) then go (j + 1, (j, c) :: acc)
                    else go (j + 1, acc)
                  end
            in go (0, []) end
          val quadList =
            case #quadObj v of
              NONE => []
            | SOME qMat => symMatToUpperTerms ("ModelProto.objective.quadratic_coefficients", qMat)
          val objBytes = encodeObjectiveProto {
            maximize = (#sense v = OptLp.Maximize),
            offset = #objOffset v,
            lin = linList,
            quad = quadList,
            name = "",
            priority = 0
          }
        in
          if Word8Vector.length objBytes > 0 then PW.pushFieldBytes (buf, ii 3, objBytes)
          else ()
        end

      (* Field 4: LinearConstraintsProto linear_constraints *)
      val () =
        if mLin > 0 then
          let
            val consList = List.tabulate (mLin, fn i =>
              let val con = Vector.sub (#linCons v, i)
              in {id = i, name = #name con, lower = #lower con, upper = #upper con} end)
          in
            PW.pushFieldBytes (buf, ii 4, encodeLinConsProto consList)
          end
        else ()

      (* Field 5: SparseDoubleMatrixProto linear_constraint_matrix *)
      val () =
        if mLin > 0 then
          let
            val tripsRev = ref ([] : (int * int * real) list)
            val () = Vector.appi (fn (i, con) =>
              List.app (fn (j, c) =>
                (checkFinite ("ModelProto.linear_constraint_matrix", c);
                 tripsRev := (i, j, c) :: !tripsRev)) (#coeffs con)) (#linCons v)
            val matBytes = encodeSparseDoubleMat ("ModelProto.linear_constraint_matrix", false, false, List.rev (!tripsRev))
          in
            if Word8Vector.length matBytes > 0 then PW.pushFieldBytes (buf, ii 5, matBytes)
            else ()
          end
        else ()

      (* Field 6: map<int64, QuadraticConstraintProto> quadratic_constraints *)
      val () = Vector.appi (fn (k, qc) =>
        let
          val raw : mathopt_quad_con_raw = {
            name = #name qc,
            lower = #lower qc,
            upper = #upper qc,
            lin = #lin qc,
            quad = symMatToUpperTerms ("QuadraticConstraintProto.quadratic_terms", #q qc)
          }
        in
          pushMapEntryBytes (buf, 6, k, encodeQuadConProto raw)
        end) (#quadCons v)

      (* Field 7: map<int64, SosConstraintProto> sos1_constraints *)
      val () = Vector.appi (fn (k, sc) =>
        pushMapEntryBytes (buf, 7, k, encodeSosConProto sc)) (M.sos1Cons model)

      (* Field 8: map<int64, SosConstraintProto> sos2_constraints *)
      val () = Vector.appi (fn (k, sc) =>
        pushMapEntryBytes (buf, 8, k, encodeSosConProto sc)) (M.sos2Cons model)

      (* Field 9: map<int64, IndicatorConstraintProto> indicator_constraints *)
      val () = Vector.appi (fn (k, ic) =>
        pushMapEntryBytes (buf, 9, k, encodeIndConProto ic)) (M.indicatorCons model)

      (* Field 10: map<int64, ObjectiveProto> auxiliary_objectives *)
      val () = Vector.appi (fn (k, ao) =>
        let
          val objBytes = encodeObjectiveProto {
            maximize = (#sense ao = OptLp.Maximize),
            offset = #offset ao,
            lin = #coeffs ao,
            quad = [],
            name = #name ao,
            priority = #priority ao
          }
        in
          pushMapEntryBytes (buf, 10, k, objBytes)
        end) (M.auxObjectives model)

      (* Field 11: map<int64, SecondOrderConeConstraintProto> second_order_cone_constraints *)
      val () = Vector.appi (fn (k, sc) =>
        pushMapEntryBytes (buf, 11, k, encodeSocConRawProto (socConToRaw sc))) (#socCons v)
    in
      ByteBuf.toVector buf
    end

  fun decodeMathOptModel (lim : L.t) (bytes : Word8Vector.vector) : M.t =
    let
      val () = L.validate lim
      val maxRep = Int.max (#maxNnz lim, Int.max (#maxVars lim, #maxCons lim))
      val pwLim = mkPwLimits (lim, maxRep)
    in
      withPw "decodeMathOptModel" (fn () =>
        let
          val nameRef = ref ""
          val varsRef = ref ({ids = [], lowers = [], uppers = [], ints = [], names = []} : raw_mo_vars)
          val objRef = ref ({maximize = false, offset = 0.0, lin = [], quad = [], name = "", priority = 0} : raw_mo_obj)
          val linConsRef = ref ({ids = [], lowers = [], uppers = [], names = []} : raw_mo_lin_cons)
          val linMatRef = ref ([] : (IntInf.int * IntInf.int * real) list)
          val quadConsRev = ref ([] : (IntInf.int * raw_mo_quad_con) list)
          val socConsRev = ref ([] : (IntInf.int * raw_mo_soc_con) list)
          val sos1Rev = ref ([] : (IntInf.int * raw_mo_sos_con) list)
          val sos2Rev = ref ([] : (IntInf.int * raw_mo_sos_con) list)
          val indRev = ref ([] : (IntInf.int * raw_mo_ind_con) list)
          val auxRev = ref ([] : (IntInf.int * raw_mo_obj) list)
          val auxCnt = ref 0
          val mappedConCnt = ref 0
          val remNnz = ref (#maxNnz lim)

          fun checkMapConCap ctx =
            if !mappedConCnt + 1 > #maxCons lim then
              E.fail (E.LimitExceeded, ctx ^ " exceeds maxCons")
            else mappedConCnt := !mappedConCnt + 1

          fun loop c =
            case PW.readTag pwLim c of
              NONE => ()
            | SOME (fnum, wt, c1) =>
                let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                in
                  case fnInt of
                    1 => (expectWire ("ModelProto.name", wt, PW.Bytes);
                          let val (s, c2) = PW.readString pwLim c1 in nameRef := s; loop c2 end)
                  | 2 => (expectWire ("ModelProto.variables", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val rv = decodeVariablesProto (lim, #maxVars lim, "ModelProto.variables", 2, sub)
                          in varsRef := rv; loop c2 end)
                  | 3 => (expectWire ("ModelProto.objective", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val ro = decodeObjectiveProto (lim, remNnz, "ModelProto.objective", 2, sub)
                          in objRef := ro; loop c2 end)
                  | 4 => (expectWire ("ModelProto.linear_constraints", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val rlc = decodeLinConsProto (lim, #maxCons lim, "ModelProto.linear_constraints", 2, sub)
                          in linConsRef := rlc; loop c2 end)
                  | 5 => (expectWire ("ModelProto.linear_constraint_matrix", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val (ts, used) = decodeSparseDoubleMat (lim, !remNnz, "ModelProto.linear_constraint_matrix", false, 2, sub)
                          in remNnz := !remNnz - used; linMatRef := ts; loop c2 end)
                  | 6 => (expectWire ("ModelProto.quadratic_constraints", wt, PW.Bytes);
                          checkMapConCap "ModelProto.quadratic_constraints";
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val entry = decodeMapEntrySub (pwLim, "ModelProto.quadratic_constraints", 2, sub,
                              fn sc => decodeQuadConProto (lim, remNnz, 3, sc))
                          in quadConsRev := entry :: !quadConsRev; loop c2 end)
                  | 7 => (expectWire ("ModelProto.sos1_constraints", wt, PW.Bytes);
                          checkMapConCap "ModelProto.sos1_constraints";
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val entry = decodeMapEntrySub (pwLim, "ModelProto.sos1_constraints", 2, sub,
                              fn sc => decodeSosConProto (lim, remNnz, 3, sc))
                          in sos1Rev := entry :: !sos1Rev; loop c2 end)
                  | 8 => (expectWire ("ModelProto.sos2_constraints", wt, PW.Bytes);
                          checkMapConCap "ModelProto.sos2_constraints";
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val entry = decodeMapEntrySub (pwLim, "ModelProto.sos2_constraints", 2, sub,
                              fn sc => decodeSosConProto (lim, remNnz, 3, sc))
                          in sos2Rev := entry :: !sos2Rev; loop c2 end)
                  | 9 => (expectWire ("ModelProto.indicator_constraints", wt, PW.Bytes);
                          checkMapConCap "ModelProto.indicator_constraints";
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val entry = decodeMapEntrySub (pwLim, "ModelProto.indicator_constraints", 2, sub,
                              fn sc => decodeIndConProto (lim, remNnz, 3, sc))
                          in indRev := entry :: !indRev; loop c2 end)
                  | 10 => (expectWire ("ModelProto.auxiliary_objectives", wt, PW.Bytes);
                           if !auxCnt + 1 > Int.max (64, #maxCons lim) then
                             E.fail (E.LimitExceeded, "ModelProto.auxiliary_objectives exceeds limit")
                           else
                             let
                               val (sub, c2) = readSubCursor (pwLim, c1)
                               val entry = decodeMapEntrySub (pwLim, "ModelProto.auxiliary_objectives", 2, sub,
                                 fn sc => decodeObjectiveProto (lim, remNnz, "ModelProto.auxiliary_objectives", 3, sc))
                             in auxCnt := !auxCnt + 1; auxRev := entry :: !auxRev; loop c2 end)
                  | 11 => (expectWire ("ModelProto.second_order_cone_constraints", wt, PW.Bytes);
                           checkMapConCap "ModelProto.second_order_cone_constraints";
                           let
                             val (sub, c2) = readSubCursor (pwLim, c1)
                             val entry = decodeMapEntrySub (pwLim, "ModelProto.second_order_cone_constraints", 2, sub,
                               fn sc => decodeSocConProto (lim, remNnz, 3, sc))
                           in socConsRev := entry :: !socConsRev; loop c2 end)
                  | _ => loop (PW.skipField (pwLim, 1, wt, c1))
                end

          val () = loop (PW.fromVector pwLim bytes)

          val rv = !varsRef
          val varIdsVec = Vector.fromList (#ids rv)
          val n = Vector.length varIdsVec
          val rlc = !linConsRef
          val conIdsVec = Vector.fromList (#ids rlc)
          val mLin = Vector.length conIdsVec

          val quadCons = sortAndDedupMapEntries (!quadConsRev)
          val socCons = sortAndDedupMapEntries (!socConsRev)
          val sos1Cons = sortAndDedupMapEntries (!sos1Rev)
          val sos2Cons = sortAndDedupMapEntries (!sos2Rev)
          val indCons = sortAndDedupMapEntries (!indRev)
          val auxObjs = sortAndDedupMapEntries (!auxRev)

          val totalConsCount =
            mLin + List.length quadCons + List.length socCons +
            List.length sos1Cons + List.length sos2Cons + List.length indCons
          val () =
            if totalConsCount > #maxCons lim then
              E.fail (E.LimitExceeded, "ModelProto total constraints exceed maxCons")
            else ()

          fun resVar ctx id = resolveIdInf (ctx, varIdsVec, id)
          fun resCon ctx id = resolveIdInf (ctx, conIdsVec, id)

          val ro = !objRef
          val sense = if #maximize ro then OptLp.Maximize else OptLp.Minimize
          val modelName = if !nameRef = "" then "unnamed" else !nameRef
          val m0 = M.withLimits (lim, M.setSense (sense, M.withName (modelName, M.empty ())))

          (* Add variables *)
          val loVec = RealVector.fromList (#lowers rv)
          val hiVec = RealVector.fromList (#uppers rv)
          val intVec = Vector.fromList (#ints rv)
          val nameVec = Vector.fromList (#names rv)
          val varNames = List.tabulate (n, fn j =>
            if Vector.length nameVec = n then
              let val s = Vector.sub (nameVec, j)
              in if s = "" then "x" ^ IntInf.toString (Vector.sub (varIdsVec, j)) else s end
            else "x" ^ IntInf.toString (Vector.sub (varIdsVec, j)))
          val m1 =
            M.addVars {count = n, names = SOME varNames,
                       lower = Real.negInf, upper = Real.posInf, kind = M.Continuous} m0
          val m2 = M.setAllBounds {lower = loVec, upper = hiVec} m1
          val m3 =
            let
              fun setKinds (j, acc) =
                if j >= n then acc
                else if Vector.sub (intVec, j) then
                  let
                    val lo = RealVector.sub (loVec, j)
                    val hi = RealVector.sub (hiVec, j)
                    val k =
                      if Real.== (lo, 0.0) andalso Real.== (hi, 1.0) then M.Binary
                      else M.Integer
                  in setKinds (j + 1, M.setVarKind {idx = j, kind = k} acc) end
                else setKinds (j + 1, acc)
            in setKinds (0, m2) end

          (* Primary objective *)
          val linObjTerms = List.map (fn (vid, c) => (resVar "objective.linear_coefficients" vid, c)) (#lin ro)
          val m4 = M.setLinObjSparse {coeffs = linObjTerms, offset = #offset ro} m3
          val m5 =
            case #quad ro of
              [] => m4
            | qs =>
                let
                  val resolved = List.map (fn (r, c, v) =>
                    (resVar "objective.quadratic_coefficients" r,
                     resVar "objective.quadratic_coefficients" c, v)) qs
                in M.setQuadObj (upperTermsToSymMat (n, resolved)) m4 end

          (* Linear constraints + linear_constraint_matrix *)
          val rowArr = Array.array (mLin, [] : (int * real) list)
          val () = List.app (fn (rid, cid, v) =>
            let
              val r = resCon "linear_constraint_matrix.row_ids" rid
              val col = resVar "linear_constraint_matrix.column_ids" cid
            in
              Array.update (rowArr, r, (col, v) :: Array.sub (rowArr, r))
            end) (!linMatRef)
          val conLoVec = RealVector.fromList (#lowers rlc)
          val conHiVec = RealVector.fromList (#uppers rlc)
          val conNameVec = Vector.fromList (#names rlc)
          val m6 =
            let
              fun addLin (i, acc) =
                if i >= mLin then acc
                else
                  let
                    val cname =
                      if Vector.length conNameVec = mLin then
                        let val s = Vector.sub (conNameVec, i)
                        in if s = "" then "c" ^ IntInf.toString (Vector.sub (conIdsVec, i)) else s end
                      else "c" ^ IntInf.toString (Vector.sub (conIdsVec, i))
                  in
                    addLin (i + 1, M.addLinCon {
                      name = cname,
                      coeffs = List.rev (Array.sub (rowArr, i)),
                      lower = RealVector.sub (conLoVec, i),
                      upper = RealVector.sub (conHiVec, i)
                    } acc)
                  end
            in addLin (0, m5) end

          (* Quadratic constraints *)
          val m7 =
            List.foldl (fn ((cid, rqc), acc) =>
              let
                val cname = if #name rqc = "" then "q" ^ IntInf.toString cid else #name rqc
                val linTerms = List.map (fn (vid, v) => (resVar "quadratic_constraint.linear_terms" vid, v)) (#lin rqc)
                val quadTerms = List.map (fn (r, c, v) =>
                  (resVar "quadratic_constraint.quadratic_terms" r,
                   resVar "quadratic_constraint.quadratic_terms" c, v)) (#quad rqc)
                val qMat = upperTermsToSymMat (n, quadTerms)
              in
                M.addQuadCon {name = cname, q = qMat, lin = linTerms,
                              lower = #lower rqc, upper = #upper rqc} acc
              end) m6 quadCons

          (* Second-order cone constraints *)
          val m8 =
            List.foldl (fn ((cid, rsc), acc) =>
              let
                val cname = if #name rsc = "" then "soc" ^ IntInf.toString cid else #name rsc
                val rawArgs = if List.null (#args rsc) then [([], 0.0)] else #args rsc
                val allRows = (#upperBound rsc) :: rawArgs
                val dim = List.length allRows
                val tripsRev = ref ([] : (int * int * real) list)
                val offsRev = ref ([] : real list)
                val () =
                  let
                    fun go ([], _) = ()
                      | go ((ts, off) :: rest, r) =
                          (List.app (fn (vid, v) =>
                             tripsRev := (r, resVar "second_order_cone_constraint" vid, v) :: !tripsRev) ts;
                           offsRev := off :: !offsRev;
                           go (rest, r + 1))
                  in go (allRows, 0) end
                val aMat = SparseMat.fromTriplets TensorDtype.f64 {
                  rows = dim, cols = n, entries = List.rev (!tripsRev)
                }
              in
                M.addSocCon {name = cname, kind = M.StandardSoc,
                             a = aMat, b = RealVector.fromList (List.rev (!offsRev))} acc
              end) m7 socCons

          (* SOS1 constraints *)
          val m9 =
            List.foldl (fn ((cid, rs), acc) =>
              M.addSos1Con (rawSosToOptSos ("sos1_constraints", resVar "sos1_constraints",
                "sos1_" ^ IntInf.toString cid, rs)) acc) m8 sos1Cons

          (* SOS2 constraints *)
          val m10 =
            List.foldl (fn ((cid, rs), acc) =>
              M.addSos2Con (rawSosToOptSos ("sos2_constraints", resVar "sos2_constraints",
                "sos2_" ^ IntInf.toString cid, rs)) acc) m9 sos2Cons

          (* Indicator constraints *)
          val m11 =
            List.foldl (fn ((cid, ric), acc) =>
              case #indicatorId ric of
                NONE => acc (* Unset indicator_id means ignored per model.proto *)
              | SOME indId =>
                  let
                    val cname = if #name ric = "" then "ind" ^ IntInf.toString cid else #name ric
                    val indIdx = resVar "indicator_constraint.indicator_id" indId
                    val coeffs = List.map (fn (vid, v) =>
                      (resVar "indicator_constraint.expression" vid, v)) (#expr ric)
                  in
                    M.addIndicatorCon {
                      name = cname,
                      indicatorVar = indIdx,
                      activateOnZero = #activateOnZero ric,
                      coeffs = coeffs,
                      lower = #lower ric,
                      upper = #upper ric
                    } acc
                  end) m10 indCons

          (* Auxiliary objectives *)
          val m12 =
            List.foldl (fn ((oid, rao), acc) =>
              if not (List.null (#quad rao)) then
                E.fail (E.UnsupportedProblemClass,
                  "MathOpt auxiliary objective with quadratic terms is unsupported in OptModel")
              else
                let
                  val oname = if #name rao = "" then "aux_" ^ IntInf.toString oid else #name rao
                  val coeffs = List.map (fn (vid, v) =>
                    (resVar "auxiliary_objectives.linear_coefficients" vid, v)) (#lin rao)
                in
                  M.addAuxObjective {
                    name = oname,
                    priority = #priority rao,
                    sense = if #maximize rao then OptLp.Maximize else OptLp.Minimize,
                    coeffs = coeffs,
                    offset = #offset rao,
                    absTol = 0.0,
                    relTol = 0.0
                  } acc
                end) m11 auxObjs
        in
          m12
        end)
    end

  (* ================================================================
     8. MathOpt ModelUpdateProto (ortools/math_opt/model_update.proto)
     ================================================================ *)

  fun sortUniqueNonNegIds (ctx : string, ids : int list) : int list =
    let
      val () = List.app (fn id => checkNonNegId (ctx, id)) ids
    in
      ListSort.sortUnique Int.compare ids
    end

  fun encodeObjUpdatesProto ({senseUpdate, offsetUpdate, linUpdates, quadUpdates, priorityUpdate} : {
        senseUpdate : M.sense option,
        offsetUpdate : real option,
        linUpdates : (int * real) list,
        quadUpdates : (int * int * real) list,
        priorityUpdate : int option
      }) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 64
      (* Field 1: optional bool direction_update *)
      val () =
        case senseUpdate of
          NONE => ()
        | SOME s => PW.pushFieldBool (buf, ii 1, s = OptLp.Maximize)
      (* Field 2: optional double offset_update *)
      val () =
        case offsetUpdate of
          NONE => ()
        | SOME x => (checkFinite ("ObjectiveUpdatesProto.offset_update", x);
                     PW.pushFieldFloat64 (buf, ii 2, x))
      (* Field 3: SparseDoubleVectorProto linear_coefficients (keep 0.0!) *)
      val linBytes = encodeSparseDoubleVec ("ObjectiveUpdatesProto.linear_coefficients", true, true, linUpdates)
      val () = if Word8Vector.length linBytes > 0 then PW.pushFieldBytes (buf, ii 3, linBytes) else ()
      (* Field 4: SparseDoubleMatrixProto quadratic_coefficients (keep 0.0, upper-tri!) *)
      val quadBytes = encodeSparseDoubleMat ("ObjectiveUpdatesProto.quadratic_coefficients", true, true, quadUpdates)
      val () = if Word8Vector.length quadBytes > 0 then PW.pushFieldBytes (buf, ii 4, quadBytes) else ()
      (* Field 5: optional int64 priority_update *)
      val () =
        case priorityUpdate of
          NONE => ()
        | SOME p =>
            if p < 0 then E.fail (E.InvalidModel, "ObjectiveUpdatesProto.priority_update must be non-negative")
            else PW.pushFieldVarint (buf, ii 5, ii p)
    in
      ByteBuf.toVector buf
    end

  fun decodeObjUpdatesProto (lim : L.t, remNnz : int ref, ctx : string, depth : int, c0 : PW.cursor) : {
        senseUpdate : M.sense option,
        offsetUpdate : real option,
        linUpdates : (int * real) list,
        quadUpdates : (int * int * real) list,
        priorityUpdate : int option
      } =
    let
      val pwLim = mkPwLimits (lim, Int.max (1, !remNnz))
      val dirRef = ref (NONE : M.sense option)
      val offRef = ref (NONE : real option)
      val linRef = ref ([] : (int * real) list)
      val quadRef = ref ([] : (int * int * real) list)
      val prioRef = ref (NONE : int option)
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire (ctx ^ ".direction_update", wt, PW.Varint);
                      let val (b, c2) = PW.readBool c1
                      in dirRef := SOME (if b then OptLp.Maximize else OptLp.Minimize); loop c2 end)
              | 2 => (expectWire (ctx ^ ".offset_update", wt, PW.Fixed64);
                      let
                        val (x, c2) = PW.readFloat64 c1
                        val () = checkFinite (ctx ^ ".offset_update", x)
                      in offRef := SOME x; loop c2 end)
              | 3 => (expectWire (ctx ^ ".linear_coefficients", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val (xs, used) = decodeSparseDoubleVec (lim, !remNnz, ctx ^ ".linear_coefficients", true, depth + 1, sub)
                      in
                        remNnz := !remNnz - used;
                        linRef := List.map (fn (id, v) => (idInfToInt (ctx, id), v)) xs;
                        loop c2
                      end)
              | 4 => (expectWire (ctx ^ ".quadratic_coefficients", wt, PW.Bytes);
                      let
                        val (sub, c2) = readSubCursor (pwLim, c1)
                        val (qs, used) = decodeSparseDoubleMat (lim, !remNnz, ctx ^ ".quadratic_coefficients", true, depth + 1, sub)
                      in
                        remNnz := !remNnz - used;
                        quadRef := List.map (fn (r, col, v) => (idInfToInt (ctx, r), idInfToInt (ctx, col), v)) qs;
                        loop c2
                      end)
              | 5 => (expectWire (ctx ^ ".priority_update", wt, PW.Varint);
                      let
                        val (u, c2) = PW.readVarint c1
                        val p = varintToNonNegInt (ctx ^ ".priority_update", u)
                      in prioRef := SOME p; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
    in
      {senseUpdate = !dirRef, offsetUpdate = !offRef, linUpdates = !linRef,
       quadUpdates = !quadRef, priorityUpdate = !prioRef}
    end

  fun encodeMathOptUpdateRaw (upd : mathopt_update) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 128

      (* Field 1: deleted_variable_ids *)
      val () = pushPackedInt64 (buf, 1, sortUniqueNonNegIds ("deleted_variable_ids", #deletedVars upd))

      (* Field 2: deleted_linear_constraint_ids *)
      val () = pushPackedInt64 (buf, 2, sortUniqueNonNegIds ("deleted_linear_constraint_ids", #deletedLinCons upd))

      (* Field 3: VariableUpdatesProto variable_updates *)
      val () =
        let
          val () = List.app (fn (_, x) => checkLowerBoundVal ("variable_updates.lower_bounds", x)) (#varLowerUpdates upd)
          val () = List.app (fn (_, x) => checkUpperBoundVal ("variable_updates.upper_bounds", x)) (#varUpperUpdates upd)
          val loBytes = encodeSparseDoubleVec ("variable_updates.lower_bounds", false, true, #varLowerUpdates upd)
          val hiBytes = encodeSparseDoubleVec ("variable_updates.upper_bounds", false, true, #varUpperUpdates upd)
          val intBytes = encodeSparseBoolVec ("variable_updates.integers", #varIntUpdates upd)
          val vuBuf = ByteBuf.new 64
          val () = if Word8Vector.length loBytes > 0 then PW.pushFieldBytes (vuBuf, ii 1, loBytes) else ()
          val () = if Word8Vector.length hiBytes > 0 then PW.pushFieldBytes (vuBuf, ii 2, hiBytes) else ()
          val () = if Word8Vector.length intBytes > 0 then PW.pushFieldBytes (vuBuf, ii 3, intBytes) else ()
        in
          if ByteBuf.length vuBuf > 0 then PW.pushFieldBytes (buf, ii 3, ByteBuf.toVector vuBuf) else ()
        end

      (* Field 4: LinearConstraintUpdatesProto linear_constraint_updates *)
      val () =
        let
          val () = List.app (fn (_, x) => checkLowerBoundVal ("linear_constraint_updates.lower_bounds", x)) (#linConLowerUpdates upd)
          val () = List.app (fn (_, x) => checkUpperBoundVal ("linear_constraint_updates.upper_bounds", x)) (#linConUpperUpdates upd)
          val loBytes = encodeSparseDoubleVec ("linear_constraint_updates.lower_bounds", false, true, #linConLowerUpdates upd)
          val hiBytes = encodeSparseDoubleVec ("linear_constraint_updates.upper_bounds", false, true, #linConUpperUpdates upd)
          val cuBuf = ByteBuf.new 64
          val () = if Word8Vector.length loBytes > 0 then PW.pushFieldBytes (cuBuf, ii 1, loBytes) else ()
          val () = if Word8Vector.length hiBytes > 0 then PW.pushFieldBytes (cuBuf, ii 2, hiBytes) else ()
        in
          if ByteBuf.length cuBuf > 0 then PW.pushFieldBytes (buf, ii 4, ByteBuf.toVector cuBuf) else ()
        end

      (* Field 5: VariablesProto new_variables *)
      val () =
        case #newVars upd of
          [] => ()
        | nvs =>
            let
              val sorted = ListSort.sort (fn (a, b) => Int.compare (#id a, #id b)) nvs
              val () = checkStrictlyIncreasingIds ("new_variables", List.map (fn v => (checkNonNegId ("new_variables", #id v); ii (#id v))) sorted)
              val rawVars = List.map (fn nv =>
                {id = #id nv, name = #name nv, lower = #lower nv, upper = #upper nv,
                 isInt = (#kind nv = M.Integer orelse #kind nv = M.Binary)}) sorted
            in
              PW.pushFieldBytes (buf, ii 5, encodeVariablesProto rawVars)
            end

      (* Field 6: LinearConstraintsProto new_linear_constraints *)
      val () =
        case #newLinCons upd of
          [] => ()
        | ncs =>
            let
              val sorted = ListSort.sort (fn (a, b) => Int.compare (#id a, #id b)) ncs
              val () = checkStrictlyIncreasingIds ("new_linear_constraints", List.map (fn c => (checkNonNegId ("new_linear_constraints", #id c); ii (#id c))) sorted)
            in
              PW.pushFieldBytes (buf, ii 6, encodeLinConsProto sorted)
            end

      (* Field 7: ObjectiveUpdatesProto objective_updates *)
      val () =
        let
          val ouBytes = encodeObjUpdatesProto {
            senseUpdate = #objSenseUpdate upd,
            offsetUpdate = #objOffsetUpdate upd,
            linUpdates = #objLinUpdates upd,
            quadUpdates = #objQuadUpdates upd,
            priorityUpdate = #objPriorityUpdate upd
          }
        in
          if Word8Vector.length ouBytes > 0 then PW.pushFieldBytes (buf, ii 7, ouBytes) else ()
        end

      (* Field 8: SparseDoubleMatrixProto linear_constraint_matrix_updates (keep 0.0!) *)
      val () =
        let
          val matBytes = encodeSparseDoubleMat ("linear_constraint_matrix_updates", true, false, #matrixUpdates upd)
        in
          if Word8Vector.length matBytes > 0 then PW.pushFieldBytes (buf, ii 8, matBytes) else ()
        end

      fun pushConUpdates (fieldNum : int, ctx : string, delIds : int list,
                          newCons : (int * 'a) list, encodeOne : 'a -> Word8Vector.vector) : unit =
        if List.null delIds andalso List.null newCons then ()
        else
          let
            val sub = ByteBuf.new 64
            val () = pushPackedInt64 (sub, 1, sortUniqueNonNegIds (ctx ^ ".deleted", delIds))
            val sortedNew = ListSort.sort (fn ((k1, _), (k2, _)) => Int.compare (k1, k2)) newCons
            val () = List.app (fn (k, c) => pushMapEntryBytes (sub, 2, k, encodeOne c)) sortedNew
          in
            PW.pushFieldBytes (buf, ii fieldNum, ByteBuf.toVector sub)
          end

      (* Field 9: quadratic_constraint_updates *)
      val () = pushConUpdates (9, "quadratic_constraint_updates", #deletedQuadCons upd, #newQuadCons upd, encodeQuadConProto)
      (* Field 10: sos1_constraint_updates *)
      val () = pushConUpdates (10, "sos1_constraint_updates", #deletedSos1Cons upd, #newSos1Cons upd, encodeSosConProto)
      (* Field 11: sos2_constraint_updates *)
      val () = pushConUpdates (11, "sos2_constraint_updates", #deletedSos2Cons upd, #newSos2Cons upd, encodeSosConProto)
      (* Field 12: indicator_constraint_updates *)
      val () = pushConUpdates (12, "indicator_constraint_updates", #deletedIndicatorCons upd, #newIndicatorCons upd, encodeIndConProto)

      (* Field 13: auxiliary_objectives_updates *)
      val () =
        if List.null (#deletedAuxObjs upd) andalso List.null (#newAuxObjs upd) andalso List.null (#auxObjUpdates upd) then ()
        else
          let
            val sub = ByteBuf.new 64
            val () = pushPackedInt64 (sub, 1, sortUniqueNonNegIds ("auxiliary_objectives_updates.deleted", #deletedAuxObjs upd))
            val sortedNew = ListSort.sort (fn ((k1, _), (k2, _)) => Int.compare (k1, k2)) (#newAuxObjs upd)
            val () = List.app (fn (k, ao) =>
              pushMapEntryBytes (sub, 2, k, encodeObjectiveProto {
                maximize = (#sense ao = OptLp.Maximize),
                offset = #offset ao,
                lin = #coeffs ao,
                quad = [],
                name = #name ao,
                priority = #priority ao
              })) sortedNew
            val sortedUpd = ListSort.sort (fn ((k1, _), (k2, _)) => Int.compare (k1, k2)) (#auxObjUpdates upd)
            val () = List.app (fn (k, au) =>
              pushMapEntryBytes (sub, 3, k, encodeObjUpdatesProto {
                senseUpdate = #senseUpdate au,
                offsetUpdate = #offsetUpdate au,
                linUpdates = #linUpdates au,
                quadUpdates = [],
                priorityUpdate = #priorityUpdate au
              })) sortedUpd
          in
            PW.pushFieldBytes (buf, ii 13, ByteBuf.toVector sub)
          end

      (* Field 14: second_order_cone_constraint_updates *)
      val () = pushConUpdates (14, "second_order_cone_constraint_updates", #deletedSocCons upd, #newSocCons upd, encodeSocConRawProto)
    in
      ByteBuf.toVector buf
    end

  fun decodeMathOptUpdateRaw (lim : L.t) (bytes : Word8Vector.vector) : mathopt_update =
    let
      val () = L.validate lim
      val maxRep = Int.max (#maxNnz lim, Int.max (#maxVars lim, #maxCons lim))
      val pwLim = mkPwLimits (lim, maxRep)
    in
      withPw "decodeMathOptUpdateRaw" (fn () =>
        let
          val delVarsRev = ref ([] : IntInf.int list)
          val delVarCnt = ref 0
          val delConsRev = ref ([] : IntInf.int list)
          val delConCnt = ref 0
          val varLoRef = ref ([] : (int * real) list)
          val varHiRef = ref ([] : (int * real) list)
          val varIntRef = ref ([] : (int * bool) list)
          val conLoRef = ref ([] : (int * real) list)
          val conHiRef = ref ([] : (int * real) list)
          val newVarsRef = ref ([] : mathopt_new_var list)
          val newConsRef = ref ([] : mathopt_new_lin_con list)
          val objUpdRef = ref ({
            senseUpdate = NONE, offsetUpdate = NONE, linUpdates = [],
            quadUpdates = [], priorityUpdate = NONE
          })
          val matUpdRef = ref ([] : (int * int * real) list)
          val delQuadRef = ref ([] : int list)
          val newQuadRef = ref ([] : (int * mathopt_quad_con_raw) list)
          val delSocRef = ref ([] : int list)
          val newSocRef = ref ([] : (int * mathopt_soc_con_raw) list)
          val delSos1Ref = ref ([] : int list)
          val newSos1Ref = ref ([] : (int * M.sos_con) list)
          val delSos2Ref = ref ([] : int list)
          val newSos2Ref = ref ([] : (int * M.sos_con) list)
          val delIndRef = ref ([] : int list)
          val newIndRef = ref ([] : (int * M.indicator_con) list)
          val delAuxRef = ref ([] : int list)
          val newAuxRef = ref ([] : (int * M.aux_objective) list)
          val updAuxRef = ref ([] : (int * mathopt_aux_obj_update) list)
          val remNnz = ref (#maxNnz lim)
          val conAddedCnt = ref 0

          fun bumpConAdded ctx =
            if !conAddedCnt + 1 > #maxCons lim then
              E.fail (E.LimitExceeded, ctx ^ " exceeds maxCons")
            else conAddedCnt := !conAddedCnt + 1

          fun decodeVarUpdates c0 =
            let
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("VariableUpdatesProto.lower_bounds", wt, PW.Bytes);
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val (xs, _) = decodeSparseDoubleVec (lim, #maxVars lim, "VariableUpdatesProto.lower_bounds", false, 3, sub)
                                val mapped = List.map (fn (id, v) =>
                                  (checkLowerBoundVal ("VariableUpdatesProto.lower_bounds", v);
                                   (idInfToInt ("VariableUpdatesProto.lower_bounds", id), v))) xs
                              in varLoRef := mapped; go c2 end)
                      | 2 => (expectWire ("VariableUpdatesProto.upper_bounds", wt, PW.Bytes);
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val (xs, _) = decodeSparseDoubleVec (lim, #maxVars lim, "VariableUpdatesProto.upper_bounds", false, 3, sub)
                                val mapped = List.map (fn (id, v) =>
                                  (checkUpperBoundVal ("VariableUpdatesProto.upper_bounds", v);
                                   (idInfToInt ("VariableUpdatesProto.upper_bounds", id), v))) xs
                              in varHiRef := mapped; go c2 end)
                      | 3 => (expectWire ("VariableUpdatesProto.integers", wt, PW.Bytes);
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val (xs, _) = decodeSparseBoolVec (lim, #maxVars lim, "VariableUpdatesProto.integers", 3, sub)
                                val mapped = List.map (fn (id, b) =>
                                  (idInfToInt ("VariableUpdatesProto.integers", id), b)) xs
                              in varIntRef := mapped; go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
            in go c0 end

          fun decodeLinConUpdates c0 =
            let
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("LinearConstraintUpdatesProto.lower_bounds", wt, PW.Bytes);
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val (xs, _) = decodeSparseDoubleVec (lim, #maxCons lim, "LinearConstraintUpdatesProto.lower_bounds", false, 3, sub)
                                val mapped = List.map (fn (id, v) =>
                                  (checkLowerBoundVal ("LinearConstraintUpdatesProto.lower_bounds", v);
                                   (idInfToInt ("LinearConstraintUpdatesProto.lower_bounds", id), v))) xs
                              in conLoRef := mapped; go c2 end)
                      | 2 => (expectWire ("LinearConstraintUpdatesProto.upper_bounds", wt, PW.Bytes);
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val (xs, _) = decodeSparseDoubleVec (lim, #maxCons lim, "LinearConstraintUpdatesProto.upper_bounds", false, 3, sub)
                                val mapped = List.map (fn (id, v) =>
                                  (checkUpperBoundVal ("LinearConstraintUpdatesProto.upper_bounds", v);
                                   (idInfToInt ("LinearConstraintUpdatesProto.upper_bounds", id), v))) xs
                              in conHiRef := mapped; go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
            in go c0 end

          fun decodeConUpdateSub (ctx : string, c0 : PW.cursor, decodeOne : PW.cursor -> 'a)
              : int list * (IntInf.int * 'a) list =
            let
              val dRev = ref ([] : IntInf.int list)
              val dCnt = ref 0
              val nRev = ref ([] : (IntInf.int * 'a) list)
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => go (readRepIds (lim, #maxCons lim, ctx ^ ".deleted_constraint_ids", wt, c1, dRev, dCnt))
                      | 2 => (expectWire (ctx ^ ".new_constraints", wt, PW.Bytes);
                              bumpConAdded (ctx ^ ".new_constraints");
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val entry = decodeMapEntrySub (pwLim, ctx ^ ".new_constraints", 3, sub, decodeOne)
                              in nRev := entry :: !nRev; go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
              val () = go c0
              val dels = List.rev (!dRev)
              val () = checkStrictlyIncreasingIds (ctx ^ ".deleted_constraint_ids", dels)
            in
              (List.map (fn id => idInfToInt (ctx, id)) dels, sortAndDedupMapEntries (!nRev))
            end

          fun decodeAuxObjUpdates c0 =
            let
              val dRev = ref ([] : IntInf.int list)
              val dCnt = ref 0
              val nRev = ref ([] : (IntInf.int * raw_mo_obj) list)
              val uRev = ref ([] : (IntInf.int * mathopt_aux_obj_update) list)
              val entryCnt = ref 0
              val capAux = Int.max (64, #maxCons lim)
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => go (readRepIds (lim, capAux, "AuxiliaryObjectivesUpdatesProto.deleted_objective_ids", wt, c1, dRev, dCnt))
                      | 2 => (expectWire ("AuxiliaryObjectivesUpdatesProto.new_objectives", wt, PW.Bytes);
                              if !entryCnt + 1 > capAux then
                                E.fail (E.LimitExceeded, "AuxiliaryObjectivesUpdatesProto exceeds limit")
                              else
                                let
                                  val (sub, c2) = readSubCursor (pwLim, c1)
                                  val entry = decodeMapEntrySub (pwLim, "AuxiliaryObjectivesUpdatesProto.new_objectives", 3, sub,
                                    fn sc => decodeObjectiveProto (lim, remNnz, "AuxiliaryObjectivesUpdatesProto.new_objectives", 4, sc))
                                in entryCnt := !entryCnt + 1; nRev := entry :: !nRev; go c2 end)
                      | 3 => (expectWire ("AuxiliaryObjectivesUpdatesProto.objective_updates", wt, PW.Bytes);
                              if !entryCnt + 1 > capAux then
                                E.fail (E.LimitExceeded, "AuxiliaryObjectivesUpdatesProto exceeds limit")
                              else
                                let
                                  val (sub, c2) = readSubCursor (pwLim, c1)
                                  val entry = decodeMapEntrySub (pwLim, "AuxiliaryObjectivesUpdatesProto.objective_updates", 3, sub,
                                    fn sc =>
                                      let val ou = decodeObjUpdatesProto (lim, remNnz, "AuxiliaryObjectivesUpdatesProto.objective_updates", 4, sc)
                                      in
                                        if not (List.null (#quadUpdates ou)) then
                                          E.fail (E.UnsupportedProblemClass, "quadratic updates on auxiliary objectives are unsupported")
                                        else
                                          {senseUpdate = #senseUpdate ou, offsetUpdate = #offsetUpdate ou,
                                           linUpdates = #linUpdates ou, priorityUpdate = #priorityUpdate ou}
                                      end)
                                in entryCnt := !entryCnt + 1; uRev := entry :: !uRev; go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
              val () = go c0
              val dels = List.rev (!dRev)
              val () = checkStrictlyIncreasingIds ("AuxiliaryObjectivesUpdatesProto.deleted_objective_ids", dels)
              val newList = List.map (fn (oid, rao) =>
                if not (List.null (#quad rao)) then
                  E.fail (E.UnsupportedProblemClass, "quadratic auxiliary objective unsupported in OptModel")
                else
                  let
                    val k = idInfToInt ("AuxiliaryObjectivesUpdatesProto.new_objectives", oid)
                    val nm = if #name rao = "" then "aux_" ^ Int.toString k else #name rao
                  in
                    (k, {name = nm, priority = #priority rao,
                         sense = if #maximize rao then OptLp.Maximize else OptLp.Minimize,
                         coeffs = List.map (fn (v, c) => (idInfToInt ("aux_obj", v), c)) (#lin rao),
                         offset = #offset rao, absTol = 0.0, relTol = 0.0})
                  end) (sortAndDedupMapEntries (!nRev))
              val updList = List.map (fn (oid, au) =>
                (idInfToInt ("AuxiliaryObjectivesUpdatesProto.objective_updates", oid), au))
                (sortAndDedupMapEntries (!uRev))
            in
              delAuxRef := List.map (fn id => idInfToInt ("deleted_objective_ids", id)) dels;
              newAuxRef := newList;
              updAuxRef := updList
            end

          fun loop c =
            case PW.readTag pwLim c of
              NONE => ()
            | SOME (fnum, wt, c1) =>
                let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                in
                  case fnInt of
                    1 => loop (readRepIds (lim, #maxVars lim, "ModelUpdateProto.deleted_variable_ids", wt, c1, delVarsRev, delVarCnt))
                  | 2 => loop (readRepIds (lim, #maxCons lim, "ModelUpdateProto.deleted_linear_constraint_ids", wt, c1, delConsRev, delConCnt))
                  | 3 => (expectWire ("ModelUpdateProto.variable_updates", wt, PW.Bytes);
                          let val (sub, c2) = readSubCursor (pwLim, c1) in decodeVarUpdates sub; loop c2 end)
                  | 4 => (expectWire ("ModelUpdateProto.linear_constraint_updates", wt, PW.Bytes);
                          let val (sub, c2) = readSubCursor (pwLim, c1) in decodeLinConUpdates sub; loop c2 end)
                  | 5 => (expectWire ("ModelUpdateProto.new_variables", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val rv = decodeVariablesProto (lim, #maxVars lim, "ModelUpdateProto.new_variables", 2, sub)
                            val idsVec = Vector.fromList (#ids rv)
                            val loVec = RealVector.fromList (#lowers rv)
                            val hiVec = RealVector.fromList (#uppers rv)
                            val intVec = Vector.fromList (#ints rv)
                            val nmVec = Vector.fromList (#names rv)
                            val nv = Vector.length idsVec
                            val built = List.tabulate (nv, fn j =>
                              let
                                val id = idInfToInt ("ModelUpdateProto.new_variables", Vector.sub (idsVec, j))
                                val lo = RealVector.sub (loVec, j)
                                val hi = RealVector.sub (hiVec, j)
                                val k =
                                  if Vector.sub (intVec, j) then
                                    if Real.== (lo, 0.0) andalso Real.== (hi, 1.0) then M.Binary
                                    else M.Integer
                                  else M.Continuous
                                val nm = if Vector.length nmVec = nv then Vector.sub (nmVec, j) else ""
                              in {id = id, name = nm, lower = lo, upper = hi, kind = k} end)
                          in newVarsRef := built; loop c2 end)
                  | 6 => (expectWire ("ModelUpdateProto.new_linear_constraints", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val rlc = decodeLinConsProto (lim, #maxCons lim, "ModelUpdateProto.new_linear_constraints", 2, sub)
                            val idsVec = Vector.fromList (#ids rlc)
                            val loVec = RealVector.fromList (#lowers rlc)
                            val hiVec = RealVector.fromList (#uppers rlc)
                            val nmVec = Vector.fromList (#names rlc)
                            val nc = Vector.length idsVec
                            val built = List.tabulate (nc, fn i =>
                              {id = idInfToInt ("ModelUpdateProto.new_linear_constraints", Vector.sub (idsVec, i)),
                               name = if Vector.length nmVec = nc then Vector.sub (nmVec, i) else "",
                               lower = RealVector.sub (loVec, i),
                               upper = RealVector.sub (hiVec, i)})
                          in newConsRef := built; loop c2 end)
                  | 7 => (expectWire ("ModelUpdateProto.objective_updates", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val ou = decodeObjUpdatesProto (lim, remNnz, "ModelUpdateProto.objective_updates", 2, sub)
                          in objUpdRef := ou; loop c2 end)
                  | 8 => (expectWire ("ModelUpdateProto.linear_constraint_matrix_updates", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val (ts, used) = decodeSparseDoubleMat (lim, !remNnz, "ModelUpdateProto.linear_constraint_matrix_updates", false, 2, sub)
                          in
                            remNnz := !remNnz - used;
                            matUpdRef := List.map (fn (r, col, v) =>
                              (idInfToInt ("matrix_updates.row", r), idInfToInt ("matrix_updates.col", col), v)) ts;
                            loop c2
                          end)
                  | 9 => (expectWire ("ModelUpdateProto.quadratic_constraint_updates", wt, PW.Bytes);
                          let
                            val (sub, c2) = readSubCursor (pwLim, c1)
                            val (dels, news) = decodeConUpdateSub ("quadratic_constraint_updates", sub,
                              fn sc => decodeQuadConProto (lim, remNnz, 4, sc))
                            val mapped = List.map (fn (cid, rqc) =>
                              let val k = idInfToInt ("new_quadratic_constraint", cid)
                              in (k, {name = #name rqc, lower = #lower rqc, upper = #upper rqc,
                                      lin = List.map (fn (v, x) => (idInfToInt ("qc.lin", v), x)) (#lin rqc),
                                      quad = List.map (fn (r, col, x) => (idInfToInt ("qc.r", r), idInfToInt ("qc.c", col), x)) (#quad rqc)}) end) news
                          in delQuadRef := dels; newQuadRef := mapped; loop c2 end)
                  | 10 => (expectWire ("ModelUpdateProto.sos1_constraint_updates", wt, PW.Bytes);
                           let
                             val (sub, c2) = readSubCursor (pwLim, c1)
                             val (dels, news) = decodeConUpdateSub ("sos1_constraint_updates", sub,
                               fn sc => decodeSosConProto (lim, remNnz, 4, sc))
                             val mapped = List.map (fn (cid, rs) =>
                               let val k = idInfToInt ("new_sos1_constraint", cid)
                               in (k, rawSosToOptSos ("sos1_constraint_updates",
                                    fn vid => idInfToInt ("sos1.var", vid),
                                    "sos1_" ^ Int.toString k, rs)) end) news
                           in delSos1Ref := dels; newSos1Ref := mapped; loop c2 end)
                  | 11 => (expectWire ("ModelUpdateProto.sos2_constraint_updates", wt, PW.Bytes);
                           let
                             val (sub, c2) = readSubCursor (pwLim, c1)
                             val (dels, news) = decodeConUpdateSub ("sos2_constraint_updates", sub,
                               fn sc => decodeSosConProto (lim, remNnz, 4, sc))
                             val mapped = List.map (fn (cid, rs) =>
                               let val k = idInfToInt ("new_sos2_constraint", cid)
                               in (k, rawSosToOptSos ("sos2_constraint_updates",
                                    fn vid => idInfToInt ("sos2.var", vid),
                                    "sos2_" ^ Int.toString k, rs)) end) news
                           in delSos2Ref := dels; newSos2Ref := mapped; loop c2 end)
                  | 12 => (expectWire ("ModelUpdateProto.indicator_constraint_updates", wt, PW.Bytes);
                           let
                             val (sub, c2) = readSubCursor (pwLim, c1)
                             val (dels, news) = decodeConUpdateSub ("indicator_constraint_updates", sub,
                               fn sc => decodeIndConProto (lim, remNnz, 4, sc))
                             val mapped = List.foldr (fn ((cid, ric), acc) =>
                               case #indicatorId ric of
                                 NONE => acc
                               | SOME indId =>
                                   let
                                     val k = idInfToInt ("new_indicator_constraint", cid)
                                     val nm = if #name ric = "" then "ind" ^ Int.toString k else #name ric
                                   in
                                     (k, {name = nm,
                                          indicatorVar = idInfToInt ("ind.var", indId),
                                          activateOnZero = #activateOnZero ric,
                                          coeffs = List.map (fn (v, x) => (idInfToInt ("ind.expr", v), x)) (#expr ric),
                                          lower = #lower ric, upper = #upper ric}) :: acc
                                   end) [] news
                           in delIndRef := dels; newIndRef := mapped; loop c2 end)
                  | 13 => (expectWire ("ModelUpdateProto.auxiliary_objectives_updates", wt, PW.Bytes);
                           let val (sub, c2) = readSubCursor (pwLim, c1) in decodeAuxObjUpdates sub; loop c2 end)
                  | 14 => (expectWire ("ModelUpdateProto.second_order_cone_constraint_updates", wt, PW.Bytes);
                           let
                             val (sub, c2) = readSubCursor (pwLim, c1)
                             val (dels, news) = decodeConUpdateSub ("second_order_cone_constraint_updates", sub,
                               fn sc => decodeSocConProto (lim, remNnz, 4, sc))
                             val mapped = List.map (fn (cid, rsc) =>
                               let
                                 val k = idInfToInt ("new_soc_constraint", cid)
                                 fun mapExpr (ts, off) =
                                   (List.map (fn (v, x) => (idInfToInt ("soc.var", v), x)) ts, off)
                               in
                                 (k, {name = #name rsc,
                                      upperBound = mapExpr (#upperBound rsc),
                                      args = List.map mapExpr (#args rsc)})
                               end) news
                           in delSocRef := dels; newSocRef := mapped; loop c2 end)
                  | _ => loop (PW.skipField (pwLim, 1, wt, c1))
                end

          val () = loop (PW.fromVector pwLim bytes)
          val delVarsInf = List.rev (!delVarsRev)
          val delConsInf = List.rev (!delConsRev)
          val () = checkStrictlyIncreasingIds ("ModelUpdateProto.deleted_variable_ids", delVarsInf)
          val () = checkStrictlyIncreasingIds ("ModelUpdateProto.deleted_linear_constraint_ids", delConsInf)
          val ou = !objUpdRef
        in
          {deletedVars = List.map (fn id => idInfToInt ("deleted_variable_ids", id)) delVarsInf,
           deletedLinCons = List.map (fn id => idInfToInt ("deleted_linear_constraint_ids", id)) delConsInf,
           varLowerUpdates = !varLoRef,
           varUpperUpdates = !varHiRef,
           varIntUpdates = !varIntRef,
           linConLowerUpdates = !conLoRef,
           linConUpperUpdates = !conHiRef,
           newVars = !newVarsRef,
           newLinCons = !newConsRef,
           objSenseUpdate = #senseUpdate ou,
           objOffsetUpdate = #offsetUpdate ou,
           objLinUpdates = #linUpdates ou,
           objQuadUpdates = #quadUpdates ou,
           objPriorityUpdate = #priorityUpdate ou,
           matrixUpdates = !matUpdRef,
           deletedQuadCons = !delQuadRef,
           newQuadCons = !newQuadRef,
           deletedSocCons = !delSocRef,
           newSocCons = !newSocRef,
           deletedSos1Cons = !delSos1Ref,
           newSos1Cons = !newSos1Ref,
           deletedSos2Cons = !delSos2Ref,
           newSos2Cons = !newSos2Ref,
           deletedIndicatorCons = !delIndRef,
           newIndicatorCons = !newIndRef,
           deletedAuxObjs = !delAuxRef,
           newAuxObjs = !newAuxRef,
           auxObjUpdates = !updAuxRef}
        end)
    end

  fun editsToMathOptUpdate (baseModel : M.t, edits : M.model_edit list) : mathopt_update =
    let
      val v = M.inspect baseModel
      val baseVars = RealVector.length (#varLower v)
      val baseCons = Vector.length (#linCons v)
      val curVars = ref baseVars
      val curCons = ref baseCons
      val delVars = ref IntSet.empty
      val delCons = ref IntSet.empty
      val varLoMap = ref (IntMap.empty : real IntMap.map)
      val varHiMap = ref (IntMap.empty : real IntMap.map)
      val varIntMap = ref (IntMap.empty : bool IntMap.map)
      val conLoMap = ref (IntMap.empty : real IntMap.map)
      val conHiMap = ref (IntMap.empty : real IntMap.map)
      val newVarMap = ref (IntMap.empty : mathopt_new_var IntMap.map)
      val newConMap = ref (IntMap.empty : mathopt_new_lin_con IntMap.map)
      val objLinMap = ref (IntMap.empty : real IntMap.map)
      val matMap = ref (IntMap.empty : (real IntMap.map) IntMap.map)

      fun isLiveVar idx =
        idx >= 0 andalso idx < !curVars andalso not (IntSet.member (!delVars, idx)) andalso
        (idx < baseVars orelse IntMap.member (!newVarMap, idx))

      fun isLiveCon idx =
        idx >= 0 andalso idx < !curCons andalso not (IntSet.member (!delCons, idx)) andalso
        (idx < baseCons orelse IntMap.member (!newConMap, idx))

      fun stripVarFromMat varIdx =
        matMap := IntMap.map (fn row => IntMap.remove (row, varIdx)) (!matMap)

      fun applyOne (edit : M.model_edit) : unit =
        case edit of
          M.UpdateVarBounds {idx, lower, upper} =>
            if idx < 0 orelse idx >= !curVars then
              E.fail (E.ShapeMismatch, "UpdateVarBounds variable index out of range")
            else if not (isLiveVar idx) then
              E.fail (E.InvalidModel, "UpdateVarBounds cannot modify deleted variable")
            else
              (checkBoundPair ("UpdateVarBounds", lower, upper);
               if idx < baseVars then
                 (varLoMap := IntMap.insert (!varLoMap, idx, lower);
                  varHiMap := IntMap.insert (!varHiMap, idx, upper))
               else
                 case IntMap.find (!newVarMap, idx) of
                   SOME nv =>
                     newVarMap := IntMap.insert (!newVarMap, idx,
                       {id = #id nv, name = #name nv, lower = lower, upper = upper, kind = #kind nv})
                 | NONE => E.fail (E.InvalidModel, "UpdateVarBounds variable missing"))
        | M.UpdateVarKind {idx, kind} =>
            if idx < 0 orelse idx >= !curVars then
              E.fail (E.ShapeMismatch, "UpdateVarKind variable index out of range")
            else if not (isLiveVar idx) then
              E.fail (E.InvalidModel, "UpdateVarKind cannot modify deleted variable")
            else
              let val isInt = (kind = M.Integer orelse kind = M.Binary)
              in
                if idx < baseVars then
                  (varIntMap := IntMap.insert (!varIntMap, idx, isInt);
                   if kind = M.Binary then
                     let
                       val curLo = case IntMap.find (!varLoMap, idx) of SOME x => x | NONE => RealVector.sub (#varLower v, idx)
                       val curHi = case IntMap.find (!varHiMap, idx) of SOME x => x | NONE => RealVector.sub (#varUpper v, idx)
                       val lo' = Real.max (0.0, curLo)
                       val hi' = Real.min (1.0, curHi)
                     in
                       if Real.!= (lo', curLo) then varLoMap := IntMap.insert (!varLoMap, idx, lo') else ();
                       if Real.!= (hi', curHi) then varHiMap := IntMap.insert (!varHiMap, idx, hi') else ()
                     end
                   else ())
                else
                  case IntMap.find (!newVarMap, idx) of
                    SOME nv =>
                      let
                        val (lo', hi') =
                          case kind of
                            M.Binary => (Real.max (0.0, #lower nv), Real.min (1.0, #upper nv))
                          | _ => (#lower nv, #upper nv)
                      in
                        newVarMap := IntMap.insert (!newVarMap, idx,
                          {id = #id nv, name = #name nv, lower = lo', upper = hi', kind = kind})
                      end
                  | NONE => E.fail (E.InvalidModel, "UpdateVarKind variable missing")
              end
        | M.UpdateLinObjCoeff {idx, coeff} =>
            if idx < 0 orelse idx >= !curVars then
              E.fail (E.ShapeMismatch, "UpdateLinObjCoeff variable index out of range")
            else if not (isLiveVar idx) then
              E.fail (E.InvalidModel, "UpdateLinObjCoeff cannot modify deleted variable")
            else
              (checkFinite ("UpdateLinObjCoeff", coeff);
               objLinMap := IntMap.insert (!objLinMap, idx, coeff))
        | M.UpdateLinConBounds {conIdx, lower, upper} =>
            if conIdx < 0 orelse conIdx >= !curCons then
              E.fail (E.ShapeMismatch, "UpdateLinConBounds constraint index out of range")
            else if not (isLiveCon conIdx) then
              E.fail (E.InvalidModel, "UpdateLinConBounds cannot modify deleted constraint")
            else
              (checkBoundPair ("UpdateLinConBounds", lower, upper);
               if conIdx < baseCons then
                 (conLoMap := IntMap.insert (!conLoMap, conIdx, lower);
                  conHiMap := IntMap.insert (!conHiMap, conIdx, upper))
               else
                 case IntMap.find (!newConMap, conIdx) of
                   SOME nc =>
                     newConMap := IntMap.insert (!newConMap, conIdx,
                       {id = #id nc, name = #name nc, lower = lower, upper = upper})
                 | NONE => E.fail (E.InvalidModel, "UpdateLinConBounds constraint missing"))
        | M.UpdateLinConCoeff {conIdx, varIdx, coeff} =>
            if conIdx < 0 orelse conIdx >= !curCons then
              E.fail (E.ShapeMismatch, "UpdateLinConCoeff constraint index out of range")
            else if not (isLiveCon conIdx) then
              E.fail (E.InvalidModel, "UpdateLinConCoeff cannot modify deleted constraint")
            else if varIdx < 0 orelse varIdx >= !curVars then
              E.fail (E.ShapeMismatch, "UpdateLinConCoeff variable index out of range")
            else if not (isLiveVar varIdx) then
              E.fail (E.InvalidModel, "UpdateLinConCoeff cannot reference deleted variable")
            else
              (checkFinite ("UpdateLinConCoeff", coeff);
               let
                 val row = case IntMap.find (!matMap, conIdx) of SOME rm => rm | NONE => IntMap.empty
               in
                 matMap := IntMap.insert (!matMap, conIdx, IntMap.insert (row, varIdx, coeff))
               end)
        | M.AddVarsEdit {count, names, lower, upper, kind} =>
            let
              val () =
                if count < 0 then E.fail (E.InvalidModel, "AddVarsEdit count must be non-negative")
                else checkBoundPair ("AddVarsEdit", lower, upper)
              val (loEff, hiEff) =
                case kind of
                  M.Binary => (Real.max (0.0, lower), Real.min (1.0, upper))
                | _ => (lower, upper)
              val baseId = !curVars
              val ns =
                case names of
                  NONE => List.tabulate (count, fn k => "x" ^ Int.toString (baseId + k))
                | SOME xs =>
                    if List.length xs <> count then
                      E.fail (E.ShapeMismatch, "AddVarsEdit names length must equal count")
                    else xs
              fun ins ([], _) = ()
                | ins (nm :: rest, k) =
                    (newVarMap := IntMap.insert (!newVarMap, baseId + k,
                       {id = baseId + k, name = nm, lower = loEff, upper = hiEff, kind = kind});
                     ins (rest, k + 1))
            in
              ins (ns, 0);
              curVars := baseId + count
            end
        | M.AddLinConEdit {name, coeffs, lower, upper} =>
            let
              val () = checkBoundPair ("AddLinConEdit " ^ name, lower, upper)
              val conId = !curCons
              val row =
                List.foldl (fn ((j, c), acc) =>
                  if j < 0 orelse j >= !curVars then
                    E.fail (E.ShapeMismatch, "AddLinConEdit variable index out of range")
                  else if not (isLiveVar j) then
                    E.fail (E.InvalidModel, "AddLinConEdit references deleted variable")
                  else
                    (checkFinite ("AddLinConEdit coeff", c);
                     IntMap.insertWith (fn (a, b) => a + b) (acc, j, c)))
                  IntMap.empty coeffs
              val rowNz = IntMap.filter (fn c => Real.!= (c, 0.0)) row
            in
              newConMap := IntMap.insert (!newConMap, conId,
                {id = conId, name = name, lower = lower, upper = upper});
              if not (IntMap.isEmpty rowNz) then
                matMap := IntMap.insert (!matMap, conId, rowNz)
              else ();
              curCons := conId + 1
            end
        | M.DeleteVar idx =>
            if idx < 0 orelse idx >= !curVars then
              E.fail (E.ShapeMismatch, "DeleteVar variable index out of range")
            else
              (if idx < baseVars then
                 (delVars := IntSet.add (!delVars, idx);
                  varLoMap := IntMap.remove (!varLoMap, idx);
                  varHiMap := IntMap.remove (!varHiMap, idx);
                  varIntMap := IntMap.remove (!varIntMap, idx))
               else
                 newVarMap := IntMap.remove (!newVarMap, idx);
               objLinMap := IntMap.remove (!objLinMap, idx);
               stripVarFromMat idx)
        | M.DeleteLinCon conIdx =>
            if conIdx < 0 orelse conIdx >= !curCons then
              E.fail (E.ShapeMismatch, "DeleteLinCon constraint index out of range")
            else
              (if conIdx < baseCons then
                 (delCons := IntSet.add (!delCons, conIdx);
                  conLoMap := IntMap.remove (!conLoMap, conIdx);
                  conHiMap := IntMap.remove (!conHiMap, conIdx))
               else
                 newConMap := IntMap.remove (!newConMap, conIdx);
               matMap := IntMap.remove (!matMap, conIdx))

      val () = List.app applyOne edits
      val matTripsRev =
        IntMap.foldli (fn (r, row, acc) =>
          IntMap.foldli (fn (c, x, acc2) => (r, c, x) :: acc2) acc row)
          [] (!matMap)
    in
      {deletedVars = IntSet.toList (!delVars),
       deletedLinCons = IntSet.toList (!delCons),
       varLowerUpdates = IntMap.toList (!varLoMap),
       varUpperUpdates = IntMap.toList (!varHiMap),
       varIntUpdates = IntMap.toList (!varIntMap),
       linConLowerUpdates = IntMap.toList (!conLoMap),
       linConUpperUpdates = IntMap.toList (!conHiMap),
       newVars = IntMap.values (!newVarMap),
       newLinCons = IntMap.values (!newConMap),
       objSenseUpdate = NONE,
       objOffsetUpdate = NONE,
       objLinUpdates = IntMap.toList (!objLinMap),
       objQuadUpdates = [],
       objPriorityUpdate = NONE,
       matrixUpdates = List.rev matTripsRev,
       deletedQuadCons = [],
       newQuadCons = [],
       deletedSocCons = [],
       newSocCons = [],
       deletedSos1Cons = [],
       newSos1Cons = [],
       deletedSos2Cons = [],
       newSos2Cons = [],
       deletedIndicatorCons = [],
       newIndicatorCons = [],
       deletedAuxObjs = [],
       newAuxObjs = [],
       auxObjUpdates = []}
    end

  fun encodeMathOptUpdate (baseModel : M.t, edits : M.model_edit list) : Word8Vector.vector =
    encodeMathOptUpdateRaw (editsToMathOptUpdate (baseModel, edits))

  (* Translate the core variable/linear-constraint/objective-linear parts of `upd` into `model_edit list`. *)
  fun coreUpdateToEdits (baseModel : M.t, upd : mathopt_update) : M.model_edit list =
    let
      val v = M.inspect baseModel
      val baseVars = RealVector.length (#varLower v)
      val baseCons = Vector.length (#linCons v)

      val () = List.app (fn id =>
        if id < 0 orelse id >= baseVars then
          E.fail (E.CodecError, "ModelUpdateProto deleted_variable_ids out of base model range")
        else ()) (#deletedVars upd)
      val () = List.app (fn id =>
        if id < 0 orelse id >= baseCons then
          E.fail (E.CodecError, "ModelUpdateProto deleted_linear_constraint_ids out of base model range")
        else ()) (#deletedLinCons upd)
      val delVarSet = IntSet.fromList (#deletedVars upd)
      val delConSet = IntSet.fromList (#deletedLinCons upd)

      (* Verify contiguous IDs for newVars and newLinCons *)
      fun chkNewIds (ctx, expected, []) = expected
        | chkNewIds (ctx, expected, id :: rest) =
            if id <> expected then
              E.fail (E.CodecError, ctx ^ ": expected contiguous new id " ^ Int.toString expected
                                    ^ ", got " ^ Int.toString id)
            else chkNewIds (ctx, expected + 1, rest)
      val totalVars = chkNewIds ("ModelUpdateProto.new_variables", baseVars, List.map #id (#newVars upd))
      val totalCons = chkNewIds ("ModelUpdateProto.new_linear_constraints", baseCons, List.map #id (#newLinCons upd))

      val varLoMap =
        List.foldl (fn ((idx, x), acc) =>
          if idx < 0 orelse idx >= baseVars orelse IntSet.member (delVarSet, idx) then
            E.fail (E.CodecError, "ModelUpdateProto variable_updates.lower_bounds invalid var id")
          else IntMap.insert (acc, idx, x)) IntMap.empty (#varLowerUpdates upd)
      val varHiMap =
        List.foldl (fn ((idx, x), acc) =>
          if idx < 0 orelse idx >= baseVars orelse IntSet.member (delVarSet, idx) then
            E.fail (E.CodecError, "ModelUpdateProto variable_updates.upper_bounds invalid var id")
          else IntMap.insert (acc, idx, x)) IntMap.empty (#varUpperUpdates upd)
      val varIntMap =
        List.foldl (fn ((idx, b), acc) =>
          if idx < 0 orelse idx >= baseVars orelse IntSet.member (delVarSet, idx) then
            E.fail (E.CodecError, "ModelUpdateProto variable_updates.integers invalid var id")
          else IntMap.insert (acc, idx, b)) IntMap.empty (#varIntUpdates upd)

      val conLoMap =
        List.foldl (fn ((idx, x), acc) =>
          if idx < 0 orelse idx >= baseCons orelse IntSet.member (delConSet, idx) then
            E.fail (E.CodecError, "ModelUpdateProto linear_constraint_updates.lower_bounds invalid con id")
          else IntMap.insert (acc, idx, x)) IntMap.empty (#linConLowerUpdates upd)
      val conHiMap =
        List.foldl (fn ((idx, x), acc) =>
          if idx < 0 orelse idx >= baseCons orelse IntSet.member (delConSet, idx) then
            E.fail (E.CodecError, "ModelUpdateProto linear_constraint_updates.upper_bounds invalid con id")
          else IntMap.insert (acc, idx, x)) IntMap.empty (#linConUpperUpdates upd)

      val () = List.app (fn (idx, _) =>
        if idx < 0 orelse idx >= totalVars orelse IntSet.member (delVarSet, idx) then
          E.fail (E.CodecError, "ModelUpdateProto objective_updates.linear_coefficients invalid var id")
        else ()) (#objLinUpdates upd)

      val (newRowMap, existingMatRev) =
        List.foldl (fn ((cid, vid, c), (rm, exAcc)) =>
          if cid < 0 orelse cid >= totalCons orelse IntSet.member (delConSet, cid) then
            E.fail (E.CodecError, "ModelUpdateProto linear_constraint_matrix_updates invalid row id")
          else if vid < 0 orelse vid >= totalVars orelse IntSet.member (delVarSet, vid) then
            E.fail (E.CodecError, "ModelUpdateProto linear_constraint_matrix_updates invalid col id")
          else if cid >= baseCons then
            if Real.!= (c, 0.0) then
              let val cur = case IntMap.find (rm, cid) of SOME xs => xs | NONE => []
              in (IntMap.insert (rm, cid, (vid, c) :: cur), exAcc) end
            else (rm, exAcc)
          else (rm, (cid, vid, c) :: exAcc))
          (IntMap.empty, []) (#matrixUpdates upd)

      val editsRev = ref ([] : M.model_edit list)
      fun emit e = editsRev := e :: !editsRev

      (* 1. Deletions *)
      val () = List.app (fn id => emit (M.DeleteVar id)) (#deletedVars upd)
      val () = List.app (fn id => emit (M.DeleteLinCon id)) (#deletedLinCons upd)

      (* 2. Existing variable kind & bound updates *)
      val touchedVars =
        IntSet.toList (IntSet.union (IntSet.fromList (IntMap.keys varIntMap),
          IntSet.union (IntSet.fromList (IntMap.keys varLoMap), IntSet.fromList (IntMap.keys varHiMap))))
      val () = List.app (fn idx =>
        let
          val lo = case IntMap.find (varLoMap, idx) of SOME x => x | NONE => RealVector.sub (#varLower v, idx)
          val hi = case IntMap.find (varHiMap, idx) of SOME x => x | NONE => RealVector.sub (#varUpper v, idx)
          val () =
            case IntMap.find (varIntMap, idx) of
              NONE => ()
            | SOME isInt =>
                let
                  val k =
                    if isInt then
                      if Real.== (lo, 0.0) andalso Real.== (hi, 1.0) then M.Binary
                      else M.Integer
                    else M.Continuous
                in emit (M.UpdateVarKind {idx = idx, kind = k}) end
          val () =
            if IntMap.member (varLoMap, idx) orelse IntMap.member (varHiMap, idx) then
              emit (M.UpdateVarBounds {idx = idx, lower = lo, upper = hi})
            else ()
        in () end) touchedVars

      (* 3. Existing linear constraint bound updates *)
      val touchedCons =
        IntSet.toList (IntSet.union (IntSet.fromList (IntMap.keys conLoMap), IntSet.fromList (IntMap.keys conHiMap)))
      val () = List.app (fn conIdx =>
        let
          val oldCon = Vector.sub (#linCons v, conIdx)
          val lo = case IntMap.find (conLoMap, conIdx) of SOME x => x | NONE => #lower oldCon
          val hi = case IntMap.find (conHiMap, conIdx) of SOME x => x | NONE => #upper oldCon
        in emit (M.UpdateLinConBounds {conIdx = conIdx, lower = lo, upper = hi}) end) touchedCons

      (* 4. New variables *)
      val () = List.app (fn nv =>
        emit (M.AddVarsEdit {
          count = 1,
          names = if #name nv = "" then NONE else SOME [#name nv],
          lower = #lower nv,
          upper = #upper nv,
          kind = #kind nv
        })) (#newVars upd)

      (* 5. New linear constraints (with folded matrix rows) *)
      val () = List.app (fn nc =>
        let
          val cname = if #name nc = "" then "c" ^ Int.toString (#id nc) else #name nc
          val coeffs = case IntMap.find (newRowMap, #id nc) of SOME xs => List.rev xs | NONE => []
        in
          emit (M.AddLinConEdit {name = cname, coeffs = coeffs, lower = #lower nc, upper = #upper nc})
        end) (#newLinCons upd)

      (* 6. Linear objective updates *)
      val () = List.app (fn (idx, coeff) =>
        emit (M.UpdateLinObjCoeff {idx = idx, coeff = coeff})) (#objLinUpdates upd)

      (* 7. Existing linear constraint matrix updates *)
      val () = List.app (fn (conIdx, varIdx, coeff) =>
        emit (M.UpdateLinConCoeff {conIdx = conIdx, varIdx = varIdx, coeff = coeff})) (List.rev existingMatRev)
    in
      List.rev (!editsRev)
    end

  fun decodeMathOptUpdate (lim : L.t) (baseModel : M.t) (bytes : Word8Vector.vector) : M.model_edit list =
    let
      val upd = decodeMathOptUpdateRaw lim bytes
      val () =
        if isSome (#objSenseUpdate upd) orelse isSome (#objOffsetUpdate upd) orelse
           not (List.null (#objQuadUpdates upd)) orelse isSome (#objPriorityUpdate upd) orelse
           not (List.null (#deletedQuadCons upd)) orelse not (List.null (#newQuadCons upd)) orelse
           not (List.null (#deletedSocCons upd)) orelse not (List.null (#newSocCons upd)) orelse
           not (List.null (#deletedSos1Cons upd)) orelse not (List.null (#newSos1Cons upd)) orelse
           not (List.null (#deletedSos2Cons upd)) orelse not (List.null (#newSos2Cons upd)) orelse
           not (List.null (#deletedIndicatorCons upd)) orelse not (List.null (#newIndicatorCons upd)) orelse
           not (List.null (#deletedAuxObjs upd)) orelse not (List.null (#newAuxObjs upd)) orelse
           not (List.null (#auxObjUpdates upd)) then
          E.fail (E.UnsupportedProblemClass,
            "ModelUpdateProto contains updates beyond OptModel.model_edit; use decodeMathOptUpdateRaw and applyMathOptUpdate")
        else ()
    in
      coreUpdateToEdits (baseModel, upd)
    end

  fun applyMathOptUpdate (upd : mathopt_update) (model : M.t) : M.t =
    let
      val () =
        if not (List.null (#deletedQuadCons upd)) orelse not (List.null (#deletedSocCons upd)) orelse
           not (List.null (#deletedSos1Cons upd)) orelse not (List.null (#deletedSos2Cons upd)) orelse
           not (List.null (#deletedIndicatorCons upd)) orelse not (List.null (#deletedAuxObjs upd)) orelse
           not (List.null (#auxObjUpdates upd)) orelse isSome (#objPriorityUpdate upd) then
          E.fail (E.UnsupportedProblemClass,
            "applyMathOptUpdate does not support deleting non-linear constraints or modifying auxiliary objectives in place")
        else ()
      val edits = coreUpdateToEdits (model, upd)
      val m1 = M.applyEdits edits model
      val m2 =
        case #objSenseUpdate upd of
          NONE => m1
        | SOME s => M.setSense (s, m1)
      val m3 =
        case #objOffsetUpdate upd of
          NONE => m2
        | SOME off =>
            let val v2 = M.inspect m2
            in M.setLinObj {coeffs = #linObj v2, offset = off} m2 end
      val n = RealVector.length (#varLower (M.inspect m3))
      val m4 =
        case #objQuadUpdates upd of
          [] => m3
        | qUpds =>
            let
              val curUpper =
                case #quadObj (M.inspect m3) of
                  NONE => []
                | SOME qMat => symMatToUpperTerms ("applyMathOptUpdate.quadObj", qMat)
              val map0 =
                List.foldl (fn ((r, c, v), acc) =>
                  let val row = case IntMap.find (acc, r) of SOME rm => rm | NONE => IntMap.empty
                  in IntMap.insert (acc, r, IntMap.insert (row, c, v)) end)
                  IntMap.empty curUpper
              val map1 =
                List.foldl (fn ((r, c, v), acc) =>
                  if r < 0 orelse r >= n orelse c < 0 orelse c >= n then
                    E.fail (E.ShapeMismatch, "applyMathOptUpdate objQuadUpdates index out of range")
                  else if r > c then
                    E.fail (E.InvalidModel, "applyMathOptUpdate objQuadUpdates must be upper triangular")
                  else
                    let
                      val row = case IntMap.find (acc, r) of SOME rm => rm | NONE => IntMap.empty
                      val row' = if Real.== (v, 0.0) then IntMap.remove (row, c) else IntMap.insert (row, c, v)
                    in IntMap.insert (acc, r, row') end)
                  map0 qUpds
              val merged =
                IntMap.foldli (fn (r, row, acc) =>
                  IntMap.foldli (fn (c, v, acc2) => (r, c, v) :: acc2) acc row)
                  [] map1
            in
              M.setQuadObj (upperTermsToSymMat (n, merged)) m3
            end
      val m5 =
        List.foldl (fn ((cid, qc), acc) =>
          let
            val cname = if #name qc = "" then "q" ^ Int.toString cid else #name qc
            val () = List.app (fn (r, c, _) =>
              if r < 0 orelse r >= n orelse c < 0 orelse c >= n then
                E.fail (E.ShapeMismatch, "applyMathOptUpdate newQuadCons variable index out of range")
              else if r > c then
                E.fail (E.InvalidModel, "applyMathOptUpdate newQuadCons must be upper triangular")
              else ()) (#quad qc)
            val qMat = upperTermsToSymMat (n, #quad qc)
          in
            M.addQuadCon {name = cname, q = qMat, lin = #lin qc, lower = #lower qc, upper = #upper qc} acc
          end) m4 (#newQuadCons upd)
      val m6 =
        List.foldl (fn ((cid, sc), acc) =>
          let
            val cname = if #name sc = "" then "soc" ^ Int.toString cid else #name sc
            val rawArgs = if List.null (#args sc) then [([], 0.0)] else #args sc
            val allRows = (#upperBound sc) :: rawArgs
            val dim = List.length allRows
            val tripsRev = ref ([] : (int * int * real) list)
            val offsRev = ref ([] : real list)
            val () =
              let
                fun go ([], _) = ()
                  | go ((ts, off) :: rest, r) =
                      (List.app (fn (j, v) =>
                         if j < 0 orelse j >= n then
                           E.fail (E.ShapeMismatch, "applyMathOptUpdate newSocCons variable index out of range")
                         else tripsRev := (r, j, v) :: !tripsRev) ts;
                       offsRev := off :: !offsRev;
                       go (rest, r + 1))
              in go (allRows, 0) end
            val aMat = SparseMat.fromTriplets TensorDtype.f64 {rows = dim, cols = n, entries = List.rev (!tripsRev)}
          in
            M.addSocCon {name = cname, kind = M.StandardSoc,
                         a = aMat, b = RealVector.fromList (List.rev (!offsRev))} acc
          end) m5 (#newSocCons upd)
      val m7 = List.foldl (fn ((_, sc), acc) => M.addSos1Con sc acc) m6 (#newSos1Cons upd)
      val m8 = List.foldl (fn ((_, sc), acc) => M.addSos2Con sc acc) m7 (#newSos2Cons upd)
      val m9 = List.foldl (fn ((_, ic), acc) => M.addIndicatorCon ic acc) m8 (#newIndicatorCons upd)
      val m10 = List.foldl (fn ((_, ao), acc) => M.addAuxObjective ao acc) m9 (#newAuxObjs upd)
    in
      m10
    end

  (* ================================================================
     9. MathOpt SolveResultProto (ortools/math_opt/result.proto & solution.proto)
     ================================================================ *)

  fun feasToInt (f : mathopt_feasibility) : int =
    case f of
      FeasUnspecified => 0
    | FeasUndetermined => 1
    | FeasFeasible => 2
    | FeasInfeasible => 3

  fun intToFeas (ctx : string, k : int) : mathopt_feasibility =
    case k of
      0 => FeasUnspecified
    | 1 => FeasUndetermined
    | 2 => FeasFeasible
    | 3 => FeasInfeasible
    | _ => E.fail (E.CodecError, ctx ^ ": unknown FeasibilityStatusProto enum " ^ Int.toString k)

  fun limitToInt (l : mathopt_limit) : int =
    case l of
      LimitUnspecified => 0
    | LimitUndetermined => 1
    | LimitIteration => 2
    | LimitTime => 3
    | LimitNode => 4
    | LimitSolution => 5
    | LimitMemory => 6
    | LimitObjective => 7
    | LimitNorm => 8
    | LimitInterrupted => 9
    | LimitSlowProgress => 10
    | LimitOther => 11
    | LimitCutoff => 12

  fun intToLimit (ctx : string, k : int) : mathopt_limit =
    case k of
      0 => LimitUnspecified
    | 1 => LimitUndetermined
    | 2 => LimitIteration
    | 3 => LimitTime
    | 4 => LimitNode
    | 5 => LimitSolution
    | 6 => LimitMemory
    | 7 => LimitObjective
    | 8 => LimitNorm
    | 9 => LimitInterrupted
    | 10 => LimitSlowProgress
    | 11 => LimitOther
    | 12 => LimitCutoff
    | _ => E.fail (E.CodecError, ctx ^ ": unknown LimitProto enum " ^ Int.toString k)

  fun basisStatusToInt (bs : OptLp.basis_status) : int =
    case bs of
      OptLp.FreeSuperbasic => 1
    | OptLp.AtLower => 2
    | OptLp.AtUpper => 3
    | OptLp.Fixed => 4
    | OptLp.Basic => 5

  fun intToBasisStatus (ctx : string, k : int) : OptLp.basis_status =
    case k of
      1 => OptLp.FreeSuperbasic
    | 2 => OptLp.AtLower
    | 3 => OptLp.AtUpper
    | 4 => OptLp.Fixed
    | 5 => OptLp.Basic
    | _ => E.fail (E.CodecError, ctx ^ ": invalid BasisStatusProto enum " ^ Int.toString k)

  fun statusAndLimitToTermination (st : M.status, lim : mathopt_limit, detail : string) : int * int * string =
    case st of
      OptLp.Optimal => (1, 0, detail)
    | OptLp.Infeasible => (2, 0, detail)
    | OptLp.Unbounded => (3, 0, detail)
    | OptLp.InfeasibleOrUnbounded => (4, 0, detail)
    | OptLp.Suboptimal =>
        if lim = LimitUnspecified then (5, 0, detail)
        else (9, limitToInt lim, detail)
    | OptLp.MaxIter =>
        let val l = if lim = LimitUnspecified then LimitIteration else lim
        in (6, limitToInt l, detail) end
    | OptLp.MaxNodes =>
        let val l = if lim = LimitUnspecified then LimitNode else lim
        in (6, limitToInt l, detail) end
    | OptLp.MaxEvals =>
        let
          val l = if lim = LimitUnspecified then LimitOther else lim
          val d = if detail = "" then "MaxEvals" else detail
        in (6, limitToInt l, d) end
    | OptLp.Stalled => (7, limitToInt lim, detail)

  fun terminationToStatus (reason : int, lim : mathopt_limit, detail : string) : M.status =
    case reason of
      1 => OptLp.Optimal
    | 2 => OptLp.Infeasible
    | 3 => OptLp.Unbounded
    | 4 => OptLp.InfeasibleOrUnbounded
    | 5 => OptLp.Suboptimal
    | 9 => OptLp.Suboptimal
    | 6 =>
        (case lim of
           LimitNode => OptLp.MaxNodes
         | LimitOther => if detail = "MaxEvals" then OptLp.MaxEvals else OptLp.MaxIter
         | LimitSlowProgress => OptLp.Stalled
         | _ => OptLp.MaxIter)
    | 7 => OptLp.Stalled
    | 8 => OptLp.Stalled
    | 0 => OptLp.Stalled
    | _ => E.fail (E.CodecError, "TerminationProto: unknown TerminationReasonProto enum " ^ Int.toString reason)

  fun mathOptResultFromSolution (sol : M.solution) : mathopt_result =
    let
      fun vecToIndexed (v : RealVector.vector) : (int * real) list =
        List.tabulate (RealVector.length v, fn i => (i, RealVector.sub (v, i)))
      val st = #status sol
      val lim =
        case st of
          OptLp.MaxIter => LimitIteration
        | OptLp.MaxNodes => LimitNode
        | OptLp.MaxEvals => LimitOther
        | _ => LimitUnspecified
      val detail = if st = OptLp.MaxEvals then "MaxEvals" else ""
      val pStat =
        case st of
          OptLp.Optimal => FeasFeasible
        | OptLp.Suboptimal => FeasFeasible
        | OptLp.Unbounded => FeasFeasible
        | OptLp.Infeasible => FeasInfeasible
        | _ => FeasUndetermined
      val dStat =
        case st of
          OptLp.Optimal => FeasFeasible
        | OptLp.Unbounded => FeasInfeasible
        | _ => FeasUndetermined
      val objFin = Real.isFinite (#objVal sol)
      val primalOpt =
        if objFin andalso (RealVector.length (#x sol) > 0 orelse st = OptLp.Optimal orelse st = OptLp.Suboptimal) then
          SOME {
            variableValues = vecToIndexed (#x sol),
            objectiveValue = #objVal sol,
            auxObjectiveValues = [],
            feasibilityStatus = pStat
          }
        else NONE
      val dualOpt =
        if RealVector.length (#yLin sol) > 0 orelse RealVector.length (#zVars sol) > 0 then
          SOME {
            dualValues = vecToIndexed (#yLin sol),
            reducedCosts = vecToIndexed (#zVars sol),
            quadDualValues = [],
            objectiveValue = if st = OptLp.Optimal andalso objFin then SOME (#objVal sol) else NONE,
            feasibilityStatus = dStat
          }
        else NONE
      val sols =
        if isSome primalOpt orelse isSome dualOpt then
          [{primal = primalOpt, dual = dualOpt, basis = NONE}]
        else []
      val pb = if not (Real.isNan (#objVal sol)) then #objVal sol else 0.0
      val db = if st = OptLp.Optimal andalso objFin then #objVal sol else 0.0
    in
      {status = st,
       limit = lim,
       detail = detail,
       primalStatus = pStat,
       dualStatus = dStat,
       primalOrDualInfeasible = (st = OptLp.InfeasibleOrUnbounded),
       primalBound = pb,
       dualBound = db,
       solutions = sols,
       primalRays = [],
       dualRays = [],
       solveTimeSec = 0.0,
       simplexIterations = Int.max (0, #iterations sol),
       barrierIterations = 0,
       firstOrderIterations = 0,
       nodeCount = 0}
    end

  fun mathOptResultToSolution ({numVars, numLinCons, problemClass} : {
        numVars : int,
        numLinCons : int,
        problemClass : M.problem_class
      }) (res : mathopt_result) : M.solution =
    let
      val () =
        if numVars < 0 orelse numLinCons < 0 then
          E.fail (E.ShapeMismatch, "mathOptResultToSolution dimensions must be non-negative")
        else ()
      fun fillVec (ctx, len, entries) =
        let
          val arr = RealArray.array (len, 0.0)
          val () = List.app (fn (j, v) =>
            if j < 0 orelse j >= len then
              E.fail (E.ShapeMismatch, ctx ^ " index " ^ Int.toString j ^ " out of bounds")
            else RealArray.update (arr, j, v)) entries
        in RealArray.vector arr end
      val (xVec, yVec, zVec, objVal) =
        case #solutions res of
          [] => (RealArray.vector (RealArray.array (numVars, 0.0)),
                 RealVector.fromList [],
                 RealVector.fromList [],
                 #primalBound res)
        | firstSol :: _ =>
            let
              val (xv, ov) =
                case #primal firstSol of
                  NONE => (RealArray.vector (RealArray.array (numVars, 0.0)), #primalBound res)
                | SOME p => (fillVec ("primal.variableValues", numVars, #variableValues p), #objectiveValue p)
              val (yv, zv) =
                case #dual firstSol of
                  NONE => (RealVector.fromList [], RealVector.fromList [])
                | SOME d =>
                    (if List.null (#dualValues d) then RealVector.fromList []
                     else fillVec ("dual.dualValues", numLinCons, #dualValues d),
                     if List.null (#reducedCosts d) then RealVector.fromList []
                     else fillVec ("dual.reducedCosts", numVars, #reducedCosts d))
            in (xv, yv, zv, ov) end
      val iters = #simplexIterations res + #barrierIterations res + #firstOrderIterations res + #nodeCount res
    in
      {status = #status res,
       problemClass = problemClass,
       objVal = objVal,
       x = xVec,
       yLin = yVec,
       zVars = zVec,
       sdpPrimals = [],
       sdpDuals = [],
       primalRes = 0.0,
       dualRes = 0.0,
       dualityGap = 0.0,
       iterations = iters}
    end

  fun encodeSparseBasisVec (ctx : string, pairs : (int * OptLp.basis_status) list) : Word8Vector.vector =
    let
      val m = List.foldl (fn ((id, bs), acc) =>
        (checkNonNegId (ctx, id); IntMap.insert (acc, id, basisStatusToInt bs)))
        IntMap.empty pairs
      val ls = IntMap.toList m
      val buf = ByteBuf.new (Int.max (16, List.length ls * 4))
      val () = pushPackedInt64 (buf, 1, List.map #1 ls)
      val () = pushPackedInt64 (buf, 2, List.map #2 ls)
    in
      ByteBuf.toVector buf
    end

  fun decodeSparseBasisVec (lim : L.t, cap : int, ctx : string, depth : int,
                            c0 : PW.cursor) : (int * OptLp.basis_status) list * int =
    let
      val baseLim = mkPwLimits (lim, Int.max (1, cap))
      val idsRev = ref ([] : IntInf.int list)
      val idCnt = ref 0
      val stRev = ref ([] : int list)
      val stCnt = ref 0
      fun loop c =
        case PW.readTag baseLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => loop (readRepIds (lim, cap, ctx ^ ".ids", wt, c1, idsRev, idCnt))
              | 2 => loop (readRepEnums (lim, cap, ctx ^ ".values", wt, c1, stRev, stCnt))
              | _ => loop (PW.skipField (baseLim, depth, wt, c1))
            end
      val () = loop c0
      val () =
        if !idCnt <> !stCnt then
          E.fail (E.CodecError, ctx ^ ": ids length does not match values length")
        else ()
      val ids = List.rev (!idsRev)
      val sts = List.rev (!stRev)
      val () = checkStrictlyIncreasingIds (ctx, ids)
      fun zipPair ([], [], acc) = List.rev acc
        | zipPair (id :: is, s :: ss, acc) =
            zipPair (is, ss, (idInfToInt (ctx, id), intToBasisStatus (ctx, s)) :: acc)
        | zipPair _ = E.fail (E.CodecError, ctx ^ ": length mismatch")
    in
      (zipPair (ids, sts, []), !idCnt)
    end

  fun encodeDuration (secs : real) : Word8Vector.vector =
    let
      val () =
        if not (Real.isFinite secs) then
          E.fail (E.NonFiniteInput, "SolveStatsProto.solve_time must be finite")
        else if secs < 0.0 then
          E.fail (E.InvalidModel, "SolveStatsProto.solve_time must be non-negative")
        else if secs >= 9.0e18 then
          E.fail (E.InvalidModel, "SolveStatsProto.solve_time exceeds int64 seconds range")
        else ()
      val wholeLarge = Real.toLargeInt IEEEReal.TO_NEGINF secs
      val wholeInf = IntInf.fromLarge wholeLarge
      val frac = secs - Real.fromLargeInt wholeLarge
      val nanosRaw = Real.round (frac * 1.0e9)
      val (sFinal, nFinal) =
        if nanosRaw >= 1000000000 then (IntInf.+ (wholeInf, oneInf), nanosRaw - 1000000000)
        else if nanosRaw < 0 then (wholeInf, 0)
        else (wholeInf, nanosRaw)
      val () =
        if IntInf.>= (sFinal, twoPow63) then
          E.fail (E.InvalidModel, "SolveStatsProto.solve_time exceeds int64 seconds range")
        else ()
      val buf = ByteBuf.new 16
      val () = if sFinal <> zeroInf then pushFieldSigned (buf, 1, sFinal) else ()
      val () = if nFinal <> 0 then pushFieldSigned (buf, 2, ii nFinal) else ()
    in
      ByteBuf.toVector buf
    end

  fun decodeDuration (pwLim : PW.limits, depth : int, c0 : PW.cursor) : real =
    let
      val secRef = ref zeroInf
      val nanoRef = ref 0
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire ("Duration.seconds", wt, PW.Varint);
                      let val (s, c2) = PW.readSigned64 c1 in secRef := s; loop c2 end)
              | 2 => (expectWire ("Duration.nanos", wt, PW.Varint);
                      let
                        val (u, c2) = PW.readVarint c1
                        val n = varintToInt32 ("Duration.nanos", u)
                      in
                        if n < ~999999999 orelse n > 999999999 then
                          E.fail (E.CodecError, "Duration.nanos out of [-999999999, 999999999]")
                        else (nanoRef := n; loop c2)
                      end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
      val total = Real.fromLargeInt (IntInf.toLarge (!secRef)) + Real.fromInt (!nanoRef) * 1.0e~9
      val () =
        if not (Real.isFinite total) orelse total < 0.0 then
          E.fail (E.CodecError, "SolveStatsProto.solve_time must be finite and non-negative")
        else ()
    in
      total
    end

  fun encodeMathOptResult (res : mathopt_result) : Word8Vector.vector =
    let
      val () = checkNotNan ("SolveResultProto.primal_bound", #primalBound res)
      val () = checkNotNan ("SolveResultProto.dual_bound", #dualBound res)
      val () =
        if #simplexIterations res < 0 orelse #barrierIterations res < 0 orelse
           #firstOrderIterations res < 0 orelse #nodeCount res < 0 then
          E.fail (E.InvalidModel, "SolveStatsProto iteration and node counts must be non-negative")
        else ()
      val buf = ByteBuf.new 128

      (* Field 2: TerminationProto termination *)
      val () =
        let
          val (reasonCode, limCode, det) = statusAndLimitToTermination (#status res, #limit res, #detail res)
          val tBuf = ByteBuf.new 64
          val () = if reasonCode <> 0 then PW.pushFieldVarint (tBuf, ii 1, ii reasonCode) else ()
          val () = if limCode <> 0 then PW.pushFieldVarint (tBuf, ii 2, ii limCode) else ()
          val () = if det <> "" then PW.pushFieldString (tBuf, ii 3, det) else ()
          (* Field 4: ProblemStatusProto *)
          val psBuf = ByteBuf.new 16
          val pCode = feasToInt (#primalStatus res)
          val dCode = feasToInt (#dualStatus res)
          val () = if pCode <> 0 then PW.pushFieldVarint (psBuf, ii 1, ii pCode) else ()
          val () = if dCode <> 0 then PW.pushFieldVarint (psBuf, ii 2, ii dCode) else ()
          val () = if #primalOrDualInfeasible res then PW.pushFieldBool (psBuf, ii 3, true) else ()
          val () = if ByteBuf.length psBuf > 0 then PW.pushFieldBytes (tBuf, ii 4, ByteBuf.toVector psBuf) else ()
          (* Field 5: ObjectiveBoundsProto (primal_bound = 2, dual_bound = 3!) *)
          val obBuf = ByteBuf.new 20
          val () = if Real.!= (#primalBound res, 0.0) then PW.pushFieldFloat64 (obBuf, ii 2, #primalBound res) else ()
          val () = if Real.!= (#dualBound res, 0.0) then PW.pushFieldFloat64 (obBuf, ii 3, #dualBound res) else ()
          val () = if ByteBuf.length obBuf > 0 then PW.pushFieldBytes (tBuf, ii 5, ByteBuf.toVector obBuf) else ()
        in
          if ByteBuf.length tBuf > 0 then PW.pushFieldBytes (buf, ii 2, ByteBuf.toVector tBuf) else ()
        end

      (* Field 3: repeated SolutionProto solutions *)
      val () = List.app (fn sol =>
        let
          val sBuf = ByteBuf.new 128
          (* Field 1: optional PrimalSolutionProto *)
          val () =
            case #primal sol of
              NONE => ()
            | SOME p =>
                let
                  val () = checkFinite ("PrimalSolutionProto.objective_value", #objectiveValue p)
                  val pBuf = ByteBuf.new 64
                  val vv = encodeSparseDoubleVec ("PrimalSolutionProto.variable_values", true, true, #variableValues p)
                  val () = if Word8Vector.length vv > 0 then PW.pushFieldBytes (pBuf, ii 1, vv) else ()
                  val () = if Real.!= (#objectiveValue p, 0.0) then PW.pushFieldFloat64 (pBuf, ii 2, #objectiveValue p) else ()
                  val fc = feasToInt (#feasibilityStatus p)
                  val () = if fc <> 0 then PW.pushFieldVarint (pBuf, ii 3, ii fc) else ()
                  val auxSorted = canonicalizeDoublePairs ("PrimalSolutionProto.auxiliary_objective_values", true, true, #auxObjectiveValues p)
                  val () = List.app (fn (oid, ov) => pushMapEntryDouble (pBuf, 4, oid, ov)) auxSorted
                in
                  PW.pushFieldBytes (sBuf, ii 1, ByteBuf.toVector pBuf)
                end
          (* Field 2: optional DualSolutionProto *)
          val () =
            case #dual sol of
              NONE => ()
            | SOME d =>
                let
                  val dBuf = ByteBuf.new 64
                  val dv = encodeSparseDoubleVec ("DualSolutionProto.dual_values", true, true, #dualValues d)
                  val () = if Word8Vector.length dv > 0 then PW.pushFieldBytes (dBuf, ii 1, dv) else ()
                  val rc = encodeSparseDoubleVec ("DualSolutionProto.reduced_costs", true, true, #reducedCosts d)
                  val () = if Word8Vector.length rc > 0 then PW.pushFieldBytes (dBuf, ii 2, rc) else ()
                  (* Field 3: optional double objective_value (ALWAYS emit when SOME!) *)
                  val () =
                    case #objectiveValue d of
                      NONE => ()
                    | SOME x => (checkFinite ("DualSolutionProto.objective_value", x);
                                 PW.pushFieldFloat64 (dBuf, ii 3, x))
                  val fc = feasToInt (#feasibilityStatus d)
                  val () = if fc <> 0 then PW.pushFieldVarint (dBuf, ii 4, ii fc) else ()
                  val qdv = encodeSparseDoubleVec ("DualSolutionProto.quadratic_dual_values", true, true, #quadDualValues d)
                  val () = if Word8Vector.length qdv > 0 then PW.pushFieldBytes (dBuf, ii 5, qdv) else ()
                in
                  PW.pushFieldBytes (sBuf, ii 2, ByteBuf.toVector dBuf)
                end
          (* Field 3: optional BasisProto *)
          val () =
            case #basis sol of
              NONE => ()
            | SOME b =>
                let
                  val bBuf = ByteBuf.new 64
                  val cs = encodeSparseBasisVec ("BasisProto.constraint_status", #constraintStatus b)
                  val () = if Word8Vector.length cs > 0 then PW.pushFieldBytes (bBuf, ii 1, cs) else ()
                  val vs = encodeSparseBasisVec ("BasisProto.variable_status", #variableStatus b)
                  val () = if Word8Vector.length vs > 0 then PW.pushFieldBytes (bBuf, ii 2, vs) else ()
                  val fc = feasToInt (#basicDualFeasibility b)
                  val () = if fc <> 0 then PW.pushFieldVarint (bBuf, ii 3, ii fc) else ()
                in
                  PW.pushFieldBytes (sBuf, ii 3, ByteBuf.toVector bBuf)
                end
        in
          PW.pushFieldBytes (buf, ii 3, ByteBuf.toVector sBuf)
        end) (#solutions res)

      (* Field 4: repeated PrimalRayProto primal_rays *)
      val () = List.app (fn ray =>
        let
          val rBuf = ByteBuf.new 64
          val vv = encodeSparseDoubleVec ("PrimalRayProto.variable_values", true, true, ray)
          val () = if Word8Vector.length vv > 0 then PW.pushFieldBytes (rBuf, ii 1, vv) else ()
        in
          PW.pushFieldBytes (buf, ii 4, ByteBuf.toVector rBuf)
        end) (#primalRays res)

      (* Field 5: repeated DualRayProto dual_rays *)
      val () = List.app (fn dr =>
        let
          val rBuf = ByteBuf.new 64
          val dv = encodeSparseDoubleVec ("DualRayProto.dual_values", true, true, #dualValues dr)
          val () = if Word8Vector.length dv > 0 then PW.pushFieldBytes (rBuf, ii 1, dv) else ()
          val rc = encodeSparseDoubleVec ("DualRayProto.reduced_costs", true, true, #reducedCosts dr)
          val () = if Word8Vector.length rc > 0 then PW.pushFieldBytes (rBuf, ii 2, rc) else ()
        in
          PW.pushFieldBytes (buf, ii 5, ByteBuf.toVector rBuf)
        end) (#dualRays res)

      (* Field 6: SolveStatsProto solve_stats *)
      val () =
        let
          val stBuf = ByteBuf.new 32
          val durBytes = encodeDuration (#solveTimeSec res)
          val () = if Word8Vector.length durBytes > 0 then PW.pushFieldBytes (stBuf, ii 1, durBytes) else ()
          val () = if #simplexIterations res > 0 then PW.pushFieldVarint (stBuf, ii 5, ii (#simplexIterations res)) else ()
          val () = if #barrierIterations res > 0 then PW.pushFieldVarint (stBuf, ii 6, ii (#barrierIterations res)) else ()
          val () = if #nodeCount res > 0 then PW.pushFieldVarint (stBuf, ii 7, ii (#nodeCount res)) else ()
          val () = if #firstOrderIterations res > 0 then PW.pushFieldVarint (stBuf, ii 8, ii (#firstOrderIterations res)) else ()
        in
          if ByteBuf.length stBuf > 0 then PW.pushFieldBytes (buf, ii 6, ByteBuf.toVector stBuf) else ()
        end
    in
      ByteBuf.toVector buf
    end

  fun decodeMathOptResult (lim : L.t) (bytes : Word8Vector.vector) : mathopt_result =
    let
      val () = L.validate lim
      val maxRep = Int.max (#maxNnz lim, Int.max (#maxVars lim, #maxCons lim))
      val pwLim = mkPwLimits (lim, maxRep)
      val maxItems = Int.min (4096, #maxCons lim + 64)
      val maxTotalEntries = Int.max (#maxNnz lim, 4 * (#maxVars lim + #maxCons lim))
    in
      withPw "decodeMathOptResult" (fn () =>
        let
          val reasonRef = ref 0
          val limRef = ref LimitUnspecified
          val detailRef = ref ""
          val pStatRef = ref FeasUnspecified
          val dStatRef = ref FeasUnspecified
          val podInfeasRef = ref false
          val pBoundRef = ref 0.0
          val dBoundRef = ref 0.0
          val solsRev = ref ([] : mathopt_solution list)
          val pRaysRev = ref ([] : ((int * real) list) list)
          val dRaysRev = ref ([] : mathopt_dual_ray list)
          val itemCnt = ref 0
          val totalEntries = ref 0
          val solveTimeRef = ref 0.0
          val simplexRef = ref 0
          val barrierRef = ref 0
          val firstOrderRef = ref 0
          val nodeRef = ref 0

          fun bumpItem ctx =
            if !itemCnt + 1 > maxItems then
              E.fail (E.LimitExceeded, ctx ^ " count exceeds limit")
            else itemCnt := !itemCnt + 1

          fun spendEntries (ctx, k) =
            if !totalEntries + k > maxTotalEntries then
              E.fail (E.LimitExceeded, ctx ^ " total entries exceed limit")
            else totalEntries := !totalEntries + k

          fun decodeVecBounded (cap, ctx, depth, c) =
            let
              val effCap = Int.min (cap, maxTotalEntries - !totalEntries)
              val (xs, used) = decodeSparseDoubleVec (lim, effCap, ctx, true, depth, c)
              val () = spendEntries (ctx, used)
            in
              List.map (fn (id, v) => (idInfToInt (ctx, id), v)) xs
            end

          fun decodeProblemStatus c0 =
            let
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("ProblemStatusProto.primal_status", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in pStatRef := intToFeas ("ProblemStatusProto.primal_status", varintToInt32 ("primal_status", u));
                                 go c2 end)
                      | 2 => (expectWire ("ProblemStatusProto.dual_status", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in dStatRef := intToFeas ("ProblemStatusProto.dual_status", varintToInt32 ("dual_status", u));
                                 go c2 end)
                      | 3 => (expectWire ("ProblemStatusProto.primal_or_dual_infeasible", wt, PW.Varint);
                              let val (b, c2) = PW.readBool c1 in podInfeasRef := b; go c2 end)
                      | _ => go (PW.skipField (pwLim, 3, wt, c1))
                    end
            in go c0 end

          fun decodeObjBounds c0 =
            let
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        2 => (expectWire ("ObjectiveBoundsProto.primal_bound", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                              in checkNotNan ("ObjectiveBoundsProto.primal_bound", x); pBoundRef := x; go c2 end)
                      | 3 => (expectWire ("ObjectiveBoundsProto.dual_bound", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                              in checkNotNan ("ObjectiveBoundsProto.dual_bound", x); dBoundRef := x; go c2 end)
                      | _ => go (PW.skipField (pwLim, 3, wt, c1))
                    end
            in go c0 end

          fun decodeTermination c0 =
            let
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("TerminationProto.reason", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in reasonRef := varintToInt32 ("TerminationProto.reason", u); go c2 end)
                      | 2 => (expectWire ("TerminationProto.limit", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in limRef := intToLimit ("TerminationProto.limit", varintToInt32 ("TerminationProto.limit", u));
                                 go c2 end)
                      | 3 => (expectWire ("TerminationProto.detail", wt, PW.Bytes);
                              let val (s, c2) = PW.readString pwLim c1 in detailRef := s; go c2 end)
                      | 4 => (expectWire ("TerminationProto.problem_status", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1) in decodeProblemStatus sub; go c2 end)
                      | 5 => (expectWire ("TerminationProto.objective_bounds", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1) in decodeObjBounds sub; go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
            in go c0 end

          fun decodePrimalSol c0 : mathopt_primal_solution =
            let
              val vvRef = ref ([] : (int * real) list)
              val ovRef = ref 0.0
              val fsRef = ref FeasUnspecified
              val auxRev = ref ([] : (IntInf.int * real) list)
              val auxCnt = ref 0
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("PrimalSolutionProto.variable_values", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in vvRef := decodeVecBounded (#maxVars lim, "PrimalSolutionProto.variable_values", 4, sub);
                                 go c2 end)
                      | 2 => (expectWire ("PrimalSolutionProto.objective_value", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                              in checkFinite ("PrimalSolutionProto.objective_value", x); ovRef := x; go c2 end)
                      | 3 => (expectWire ("PrimalSolutionProto.feasibility_status", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in fsRef := intToFeas ("PrimalSolutionProto.feasibility_status", varintToInt32 ("feasibility_status", u));
                                 go c2 end)
                      | 4 => (expectWire ("PrimalSolutionProto.auxiliary_objective_values", wt, PW.Bytes);
                              if !auxCnt + 1 > #maxCons lim then
                                E.fail (E.LimitExceeded, "PrimalSolutionProto.auxiliary_objective_values exceeds maxCons")
                              else
                                let
                                  val (sub, c2) = readSubCursor (pwLim, c1)
                                  val kv = decodeMapEntryDouble (pwLim, "PrimalSolutionProto.auxiliary_objective_values", 4, sub)
                                in auxCnt := !auxCnt + 1; auxRev := kv :: !auxRev; go c2 end)
                      | _ => go (PW.skipField (pwLim, 3, wt, c1))
                    end
              val () = go c0
              val auxSorted = List.map (fn (k, v) => (idInfToInt ("aux_obj_val", k), v)) (sortAndDedupMapEntries (!auxRev))
            in
              {variableValues = !vvRef, objectiveValue = !ovRef,
               auxObjectiveValues = auxSorted, feasibilityStatus = !fsRef}
            end

          fun decodeDualSol c0 : mathopt_dual_solution =
            let
              val dvRef = ref ([] : (int * real) list)
              val rcRef = ref ([] : (int * real) list)
              val qdvRef = ref ([] : (int * real) list)
              val ovRef = ref (NONE : real option)
              val fsRef = ref FeasUnspecified
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("DualSolutionProto.dual_values", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in dvRef := decodeVecBounded (#maxCons lim, "DualSolutionProto.dual_values", 4, sub); go c2 end)
                      | 2 => (expectWire ("DualSolutionProto.reduced_costs", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in rcRef := decodeVecBounded (#maxVars lim, "DualSolutionProto.reduced_costs", 4, sub); go c2 end)
                      | 3 => (expectWire ("DualSolutionProto.objective_value", wt, PW.Fixed64);
                              let val (x, c2) = PW.readFloat64 c1
                              in checkFinite ("DualSolutionProto.objective_value", x); ovRef := SOME x; go c2 end)
                      | 4 => (expectWire ("DualSolutionProto.feasibility_status", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in fsRef := intToFeas ("DualSolutionProto.feasibility_status", varintToInt32 ("feasibility_status", u));
                                 go c2 end)
                      | 5 => (expectWire ("DualSolutionProto.quadratic_dual_values", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in qdvRef := decodeVecBounded (#maxCons lim, "DualSolutionProto.quadratic_dual_values", 4, sub); go c2 end)
                      | _ => go (PW.skipField (pwLim, 3, wt, c1))
                    end
              val () = go c0
            in
              {dualValues = !dvRef, reducedCosts = !rcRef, quadDualValues = !qdvRef,
               objectiveValue = !ovRef, feasibilityStatus = !fsRef}
            end

          fun decodeBasis c0 : mathopt_basis =
            let
              val csRef = ref ([] : (int * OptLp.basis_status) list)
              val vsRef = ref ([] : (int * OptLp.basis_status) list)
              val dfRef = ref FeasUnspecified
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("BasisProto.constraint_status", wt, PW.Bytes);
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val effCap = Int.min (#maxCons lim, maxTotalEntries - !totalEntries)
                                val (xs, used) = decodeSparseBasisVec (lim, effCap, "BasisProto.constraint_status", 4, sub)
                              in spendEntries ("BasisProto.constraint_status", used); csRef := xs; go c2 end)
                      | 2 => (expectWire ("BasisProto.variable_status", wt, PW.Bytes);
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val effCap = Int.min (#maxVars lim, maxTotalEntries - !totalEntries)
                                val (xs, used) = decodeSparseBasisVec (lim, effCap, "BasisProto.variable_status", 4, sub)
                              in spendEntries ("BasisProto.variable_status", used); vsRef := xs; go c2 end)
                      | 3 => (expectWire ("BasisProto.basic_dual_feasibility", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in dfRef := intToFeas ("BasisProto.basic_dual_feasibility", varintToInt32 ("basic_dual_feasibility", u));
                                 go c2 end)
                      | _ => go (PW.skipField (pwLim, 3, wt, c1))
                    end
              val () = go c0
            in
              {constraintStatus = !csRef, variableStatus = !vsRef, basicDualFeasibility = !dfRef}
            end

          fun decodeSolution c0 : mathopt_solution =
            let
              val pRef = ref (NONE : mathopt_primal_solution option)
              val dRef = ref (NONE : mathopt_dual_solution option)
              val bRef = ref (NONE : mathopt_basis option)
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("SolutionProto.primal_solution", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in pRef := SOME (decodePrimalSol sub); go c2 end)
                      | 2 => (expectWire ("SolutionProto.dual_solution", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in dRef := SOME (decodeDualSol sub); go c2 end)
                      | 3 => (expectWire ("SolutionProto.basis", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in bRef := SOME (decodeBasis sub); go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
              val () = go c0
            in
              {primal = !pRef, dual = !dRef, basis = !bRef}
            end

          fun decodePrimalRay c0 : (int * real) list =
            let
              val vvRef = ref ([] : (int * real) list)
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("PrimalRayProto.variable_values", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in vvRef := decodeVecBounded (#maxVars lim, "PrimalRayProto.variable_values", 3, sub); go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
              val () = go c0
            in !vvRef end

          fun decodeDualRay c0 : mathopt_dual_ray =
            let
              val dvRef = ref ([] : (int * real) list)
              val rcRef = ref ([] : (int * real) list)
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("DualRayProto.dual_values", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in dvRef := decodeVecBounded (#maxCons lim, "DualRayProto.dual_values", 3, sub); go c2 end)
                      | 2 => (expectWire ("DualRayProto.reduced_costs", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in rcRef := decodeVecBounded (#maxVars lim, "DualRayProto.reduced_costs", 3, sub); go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
              val () = go c0
            in {dualValues = !dvRef, reducedCosts = !rcRef} end

          fun decodeSolveStats c0 =
            let
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("SolveStatsProto.solve_time", wt, PW.Bytes);
                              let val (sub, c2) = readSubCursor (pwLim, c1)
                              in solveTimeRef := decodeDuration (pwLim, 3, sub); go c2 end)
                      | 5 => (expectWire ("SolveStatsProto.simplex_iterations", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in simplexRef := varintToNonNegInt ("simplex_iterations", u); go c2 end)
                      | 6 => (expectWire ("SolveStatsProto.barrier_iterations", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in barrierRef := varintToNonNegInt ("barrier_iterations", u); go c2 end)
                      | 7 => (expectWire ("SolveStatsProto.node_count", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in nodeRef := varintToNonNegInt ("node_count", u); go c2 end)
                      | 8 => (expectWire ("SolveStatsProto.first_order_iterations", wt, PW.Varint);
                              let val (u, c2) = PW.readVarint c1
                              in firstOrderRef := varintToNonNegInt ("first_order_iterations", u); go c2 end)
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
            in go c0 end

          fun loop c =
            case PW.readTag pwLim c of
              NONE => ()
            | SOME (fnum, wt, c1) =>
                let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                in
                  case fnInt of
                    2 => (expectWire ("SolveResultProto.termination", wt, PW.Bytes);
                          let val (sub, c2) = readSubCursor (pwLim, c1) in decodeTermination sub; loop c2 end)
                  | 3 => (expectWire ("SolveResultProto.solutions", wt, PW.Bytes);
                          bumpItem "SolveResultProto.solutions";
                          let val (sub, c2) = readSubCursor (pwLim, c1)
                          in solsRev := decodeSolution sub :: !solsRev; loop c2 end)
                  | 4 => (expectWire ("SolveResultProto.primal_rays", wt, PW.Bytes);
                          bumpItem "SolveResultProto.primal_rays";
                          let val (sub, c2) = readSubCursor (pwLim, c1)
                          in pRaysRev := decodePrimalRay sub :: !pRaysRev; loop c2 end)
                  | 5 => (expectWire ("SolveResultProto.dual_rays", wt, PW.Bytes);
                          bumpItem "SolveResultProto.dual_rays";
                          let val (sub, c2) = readSubCursor (pwLim, c1)
                          in dRaysRev := decodeDualRay sub :: !dRaysRev; loop c2 end)
                  | 6 => (expectWire ("SolveResultProto.solve_stats", wt, PW.Bytes);
                          let val (sub, c2) = readSubCursor (pwLim, c1) in decodeSolveStats sub; loop c2 end)
                  | _ => loop (PW.skipField (pwLim, 1, wt, c1))
                end

          val () = loop (PW.fromVector pwLim bytes)
          val st = terminationToStatus (!reasonRef, !limRef, !detailRef)
        in
          {status = st,
           limit = !limRef,
           detail = !detailRef,
           primalStatus = !pStatRef,
           dualStatus = !dStatRef,
           primalOrDualInfeasible = !podInfeasRef,
           primalBound = !pBoundRef,
           dualBound = !dBoundRef,
           solutions = List.rev (!solsRev),
           primalRays = List.rev (!pRaysRev),
           dualRays = List.rev (!dRaysRev),
           solveTimeSec = !solveTimeRef,
           simplexIterations = !simplexRef,
           barrierIterations = !barrierRef,
           firstOrderIterations = !firstOrderRef,
           nodeCount = !nodeRef}
        end)
    end

  (* ================================================================
     10. MathOpt ComputeInfeasibleSubsystemResultProto (infeasible_subsystem.proto)
     ================================================================ *)

  fun encodeSubsetBounds (side : OptIis.bound_side) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 8
      val (lo, hi) =
        case side of
          OptIis.LowerBound => (true, false)
        | OptIis.UpperBound => (false, true)
        | OptIis.BothBounds => (true, true)
      val () = if lo then PW.pushFieldBool (buf, ii 1, true) else ()
      val () = if hi then PW.pushFieldBool (buf, ii 2, true) else ()
    in
      ByteBuf.toVector buf
    end

  fun decodeSubsetBounds (pwLim : PW.limits, depth : int, c0 : PW.cursor) : OptIis.bound_side =
    let
      val loRef = ref false
      val hiRef = ref false
      fun loop c =
        case PW.readTag pwLim c of
          NONE => ()
        | SOME (fnum, wt, c1) =>
            let val fnInt = IntInf.toInt fnum handle Overflow => ~1
            in
              case fnInt of
                1 => (expectWire ("ModelSubsetProto.Bounds.lower", wt, PW.Varint);
                      let val (b, c2) = PW.readBool c1 in loRef := b; loop c2 end)
              | 2 => (expectWire ("ModelSubsetProto.Bounds.upper", wt, PW.Varint);
                      let val (b, c2) = PW.readBool c1 in hiRef := b; loop c2 end)
              | _ => loop (PW.skipField (pwLim, depth, wt, c1))
            end
      val () = loop c0
    in
      case (!loRef, !hiRef) of
        (true, true) => OptIis.BothBounds
      | (true, false) => OptIis.LowerBound
      | (false, true) => OptIis.UpperBound
      | (false, false) =>
          E.fail (E.CodecError, "ModelSubsetProto.Bounds must set lower or upper")
    end

  fun canonicalizeBoundSideList (ctx : string, xs : (int * OptIis.bound_side) list) : (int * OptIis.bound_side) list =
    let
      val m = List.foldl (fn ((id, side), acc) =>
        (checkNonNegId (ctx, id); IntMap.insert (acc, id, side))) IntMap.empty xs
    in
      IntMap.toList m
    end

  fun encodeMathOptIisFull (iis : mathopt_iis) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 128
      (* Field 1: FeasibilityStatusProto feasibility *)
      val fCode = feasToInt (#feasibility iis)
      val () = if fCode <> 0 then PW.pushFieldVarint (buf, ii 1, ii fCode) else ()

      (* Field 2: ModelSubsetProto infeasible_subsystem *)
      val sub = #subset iis
      val subBuf = ByteBuf.new 128
      val () = List.app (fn (id, side) =>
        pushMapEntryBytes (subBuf, 1, id, encodeSubsetBounds side))
        (canonicalizeBoundSideList ("ModelSubsetProto.variable_bounds", #varBounds sub))
      val () = pushPackedInt64 (subBuf, 2, sortUniqueNonNegIds ("ModelSubsetProto.variable_integrality", #varIntegrality sub))
      val () = List.app (fn (id, side) =>
        pushMapEntryBytes (subBuf, 3, id, encodeSubsetBounds side))
        (canonicalizeBoundSideList ("ModelSubsetProto.linear_constraints", #linCons sub))
      val () = List.app (fn (id, side) =>
        pushMapEntryBytes (subBuf, 4, id, encodeSubsetBounds side))
        (canonicalizeBoundSideList ("ModelSubsetProto.quadratic_constraints", #quadCons sub))
      val () = pushPackedInt64 (subBuf, 5, sortUniqueNonNegIds ("ModelSubsetProto.second_order_cone_constraints", #socCons sub))
      val () = pushPackedInt64 (subBuf, 6, sortUniqueNonNegIds ("ModelSubsetProto.sos1_constraints", #sos1Cons sub))
      val () = pushPackedInt64 (subBuf, 7, sortUniqueNonNegIds ("ModelSubsetProto.sos2_constraints", #sos2Cons sub))
      val () = pushPackedInt64 (subBuf, 8, sortUniqueNonNegIds ("ModelSubsetProto.indicator_constraints", #indicatorCons sub))
      val () = if ByteBuf.length subBuf > 0 then PW.pushFieldBytes (buf, ii 2, ByteBuf.toVector subBuf) else ()

      (* Field 3: bool is_minimal *)
      val () = if #isMinimal iis then PW.pushFieldBool (buf, ii 3, true) else ()
    in
      ByteBuf.toVector buf
    end

  fun decodeMathOptIisFull (lim : L.t) (bytes : Word8Vector.vector) : mathopt_iis =
    let
      val () = L.validate lim
      val maxRep = Int.max (#maxVars lim, #maxCons lim)
      val pwLim = mkPwLimits (lim, maxRep)
    in
      withPw "decodeMathOptIisFull" (fn () =>
        let
          val feasRef = ref FeasUnspecified
          val isMinRef = ref false
          val vbRev = ref ([] : (IntInf.int * OptIis.bound_side) list)
          val vbCnt = ref 0
          val viRev = ref ([] : IntInf.int list)
          val viCnt = ref 0
          val lcRev = ref ([] : (IntInf.int * OptIis.bound_side) list)
          val qcRev = ref ([] : (IntInf.int * OptIis.bound_side) list)
          val socRev = ref ([] : IntInf.int list)
          val sos1Rev = ref ([] : IntInf.int list)
          val sos2Rev = ref ([] : IntInf.int list)
          val indRev = ref ([] : IntInf.int list)
          val conSubCnt = ref 0

          fun bumpConSub ctx =
            if !conSubCnt + 1 > #maxCons lim then
              E.fail (E.LimitExceeded, ctx ^ " exceeds maxCons")
            else conSubCnt := !conSubCnt + 1

          fun readConSubIds (ctx, wt, c1, outRev) =
            let
              val rem = #maxCons lim - !conSubCnt
              val localCnt = ref 0
              val c2 = readRepIds (lim, rem, ctx, wt, c1, outRev, localCnt)
            in
              conSubCnt := !conSubCnt + !localCnt;
              c2
            end

          fun decodeSubset c0 =
            let
              fun go c =
                case PW.readTag pwLim c of
                  NONE => ()
                | SOME (fnum, wt, c1) =>
                    let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                    in
                      case fnInt of
                        1 => (expectWire ("ModelSubsetProto.variable_bounds", wt, PW.Bytes);
                              if !vbCnt + 1 > #maxVars lim then
                                E.fail (E.LimitExceeded, "ModelSubsetProto.variable_bounds exceeds maxVars")
                              else
                                let
                                  val (sub, c2) = readSubCursor (pwLim, c1)
                                  val entry = decodeMapEntrySub (pwLim, "ModelSubsetProto.variable_bounds", 3, sub,
                                    fn sc => decodeSubsetBounds (pwLim, 4, sc))
                                in vbCnt := !vbCnt + 1; vbRev := entry :: !vbRev; go c2 end)
                      | 2 => go (readRepIds (lim, #maxVars lim, "ModelSubsetProto.variable_integrality", wt, c1, viRev, viCnt))
                      | 3 => (expectWire ("ModelSubsetProto.linear_constraints", wt, PW.Bytes);
                              bumpConSub "ModelSubsetProto.linear_constraints";
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val entry = decodeMapEntrySub (pwLim, "ModelSubsetProto.linear_constraints", 3, sub,
                                  fn sc => decodeSubsetBounds (pwLim, 4, sc))
                              in lcRev := entry :: !lcRev; go c2 end)
                      | 4 => (expectWire ("ModelSubsetProto.quadratic_constraints", wt, PW.Bytes);
                              bumpConSub "ModelSubsetProto.quadratic_constraints";
                              let
                                val (sub, c2) = readSubCursor (pwLim, c1)
                                val entry = decodeMapEntrySub (pwLim, "ModelSubsetProto.quadratic_constraints", 3, sub,
                                  fn sc => decodeSubsetBounds (pwLim, 4, sc))
                              in qcRev := entry :: !qcRev; go c2 end)
                      | 5 => go (readConSubIds ("ModelSubsetProto.second_order_cone_constraints", wt, c1, socRev))
                      | 6 => go (readConSubIds ("ModelSubsetProto.sos1_constraints", wt, c1, sos1Rev))
                      | 7 => go (readConSubIds ("ModelSubsetProto.sos2_constraints", wt, c1, sos2Rev))
                      | 8 => go (readConSubIds ("ModelSubsetProto.indicator_constraints", wt, c1, indRev))
                      | _ => go (PW.skipField (pwLim, 2, wt, c1))
                    end
            in go c0 end

          fun loop c =
            case PW.readTag pwLim c of
              NONE => ()
            | SOME (fnum, wt, c1) =>
                let val fnInt = IntInf.toInt fnum handle Overflow => ~1
                in
                  case fnInt of
                    1 => (expectWire ("ComputeInfeasibleSubsystemResultProto.feasibility", wt, PW.Varint);
                          let val (u, c2) = PW.readVarint c1
                          in feasRef := intToFeas ("ComputeInfeasibleSubsystemResultProto.feasibility",
                                          varintToInt32 ("feasibility", u));
                             loop c2 end)
                  | 2 => (expectWire ("ComputeInfeasibleSubsystemResultProto.infeasible_subsystem", wt, PW.Bytes);
                          let val (sub, c2) = readSubCursor (pwLim, c1) in decodeSubset sub; loop c2 end)
                  | 3 => (expectWire ("ComputeInfeasibleSubsystemResultProto.is_minimal", wt, PW.Varint);
                          let val (b, c2) = PW.readBool c1 in isMinRef := b; loop c2 end)
                  | _ => loop (PW.skipField (pwLim, 1, wt, c1))
                end

          val () = loop (PW.fromVector pwLim bytes)
          val viIds = List.rev (!viRev)
          val socIds = List.rev (!socRev)
          val sos1Ids = List.rev (!sos1Rev)
          val sos2Ids = List.rev (!sos2Rev)
          val indIds = List.rev (!indRev)
          val () = checkStrictlyIncreasingIds ("ModelSubsetProto.variable_integrality", viIds)
          val () = checkStrictlyIncreasingIds ("ModelSubsetProto.second_order_cone_constraints", socIds)
          val () = checkStrictlyIncreasingIds ("ModelSubsetProto.sos1_constraints", sos1Ids)
          val () = checkStrictlyIncreasingIds ("ModelSubsetProto.sos2_constraints", sos2Ids)
          val () = checkStrictlyIncreasingIds ("ModelSubsetProto.indicator_constraints", indIds)
          fun mapMap (ctx, entries) =
            List.map (fn (k, v) => (idInfToInt (ctx, k), v)) (sortAndDedupMapEntries entries)
        in
          {feasibility = !feasRef,
           subset = {
             varBounds = mapMap ("variable_bounds", !vbRev),
             varIntegrality = List.map (fn id => idInfToInt ("variable_integrality", id)) viIds,
             linCons = mapMap ("linear_constraints", !lcRev),
             quadCons = mapMap ("quadratic_constraints", !qcRev),
             socCons = List.map (fn id => idInfToInt ("second_order_cone_constraints", id)) socIds,
             sos1Cons = List.map (fn id => idInfToInt ("sos1_constraints", id)) sos1Ids,
             sos2Cons = List.map (fn id => idInfToInt ("sos2_constraints", id)) sos2Ids,
             indicatorCons = List.map (fn id => idInfToInt ("indicator_constraints", id)) indIds
           },
           isMinimal = !isMinRef}
        end)
    end

  fun encodeMathOptIis (iis : OptIis.iis) : Word8Vector.vector =
    if #isInfeasible iis then
      encodeMathOptIisFull {
        feasibility = FeasInfeasible,
        subset = {
          varBounds = #varBounds iis,
          varIntegrality = [],
          linCons = List.map (fn i => (i, OptIis.BothBounds)) (#linCons iis),
          quadCons = [],
          socCons = [],
          sos1Cons = [],
          sos2Cons = [],
          indicatorCons = #indicatorCons iis
        },
        isMinimal = #isMinimal iis
      }
    else
      encodeMathOptIisFull {
        feasibility = FeasFeasible,
        subset = {
          varBounds = [],
          varIntegrality = [],
          linCons = [],
          quadCons = [],
          socCons = [],
          sos1Cons = [],
          sos2Cons = [],
          indicatorCons = []
        },
        isMinimal = false
      }

  fun decodeMathOptIis (lim : L.t) (bytes : Word8Vector.vector) : OptIis.iis =
    let
      val full = decodeMathOptIisFull lim bytes
      val isInf = (#feasibility full = FeasInfeasible)
      val sub = #subset full
    in
      {isInfeasible = isInf,
       isMinimal = isInf andalso #isMinimal full,
       varBounds = if isInf then #varBounds sub else [],
       linCons = if isInf then List.map #1 (#linCons sub) else [],
       indicatorCons = if isInf then #indicatorCons sub else [],
       iterations = 0}
    end
end
