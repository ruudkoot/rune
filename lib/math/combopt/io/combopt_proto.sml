(* Bounded Protobuf v3 wire encoders and decoders for combinatorial OR schemas.

   Implements: COMBOPT_PROTO *)
structure CombOptProto :> COMBOPT_PROTO =
struct
  structure E = CombOptError
  structure L = CombOptLimits
  structure PW = ProtoWire

  val z0 : IntInf.int = IntInf.fromInt 0
  val two64 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w64)
  val two63 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w63)
  fun ii (n : int) : IntInf.int = IntInf.fromInt n

  fun signed64ToWire (n : IntInf.int) : IntInf.int =
    if IntInf.< (n, z0) then IntInf.+ (two64, n) else n

  fun wireToSigned64 (u : IntInf.int) : IntInf.int =
    if IntInf.>= (u, two63) then IntInf.- (u, two64) else u

  fun mapProtoExn (PW.Error {code, message}) : exn =
        (case code of
           PW.LimitExceeded => E.Error {code = E.LimitExceeded, message = "protobuf limit exceeded: " ^ message}
         | _ => E.Error {code = E.CodecError, message = "protobuf error (" ^ PW.codeToString code ^ "): " ^ message})
    | mapProtoExn ByteBuf.CapacityExceeded =
        E.Error {code = E.LimitExceeded, message = "protobuf output buffer exceeded maxBytes"}
    | mapProtoExn ex = ex

  fun protoLimitsOf (lim : L.t) : PW.limits =
    let
      val () = L.validate lim
      val maxRep =
        Int.max (256,
          Int.max (#maxItems lim,
            Int.max (#maxSubsets lim,
              Int.max (#maxElements lim, #maxTasks lim))))
    in
      {maxBytes = #maxBytes lim,
       maxDepth = 16,
       maxFieldBytes = #maxBytes lim,
       maxRepeated = maxRep,
       allowGroups = false}
    end

  fun toIntSafe (ctx : string, v : IntInf.int) : int =
    IntInf.toInt v
    handle Overflow => E.fail (E.CodecError, ctx ^ ": integer overflow")

  fun pushSigned64 (buf : ByteBuf.t, fnum : int, v : IntInf.int) : unit =
    PW.pushFieldVarint (buf, ii fnum, signed64ToWire v)

  fun pushIntField (buf : ByteBuf.t, fnum : int, v : int) : unit =
    pushSigned64 (buf, fnum, ii v)

  fun pushPackedInf (buf : ByteBuf.t, fnum : int, vals : IntInf.int vector) : unit =
    if Vector.length vals = 0 then ()
    else
      let
        val sub = ByteBuf.new (Vector.length vals * 2 + 8)
        val () = Vector.app (fn v => PW.pushVarint (sub, signed64ToWire v)) vals
      in PW.pushFieldBytes (buf, ii fnum, ByteBuf.toVector sub) end

  fun pushPackedInt (buf : ByteBuf.t, fnum : int, vals : int vector) : unit =
    pushPackedInf (buf, fnum, Vector.map ii vals)

  fun readPackedSignedInf (plim : PW.limits, c : PW.cursor) : IntInf.int list * PW.cursor =
    let val (raw, c') = PW.readPackedVarints plim c
    in (Vector.foldr (fn (u, a) => wireToSigned64 u :: a) [] raw, c') end

  fun readPackedSignedInt (ctx : string, plim : PW.limits, c : PW.cursor) : int list * PW.cursor =
    let val (vs, c') = readPackedSignedInf (plim, c)
    in (List.map (fn v => toIntSafe (ctx, v)) vs, c') end

  fun pushInt64Wrapper (buf : ByteBuf.t, fnum : int, v : IntInf.int) : unit =
    let val sb = ByteBuf.new 12
    in pushSigned64 (sb, 1, v); PW.pushFieldBytes (buf, ii fnum, ByteBuf.toVector sb) end

  fun decodeInt64Wrapper (plim : PW.limits, depth : int, sl : Word8VectorSlice.slice) : IntInf.int =
    let
      val res = ref z0
      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Varint, c1) =>
            let val (v, c2) = PW.readSigned64 c1
            in if f = ii 1 then res := v else (); lp c2 end
        | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 1, wt, c1))
      val () = lp (PW.fromSlice plim sl)
    in !res end

  fun pushDoubleWrapper (buf : ByteBuf.t, fnum : int, x : real) : unit =
    let val sb = ByteBuf.new 12
    in PW.pushFieldFloat64 (sb, ii 1, x); PW.pushFieldBytes (buf, ii fnum, ByteBuf.toVector sb) end

  fun decodeDoubleWrapper (plim : PW.limits, depth : int, sl : Word8VectorSlice.slice) : real =
    let
      val res = ref 0.0
      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Fixed64, c1) =>
            let val (v, c2) = PW.readFloat64 c1
            in if f = ii 1 then res := v else (); lp c2 end
        | SOME (_, wt, c1) => lp (PW.skipField (plim, depth + 1, wt, c1))
      val () = lp (PW.fromSlice plim sl)
    in !res end

  (* ================================================================ *)
  (* 1. SetCoverProto, CapacityConstraintProto, SetCoverSolution      *)
  (* ================================================================ *)

  fun encodeSetCoverProto (m : SetCover.model) : Word8Vector.vector =
    let
      val view = SetCover.inspect m
      val buf = ByteBuf.new 256
      val () =
        Vector.appi (fn (s, col) =>
          let
            val sb = ByteBuf.new (Vector.length col * 2 + 16)
          in
            PW.pushFieldFloat64 (sb, ii 1, Vector.sub (#subsetCosts view, s));
            pushPackedInt (sb, 2, col);
            PW.pushFieldBytes (buf, ii 1, ByteBuf.toVector sb)
          end) (#subsets view)
      val () =
        if String.size (#name view) > 0 then PW.pushFieldString (buf, ii 2, #name view) else ()
    in ByteBuf.toVector buf end
    handle ex => raise mapProtoExn ex

  fun decodeSetCoverProto (lim : L.t) (bytes : Word8Vector.vector) : SetCover.model =
    let
      val plim = protoLimitsOf lim
      val nameRef = ref "SetCoverModel"
      val subsRev = ref ([] : (real * int list) list)

      fun decodeSubset sl =
        let
          val costRef = ref 0.0
          val elemsRev = ref ([] : int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Fixed64, c1) =>
                if f = ii 1 then
                  let val (x, c2) = PW.readFloat64 c1 in costRef := x; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Fixed64, c1))
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 2 then
                  let val (es, c2) = readPackedSignedInt ("SetCoverProto.element", plim, c1)
                  in elemsRev := List.revAppend (es, !elemsRev); lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                if f = ii 2 then
                  let val (v, c2) = PW.readSigned64 c1
                  in elemsRev := toIntSafe ("SetCoverProto.element", v) :: !elemsRev; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Varint, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in (!costRef, List.rev (!elemsRev)) end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Bytes, c1) =>
            if f = ii 1 then
              let val (sl, c2) = PW.readBytesSlice plim c1
              in
                if List.length (!subsRev) >= #maxSubsets lim then
                  E.fail (E.LimitExceeded, "SetCoverProto subset count exceeds maxSubsets")
                else (subsRev := decodeSubset sl :: !subsRev; lp c2)
              end
            else if f = ii 2 then
              let val (s, c2) = PW.readString plim c1 in nameRef := s; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Bytes, c1))
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
    in
      SetCover.fromSubsets lim {
        name = !nameRef,
        numElements = NONE,
        subsets = List.rev (!subsRev),
        capacities = []
      }
    end handle ex => raise mapProtoExn ex

  fun encodeCapacityConstraint (cap : SetCover.capacity_constraint) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 128
      (* Group terms by subset in ascending order *)
      val bySub =
        Vector.foldl (fn (t : SetCover.capacity_term, mp) =>
          IntMap.insertWith (fn (old, nw) => old @ nw) (mp, #subset t, [(#element t, #weight t)]))
          IntMap.empty (#terms cap)
      val () =
        IntMap.appi (fn (s, pairs) =>
          let
            val tb = ByteBuf.new 32
            val () = pushIntField (tb, 1, s)
            val () = List.app (fn (e, w) =>
              let val pb = ByteBuf.new 16
              in
                pushIntField (pb, 1, e);
                pushSigned64 (pb, 2, w);
                PW.pushFieldBytes (tb, ii 2, ByteBuf.toVector pb)
              end) pairs
          in PW.pushFieldBytes (buf, ii 1, ByteBuf.toVector tb) end) bySub
      val () =
        case #minCapacity cap of
          SOME lo => pushSigned64 (buf, 2, lo)
        | NONE => ()
      val () =
        case #maxCapacity cap of
          SOME hi => pushSigned64 (buf, 3, hi)
        | NONE => ()
    in ByteBuf.toVector buf end
    handle ex => raise mapProtoExn ex

  fun decodeCapacityConstraint (lim : L.t) (bytes : Word8Vector.vector) : SetCover.capacity_constraint =
    let
      val plim = protoLimitsOf lim
      val termsRev = ref ([] : SetCover.capacity_term list)
      val minCapRef = ref (NONE : IntInf.int option)
      val maxCapRef = ref (NONE : IntInf.int option)

      fun decodePair sl =
        let
          val eRef = ref 0
          val wRef = ref z0
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readSigned64 c1
                in
                  if f = ii 1 then eRef := toIntSafe ("Capacity.element", v)
                  else if f = ii 2 then wRef := v
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 3, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in (!eRef, !wRef) end

      fun decodeTerm sl =
        let
          val sRef = ref 0
          val pairsRev = ref ([] : (int * IntInf.int) list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readSigned64 c1
                in if f = ii 1 then sRef := toIntSafe ("Capacity.subset", v) else (); lp c2 end
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 2 then
                  let val (psl, c2) = PW.readBytesSlice plim c1
                  in pairsRev := decodePair psl :: !pairsRev; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in
          List.app (fn (e, w) =>
            termsRev := {subset = !sRef, element = e, weight = w} :: !termsRev) (List.rev (!pairsRev))
        end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Bytes, c1) =>
            if f = ii 1 then
              let val (sl, c2) = PW.readBytesSlice plim c1 in decodeTerm sl; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Bytes, c1))
        | SOME (f, PW.Varint, c1) =>
            let val (v, c2) = PW.readSigned64 c1
            in
              if f = ii 2 then minCapRef := SOME v
              else if f = ii 3 then maxCapRef := SOME v
              else ();
              lp c2
            end
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
    in
      {terms = Vector.fromList (List.rev (!termsRev)),
       minCapacity = !minCapRef,
       maxCapacity = !maxCapRef}
    end handle ex => raise mapProtoExn ex

  fun scStatusToWire st =
    case st of
      SetCover.Undefined => ii 0
    | SetCover.Optimal => ii 1
    | SetCover.Feasible => ii 2
    | SetCover.Infeasible => ii 3
    | SetCover.Invalid => ii 4

  fun wireToScStatus v =
    case IntInf.toInt v handle Overflow => 0 of
      1 => SetCover.Optimal
    | 2 => SetCover.Feasible
    | 3 => SetCover.Infeasible
    | 4 => SetCover.Invalid
    | _ => SetCover.Undefined

  fun encodeSetCoverSolution (probName : string, sol : SetCover.solution) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 128
    in
      PW.pushFieldVarint (buf, ii 1, scStatusToWire (#status sol));
      pushIntField (buf, 2, Vector.length (#selected sol));
      pushPackedInt (buf, 3, Vector.fromList (#selectedSubsets sol));
      PW.pushFieldFloat64 (buf, ii 4, #cost sol);
      PW.pushFieldFloat64 (buf, ii 5, #lowerBound sol);
      if String.size (#algorithmName sol) > 0 then PW.pushFieldString (buf, ii 10, #algorithmName sol) else ();
      if String.size probName > 0 then PW.pushFieldString (buf, ii 11, probName) else ();
      PW.pushFieldBool (buf, ii 12, #isUnicost sol);
      PW.pushFieldBool (buf, ii 13, #isOptimal sol);
      pushIntField (buf, 14, #cardinality sol);
      ByteBuf.toVector buf
    end handle ex => raise mapProtoExn ex

  fun decodeSetCoverSolution (lim : L.t) (bytes : Word8Vector.vector) : SetCover.solution =
    let
      val plim = protoLimitsOf lim
      val stRef = ref SetCover.Undefined
      val numSubRef = ref 0
      val subsRev = ref ([] : int list)
      val costRef = ref 0.0
      val lbRef = ref 0.0
      val algRef = ref ""
      val uniRef = ref false
      val optRef = ref false
      val cardRef = ref ~1

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Varint, c1) =>
            if f = ii 1 then let val (v, c2) = PW.readVarint c1 in stRef := wireToScStatus v; lp c2 end
            else if f = ii 2 then let val (v, c2) = PW.readSigned64 c1 in numSubRef := toIntSafe ("num_subsets", v); lp c2 end
            else if f = ii 3 then let val (v, c2) = PW.readSigned64 c1 in subsRev := toIntSafe ("subset", v) :: !subsRev; lp c2 end
            else if f = ii 12 then let val (b, c2) = PW.readBool c1 in uniRef := b; lp c2 end
            else if f = ii 13 then let val (b, c2) = PW.readBool c1 in optRef := b; lp c2 end
            else if f = ii 14 then let val (v, c2) = PW.readSigned64 c1 in cardRef := toIntSafe ("cardinality", v); lp c2 end
            else lp (PW.skipField (plim, 1, PW.Varint, c1))
        | SOME (f, PW.Fixed64, c1) =>
            if f = ii 4 then let val (x, c2) = PW.readFloat64 c1 in costRef := x; lp c2 end
            else if f = ii 5 then let val (x, c2) = PW.readFloat64 c1 in lbRef := x; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Fixed64, c1))
        | SOME (f, PW.Bytes, c1) =>
            if f = ii 3 then
              let val (ss, c2) = readPackedSignedInt ("SetCoverSolution.subset", plim, c1)
              in subsRev := List.revAppend (ss, !subsRev); lp c2 end
            else if f = ii 10 then let val (s, c2) = PW.readString plim c1 in algRef := s; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Bytes, c1))
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
      val subs = ListSort.sortUnique Int.compare (!subsRev)
      val maxSub = List.foldl Int.max (~1) subs
      val ns = Int.max (!numSubRef, maxSub + 1)
      val () =
        if ns > #maxSubsets lim then E.fail (E.LimitExceeded, "SetCoverSolution num_subsets exceeds maxSubsets") else ()
      val arr = Array.array (ns, false)
      val () = List.app (fn s => if s >= 0 andalso s < ns then Array.update (arr, s, true) else ()) subs
      val card = if !cardRef >= 0 then !cardRef else List.length subs
    in
      {status = !stRef,
       selected = Array.vector arr,
       selectedSubsets = subs,
       cost = !costRef,
       lowerBound = !lbRef,
       isOptimal = !optRef orelse !stRef = SetCover.Optimal,
       isUnicost = !uniRef,
       cardinality = card,
       algorithmName = !algRef,
       iterations = 0}
    end handle ex => raise mapProtoExn ex

  (* ================================================================ *)
  (* 2. VectorBinPackingProblem, Solution, MultipleDimensionsBinPack  *)
  (* ================================================================ *)

  fun encodeVbpProblem (prob : BinPack.vbp_problem) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
      val () = if String.size (#name prob) > 0 then PW.pushFieldString (buf, ii 1, #name prob) else ()
      val () = pushPackedInf (buf, 2, #resourceCapacity prob)
      val () = Vector.app (fn rn => PW.pushFieldString (buf, ii 3, rn)) (#resourceNames prob)
      val () =
        Vector.app (fn it =>
          let val ib = ByteBuf.new 64
          in
            if String.size (#name it) > 0 then PW.pushFieldString (ib, ii 1, #name it) else ();
            pushPackedInf (ib, 2, #resourceUsage it);
            if #numCopies it <> 0 then pushIntField (ib, 3, #numCopies it) else ();
            if #maxCopiesPerBin it <> 0 then pushIntField (ib, 4, #maxCopiesPerBin it) else ();
            if #numOptionalCopies it <> 0 then pushIntField (ib, 5, #numOptionalCopies it) else ();
            if not (Real.== (#penaltyPerMissingCopy it, 0.0)) then
              PW.pushFieldFloat64 (ib, ii 6, #penaltyPerMissingCopy it)
            else ();
            PW.pushFieldBytes (buf, ii 4, ByteBuf.toVector ib)
          end) (#items prob)
      val () = if #maxBins prob <> 0 then pushIntField (buf, 5, #maxBins prob) else ()
      val () =
        case #costPerBin prob of
          SOME c => PW.pushFieldFloat64 (buf, ii 6, c)
        | NONE => ()
    in ByteBuf.toVector buf end
    handle ex => raise mapProtoExn ex

  fun decodeVbpProblem (lim : L.t) (bytes : Word8Vector.vector) : BinPack.vbp_problem =
    let
      val plim = protoLimitsOf lim
      val nameRef = ref ""
      val capRev = ref ([] : IntInf.int list)
      val rNameRev = ref ([] : string list)
      val itemsRev = ref ([] : BinPack.vbp_item list)
      val maxBinsRef = ref 0
      val costBinRef = ref (NONE : real option)

      fun decodeItem sl : BinPack.vbp_item =
        let
          val iName = ref ""
          val uRev = ref ([] : IntInf.int list)
          val nCop = ref 0
          val mCop = ref 0
          val nOpt = ref 0
          val pen = ref 0.0
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (s, c2) = PW.readString plim c1 in iName := s; lp c2 end
                else if f = ii 2 then
                  let val (us, c2) = readPackedSignedInf (plim, c1)
                  in uRev := List.revAppend (us, !uRev); lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readSigned64 c1
                in
                  if f = ii 2 then uRev := v :: !uRev
                  else if f = ii 3 then nCop := toIntSafe ("Item.num_copies", v)
                  else if f = ii 4 then mCop := toIntSafe ("Item.max_copies_per_bin", v)
                  else if f = ii 5 then nOpt := toIntSafe ("Item.num_optional_copies", v)
                  else ();
                  lp c2
                end
            | SOME (f, PW.Fixed64, c1) =>
                if f = ii 6 then let val (x, c2) = PW.readFloat64 c1 in pen := x; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Fixed64, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in
          {name = !iName,
           resourceUsage = Vector.fromList (List.rev (!uRev)),
           numCopies = !nCop,
           numOptionalCopies = !nOpt,
           maxCopiesPerBin = !mCop,
           penaltyPerMissingCopy = !pen}
        end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Bytes, c1) =>
            if f = ii 1 then let val (s, c2) = PW.readString plim c1 in nameRef := s; lp c2 end
            else if f = ii 2 then
              let val (cs, c2) = readPackedSignedInf (plim, c1)
              in capRev := List.revAppend (cs, !capRev); lp c2 end
            else if f = ii 3 then let val (s, c2) = PW.readString plim c1 in rNameRev := s :: !rNameRev; lp c2 end
            else if f = ii 4 then
              let val (sl, c2) = PW.readBytesSlice plim c1
              in
                if List.length (!itemsRev) >= #maxItems lim then
                  E.fail (E.LimitExceeded, "VBP proto item count exceeds maxItems")
                else (itemsRev := decodeItem sl :: !itemsRev; lp c2)
              end
            else lp (PW.skipField (plim, 1, PW.Bytes, c1))
        | SOME (f, PW.Varint, c1) =>
            let val (v, c2) = PW.readSigned64 c1
            in
              if f = ii 2 then capRev := v :: !capRev
              else if f = ii 5 then maxBinsRef := toIntSafe ("VBP.max_bins", v)
              else ();
              lp c2
            end
        | SOME (f, PW.Fixed64, c1) =>
            if f = ii 6 then let val (x, c2) = PW.readFloat64 c1 in costBinRef := SOME x; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Fixed64, c1))
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
      val prob : BinPack.vbp_problem = {
        name = !nameRef,
        resourceCapacity = Vector.fromList (List.rev (!capRev)),
        resourceNames = Vector.fromList (List.rev (!rNameRev)),
        items = Vector.fromList (List.rev (!itemsRev)),
        maxBins = !maxBinsRef,
        costPerBin = !costBinRef
      }
      val () = BinPack.validateVbpProblem lim prob
    in prob end handle ex => raise mapProtoExn ex

  fun bpStatusToWire st =
    case st of
      BinPack.Unspecified => ii 0
    | BinPack.Optimal => ii 1
    | BinPack.Feasible => ii 2
    | BinPack.Infeasible => ii 3
    | BinPack.Invalid => ii 0

  fun wireToBpStatus v =
    case IntInf.toInt v handle Overflow => 0 of
      1 => BinPack.Optimal
    | 2 => BinPack.Feasible
    | 3 => BinPack.Infeasible
    | _ => BinPack.Unspecified

  fun encodeVbpSolution (sol : BinPack.vbp_solution) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
    in
      if String.size (#solverInfo sol) > 0 then PW.pushFieldString (buf, ii 1, #solverInfo sol) else ();
      Vector.app (fn b =>
        let val bb = ByteBuf.new 32
        in
          pushPackedInt (bb, 1, #itemIndices b);
          pushPackedInt (bb, 2, #itemCopies b);
          PW.pushFieldBytes (buf, ii 2, ByteBuf.toVector bb)
        end) (#bins sol);
      PW.pushFieldVarint (buf, ii 3, bpStatusToWire (#status sol));
      PW.pushFieldFloat64 (buf, ii 4, #objectiveValue sol);
      ByteBuf.toVector buf
    end handle ex => raise mapProtoExn ex

  fun decodeVbpSolution (lim : L.t) (bytes : Word8Vector.vector) : BinPack.vbp_solution =
    let
      val plim = protoLimitsOf lim
      val infoRef = ref ""
      val binsRev = ref ([] : BinPack.vbp_bin list)
      val stRef = ref BinPack.Unspecified
      val objRef = ref 0.0

      fun decodeBin sl : BinPack.vbp_bin =
        let
          val idxsRev = ref ([] : int list)
          val copsRev = ref ([] : int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then
                  let val (xs, c2) = readPackedSignedInt ("VbpBin.item_indices", plim, c1)
                  in idxsRev := List.revAppend (xs, !idxsRev); lp c2 end
                else if f = ii 2 then
                  let val (xs, c2) = readPackedSignedInt ("VbpBin.item_copies", plim, c1)
                  in copsRev := List.revAppend (xs, !copsRev); lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readSigned64 c1
                in
                  if f = ii 1 then idxsRev := toIntSafe ("VbpBin.item_indices", v) :: !idxsRev
                  else if f = ii 2 then copsRev := toIntSafe ("VbpBin.item_copies", v) :: !copsRev
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in
          {itemIndices = Vector.fromList (List.rev (!idxsRev)),
           itemCopies = Vector.fromList (List.rev (!copsRev))}
        end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Bytes, c1) =>
            if f = ii 1 then let val (s, c2) = PW.readString plim c1 in infoRef := s; lp c2 end
            else if f = ii 2 then
              let val (sl, c2) = PW.readBytesSlice plim c1
              in binsRev := decodeBin sl :: !binsRev; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Bytes, c1))
        | SOME (f, PW.Varint, c1) =>
            if f = ii 3 then let val (v, c2) = PW.readVarint c1 in stRef := wireToBpStatus v; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Varint, c1))
        | SOME (f, PW.Fixed64, c1) =>
            if f = ii 4 then let val (x, c2) = PW.readFloat64 c1 in objRef := x; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Fixed64, c1))
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
      val bins = Vector.fromList (List.rev (!binsRev))
    in
      {status = !stRef,
       bins = bins,
       objectiveValue = !objRef,
       numBinsUsed = Vector.length bins,
       missingOptionalCopies = Vector.fromList [],
       arcFlowNodes = 0,
       arcFlowArcs = 0,
       dpStatesExplored = 0,
       solverInfo = !infoRef}
    end handle ex => raise mapProtoExn ex

  fun encodePack2dProblem (prob : BinPack.pack2d_problem) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
      val boxB = ByteBuf.new 16
      val () = pushPackedInf (boxB, 1, Vector.fromList [#binWidth prob, #binHeight prob])
      val () = PW.pushFieldBytes (buf, ii 1, ByteBuf.toVector boxB)
      val () =
        Vector.app (fn it =>
          let
            fun emitOne () =
              let val ib = ByteBuf.new 32
              in
                Vector.app (fn sh =>
                  let val sb = ByteBuf.new 16
                  in
                    pushPackedInf (sb, 1, Vector.fromList [#width sh, #height sh]);
                    PW.pushFieldBytes (ib, ii 1, ByteBuf.toVector sb)
                  end) (#shapes it);
                if #value it <> z0 then pushSigned64 (ib, 2, #value it) else ();
                PW.pushFieldBytes (buf, ii 2, ByteBuf.toVector ib)
              end
            fun rep 0 = () | rep k = (emitOne (); rep (k - 1))
          in rep (#demand it) end) (#items prob)
    in ByteBuf.toVector buf end
    handle ex => raise mapProtoExn ex

  fun decodePack2dProblem (lim : L.t) (bytes : Word8Vector.vector) : BinPack.pack2d_problem =
    let
      val plim = protoLimitsOf lim
      val bwRef = ref z0
      val bhRef = ref z0
      val itemsRev = ref ([] : BinPack.rect_item list)

      fun decodeShape sl : BinPack.rect_shape =
        let
          val dimsRev = ref ([] : IntInf.int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then
                  let val (ds, c2) = readPackedSignedInf (plim, c1)
                  in dimsRev := List.revAppend (ds, !dimsRev); lp c2 end
                else lp (PW.skipField (plim, 3, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                if f = ii 1 then
                  let val (v, c2) = PW.readSigned64 c1 in dimsRev := v :: !dimsRev; lp c2 end
                else lp (PW.skipField (plim, 3, PW.Varint, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 3, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in
          case List.rev (!dimsRev) of
            [w, h] => {width = w, height = h}
          | _ => E.fail (E.CodecError, "MultipleDimensionsBinPackingShape must have 2 dimensions")
        end

      fun decodeItem sl : BinPack.rect_item =
        let
          val shRev = ref ([] : BinPack.rect_shape list)
          val valRef = ref (ii 1)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then
                  let val (ssl, c2) = PW.readBytesSlice plim c1
                  in shRev := decodeShape ssl :: !shRev; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                if f = ii 2 then let val (v, c2) = PW.readSigned64 c1 in valRef := v; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Varint, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in
          {shapes = Vector.fromList (List.rev (!shRev)),
           value = !valRef,
           demand = 1}
        end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Bytes, c1) =>
            if f = ii 1 then
              let
                val (sl, c2) = PW.readBytesSlice plim c1
                val sh = decodeShape sl
              in bwRef := #width sh; bhRef := #height sh; lp c2 end
            else if f = ii 2 then
              let val (sl, c2) = PW.readBytesSlice plim c1
              in
                if List.length (!itemsRev) >= #maxItems lim then
                  E.fail (E.LimitExceeded, "2D bin packing proto items exceed maxItems")
                else (itemsRev := decodeItem sl :: !itemsRev; lp c2)
              end
            else lp (PW.skipField (plim, 1, PW.Bytes, c1))
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
      val prob : BinPack.pack2d_problem = {
        name = "pack2d_proto",
        binWidth = !bwRef,
        binHeight = !bhRef,
        items = Vector.fromList (List.rev (!itemsRev)),
        maxBins = NONE
      }
      val () = BinPack.validatePack2dProblem lim prob
    in prob end handle ex => raise mapProtoExn ex

  (* ================================================================ *)
  (* 3. JsspInputProblem, RcpspProblem, CourseSchedulingModel         *)
  (* ================================================================ *)

  fun encodeJsspProblem (prob : Schedule.jssp_problem) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 512
      val () =
        Vector.app (fn job =>
          let val jb = ByteBuf.new 128
          in
            Vector.app (fn tk =>
              let
                val tb = ByteBuf.new 32
                val alts = #alternatives tk
                val hasCost = Vector.exists (fn a => #cost a <> z0) alts
              in
                pushPackedInt (tb, 1, Vector.map #machine alts);
                pushPackedInf (tb, 2, Vector.map #duration alts);
                if hasCost then pushPackedInf (tb, 3, Vector.map #cost alts) else ();
                PW.pushFieldBytes (jb, ii 1, ByteBuf.toVector tb)
              end) (#tasks job);
            (case #earliestStart job of SOME es => pushInt64Wrapper (jb, 2, es) | NONE => ());
            if #earlyDueDate job <> z0 then pushSigned64 (jb, 3, #earlyDueDate job) else ();
            if #lateDueDate job <> z0 then pushSigned64 (jb, 4, #lateDueDate job) else ();
            if #earlinessCostPerUnit job <> z0 then pushSigned64 (jb, 5, #earlinessCostPerUnit job) else ();
            if #latenessCostPerUnit job <> z0 then pushSigned64 (jb, 6, #latenessCostPerUnit job) else ();
            (case #latestEnd job of SOME le => pushInt64Wrapper (jb, 7, le) | NONE => ());
            if String.size (#name job) > 0 then PW.pushFieldString (jb, ii 16, #name job) else ();
            PW.pushFieldBytes (buf, ii 1, ByteBuf.toVector jb)
          end) (#jobs prob)
      val () =
        Vector.app (fn m =>
          let val mb = ByteBuf.new 32
          in
            (case #transitionTimes m of
               SOME tt =>
                 let val ttb = ByteBuf.new 64
                 in pushPackedInf (ttb, 1, tt); PW.pushFieldBytes (mb, ii 1, ByteBuf.toVector ttb) end
             | NONE => ());
            if String.size (#name m) > 0 then PW.pushFieldString (mb, ii 16, #name m) else ();
            PW.pushFieldBytes (buf, ii 2, ByteBuf.toVector mb)
          end) (#machines prob)
      val () =
        Vector.app (fn p =>
          let val pb = ByteBuf.new 16
          in
            pushIntField (pb, 1, #firstJob p);
            pushIntField (pb, 2, #secondJob p);
            if #minDelay p <> z0 then pushSigned64 (pb, 3, #minDelay p) else ();
            PW.pushFieldBytes (buf, ii 3, ByteBuf.toVector pb)
          end) (#precedences prob)
      val () =
        if #makespanCostPerUnit prob <> z0 then pushSigned64 (buf, 4, #makespanCostPerUnit prob) else ()
      val () =
        case #scalingFactor prob of SOME sf => pushDoubleWrapper (buf, 5, sf) | NONE => ()
      val () = if String.size (#name prob) > 0 then PW.pushFieldString (buf, ii 16, #name prob) else ()
      val () = if #seed prob <> 0 then pushIntField (buf, 24, #seed prob) else ()
    in ByteBuf.toVector buf end
    handle ex => raise mapProtoExn ex

  fun decodeJsspProblem (lim : L.t) (bytes : Word8Vector.vector) : Schedule.jssp_problem =
    let
      val plim = protoLimitsOf lim
      val jobsRev = ref ([] : Schedule.jssp_job list)
      val machsRev = ref ([] : Schedule.jssp_machine list)
      val precsRev = ref ([] : Schedule.jssp_precedence list)
      val mkCostRef = ref z0
      val sfRef = ref (NONE : real option)
      val nameRef = ref ""
      val seedRef = ref 0

      fun decodeTask sl : Schedule.jssp_task =
        let
          val mRev = ref ([] : int list)
          val dRev = ref ([] : IntInf.int list)
          val cRev = ref ([] : IntInf.int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (xs, c2) = readPackedSignedInt ("Task.machine", plim, c1) in mRev := List.revAppend (xs, !mRev); lp c2 end
                else if f = ii 2 then let val (xs, c2) = readPackedSignedInf (plim, c1) in dRev := List.revAppend (xs, !dRev); lp c2 end
                else if f = ii 3 then let val (xs, c2) = readPackedSignedInf (plim, c1) in cRev := List.revAppend (xs, !cRev); lp c2 end
                else lp (PW.skipField (plim, 3, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readSigned64 c1
                in
                  if f = ii 1 then mRev := toIntSafe ("Task.machine", v) :: !mRev
                  else if f = ii 2 then dRev := v :: !dRev
                  else if f = ii 3 then cRev := v :: !cRev
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 3, wt, c1))
          val () = lp (PW.fromSlice plim sl)
          val ms = Vector.fromList (List.rev (!mRev))
          val ds = Vector.fromList (List.rev (!dRev))
          val cs = Vector.fromList (List.rev (!cRev))
          val k = Vector.length ms
          val () =
            if Vector.length ds <> k orelse (Vector.length cs <> 0 andalso Vector.length cs <> k) then
              E.fail (E.CodecError, "Jssp Task machine/duration/cost length mismatch")
            else ()
        in
          {alternatives = Vector.tabulate (k, fn i => {
             machine = Vector.sub (ms, i),
             duration = Vector.sub (ds, i),
             cost = if Vector.length cs = k then Vector.sub (cs, i) else z0
           })}
        end

      fun decodeJob sl : Schedule.jssp_job =
        let
          val tasksRev = ref ([] : Schedule.jssp_task list)
          val esRef = ref (NONE : IntInf.int option)
          val leRef = ref (NONE : IntInf.int option)
          val eddRef = ref z0
          val lddRef = ref z0
          val ecRef = ref z0
          val lcRef = ref z0
          val nmRef = ref ""
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (tsl, c2) = PW.readBytesSlice plim c1 in tasksRev := decodeTask tsl :: !tasksRev; lp c2 end
                else if f = ii 2 then let val (wsl, c2) = PW.readBytesSlice plim c1 in esRef := SOME (decodeInt64Wrapper (plim, 2, wsl)); lp c2 end
                else if f = ii 7 then let val (wsl, c2) = PW.readBytesSlice plim c1 in leRef := SOME (decodeInt64Wrapper (plim, 2, wsl)); lp c2 end
                else if f = ii 16 then let val (s, c2) = PW.readString plim c1 in nmRef := s; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readSigned64 c1
                in
                  if f = ii 3 then eddRef := v
                  else if f = ii 4 then lddRef := v
                  else if f = ii 5 then ecRef := v
                  else if f = ii 6 then lcRef := v
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in
          {name = !nmRef, tasks = Vector.fromList (List.rev (!tasksRev)),
           earliestStart = !esRef, latestEnd = !leRef,
           earlyDueDate = !eddRef, lateDueDate = !lddRef,
           earlinessCostPerUnit = !ecRef, latenessCostPerUnit = !lcRef}
        end

      fun decodeTrans sl : IntInf.int vector =
        let
          val vRev = ref ([] : IntInf.int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (xs, c2) = readPackedSignedInf (plim, c1) in vRev := List.revAppend (xs, !vRev); lp c2 end
                else lp (PW.skipField (plim, 3, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                if f = ii 1 then let val (v, c2) = PW.readSigned64 c1 in vRev := v :: !vRev; lp c2 end
                else lp (PW.skipField (plim, 3, PW.Varint, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 3, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in Vector.fromList (List.rev (!vRev)) end

      fun decodeMach sl : Schedule.jssp_machine =
        let
          val ttRef = ref (NONE : IntInf.int vector option)
          val nmRef = ref ""
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (tsl, c2) = PW.readBytesSlice plim c1 in ttRef := SOME (decodeTrans tsl); lp c2 end
                else if f = ii 16 then let val (s, c2) = PW.readString plim c1 in nmRef := s; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in {name = !nmRef, transitionTimes = !ttRef} end

      fun decodePrec sl : Schedule.jssp_precedence =
        let
          val f1 = ref 0 val f2 = ref 0 val d = ref z0
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readSigned64 c1
                in
                  if f = ii 1 then f1 := toIntSafe ("Prec.first", v)
                  else if f = ii 2 then f2 := toIntSafe ("Prec.second", v)
                  else if f = ii 3 then d := v
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in {firstJob = !f1, secondJob = !f2, minDelay = !d} end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Bytes, c1) =>
            if f = ii 1 then
              let val (sl, c2) = PW.readBytesSlice plim c1
              in
                if List.length (!jobsRev) >= #maxJobs lim then E.fail (E.LimitExceeded, "Jssp proto jobs exceed maxJobs")
                else (jobsRev := decodeJob sl :: !jobsRev; lp c2)
              end
            else if f = ii 2 then let val (sl, c2) = PW.readBytesSlice plim c1 in machsRev := decodeMach sl :: !machsRev; lp c2 end
            else if f = ii 3 then let val (sl, c2) = PW.readBytesSlice plim c1 in precsRev := decodePrec sl :: !precsRev; lp c2 end
            else if f = ii 5 then let val (sl, c2) = PW.readBytesSlice plim c1 in sfRef := SOME (decodeDoubleWrapper (plim, 1, sl)); lp c2 end
            else if f = ii 16 then let val (s, c2) = PW.readString plim c1 in nameRef := s; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Bytes, c1))
        | SOME (f, PW.Varint, c1) =>
            let val (v, c2) = PW.readSigned64 c1
            in
              if f = ii 4 then mkCostRef := v
              else if f = ii 24 then seedRef := toIntSafe ("Jssp.seed", v)
              else ();
              lp c2
            end
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
      val prob : Schedule.jssp_problem = {
        name = !nameRef,
        jobs = Vector.fromList (List.rev (!jobsRev)),
        machines = Vector.fromList (List.rev (!machsRev)),
        precedences = Vector.fromList (List.rev (!precsRev)),
        makespanCostPerUnit = !mkCostRef,
        scalingFactor = !sfRef,
        seed = !seedRef
      }
      val () = Schedule.validateJobShop lim prob
    in prob end handle ex => raise mapProtoExn ex

  fun encodeRcpspProblem (prob : Schedule.rcpsp_problem) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 512
      val () =
        Vector.app (fn r =>
          let val rb = ByteBuf.new 24
          in
            if #maxCapacity r <> 0 then pushIntField (rb, 1, #maxCapacity r) else ();
            if #minCapacity r <> 0 then pushIntField (rb, 2, #minCapacity r) else ();
            if #renewable r then PW.pushFieldBool (rb, ii 3, true) else ();
            if #unitCost r <> 0 then pushIntField (rb, 4, #unitCost r) else ();
            PW.pushFieldBytes (buf, ii 1, ByteBuf.toVector rb)
          end) (#resources prob)
      val () =
        Vector.app (fn tk =>
          let val tb = ByteBuf.new 64
          in
            pushPackedInt (tb, 1, #successors tk);
            Vector.app (fn recp =>
              let val recB = ByteBuf.new 32
              in
                if #duration recp <> 0 then pushIntField (recB, 1, #duration recp) else ();
                pushPackedInt (recB, 2, #demands recp);
                pushPackedInt (recB, 3, #resources recp);
                PW.pushFieldBytes (tb, ii 2, ByteBuf.toVector recB)
              end) (#recipes tk);
            Vector.app (fn perSucc =>
              let val psB = ByteBuf.new 32
              in
                Vector.app (fn perM1 =>
                  let val pmB = ByteBuf.new 16
                  in
                    pushPackedInt (pmB, 1, perM1);
                    PW.pushFieldBytes (psB, ii 1, ByteBuf.toVector pmB)
                  end) perSucc;
                PW.pushFieldBytes (tb, ii 3, ByteBuf.toVector psB)
              end) (#successorDelays tk);
            PW.pushFieldBytes (buf, ii 2, ByteBuf.toVector tb)
          end) (#tasks prob)
      val () = if #isConsumerProducer prob then PW.pushFieldBool (buf, ii 3, true) else ()
      val () = if #isResourceInvestment prob then PW.pushFieldBool (buf, ii 4, true) else ()
      val () = if #isRcpspMax prob then PW.pushFieldBool (buf, ii 5, true) else ()
      val () = if #deadline prob <> 0 then pushIntField (buf, 6, #deadline prob) else ()
      val () = if #horizon prob <> 0 then pushIntField (buf, 7, #horizon prob) else ()
      val () = if #releaseDate prob <> 0 then pushIntField (buf, 8, #releaseDate prob) else ()
      val () = if #tardinessCost prob <> 0 then pushIntField (buf, 9, #tardinessCost prob) else ()
      val () = if #mpmTime prob <> 0 then pushIntField (buf, 10, #mpmTime prob) else ()
      val () = if #seed prob <> z0 then pushSigned64 (buf, 11, #seed prob) else ()
      val () = if String.size (#basedata prob) > 0 then PW.pushFieldString (buf, ii 12, #basedata prob) else ()
      val () = if #dueDate prob <> 0 then pushIntField (buf, 13, #dueDate prob) else ()
      val () = if String.size (#name prob) > 0 then PW.pushFieldString (buf, ii 14, #name prob) else ()
    in ByteBuf.toVector buf end
    handle ex => raise mapProtoExn ex

  fun decodeRcpspProblem (lim : L.t) (bytes : Word8Vector.vector) : Schedule.rcpsp_problem =
    let
      val plim = protoLimitsOf lim
      val resRev = ref ([] : Schedule.rcpsp_resource list)
      val tasksRev = ref ([] : Schedule.rcpsp_task list)
      val isCp = ref false
      val isRip = ref false
      val isMax = ref false
      val dl = ref 0
      val hor = ref 0
      val rel = ref 0
      val tard = ref 0
      val mpm = ref 0
      val seed = ref z0
      val base = ref ""
      val due = ref 0
      val name = ref ""

      fun decodeRes sl : Schedule.rcpsp_resource =
        let
          val mx = ref 0 val mn = ref 0 val ren = ref false val uc = ref 0
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Varint, c1) =>
                if f = ii 3 then let val (b, c2) = PW.readBool c1 in ren := b; lp c2 end
                else
                  let val (v, c2) = PW.readSigned64 c1
                  in
                    if f = ii 1 then mx := toIntSafe ("Res.max", v)
                    else if f = ii 2 then mn := toIntSafe ("Res.min", v)
                    else if f = ii 4 then uc := toIntSafe ("Res.unit_cost", v)
                    else ();
                    lp c2
                  end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in {maxCapacity = !mx, minCapacity = !mn, renewable = !ren, unitCost = !uc} end

      fun decodeRecipe sl : Schedule.rcpsp_recipe =
        let
          val dur = ref 0
          val dRev = ref ([] : int list)
          val rRev = ref ([] : int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 2 then let val (xs, c2) = readPackedSignedInt ("Recipe.demands", plim, c1) in dRev := List.revAppend (xs, !dRev); lp c2 end
                else if f = ii 3 then let val (xs, c2) = readPackedSignedInt ("Recipe.resources", plim, c1) in rRev := List.revAppend (xs, !rRev); lp c2 end
                else lp (PW.skipField (plim, 3, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readSigned64 c1
                in
                  if f = ii 1 then dur := toIntSafe ("Recipe.duration", v)
                  else if f = ii 2 then dRev := toIntSafe ("Recipe.demands", v) :: !dRev
                  else if f = ii 3 then rRev := toIntSafe ("Recipe.resources", v) :: !rRev
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 3, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in
          {duration = !dur,
           demands = Vector.fromList (List.rev (!dRev)),
           resources = Vector.fromList (List.rev (!rRev))}
        end

      fun decodePerRecipeDelays sl : int vector =
        let
          val xsRev = ref ([] : int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (xs, c2) = readPackedSignedInt ("PerRecipeDelays", plim, c1) in xsRev := List.revAppend (xs, !xsRev); lp c2 end
                else lp (PW.skipField (plim, 4, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                if f = ii 1 then let val (v, c2) = PW.readSigned64 c1 in xsRev := toIntSafe ("PerRecipeDelays", v) :: !xsRev; lp c2 end
                else lp (PW.skipField (plim, 4, PW.Varint, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 4, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in Vector.fromList (List.rev (!xsRev)) end

      fun decodePerSuccDelays sl : int vector vector =
        let
          val rowsRev = ref ([] : int vector list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (rsl, c2) = PW.readBytesSlice plim c1 in rowsRev := decodePerRecipeDelays rsl :: !rowsRev; lp c2 end
                else lp (PW.skipField (plim, 3, PW.Bytes, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 3, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in Vector.fromList (List.rev (!rowsRev)) end

      fun decodeTask sl : Schedule.rcpsp_task =
        let
          val sRev = ref ([] : int list)
          val recRev = ref ([] : Schedule.rcpsp_recipe list)
          val delRev = ref ([] : int vector vector list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (xs, c2) = readPackedSignedInt ("Task.successors", plim, c1) in sRev := List.revAppend (xs, !sRev); lp c2 end
                else if f = ii 2 then let val (rsl, c2) = PW.readBytesSlice plim c1 in recRev := decodeRecipe rsl :: !recRev; lp c2 end
                else if f = ii 3 then let val (dsl, c2) = PW.readBytesSlice plim c1 in delRev := decodePerSuccDelays dsl :: !delRev; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                if f = ii 1 then let val (v, c2) = PW.readSigned64 c1 in sRev := toIntSafe ("Task.successors", v) :: !sRev; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Varint, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in
          {successors = Vector.fromList (List.rev (!sRev)),
           recipes = Vector.fromList (List.rev (!recRev)),
           successorDelays = Vector.fromList (List.rev (!delRev))}
        end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Bytes, c1) =>
            if f = ii 1 then let val (sl, c2) = PW.readBytesSlice plim c1 in resRev := decodeRes sl :: !resRev; lp c2 end
            else if f = ii 2 then
              let val (sl, c2) = PW.readBytesSlice plim c1
              in
                if List.length (!tasksRev) >= #maxTasks lim then E.fail (E.LimitExceeded, "RCPSP proto tasks exceed maxTasks")
                else (tasksRev := decodeTask sl :: !tasksRev; lp c2)
              end
            else if f = ii 12 then let val (s, c2) = PW.readString plim c1 in base := s; lp c2 end
            else if f = ii 14 then let val (s, c2) = PW.readString plim c1 in name := s; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Bytes, c1))
        | SOME (f, PW.Varint, c1) =>
            if f = ii 3 then let val (b, c2) = PW.readBool c1 in isCp := b; lp c2 end
            else if f = ii 4 then let val (b, c2) = PW.readBool c1 in isRip := b; lp c2 end
            else if f = ii 5 then let val (b, c2) = PW.readBool c1 in isMax := b; lp c2 end
            else
              let val (v, c2) = PW.readSigned64 c1
              in
                if f = ii 6 then dl := toIntSafe ("Rcpsp.deadline", v)
                else if f = ii 7 then hor := toIntSafe ("Rcpsp.horizon", v)
                else if f = ii 8 then rel := toIntSafe ("Rcpsp.release_date", v)
                else if f = ii 9 then tard := toIntSafe ("Rcpsp.tardiness_cost", v)
                else if f = ii 10 then mpm := toIntSafe ("Rcpsp.mpm_time", v)
                else if f = ii 11 then seed := v
                else if f = ii 13 then due := toIntSafe ("Rcpsp.due_date", v)
                else ();
                lp c2
              end
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
      val prob : Schedule.rcpsp_problem = {
        name = !name,
        resources = Vector.fromList (List.rev (!resRev)),
        tasks = Vector.fromList (List.rev (!tasksRev)),
        isConsumerProducer = !isCp,
        isResourceInvestment = !isRip,
        isRcpspMax = !isMax,
        deadline = !dl,
        horizon = !hor,
        releaseDate = !rel,
        dueDate = !due,
        tardinessCost = !tard,
        mpmTime = !mpm,
        seed = !seed,
        basedata = !base
      }
      val () = Schedule.validateRcpsp lim prob
    in prob end handle ex => raise mapProtoExn ex

  fun encodeCourseModel (prob : Schedule.course_problem) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 512
    in
      if String.size (#displayName prob) > 0 then PW.pushFieldString (buf, ii 1, #displayName prob) else ();
      pushIntField (buf, 2, #daysCount prob);
      pushIntField (buf, 3, #dailyTimeSlotCount prob);
      Vector.app (fn c =>
        let val cb = ByteBuf.new 64
        in
          if String.size (#displayName c) > 0 then PW.pushFieldString (cb, ii 1, #displayName c) else ();
          pushIntField (cb, 2, #meetingsCount c);
          if #maxCapacity c <> 0 then pushIntField (cb, 3, #maxCapacity c) else ();
          if #minCapacity c <> 0 then pushIntField (cb, 4, #minCapacity c) else ();
          pushIntField (cb, 5, #consecutiveSlotsCount c);
          pushPackedInt (cb, 6, #teacherIndices c);
          pushPackedInt (cb, 7, #teacherSectionCounts c);
          pushPackedInt (cb, 8, #roomIndices c);
          PW.pushFieldBytes (buf, ii 4, ByteBuf.toVector cb)
        end) (#courses prob);
      Vector.app (fn t =>
        let val tb = ByteBuf.new 32
        in
          if String.size (#displayName t) > 0 then PW.pushFieldString (tb, ii 1, #displayName t) else ();
          pushPackedInt (tb, 2, #restrictedTimeSlots t);
          PW.pushFieldBytes (buf, ii 5, ByteBuf.toVector tb)
        end) (#teachers prob);
      Vector.app (fn s =>
        let val sb = ByteBuf.new 32
        in
          if String.size (#displayName s) > 0 then PW.pushFieldString (sb, ii 1, #displayName s) else ();
          pushPackedInt (sb, 2, #courseIndices s);
          PW.pushFieldBytes (buf, ii 6, ByteBuf.toVector sb)
        end) (#students prob);
      Vector.app (fn r =>
        let val rb = ByteBuf.new 24
        in
          if String.size (#displayName r) > 0 then PW.pushFieldString (rb, ii 1, #displayName r) else ();
          pushIntField (rb, 2, #capacity r);
          PW.pushFieldBytes (buf, ii 7, ByteBuf.toVector rb)
        end) (#rooms prob);
      ByteBuf.toVector buf
    end handle ex => raise mapProtoExn ex

  fun decodeCourseModel (lim : L.t) (bytes : Word8Vector.vector) : Schedule.course_problem =
    let
      val plim = protoLimitsOf lim
      val nmRef = ref ""
      val daysRef = ref 0
      val slotsRef = ref 0
      val coursesRev = ref ([] : Schedule.course_spec list)
      val teachersRev = ref ([] : Schedule.teacher_spec list)
      val studentsRev = ref ([] : Schedule.student_spec list)
      val roomsRev = ref ([] : Schedule.room_spec list)

      fun decodeCourse sl : Schedule.course_spec =
        let
          val nm = ref "" val mt = ref 0 val mx = ref 0 val mn = ref 0 val cs = ref 1
          val tiRev = ref ([] : int list) val tcRev = ref ([] : int list) val riRev = ref ([] : int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (s, c2) = PW.readString plim c1 in nm := s; lp c2 end
                else if f = ii 6 then let val (xs, c2) = readPackedSignedInt ("Course.teacher_indices", plim, c1) in tiRev := List.revAppend (xs, !tiRev); lp c2 end
                else if f = ii 7 then let val (xs, c2) = readPackedSignedInt ("Course.teacher_section_counts", plim, c1) in tcRev := List.revAppend (xs, !tcRev); lp c2 end
                else if f = ii 8 then let val (xs, c2) = readPackedSignedInt ("Course.room_indices", plim, c1) in riRev := List.revAppend (xs, !riRev); lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                let val (v, c2) = PW.readSigned64 c1
                in
                  if f = ii 2 then mt := toIntSafe ("Course.meetings", v)
                  else if f = ii 3 then mx := toIntSafe ("Course.max_cap", v)
                  else if f = ii 4 then mn := toIntSafe ("Course.min_cap", v)
                  else if f = ii 5 then cs := toIntSafe ("Course.consec", v)
                  else if f = ii 6 then tiRev := toIntSafe ("Course.ti", v) :: !tiRev
                  else if f = ii 7 then tcRev := toIntSafe ("Course.tc", v) :: !tcRev
                  else if f = ii 8 then riRev := toIntSafe ("Course.ri", v) :: !riRev
                  else ();
                  lp c2
                end
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in
          {displayName = !nm, meetingsCount = !mt, maxCapacity = !mx, minCapacity = !mn,
           consecutiveSlotsCount = !cs,
           teacherIndices = Vector.fromList (List.rev (!tiRev)),
           teacherSectionCounts = Vector.fromList (List.rev (!tcRev)),
           roomIndices = Vector.fromList (List.rev (!riRev))}
        end

      fun decodeTeacher sl : Schedule.teacher_spec =
        let
          val nm = ref "" val rsRev = ref ([] : int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (s, c2) = PW.readString plim c1 in nm := s; lp c2 end
                else if f = ii 2 then let val (xs, c2) = readPackedSignedInt ("Teacher.restricted", plim, c1) in rsRev := List.revAppend (xs, !rsRev); lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                if f = ii 2 then let val (v, c2) = PW.readSigned64 c1 in rsRev := toIntSafe ("Teacher.restricted", v) :: !rsRev; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Varint, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in {displayName = !nm, restrictedTimeSlots = Vector.fromList (List.rev (!rsRev))} end

      fun decodeStudent sl : Schedule.student_spec =
        let
          val nm = ref "" val csRev = ref ([] : int list)
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (s, c2) = PW.readString plim c1 in nm := s; lp c2 end
                else if f = ii 2 then let val (xs, c2) = readPackedSignedInt ("Student.courses", plim, c1) in csRev := List.revAppend (xs, !csRev); lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                if f = ii 2 then let val (v, c2) = PW.readSigned64 c1 in csRev := toIntSafe ("Student.courses", v) :: !csRev; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Varint, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in {displayName = !nm, courseIndices = Vector.fromList (List.rev (!csRev))} end

      fun decodeRoom sl : Schedule.room_spec =
        let
          val nm = ref "" val cap = ref 0
          fun lp c =
            case PW.readTag plim c of
              NONE => ()
            | SOME (f, PW.Bytes, c1) =>
                if f = ii 1 then let val (s, c2) = PW.readString plim c1 in nm := s; lp c2 end
                else lp (PW.skipField (plim, 2, PW.Bytes, c1))
            | SOME (f, PW.Varint, c1) =>
                if f = ii 2 then let val (v, c2) = PW.readSigned64 c1 in cap := toIntSafe ("Room.capacity", v); lp c2 end
                else lp (PW.skipField (plim, 2, PW.Varint, c1))
            | SOME (_, wt, c1) => lp (PW.skipField (plim, 2, wt, c1))
          val () = lp (PW.fromSlice plim sl)
        in {displayName = !nm, capacity = !cap} end

      fun lp c =
        case PW.readTag plim c of
          NONE => ()
        | SOME (f, PW.Bytes, c1) =>
            if f = ii 1 then let val (s, c2) = PW.readString plim c1 in nmRef := s; lp c2 end
            else if f = ii 4 then
              let val (sl, c2) = PW.readBytesSlice plim c1
              in
                if List.length (!coursesRev) >= #maxJobs lim then E.fail (E.LimitExceeded, "Course proto courses exceed maxJobs")
                else (coursesRev := decodeCourse sl :: !coursesRev; lp c2)
              end
            else if f = ii 5 then let val (sl, c2) = PW.readBytesSlice plim c1 in teachersRev := decodeTeacher sl :: !teachersRev; lp c2 end
            else if f = ii 6 then let val (sl, c2) = PW.readBytesSlice plim c1 in studentsRev := decodeStudent sl :: !studentsRev; lp c2 end
            else if f = ii 7 then let val (sl, c2) = PW.readBytesSlice plim c1 in roomsRev := decodeRoom sl :: !roomsRev; lp c2 end
            else lp (PW.skipField (plim, 1, PW.Bytes, c1))
        | SOME (f, PW.Varint, c1) =>
            let val (v, c2) = PW.readSigned64 c1
            in
              if f = ii 2 then daysRef := toIntSafe ("Course.days", v)
              else if f = ii 3 then slotsRef := toIntSafe ("Course.slots", v)
              else ();
              lp c2
            end
        | SOME (_, wt, c1) => lp (PW.skipField (plim, 1, wt, c1))
      val () = lp (PW.fromVector plim bytes)
      val prob : Schedule.course_problem = {
        displayName = !nmRef,
        daysCount = !daysRef,
        dailyTimeSlotCount = !slotsRef,
        courses = Vector.fromList (List.rev (!coursesRev)),
        teachers = Vector.fromList (List.rev (!teachersRev)),
        students = Vector.fromList (List.rev (!studentsRev)),
        rooms = Vector.fromList (List.rev (!roomsRev))
      }
      val () = Schedule.validateCourse lim prob
    in prob end handle ex => raise mapProtoExn ex
end
