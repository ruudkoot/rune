(* Bounded pure-SML binary Protobuf wire codecs for Google OR-Tools v10.0
   `MPModelProto`, `MPModelRequest`, `MPSolutionResponse`, `GlopParameters`,
   and `PrimalDualHybridGradientParams` over `ProtoWire` and `ByteBuf`.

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
end
