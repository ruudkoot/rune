(* Bounded Protobuf v3 wire codecs for OR-Tools `CpModelProto` and `CpSolverResponse`.

   Implements: CPSAT_PROTO *)
structure CpSatProto :> CPSAT_PROTO =
struct
  structure M = CpModel
  structure S = CpSolver
  structure E = CpSatError
  structure L = CpSatLimits
  structure P = ProtoWire

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val twoPow31 : IntInf.int = IntInf.<< (one, 0w31)
  val minI32 : IntInf.int = IntInf.~ twoPow31
  val maxI32 : IntInf.int = IntInf.- (twoPow31, one)
  val twoPow63 : IntInf.int = IntInf.<< (one, 0w63)
  val twoPow64 : IntInf.int = IntInf.<< (one, 0w64)
  val minI64 : IntInf.int = IntInf.~ twoPow63
  val maxI64 : IntInf.int = IntInf.- (twoPow63, one)

  fun fnNum (k : int) : IntInf.int = IntInf.fromInt k

  fun mapProtoError (P.Error {code, message}) : exn =
        (case code of
           P.LimitExceeded => E.Error {code = E.LimitExceeded, message = "protobuf limit exceeded: " ^ message}
         | _ => E.Error {code = E.CodecError, message = "protobuf wire error (" ^ P.codeToString code ^ "): " ^ message})
    | mapProtoError ByteBuf.CapacityExceeded =
        E.Error {code = E.LimitExceeded, message = "protobuf encoding buffer capacity exceeded"}
    | mapProtoError ex = ex

  fun toProtoLimits (lim : L.t) : P.limits =
    let
      val repCap =
        Int.max (1024,
          Int.max (#maxVars lim * 4,
            Int.max (#maxConstraints lim * 4, #maxDomainIntervals lim * 2)))
    in
      {maxBytes = #maxBytes lim,
       maxDepth = 16,
       maxFieldBytes = #maxBytes lim,
       maxRepeated = repCap,
       allowGroups = false}
    end

  (* ---- Signed Wire Helpers ---- *)

  fun int64ToUnsigned (n : IntInf.int) : IntInf.int =
    if IntInf.< (n, minI64) orelse IntInf.> (n, maxI64) then
      E.fail (E.CodecError, "integer " ^ IntInf.toString n ^ " exceeds signed 64-bit Protobuf range")
    else if IntInf.< (n, zero) then IntInf.+ (n, twoPow64)
    else n

  fun int32ToUnsigned (n : int) : IntInf.int =
    let val ni = IntInf.fromInt n
    in
      if IntInf.< (ni, minI32) orelse IntInf.> (ni, maxI32) then
        E.fail (E.CodecError, "integer " ^ Int.toString n ^ " exceeds signed 32-bit Protobuf range")
      else if IntInf.< (ni, zero) then IntInf.+ (ni, twoPow64)
      else ni
    end

  fun unsignedToInt64 (u : IntInf.int) : IntInf.int =
    if IntInf.>= (u, twoPow63) then IntInf.- (u, twoPow64)
    else u

  fun unsignedToInt32 (u : IntInf.int) : int =
    let val s = unsignedToInt64 u
    in
      if IntInf.< (s, minI32) orelse IntInf.> (s, maxI32) then
        E.fail (E.CodecError, "Protobuf int32 out of 32-bit range")
      else
        IntInf.toInt s
        handle Overflow => E.fail (E.CodecError, "Protobuf int32 overflows host int")
    end

  fun pushPackedInt32 (buf : ByteBuf.t, f : int, vec : int vector) : unit =
    if Vector.length vec = 0 then ()
    else
      let
        val sub = ByteBuf.new (Vector.length vec * 2)
        val () = Vector.app (fn n => P.pushVarint (sub, int32ToUnsigned n)) vec
      in
        P.pushFieldBytes (buf, fnNum f, ByteBuf.toVector sub)
      end

  fun pushPackedInt64 (buf : ByteBuf.t, f : int, vec : IntInf.int vector) : unit =
    if Vector.length vec = 0 then ()
    else
      let
        val sub = ByteBuf.new (Vector.length vec * 2)
        val () = Vector.app (fn n => P.pushVarint (sub, int64ToUnsigned n)) vec
      in
        P.pushFieldBytes (buf, fnNum f, ByteBuf.toVector sub)
      end

  fun pushPackedDouble (buf : ByteBuf.t, f : int, vec : real vector) : unit =
    if Vector.length vec = 0 then ()
    else
      let
        val sub = ByteBuf.new (Vector.length vec * 8)
        val () = Vector.app (fn x => ByteBuf.pushF64LE (sub, x)) vec
      in
        P.pushFieldBytes (buf, fnNum f, ByteBuf.toVector sub)
      end

  fun pushFieldInt32NZ (buf : ByteBuf.t, f : int, n : int) : unit =
    if n = 0 then () else P.pushFieldVarint (buf, fnNum f, int32ToUnsigned n)

  fun pushFieldInt64NZ (buf : ByteBuf.t, f : int, n : IntInf.int) : unit =
    if n = zero then () else P.pushFieldVarint (buf, fnNum f, int64ToUnsigned n)

  fun pushFieldDoubleNZ (buf : ByteBuf.t, f : int, x : real) : unit =
    if Real.== (x, 0.0) then () else P.pushFieldFloat64 (buf, fnNum f, x)

  fun pushFieldBoolT (buf : ByteBuf.t, f : int, b : bool) : unit =
    if b then P.pushFieldBool (buf, fnNum f, true) else ()

  fun pushFieldStringNE (buf : ByteBuf.t, f : int, s : string) : unit =
    if String.size s = 0 then () else P.pushFieldString (buf, fnNum f, s)

  fun encodeDomainVec (d : FdDomain.t) : IntInf.int vector =
    let
      fun boundToI64 FdDomain.NegInf = minI64
        | boundToI64 FdDomain.PosInf = maxI64
        | boundToI64 (FdDomain.Finite x) =
            if IntInf.< (x, minI64) orelse IntInf.> (x, maxI64) then
              E.fail (E.CodecError, "domain endpoint exceeds signed 64-bit Protobuf range")
            else x
      val flat =
        List.concat (List.map (fn (lo, hi) => [boundToI64 lo, boundToI64 hi]) (FdDomain.intervals d))
    in
      Vector.fromList flat
    end

  fun decodeDomain (lim : L.t, flatRev : IntInf.int list) : FdDomain.t =
    let
      val flat = List.rev flatRev
      val len = List.length flat
    in
      if len mod 2 <> 0 then
        E.fail (E.CodecError, "Protobuf domain array has odd length " ^ Int.toString len)
      else if len div 2 > #maxDomainIntervals lim then
        E.fail (E.LimitExceeded,
          "Protobuf domain interval count " ^ Int.toString (len div 2)
          ^ " exceeds maxDomainIntervals " ^ Int.toString (#maxDomainIntervals lim))
      else
        FdDomain.fromFlatIntervals flat
    end

  (* ---- Submessage Encoders ---- *)

  fun encodeIntVar ({name, domain} : M.int_var) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      pushFieldStringNE (b, 1, name);
      pushPackedInt64 (b, 2, encodeDomainVec domain);
      ByteBuf.toVector b
    end

  fun encodeBoolArg (lits : M.lit vector) : Word8Vector.vector =
    let
      val b = ByteBuf.new 16
    in
      pushPackedInt32 (b, 1, lits);
      ByteBuf.toVector b
    end

  fun encodeLinearExpr ({vars, coeffs, offset} : M.linear_expr) : Word8Vector.vector =
    let
      val b = ByteBuf.new 24
    in
      pushPackedInt32 (b, 1, vars);
      pushPackedInt64 (b, 2, coeffs);
      pushFieldInt64NZ (b, 3, offset);
      ByteBuf.toVector b
    end

  fun encodeLinearArg ({target, exprs} : M.linear_arg) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      P.pushFieldBytes (b, fnNum 1, encodeLinearExpr target);
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 2, encodeLinearExpr e)) exprs;
      ByteBuf.toVector b
    end

  fun encodeLinearCon ({vars, coeffs, domain} : M.linear_con) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      pushPackedInt32 (b, 1, vars);
      pushPackedInt64 (b, 2, coeffs);
      pushPackedInt64 (b, 3, encodeDomainVec domain);
      ByteBuf.toVector b
    end

  fun encodeAllDiff (exprs : M.linear_expr vector) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 1, encodeLinearExpr e)) exprs;
      ByteBuf.toVector b
    end

  fun encodeElement ({index, target, exprs} : M.element_con) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      P.pushFieldBytes (b, fnNum 4, encodeLinearExpr index);
      P.pushFieldBytes (b, fnNum 5, encodeLinearExpr target);
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 6, encodeLinearExpr e)) exprs;
      ByteBuf.toVector b
    end

  fun encodeInterval ({start, endExpr, size} : M.interval_con) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      P.pushFieldBytes (b, fnNum 4, encodeLinearExpr start);
      P.pushFieldBytes (b, fnNum 5, encodeLinearExpr endExpr);
      P.pushFieldBytes (b, fnNum 6, encodeLinearExpr size);
      ByteBuf.toVector b
    end

  fun encodeNoOverlap (ivs : M.interval_id vector) : Word8Vector.vector =
    let
      val b = ByteBuf.new 16
    in
      pushPackedInt32 (b, 1, ivs);
      ByteBuf.toVector b
    end

  fun encodeNoOverlap2D ({xIntervals, yIntervals} : M.no_overlap_2d_con) : Word8Vector.vector =
    let
      val b = ByteBuf.new 24
    in
      pushPackedInt32 (b, 1, xIntervals);
      pushPackedInt32 (b, 2, yIntervals);
      ByteBuf.toVector b
    end

  fun encodeCumulative ({capacity, intervals, demands} : M.cumulative_con) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      P.pushFieldBytes (b, fnNum 1, encodeLinearExpr capacity);
      pushPackedInt32 (b, 2, intervals);
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 3, encodeLinearExpr e)) demands;
      ByteBuf.toVector b
    end

  fun encodeReservoir ({minLevel, maxLevel, timeExprs, levelChanges, activeLiterals} : M.reservoir_con)
      : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      pushFieldInt64NZ (b, 1, minLevel);
      pushFieldInt64NZ (b, 2, maxLevel);
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 3, encodeLinearExpr e)) timeExprs;
      pushPackedInt32 (b, 5, activeLiterals);
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 6, encodeLinearExpr e)) levelChanges;
      ByteBuf.toVector b
    end

  fun encodeCircuit ({tails, heads, literals} : M.circuit_con) : Word8Vector.vector =
    let
      val b = ByteBuf.new 24
    in
      pushPackedInt32 (b, 3, tails);
      pushPackedInt32 (b, 4, heads);
      pushPackedInt32 (b, 5, literals);
      ByteBuf.toVector b
    end

  fun encodeNodeExprs (es : M.linear_expr vector) : Word8Vector.vector =
    let
      val b = ByteBuf.new 24
    in
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 1, encodeLinearExpr e)) es;
      ByteBuf.toVector b
    end

  fun encodeRoutes ({tails, heads, literals, dimensions} : M.routes_con) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      pushPackedInt32 (b, 1, tails);
      pushPackedInt32 (b, 2, heads);
      pushPackedInt32 (b, 3, literals);
      Vector.app (fn ds => P.pushFieldBytes (b, fnNum 6, encodeNodeExprs ds)) dimensions;
      ByteBuf.toVector b
    end

  fun encodeTable ({exprs, values, negated} : M.table_con) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      pushPackedInt64 (b, 2, values);
      pushFieldBoolT (b, 3, negated);
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 4, encodeLinearExpr e)) exprs;
      ByteBuf.toVector b
    end

  fun encodeInverse ({direct, inverse} : M.inverse_con) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 3, encodeLinearExpr e)) direct;
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 4, encodeLinearExpr e)) inverse;
      ByteBuf.toVector b
    end

  fun encodeAutomaton ({startingState, finalStates, transitionTail, transitionHead, transitionLabel, exprs} : M.automaton_con)
      : Word8Vector.vector =
    let
      val b = ByteBuf.new 48
    in
      pushFieldInt64NZ (b, 2, startingState);
      pushPackedInt64 (b, 3, finalStates);
      pushPackedInt64 (b, 4, transitionTail);
      pushPackedInt64 (b, 5, transitionHead);
      pushPackedInt64 (b, 6, transitionLabel);
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 8, encodeLinearExpr e)) exprs;
      ByteBuf.toVector b
    end

  fun encodeListOfVars (vs : M.var_id vector) : Word8Vector.vector =
    let
      val b = ByteBuf.new 16
    in
      pushPackedInt32 (b, 1, vs);
      ByteBuf.toVector b
    end

  fun encodeConstraint ({name, enforcementLiterals, kind} : M.constraint_spec) : Word8Vector.vector =
    let
      val b = ByteBuf.new 48
      val () = pushFieldStringNE (b, 1, name)
      val () = pushPackedInt32 (b, 2, enforcementLiterals)
      val (tag, payload) =
        case kind of
          M.BoolOr ls => (3, encodeBoolArg ls)
        | M.BoolAnd ls => (4, encodeBoolArg ls)
        | M.BoolXor ls => (5, encodeBoolArg ls)
        | M.IntDiv a => (7, encodeLinearArg a)
        | M.IntMod a => (8, encodeLinearArg a)
        | M.IntProd a => (11, encodeLinearArg a)
        | M.Linear lc => (12, encodeLinearCon lc)
        | M.AllDiff es => (13, encodeAllDiff es)
        | M.Element el => (14, encodeElement el)
        | M.Circuit cir => (15, encodeCircuit cir)
        | M.Table tb => (16, encodeTable tb)
        | M.Automaton au => (17, encodeAutomaton au)
        | M.Inverse inv => (18, encodeInverse inv)
        | M.Interval iv => (19, encodeInterval iv)
        | M.NoOverlap ivs => (20, encodeNoOverlap ivs)
        | M.NoOverlap2D n2 => (21, encodeNoOverlap2D n2)
        | M.Cumulative cu => (22, encodeCumulative cu)
        | M.Routes rt => (23, encodeRoutes rt)
        | M.Reservoir rs => (24, encodeReservoir rs)
        | M.AtMostOne ls => (26, encodeBoolArg ls)
        | M.LinMax a => (27, encodeLinearArg a)
        | M.ExactlyOne ls => (29, encodeBoolArg ls)
        | M.Dummy vs => (30, encodeListOfVars vs)
    in
      P.pushFieldBytes (b, fnNum tag, payload);
      ByteBuf.toVector b
    end

  fun encodeIntObjective ({vars, coeffs, offset, scalingFactor, domain,
                           integerBeforeOffset, integerAfterOffset, integerScalingFactor} : M.cp_objective)
      : Word8Vector.vector =
    let
      val b = ByteBuf.new 48
    in
      pushPackedInt32 (b, 1, vars);
      pushFieldDoubleNZ (b, 2, offset);
      pushFieldDoubleNZ (b, 3, scalingFactor);
      pushPackedInt64 (b, 4, coeffs);
      (case domain of NONE => () | SOME d => pushPackedInt64 (b, 5, encodeDomainVec d));
      pushFieldInt64NZ (b, 7, integerBeforeOffset);
      pushFieldInt64NZ (b, 8, integerScalingFactor);
      pushFieldInt64NZ (b, 9, integerAfterOffset);
      ByteBuf.toVector b
    end

  fun encodeFloatObjective ({vars, coeffs, offset, maximize} : M.float_objective)
      : Word8Vector.vector =
    let
      val b = ByteBuf.new 48
    in
      pushPackedInt32 (b, 1, vars);
      pushPackedDouble (b, 2, coeffs);
      pushFieldDoubleNZ (b, 3, offset);
      pushFieldBoolT (b, 4, maximize);
      ByteBuf.toVector b
    end

  fun varSelToInt vs =
    case vs of
      M.ChooseFirst => 0
    | M.ChooseLowestMin => 1
    | M.ChooseHighestMax => 2
    | M.ChooseMinDomainSize => 3
    | M.ChooseMaxDomainSize => 4

  fun domRedToInt dr =
    case dr of
      M.SelectMinValue => 0
    | M.SelectMaxValue => 1
    | M.SelectLowerHalf => 2
    | M.SelectUpperHalf => 3
    | M.SelectMedianValue => 4
    | M.SelectRandomHalf => 5

  fun encodeDecisionStrategy ({variables, exprs, varSelection, domainReduction} : M.decision_strategy)
      : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      pushPackedInt32 (b, 1, variables);
      pushFieldInt32NZ (b, 2, varSelToInt varSelection);
      pushFieldInt32NZ (b, 3, domRedToInt domainReduction);
      Vector.app (fn e => P.pushFieldBytes (b, fnNum 5, encodeLinearExpr e)) exprs;
      ByteBuf.toVector b
    end

  fun encodeSolutionHint ({vars, values} : M.solution_hint) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      pushPackedInt32 (b, 1, vars);
      pushPackedInt64 (b, 2, values);
      ByteBuf.toVector b
    end

  fun encodeSparsePerm ({support, cycleSizes} : M.sparse_permutation) : Word8Vector.vector =
    let
      val b = ByteBuf.new 24
    in
      pushPackedInt32 (b, 1, support);
      pushPackedInt32 (b, 2, cycleSizes);
      ByteBuf.toVector b
    end

  fun encodeDenseMatrix ({numRows, numCols, entries} : M.dense_matrix) : Word8Vector.vector =
    let
      val b = ByteBuf.new 24
    in
      pushFieldInt32NZ (b, 1, numRows);
      pushFieldInt32NZ (b, 2, numCols);
      pushPackedInt32 (b, 3, entries);
      ByteBuf.toVector b
    end

  fun encodeSymmetry ({permutations, orbitopes} : M.symmetry_info) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      Vector.app (fn p => P.pushFieldBytes (b, fnNum 1, encodeSparsePerm p)) permutations;
      Vector.app (fn m => P.pushFieldBytes (b, fnNum 2, encodeDenseMatrix m)) orbitopes;
      ByteBuf.toVector b
    end

  fun encodeModel (model : M.t) : Word8Vector.vector =
    let
      val view = M.inspect model
      val b = ByteBuf.new 256
      val () = pushFieldStringNE (b, 1, #name view)
      val () = Vector.app (fn v => P.pushFieldBytes (b, fnNum 2, encodeIntVar v)) (#variables view)
      val () = Vector.app (fn c => P.pushFieldBytes (b, fnNum 3, encodeConstraint c)) (#constraints view)
      val () =
        case #objective view of
          M.NoObjective => ()
        | M.IntObjective obj => P.pushFieldBytes (b, fnNum 4, encodeIntObjective obj)
        | M.FloatObjective fobj => P.pushFieldBytes (b, fnNum 9, encodeFloatObjective fobj)
      val () = Vector.app (fn ds => P.pushFieldBytes (b, fnNum 5, encodeDecisionStrategy ds)) (#searchStrategy view)
      val () =
        case #solutionHint view of
          NONE => ()
        | SOME h => P.pushFieldBytes (b, fnNum 6, encodeSolutionHint h)
      val () = pushPackedInt32 (b, 7, #assumptions view)
      val () =
        case #symmetry view of
          NONE => ()
        | SOME sym => P.pushFieldBytes (b, fnNum 8, encodeSymmetry sym)
    in
      ByteBuf.toVector b
    end
    handle ex => raise mapProtoError ex

  (* ---- Submessage Decoders ---- *)

  fun readRepInt32 (pLim : P.limits, wt : P.wire_type, c : P.cursor, acc : int list) : int list * P.cursor =
    case wt of
      P.Bytes =>
        let
          val (v, c') = P.readPackedVarints pLim c
          val acc' = Vector.foldl (fn (u, a) => unsignedToInt32 u :: a) acc v
        in (acc', c') end
    | P.Varint =>
        let
          val (i32, c') = P.readSigned32 c
          val i = IntInf.toInt (IntInf.fromLarge (Int32.toLarge i32))
            handle Overflow => E.fail (E.CodecError, "Protobuf int32 overflows host int")
        in (i :: acc, c') end
    | _ => E.fail (E.CodecError, "unexpected wire type for repeated int32")

  fun readRepInt64 (pLim : P.limits, wt : P.wire_type, c : P.cursor, acc : IntInf.int list) : IntInf.int list * P.cursor =
    case wt of
      P.Bytes =>
        let
          val (v, c') = P.readPackedVarints pLim c
          val acc' = Vector.foldl (fn (u, a) => unsignedToInt64 u :: a) acc v
        in (acc', c') end
    | P.Varint =>
        let val (s, c') = P.readSigned64 c
        in (s :: acc, c') end
    | _ => E.fail (E.CodecError, "unexpected wire type for repeated int64")

  fun readRepDouble (pLim : P.limits, wt : P.wire_type, c : P.cursor, acc : real list) : real list * P.cursor =
    case wt of
      P.Bytes =>
        let
          val (v, c') = P.readPackedFloat64 pLim c
          val acc' = Vector.foldl (op ::) acc v
        in (acc', c') end
    | P.Fixed64 =>
        let val (x, c') = P.readFloat64 c
        in (x :: acc, c') end
    | _ => E.fail (E.CodecError, "unexpected wire type for repeated double")

  fun expectVarint (wt : P.wire_type) : unit =
    case wt of P.Varint => () | _ => E.fail (E.CodecError, "expected Varint wire type")

  fun expectFixed64 (wt : P.wire_type) : unit =
    case wt of P.Fixed64 => () | _ => E.fail (E.CodecError, "expected Fixed64 wire type")

  fun expectBytes (wt : P.wire_type) : unit =
    case wt of P.Bytes => () | _ => E.fail (E.CodecError, "expected Bytes wire type")

  fun readInt32Scalar (wt : P.wire_type, c : P.cursor) : int * P.cursor =
    let
      val () = expectVarint wt
      val (i32, c') = P.readSigned32 c
      val i = IntInf.toInt (IntInf.fromLarge (Int32.toLarge i32))
        handle Overflow => E.fail (E.CodecError, "Protobuf int32 overflows host int")
    in (i, c') end

  fun decodeIntVar (lim : L.t, pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.int_var =
    let
      val c0 = P.fromSlice pLim sl
      val nameR = ref ""
      val domR = ref ([] : IntInf.int list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              (expectBytes wt; let val (s, c2) = P.readString pLim c1 in nameR := s; loop c2 end)
            else if f = fnNum 2 then
              let val (d', c2) = readRepInt64 (pLim, wt, c1, !domR)
              in domR := d'; loop c2 end
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {name = !nameR, domain = decodeDomain (lim, !domR)}
    end

  fun decodeBoolArg (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.lit vector =
    let
      val c0 = P.fromSlice pLim sl
      val litsR = ref ([] : int list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (ls', c2) = readRepInt32 (pLim, wt, c1, !litsR)
              in litsR := ls'; loop c2 end
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      Vector.fromList (List.rev (!litsR))
    end

  fun decodeLinearExpr (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.linear_expr =
    let
      val c0 = P.fromSlice pLim sl
      val varsR = ref ([] : int list)
      val coeffsR = ref ([] : IntInf.int list)
      val offR = ref zero
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (vs', c2) = readRepInt32 (pLim, wt, c1, !varsR)
              in varsR := vs'; loop c2 end
            else if f = fnNum 2 then
              let val (cs', c2) = readRepInt64 (pLim, wt, c1, !coeffsR)
              in coeffsR := cs'; loop c2 end
            else if f = fnNum 3 then
              (expectVarint wt; let val (o1, c2) = P.readSigned64 c1 in offR := o1; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {vars = Vector.fromList (List.rev (!varsR)),
       coeffs = Vector.fromList (List.rev (!coeffsR)),
       offset = !offR}
    end

  fun decodeLinearArg (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.linear_arg =
    let
      val c0 = P.fromSlice pLim sl
      val tgtR = ref (M.constExpr zero)
      val exprsR = ref ([] : M.linear_expr list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in tgtR := decodeLinearExpr (pLim, depth + 1, sub); loop c2 end)
            else if f = fnNum 2 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in exprsR := decodeLinearExpr (pLim, depth + 1, sub) :: !exprsR; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {target = !tgtR, exprs = Vector.fromList (List.rev (!exprsR))}
    end

  fun decodeLinearCon (lim : L.t, pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.linear_con =
    let
      val c0 = P.fromSlice pLim sl
      val varsR = ref ([] : int list)
      val coeffsR = ref ([] : IntInf.int list)
      val domR = ref ([] : IntInf.int list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (vs', c2) = readRepInt32 (pLim, wt, c1, !varsR) in varsR := vs'; loop c2 end
            else if f = fnNum 2 then
              let val (cs', c2) = readRepInt64 (pLim, wt, c1, !coeffsR) in coeffsR := cs'; loop c2 end
            else if f = fnNum 3 then
              let val (d', c2) = readRepInt64 (pLim, wt, c1, !domR) in domR := d'; loop c2 end
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {vars = Vector.fromList (List.rev (!varsR)),
       coeffs = Vector.fromList (List.rev (!coeffsR)),
       domain = decodeDomain (lim, !domR)}
    end

  fun decodeAllDiff (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.linear_expr vector =
    let
      val c0 = P.fromSlice pLim sl
      val esR = ref ([] : M.linear_expr list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in esR := decodeLinearExpr (pLim, depth + 1, sub) :: !esR; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      Vector.fromList (List.rev (!esR))
    end

  fun decodeElement (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.element_con =
    let
      val c0 = P.fromSlice pLim sl
      val legIdx = ref 0
      val legTgt = ref 0
      val legVars = ref ([] : int list)
      val hasLin = ref false
      val linIdx = ref (M.constExpr zero)
      val linTgt = ref (M.constExpr zero)
      val linExprs = ref ([] : M.linear_expr list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v, c2) = readInt32Scalar (wt, c1) in legIdx := v; loop c2 end
            else if f = fnNum 2 then
              let val (v, c2) = readInt32Scalar (wt, c1) in legTgt := v; loop c2 end
            else if f = fnNum 3 then
              let val (vs', c2) = readRepInt32 (pLim, wt, c1, !legVars) in legVars := vs'; loop c2 end
            else if f = fnNum 4 then
              (expectBytes wt; hasLin := true;
               let val (sub, c2) = P.readBytesSlice pLim c1 in linIdx := decodeLinearExpr (pLim, depth + 1, sub); loop c2 end)
            else if f = fnNum 5 then
              (expectBytes wt; hasLin := true;
               let val (sub, c2) = P.readBytesSlice pLim c1 in linTgt := decodeLinearExpr (pLim, depth + 1, sub); loop c2 end)
            else if f = fnNum 6 then
              (expectBytes wt; hasLin := true;
               let val (sub, c2) = P.readBytesSlice pLim c1 in linExprs := decodeLinearExpr (pLim, depth + 1, sub) :: !linExprs; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      if !hasLin then
        {index = !linIdx, target = !linTgt, exprs = Vector.fromList (List.rev (!linExprs))}
      else
        {index = M.varExpr (!legIdx),
         target = M.varExpr (!legTgt),
         exprs = Vector.fromList (List.map M.varExpr (List.rev (!legVars)))}
    end

  fun decodeInterval (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.interval_con =
    let
      val c0 = P.fromSlice pLim sl
      val sR = ref (M.constExpr zero)
      val eR = ref (M.constExpr zero)
      val szR = ref (M.constExpr zero)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 4 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in sR := decodeLinearExpr (pLim, depth + 1, sub); loop c2 end)
            else if f = fnNum 5 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in eR := decodeLinearExpr (pLim, depth + 1, sub); loop c2 end)
            else if f = fnNum 6 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in szR := decodeLinearExpr (pLim, depth + 1, sub); loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {start = !sR, endExpr = !eR, size = !szR}
    end

  fun decodeNoOverlap (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.interval_id vector =
    decodeBoolArg (pLim, depth, sl)

  fun decodeNoOverlap2D (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.no_overlap_2d_con =
    let
      val c0 = P.fromSlice pLim sl
      val xsR = ref ([] : int list)
      val ysR = ref ([] : int list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (xs', c2) = readRepInt32 (pLim, wt, c1, !xsR) in xsR := xs'; loop c2 end
            else if f = fnNum 2 then
              let val (ys', c2) = readRepInt32 (pLim, wt, c1, !ysR) in ysR := ys'; loop c2 end
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {xIntervals = Vector.fromList (List.rev (!xsR)),
       yIntervals = Vector.fromList (List.rev (!ysR))}
    end

  fun decodeCumulative (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.cumulative_con =
    let
      val c0 = P.fromSlice pLim sl
      val capR = ref (M.constExpr zero)
      val ivsR = ref ([] : int list)
      val demsR = ref ([] : M.linear_expr list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in capR := decodeLinearExpr (pLim, depth + 1, sub); loop c2 end)
            else if f = fnNum 2 then
              let val (iv', c2) = readRepInt32 (pLim, wt, c1, !ivsR) in ivsR := iv'; loop c2 end
            else if f = fnNum 3 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in demsR := decodeLinearExpr (pLim, depth + 1, sub) :: !demsR; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {capacity = !capR,
       intervals = Vector.fromList (List.rev (!ivsR)),
       demands = Vector.fromList (List.rev (!demsR))}
    end

  fun decodeReservoir (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.reservoir_con =
    let
      val c0 = P.fromSlice pLim sl
      val minR = ref zero
      val maxR = ref zero
      val timesR = ref ([] : M.linear_expr list)
      val actsR = ref ([] : int list)
      val chgsR = ref ([] : M.linear_expr list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in minR := v; loop c2 end)
            else if f = fnNum 2 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in maxR := v; loop c2 end)
            else if f = fnNum 3 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in timesR := decodeLinearExpr (pLim, depth + 1, sub) :: !timesR; loop c2 end)
            else if f = fnNum 5 then
              let val (a', c2) = readRepInt32 (pLim, wt, c1, !actsR) in actsR := a'; loop c2 end
            else if f = fnNum 6 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in chgsR := decodeLinearExpr (pLim, depth + 1, sub) :: !chgsR; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {minLevel = !minR,
       maxLevel = !maxR,
       timeExprs = Vector.fromList (List.rev (!timesR)),
       levelChanges = Vector.fromList (List.rev (!chgsR)),
       activeLiterals = Vector.fromList (List.rev (!actsR))}
    end

  fun decodeCircuit (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.circuit_con =
    let
      val c0 = P.fromSlice pLim sl
      val tR = ref ([] : int list)
      val hR = ref ([] : int list)
      val lR = ref ([] : int list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 3 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !tR) in tR := v'; loop c2 end
            else if f = fnNum 4 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !hR) in hR := v'; loop c2 end
            else if f = fnNum 5 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !lR) in lR := v'; loop c2 end
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {tails = Vector.fromList (List.rev (!tR)),
       heads = Vector.fromList (List.rev (!hR)),
       literals = Vector.fromList (List.rev (!lR))}
    end

  fun decodeNodeExprs (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.linear_expr vector =
    decodeAllDiff (pLim, depth, sl)

  fun decodeRoutes (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.routes_con =
    let
      val c0 = P.fromSlice pLim sl
      val tR = ref ([] : int list)
      val hR = ref ([] : int list)
      val lR = ref ([] : int list)
      val dR = ref ([] : M.linear_expr vector list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !tR) in tR := v'; loop c2 end
            else if f = fnNum 2 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !hR) in hR := v'; loop c2 end
            else if f = fnNum 3 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !lR) in lR := v'; loop c2 end
            else if f = fnNum 6 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in dR := decodeNodeExprs (pLim, depth + 1, sub) :: !dR; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {tails = Vector.fromList (List.rev (!tR)),
       heads = Vector.fromList (List.rev (!hR)),
       literals = Vector.fromList (List.rev (!lR)),
       dimensions = Vector.fromList (List.rev (!dR))}
    end

  fun decodeTable (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.table_con =
    let
      val c0 = P.fromSlice pLim sl
      val legVars = ref ([] : int list)
      val valsR = ref ([] : IntInf.int list)
      val negR = ref false
      val esR = ref ([] : M.linear_expr list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !legVars) in legVars := v'; loop c2 end
            else if f = fnNum 2 then
              let val (v', c2) = readRepInt64 (pLim, wt, c1, !valsR) in valsR := v'; loop c2 end
            else if f = fnNum 3 then
              (expectVarint wt; let val (b, c2) = P.readBool c1 in negR := b; loop c2 end)
            else if f = fnNum 4 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in esR := decodeLinearExpr (pLim, depth + 1, sub) :: !esR; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
      val exprsOut =
        if List.null (!esR) then
          Vector.fromList (List.map M.varExpr (List.rev (!legVars)))
        else Vector.fromList (List.rev (!esR))
    in
      {exprs = exprsOut, values = Vector.fromList (List.rev (!valsR)), negated = !negR}
    end

  fun decodeInverse (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.inverse_con =
    let
      val c0 = P.fromSlice pLim sl
      val lDir = ref ([] : int list)
      val lInv = ref ([] : int list)
      val eDir = ref ([] : M.linear_expr list)
      val eInv = ref ([] : M.linear_expr list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !lDir) in lDir := v'; loop c2 end
            else if f = fnNum 2 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !lInv) in lInv := v'; loop c2 end
            else if f = fnNum 3 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in eDir := decodeLinearExpr (pLim, depth + 1, sub) :: !eDir; loop c2 end)
            else if f = fnNum 4 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in eInv := decodeLinearExpr (pLim, depth + 1, sub) :: !eInv; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      if List.null (!eDir) andalso List.null (!eInv) then
        {direct = Vector.fromList (List.map M.varExpr (List.rev (!lDir))),
         inverse = Vector.fromList (List.map M.varExpr (List.rev (!lInv)))}
      else
        {direct = Vector.fromList (List.rev (!eDir)),
         inverse = Vector.fromList (List.rev (!eInv))}
    end

  fun decodeAutomaton (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.automaton_con =
    let
      val c0 = P.fromSlice pLim sl
      val startR = ref zero
      val finR = ref ([] : IntInf.int list)
      val tailR = ref ([] : IntInf.int list)
      val headR = ref ([] : IntInf.int list)
      val lblR = ref ([] : IntInf.int list)
      val legVars = ref ([] : int list)
      val esR = ref ([] : M.linear_expr list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 2 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in startR := v; loop c2 end)
            else if f = fnNum 3 then
              let val (v', c2) = readRepInt64 (pLim, wt, c1, !finR) in finR := v'; loop c2 end
            else if f = fnNum 4 then
              let val (v', c2) = readRepInt64 (pLim, wt, c1, !tailR) in tailR := v'; loop c2 end
            else if f = fnNum 5 then
              let val (v', c2) = readRepInt64 (pLim, wt, c1, !headR) in headR := v'; loop c2 end
            else if f = fnNum 6 then
              let val (v', c2) = readRepInt64 (pLim, wt, c1, !lblR) in lblR := v'; loop c2 end
            else if f = fnNum 7 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !legVars) in legVars := v'; loop c2 end
            else if f = fnNum 8 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in esR := decodeLinearExpr (pLim, depth + 1, sub) :: !esR; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
      val exprsOut =
        if List.null (!esR) then Vector.fromList (List.map M.varExpr (List.rev (!legVars)))
        else Vector.fromList (List.rev (!esR))
    in
      {startingState = !startR,
       finalStates = Vector.fromList (List.rev (!finR)),
       transitionTail = Vector.fromList (List.rev (!tailR)),
       transitionHead = Vector.fromList (List.rev (!headR)),
       transitionLabel = Vector.fromList (List.rev (!lblR)),
       exprs = exprsOut}
    end

  fun decodeConstraint (lim : L.t, pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.constraint_spec =
    let
      val c0 = P.fromSlice pLim sl
      val nameR = ref ""
      val enfsR = ref ([] : int list)
      val kindR = ref (M.BoolAnd (Vector.fromList []))
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              (expectBytes wt; let val (s, c2) = P.readString pLim c1 in nameR := s; loop c2 end)
            else if f = fnNum 2 then
              let val (e', c2) = readRepInt32 (pLim, wt, c1, !enfsR) in enfsR := e'; loop c2 end
            else
              let
                fun subMsg (kFn : Word8VectorSlice.slice -> M.constraint_kind) =
                  (expectBytes wt;
                   let val (sub, c2) = P.readBytesSlice pLim c1
                   in kindR := kFn sub; loop c2 end)
              in
                if f = fnNum 3 then subMsg (fn s => M.BoolOr (decodeBoolArg (pLim, depth + 1, s)))
                else if f = fnNum 4 then subMsg (fn s => M.BoolAnd (decodeBoolArg (pLim, depth + 1, s)))
                else if f = fnNum 5 then subMsg (fn s => M.BoolXor (decodeBoolArg (pLim, depth + 1, s)))
                else if f = fnNum 7 then subMsg (fn s => M.IntDiv (decodeLinearArg (pLim, depth + 1, s)))
                else if f = fnNum 8 then subMsg (fn s => M.IntMod (decodeLinearArg (pLim, depth + 1, s)))
                else if f = fnNum 11 then subMsg (fn s => M.IntProd (decodeLinearArg (pLim, depth + 1, s)))
                else if f = fnNum 12 then subMsg (fn s => M.Linear (decodeLinearCon (lim, pLim, depth + 1, s)))
                else if f = fnNum 13 then subMsg (fn s => M.AllDiff (decodeAllDiff (pLim, depth + 1, s)))
                else if f = fnNum 14 then subMsg (fn s => M.Element (decodeElement (pLim, depth + 1, s)))
                else if f = fnNum 15 then subMsg (fn s => M.Circuit (decodeCircuit (pLim, depth + 1, s)))
                else if f = fnNum 16 then subMsg (fn s => M.Table (decodeTable (pLim, depth + 1, s)))
                else if f = fnNum 17 then subMsg (fn s => M.Automaton (decodeAutomaton (pLim, depth + 1, s)))
                else if f = fnNum 18 then subMsg (fn s => M.Inverse (decodeInverse (pLim, depth + 1, s)))
                else if f = fnNum 19 then subMsg (fn s => M.Interval (decodeInterval (pLim, depth + 1, s)))
                else if f = fnNum 20 then subMsg (fn s => M.NoOverlap (decodeNoOverlap (pLim, depth + 1, s)))
                else if f = fnNum 21 then subMsg (fn s => M.NoOverlap2D (decodeNoOverlap2D (pLim, depth + 1, s)))
                else if f = fnNum 22 then subMsg (fn s => M.Cumulative (decodeCumulative (pLim, depth + 1, s)))
                else if f = fnNum 23 then subMsg (fn s => M.Routes (decodeRoutes (pLim, depth + 1, s)))
                else if f = fnNum 24 then subMsg (fn s => M.Reservoir (decodeReservoir (pLim, depth + 1, s)))
                else if f = fnNum 26 then subMsg (fn s => M.AtMostOne (decodeBoolArg (pLim, depth + 1, s)))
                else if f = fnNum 27 then subMsg (fn s => M.LinMax (decodeLinearArg (pLim, depth + 1, s)))
                else if f = fnNum 29 then subMsg (fn s => M.ExactlyOne (decodeBoolArg (pLim, depth + 1, s)))
                else if f = fnNum 30 then subMsg (fn s => M.Dummy (decodeBoolArg (pLim, depth + 1, s)))
                else loop (P.skipField (pLim, depth, wt, c1))
              end
      val () = loop c0
    in
      {name = !nameR,
       enforcementLiterals = Vector.fromList (List.rev (!enfsR)),
       kind = !kindR}
    end

  fun decodeIntObjective (lim : L.t, pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.cp_objective =
    let
      val c0 = P.fromSlice pLim sl
      val varsR = ref ([] : int list)
      val coeffsR = ref ([] : IntInf.int list)
      val offR = ref 0.0
      val scaleR = ref 0.0
      val domR = ref ([] : IntInf.int list)
      val hasDom = ref false
      val beforeR = ref zero
      val afterR = ref zero
      val intScaleR = ref zero
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !varsR) in varsR := v'; loop c2 end
            else if f = fnNum 2 then
              (expectFixed64 wt; let val (x, c2) = P.readFloat64 c1 in offR := x; loop c2 end)
            else if f = fnNum 3 then
              (expectFixed64 wt; let val (x, c2) = P.readFloat64 c1 in scaleR := x; loop c2 end)
            else if f = fnNum 4 then
              let val (v', c2) = readRepInt64 (pLim, wt, c1, !coeffsR) in coeffsR := v'; loop c2 end
            else if f = fnNum 5 then
              let val (d', c2) = readRepInt64 (pLim, wt, c1, !domR)
              in hasDom := true; domR := d'; loop c2 end
            else if f = fnNum 7 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in beforeR := v; loop c2 end)
            else if f = fnNum 8 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in intScaleR := v; loop c2 end)
            else if f = fnNum 9 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in afterR := v; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {vars = Vector.fromList (List.rev (!varsR)),
       coeffs = Vector.fromList (List.rev (!coeffsR)),
       offset = !offR,
       scalingFactor = !scaleR,
       domain = if !hasDom andalso not (List.null (!domR)) then SOME (decodeDomain (lim, !domR)) else NONE,
       integerBeforeOffset = !beforeR,
       integerAfterOffset = !afterR,
       integerScalingFactor = !intScaleR}
    end

  fun decodeFloatObjective (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.float_objective =
    let
      val c0 = P.fromSlice pLim sl
      val varsR = ref ([] : int list)
      val coeffsR = ref ([] : real list)
      val offR = ref 0.0
      val maxR = ref false
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !varsR) in varsR := v'; loop c2 end
            else if f = fnNum 2 then
              let val (v', c2) = readRepDouble (pLim, wt, c1, !coeffsR) in coeffsR := v'; loop c2 end
            else if f = fnNum 3 then
              (expectFixed64 wt; let val (x, c2) = P.readFloat64 c1 in offR := x; loop c2 end)
            else if f = fnNum 4 then
              (expectVarint wt; let val (b, c2) = P.readBool c1 in maxR := b; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {vars = Vector.fromList (List.rev (!varsR)),
       coeffs = Vector.fromList (List.rev (!coeffsR)),
       offset = !offR,
       maximize = !maxR}
    end

  fun intToVarSel k =
    case k of
      0 => M.ChooseFirst
    | 1 => M.ChooseLowestMin
    | 2 => M.ChooseHighestMax
    | 3 => M.ChooseMinDomainSize
    | 4 => M.ChooseMaxDomainSize
    | _ => E.fail (E.CodecError, "invalid VariableSelectionStrategy enum value " ^ Int.toString k)

  fun intToDomRed k =
    case k of
      0 => M.SelectMinValue
    | 1 => M.SelectMaxValue
    | 2 => M.SelectLowerHalf
    | 3 => M.SelectUpperHalf
    | 4 => M.SelectMedianValue
    | 5 => M.SelectRandomHalf
    | _ => E.fail (E.CodecError, "invalid DomainReductionStrategy enum value " ^ Int.toString k)

  fun decodeDecisionStrategy (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.decision_strategy =
    let
      val c0 = P.fromSlice pLim sl
      val varsR = ref ([] : int list)
      val esR = ref ([] : M.linear_expr list)
      val vsR = ref M.ChooseFirst
      val drR = ref M.SelectMinValue
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !varsR) in varsR := v'; loop c2 end
            else if f = fnNum 2 then
              let val (k, c2) = readInt32Scalar (wt, c1) in vsR := intToVarSel k; loop c2 end
            else if f = fnNum 3 then
              let val (k, c2) = readInt32Scalar (wt, c1) in drR := intToDomRed k; loop c2 end
            else if f = fnNum 5 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in esR := decodeLinearExpr (pLim, depth + 1, sub) :: !esR; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {variables = Vector.fromList (List.rev (!varsR)),
       exprs = Vector.fromList (List.rev (!esR)),
       varSelection = !vsR,
       domainReduction = !drR}
    end

  fun decodeSolutionHint (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.solution_hint =
    let
      val c0 = P.fromSlice pLim sl
      val varsR = ref ([] : int list)
      val valsR = ref ([] : IntInf.int list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !varsR) in varsR := v'; loop c2 end
            else if f = fnNum 2 then
              let val (v', c2) = readRepInt64 (pLim, wt, c1, !valsR) in valsR := v'; loop c2 end
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {vars = Vector.fromList (List.rev (!varsR)),
       values = Vector.fromList (List.rev (!valsR))}
    end

  fun decodeSparsePerm (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.sparse_permutation =
    let
      val c0 = P.fromSlice pLim sl
      val supR = ref ([] : int list)
      val szR = ref ([] : int list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !supR) in supR := v'; loop c2 end
            else if f = fnNum 2 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !szR) in szR := v'; loop c2 end
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {support = Vector.fromList (List.rev (!supR)),
       cycleSizes = Vector.fromList (List.rev (!szR))}
    end

  fun decodeDenseMatrix (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.dense_matrix =
    let
      val c0 = P.fromSlice pLim sl
      val nrR = ref 0
      val ncR = ref 0
      val entR = ref ([] : int list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (k, c2) = readInt32Scalar (wt, c1) in nrR := k; loop c2 end
            else if f = fnNum 2 then
              let val (k, c2) = readInt32Scalar (wt, c1) in ncR := k; loop c2 end
            else if f = fnNum 3 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !entR) in entR := v'; loop c2 end
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {numRows = !nrR, numCols = !ncR, entries = Vector.fromList (List.rev (!entR))}
    end

  fun decodeSymmetry (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : M.symmetry_info =
    let
      val c0 = P.fromSlice pLim sl
      val pR = ref ([] : M.sparse_permutation list)
      val oR = ref ([] : M.dense_matrix list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in pR := decodeSparsePerm (pLim, depth + 1, sub) :: !pR; loop c2 end)
            else if f = fnNum 2 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in oR := decodeDenseMatrix (pLim, depth + 1, sub) :: !oR; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {permutations = Vector.fromList (List.rev (!pR)),
       orbitopes = Vector.fromList (List.rev (!oR))}
    end

  fun decodeModel (lim : L.t) (bytes : Word8Vector.vector) : M.t =
    let
      val () = L.validate lim
      val pLim = toProtoLimits lim
      val c0 = P.fromVector pLim bytes
      val nameR = ref ""
      val varsR = ref ([] : M.int_var list)
      val nVarsR = ref 0
      val consR = ref ([] : M.constraint_spec list)
      val nConsR = ref 0
      val intObjR = ref (NONE : M.cp_objective option)
      val fltObjR = ref (NONE : M.float_objective option)
      val stratR = ref ([] : M.decision_strategy list)
      val hintR = ref (NONE : M.solution_hint option)
      val assumpsR = ref ([] : int list)
      val symR = ref (NONE : M.symmetry_info option)

      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              (expectBytes wt; let val (s, c2) = P.readString pLim c1 in nameR := s; loop c2 end)
            else if f = fnNum 2 then
              (expectBytes wt;
               if !nVarsR >= #maxVars lim then
                 E.fail (E.LimitExceeded, "CpModelProto variable count exceeds maxVars")
               else
                 let val (sub, c2) = P.readBytesSlice pLim c1
                 in
                   nVarsR := !nVarsR + 1;
                   varsR := decodeIntVar (lim, pLim, 1, sub) :: !varsR;
                   loop c2
                 end)
            else if f = fnNum 3 then
              (expectBytes wt;
               if !nConsR >= #maxConstraints lim then
                 E.fail (E.LimitExceeded, "CpModelProto constraint count exceeds maxConstraints")
               else
                 let val (sub, c2) = P.readBytesSlice pLim c1
                 in
                   nConsR := !nConsR + 1;
                   consR := decodeConstraint (lim, pLim, 1, sub) :: !consR;
                   loop c2
                 end)
            else if f = fnNum 4 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in intObjR := SOME (decodeIntObjective (lim, pLim, 1, sub)); loop c2 end)
            else if f = fnNum 5 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in stratR := decodeDecisionStrategy (pLim, 1, sub) :: !stratR; loop c2 end)
            else if f = fnNum 6 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in hintR := SOME (decodeSolutionHint (pLim, 1, sub)); loop c2 end)
            else if f = fnNum 7 then
              let val (a', c2) = readRepInt32 (pLim, wt, c1, !assumpsR) in assumpsR := a'; loop c2 end
            else if f = fnNum 8 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in symR := SOME (decodeSymmetry (pLim, 1, sub)); loop c2 end)
            else if f = fnNum 9 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in fltObjR := SOME (decodeFloatObjective (pLim, 1, sub)); loop c2 end)
            else loop (P.skipField (pLim, 0, wt, c1))
      val () = loop c0
      val objOut =
        case (!intObjR, !fltObjR) of
          (SOME _, SOME _) =>
            E.fail (E.CodecError, "CpModelProto cannot contain both objective and floating_point_objective")
        | (SOME io, NONE) => M.IntObjective io
        | (NONE, SOME fo) => M.FloatObjective fo
        | (NONE, NONE) => M.NoObjective
    in
      M.fromView {
        name = !nameR,
        variables = Vector.fromList (List.rev (!varsR)),
        constraints = Vector.fromList (List.rev (!consR)),
        objective = objOut,
        searchStrategy = Vector.fromList (List.rev (!stratR)),
        solutionHint = !hintR,
        assumptions = Vector.fromList (List.rev (!assumpsR)),
        symmetry = !symR,
        limits = lim
      }
    end
    handle ex => raise mapProtoError ex

  (* ---- CpSolverResponse Codec ---- *)

  fun statusToInt (st : S.status) : int =
    case st of
      S.Unknown => 0
    | S.ModelInvalid => 1
    | S.Feasible => 2
    | S.Infeasible => 3
    | S.Optimal => 4

  fun intToStatus (k : int) : S.status =
    case k of
      0 => S.Unknown
    | 1 => S.ModelInvalid
    | 2 => S.Feasible
    | 3 => S.Infeasible
    | 4 => S.Optimal
    | _ => E.fail (E.CodecError, "invalid CpSolverStatus enum value " ^ Int.toString k)

  fun encodeSolverSol (vals : IntInf.int vector) : Word8Vector.vector =
    let val b = ByteBuf.new 32
    in pushPackedInt64 (b, 1, vals); ByteBuf.toVector b end

  fun encodeResponse (resp : S.response) : Word8Vector.vector =
    let
      val b = ByteBuf.new 128
      val st = #stats resp
    in
      pushFieldInt32NZ (b, 1, statusToInt (#status resp));
      pushPackedInt64 (b, 2, #solution resp);
      pushFieldDoubleNZ (b, 3, #objectiveValue resp);
      pushFieldDoubleNZ (b, 4, #bestObjectiveBound resp);
      pushFieldInt64NZ (b, 10, #numBooleans st);
      pushFieldInt64NZ (b, 11, #numConflicts st);
      pushFieldInt64NZ (b, 12, #numBranches st);
      pushFieldInt64NZ (b, 13, #numBinaryPropagations st);
      pushFieldInt64NZ (b, 14, #numIntegerPropagations st);
      pushFieldStringNE (b, 20, #solutionInfo resp);
      Vector.app (fn v => P.pushFieldBytes (b, fnNum 21, encodeIntVar v)) (#tightenedVariables resp);
      pushPackedInt32 (b, 23, #sufficientAssumptions resp);
      pushFieldInt64NZ (b, 24, #numRestarts st);
      pushFieldInt64NZ (b, 25, #numLpIterations st);
      Vector.app (fn s => P.pushFieldBytes (b, fnNum 27, encodeSolverSol s)) (#additionalSolutions resp);
      (case #innerObjectiveLowerBound resp of
         NONE => ()
       | SOME v => P.pushFieldVarint (b, fnNum 29, int64ToUnsigned v));
      pushFieldInt64NZ (b, 30, #numIntegers st);
      pushFieldInt64NZ (b, 31, #numFixedBooleans st);
      (case #innerObjectiveValue resp of
         NONE => ()
       | SOME v => P.pushFieldVarint (b, fnNum 32, int64ToUnsigned v));
      ByteBuf.toVector b
    end
    handle ex => raise mapProtoError ex

  fun decodeSolverSol (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : IntInf.int vector =
    let
      val c0 = P.fromSlice pLim sl
      val valsR = ref ([] : IntInf.int list)
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (v', c2) = readRepInt64 (pLim, wt, c1, !valsR) in valsR := v'; loop c2 end
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      Vector.fromList (List.rev (!valsR))
    end

  fun decodeResponse (lim : L.t) (bytes : Word8Vector.vector) : S.response =
    let
      val () = L.validate lim
      val pLim = toProtoLimits lim
      val c0 = P.fromVector pLim bytes
      val stR = ref S.Unknown
      val solR = ref ([] : IntInf.int list)
      val objR = ref 0.0
      val bndR = ref 0.0
      val addSolsR = ref ([] : IntInf.int vector list)
      val tightR = ref ([] : M.int_var list)
      val coreR = ref ([] : int list)
      val infoR = ref ""
      val innerValR = ref (NONE : IntInf.int option)
      val innerLbR = ref (NONE : IntInf.int option)
      val nIntsR = ref zero
      val nBoolsR = ref zero
      val nFixedBoolsR = ref zero
      val nConfR = ref zero
      val nBrR = ref zero
      val nBinPR = ref zero
      val nIntPR = ref zero
      val nRestR = ref zero
      val nLpR = ref zero

      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (k, c2) = readInt32Scalar (wt, c1) in stR := intToStatus k; loop c2 end
            else if f = fnNum 2 then
              let val (v', c2) = readRepInt64 (pLim, wt, c1, !solR) in solR := v'; loop c2 end
            else if f = fnNum 3 then
              (expectFixed64 wt; let val (x, c2) = P.readFloat64 c1 in objR := x; loop c2 end)
            else if f = fnNum 4 then
              (expectFixed64 wt; let val (x, c2) = P.readFloat64 c1 in bndR := x; loop c2 end)
            else if f = fnNum 10 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in nBoolsR := v; loop c2 end)
            else if f = fnNum 11 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in nConfR := v; loop c2 end)
            else if f = fnNum 12 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in nBrR := v; loop c2 end)
            else if f = fnNum 13 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in nBinPR := v; loop c2 end)
            else if f = fnNum 14 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in nIntPR := v; loop c2 end)
            else if f = fnNum 20 then
              (expectBytes wt; let val (s, c2) = P.readString pLim c1 in infoR := s; loop c2 end)
            else if f = fnNum 21 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in tightR := decodeIntVar (lim, pLim, 1, sub) :: !tightR; loop c2 end)
            else if f = fnNum 23 then
              let val (v', c2) = readRepInt32 (pLim, wt, c1, !coreR) in coreR := v'; loop c2 end
            else if f = fnNum 24 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in nRestR := v; loop c2 end)
            else if f = fnNum 25 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in nLpR := v; loop c2 end)
            else if f = fnNum 27 then
              (expectBytes wt; let val (sub, c2) = P.readBytesSlice pLim c1 in addSolsR := decodeSolverSol (pLim, 1, sub) :: !addSolsR; loop c2 end)
            else if f = fnNum 29 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in innerLbR := SOME v; loop c2 end)
            else if f = fnNum 30 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in nIntsR := v; loop c2 end)
            else if f = fnNum 31 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in nFixedBoolsR := v; loop c2 end)
            else if f = fnNum 32 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in innerValR := SOME v; loop c2 end)
            else loop (P.skipField (pLim, 0, wt, c1))
      val () = loop c0
    in
      {status = !stR,
       solution = Vector.fromList (List.rev (!solR)),
       objectiveValue = !objR,
       bestObjectiveBound = !bndR,
       innerObjectiveValue = !innerValR,
       innerObjectiveLowerBound = !innerLbR,
       additionalSolutions = Vector.fromList (List.rev (!addSolsR)),
       tightenedVariables = Vector.fromList (List.rev (!tightR)),
       sufficientAssumptions = Vector.fromList (List.rev (!coreR)),
       solutionInfo = !infoR,
       stats = {
         numIntegers = !nIntsR,
         numBooleans = !nBoolsR,
         numFixedBooleans = !nFixedBoolsR,
         numConflicts = !nConfR,
         numBranches = !nBrR,
         numBinaryPropagations = !nBinPR,
         numIntegerPropagations = !nIntPR,
         numRestarts = !nRestR,
         numLpIterations = !nLpR,
         numCutsAdded = 0
       }}
    end
    handle ex => raise mapProtoError ex

  (* ---- LinearBooleanProblem Codec (boolean_problem.proto) ---- *)

  fun pushUnpackedInt32 (buf : ByteBuf.t, f : int, vec : int vector) : unit =
    Vector.app (fn n => P.pushFieldVarint (buf, fnNum f, int32ToUnsigned n)) vec

  fun pushUnpackedInt64 (buf : ByteBuf.t, f : int, vec : IntInf.int vector) : unit =
    Vector.app (fn n => P.pushFieldVarint (buf, fnNum f, int64ToUnsigned n)) vec

  fun encodeBoolConstraint ({name, literals, coefficients, lowerBound, upperBound} : Bop.constraint)
      : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      pushUnpackedInt32 (b, 1, literals);
      pushUnpackedInt64 (b, 2, coefficients);
      (case lowerBound of
         NONE => ()
       | SOME lb => P.pushFieldVarint (b, fnNum 3, int64ToUnsigned lb));
      (case upperBound of
         NONE => ()
       | SOME ub => P.pushFieldVarint (b, fnNum 4, int64ToUnsigned ub));
      pushFieldStringNE (b, 5, name);
      ByteBuf.toVector b
    end

  fun encodeBoolObjective ({literals, coefficients, offset, scalingFactor} : Bop.objective)
      : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
    in
      pushUnpackedInt32 (b, 1, literals);
      pushUnpackedInt64 (b, 2, coefficients);
      pushFieldDoubleNZ (b, 3, offset);
      if Real.== (scalingFactor, 1.0) then ()
      else P.pushFieldFloat64 (b, fnNum 4, scalingFactor);
      ByteBuf.toVector b
    end

  fun encodeBoolAssignment (lits : Bop.lit vector) : Word8Vector.vector =
    let
      val b = ByteBuf.new 16
    in
      pushUnpackedInt32 (b, 1, lits);
      ByteBuf.toVector b
    end

  fun encodeBooleanProblem (prob : Bop.problem) : Word8Vector.vector =
    let
      val b = ByteBuf.new 128
    in
      pushFieldStringNE (b, 1, #name prob);
      P.pushFieldVarint (b, fnNum 3, int32ToUnsigned (#numVars prob));
      List.app (fn c => P.pushFieldBytes (b, fnNum 4, encodeBoolConstraint c)) (#constraints prob);
      (case #objective prob of
         NONE => ()
       | SOME obj => P.pushFieldBytes (b, fnNum 5, encodeBoolObjective obj));
      Vector.app (fn nm => P.pushFieldString (b, fnNum 6, nm)) (#varNames prob);
      (case #assignment prob of
         NONE => ()
       | SOME lits => P.pushFieldBytes (b, fnNum 7, encodeBoolAssignment lits));
      (case #originalNumVars prob of
         NONE => ()
       | SOME orig => P.pushFieldVarint (b, fnNum 8, int32ToUnsigned orig));
      ByteBuf.toVector b
    end
    handle ex => raise mapProtoError ex

  fun decodeBoolConstraint (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : Bop.constraint =
    let
      val c0 = P.fromSlice pLim sl
      val litsR = ref ([] : int list)
      val coeffsR = ref ([] : IntInf.int list)
      val lbR = ref (NONE : IntInf.int option)
      val ubR = ref (NONE : IntInf.int option)
      val nameR = ref ""
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (ls', c2) = readRepInt32 (pLim, wt, c1, !litsR) in litsR := ls'; loop c2 end
            else if f = fnNum 2 then
              let val (cs', c2) = readRepInt64 (pLim, wt, c1, !coeffsR) in coeffsR := cs'; loop c2 end
            else if f = fnNum 3 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in lbR := SOME v; loop c2 end)
            else if f = fnNum 4 then
              (expectVarint wt; let val (v, c2) = P.readSigned64 c1 in ubR := SOME v; loop c2 end)
            else if f = fnNum 5 then
              (expectBytes wt; let val (s, c2) = P.readString pLim c1 in nameR := s; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {name = !nameR,
       literals = Vector.fromList (List.rev (!litsR)),
       coefficients = Vector.fromList (List.rev (!coeffsR)),
       lowerBound = !lbR,
       upperBound = !ubR}
    end

  fun decodeBoolObjective (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : Bop.objective =
    let
      val c0 = P.fromSlice pLim sl
      val litsR = ref ([] : int list)
      val coeffsR = ref ([] : IntInf.int list)
      val offR = ref 0.0
      val scaleR = ref 1.0
      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              let val (ls', c2) = readRepInt32 (pLim, wt, c1, !litsR) in litsR := ls'; loop c2 end
            else if f = fnNum 2 then
              let val (cs', c2) = readRepInt64 (pLim, wt, c1, !coeffsR) in coeffsR := cs'; loop c2 end
            else if f = fnNum 3 then
              (expectFixed64 wt; let val (x, c2) = P.readFloat64 c1 in offR := x; loop c2 end)
            else if f = fnNum 4 then
              (expectFixed64 wt; let val (x, c2) = P.readFloat64 c1 in scaleR := x; loop c2 end)
            else loop (P.skipField (pLim, depth, wt, c1))
      val () = loop c0
    in
      {literals = Vector.fromList (List.rev (!litsR)),
       coefficients = Vector.fromList (List.rev (!coeffsR)),
       offset = !offR,
       scalingFactor = !scaleR}
    end

  fun decodeBoolAssignment (pLim : P.limits, depth : int, sl : Word8VectorSlice.slice) : Bop.lit vector =
    decodeBoolArg (pLim, depth, sl)

  fun decodeBooleanProblem (lim : L.t) (bytes : Word8Vector.vector) : Bop.problem =
    let
      val () = L.validate lim
      val pLim = toProtoLimits lim
      val c0 = P.fromVector pLim bytes
      val nameR = ref ""
      val numVarsR = ref 0
      val consR = ref ([] : Bop.constraint list)
      val nConsR = ref 0
      val objR = ref (NONE : Bop.objective option)
      val namesR = ref ([] : string list)
      val nNamesR = ref 0
      val assignR = ref (NONE : Bop.lit vector option)
      val origVarsR = ref (NONE : int option)

      fun loop c =
        case P.readTag pLim c of
          NONE => ()
        | SOME (f, wt, c1) =>
            if f = fnNum 1 then
              (expectBytes wt; let val (s, c2) = P.readString pLim c1 in nameR := s; loop c2 end)
            else if f = fnNum 3 then
              let val (nv, c2) = readInt32Scalar (wt, c1)
              in
                if nv < 0 then
                  E.fail (E.CodecError, "LinearBooleanProblem num_variables must be non-negative")
                else if nv > #maxVars lim then
                  E.fail (E.LimitExceeded, "LinearBooleanProblem num_variables exceeds maxVars")
                else (numVarsR := nv; loop c2)
              end
            else if f = fnNum 4 then
              (expectBytes wt;
               if !nConsR >= #maxConstraints lim then
                 E.fail (E.LimitExceeded, "LinearBooleanProblem constraint count exceeds maxConstraints")
               else
                 let val (sub, c2) = P.readBytesSlice pLim c1
                 in
                   nConsR := !nConsR + 1;
                   consR := decodeBoolConstraint (pLim, 1, sub) :: !consR;
                   loop c2
                 end)
            else if f = fnNum 5 then
              (expectBytes wt;
               let val (sub, c2) = P.readBytesSlice pLim c1
               in objR := SOME (decodeBoolObjective (pLim, 1, sub)); loop c2 end)
            else if f = fnNum 6 then
              (expectBytes wt;
               if !nNamesR >= #maxVars lim then
                 E.fail (E.LimitExceeded, "LinearBooleanProblem var_names count exceeds maxVars")
               else
                 let val (s, c2) = P.readString pLim c1
                 in nNamesR := !nNamesR + 1; namesR := s :: !namesR; loop c2 end)
            else if f = fnNum 7 then
              (expectBytes wt;
               let val (sub, c2) = P.readBytesSlice pLim c1
               in assignR := SOME (decodeBoolAssignment (pLim, 1, sub)); loop c2 end)
            else if f = fnNum 8 then
              let val (orig, c2) = readInt32Scalar (wt, c1)
              in origVarsR := SOME orig; loop c2 end
            else loop (P.skipField (pLim, 0, wt, c1))
      val () = loop c0
    in
      {name = !nameR,
       numVars = !numVarsR,
       varNames = Vector.fromList (List.rev (!namesR)),
       constraints = List.rev (!consR),
       objective = !objR,
       assignment = !assignR,
       originalNumVars = !origVarsR}
    end
    handle ex => raise mapProtoError ex
end
