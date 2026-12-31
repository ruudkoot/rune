(* Bounded Protobuf v3 wire encoder and decoder for `RoutingSearchParameters`
   and `IteratedLocalSearchParameters` matching OR-Tools v10.0 field numbers.

   Implements: ROUTING_PROTO *)
structure RoutingProto :> ROUTING_PROTO =
struct
  structure E = RoutingError
  structure L = RoutingLimits
  structure S = RoutingSolver
  structure PW = ProtoWire

  val z0 : IntInf.int = IntInf.fromInt 0
  fun ii (n : int) : IntInf.int = IntInf.fromInt n

  fun mapProtoExn (PW.Error {code, message}) : exn =
        (case code of
           PW.LimitExceeded => E.Error {code = E.LimitExceeded, message = "protobuf limit exceeded: " ^ message}
         | _ => E.Error {code = E.CodecError, message = "protobuf error (" ^ PW.codeToString code ^ "): " ^ message})
    | mapProtoExn ByteBuf.CapacityExceeded =
        E.Error {code = E.LimitExceeded, message = "protobuf output buffer exceeded maxBytes"}
    | mapProtoExn ex = ex

  fun protoLimitsOf (lim : L.t) : PW.limits =
    let val () = L.validate lim
    in
      {
        maxBytes = #maxBytes lim,
        maxDepth = 16,
        maxFieldBytes = #maxBytes lim,
        maxRepeated = Int.max (64, #maxNodes lim),
        allowGroups = false
      }
    end

  (* ---- OR-Tools Enum Mappings (enums.proto & optional_boolean.proto) ---- *)

  fun optBoolToWire (b : bool) : IntInf.int = if b then ii 3 else ii 2

  fun wireToOptBool (v : IntInf.int, fallback : bool) : bool =
    if v = ii 3 then true
    else if v = ii 2 then false
    else fallback

  fun firstSolToWire (st : S.first_solution_strategy) : IntInf.int =
    case st of
      S.Automatic => ii 15
    | S.PathCheapestArc => ii 3
    | S.PathMostConstrainedArc => ii 4
    | S.EvaluatorStrategy => ii 5
    | S.Savings => ii 10
    | S.ParallelSavings => ii 17
    | S.Sweep => ii 11
    | S.Christofides => ii 13
    | S.AllUnperformed => ii 6
    | S.BestInsertion => ii 7
    | S.ParallelCheapestInsertion => ii 8
    | S.SequentialCheapestInsertion => ii 14
    | S.LocalCheapestInsertion => ii 9
    | S.LocalCheapestCostInsertion => ii 16
    | S.GlobalCheapestArc => ii 1
    | S.LocalCheapestArc => ii 2
    | S.FirstUnboundMinValue => ii 12

  fun wireToFirstSol (v : IntInf.int) : S.first_solution_strategy =
    case IntInf.toInt v handle Overflow => ~1 of
      0 => S.Automatic
    | 15 => S.Automatic
    | 3 => S.PathCheapestArc
    | 4 => S.PathMostConstrainedArc
    | 5 => S.EvaluatorStrategy
    | 10 => S.Savings
    | 17 => S.ParallelSavings
    | 11 => S.Sweep
    | 13 => S.Christofides
    | 6 => S.AllUnperformed
    | 7 => S.BestInsertion
    | 8 => S.ParallelCheapestInsertion
    | 14 => S.SequentialCheapestInsertion
    | 9 => S.LocalCheapestInsertion
    | 16 => S.LocalCheapestCostInsertion
    | 1 => S.GlobalCheapestArc
    | 2 => S.LocalCheapestArc
    | 12 => S.FirstUnboundMinValue
    | _ => S.Automatic

  fun metaToWire (m : S.metaheuristic) : IntInf.int =
    case m of
      S.MetaAutomatic => ii 6
    | S.GreedyDescent => ii 1
    | S.GuidedLocalSearch => ii 2
    | S.SimulatedAnnealing => ii 3
    | S.TabuSearch => ii 4
    | S.GenericTabuSearch => ii 5
    | S.IteratedLocalSearch => ii 6

  fun wireToMeta (v : IntInf.int) : S.metaheuristic =
    case IntInf.toInt v handle Overflow => ~1 of
      0 => S.MetaAutomatic
    | 6 => S.MetaAutomatic
    | 1 => S.GreedyDescent
    | 2 => S.GuidedLocalSearch
    | 3 => S.SimulatedAnnealing
    | 4 => S.TabuSearch
    | 5 => S.GenericTabuSearch
    | _ => S.MetaAutomatic

  fun coolingToWire S.ExponentialCooling = ii 1
    | coolingToWire S.LinearCooling = ii 2

  fun wireToCooling v =
    if v = ii 2 then S.LinearCooling else S.ExponentialCooling

  fun clampInt (v : IntInf.int, lo : int, hi : int) : int =
    if IntInf.< (v, ii lo) then lo
    else if IntInf.> (v, ii hi) then hi
    else IntInf.toInt v

  (* ---- Submessage Encoding & Decoding: LocalSearchNeighborhoodOperators ---- *)

  fun encodeOperators (ops : S.ls_operators) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 128
      fun put (fnum, b) = PW.pushFieldVarint (buf, ii fnum, optBoolToWire b)
    in
      put (1, #relocate ops);
      put (2, #relocatePair ops);
      put (3, #relocateNeighbors ops);
      put (4, #exchange ops);
      put (5, #cross ops);
      put (7, #twoOpt ops);
      put (8, #orOpt ops);
      put (9, #linKernighan ops);
      put (10, #tspOpt ops);
      put (11, #makeActive ops);
      put (12, #makeInactive ops);
      put (13, #makeChainInactive ops);
      put (14, #swapActive ops);
      put (15, #extendedSwapActive ops);
      put (21, #relocateAndMakeActive ops);
      put (22, #exchangePair ops);
      put (23, #relocateExpensiveChain ops);
      put (24, #lightRelocatePair ops);
      put (25, #relocateSubtrip ops);
      put (26, #exchangeSubtrip ops);
      put (27, #globalCheapestInsertionLns ops);
      put (28, #pathLns ops);
      put (29, #fullPathLns ops);
      put (31, #insertionLns ops);
      put (32, #inactiveLns ops);
      put (35, #swapActiveChain ops);
      ByteBuf.toVector buf
    end

  fun decodeOperators (plim : PW.limits, depth : int, sl : Word8VectorSlice.slice) : S.ls_operators =
    let
      val d = S.defaultOperators
      val rRel = ref (#relocate d)
      val rRelPair = ref (#relocatePair d)
      val rLight = ref (#lightRelocatePair d)
      val rNbrs = ref (#relocateNeighbors d)
      val rSub = ref (#relocateSubtrip d)
      val rEx = ref (#exchange d)
      val rExPair = ref (#exchangePair d)
      val rExSub = ref (#exchangeSubtrip d)
      val rCross = ref (#cross d)
      val rExpCh = ref (#relocateExpensiveChain d)
      val rTwo = ref (#twoOpt d)
      val rOr = ref (#orOpt d)
      val rLk = ref (#linKernighan d)
      val rTsp = ref (#tspOpt d)
      val rMA = ref (#makeActive d)
      val rRMA = ref (#relocateAndMakeActive d)
      val rMI = ref (#makeInactive d)
      val rMCI = ref (#makeChainInactive d)
      val rSA = ref (#swapActive d)
      val rSAC = ref (#swapActiveChain d)
      val rESA = ref (#extendedSwapActive d)
      val rPLns = ref (#pathLns d)
      val rFPLns = ref (#fullPathLns d)
      val rILns = ref (#inactiveLns d)
      val rInsLns = ref (#insertionLns d)
      val rGciLns = ref (#globalCheapestInsertionLns d)

      fun loop c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (fnum, PW.Varint, c1) =>
            let
              val (v, c2) = PW.readVarint c1
              val f = IntInf.toInt fnum handle Overflow => ~1
              fun set r = r := wireToOptBool (v, !r)
            in
              (case f of
                 1 => set rRel | 2 => set rRelPair | 3 => set rNbrs | 4 => set rEx
               | 5 => set rCross | 7 => set rTwo | 8 => set rOr | 9 => set rLk
               | 10 => set rTsp | 11 => set rMA | 12 => set rMI | 13 => set rMCI
               | 14 => set rSA | 15 => set rESA | 21 => set rRMA | 22 => set rExPair
               | 23 => set rExpCh | 24 => set rLight | 25 => set rSub | 26 => set rExSub
               | 27 => set rGciLns | 28 => set rPLns | 29 => set rFPLns | 31 => set rInsLns
               | 32 => set rILns | 35 => set rSAC | _ => ());
              loop c2
            end
        | SOME (_, wt, c1) => loop (PW.skipField (plim, depth + 1, wt, c1))
      val () = loop (PW.fromSlice plim sl)
    in
      {
        relocate = !rRel,
        relocatePair = !rRelPair,
        lightRelocatePair = !rLight,
        relocateNeighbors = !rNbrs,
        relocateSubtrip = !rSub,
        exchange = !rEx,
        exchangePair = !rExPair,
        exchangeSubtrip = !rExSub,
        cross = !rCross,
        relocateExpensiveChain = !rExpCh,
        twoOpt = !rTwo,
        orOpt = !rOr,
        linKernighan = !rLk,
        tspOpt = !rTsp,
        makeActive = !rMA,
        relocateAndMakeActive = !rRMA,
        makeInactive = !rMI,
        makeChainInactive = !rMCI,
        swapActive = !rSA,
        swapActiveChain = !rSAC,
        extendedSwapActive = !rESA,
        pathLns = !rPLns,
        fullPathLns = !rFPLns,
        inactiveLns = !rILns,
        insertionLns = !rInsLns,
        globalCheapestInsertionLns = !rGciLns
      }
    end

  (* ---- Submessage Encoding & Decoding: IteratedLocalSearchParameters (ils.proto) ---- *)

  fun encodeRuinStrategy (r : S.ils_ruin) : Word8Vector.vector =
    let val buf = ByteBuf.new 32
    in
      (case r of
         S.SpatiallyCloseRoutesRuin {numRuinedRoutes} =>
           let val sb = ByteBuf.new 8
           in PW.pushFieldVarint (sb, ii 3, ii (Int.max (1, numRuinedRoutes)));
              PW.pushFieldBytes (buf, ii 1, ByteBuf.toVector sb) end
       | S.RandomWalkRuin {numRemovedVisits} =>
           let val sb = ByteBuf.new 8
           in PW.pushFieldVarint (sb, ii 7, ii (Int.max (1, numRemovedVisits)));
              PW.pushFieldBytes (buf, ii 2, ByteBuf.toVector sb) end
       | S.SisrRuin {maxSequenceSize, avgRemovedVisits, bypassFactor} =>
           let val sb = ByteBuf.new 24
           in PW.pushFieldVarint (sb, ii 1, ii (Int.max (1, maxSequenceSize)));
              PW.pushFieldVarint (sb, ii 2, ii (Int.max (1, avgRemovedVisits)));
              PW.pushFieldFloat64 (sb, ii 3, bypassFactor);
              PW.pushFieldBytes (buf, ii 3, ByteBuf.toVector sb) end
       | S.WorstRemovalRuin {numRemovedVisits} =>
           (* Encoded in AdaptiveRandomWalkRuinStrategy slot 4 with factor carrying visits *)
           let val sb = ByteBuf.new 24
           in PW.pushFieldFloat64 (sb, ii 1, Real.fromInt (Int.max (1, numRemovedVisits)));
              PW.pushFieldFloat64 (sb, ii 2, 0.85);
              PW.pushFieldBytes (buf, ii 4, ByteBuf.toVector sb) end);
      ByteBuf.toVector buf
    end

  fun decodeRuinStrategy (plim : PW.limits, depth : int, sl : Word8VectorSlice.slice) : S.ils_ruin option =
    let
      val res = ref (NONE : S.ils_ruin option)
      fun readSub (fnum, subSl) =
        let val sc = PW.fromSlice plim subSl
        in
          if fnum = ii 1 then
            let
              val nr = ref 2
              fun lp c =
                case PW.readTag plim c of
                  NONE => ()
                | SOME (fn1, PW.Varint, c1) =>
                    let val (v, c2) = PW.readVarint c1
                    in if fn1 = ii 3 then nr := clampInt (v, 1, 10000) else (); lp c2 end
                | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 2, wt, c1))
              val () = lp sc
            in res := SOME (S.SpatiallyCloseRoutesRuin {numRuinedRoutes = !nr}) end
          else if fnum = ii 2 then
            let
              val nv = ref 10
              fun lp c =
                case PW.readTag plim c of
                  NONE => ()
                | SOME (fn1, PW.Varint, c1) =>
                    let val (v, c2) = PW.readVarint c1
                    in if fn1 = ii 7 then nv := clampInt (v, 1, 10000) else (); lp c2 end
                | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 2, wt, c1))
              val () = lp sc
            in res := SOME (S.RandomWalkRuin {numRemovedVisits = !nv}) end
          else if fnum = ii 3 then
            let
              val mSeq = ref 10
              val avgR = ref 10
              val byp = ref 0.01
              fun lp c =
                case PW.readTag plim c of
                  NONE => ()
                | SOME (fn1, PW.Varint, c1) =>
                    let val (v, c2) = PW.readVarint c1
                    in
                      if fn1 = ii 1 then mSeq := clampInt (v, 1, 10000)
                      else if fn1 = ii 2 then avgR := clampInt (v, 1, 10000)
                      else ();
                      lp c2
                    end
                | SOME (fn1, PW.Fixed64, c1) =>
                    let val (x, c2) = PW.readFloat64 c1
                    in if fn1 = ii 3 andalso Real.isFinite x then byp := Real.max (0.0, Real.min (1.0, x)) else (); lp c2 end
                | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 2, wt, c1))
              val () = lp sc
            in res := SOME (S.SisrRuin {maxSequenceSize = !mSeq, avgRemovedVisits = !avgR, bypassFactor = !byp}) end
          else if fnum = ii 4 then
            let
              val nv = ref 6
              fun lp c =
                case PW.readTag plim c of
                  NONE => ()
                | SOME (fn1, PW.Fixed64, c1) =>
                    let val (x, c2) = PW.readFloat64 c1
                    in if fn1 = ii 1 andalso Real.isFinite x andalso x >= 1.0 then nv := Real.round x else (); lp c2 end
                | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 2, wt, c1))
              val () = lp sc
            in res := SOME (S.WorstRemovalRuin {numRemovedVisits = !nv}) end
          else ()
        end
      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (fnum, PW.Bytes, c1) =>
            let val (subSl, c2) = PW.readBytesSlice plim c1
            in readSub (fnum, subSl); lp c2 end
        | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 1, wt, c1))
      val () = lp (PW.fromSlice plim sl)
    in
      !res
    end

  fun encodeAcceptancePolicy (acc : S.ils_acceptance) : Word8Vector.vector =
    let
      val stratBuf = ByteBuf.new 48
      val () =
        case acc of
          S.GreedyAcceptance {lateAcceptanceWindow} =>
            let val sb = ByteBuf.new 8
            in PW.pushFieldVarint (sb, ii 1, ii (Int.max (0, lateAcceptanceWindow)));
               PW.pushFieldBytes (stratBuf, ii 1, ByteBuf.toVector sb) end
        | S.SimulatedAnnealingAcceptance {cooling, initialTemp, finalTemp, automaticTemp} =>
            let val sb = ByteBuf.new 32
            in PW.pushFieldVarint (sb, ii 1, coolingToWire cooling);
               PW.pushFieldFloat64 (sb, ii 2, initialTemp);
               PW.pushFieldFloat64 (sb, ii 3, finalTemp);
               PW.pushFieldBool (sb, ii 4, automaticTemp);
               PW.pushFieldBytes (stratBuf, ii 2, ByteBuf.toVector sb) end
        | S.ThresholdAcceptance {cooling, initialThreshold, finalThreshold} =>
            let val sb = ByteBuf.new 32
            in PW.pushFieldVarint (sb, ii 1, coolingToWire cooling);
               PW.pushFieldFloat64 (sb, ii 2, initialThreshold);
               PW.pushFieldFloat64 (sb, ii 3, finalThreshold);
               PW.pushFieldBytes (stratBuf, ii 6, ByteBuf.toVector sb) end
        | S.RecordToRecordAcceptance {deviation} =>
            let val sb = ByteBuf.new 16
            in PW.pushFieldVarint (sb, ii 1, if IntInf.< (deviation, z0) then z0 else deviation);
               PW.pushFieldBytes (stratBuf, ii 7, ByteBuf.toVector sb) end
      val polBuf = ByteBuf.new 64
    in
      PW.pushFieldVarint (polBuf, ii 1, ii 1); (* Composition.OR = 1 *)
      PW.pushFieldBytes (polBuf, ii 2, ByteBuf.toVector stratBuf);
      ByteBuf.toVector polBuf
    end

  fun decodeAcceptancePolicy (plim : PW.limits, depth : int, sl : Word8VectorSlice.slice) : S.ils_acceptance option =
    let
      val res = ref (NONE : S.ils_acceptance option)
      fun decodeStrat subSl =
        let
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (fnum, PW.Bytes, c1) =>
                let
                  val (inner, c2) = PW.readBytesSlice plim c1
                  val ic = PW.fromSlice plim inner
                in
                  if fnum = ii 1 then
                    let
                      val win = ref 0
                      fun lpI cur =
                        case PW.readTag plim cur of
                          NONE => ()
                        | SOME (f, PW.Varint, cur1) =>
                            let val (v, cur2) = PW.readVarint cur1
                            in if f = ii 1 then win := clampInt (v, 0, 100000) else (); lpI cur2 end
                        | SOME (_, wt, cur1) => lpI (PW.skipField (plim, depth + 3, wt, cur1))
                      val () = lpI ic
                    in res := SOME (S.GreedyAcceptance {lateAcceptanceWindow = !win}) end
                  else if fnum = ii 2 then
                    let
                      val cool = ref S.ExponentialCooling
                      val t0 = ref 100.0
                      val t1 = ref 0.01
                      val auto = ref false
                      fun lpI cur =
                        case PW.readTag plim cur of
                          NONE => ()
                        | SOME (f, PW.Varint, cur1) =>
                            if f = ii 1 then
                              let val (v, cur2) = PW.readVarint cur1 in cool := wireToCooling v; lpI cur2 end
                            else if f = ii 4 then
                              let val (b, cur2) = PW.readBool cur1 in auto := b; lpI cur2 end
                            else lpI (PW.skipField (plim, depth + 3, PW.Varint, cur1))
                        | SOME (f, PW.Fixed64, cur1) =>
                            let val (x, cur2) = PW.readFloat64 cur1
                            in
                              if f = ii 2 andalso Real.isFinite x then t0 := x
                              else if f = ii 3 andalso Real.isFinite x then t1 := x
                              else ();
                              lpI cur2
                            end
                        | SOME (_, wt, cur1) => lpI (PW.skipField (plim, depth + 3, wt, cur1))
                      val () = lpI ic
                    in
                      res := SOME (S.SimulatedAnnealingAcceptance {
                        cooling = !cool, initialTemp = !t0, finalTemp = !t1, automaticTemp = !auto
                      })
                    end
                  else if fnum = ii 6 then
                    let
                      val cool = ref S.ExponentialCooling
                      val th0 = ref 100.0
                      val th1 = ref 0.01
                      fun lpI cur =
                        case PW.readTag plim cur of
                          NONE => ()
                        | SOME (f, PW.Varint, cur1) =>
                            let val (v, cur2) = PW.readVarint cur1
                            in if f = ii 1 then cool := wireToCooling v else (); lpI cur2 end
                        | SOME (f, PW.Fixed64, cur1) =>
                            let val (x, cur2) = PW.readFloat64 cur1
                            in
                              if f = ii 2 andalso Real.isFinite x then th0 := x
                              else if f = ii 3 andalso Real.isFinite x then th1 := x
                              else ();
                              lpI cur2
                            end
                        | SOME (_, wt, cur1) => lpI (PW.skipField (plim, depth + 3, wt, cur1))
                      val () = lpI ic
                    in
                      res := SOME (S.ThresholdAcceptance {
                        cooling = !cool, initialThreshold = !th0, finalThreshold = !th1
                      })
                    end
                  else if fnum = ii 7 then
                    let
                      val dev = ref (ii 100)
                      fun lpI cur =
                        case PW.readTag plim cur of
                          NONE => ()
                        | SOME (f, PW.Varint, cur1) =>
                            let val (v, cur2) = PW.readSigned64 cur1
                            in if f = ii 1 then dev := v else (); lpI cur2 end
                        | SOME (_, wt, cur1) => lpI (PW.skipField (plim, depth + 3, wt, cur1))
                      val () = lpI ic
                    in res := SOME (S.RecordToRecordAcceptance {deviation = !dev}) end
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 2, wt, c1))
        in lp (PW.fromSlice plim subSl) end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (fnum, PW.Bytes, c1) =>
            let val (subSl, c2) = PW.readBytesSlice plim c1
            in if fnum = ii 2 then decodeStrat subSl else (); lp c2 end
        | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 1, wt, c1))
      val () = lp (PW.fromSlice plim sl)
    in
      !res
    end

  fun encodeIlsBytes (ils : S.ils_options) : Word8Vector.vector =
    let
      val rrBuf = ByteBuf.new 128
      val () = List.app (fn r => PW.pushFieldBytes (rrBuf, ii 1, encodeRuinStrategy r)) (#ruinStrategies ils)
      val recBuf = ByteBuf.new 16
      val () =
        case #recreate ils of
          S.LocalCheapestRecreate => PW.pushFieldVarint (recBuf, ii 1, ii 9)
        | S.GlobalCheapestRecreate => PW.pushFieldVarint (recBuf, ii 1, ii 7)
        | S.BlinkInsertion _ => PW.pushFieldVarint (recBuf, ii 1, ii 8)
        | S.RegretInsertion _ => PW.pushFieldVarint (recBuf, ii 1, ii 16)
      val () = PW.pushFieldBytes (rrBuf, ii 3, ByteBuf.toVector recBuf)

      val buf = ByteBuf.new 256
    in
      PW.pushFieldVarint (buf, ii 1, ii 1); (* RUIN_AND_RECREATE = 1 *)
      PW.pushFieldBytes (buf, ii 2, ByteBuf.toVector rrBuf);
      PW.pushFieldBool (buf, ii 3, #improvePerturbed ils);
      PW.pushFieldBytes (buf, ii 6, encodeAcceptancePolicy (#acceptance ils));
      ByteBuf.toVector buf
    end

  fun decodeIlsSlice (plim : PW.limits, depth : int, sl : Word8VectorSlice.slice) : S.ils_options =
    let
      val def = S.defaultIlsOptions
      val ruinsRev = ref ([] : S.ils_ruin list)
      val recRef = ref (#recreate def)
      val impRef = ref (#improvePerturbed def)
      val accRef = ref (#acceptance def)

      fun decodeRecreate subSl =
        let
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readVarint c1
                in
                  if f = ii 1 then
                    recRef := (
                      if v = ii 7 then S.GlobalCheapestRecreate
                      else if v = ii 8 then S.BlinkInsertion {blinkRate = 0.01}
                      else if v = ii 16 then S.RegretInsertion {k = 2}
                      else S.LocalCheapestRecreate)
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 3, wt, c1))
        in lp (PW.fromSlice plim subSl) end

      fun decodeRuinRecreate subSl =
        let
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                let val (inner, c2) = PW.readBytesSlice plim c1
                in
                  if f = ii 1 then
                    (case decodeRuinStrategy (plim, depth + 2, inner) of
                       SOME r => ruinsRev := r :: !ruinsRev
                     | NONE => ())
                  else if f = ii 3 then decodeRecreate inner
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 2, wt, c1))
        in lp (PW.fromSlice plim subSl) end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Bytes, c1) =>
            let val (subSl, c2) = PW.readBytesSlice plim c1
            in
              if f = ii 2 then decodeRuinRecreate subSl
              else if f = ii 6 then
                (case decodeAcceptancePolicy (plim, depth + 1, subSl) of
                   SOME a => accRef := a
                 | NONE => ())
              else ();
              lp c2
            end
        | SOME (f, PW.Varint, c1) =>
            if f = ii 3 then
              let val (b, c2) = PW.readBool c1 in impRef := b; lp c2 end
            else lp (PW.skipField (plim, depth + 1, PW.Varint, c1))
        | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 1, wt, c1))
      val () = lp (PW.fromSlice plim sl)
      val ruins =
        case List.rev (!ruinsRev) of
          [] => #ruinStrategies def
        | xs => xs
    in
      {
        ruinStrategies = ruins,
        recreate = !recRef,
        improvePerturbed = !impRef,
        acceptance = !accRef,
        maxIterations = #maxIterations def
      }
    end

  fun encodeIlsParameters (ils : S.ils_options) : Word8Vector.vector =
    encodeIlsBytes ils handle ex => raise mapProtoExn ex

  fun decodeIlsParameters (lim : L.t) (bytes : Word8Vector.vector) : S.ils_options =
    let val plim = protoLimitsOf lim
    in decodeIlsSlice (plim, 0, Word8VectorSlice.full bytes) end
    handle ex => raise mapProtoExn ex

  (* ---- Top-Level RoutingSearchParameters (parameters.proto) ---- *)

  fun encodeSearchParameters (params : S.search_parameters) : Word8Vector.vector =
    let
      val () = L.validate (#limits params)
      val maxB =
        let val b = #maxBytes (#limits params)
        in if IntInf.> (b, ii Word8Array.maxLen) then Word8Array.maxLen else IntInf.toInt b end
      val buf = ByteBuf.newBounded {initial = 256, maxBytes = maxB}
    in
      PW.pushFieldVarint (buf, ii 1, firstSolToWire (#firstSolution params));
      PW.pushFieldBytes (buf, ii 3, encodeOperators (#operators params));
      PW.pushFieldVarint (buf, ii 4, metaToWire (#metaheuristic params));
      PW.pushFieldFloat64 (buf, ii 5, #glsLambda params);
      PW.pushFieldVarint (buf, ii 8, ii (Int.max (1, #maxSolutions params)));
      PW.pushFieldVarint (buf, ii 27, optBoolToWire (#useCpSat params));
      PW.pushFieldBool (buf, ii 30, #christofidesUseMinMatching params);
      PW.pushFieldBool (buf, ii 51, #glsResetOnNewBest params);
      (case #ils params of
         SOME io => PW.pushFieldBytes (buf, ii 60, encodeIlsBytes io)
       | NONE =>
           if #metaheuristic params = S.IteratedLocalSearch then
             PW.pushFieldBytes (buf, ii 60, encodeIlsBytes S.defaultIlsOptions)
           else ());
      ByteBuf.toVector buf
    end handle ex => raise mapProtoExn ex

  fun decodeSearchParameters (lim : L.t) (bytes : Word8Vector.vector) : S.search_parameters =
    let
      val plim = protoLimitsOf lim
      val def = S.defaultParameters
      val fsRef = ref (#firstSolution def)
      val opsRef = ref (#operators def)
      val metaRef = ref (#metaheuristic def)
      val lamRef = ref (#glsLambda def)
      val maxSolRef = ref (#maxSolutions def)
      val cpSatRef = ref (#useCpSat def)
      val minMatchRef = ref (#christofidesUseMinMatching def)
      val glsResetRef = ref (#glsResetOnNewBest def)
      val ilsRef = ref (NONE : S.ils_options option)

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Varint, c1) =>
            if f = ii 1 then
              let val (v, c2) = PW.readVarint c1 in fsRef := wireToFirstSol v; lp c2 end
            else if f = ii 4 then
              let val (v, c2) = PW.readVarint c1 in metaRef := wireToMeta v; lp c2 end
            else if f = ii 8 then
              let val (v, c2) = PW.readSigned64 c1
              in
                if IntInf.> (v, z0) then maxSolRef := clampInt (v, 1, #maxSolutions lim) else ();
                lp c2
              end
            else if f = ii 27 then
              let val (v, c2) = PW.readVarint c1 in cpSatRef := wireToOptBool (v, !cpSatRef); lp c2 end
            else if f = ii 30 then
              let val (b, c2) = PW.readBool c1 in minMatchRef := b; lp c2 end
            else if f = ii 51 then
              let val (b, c2) = PW.readBool c1 in glsResetRef := b; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Varint, c1))
        | SOME (f, PW.Fixed64, c1) =>
            if f = ii 5 then
              let val (x, c2) = PW.readFloat64 c1
              in if Real.isFinite x andalso x > 0.0 then lamRef := x else (); lp c2 end
            else lp (PW.skipField (plim, 1, PW.Fixed64, c1))
        | SOME (f, PW.Bytes, c1) =>
            let val (subSl, c2) = PW.readBytesSlice plim c1
            in
              if f = ii 3 then opsRef := decodeOperators (plim, 1, subSl)
              else if f = ii 60 then ilsRef := SOME (decodeIlsSlice (plim, 1, subSl))
              else ();
              lp c2
            end
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
      val effMeta =
        case !ilsRef of
          SOME _ => S.IteratedLocalSearch
        | NONE => !metaRef
    in
      {
        firstSolution = !fsRef,
        metaheuristic = effMeta,
        operators = !opsRef,
        ils = !ilsRef,
        glsLambda = !lamRef,
        glsResetOnNewBest = !glsResetRef,
        saInitialTemp = #saInitialTemp def,
        saFinalTemp = #saFinalTemp def,
        tabuTenure = #tabuTenure def,
        christofidesUseMinMatching = !minMatchRef,
        useCpSat = !cpSatRef,
        maxLsSteps = Int.min (#maxLsSteps def, #maxLsSteps lim),
        maxSolutions = Int.min (!maxSolRef, #maxSolutions lim),
        seed = #seed def,
        limits = lim
      }
    end handle ex => raise mapProtoExn ex
end
