(* Internal MDX standard function library (~100 functions), MUN/hierarchy
   resolver, set algebra, calendar time intelligence, Stats-backed regressions/
   percentiles, and operator evaluators. *)
structure CubeMdxFns =
struct
  exception EvalFail of string

  (* ---- String & Bracket Helpers ---- *)

  val lowerAscii = CubeUtil.lowerAscii
  val upperAscii = CubeUtil.upperAscii
  val trimAscii = CubeUtil.trimAscii

  fun escapeBrackets (s : string) : string =
    let
      val buf = CharBuf.new (String.size s + 4)
      val n = String.size s
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = #"]" then CharBuf.pushString (buf, "]]")
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in
      loop 0
    end

  fun bracket (s : string) : string = "[" ^ escapeBrackets s ^ "]"

  (* ---- Runtime Types Shared With CubeEval ---- *)

  type hier_key = string * string (* (lower roleName, lower hierName) *)

  structure HierKeyOrd =
  struct
    type ord_key = hier_key
    fun compare ((r1, h1), (r2, h2)) =
      case String.compare (r1, r2) of
        EQUAL => String.compare (h1, h2)
      | ord => ord
  end
  structure HierMap = OrdMapFn (HierKeyOrd)

  type hier_slot = {
    key : hier_key,
    roleName : string,
    dimName : string,
    hierName : string,
    dim : CubeDim.dimension,
    hier : CubeDim.hierarchy,
    defaultId : CubeDim.member_id,
    isTime : bool,
    isAccount : bool
  }

  datatype member_item =
      DimMember of {
        roleName : string,
        hierName : string,
        info : CubeDim.member_info,
        isCalc : bool,
        visChildren : member_item list option
      }
    | MeasMember of {
        info : CubeDim.member_info,
        isCalc : bool
      }

  type mdx_tuple = member_item list
  type mdx_set = mdx_tuple list

  datatype mdx_val =
      ValScalar of CubeVal.cell_val
    | ValMember of member_item
    | ValTuple of mdx_tuple
    | ValSet of mdx_set
    | ValLevel of string * string * CubeDim.level_info
    | ValHierarchy of hier_slot
    | ValDimension of string * CubeDim.dimension

  type calc_member_entry = {
    mun : MdxAst.mun_segment list,
    uniqueName : string,
    name : string,
    dimRole : string,       (* "Measures" or dim roleName *)
    hierName : string,      (* "Measures" or hierName *)
    parentId : CubeDim.member_id option,
    levelDepth : int,
    expr : MdxAst.expr,
    solveOrder : int,
    priority : int,         (* 3 = WithMember, 2 = SchemaCalc/CreateMember *)
    formatString : string option,
    nonEmptyBehavior : string list,
    visible : bool,
    ruleId : int
  }

  type named_set_entry = {
    name : string,
    expr : MdxAst.expr
  }

  type coord_ctx = {
    coords : CubeDim.member_id HierMap.map,
    measName : string,
    visMap : (member_item list) IntMap.map HierMap.map,
    curTuple : mdx_tuple option,
    scriptPass : int,
    activeStack : (string * int) list
  }

  type eval_env = {
    schema : CubeSchema.cube_def,
    slots : hier_slot list,
    slotMap : hier_slot HierMap.map,
    dimSlots : (hier_slot list) StringMap.map,
    measMap : (CubeSchema.measure_def * string) StringMap.map,
    calcMembers : calc_member_entry list,
    namedSets : named_set_entry StringMap.map,
    roleOpt : CubeSecurity.role option,
    dialect : CubeSchema.dialect_mode,
    limits : CubeVal.limits,
    domainOpt : (IntSet.set HierMap.map * StringSet.set option) option,
    axisSets : mdx_set IntMap.map,
    evalExpr : coord_ctx -> MdxAst.expr -> mdx_val,
    evalScalar : coord_ctx -> MdxAst.expr -> CubeVal.cell_val,
    evalCtxCell : coord_ctx -> CubeVal.cell_val
  }

  (* ---- Member / Info Construction Helpers ---- *)

  fun measureToMemberInfo (measName : string, idx : int) : CubeDim.member_info = {
    id = idx,
    dimName = "Measures",
    hierName = "Measures",
    levelName = "MeasuresLevel",
    levelDepth = 0,
    name = measName,
    uniqueName = "[Measures]." ^ bracket measName,
    key = CubeDim.KString measName,
    parent = NONE,
    unaryOp = CubeDim.OpPlus,
    isAll = false,
    isLeaf = true,
    properties = []
  }

  fun memberItemInfo (m : member_item) : CubeDim.member_info =
    case m of
      DimMember {info, ...} => info
    | MeasMember {info, ...} => info

  fun memberItemIsCalc (m : member_item) : bool =
    case m of
      DimMember {isCalc, ...} => isCalc
    | MeasMember {isCalc, ...} => isCalc

  fun memberItemHierKey (m : member_item) : hier_key =
    case m of
      DimMember {roleName, hierName, ...} => (lowerAscii roleName, lowerAscii hierName)
    | MeasMember _ => ("measures", "measures")

  fun memberItemRole (m : member_item) : string =
    case m of
      DimMember {roleName, ...} => roleName
    | MeasMember _ => "Measures"

  fun memberItemHierName (m : member_item) : string =
    case m of
      DimMember {hierName, ...} => hierName
    | MeasMember _ => "Measures"

  fun memberItemSame (a : member_item, b : member_item) : bool =
    case (a, b) of
      (MeasMember {info = ia, ...}, MeasMember {info = ib, ...}) =>
        lowerAscii (#name ia) = lowerAscii (#name ib)
    | (DimMember {roleName = ra, hierName = ha, info = ia, isCalc = ca, ...},
       DimMember {roleName = rb, hierName = hb, info = ib, isCalc = cb, ...}) =>
        lowerAscii ra = lowerAscii rb
        andalso lowerAscii ha = lowerAscii hb
        andalso ca = cb
        andalso (if ca then lowerAscii (#uniqueName ia) = lowerAscii (#uniqueName ib)
                 else #id ia = #id ib)
    | _ => false

  fun tupleSame (t1 : mdx_tuple, t2 : mdx_tuple) : bool =
    let
      fun go ([], []) = true
        | go (x :: xs, y :: ys) = memberItemSame (x, y) andalso go (xs, ys)
        | go _ = false
    in
      go (t1, t2)
    end

  fun tupleCanonicalKey (t : mdx_tuple) : string =
    String.concatWith "|"
      (List.map (fn m =>
        case m of
          MeasMember {info, ...} => "M:" ^ lowerAscii (#name info)
        | DimMember {roleName, hierName, info, isCalc, ...} =>
            lowerAscii roleName ^ "." ^ lowerAscii hierName ^ ":"
            ^ (if isCalc then "C:" ^ lowerAscii (#uniqueName info)
               else Int.toString (#id info))) t)

  fun mkDimMember (slot : hier_slot, info : CubeDim.member_info) : member_item =
    DimMember {
      roleName = #roleName slot,
      hierName = #hierName slot,
      info = info,
      isCalc = false,
      visChildren = NONE
    }

  fun isMemberVisibleInEnv (env : eval_env, slot : hier_slot, id : CubeDim.member_id) : bool =
    let
      val roleOk =
        case #roleOpt env of
          NONE => true
        | SOME r => CubeSecurity.isMemberAllowed (r, #hier slot, id)
      val domOk =
        case #domainOpt env of
          NONE => true
        | SOME (hMap, _) =>
            (case HierMap.find (hMap, #key slot) of
               NONE => true
             | SOME allowedSet =>
                 let
                   val mi = CubeDim.memberById (#hier slot, id)
                 in
                   (* Allow member if itself, or any descendant/ancestor, is in subselect domain *)
                   IntSet.member (allowedSet, id)
                   orelse
                   List.exists (fn a => IntSet.member (allowedSet, a)) (CubeDim.ancestors (#hier slot, id))
                   orelse
                   let
                     val desc = CubeDim.descendants (#hier slot, id, NONE)
                     val len = Vector.length desc
                     fun anyD i =
                       if i >= len then false
                       else if IntSet.member (allowedSet, Vector.sub (desc, i)) then true
                       else anyD (i + 1)
                   in
                     #isAll mi orelse anyD 0
                   end
                 end)
    in
      roleOk andalso domOk
    end

  fun isMeasureVisibleInEnv (env : eval_env, measName : string) : bool =
    let
      val mLow = lowerAscii measName
      val roleOk =
        case #roleOpt env of
          NONE => true
        | SOME r => CubeSecurity.canAccessMeasure (r, measName)
      val domOk =
        case #domainOpt env of
          NONE => true
        | SOME (_, NONE) => true
        | SOME (_, SOME mSet) => StringSet.member (mSet, mLow)
    in
      roleOk andalso domOk
    end

  fun overlayTuple (env : eval_env, ctx : coord_ctx, t : mdx_tuple) : coord_ctx =
    let
      val (c', m', v') =
        List.foldl (fn (item, (cAcc, mAcc, vAcc)) =>
          case item of
            MeasMember {info, ...} => (cAcc, #name info, vAcc)
          | DimMember {roleName, hierName, info, isCalc, visChildren} =>
              let
                val hk = (lowerAscii roleName, lowerAscii hierName)
                val cNext =
                  if isCalc then
                    (* Encode calc member id with negative sentinel ~1000000 - id or calc rule lookup *)
                    HierMap.insert (cAcc, hk, ~1000000 - #id info)
                  else
                    HierMap.insert (cAcc, hk, #id info)
                val vNext =
                  case visChildren of
                    NONE => vAcc
                  | SOME ch =>
                      let
                        val prevIm = Option.getOpt (HierMap.find (vAcc, hk), IntMap.empty)
                      in
                        HierMap.insert (vAcc, hk, IntMap.insert (prevIm, #id info, ch))
                      end
              in
                (cNext, mAcc, vNext)
              end) (#coords ctx, #measName ctx, #visMap ctx) t
    in
      {
        coords = c',
        measName = m',
        visMap = v',
        curTuple = SOME t,
        scriptPass = #scriptPass ctx,
        activeStack = #activeStack ctx
      }
    end

  fun currentIdForSlot (ctx : coord_ctx, slot : hier_slot) : CubeDim.member_id =
    case HierMap.find (#coords ctx, #key slot) of
      SOME id => id
    | NONE => #defaultId slot

  fun currentMemberForSlot (env : eval_env, ctx : coord_ctx, slot : hier_slot) : member_item =
    let val id = currentIdForSlot (ctx, slot)
    in
      if id <= ~1000000 then
        let
          val ruleId = ~1000000 - id
          val cmOpt = List.find (fn (cm : calc_member_entry) => #ruleId cm = ruleId) (#calcMembers env)
        in
          case cmOpt of
            SOME cm =>
              DimMember {
                roleName = #roleName slot,
                hierName = #hierName slot,
                info = {
                  id = ruleId,
                  dimName = #dimName slot,
                  hierName = #hierName slot,
                  levelName = "",
                  levelDepth = #levelDepth cm,
                  name = #name cm,
                  uniqueName = #uniqueName cm,
                  key = CubeDim.KString (#name cm),
                  parent = #parentId cm,
                  unaryOp = CubeDim.OpPlus,
                  isAll = false,
                  isLeaf = true,
                  properties = []
                },
                isCalc = true,
                visChildren = NONE
              }
          | NONE => mkDimMember (slot, CubeDim.memberById (#hier slot, #defaultId slot))
        end
      else
        mkDimMember (slot, CubeDim.memberById (#hier slot, id))
    end

  fun checkSetLimit (limits : CubeVal.limits, n : int) : unit =
    if n > #maxSetSize limits then
      raise EvalFail ("Set size " ^ Int.toString n ^ " exceeds maxSetSize " ^ Int.toString (#maxSetSize limits))
    else ()

  fun dedupTuples (ts : mdx_tuple list) : mdx_tuple list =
    let
      val seen = ref StringSet.empty
      fun go ([], acc) = List.rev acc
        | go (t :: rest, acc) =
            let val k = tupleCanonicalKey t
            in
              if StringSet.member (!seen, k) then go (rest, acc)
              else (seen := StringSet.add (!seen, k); go (rest, t :: acc))
            end
    in
      go (ts, [])
    end

  fun coerceToTuple (v : mdx_val) : mdx_tuple option =
    case v of
      ValMember m => SOME [m]
    | ValTuple t => SOME t
    | ValSet [t] => SOME t
    | _ => NONE

  fun coerceToSet (limits : CubeVal.limits, v : mdx_val) : mdx_set option =
    case v of
      ValSet s => (checkSetLimit (limits, List.length s); SOME s)
    | ValMember m => SOME [[m]]
    | ValTuple t => SOME [t]
    | ValScalar CubeVal.Empty => SOME []
    | _ => NONE

  (* ---- Numeric / Value Coercions & MDX Comparisons ---- *)

  fun cellValFromMemberKey (k : CubeDim.member_key) : CubeVal.cell_val =
    case k of
      CubeDim.KInt n => CubeVal.VInt64 (Int64.fromInt n)
    | CubeDim.KInt64 n => CubeVal.VInt64 n
    | CubeDim.KReal r => CubeVal.VReal r
    | CubeDim.KString s => CubeVal.VString s
    | CubeDim.KDate d => CubeVal.VDate d
    | CubeDim.KBool b => CubeVal.VBool b

  fun coerceToScalar (env : eval_env, ctx : coord_ctx, v : mdx_val) : CubeVal.cell_val =
    case v of
      ValScalar cv => cv
    | ValMember m => (#evalCtxCell env) (overlayTuple (env, ctx, [m]))
    | ValTuple t => (#evalCtxCell env) (overlayTuple (env, ctx, t))
    | ValSet _ => CubeVal.VError (CubeVal.TypeError "Cannot use set in scalar expression")
    | ValLevel _ => CubeVal.VError (CubeVal.TypeError "Cannot use level in scalar expression")
    | ValHierarchy _ => CubeVal.VError (CubeVal.TypeError "Cannot use hierarchy in scalar expression")
    | ValDimension _ => CubeVal.VError (CubeVal.TypeError "Cannot use dimension in scalar expression")

  fun mdxNumericCompare (a : CubeVal.cell_val, b : CubeVal.cell_val) : order option =
    case (a, b) of
      (CubeVal.VInt64 x, CubeVal.VInt64 y) => SOME (Int64.compare (x, y))
    | (CubeVal.VRational x, CubeVal.VRational y) => SOME (Rational.compare (x, y))
    | (CubeVal.VInt64 x, CubeVal.VRational y) =>
        SOME (Rational.compare (Rational.fromIntInf (Int64.toLarge x), y))
    | (CubeVal.VRational x, CubeVal.VInt64 y) =>
        SOME (Rational.compare (x, Rational.fromIntInf (Int64.toLarge y)))
    | (CubeVal.VReal x, CubeVal.VReal y) =>
        if Real.isNan x orelse Real.isNan y then NONE
        else SOME (Real.compare (x, y))
    | _ =>
        (case (CubeVal.toRealOpt a, CubeVal.toRealOpt b) of
           (SOME ra, SOME rb) =>
             if Real.isNan ra orelse Real.isNan rb then NONE
             else SOME (Real.compare (ra, rb))
         | _ => NONE)

  fun mdxCompareVals (a : CubeVal.cell_val, b : CubeVal.cell_val) : order option =
    case (a, b) of
      (CubeVal.VError _, _) => NONE
    | (_, CubeVal.VError _) => NONE
    | (CubeVal.Empty, CubeVal.Empty) => SOME EQUAL
    | (CubeVal.Empty, _) =>
        if CubeVal.isNumeric b then mdxNumericCompare (CubeVal.VInt64 (0 : Int64.int), b)
        else if case b of CubeVal.VString "" => true | _ => false then SOME EQUAL
        else SOME LESS
    | (_, CubeVal.Empty) =>
        if CubeVal.isNumeric a then mdxNumericCompare (a, CubeVal.VInt64 (0 : Int64.int))
        else if case a of CubeVal.VString "" => true | _ => false then SOME EQUAL
        else SOME GREATER
    | (CubeVal.VBool x, CubeVal.VBool y) =>
        SOME (case (x, y) of (false, true) => LESS | (true, false) => GREATER | _ => EQUAL)
    | (CubeVal.VString x, CubeVal.VString y) => SOME (String.compare (x, y))
    | (CubeVal.VDate x, CubeVal.VDate y) => SOME (CivilDate.compare (x, y))
    | _ => mdxNumericCompare (a, b)

  fun cellToBool (v : CubeVal.cell_val) : bool =
    case v of
      CubeVal.Empty => false
    | CubeVal.VError _ => false
    | CubeVal.VBool b => b
    | CubeVal.VInt64 i => i <> (0 : Int64.int)
    | CubeVal.VRational q => not (Rational.isZero q)
    | CubeVal.VReal r => not (Real.isNan r) andalso not (Real.== (r, 0.0))
    | CubeVal.VString s => s <> ""
    | CubeVal.VDate _ => true

  (* ---- MUN Resolution ---- *)

  fun munSegsTextList (segs : MdxAst.mun_segment list) : string list =
    List.map (fn MdxAst.SegName s => s
               | MdxAst.SegKey ks => "&" ^ String.concatWith "&" (List.map bracket ks)) segs

  fun findCalcMemberByMun (env : eval_env, segs : MdxAst.mun_segment list) : calc_member_entry option =
    let
      val canStr = lowerAscii (MdxAst.munToString segs)
      val segNames = List.mapPartial (fn MdxAst.SegName s => SOME (lowerAscii s) | _ => NONE) segs
    in
      List.find (fn (cm : calc_member_entry) =>
        lowerAscii (#uniqueName cm) = canStr
        orelse
        (case segNames of
           [s1] => lowerAscii (#name cm) = s1
         | [s1, s2] => lowerAscii (#dimRole cm) = s1 andalso lowerAscii (#name cm) = s2
         | [s1, s2, s3] =>
             lowerAscii (#dimRole cm) = s1 andalso lowerAscii (#hierName cm) = s2 andalso lowerAscii (#name cm) = s3
         | _ => false)) (#calcMembers env)
    end

  fun calcEntryToMember (env : eval_env, cm : calc_member_entry) : member_item =
    let
      val rLow = lowerAscii (#dimRole cm)
      val hLow = lowerAscii (#hierName cm)
    in
      if rLow = "measures" then
        MeasMember {
          info = {
            id = #ruleId cm,
            dimName = "Measures",
            hierName = "Measures",
            levelName = "MeasuresLevel",
            levelDepth = 0,
            name = #name cm,
            uniqueName = #uniqueName cm,
            key = CubeDim.KString (#name cm),
            parent = NONE,
            unaryOp = CubeDim.OpPlus,
            isAll = false,
            isLeaf = true,
            properties = []
          },
          isCalc = true
        }
      else
        DimMember {
          roleName = #dimRole cm,
          hierName = #hierName cm,
          info = {
            id = #ruleId cm,
            dimName = #dimRole cm,
            hierName = #hierName cm,
            levelName =
              (case HierMap.find (#slotMap env, (rLow, hLow)) of
                 SOME sl =>
                   let val lvls = CubeDim.levels (#hier sl)
                   in
                     case List.find (fn l => #depth l = #levelDepth cm) lvls of
                       SOME l => #name l
                     | NONE => ""
                   end
               | NONE => ""),
            levelDepth = #levelDepth cm,
            name = #name cm,
            uniqueName = #uniqueName cm,
            key = CubeDim.KString (#name cm),
            parent = #parentId cm,
            unaryOp = CubeDim.OpPlus,
            isAll = false,
            isLeaf = true,
            properties = []
          },
          isCalc = true,
          visChildren = NONE
        }
    end

  fun resolveKeySegInHier (h : CubeDim.hierarchy, depthOpt : int option, ks : string list)
      : CubeDim.member_info option =
    let
      fun trySingle (kStr : string) : CubeDim.member_info option =
        let
          val kl = lowerAscii kStr
          val smlNum = String.translate (fn #"-" => "~" | c => String.str c) kStr
          fun tryDate () =
            let val dOpt = SOME (CalendarFormat.fromIsoDate kStr) handle CivilDate.CalendarError _ => NONE
            in case dOpt of SOME d => CubeDim.memberByKey (h, depthOpt, CubeDim.KDate d) | NONE => NONE end
        in
          case CubeDim.memberByKey (h, depthOpt, CubeDim.KString kStr) of
            SOME m => SOME m
          | NONE =>
              (case (Int.fromString smlNum handle General.Overflow => NONE) of
                 SOME n =>
                   (case CubeDim.memberByKey (h, depthOpt, CubeDim.KInt n) of
                      SOME m => SOME m
                    | NONE =>
                        (case CubeDim.memberByKey (h, depthOpt, CubeDim.KInt64 (Int64.fromInt n)) of
                           SOME m => SOME m
                         | NONE => tryDate ()))
               | NONE =>
                   (case (Int64.fromString smlNum handle General.Overflow => NONE) of
                      SOME n64 =>
                        (case CubeDim.memberByKey (h, depthOpt, CubeDim.KInt64 n64) of
                           SOME m => SOME m
                         | NONE => tryDate ())
                    | NONE =>
                        if kl = "true" then CubeDim.memberByKey (h, depthOpt, CubeDim.KBool true)
                        else if kl = "false" then CubeDim.memberByKey (h, depthOpt, CubeDim.KBool false)
                        else tryDate ()))
        end
    in
      case ks of
        [] => NONE
      | [one] => trySingle one
      | _ =>
          (case trySingle (String.concatWith "|" ks) of
             SOME m => SOME m
           | NONE =>
               (case trySingle (List.last ks) of
                  SOME m => SOME m
                | NONE => trySingle (String.concatWith "," ks)))
    end

  fun isRoleMemberAllowed (env : eval_env, slot : hier_slot, id : CubeDim.member_id) : bool =
    case #roleOpt env of
      NONE => true
    | SOME r => CubeSecurity.isMemberAllowed (r, #hier slot, id)

  fun wrapResolvedDimMember (env : eval_env, slot : hier_slot, mi : CubeDim.member_info) : mdx_val =
    if isRoleMemberAllowed (env, slot, #id mi) then
      ValMember (mkDimMember (slot, mi))
    else
      ValScalar (CubeVal.VError CubeVal.SecurityDenied)

  fun resolveInHierSlot (env : eval_env, slot : hier_slot, tailSegs : MdxAst.mun_segment list,
                         fullSegs : MdxAst.mun_segment list) : mdx_val option =
    let
      val h = #hier slot
      val munStr = MdxAst.munToString fullSegs
      fun findLvl (lvlName : string) : CubeDim.level_info option =
        let val nl = lowerAscii lvlName
        in List.find (fn (l : CubeDim.level_info) => lowerAscii (#name l) = nl) (CubeDim.levels h) end
    in
      case tailSegs of
        [] => SOME (ValHierarchy slot)
      | [MdxAst.SegName nm] =>
          (* Could be calc member, level name, or member name *)
          (case findCalcMemberByMun (env, fullSegs) of
             SOME cm => SOME (ValMember (calcEntryToMember (env, cm)))
           | NONE =>
               (case CubeDim.memberByUniqueName (h, munStr) of
                  SOME mi => SOME (wrapResolvedDimMember (env, slot, mi))
                | NONE =>
                    (case findLvl nm of
                       SOME li => SOME (ValLevel (#roleName slot, #hierName slot, li))
                     | NONE => NONE)))
      | [MdxAst.SegKey ks] =>
          (case CubeDim.memberByUniqueName (h, munStr) of
             SOME mi => SOME (wrapResolvedDimMember (env, slot, mi))
           | NONE =>
               Option.map (fn mi => wrapResolvedDimMember (env, slot, mi))
                 (resolveKeySegInHier (h, NONE, ks)))
      | [MdxAst.SegName lvlNm, MdxAst.SegKey ks] =>
          (case CubeDim.memberByUniqueName (h, munStr) of
             SOME mi => SOME (wrapResolvedDimMember (env, slot, mi))
           | NONE =>
               let val dOpt = Option.map #depth (findLvl lvlNm)
               in
                 Option.map (fn mi => wrapResolvedDimMember (env, slot, mi))
                   (resolveKeySegInHier (h, dOpt, ks))
               end)
      | _ =>
          (case findCalcMemberByMun (env, fullSegs) of
             SOME cm => SOME (ValMember (calcEntryToMember (env, cm)))
           | NONE =>
               (case CubeDim.memberByUniqueName (h, munStr) of
                  SOME mi => SOME (wrapResolvedDimMember (env, slot, mi))
                | NONE => NONE))
    end

  fun resolveMun (env : eval_env, ctx : coord_ctx, segs : MdxAst.mun_segment list) : mdx_val =
    let
      val _ = ctx
      fun resolveMeasures () : mdx_val option =
        case segs of
          [MdxAst.SegName s1] =>
            if lowerAscii s1 = "measures" then
              let
                val dummySlot : hier_slot = {
                  key = ("measures", "measures"),
                  roleName = "Measures",
                  dimName = "Measures",
                  hierName = "Measures",
                  dim = case #slots env of s :: _ => #dim s | [] => raise EvalFail "No dimensions in cube",
                  hier = case #slots env of s :: _ => #hier s | [] => raise EvalFail "No dimensions in cube",
                  defaultId = 0,
                  isTime = false,
                  isAccount = false
                }
              in
                SOME (ValHierarchy dummySlot)
              end
            else NONE
        | [MdxAst.SegName s1, MdxAst.SegName mName] =>
            if lowerAscii s1 <> "measures" then NONE
            else
              let val mLow = lowerAscii mName
              in
                (* Check calculated measures first *)
                case findCalcMemberByMun (env, segs) of
                  SOME cm =>
                    if #priority cm < 3 andalso not (isMeasureVisibleInEnv (env, #name cm)) then
                      SOME (ValScalar (CubeVal.VError CubeVal.SecurityDenied))
                    else
                      SOME (ValMember (calcEntryToMember (env, cm)))
                | NONE =>
                    (case StringMap.find (#measMap env, mLow) of
                       SOME (md, _) =>
                         if isMeasureVisibleInEnv (env, #name md) then
                           SOME (ValMember (MeasMember {info = measureToMemberInfo (#name md, 0), isCalc = false}))
                         else
                           SOME (ValScalar (CubeVal.VError CubeVal.SecurityDenied))
                     | NONE => NONE)
              end
        | [MdxAst.SegName s1, MdxAst.SegName s2, MdxAst.SegName mName] =>
            if lowerAscii s1 = "measures" andalso lowerAscii s2 = "measureslevel" then
              resolveMunSegs2 (MdxAst.SegName s1, MdxAst.SegName mName)
            else NONE
        | _ => NONE

      and resolveMunSegs2 (a, b) =
        case resolveMun (env, ctx, [a, b]) of
          v => SOME v

      fun tryNamedSet () : mdx_val option =
        case segs of
          [MdxAst.SegName nm] =>
            (case StringMap.find (#namedSets env, lowerAscii nm) of
               SOME ns => SOME (ValSet (coerceSetOrRaise (env, ctx, (#evalExpr env) ctx (#expr ns))))
             | NONE => NONE)
        | _ => NONE

      fun tryDimension () : mdx_val option =
        case segs of
          [] => NONE
        | MdxAst.SegName s1 :: rest =>
            let val rLow = lowerAscii s1
            in
              case StringMap.find (#dimSlots env, rLow) of
                NONE => NONE
              | SOME sls =>
                  (case rest of
                     [] =>
                       (case sls of
                          s :: _ => SOME (ValDimension (#roleName s, #dim s))
                        | [] => NONE)
                   | MdxAst.SegName s2 :: rest2 =>
                       let val hLow = lowerAscii s2
                       in
                         case List.find (fn (s : hier_slot) => lowerAscii (#hierName s) = hLow) sls of
                           SOME sl =>
                             (case resolveInHierSlot (env, sl, rest2, segs) of
                                SOME v => SOME v
                              | NONE =>
                                  (* When dimName = hierName, s2 might be level/member name directly *)
                                  case sls of
                                    defSl :: _ => resolveInHierSlot (env, defSl, rest, segs)
                                  | [] => NONE)
                         | NONE =>
                             (case sls of
                                defSl :: _ => resolveInHierSlot (env, defSl, rest, segs)
                              | [] => NONE)
                       end
                   | _ =>
                       (case sls of
                          defSl :: _ => resolveInHierSlot (env, defSl, rest, segs)
                        | [] => NONE))
            end
        | MdxAst.SegKey _ :: _ => NONE

      fun tryUnqualified () : mdx_val option =
        case findCalcMemberByMun (env, segs) of
          SOME cm =>
            if lowerAscii (#dimRole cm) = "measures"
               andalso #priority cm < 3
               andalso not (isMeasureVisibleInEnv (env, #name cm))
            then SOME (ValScalar (CubeVal.VError CubeVal.SecurityDenied))
            else SOME (ValMember (calcEntryToMember (env, cm)))
        | NONE =>
            let
              val munStr = MdxAst.munToString segs
              fun trySlots [] = NONE
                | trySlots ((sl : hier_slot) :: rest) =
                    (case CubeDim.memberByUniqueName (#hier sl, munStr) of
                       SOME mi => SOME (wrapResolvedDimMember (env, sl, mi))
                     | NONE =>
                         (case segs of
                            [MdxAst.SegName nm] =>
                              let val nl = lowerAscii nm
                              in
                                if lowerAscii (#hierName sl) = nl then SOME (ValHierarchy sl)
                                else
                                  (case List.find (fn l => lowerAscii (#name l) = nl) (CubeDim.levels (#hier sl)) of
                                     SOME li => SOME (ValLevel (#roleName sl, #hierName sl, li))
                                   | NONE => trySlots rest)
                              end
                          | [MdxAst.SegName lvlNm, MdxAst.SegName mNm] =>
                              let
                                val lLow = lowerAscii lvlNm
                                val lvls = CubeDim.levels (#hier sl)
                              in
                                case List.find (fn l => lowerAscii (#name l) = lLow) lvls of
                                  SOME _ =>
                                    (case CubeDim.memberByUniqueName (#hier sl, munStr) of
                                       SOME mi => SOME (wrapResolvedDimMember (env, sl, mi))
                                     | NONE => trySlots rest)
                                | NONE => trySlots rest
                              end
                          | _ => trySlots rest))
            in
              case trySlots (#slots env) of
                SOME v => SOME v
              | NONE =>
                  (* Also check unqualified measure name if single segment *)
                  (case segs of
                     [MdxAst.SegName nm] =>
                       (case StringMap.find (#measMap env, lowerAscii nm) of
                          SOME (md, _) =>
                            if isMeasureVisibleInEnv (env, #name md) then
                              SOME (ValMember (MeasMember {info = measureToMemberInfo (#name md, 0), isCalc = false}))
                            else SOME (ValScalar (CubeVal.VError CubeVal.SecurityDenied))
                        | NONE => NONE)
                   | _ => NONE)
            end
    in
      case tryNamedSet () of
        SOME v => v
      | NONE =>
          (case resolveMeasures () of
             SOME v => v
           | NONE =>
               (case tryDimension () of
                  SOME v => v
                | NONE =>
                    (case tryUnqualified () of
                       SOME v => v
                     | NONE => raise EvalFail ("Unknown MDX identifier: " ^ MdxAst.munToString segs))))
    end

  and coerceSetOrRaise (env : eval_env, _ : coord_ctx, v : mdx_val) : mdx_set =
    case coerceToSet (#limits env, v) of
      SOME s => s
    | NONE => raise EvalFail "Expected MDX set expression"

  (* ---- Hierarchy & Member Helpers ---- *)

  fun getSlot (env : eval_env, roleName : string, hierName : string) : hier_slot =
    case HierMap.find (#slotMap env, (lowerAscii roleName, lowerAscii hierName)) of
      SOME sl => sl
    | NONE => raise EvalFail ("Hierarchy [" ^ roleName ^ "].[" ^ hierName ^ "] not found")

  fun defaultSlotForDim (env : eval_env, roleName : string) : hier_slot =
    case StringMap.find (#dimSlots env, lowerAscii roleName) of
      SOME (sl :: _) => sl
    | _ => raise EvalFail ("Dimension [" ^ roleName ^ "] not found")

  fun allMeasureMembers (env : eval_env, includeCalc : bool) : member_item list =
    let
      val baseMs =
        List.foldr (fn ((mg : CubeSchema.measure_group), acc) =>
          List.foldr (fn ((md : CubeSchema.measure_def), a2) =>
            if #visible md andalso isMeasureVisibleInEnv (env, #name md) then
              MeasMember {info = measureToMemberInfo (#name md, 0), isCalc = false} :: a2
            else a2) acc (#measures mg)) [] (#measureGroups (#schema env))
      val calcMs =
        if not includeCalc then []
        else
          List.mapPartial (fn (cm : calc_member_entry) =>
            if lowerAscii (#dimRole cm) = "measures" andalso #visible cm
               andalso (#priority cm >= 3 orelse isMeasureVisibleInEnv (env, #name cm)) then
              SOME (calcEntryToMember (env, cm))
            else NONE) (#calcMembers env)
    in
      baseMs @ calcMs
    end

  fun allHierMembers (env : eval_env, slot : hier_slot, includeCalc : bool) : member_item list =
    let
      val h = #hier slot
      val baseVec = CubeDim.allMembers h
      val baseList =
        Vector.foldr (fn (mi, acc) =>
          if isMemberVisibleInEnv (env, slot, #id mi) then
            mkDimMember (slot, mi) :: acc
          else acc) [] baseVec
      val calcList =
        if not includeCalc then []
        else
          let val (rLow, hLow) = #key slot
          in
            List.mapPartial (fn (cm : calc_member_entry) =>
              if lowerAscii (#dimRole cm) = rLow andalso lowerAscii (#hierName cm) = hLow andalso #visible cm then
                SOME (calcEntryToMember (env, cm))
              else NONE) (#calcMembers env)
          end
    in
      baseList @ calcList
    end

  fun levelMembersList (env : eval_env, slot : hier_slot, depth : int, includeCalc : bool) : member_item list =
    let
      val h = #hier slot
      val vec = CubeDim.levelMembers (h, depth)
      val baseList =
        Vector.foldr (fn (mi, acc) =>
          if isMemberVisibleInEnv (env, slot, #id mi) then
            mkDimMember (slot, mi) :: acc
          else acc) [] vec
      val calcList =
        if not includeCalc then []
        else
          let val (rLow, hLow) = #key slot
          in
            List.mapPartial (fn (cm : calc_member_entry) =>
              if lowerAscii (#dimRole cm) = rLow andalso lowerAscii (#hierName cm) = hLow
                 andalso #levelDepth cm = depth andalso #visible cm then
                SOME (calcEntryToMember (env, cm))
              else NONE) (#calcMembers env)
          end
    in
      baseList @ calcList
    end

  fun memberChildren (env : eval_env, m : member_item) : member_item list =
    case m of
      MeasMember _ => []
    | DimMember {roleName, hierName, info, isCalc, ...} =>
        if isCalc then []
        else
          let
            val slot = getSlot (env, roleName, hierName)
            val h = #hier slot
            val ch = CubeDim.children (h, #id info)
          in
            Vector.foldr (fn (cid, acc) =>
              if isMemberVisibleInEnv (env, slot, cid) then
                mkDimMember (slot, CubeDim.memberById (h, cid)) :: acc
              else acc) [] ch
          end

  fun memberParent (env : eval_env, m : member_item) : member_item option =
    case m of
      MeasMember _ => NONE
    | DimMember {roleName, hierName, info, isCalc, ...} =>
        if isCalc then
          (case #parent info of
             NONE => NONE
           | SOME pid =>
               let val slot = getSlot (env, roleName, hierName)
               in
                 if isRoleMemberAllowed (env, slot, pid) then
                   SOME (mkDimMember (slot, CubeDim.memberById (#hier slot, pid)))
                 else NONE
               end)
        else
          let
            val slot = getSlot (env, roleName, hierName)
            val h = #hier slot
          in
            case CubeDim.parent (h, #id info) of
              NONE => NONE
            | SOME pid =>
                if isRoleMemberAllowed (env, slot, pid) then
                  SOME (mkDimMember (slot, CubeDim.memberById (h, pid)))
                else NONE
          end

  fun memberSiblings (env : eval_env, m : member_item) : member_item list =
    case m of
      MeasMember _ => allMeasureMembers (env, false)
    | DimMember {roleName, hierName, info, isCalc, ...} =>
        if isCalc then [m]
        else
          let
            val slot = getSlot (env, roleName, hierName)
            val h = #hier slot
            val sibs = CubeDim.siblings (h, #id info)
          in
            Vector.foldr (fn (sid, acc) =>
              if isMemberVisibleInEnv (env, slot, sid) then
                mkDimMember (slot, CubeDim.memberById (h, sid)) :: acc
              else acc) [] sibs
          end

  fun memberLag (env : eval_env, m : member_item, offset : int) : member_item option =
    case m of
      MeasMember _ => NONE
    | DimMember {roleName, hierName, info, isCalc, ...} =>
        if isCalc then NONE
        else
          let
            val slot = getSlot (env, roleName, hierName)
            val h = #hier slot
          in
            case CubeDim.lag (h, #id info, offset) of
              NONE => NONE
            | SOME tid =>
                if isRoleMemberAllowed (env, slot, tid) then
                  SOME (mkDimMember (slot, CubeDim.memberById (h, tid)))
                else NONE
          end

  (* ---- CrossJoin With Dialect Auto-Exists Pruning ---- *)

  fun tupleAutoExistsValid (env : eval_env, t : mdx_tuple) : bool =
    case #dialect env of
      CubeSchema.DialectMondrian3 => true
    | CubeSchema.DialectSsas =>
        let
          (* Group DimMembers by lowerAscii roleName *)
          val grouped =
            List.foldl (fn (item, mp) =>
              case item of
                MeasMember _ => mp
              | DimMember {roleName, hierName, info, isCalc, ...} =>
                  if isCalc then mp
                  else
                    let
                      val rl = lowerAscii roleName
                      val prev = Option.getOpt (StringMap.find (mp, rl), [])
                    in
                      StringMap.insert (mp, rl, (hierName, #id info) :: prev)
                    end) StringMap.empty t
        in
          StringMap.foldli (fn (rLow, pairs, ok) =>
            if not ok then false
            else
              case pairs of
                [] => true
              | [_] => true
              | _ =>
                  let val sl = defaultSlotForDim (env, rLow)
                  in CubeDim.autoExistsValid (#dim sl, pairs) end) true grouped
        end

  fun crossJoinSets (env : eval_env, s1 : mdx_set, s2 : mdx_set) : mdx_set =
    if List.null s1 orelse List.null s2 then []
    else
      let
        val n1 = List.length s1
        val n2 = List.length s2
        val prodInf = IntInf.* (IntInf.fromInt n1, IntInf.fromInt n2)
        val maxLimit = #maxSetSize (#limits env)
        val maxS = IntInf.fromInt maxLimit
        fun setsShareDimRole () : bool =
          let
            val r1 =
              List.foldl (fn (t, st) =>
                List.foldl (fn (DimMember {roleName, isCalc = false, ...}, s) =>
                                 StringSet.add (s, lowerAscii roleName)
                             | (_, s) => s) st t) StringSet.empty s1
          in
            List.exists (fn t =>
              List.exists (fn DimMember {roleName, isCalc = false, ...} =>
                                StringSet.member (r1, lowerAscii roleName)
                            | _ => false) t) s2
          end
        val () =
          if IntInf.> (prodInf, maxS) then
            if #dialect env = CubeSchema.DialectMondrian3 orelse not (setsShareDimRole ()) then
              raise EvalFail ("CrossJoin size " ^ IntInf.toString prodInf ^ " exceeds maxSetSize")
            else ()
          else ()
        val maxStepsInf = IntInf.max (IntInf.* (maxS, IntInf.fromInt 16), IntInf.fromInt 500000)
        val acc = ref ([] : mdx_set)
        val cnt = ref 0
        val steps = ref (IntInf.fromInt 0)
        val () =
          List.app (fn t1 =>
            List.app (fn t2 =>
              let
                val st = IntInf.+ (!steps, IntInf.fromInt 1)
                val () = steps := st
                val () =
                  if IntInf.> (st, maxStepsInf) then
                    raise EvalFail ("CrossJoin candidate work exceeded maxSetSize budget")
                  else ()
                val t = t1 @ t2
              in
                if tupleAutoExistsValid (env, t) then
                  (cnt := !cnt + 1;
                   if !cnt > maxLimit then
                     raise EvalFail ("CrossJoin result exceeds maxSetSize " ^ Int.toString maxLimit)
                   else
                     acc := t :: (!acc))
                else ()
              end) s2) s1
      in
        List.rev (!acc)
      end

  (* ---- VisualTotals Annotation Helper ---- *)

  fun applyVisualTotals (env : eval_env, s : mdx_set, patOpt : string option) : mdx_set =
    let
      fun formatName (nm : string) : string =
        case patOpt of
          NONE => nm
        | SOME pat =>
            let
              val len = String.size pat
              val buf = CharBuf.new (len + String.size nm)
              fun loop i =
                if i >= len then CharBuf.toString buf
                else
                  let val c = String.sub (pat, i)
                  in
                    if c = #"*" then CharBuf.pushString (buf, nm)
                    else CharBuf.pushChar (buf, c);
                    loop (i + 1)
                  end
            in
              loop 0
            end

      val presentRef = ref (HierMap.empty : IntSet.set HierMap.map)
      val infoMapRef = ref (HierMap.empty : (string * string * CubeDim.member_info) IntMap.map HierMap.map)
      val () =
        List.app (fn t =>
          case t of
            [DimMember {roleName, hierName, info, isCalc = false, ...}] =>
              let
                val hk = (lowerAscii roleName, lowerAscii hierName)
                val id = #id info
                val prevS = Option.getOpt (HierMap.find (!presentRef, hk), IntSet.empty)
                val prevI = Option.getOpt (HierMap.find (!infoMapRef, hk), IntMap.empty)
              in
                if IntSet.member (prevS, id) then ()
                else
                  (presentRef := HierMap.insert (!presentRef, hk, IntSet.add (prevS, id));
                   infoMapRef := HierMap.insert (!infoMapRef, hk, IntMap.insert (prevI, id, (roleName, hierName, info))))
              end
          | _ => ()) s

      val visItemMapRef = ref (HierMap.empty : member_item IntMap.map HierMap.map)
      val () =
        HierMap.appi (fn (hk, presentSet) =>
          let
            val infoIm = Option.getOpt (HierMap.find (!infoMapRef, hk), IntMap.empty)
            val itemsList = IntMap.foldri (fn (id, triple, acc) => (id, triple) :: acc) [] infoIm
            val byDepthDesc =
              ListSort.sort (fn ((id1, (_, _, i1)), (id2, (_, _, i2))) =>
                case Int.compare (#levelDepth i2, #levelDepth i1) of
                  EQUAL => Int.compare (id1, id2)
                | ord => ord) itemsList
            val directChildrenRef = ref (IntMap.empty : int list IntMap.map)
            val () =
              List.app (fn (id, (roleName, hierName, _)) =>
                let
                  val slot = getSlot (env, roleName, hierName)
                  val h = #hier slot
                  val ancs = CubeDim.ancestors (h, id)
                  fun findNearest [] = NONE
                    | findNearest (a :: rest) =
                        if a <> id andalso IntSet.member (presentSet, a) then SOME a
                        else findNearest rest
                in
                  case findNearest ancs of
                    NONE => ()
                  | SOME pid =>
                      let val prev = Option.getOpt (IntMap.find (!directChildrenRef, pid), [])
                      in directChildrenRef := IntMap.insert (!directChildrenRef, pid, id :: prev) end
                end) byDepthDesc
            val builtIm =
              List.foldl (fn ((id, (roleName, hierName, info)), imAcc) =>
                let
                  val childIds = List.rev (Option.getOpt (IntMap.find (!directChildrenRef, id), []))
                in
                  case childIds of
                    [] =>
                      let
                        val item = DimMember {
                          roleName = roleName, hierName = hierName, info = info,
                          isCalc = false, visChildren = NONE
                        }
                      in
                        IntMap.insert (imAcc, id, item)
                      end
                  | cids =>
                      let
                        val childItems =
                          List.mapPartial (fn cid => IntMap.find (imAcc, cid)) cids
                        val newInfo : CubeDim.member_info = {
                          id = #id info,
                          dimName = #dimName info,
                          hierName = #hierName info,
                          levelName = #levelName info,
                          levelDepth = #levelDepth info,
                          name = formatName (#name info),
                          uniqueName = #uniqueName info,
                          key = #key info,
                          parent = #parent info,
                          unaryOp = #unaryOp info,
                          isAll = #isAll info,
                          isLeaf = #isLeaf info,
                          properties = #properties info
                        }
                        val item = DimMember {
                          roleName = roleName, hierName = hierName, info = newInfo,
                          isCalc = false, visChildren = SOME childItems
                        }
                      in
                        IntMap.insert (imAcc, id, item)
                      end
                end) IntMap.empty byDepthDesc
          in
            visItemMapRef := HierMap.insert (!visItemMapRef, hk, builtIm)
          end) (!presentRef)
    in
      List.map (fn t =>
        case t of
          [DimMember {roleName, hierName, info, isCalc = false, ...}] =>
            let val hk = (lowerAscii roleName, lowerAscii hierName)
            in
              case HierMap.find (!visItemMapRef, hk) of
                SOME im =>
                  (case IntMap.find (im, #id info) of
                     SOME item => [item]
                   | NONE => t)
              | NONE => t
            end
        | _ => t) s
    end

  (* ---- Hierarchize & Order Helpers ---- *)

  fun memberOrderPath (m : member_item) : int list =
    case m of
      MeasMember {info, ...} => [#id info]
    | DimMember {info, ...} => [#id info]

  fun compareIntLists ([], []) = EQUAL
    | compareIntLists ([], _ :: _) = LESS
    | compareIntLists (_ :: _, []) = GREATER
    | compareIntLists (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => compareIntLists (xs, ys)
        | ord => ord

  fun hierarchizeSet (env : eval_env, s : mdx_set, post : bool) : mdx_set =
    let
      fun memberKeyPre (m : member_item) : int list =
        case m of
          MeasMember {info, ...} => [#id info]
        | DimMember {roleName, hierName, info, isCalc, ...} =>
            if isCalc then [1000000 + #id info]
            else
              let
                val slot = getSlot (env, roleName, hierName)
                val ancs = List.rev (CubeDim.ancestors (#hier slot, #id info))
              in
                ancs
              end

      fun cmpPreTuple (t1 : mdx_tuple, t2 : mdx_tuple) : order =
        let
          fun go ([], []) = EQUAL
            | go ([], _ :: _) = LESS
            | go (_ :: _, []) = GREATER
            | go (m1 :: ms1, m2 :: ms2) =
                case compareIntLists (memberKeyPre m1, memberKeyPre m2) of
                  EQUAL => go (ms1, ms2)
                | ord => ord
        in
          go (t1, t2)
        end

      fun cmpPostTuple (t1 : mdx_tuple, t2 : mdx_tuple) : order =
        let
          fun cmpMemPost (m1 : member_item, m2 : member_item) : order =
            let
              val p1 = memberKeyPre m1
              val p2 = memberKeyPre m2
              fun isPrefix ([], _) = true
                | isPrefix (_, []) = false
                | isPrefix (x :: xs, y :: ys) = x = y andalso isPrefix (xs, ys)
            in
              if p1 = p2 then EQUAL
              else if isPrefix (p1, p2) then GREATER (* ancestor AFTER descendant *)
              else if isPrefix (p2, p1) then LESS
              else compareIntLists (p1, p2)
            end
          fun go ([], []) = EQUAL
            | go ([], _ :: _) = LESS
            | go (_ :: _, []) = GREATER
            | go (m1 :: ms1, m2 :: ms2) =
                case cmpMemPost (m1, m2) of
                  EQUAL => go (ms1, ms2)
                | ord => ord
        in
          go (t1, t2)
        end
    in
      ListSort.sort (if post then cmpPostTuple else cmpPreTuple) s
    end

  fun orderSet (env : eval_env, ctx : coord_ctx, s : mdx_set, byExpr : MdxAst.expr, dir : string) : mdx_set =
    let
      val dUp = upperAscii dir
      val breakHier = (dUp = "BASC" orelse dUp = "BDESC")
      val desc = (dUp = "DESC" orelse dUp = "BDESC")
      val scored =
        List.map (fn t =>
          let
            val c' = overlayTuple (env, ctx, t)
            val v = (#evalScalar env) c' byExpr
          in
            (t, v)
          end) s
      fun cmpVal (v1, v2) =
        let
          val ord = Option.getOpt (mdxCompareVals (v1, v2), CubeVal.compare (v1, v2))
        in
          if desc then
            (case ord of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
          else ord
        end
    in
      if breakHier then
        List.map #1 (ListSort.sort (fn ((_, v1), (_, v2)) => cmpVal (v1, v2)) scored)
      else
        (* Hierarchical order: preserve ancestor subtrees and sort siblings by evaluated value *)
        let
          fun ancIds (m : member_item) : int list =
            case m of
              MeasMember {info, ...} => [#id info]
            | DimMember {roleName, hierName, info, isCalc, ...} =>
                if isCalc then [1000000 + #id info]
                else List.rev (CubeDim.ancestors (#hier (getSlot (env, roleName, hierName)), #id info))

          val valByHierId =
            List.foldl (fn ((t, v), mp) =>
              case t of
                [m] =>
                  let
                    val hk = memberItemHierKey m
                    val id = if memberItemIsCalc m then 1000000 + #id (memberItemInfo m) else #id (memberItemInfo m)
                    val prevIm = Option.getOpt (HierMap.find (mp, hk), IntMap.empty)
                  in
                    HierMap.insert (mp, hk, IntMap.insert (prevIm, id, v))
                  end
              | _ => mp) HierMap.empty scored

          fun lookupAncVal (hk : hier_key, id : int) : CubeVal.cell_val option =
            case HierMap.find (valByHierId, hk) of
              NONE => NONE
            | SOME im => IntMap.find (im, id)

          fun cmpHier ((t1, v1), (t2, v2)) : order =
            let
              fun cmpTuples ([], []) = cmpVal (v1, v2)
                | cmpTuples ([], _ :: _) = LESS
                | cmpTuples (_ :: _, []) = GREATER
                | cmpTuples (m1 :: r1, m2 :: r2) =
                    let
                      val hk1 = memberItemHierKey m1
                      val hk2 = memberItemHierKey m2
                      val a1 = ancIds m1
                      val a2 = ancIds m2
                      val atLeafTuple = List.null r1 andalso List.null r2
                      fun diverge ([], []) = cmpTuples (r1, r2)
                        | diverge ([], _ :: _) = LESS
                        | diverge (_ :: _, []) = GREATER
                        | diverge (x :: xs, y :: ys) =
                            if x = y then diverge (xs, ys)
                            else if List.null xs andalso List.null ys andalso atLeafTuple then
                              (case cmpVal (v1, v2) of
                                 EQUAL => Int.compare (x, y)
                               | ord => ord)
                            else if hk1 = hk2 then
                              (case (lookupAncVal (hk1, x), lookupAncVal (hk1, y)) of
                                 (SOME vx, SOME vy) =>
                                   (case cmpVal (vx, vy) of
                                      EQUAL => Int.compare (x, y)
                                    | ord => ord)
                               | _ => Int.compare (x, y))
                            else Int.compare (x, y)
                    in
                      diverge (a1, a2)
                    end
            in
              cmpTuples (t1, t2)
            end
        in
          List.map #1 (ListSort.sort cmpHier scored)
        end
    end

  (* ---- Numeric / Statistical Helpers ---- *)

  fun collectNumericValues (env : eval_env, ctx : coord_ctx, s : mdx_set, numExprOpt : MdxAst.expr option)
      : CubeVal.cell_val list =
    List.mapPartial (fn t =>
      let
        val c' = overlayTuple (env, ctx, t)
        val v =
          case numExprOpt of
            SOME e => (#evalScalar env) c' e
          | NONE => (#evalCtxCell env) c'
      in
        case v of
          CubeVal.Empty => NONE
        | CubeVal.VError e => raise EvalFail (CubeVal.errorTag e)
        | _ => if CubeVal.isNumeric v then SOME v else NONE
      end) s

  fun collectFiniteReals (env : eval_env, ctx : coord_ctx, s : mdx_set, numExprOpt : MdxAst.expr option)
      : real list =
    List.mapPartial (fn v =>
      case CubeVal.toRealOpt v of
        SOME r => if Real.isFinite r then SOME r else NONE
      | NONE => NONE) (collectNumericValues (env, ctx, s, numExprOpt))

  fun collectPairedFiniteReals (env : eval_env, ctx : coord_ctx, s : mdx_set,
                                yExpr : MdxAst.expr, xExpr : MdxAst.expr) : real list * real list =
    let
      fun step (t, (xs, ys)) =
        let
          val c' = overlayTuple (env, ctx, t)
          val vy = (#evalScalar env) c' yExpr
          val vx = (#evalScalar env) c' xExpr
        in
          case (vy, vx) of
            (CubeVal.VError e, _) => raise EvalFail (CubeVal.errorTag e)
          | (_, CubeVal.VError e) => raise EvalFail (CubeVal.errorTag e)
          | _ =>
              (case (CubeVal.toRealOpt vx, CubeVal.toRealOpt vy) of
                 (SOME rx, SOME ry) =>
                   if Real.isFinite rx andalso Real.isFinite ry then (rx :: xs, ry :: ys)
                   else (xs, ys)
               | _ => (xs, ys))
        end
      val (xsRev, ysRev) = List.foldl step ([], []) s
    in
      (List.rev xsRev, List.rev ysRev)
    end

  fun sumCellVals (vs : CubeVal.cell_val list) : CubeVal.cell_val =
    List.foldl (fn (v, acc) => CubeVal.add (acc, v)) CubeVal.Empty vs

  fun avgCellVals (vs : CubeVal.cell_val list) : CubeVal.cell_val =
    case vs of
      [] => CubeVal.Empty
    | _ =>
        let
          val n = List.length vs
          val allExact =
            List.all (fn CubeVal.VInt64 _ => true | CubeVal.VRational _ => true | _ => false) vs
        in
          if allExact then
            let
              val sumQ =
                List.foldl (fn (v, acc) =>
                  case CubeVal.toRationalOpt v of
                    SOME q => Rational.+ (acc, q)
                  | NONE => acc) Rational.zero vs
            in
              CubeVal.VRational (Rational./ (sumQ, Rational.fromInt n))
            end
          else
            let
              val sumR =
                List.foldl (fn (v, acc) => acc + Option.getOpt (CubeVal.toRealOpt v, 0.0)) 0.0 vs
            in
              CubeVal.VReal (sumR / Real.fromInt n)
            end
        end

  fun minCellVals (vs : CubeVal.cell_val list) : CubeVal.cell_val =
    case vs of
      [] => CubeVal.Empty
    | x :: xs =>
        List.foldl (fn (v, best) =>
          case mdxCompareVals (v, best) of
            SOME LESS => v
          | _ => best) x xs

  fun maxCellVals (vs : CubeVal.cell_val list) : CubeVal.cell_val =
    case vs of
      [] => CubeVal.Empty
    | x :: xs =>
        List.foldl (fn (v, best) =>
          case mdxCompareVals (v, best) of
            SOME GREATER => v
          | _ => best) x xs

  fun wrapStatsOp (f : unit -> CubeVal.cell_val) : CubeVal.cell_val =
    f ()
    handle StatsError.Error {message, ...} => CubeVal.VError (CubeVal.EvalError message)
         | EvalFail msg => CubeVal.VError (CubeVal.EvalError msg)

  (* ---- Postfix Property & Method Evaluation ---- *)

  fun evalDotProp (env : eval_env, ctx : coord_ctx, lhsVal : mdx_val, propName : string) : mdx_val =
    let
      val pUp = upperAscii propName
    in
      case lhsVal of
        ValDimension (roleName, dim) =>
          let val sl = defaultSlotForDim (env, roleName)
              val _ = dim
          in
            evalDotProp (env, ctx, ValHierarchy sl, propName)
          end
      | ValHierarchy slot =>
          if #roleName slot = "Measures" then
            (case pUp of
               "MEMBERS" => ValSet (List.map (fn m => [m]) (allMeasureMembers (env, false)))
             | "ALLMEMBERS" => ValSet (List.map (fn m => [m]) (allMeasureMembers (env, true)))
             | "DEFAULTMEMBER" =>
                 let
                   val visibleDefaultOpt =
                     case #defaultMeasure (#schema env) of
                       SOME nm =>
                         if isMeasureVisibleInEnv (env, nm) then SOME nm else NONE
                     | NONE => NONE
                 in
                   case visibleDefaultOpt of
                     SOME nm =>
                       ValMember (MeasMember {info = measureToMemberInfo (nm, 0), isCalc = false})
                   | NONE =>
                       (case allMeasureMembers (env, false) of
                          m :: _ => ValMember m
                        | [] => ValScalar (CubeVal.VError CubeVal.SecurityDenied))
                 end
             | "CURRENTMEMBER" =>
                 if isMeasureVisibleInEnv (env, #measName ctx) then
                   ValMember (MeasMember {info = measureToMemberInfo (#measName ctx, 0), isCalc = false})
                 else
                   ValScalar (CubeVal.VError CubeVal.SecurityDenied)
             | "NAME" => ValScalar (CubeVal.VString "Measures")
             | "UNIQUENAME" => ValScalar (CubeVal.VString "[Measures]")
             | "CAPTION" => ValScalar (CubeVal.VString "Measures")
             | "DIMENSION" => ValHierarchy slot
             | "HIERARCHY" => ValHierarchy slot
             | _ => raise EvalFail ("Unknown property '" ^ propName ^ "' on [Measures]"))
          else
            (case pUp of
               "MEMBERS" => ValSet (List.map (fn m => [m]) (allHierMembers (env, slot, false)))
             | "ALLMEMBERS" => ValSet (List.map (fn m => [m]) (allHierMembers (env, slot, true)))
             | "DEFAULTMEMBER" =>
                 wrapResolvedDimMember (env, slot, CubeDim.memberById (#hier slot, #defaultId slot))
             | "CURRENTMEMBER" =>
                 ValMember (currentMemberForSlot (env, ctx, slot))
             | "NAME" => ValScalar (CubeVal.VString (#hierName slot))
             | "UNIQUENAME" =>
                 ValScalar (CubeVal.VString (bracket (#roleName slot) ^ "." ^ bracket (#hierName slot)))
             | "CAPTION" => ValScalar (CubeVal.VString (#hierName slot))
             | "DIMENSION" => ValDimension (#roleName slot, #dim slot)
             | "HIERARCHY" => ValHierarchy slot
             | "LEVELS" =>
                 (case CubeDim.levels (#hier slot) of
                    l :: _ => ValLevel (#roleName slot, #hierName slot, l)
                  | [] => raise EvalFail "Hierarchy has no levels")
             | "COUNT" =>
                 ValScalar (CubeVal.VInt64 (Int64.fromInt (List.length (allHierMembers (env, slot, false)))))
             | _ =>
                 (* Check if property is a level name or member name *)
                 (case List.find (fn l => upperAscii (#name l) = pUp) (CubeDim.levels (#hier slot)) of
                    SOME li => ValLevel (#roleName slot, #hierName slot, li)
                  | NONE =>
                      let
                        val mun = bracket (#roleName slot) ^ "." ^ bracket (#hierName slot) ^ "." ^ bracket propName
                      in
                        case CubeDim.memberByUniqueName (#hier slot, mun) of
                          SOME mi => wrapResolvedDimMember (env, slot, mi)
                        | NONE => raise EvalFail ("Unknown hierarchy property: " ^ propName)
                      end))
      | ValLevel (roleName, hierName, li) =>
          let val slot = getSlot (env, roleName, hierName)
          in
            case pUp of
              "MEMBERS" => ValSet (List.map (fn m => [m]) (levelMembersList (env, slot, #depth li, false)))
            | "ALLMEMBERS" => ValSet (List.map (fn m => [m]) (levelMembersList (env, slot, #depth li, true)))
            | "NAME" => ValScalar (CubeVal.VString (#name li))
            | "UNIQUENAME" => ValScalar (CubeVal.VString (#uniqueName li))
            | "CAPTION" => ValScalar (CubeVal.VString (#name li))
            | "ORDINAL" => ValScalar (CubeVal.VInt64 (Int64.fromInt (#depth li)))
            | "HIERARCHY" => ValHierarchy slot
            | "DIMENSION" => ValDimension (#roleName slot, #dim slot)
            | "COUNT" =>
                ValScalar (CubeVal.VInt64 (Int64.fromInt (List.length (levelMembersList (env, slot, #depth li, false)))))
            | _ => raise EvalFail ("Unknown level property: " ^ propName)
          end
      | ValMember m =>
          let val info = memberItemInfo m
          in
            case pUp of
              "CHILDREN" => ValSet (List.map (fn c => [c]) (memberChildren (env, m)))
            | "PARENT" =>
                (case memberParent (env, m) of
                   SOME pm => ValMember pm
                 | NONE => ValScalar CubeVal.Empty)
            | "FIRSTCHILD" =>
                (case memberChildren (env, m) of
                   c :: _ => ValMember c
                 | [] => ValScalar CubeVal.Empty)
            | "LASTCHILD" =>
                (case List.rev (memberChildren (env, m)) of
                   c :: _ => ValMember c
                 | [] => ValScalar CubeVal.Empty)
            | "SIBLINGS" => ValSet (List.map (fn s => [s]) (memberSiblings (env, m)))
            | "FIRSTSIBLING" =>
                (case memberSiblings (env, m) of
                   s :: _ => ValMember s
                 | [] => ValScalar CubeVal.Empty)
            | "LASTSIBLING" =>
                (case List.rev (memberSiblings (env, m)) of
                   s :: _ => ValMember s
                 | [] => ValScalar CubeVal.Empty)
            | "NEXTMEMBER" =>
                (case memberLag (env, m, ~1) of
                   SOME nm => ValMember nm
                 | NONE => ValScalar CubeVal.Empty)
            | "PREVMEMBER" =>
                (case memberLag (env, m, 1) of
                   SOME pm => ValMember pm
                 | NONE => ValScalar CubeVal.Empty)
            | "DATAMEMBER" => ValMember m
            | "DEFAULTMEMBER" =>
                (case m of
                   MeasMember _ =>
                     evalDotProp (env, ctx, ValHierarchy (getSlotDummy env), "DEFAULTMEMBER")
                 | DimMember {roleName, hierName, ...} =>
                     evalDotProp (env, ctx, ValHierarchy (getSlot (env, roleName, hierName)), "DEFAULTMEMBER"))
            | "LEVEL" =>
                (case m of
                   MeasMember _ =>
                     ValLevel ("Measures", "Measures", {
                       name = "MeasuresLevel",
                       uniqueName = "[Measures].[MeasuresLevel]",
                       depth = 0,
                       timeRole = CubeDim.TimeNone,
                       keyCol = "",
                       nameCol = "",
                       memberCount = List.length (allMeasureMembers (env, false))
                     })
                 | DimMember {roleName, hierName, info, ...} =>
                     let
                       val slot = getSlot (env, roleName, hierName)
                       val lvls = CubeDim.levels (#hier slot)
                       val li =
                         case List.find (fn l => #depth l = #levelDepth info) lvls of
                           SOME l => l
                         | NONE =>
                             {name = #levelName info,
                              uniqueName = bracket roleName ^ "." ^ bracket hierName ^ "." ^ bracket (#levelName info),
                              depth = #levelDepth info,
                              timeRole = CubeDim.TimeNone,
                              keyCol = "",
                              nameCol = "",
                              memberCount = 0}
                     in
                       ValLevel (roleName, hierName, li)
                     end)
            | "HIERARCHY" =>
                (case m of
                   MeasMember _ => ValHierarchy (getSlotDummy env)
                 | DimMember {roleName, hierName, ...} => ValHierarchy (getSlot (env, roleName, hierName)))
            | "DIMENSION" =>
                (case m of
                   MeasMember _ => ValHierarchy (getSlotDummy env)
                 | DimMember {roleName, hierName, ...} =>
                     let val sl = getSlot (env, roleName, hierName)
                     in ValDimension (#roleName sl, #dim sl) end)
            | "NAME" => ValScalar (CubeVal.VString (#name info))
            | "UNIQUENAME" => ValScalar (CubeVal.VString (#uniqueName info))
            | "CAPTION" => ValScalar (CubeVal.VString (#name info))
            | "ORDINAL" => ValScalar (CubeVal.VInt64 (Int64.fromInt (#id info)))
            | "KEY" => ValScalar (cellValFromMemberKey (#key info))
            | "VALUE" => ValScalar ((#evalCtxCell env) (overlayTuple (env, ctx, [m])))
            | "PROPERTIES" => raise EvalFail "Properties requires an argument: m.Properties(\"name\")"
            | _ =>
                (* Check custom property name directly *)
                (case List.find (fn (pn, _) => upperAscii pn = pUp) (#properties info) of
                   SOME (_, pv) => ValScalar pv
                 | NONE => raise EvalFail ("Unknown member property: " ^ propName))
          end
      | ValTuple t =>
          (case pUp of
             "VALUE" => ValScalar ((#evalCtxCell env) (overlayTuple (env, ctx, t)))
           | "COUNT" => ValScalar (CubeVal.VInt64 (Int64.fromInt (List.length t)))
           | _ => raise EvalFail ("Unknown tuple property: " ^ propName))
      | ValSet s =>
          (case pUp of
             "COUNT" => ValScalar (CubeVal.VInt64 (Int64.fromInt (List.length s)))
           | _ => raise EvalFail ("Unknown set property: " ^ propName))
      | ValScalar CubeVal.Empty =>
          (case pUp of
             "VALUE" => ValScalar CubeVal.Empty
           | "NAME" => ValScalar (CubeVal.VString "")
           | "UNIQUENAME" => ValScalar (CubeVal.VString "")
           | "CAPTION" => ValScalar (CubeVal.VString "")
           | _ => ValScalar CubeVal.Empty)
      | ValScalar (CubeVal.VError err) => ValScalar (CubeVal.VError err)
      | _ => raise EvalFail ("Cannot access property '" ^ propName ^ "' on scalar value")
    end

  and getSlotDummy (env : eval_env) : hier_slot = {
    key = ("measures", "measures"),
    roleName = "Measures",
    dimName = "Measures",
    hierName = "Measures",
    dim = case #slots env of s :: _ => #dim s | [] => raise EvalFail "No dimensions in cube",
    hier = case #slots env of s :: _ => #hier s | [] => raise EvalFail "No dimensions in cube",
    defaultId = 0,
    isTime = false,
    isAccount = false
  }

  fun evalMethodCall (env : eval_env, ctx : coord_ctx, lhsVal : mdx_val, methName : string, argExprs : MdxAst.expr list) : mdx_val =
    let
      val mUp = upperAscii methName
      fun evalIntArg e =
        case CubeVal.toIntOpt ((#evalScalar env) ctx e) of
          SOME n => n
        | NONE => raise EvalFail (methName ^ ": expected integer argument")
    in
      case lhsVal of
        ValScalar (CubeVal.VError err) => ValScalar (CubeVal.VError err)
      | _ =>
          (case mUp of
             "LAG" =>
          let
            val n = case argExprs of [e] => evalIntArg e | _ => raise EvalFail "Lag expects 1 argument"
          in
            case lhsVal of
              ValMember m =>
                (case memberLag (env, m, n) of
                   SOME m' => ValMember m'
                 | NONE => ValScalar CubeVal.Empty)
            | ValScalar CubeVal.Empty => ValScalar CubeVal.Empty
            | _ => raise EvalFail "Lag target must be a member"
          end
      | "LEAD" =>
          let
            val n = case argExprs of [e] => evalIntArg e | _ => raise EvalFail "Lead expects 1 argument"
          in
            case lhsVal of
              ValMember m =>
                (case memberLag (env, m, ~n) of
                   SOME m' => ValMember m'
                 | NONE => ValScalar CubeVal.Empty)
            | ValScalar CubeVal.Empty => ValScalar CubeVal.Empty
            | _ => raise EvalFail "Lead target must be a member"
          end
      | "PROPERTIES" =>
          let
            val argVal =
              case argExprs of
                [e] => (#evalScalar env) ctx e
              | _ => raise EvalFail "Properties expects 1 string argument"
          in
            case argVal of
              CubeVal.VError err => ValScalar (CubeVal.VError err)
            | _ =>
                let
                  val pUp = upperAscii (CubeVal.toString argVal)
                  fun lookupProp (info : CubeDim.member_info) : CubeVal.cell_val =
                    case List.find (fn (pn, _) => upperAscii pn = pUp) (#properties info) of
                      SOME (_, pv) => pv
                    | NONE =>
                        if pUp = "NAME" then CubeVal.VString (#name info)
                        else if pUp = "UNIQUENAME" then CubeVal.VString (#uniqueName info)
                        else if pUp = "CAPTION" then CubeVal.VString (#name info)
                        else if pUp = "KEY" then cellValFromMemberKey (#key info)
                        else if pUp = "LEVEL_NUMBER" then CubeVal.VInt64 (Int64.fromInt (#levelDepth info))
                        else if pUp = "MEMBER_ORDINAL" then CubeVal.VInt64 (Int64.fromInt (#id info))
                        else CubeVal.Empty
                in
                  case lhsVal of
                    ValMember m => ValScalar (lookupProp (memberItemInfo m))
                  | ValScalar CubeVal.Empty => ValScalar CubeVal.Empty
                  | _ => raise EvalFail "Properties target must be a member"
                end
          end
      | "ITEM" =>
          let
            val idx = case argExprs of [e] => evalIntArg e | _ => raise EvalFail "Item expects 1 integer argument"
          in
            case lhsVal of
              ValSet s =>
                if idx < 0 orelse idx >= List.length s then ValScalar CubeVal.Empty
                else ValTuple (List.nth (s, idx))
            | ValTuple t =>
                if idx < 0 orelse idx >= List.length t then ValScalar CubeVal.Empty
                else ValMember (List.nth (t, idx))
            | ValMember m => if idx = 0 then ValMember m else ValScalar CubeVal.Empty
            | _ => raise EvalFail "Item target must be a set or tuple"
          end
      | "MEMBERS" =>
          (case argExprs of
             [] => evalDotProp (env, ctx, lhsVal, "MEMBERS")
           | _ => raise EvalFail "Invalid arguments to .Members")
      | "LEVELS" =>
          (case (lhsVal, argExprs) of
             (ValDimension (roleName, _), [e]) =>
               evalMethodCall (env, ctx, ValHierarchy (defaultSlotForDim (env, roleName)), "LEVELS", [e])
           | (ValHierarchy slot, [e]) =>
               let val lvls = CubeDim.levels (#hier slot)
               in
                 case CubeVal.toIntOpt ((#evalScalar env) ctx e) of
                   SOME idx =>
                     if idx < 0 orelse idx >= List.length lvls then
                       raise EvalFail ("Levels index out of range: " ^ Int.toString idx)
                     else ValLevel (#roleName slot, #hierName slot, List.nth (lvls, idx))
                 | NONE =>
                     let val nm = lowerAscii (CubeVal.toString ((#evalScalar env) ctx e))
                     in
                       case List.find (fn l => lowerAscii (#name l) = nm) lvls of
                         SOME li => ValLevel (#roleName slot, #hierName slot, li)
                       | NONE => raise EvalFail ("Level not found: " ^ nm)
                     end
               end
           | _ => raise EvalFail "Levels expects (hierarchy, indexOrName)")
      | "CURRENT" =>
          (case lhsVal of
             ValHierarchy slot => ValMember (currentMemberForSlot (env, ctx, slot))
           | _ => raise EvalFail "Current target must be a hierarchy")
      | _ => raise EvalFail ("Unknown MDX method: " ^ methName))
    end

  (* ---- Unary & Binary Operators ---- *)

  fun evalUnOp (env : eval_env, ctx : coord_ctx, opr : MdxAst.un_op, argE : MdxAst.expr) : mdx_val =
    let
      val v = (#evalScalar env) ctx argE
    in
      case opr of
        MdxAst.UnPos => ValScalar v
      | MdxAst.UnNeg => ValScalar (CubeVal.neg v)
      | MdxAst.UnNot =>
          ValScalar (
            case v of
              CubeVal.VError e => CubeVal.VError e
            | _ => CubeVal.VBool (not (cellToBool v)))
    end

  fun evalBinOp (env : eval_env, ctx : coord_ctx, opr : MdxAst.bin_op, lhsE : MdxAst.expr, rhsE : MdxAst.expr) : mdx_val =
    let
      fun evalRange () : mdx_val =
        let
          val lv = (#evalExpr env) ctx lhsE
          val rv = (#evalExpr env) ctx rhsE
        in
          case (lv, rv) of
            (ValMember (DimMember {roleName = r1, hierName = h1, info = i1, isCalc = false, ...}),
             ValMember (DimMember {roleName = r2, hierName = h2, info = i2, isCalc = false, ...})) =>
              if lowerAscii r1 <> lowerAscii r2 orelse lowerAscii h1 <> lowerAscii h2 then
                raise EvalFail "Range ':' operands must belong to the same hierarchy"
              else if #levelDepth i1 <> #levelDepth i2 then
                raise EvalFail "Range ':' operands must belong to the same level"
              else
                let
                  val slot = getSlot (env, r1, h1)
                  val mems = CubeDim.levelMembers (#hier slot, #levelDepth i1)
                  val n = Vector.length mems
                  fun findPos (id : int) : int =
                    let
                      fun go i =
                        if i >= n then ~1
                        else if #id (Vector.sub (mems, i)) = id then i
                        else go (i + 1)
                    in go 0 end
                  val p1 = findPos (#id i1)
                  val p2 = findPos (#id i2)
                in
                  if p1 < 0 orelse p2 < 0 then ValSet []
                  else
                    let
                      val lo = Int.min (p1, p2)
                      val hi = Int.max (p1, p2)
                      val rev = p1 > p2
                      val () = checkSetLimit (#limits env, hi - lo + 1)
                      val items =
                        let
                          fun collect (i, acc) =
                            if i > hi then List.rev acc
                            else
                              let val mi = Vector.sub (mems, i)
                              in
                                if isMemberVisibleInEnv (env, slot, #id mi) then
                                  collect (i + 1, [mkDimMember (slot, mi)] :: acc)
                                else collect (i + 1, acc)
                              end
                        in
                          collect (lo, [])
                        end
                    in
                      ValSet (if rev then List.rev items else items)
                    end
                end
          | _ => raise EvalFail "Range ':' expects two dimension members from the same level"
        end
    in
      case opr of
        MdxAst.BinRange => evalRange ()
      | MdxAst.BinCrossJoin =>
          let
            val lv = (#evalExpr env) ctx lhsE
            val rv = (#evalExpr env) ctx rhsE
            val s1 = coerceSetOrRaise (env, ctx, lv)
            val s2 = coerceSetOrRaise (env, ctx, rv)
          in
            ValSet (crossJoinSets (env, s1, s2))
          end
      | MdxAst.BinMul =>
          let
            val lv = (#evalExpr env) ctx lhsE
            val rv = (#evalExpr env) ctx rhsE
          in
            case (lv, rv) of
              (ValSet s1, _) =>
                (case coerceToSet (#limits env, rv) of
                   SOME s2 => ValSet (crossJoinSets (env, s1, s2))
                 | NONE => ValScalar (CubeVal.mul (coerceToScalar (env, ctx, lv), coerceToScalar (env, ctx, rv))))
            | (_, ValSet s2) =>
                (case coerceToSet (#limits env, lv) of
                   SOME s1 => ValSet (crossJoinSets (env, s1, s2))
                 | NONE => ValScalar (CubeVal.mul (coerceToScalar (env, ctx, lv), coerceToScalar (env, ctx, rv))))
            | _ =>
                ValScalar (CubeVal.mul (coerceToScalar (env, ctx, lv), coerceToScalar (env, ctx, rv)))
          end
      | MdxAst.BinAdd =>
          let
            val l = (#evalScalar env) ctx lhsE
            val r = (#evalScalar env) ctx rhsE
          in
            case (l, r) of
              (CubeVal.VString s1, CubeVal.VString s2) => ValScalar (CubeVal.VString (s1 ^ s2))
            | (CubeVal.VString s1, CubeVal.Empty) => ValScalar (CubeVal.VString s1)
            | (CubeVal.Empty, CubeVal.VString s2) => ValScalar (CubeVal.VString s2)
            | _ => ValScalar (CubeVal.add (l, r))
          end
      | MdxAst.BinSub => ValScalar (CubeVal.sub ((#evalScalar env) ctx lhsE, (#evalScalar env) ctx rhsE))
      | MdxAst.BinDiv => ValScalar (CubeVal.divide ((#evalScalar env) ctx lhsE, (#evalScalar env) ctx rhsE))
      | MdxAst.BinPow =>
          let
            val l = (#evalScalar env) ctx lhsE
            val r = (#evalScalar env) ctx rhsE
          in
            ValScalar (
              case (l, r) of
                (CubeVal.VError e, _) => CubeVal.VError e
              | (_, CubeVal.VError e) => CubeVal.VError e
              | (CubeVal.Empty, _) => CubeVal.Empty
              | (_, CubeVal.Empty) => CubeVal.VReal 1.0
              | _ =>
                  (case (CubeVal.toRealOpt l, CubeVal.toRealOpt r) of
                     (SOME a, SOME b) =>
                       let val res = Math.pow (a, b)
                       in if Real.isFinite res then CubeVal.VReal res else CubeVal.VError CubeVal.Overflow end
                   | _ => CubeVal.VError (CubeVal.TypeError "Power expects numeric operands")))
          end
      | MdxAst.BinConcat =>
          let
            val l = (#evalScalar env) ctx lhsE
            val r = (#evalScalar env) ctx rhsE
          in
            ValScalar (
              case (l, r) of
                (CubeVal.VError e, _) => CubeVal.VError e
              | (_, CubeVal.VError e) => CubeVal.VError e
              | _ => CubeVal.VString (CubeVal.toString l ^ CubeVal.toString r))
          end
      | MdxAst.BinIs =>
          let
            val lv = (#evalExpr env) ctx lhsE
            val rv = (#evalExpr env) ctx rhsE
          in
            ValScalar (CubeVal.VBool (
              case (lv, rv) of
                (ValMember m1, ValMember m2) => memberItemSame (m1, m2)
              | (ValTuple [m1], ValMember m2) => memberItemSame (m1, m2)
              | (ValMember m1, ValTuple [m2]) => memberItemSame (m1, m2)
              | (ValMember _, ValScalar CubeVal.Empty) => false
              | (ValScalar CubeVal.Empty, ValMember _) => false
              | (ValScalar CubeVal.Empty, ValScalar CubeVal.Empty) => true
              | (ValTuple t1, ValTuple t2) => tupleSame (t1, t2)
              | _ => false))
          end
      | MdxAst.BinAnd =>
          let
            val l = (#evalScalar env) ctx lhsE
          in
            case l of
              CubeVal.VError e => ValScalar (CubeVal.VError e)
            | _ =>
                if not (cellToBool l) then ValScalar (CubeVal.VBool false)
                else
                  let val r = (#evalScalar env) ctx rhsE
                  in
                    case r of
                      CubeVal.VError e => ValScalar (CubeVal.VError e)
                    | _ => ValScalar (CubeVal.VBool (cellToBool r))
                  end
          end
      | MdxAst.BinOr =>
          let
            val l = (#evalScalar env) ctx lhsE
          in
            case l of
              CubeVal.VError e => ValScalar (CubeVal.VError e)
            | _ =>
                if cellToBool l then ValScalar (CubeVal.VBool true)
                else
                  let val r = (#evalScalar env) ctx rhsE
                  in
                    case r of
                      CubeVal.VError e => ValScalar (CubeVal.VError e)
                    | _ => ValScalar (CubeVal.VBool (cellToBool r))
                  end
          end
      | MdxAst.BinXor =>
          let
            val l = (#evalScalar env) ctx lhsE
            val r = (#evalScalar env) ctx rhsE
          in
            ValScalar (
              case (l, r) of
                (CubeVal.VError e, _) => CubeVal.VError e
              | (_, CubeVal.VError e) => CubeVal.VError e
              | _ => CubeVal.VBool (cellToBool l <> cellToBool r))
          end
      | _ =>
          let
            val l = (#evalScalar env) ctx lhsE
            val r = (#evalScalar env) ctx rhsE
          in
            ValScalar (
              case (l, r) of
                (CubeVal.VError e, _) => CubeVal.VError e
              | (_, CubeVal.VError e) => CubeVal.VError e
              | _ =>
                  (case mdxCompareVals (l, r) of
                     NONE =>
                       CubeVal.VBool (
                         case opr of
                           MdxAst.BinNe => true
                         | _ => false)
                   | SOME ord =>
                       CubeVal.VBool (
                         case opr of
                           MdxAst.BinEq => ord = EQUAL
                         | MdxAst.BinNe => ord <> EQUAL
                         | MdxAst.BinLt => ord = LESS
                         | MdxAst.BinLe => ord = LESS orelse ord = EQUAL
                         | MdxAst.BinGt => ord = GREATER
                         | MdxAst.BinGe => ord = GREATER orelse ord = EQUAL
                         | _ => false)))
          end
    end

  (* ---- Standard ~100 MDX Function Evaluator ---- *)

  fun evalFuncCall (env : eval_env, ctx : coord_ctx, fnName : string, argExprs : MdxAst.expr list) : mdx_val =
    let
      val fUp = upperAscii fnName
      fun evalS e = (#evalScalar env) ctx e
      fun evalE e = (#evalExpr env) ctx e
      fun evalSetArg e = coerceSetOrRaise (env, ctx, evalE e)
      fun evalMemberArg e =
        case evalE e of
          ValMember m => SOME m
        | ValTuple [m] => SOME m
        | ValScalar CubeVal.Empty => NONE
        | _ => raise EvalFail (fnName ^ ": expected member argument")
      fun evalFlag e =
        case e of
          MdxAst.MunRef [MdxAst.SegName s] => upperAscii s
        | _ => upperAscii (CubeVal.toString (evalS e))

      fun defaultTimeSlot () : hier_slot =
        case List.find (fn (sl : hier_slot) => #isTime sl) (#slots env) of
          SOME sl => sl
        | NONE =>
            (case List.find (fn (sl : hier_slot) =>
               List.exists (fn l => #timeRole l <> CubeDim.TimeNone) (CubeDim.levels (#hier sl))) (#slots env) of
               SOME sl => sl
             | NONE => raise EvalFail (fnName ^ ": no Time dimension found in cube"))

      fun findTimeRoleDepth (h : CubeDim.hierarchy, role : CubeDim.time_level_role) : int =
        let
          val lvls = CubeDim.levels h
        in
          case List.find (fn l => #timeRole l = role) lvls of
            SOME l => #depth l
          | NONE =>
              (case List.find (fn l => #depth l > 0) lvls of
                 SOME l => #depth l
               | NONE => 0)
        end

      fun evalPeriodToDate (roleOpt : CubeDim.time_level_role option) : mdx_val =
        let
          val (mItem, ancDepth) =
            case (roleOpt, argExprs) of
              (SOME tr, []) =>
                let
                  val sl = defaultTimeSlot ()
                  val m = currentMemberForSlot (env, ctx, sl)
                in
                  (m, findTimeRoleDepth (#hier sl, tr))
                end
            | (SOME tr, [e]) =>
                (case evalMemberArg e of
                   NONE =>
                     let val sl = defaultTimeSlot ()
                     in (currentMemberForSlot (env, ctx, sl), findTimeRoleDepth (#hier sl, tr)) end
                 | SOME (m as DimMember {roleName, hierName, ...}) =>
                     let val sl = getSlot (env, roleName, hierName)
                     in (m, findTimeRoleDepth (#hier sl, tr)) end
                 | _ => raise EvalFail (fnName ^ ": expected time member"))
            | (NONE, []) =>
                let
                  val sl = defaultTimeSlot ()
                  val m = currentMemberForSlot (env, ctx, sl)
                  val d = #levelDepth (memberItemInfo m)
                in
                  (m, Int.max (0, d - 1))
                end
            | (NONE, [lvlE]) =>
                (case evalE lvlE of
                   ValLevel (r, h, li) =>
                     let val sl = getSlot (env, r, h)
                     in (currentMemberForSlot (env, ctx, sl), #depth li) end
                 | ValMember m =>
                     let val d = #levelDepth (memberItemInfo m)
                     in (m, Int.max (0, d - 1)) end
                 | ValScalar CubeVal.Empty =>
                     let
                       val sl = defaultTimeSlot ()
                       val m = currentMemberForSlot (env, ctx, sl)
                     in (m, Int.max (0, #levelDepth (memberItemInfo m) - 1)) end
                 | _ => raise EvalFail "PeriodsToDate: invalid level argument")
            | (NONE, [lvlE, memE]) =>
                let
                  val m =
                    case evalMemberArg memE of
                      SOME mm => mm
                    | NONE => currentMemberForSlot (env, ctx, defaultTimeSlot ())
                  val ancD =
                    case evalE lvlE of
                      ValLevel (_, _, li) => #depth li
                    | ValScalar CubeVal.Empty => Int.max (0, #levelDepth (memberItemInfo m) - 1)
                    | _ => raise EvalFail "PeriodsToDate: expected level"
                in
                  (m, ancD)
                end
            | _ => raise EvalFail (fnName ^ ": invalid argument count")
        in
          case mItem of
            DimMember {roleName, hierName, info, isCalc = false, ...} =>
              let
                val slot = getSlot (env, roleName, hierName)
                val h = #hier slot
                val ids = CubeDim.periodsToDate (h, ancDepth, #id info)
                val items =
                  Vector.foldr (fn (id, acc) =>
                    if isMemberVisibleInEnv (env, slot, id) then
                      [mkDimMember (slot, CubeDim.memberById (h, id))] :: acc
                    else acc) [] ids
              in
                ValSet items
              end
          | _ => ValSet []
        end

      fun evalDescFlag (s : string) : string = upperAscii s

      fun evalDescendants () : mdx_val =
        let
          val (mExpr, lvlOptE, flagStr) =
            case argExprs of
              [mE] => (mE, NONE, "SELF_AND_AFTER")
            | [mE, lE] => (mE, SOME lE, "SELF")
            | [mE, lE, fE] => (mE, SOME lE, evalDescFlag (evalFlag fE))
            | _ => raise EvalFail "Descendants expects 1..3 arguments"
        in
          case evalMemberArg mExpr of
            NONE => ValSet []
          | SOME (DimMember {roleName, hierName, info, isCalc = false, ...}) =>
              let
                val slot = getSlot (env, roleName, hierName)
                val h = #hier slot
                val myId = #id info
                val myDepth = #levelDepth info
                val tdOpt : int option =
                  case lvlOptE of
                    NONE => NONE
                  | SOME lE =>
                      (case evalE lE of
                         ValScalar CubeVal.Empty => NONE
                       | ValLevel (_, _, li) => SOME (#depth li)
                       | ValScalar v =>
                           (case CubeVal.toIntOpt v of
                              SOME dist => SOME (myDepth + dist)
                            | NONE => raise EvalFail "Descendants: invalid level/distance")
                       | _ => raise EvalFail "Descendants: invalid level/distance")
                val subtreeIds = myId :: Vector.foldr op:: [] (CubeDim.descendants (h, myId, NONE))
                fun keep (id : CubeDim.member_id) : bool =
                  if not (isMemberVisibleInEnv (env, slot, id)) then false
                  else
                    let
                      val mi = CubeDim.memberById (h, id)
                      val d = #levelDepth mi
                    in
                      case (tdOpt, flagStr) of
                        (NONE, "LEAVES") => #isLeaf mi
                      | (NONE, "AFTER") => id <> myId
                      | (NONE, "BEFORE") => false
                      | (NONE, "SELF") => id = myId
                      | (NONE, _) => true
                      | (SOME td, "SELF") => d = td
                      | (SOME td, "AFTER") => d > td
                      | (SOME td, "BEFORE") => d < td
                      | (SOME td, "BEFORE_AND_AFTER") => d <> td
                      | (SOME td, "SELF_AND_AFTER") => d >= td
                      | (SOME td, "SELF_AND_BEFORE") => d <= td
                      | (SOME td, "SELF_BEFORE_AFTER") => true
                      | (SOME td, "LEAVES") => #isLeaf mi andalso d <= td
                      | (SOME td, _) => d = td
                    end
                val res = List.mapPartial (fn id =>
                  if keep id then SOME [mkDimMember (slot, CubeDim.memberById (h, id))] else NONE) subtreeIds
              in
                checkSetLimit (#limits env, List.length res);
                ValSet res
              end
          | _ => ValSet []
        end

      fun evalDrilldownLevel () : mdx_val =
        let
          val (sE, lvlOptE, idxOptE) =
            case argExprs of
              [sE] => (sE, NONE, NONE)
            | [sE, lE] => (sE, SOME lE, NONE)
            | [sE, lE, iE] => (sE, SOME lE, SOME iE)
            | _ => raise EvalFail "DrilldownLevel expects 1..3 arguments"
          val s = evalSetArg sE
          val targetLvlDepthOpt : (hier_key * int) option =
            case lvlOptE of
              NONE => NONE
            | SOME lE =>
                (case evalE lE of
                   ValScalar CubeVal.Empty => NONE
                 | ValLevel (r, h, li) => SOME ((lowerAscii r, lowerAscii h), #depth li)
                 | _ => raise EvalFail "DrilldownLevel: expected level")
          val targetPosOpt : int option =
            case idxOptE of
              NONE => NONE
            | SOME iE =>
                (case evalS iE of
                   CubeVal.Empty => NONE
                 | v => CubeVal.toIntOpt v)
          val deepestInSet =
            case (targetLvlDepthOpt, s) of
              (SOME _, _) => ~1
            | (NONE, []) => ~1
            | (NONE, t :: _) =>
                let
                  val pos = Option.getOpt (targetPosOpt, Int.max (0, List.length t - 1))
                in
                  List.foldl (fn (tu, mx) =>
                    if pos < List.length tu then
                      let val mi = memberItemInfo (List.nth (tu, pos))
                      in if not (#isLeaf mi) then Int.max (mx, #levelDepth mi) else mx end
                    else mx) ~1 s
                end
          fun replaceAt ([], _, _) = []
            | replaceAt (x :: xs, 0, y) = y :: xs
            | replaceAt (x :: xs, k, y) = x :: replaceAt (xs, k - 1, y)
          val out =
            List.concat (List.map (fn tu =>
              let
                val pos = Option.getOpt (targetPosOpt, Int.max (0, List.length tu - 1))
              in
                if pos >= List.length tu then [tu]
                else
                  let
                    val m = List.nth (tu, pos)
                    val mi = memberItemInfo m
                    val shouldDrill =
                      case targetLvlDepthOpt of
                        SOME (hk, td) => memberItemHierKey m = hk andalso #levelDepth mi = td
                      | NONE => deepestInSet >= 0 andalso #levelDepth mi = deepestInSet andalso not (#isLeaf mi)
                  in
                    if not shouldDrill then [tu]
                    else
                      let val ch = memberChildren (env, m)
                      in tu :: List.map (fn c => replaceAt (tu, pos, c)) ch end
                  end
              end) s)
        in
          checkSetLimit (#limits env, List.length out);
          ValSet out
        end

      fun evalDrilldownMember (isToggle : bool) : mdx_val =
        let
          val (s1E, s2E, recFlag) =
            case argExprs of
              [a, b] => (a, b, false)
            | [a, b, f] => (a, b, evalFlag f = "RECURSIVE")
            | _ => raise EvalFail (fnName ^ " expects 2 or 3 arguments")
          val s1 = evalSetArg s1E
          val s2 = evalSetArg s2E
          val s2Keys =
            List.foldl (fn (tu, st) =>
              List.foldl (fn (m, st') => StringSet.add (st', tupleCanonicalKey [m])) st tu)
              StringSet.empty s2
          fun inS2 (m : member_item) : bool =
            StringSet.member (s2Keys, tupleCanonicalKey [m])
          val maxLimit = #maxSetSize (#limits env)
          val emittedRef = ref 0
          fun bumpEmit () =
            let val c = !emittedRef + 1
            in
              emittedRef := c;
              if c > maxLimit then
                raise EvalFail (fnName ^ " result exceeds maxSetSize " ^ Int.toString maxLimit)
              else ()
            end
          fun replaceAt ([], _, _) = []
            | replaceAt (x :: xs, 0, y) = y :: xs
            | replaceAt (x :: xs, k, y) = x :: replaceAt (xs, k - 1, y)
          fun drillTupleInto (tu : mdx_tuple, acc : mdx_tuple list) : mdx_tuple list =
            let
              fun findMatch ([], _) = NONE
                | findMatch (m :: ms, idx) =
                    if inS2 m then SOME (idx, m) else findMatch (ms, idx + 1)
              val () = bumpEmit ()
              val acc1 = tu :: acc
            in
              case findMatch (tu, 0) of
                NONE => acc1
              | SOME (pos, m) =>
                  let
                    val ch = memberChildren (env, m)
                    val chTuples = List.map (fn c => replaceAt (tu, pos, c)) ch
                  in
                    if recFlag andalso not (List.null chTuples) then
                      List.foldl (fn (ct, a) => drillTupleInto (ct, a)) acc1 chTuples
                    else
                      List.foldl (fn (ct, a) => (bumpEmit (); ct :: a)) acc1 chTuples
                  end
            end
        in
          if not isToggle then
            ValSet (List.rev (List.foldl (fn (tu, a) => drillTupleInto (tu, a)) [] s1))
          else
            (* ToggleDrillState *)
            let
              fun loop ([], acc) = List.rev acc
                | loop (tu :: rest, acc) =
                    let
                      val matchOpt =
                        let
                          fun findM ([], _) = NONE
                            | findM (m :: ms, i) = if inS2 m then SOME (i, m) else findM (ms, i + 1)
                        in findM (tu, 0) end
                    in
                      case matchOpt of
                        NONE => (bumpEmit (); loop (rest, tu :: acc))
                      | SOME (pos, m) =>
                          let
                            val hk = memberItemHierKey m
                            fun isDescendantTuple (tu2 : mdx_tuple) : bool =
                              if pos >= List.length tu2 then false
                              else
                                let val m2 = List.nth (tu2, pos)
                                in
                                  memberItemHierKey m2 = hk
                                  andalso not (memberItemSame (m, m2))
                                  andalso (case (m, m2) of
                                             (DimMember {roleName = r1, hierName = h1, info = i1, isCalc = false, ...},
                                              DimMember {roleName = r2, hierName = h2, info = i2, isCalc = false, ...}) =>
                                               let val sl = getSlot (env, r1, h1)
                                               in List.exists (fn a => a = #id i1) (CubeDim.ancestors (#hier sl, #id i2)) end
                                           | _ => false)
                                end
                            fun dropDescs (xs as y :: ys) =
                                  if isDescendantTuple y then dropDescs ys else xs
                              | dropDescs [] = []
                          in
                            case rest of
                              nxt :: _ =>
                                if isDescendantTuple nxt then
                                  (bumpEmit (); loop (dropDescs rest, tu :: acc))
                                else
                                  loop (rest, drillTupleInto (tu, acc))
                            | [] =>
                                loop ([], drillTupleInto (tu, acc))
                          end
                    end
            in
              ValSet (loop (s1, []))
            end
        end

      fun evalDrillupLevel () : mdx_val =
        let
          val (sE, lvlOptE) =
            case argExprs of
              [sE] => (sE, NONE)
            | [sE, lE] => (sE, SOME lE)
            | _ => raise EvalFail "DrillupLevel expects 1 or 2 arguments"
          val s = evalSetArg sE
          val (hkOpt, cutDepth) =
            case lvlOptE of
              NONE =>
                let
                  val maxD =
                    List.foldl (fn (tu, mx) =>
                      case List.rev tu of
                        m :: _ => Int.max (mx, #levelDepth (memberItemInfo m))
                      | [] => mx) 0 s
                in
                  (NONE, Int.max (0, maxD - 1))
                end
            | SOME lE =>
                (case evalE lE of
                   ValLevel (r, h, li) => (SOME (lowerAscii r, lowerAscii h), #depth li)
                 | ValScalar CubeVal.Empty =>
                     let
                       val maxD = List.foldl (fn (tu, mx) =>
                         case List.rev tu of m :: _ => Int.max (mx, #levelDepth (memberItemInfo m)) | [] => mx) 0 s
                     in (NONE, Int.max (0, maxD - 1)) end
                 | _ => raise EvalFail "DrillupLevel: expected level")
          val out =
            List.filter (fn tu =>
              case List.rev tu of
                [] => true
              | m :: _ =>
                  let val okH = case hkOpt of NONE => true | SOME hk => memberItemHierKey m = hk
                  in not okH orelse #levelDepth (memberItemInfo m) <= cutDepth end) s
        in
          ValSet out
        end

      fun evalDrillupMember () : mdx_val =
        let
          val (s1, s2) =
            case argExprs of
              [a, b] => (evalSetArg a, evalSetArg b)
            | _ => raise EvalFail "DrillupMember expects 2 arguments"
          val s2ByHier =
            List.foldl (fn (tu, mp) =>
              List.foldl (fn (m, mp') =>
                case m of
                  DimMember {roleName, hierName, info, isCalc = false, ...} =>
                    let
                      val hk = (lowerAscii roleName, lowerAscii hierName)
                      val prev = Option.getOpt (HierMap.find (mp', hk), IntSet.empty)
                    in
                      HierMap.insert (mp', hk, IntSet.add (prev, #id info))
                    end
                | _ => mp') mp tu) HierMap.empty s2
          fun isDescendantOfAny (m : member_item) : bool =
            case m of
              DimMember {roleName, hierName, info, isCalc = false, ...} =>
                (case HierMap.find (s2ByHier, (lowerAscii roleName, lowerAscii hierName)) of
                   NONE => false
                 | SOME targetIds =>
                     let
                       val sl = getSlot (env, roleName, hierName)
                       val myId = #id info
                       val ancs = CubeDim.ancestors (#hier sl, myId)
                     in
                       List.exists (fn a => a <> myId andalso IntSet.member (targetIds, a)) ancs
                     end)
            | _ => false
        in
          ValSet (List.filter (fn tu => not (List.exists isDescendantOfAny tu)) s1)
        end
    in
      case fUp of
        (* ---- Set Construction & Algebra ---- *)
        "CROSSJOIN" =>
          (case argExprs of
             s1 :: s2 :: rest =>
               let
                 val init = crossJoinSets (env, evalSetArg s1, evalSetArg s2)
                 val res = List.foldl (fn (se, acc) => crossJoinSets (env, acc, evalSetArg se)) init rest
               in
                 ValSet res
               end
           | _ => raise EvalFail "CrossJoin expects at least 2 arguments")

      | "NONEMPTY" =>
          (case argExprs of
             [sE] =>
               let
                 val s = evalSetArg sE
                 val res = List.filter (fn t =>
                   not (CubeVal.isEmpty ((#evalCtxCell env) (overlayTuple (env, ctx, t))))) s
               in
                 ValSet res
               end
           | [sE, msE] =>
               let
                 val s = evalSetArg sE
                 val ms = evalSetArg msE
                 val res = List.filter (fn t =>
                   List.exists (fn t2 =>
                     let val c2 = overlayTuple (env, overlayTuple (env, ctx, t), t2)
                     in not (CubeVal.isEmpty ((#evalCtxCell env) c2)) end) ms) s
               in
                 ValSet res
               end
           | _ => raise EvalFail "NonEmpty expects 1 or 2 arguments")

      | "NONEMPTYCROSSJOIN" =>
          let
            val nArgs = List.length argExprs
            val () = if nArgs < 2 then raise EvalFail "NonEmptyCrossJoin expects at least 2 arguments" else ()
            val lastE = List.last argExprs
            val (setExprs, keepCountOpt) =
              case evalE lastE of
                ValScalar v =>
                  (case CubeVal.toIntOpt v of
                     SOME k =>
                       if k >= 1 andalso k < nArgs then
                         (List.take (argExprs, nArgs - 1), SOME k)
                       else (argExprs, NONE)
                   | NONE => (argExprs, NONE))
              | _ => (argExprs, NONE)
            val sets = List.map (fn e =>
              List.filter (fn t => not (List.exists memberItemIsCalc t)) (evalSetArg e)) setExprs
            val joined =
              case sets of
                s1 :: rest => List.foldl (fn (s2, acc) => crossJoinSets (env, acc, s2)) s1 rest
              | [] => []
            val nonEmp =
              List.filter (fn t =>
                not (CubeVal.isEmpty ((#evalCtxCell env) (overlayTuple (env, ctx, t))))) joined
            val finalSet =
              case keepCountOpt of
                NONE => nonEmp
              | SOME k =>
                  let
                    val keepSets = List.take (sets, Int.min (k, List.length sets))
                    val keepArity =
                      List.foldl (fn (s, acc) =>
                        case s of
                          t :: _ => acc + List.length t
                        | [] => acc) 0 keepSets
                    val projected =
                      List.map (fn t =>
                        if keepArity <= 0 then []
                        else if keepArity >= List.length t then t
                        else List.take (t, keepArity)) nonEmp
                  in
                    dedupTuples projected
                  end
          in
            ValSet finalSet
          end

      | "FILTER" =>
          (case argExprs of
             [sE, pE] =>
               let
                 val s = evalSetArg sE
                 val res = List.filter (fn t =>
                   let
                     val c' = overlayTuple (env, ctx, t)
                     val v = (#evalScalar env) c' pE
                   in
                     cellToBool v
                   end) s
               in
                 ValSet res
               end
           | _ => raise EvalFail "Filter expects 2 arguments")

      | "ORDER" =>
          (case argExprs of
             [sE, byE] => ValSet (orderSet (env, ctx, evalSetArg sE, byE, "ASC"))
           | [sE, byE, fE] => ValSet (orderSet (env, ctx, evalSetArg sE, byE, evalFlag fE))
           | _ => raise EvalFail "Order expects 2 or 3 arguments")

      | "HIERARCHIZE" =>
          (case argExprs of
             [sE] => ValSet (hierarchizeSet (env, evalSetArg sE, false))
           | [sE, fE] => ValSet (hierarchizeSet (env, evalSetArg sE, evalFlag fE = "POST"))
           | _ => raise EvalFail "Hierarchize expects 1 or 2 arguments")

      | "UNION" =>
          (case argExprs of
             s1E :: s2E :: rest =>
               let
                 val (setExprs, allowDup) =
                   if List.null rest then ([s1E, s2E], false)
                   else
                     let val lastE = List.last rest
                     in
                       case lastE of
                         MdxAst.MunRef [MdxAst.SegName f] =>
                           if upperAscii f = "ALL" then (s1E :: s2E :: List.take (rest, List.length rest - 1), true)
                           else if upperAscii f = "DISTINCT" then (s1E :: s2E :: List.take (rest, List.length rest - 1), false)
                           else (argExprs, false)
                       | _ => (argExprs, false)
                     end
                 val combined = List.concat (List.map evalSetArg setExprs)
                 val out = if allowDup then combined else dedupTuples combined
               in
                 checkSetLimit (#limits env, List.length out);
                 ValSet out
               end
           | _ => raise EvalFail "Union expects at least 2 arguments")

      | "INTERSECT" =>
          (case argExprs of
             [s1E, s2E] =>
               let
                 val s1 = evalSetArg s1E
                 val s2 = evalSetArg s2E
                 val s2Keys = List.foldl (fn (t, st) => StringSet.add (st, tupleCanonicalKey t)) StringSet.empty s2
                 val out = dedupTuples (List.filter (fn t => StringSet.member (s2Keys, tupleCanonicalKey t)) s1)
               in
                 ValSet out
               end
           | [s1E, s2E, fE] =>
               let
                 val s1 = evalSetArg s1E
                 val s2 = evalSetArg s2E
                 val allowDup = evalFlag fE = "ALL"
                 val s2Keys = List.foldl (fn (t, st) => StringSet.add (st, tupleCanonicalKey t)) StringSet.empty s2
                 val filtered = List.filter (fn t => StringSet.member (s2Keys, tupleCanonicalKey t)) s1
               in
                 ValSet (if allowDup then filtered else dedupTuples filtered)
               end
           | _ => raise EvalFail "Intersect expects 2 or 3 arguments")

      | "EXCEPT" =>
          (case argExprs of
             [s1E, s2E] =>
               let
                 val s1 = evalSetArg s1E
                 val s2 = evalSetArg s2E
                 val s2Keys = List.foldl (fn (t, st) => StringSet.add (st, tupleCanonicalKey t)) StringSet.empty s2
                 val out = dedupTuples (List.filter (fn t => not (StringSet.member (s2Keys, tupleCanonicalKey t))) s1)
               in
                 ValSet out
               end
           | [s1E, s2E, fE] =>
               let
                 val s1 = evalSetArg s1E
                 val s2 = evalSetArg s2E
                 val allowDup = evalFlag fE = "ALL"
                 val s2Keys = List.foldl (fn (t, st) => StringSet.add (st, tupleCanonicalKey t)) StringSet.empty s2
                 val filtered = List.filter (fn t => not (StringSet.member (s2Keys, tupleCanonicalKey t))) s1
               in
                 ValSet (if allowDup then filtered else dedupTuples filtered)
               end
           | _ => raise EvalFail "Except expects 2 or 3 arguments")

      | "DISTINCT" =>
          (case argExprs of
             [sE] => ValSet (dedupTuples (evalSetArg sE))
           | _ => raise EvalFail "Distinct expects 1 argument")

      | "GENERATE" =>
          let
            val maxLimit = #maxSetSize (#limits env)
            val maxStepsInf = IntInf.max (IntInf.* (IntInf.fromInt maxLimit, IntInf.fromInt 16), IntInf.fromInt 500000)
            fun generateSet (s : mdx_set, expr2 : MdxAst.expr, allowDup : bool) : mdx_set =
              let
                val seenRef = ref StringSet.empty
                val accRef = ref ([] : mdx_set)
                val cntRef = ref 0
                val stepsRef = ref (IntInf.fromInt 0)
                val () =
                  List.app (fn t =>
                    let
                      val c' = overlayTuple (env, ctx, t)
                      val subSet = coerceSetOrRaise (env, c', (#evalExpr env) c' expr2)
                    in
                      List.app (fn subT =>
                        let
                          val st = IntInf.+ (!stepsRef, IntInf.fromInt 1)
                          val () = stepsRef := st
                          val () =
                            if IntInf.> (st, maxStepsInf) then
                              raise EvalFail "Generate exceeded maxSetSize work budget"
                            else ()
                        in
                          if allowDup then
                            (cntRef := !cntRef + 1;
                             if !cntRef > maxLimit then
                               raise EvalFail ("Generate result exceeds maxSetSize " ^ Int.toString maxLimit)
                             else accRef := subT :: (!accRef))
                          else
                            let val k = tupleCanonicalKey subT
                            in
                              if StringSet.member (!seenRef, k) then ()
                              else
                                (seenRef := StringSet.add (!seenRef, k);
                                 cntRef := !cntRef + 1;
                                 if !cntRef > maxLimit then
                                   raise EvalFail ("Generate result exceeds maxSetSize " ^ Int.toString maxLimit)
                                 else accRef := subT :: (!accRef))
                            end
                        end) subSet
                    end) s
              in
                List.rev (!accRef)
              end
          in
            case argExprs of
              [sE, expr2] =>
                let
                  val s = evalSetArg sE
                  val firstIsStr =
                    case s of
                      [] => false
                    | t :: _ =>
                        (case (#evalExpr env) (overlayTuple (env, ctx, t)) expr2 of
                           ValScalar (CubeVal.VString _) => true
                         | _ => false)
                in
                  if firstIsStr then
                    ValScalar (CubeVal.VString (String.concat (List.map (fn t =>
                      CubeVal.toString ((#evalScalar env) (overlayTuple (env, ctx, t)) expr2)) s)))
                  else
                    ValSet (generateSet (s, expr2, false))
                end
            | [sE, expr2, opt3] =>
                let
                  val s = evalSetArg sE
                in
                  case opt3 of
                    MdxAst.MunRef [MdxAst.SegName f] =>
                      if upperAscii f = "ALL" then
                        ValSet (generateSet (s, expr2, true))
                      else raise EvalFail "Generate: unexpected 3rd argument"
                  | _ =>
                      let
                        val v3 = evalE opt3
                        val delim =
                          case v3 of
                            ValScalar sv => CubeVal.toString sv
                          | _ => ""
                        val parts = List.map (fn t =>
                          CubeVal.toString ((#evalScalar env) (overlayTuple (env, ctx, t)) expr2)) s
                      in
                        ValScalar (CubeVal.VString (String.concatWith delim parts))
                      end
                end
            | _ => raise EvalFail "Generate expects 2 or 3 arguments"
          end

      | "EXTRACT" =>
          (case argExprs of
             sE :: hierEs =>
               let
                 val s = evalSetArg sE
                 val targetKeys =
                   List.map (fn he =>
                     case evalE he of
                       ValHierarchy sl => #key sl
                     | ValDimension (rn, _) => #key (defaultSlotForDim (env, rn))
                     | _ => raise EvalFail "Extract expects hierarchy arguments") hierEs
                 fun projTuple (t : mdx_tuple) : mdx_tuple =
                   List.mapPartial (fn hk =>
                     List.find (fn m => memberItemHierKey m = hk) t) targetKeys
                 val out = dedupTuples (List.filter (fn t => List.length t = List.length targetKeys) (List.map projTuple s))
               in
                 ValSet out
               end
           | _ => raise EvalFail "Extract expects at least 2 arguments")

      | "EXISTS" =>
          let
            val (s1E, s2E, mgOpt) =
              case argExprs of
                [a, b] => (a, b, NONE)
              | [a, b, m] => (a, b, SOME (CubeVal.toString (evalS m)))
              | _ => raise EvalFail "Exists expects 2 or 3 arguments"
            val s1 = evalSetArg s1E
            val s2 = evalSetArg s2E
            fun memsCompatible (m1 : member_item, m2 : member_item) : bool =
              if memberItemHierKey m1 = memberItemHierKey m2 then
                case (m1, m2) of
                  (MeasMember {info = i1, ...}, MeasMember {info = i2, ...}) =>
                    lowerAscii (#name i1) = lowerAscii (#name i2)
                | (DimMember {roleName, hierName, info = i1, isCalc = false, ...},
                   DimMember {info = i2, isCalc = false, ...}) =>
                    let val h = #hier (getSlot (env, roleName, hierName))
                    in
                      #id i1 = #id i2
                      orelse List.exists (fn a => a = #id i1) (CubeDim.ancestors (h, #id i2))
                      orelse List.exists (fn a => a = #id i2) (CubeDim.ancestors (h, #id i1))
                    end
                | _ => memberItemSame (m1, m2)
              else true

            fun tuplesCompatible (t1 : mdx_tuple, t2 : mdx_tuple) : bool =
              let
                val sameHierOk =
                  List.all (fn m1 =>
                    List.all (fn m2 => memsCompatible (m1, m2)) t2) t1
              in
                if not sameHierOk then false
                else
                  (* Cross-hierarchy auto-exists within same dimension *)
                  let
                    val combined = t1 @ t2
                    val grouped =
                      List.foldl (fn (item, mp) =>
                        case item of
                          MeasMember _ => mp
                        | DimMember {roleName, hierName, info, isCalc = false, ...} =>
                            let
                              val rl = lowerAscii roleName
                              val prev = Option.getOpt (StringMap.find (mp, rl), [])
                            in
                              StringMap.insert (mp, rl, (hierName, #id info) :: prev)
                            end
                        | _ => mp) StringMap.empty combined
                  in
                    StringMap.foldli (fn (rl, pairs, ok) =>
                      if not ok then false
                      else
                        case pairs of
                          [] => true
                        | [_] => true
                        | _ => CubeDim.autoExistsValid (#dim (defaultSlotForDim (env, rl)), pairs)) true grouped
                  end
              end
            val out =
              List.filter (fn t1 =>
                List.exists (fn t2 => tuplesCompatible (t1, t2)) s2
                andalso
                (case mgOpt of
                   NONE => true
                 | SOME mgNm =>
                     let
                       val mgLow = lowerAscii mgNm
                       val mgMeas =
                         List.find (fn (mg : CubeSchema.measure_group) => lowerAscii (#name mg) = mgLow)
                           (#measureGroups (#schema env))
                     in
                       case mgMeas of
                         NONE => true
                       | SOME mg =>
                           List.exists (fn (md : CubeSchema.measure_def) =>
                             let
                               val c' = overlayTuple (env, ctx, MeasMember {info = measureToMemberInfo (#name md, 0), isCalc = false} :: t1)
                             in
                               not (CubeVal.isEmpty ((#evalCtxCell env) c'))
                             end) (#measures mg)
                     end)) s1
          in
            ValSet out
          end

      | "HEAD" =>
          let
            val (s, n) =
              case argExprs of
                [sE] => (evalSetArg sE, 1)
              | [sE, nE] =>
                  (evalSetArg sE, Option.getOpt (CubeVal.toIntOpt (evalS nE), 0))
              | _ => raise EvalFail "Head expects 1 or 2 arguments"
          in
            if n <= 0 then ValSet []
            else if n >= List.length s then ValSet s
            else ValSet (List.take (s, n))
          end

      | "TAIL" =>
          let
            val (s, n) =
              case argExprs of
                [sE] => (evalSetArg sE, 1)
              | [sE, nE] =>
                  (evalSetArg sE, Option.getOpt (CubeVal.toIntOpt (evalS nE), 0))
              | _ => raise EvalFail "Tail expects 1 or 2 arguments"
            val len = List.length s
          in
            if n <= 0 then ValSet []
            else if n >= len then ValSet s
            else ValSet (List.drop (s, len - n))
          end

      | "SUBSET" =>
          let
            val (s, start, cntOpt) =
              case argExprs of
                [sE, stE] => (evalSetArg sE, Option.getOpt (CubeVal.toIntOpt (evalS stE), 0), NONE)
              | [sE, stE, cE] =>
                  (evalSetArg sE,
                   Option.getOpt (CubeVal.toIntOpt (evalS stE), 0),
                   SOME (Option.getOpt (CubeVal.toIntOpt (evalS cE), 0)))
              | _ => raise EvalFail "Subset expects 2 or 3 arguments"
            val len = List.length s
          in
            if start < 0 orelse start >= len then ValSet []
            else
              let
                val tail = List.drop (s, start)
              in
                case cntOpt of
                  NONE => ValSet tail
                | SOME c =>
                    if c <= 0 then ValSet []
                    else if c >= List.length tail then ValSet tail
                    else ValSet (List.take (tail, c))
              end
          end

      | "TOPCOUNT" =>
          let
            val (s, n, byOpt) =
              case argExprs of
                [sE, nE] => (evalSetArg sE, Option.getOpt (CubeVal.toIntOpt (evalS nE), 0), NONE)
              | [sE, nE, bE] => (evalSetArg sE, Option.getOpt (CubeVal.toIntOpt (evalS nE), 0), SOME bE)
              | _ => raise EvalFail "TopCount expects 2 or 3 arguments"
          in
            if n <= 0 then ValSet []
            else
              let
                val sorted =
                  case byOpt of
                    NONE => s
                  | SOME bE => orderSet (env, ctx, s, bE, "BDESC")
              in
                if n >= List.length sorted then ValSet sorted
                else ValSet (List.take (sorted, n))
              end
          end

      | "BOTTOMCOUNT" =>
          let
            val (s, n, byOpt) =
              case argExprs of
                [sE, nE] => (evalSetArg sE, Option.getOpt (CubeVal.toIntOpt (evalS nE), 0), NONE)
              | [sE, nE, bE] => (evalSetArg sE, Option.getOpt (CubeVal.toIntOpt (evalS nE), 0), SOME bE)
              | _ => raise EvalFail "BottomCount expects 2 or 3 arguments"
          in
            if n <= 0 then ValSet []
            else
              let
                val sorted =
                  case byOpt of
                    NONE => s
                  | SOME bE => orderSet (env, ctx, s, bE, "BASC")
              in
                if n >= List.length sorted then ValSet sorted
                else ValSet (List.take (sorted, n))
              end
          end

      | "TOPPERCENT" =>
          (case argExprs of
             [sE, pctE, bE] =>
               let
                 val s = evalSetArg sE
                 val pct = Option.getOpt (CubeVal.toRealOpt (evalS pctE), 0.0)
                 val scored =
                   List.mapPartial (fn t =>
                     let val v = (#evalScalar env) (overlayTuple (env, ctx, t)) bE
                     in
                       case CubeVal.toRealOpt v of
                         SOME r => if Real.isFinite r then SOME (t, r) else NONE
                       | NONE => NONE
                     end) s
                 val sorted = ListSort.sort (fn ((_, r1), (_, r2)) => Real.compare (r2, r1)) scored
                 val total = List.foldl (fn ((_, r), acc) => acc + r) 0.0 sorted
                 val target = total * (pct / 100.0)
                 fun takeUntil ([], _, acc) = List.rev acc
                   | takeUntil ((t, r) :: rest, cur, acc) =
                       let val next = cur + r
                       in
                         if next >= target then List.rev (t :: acc)
                         else takeUntil (rest, next, t :: acc)
                       end
               in
                 if not (Real.isFinite pct) orelse pct <= 0.0
                    orelse not (Real.isFinite total) orelse total <= 0.0
                    orelse List.null sorted
                 then ValSet []
                 else ValSet (takeUntil (sorted, 0.0, []))
               end
           | _ => raise EvalFail "TopPercent expects 3 arguments")

      | "BOTTOMPERCENT" =>
          (case argExprs of
             [sE, pctE, bE] =>
               let
                 val s = evalSetArg sE
                 val pct = Option.getOpt (CubeVal.toRealOpt (evalS pctE), 0.0)
                 val scored =
                   List.mapPartial (fn t =>
                     let val v = (#evalScalar env) (overlayTuple (env, ctx, t)) bE
                     in
                       case CubeVal.toRealOpt v of
                         SOME r => if Real.isFinite r then SOME (t, r) else NONE
                       | NONE => NONE
                     end) s
                 val sorted = ListSort.sort (fn ((_, r1), (_, r2)) => Real.compare (r1, r2)) scored
                 val total = List.foldl (fn ((_, r), acc) => acc + r) 0.0 sorted
                 val target = total * (pct / 100.0)
                 fun takeUntil ([], _, acc) = List.rev acc
                   | takeUntil ((t, r) :: rest, cur, acc) =
                       let val next = cur + r
                       in
                         if next >= target then List.rev (t :: acc)
                         else takeUntil (rest, next, t :: acc)
                       end
               in
                 if not (Real.isFinite pct) orelse pct <= 0.0
                    orelse not (Real.isFinite total) orelse total <= 0.0
                    orelse List.null sorted
                 then ValSet []
                 else ValSet (takeUntil (sorted, 0.0, []))
               end
           | _ => raise EvalFail "BottomPercent expects 3 arguments")

      | "TOPSUM" =>
          (case argExprs of
             [sE, sumE, bE] =>
               let
                 val s = evalSetArg sE
                 val target = Option.getOpt (CubeVal.toRealOpt (evalS sumE), 0.0)
                 val scored =
                   List.mapPartial (fn t =>
                     let val v = (#evalScalar env) (overlayTuple (env, ctx, t)) bE
                     in
                       case CubeVal.toRealOpt v of
                         SOME r => if Real.isFinite r then SOME (t, r) else NONE
                       | NONE => NONE
                     end) s
                 val sorted = ListSort.sort (fn ((_, r1), (_, r2)) => Real.compare (r2, r1)) scored
                 fun takeUntil ([], _, acc) = List.rev acc
                   | takeUntil ((t, r) :: rest, cur, acc) =
                       let val next = cur + r
                       in
                         if next >= target then List.rev (t :: acc)
                         else takeUntil (rest, next, t :: acc)
                       end
               in
                 if not (Real.isFinite target) orelse target <= 0.0 orelse List.null sorted then ValSet []
                 else ValSet (takeUntil (sorted, 0.0, []))
               end
           | _ => raise EvalFail "TopSum expects 3 arguments")

      | "BOTTOMSUM" =>
          (case argExprs of
             [sE, sumE, bE] =>
               let
                 val s = evalSetArg sE
                 val target = Option.getOpt (CubeVal.toRealOpt (evalS sumE), 0.0)
                 val scored =
                   List.mapPartial (fn t =>
                     let val v = (#evalScalar env) (overlayTuple (env, ctx, t)) bE
                     in
                       case CubeVal.toRealOpt v of
                         SOME r => if Real.isFinite r then SOME (t, r) else NONE
                       | NONE => NONE
                     end) s
                 val sorted = ListSort.sort (fn ((_, r1), (_, r2)) => Real.compare (r1, r2)) scored
                 fun takeUntil ([], _, acc) = List.rev acc
                   | takeUntil ((t, r) :: rest, cur, acc) =
                       let val next = cur + r
                       in
                         if next >= target then List.rev (t :: acc)
                         else takeUntil (rest, next, t :: acc)
                       end
               in
                 if not (Real.isFinite target) orelse target <= 0.0 orelse List.null sorted then ValSet []
                 else ValSet (takeUntil (sorted, 0.0, []))
               end
           | _ => raise EvalFail "BottomSum expects 3 arguments")

      | "VISUALTOTALS" =>
          (case argExprs of
             [sE] => ValSet (applyVisualTotals (env, evalSetArg sE, NONE))
           | [sE, patE] =>
               ValSet (applyVisualTotals (env, evalSetArg sE, SOME (CubeVal.toString (evalS patE))))
           | _ => raise EvalFail "VisualTotals expects 1 or 2 arguments")

      | "STRIPCALCULATEDMEMBERS" =>
          (case argExprs of
             [sE] => ValSet (List.filter (fn t => not (List.exists memberItemIsCalc t)) (evalSetArg sE))
           | _ => raise EvalFail "StripCalculatedMembers expects 1 argument")

      | "ADDCALCULATEDMEMBERS" =>
          (case argExprs of
             [sE] =>
               let
                 val s = evalSetArg sE
                 val hKeys =
                   List.foldl (fn (t, st) =>
                     case t of
                       [m] =>
                         let val hk = memberItemHierKey m
                         in
                           if List.exists (fn k => k = hk) st then st else hk :: st
                         end
                     | _ => st) [] s
                 val extra =
                   List.concat (List.map (fn hk =>
                     if hk = ("measures", "measures") then
                       List.mapPartial (fn (cm : calc_member_entry) =>
                         if lowerAscii (#dimRole cm) = "measures" andalso #visible cm then
                           SOME [calcEntryToMember (env, cm)]
                         else NONE) (#calcMembers env)
                     else
                       let val (rl, hl) = hk
                       in
                         List.mapPartial (fn (cm : calc_member_entry) =>
                           if lowerAscii (#dimRole cm) = rl andalso lowerAscii (#hierName cm) = hl andalso #visible cm then
                             SOME [calcEntryToMember (env, cm)]
                           else NONE) (#calcMembers env)
                       end) hKeys)
               in
                 ValSet (dedupTuples (s @ extra))
               end
           | _ => raise EvalFail "AddCalculatedMembers expects 1 argument")

      | "DRILLDOWNLEVEL" => evalDrilldownLevel ()
      | "DRILLDOWNMEMBER" => evalDrilldownMember false
      | "DRILLUPLEVEL" => evalDrillupLevel ()
      | "DRILLUPMEMBER" => evalDrillupMember ()
      | "TOGGLEDRILLSTATE" => evalDrilldownMember true

      (* ---- Hierarchy & Member Navigation ---- *)
      | "ANCESTOR" =>
          (case argExprs of
             [mE, lvlOrDistE] =>
               (case evalMemberArg mE of
                  NONE => ValScalar CubeVal.Empty
                | SOME (DimMember {roleName, hierName, info, isCalc = false, ...}) =>
                    let
                      val slot = getSlot (env, roleName, hierName)
                      val h = #hier slot
                      val ancs = CubeDim.ancestors (h, #id info)
                    in
                      case evalE lvlOrDistE of
                        ValLevel (_, _, li) =>
                          (case List.find (fn a => #levelDepth (CubeDim.memberById (h, a)) = #depth li) ancs of
                             SOME aid =>
                               if isRoleMemberAllowed (env, slot, aid) then
                                 ValMember (mkDimMember (slot, CubeDim.memberById (h, aid)))
                               else ValScalar CubeVal.Empty
                           | NONE => ValScalar CubeVal.Empty)
                      | ValScalar v =>
                          (case CubeVal.toIntOpt v of
                             SOME dist =>
                               if dist < 0 orelse dist >= List.length ancs then ValScalar CubeVal.Empty
                               else
                                 let val aid = List.nth (ancs, dist)
                                 in
                                   if isRoleMemberAllowed (env, slot, aid) then
                                     ValMember (mkDimMember (slot, CubeDim.memberById (h, aid)))
                                   else ValScalar CubeVal.Empty
                                 end
                           | NONE => raise EvalFail "Ancestor: expected level or integer distance")
                      | _ => raise EvalFail "Ancestor: expected level or integer distance"
                    end
                | _ => ValScalar CubeVal.Empty)
           | _ => raise EvalFail "Ancestor expects 2 arguments")

      | "ANCESTORS" =>
          (case evalFuncCall (env, ctx, "Ancestor", argExprs) of
             ValMember m => ValSet [[m]]
           | _ => ValSet [])

      | "ASCENDANTS" =>
          (case argExprs of
             [mE] =>
               (case evalMemberArg mE of
                  NONE => ValSet []
                | SOME (DimMember {roleName, hierName, info, isCalc = false, ...}) =>
                    let
                      val slot = getSlot (env, roleName, hierName)
                      val h = #hier slot
                      val ancs = CubeDim.ancestors (h, #id info)
                    in
                      ValSet (List.mapPartial (fn aid =>
                        if isMemberVisibleInEnv (env, slot, aid) then
                          SOME [mkDimMember (slot, CubeDim.memberById (h, aid))]
                        else NONE) ancs)
                    end
                | SOME m => ValSet [[m]])
           | _ => raise EvalFail "Ascendants expects 1 argument")

      | "DESCENDANTS" => evalDescendants ()

      | "COUSIN" =>
          (case argExprs of
             [mE, ancE] =>
               (case (evalMemberArg mE, evalMemberArg ancE) of
                  (SOME (DimMember {roleName = r1, hierName = h1, info = i1, isCalc = false, ...}),
                   SOME (DimMember {roleName = r2, hierName = h2, info = i2, isCalc = false, ...})) =>
                    if lowerAscii r1 <> lowerAscii r2 orelse lowerAscii h1 <> lowerAscii h2 then
                      raise EvalFail "Cousin arguments must belong to the same hierarchy"
                    else
                      let
                        val slot = getSlot (env, r1, h1)
                        val h = #hier slot
                        val ancDepth = #levelDepth i2
                        fun childIdx (p : int, c : int) : int =
                          let
                            val chs = CubeDim.children (h, p)
                            val len = Vector.length chs
                            fun go i =
                              if i >= len then ~1
                              else if Vector.sub (chs, i) = c then i
                              else go (i + 1)
                          in go 0 end
                        fun pathTo (cur : int, acc : int list) : int list option =
                          let val curD = #levelDepth (CubeDim.memberById (h, cur))
                          in
                            if curD = ancDepth then SOME acc
                            else if curD < ancDepth then NONE
                            else
                              case CubeDim.parent (h, cur) of
                                NONE => NONE
                              | SOME p => pathTo (p, childIdx (p, cur) :: acc)
                          end
                        fun walk (cur : int, []) = SOME cur
                          | walk (cur : int, idx :: rest) =
                              let val chs = CubeDim.children (h, cur)
                              in
                                if idx < 0 orelse idx >= Vector.length chs then NONE
                                else walk (Vector.sub (chs, idx), rest)
                              end
                      in
                        case pathTo (#id i1, []) of
                          NONE => ValScalar CubeVal.Empty
                        | SOME path =>
                            (case walk (#id i2, path) of
                               NONE => ValScalar CubeVal.Empty
                             | SOME tid =>
                                 if isRoleMemberAllowed (env, slot, tid) then
                                   ValMember (mkDimMember (slot, CubeDim.memberById (h, tid)))
                                 else ValScalar CubeVal.Empty)
                      end
                | _ => ValScalar CubeVal.Empty)
           | _ => raise EvalFail "Cousin expects 2 arguments")

      | "LINKMEMBER" =>
          (case argExprs of
             [mE, hE] =>
               (case (evalMemberArg mE, evalE hE) of
                  (SOME m, ValHierarchy targetSlot) =>
                    let
                      val info = memberItemInfo m
                      val th = #hier targetSlot
                      val depthOpt = SOME (#levelDepth info)
                      fun finishOpt (opt : CubeDim.member_info option) : mdx_val =
                        case opt of
                          NONE => ValScalar CubeVal.Empty
                        | SOME ti =>
                            if isRoleMemberAllowed (env, targetSlot, #id ti) then
                              ValMember (mkDimMember (targetSlot, ti))
                            else ValScalar CubeVal.Empty
                    in
                      case CubeDim.memberByKey (th, depthOpt, #key info) of
                        SOME ti => finishOpt (SOME ti)
                      | NONE =>
                          (case CubeDim.memberByKey (th, NONE, #key info) of
                             SOME ti => finishOpt (SOME ti)
                           | NONE =>
                               let
                                 val nl = lowerAscii (#name info)
                                 val all = CubeDim.allMembers th
                                 val len = Vector.length all
                                 fun findN i =
                                   if i >= len then NONE
                                   else
                                     let val mi = Vector.sub (all, i)
                                     in if lowerAscii (#name mi) = nl then SOME mi else findN (i + 1) end
                               in
                                 finishOpt (findN 0)
                               end)
                    end
                | (SOME m, ValDimension (rn, _)) =>
                    evalFuncCall (env, ctx, "LinkMember",
                      [mE, MdxAst.MunRef [MdxAst.SegName (#roleName (defaultSlotForDim (env, rn))),
                                           MdxAst.SegName (#hierName (defaultSlotForDim (env, rn)))]])
                | _ => ValScalar CubeVal.Empty)
           | _ => raise EvalFail "LinkMember expects 2 arguments")

      | "MEMBERS" =>
          (case argExprs of
             [sE] =>
               let
                 val str = CubeVal.toString (evalS sE)
                 val segs = MdxParse.parseMun str
                   handle MdxParse.SyntaxError {message, ...} => raise EvalFail message
               in
                 case resolveMun (env, ctx, segs) of
                   v as ValMember _ => v
                 | v as ValHierarchy _ => evalDotProp (env, ctx, v, "MEMBERS")
                 | v as ValLevel _ => evalDotProp (env, ctx, v, "MEMBERS")
                 | v as ValDimension _ => evalDotProp (env, ctx, v, "MEMBERS")
                 | v => v
               end
           | _ => raise EvalFail "Members expects 1 string argument")

      | "LEAVES" =>
          let
            val mOpt =
              case argExprs of
                [] =>
                  (case #slots env of
                     sl :: _ => SOME (currentMemberForSlot (env, ctx, sl))
                   | [] => NONE)
              | [mE] => evalMemberArg mE
              | _ => raise EvalFail "Leaves expects 0 or 1 argument"
          in
            case mOpt of
              SOME (DimMember {roleName, hierName, info, isCalc = false, ...}) =>
                let
                  val slot = getSlot (env, roleName, hierName)
                  val h = #hier slot
                  val lvs = CubeDim.leaves (h, #id info)
                in
                  ValSet (Vector.foldr (fn ((lid, _), acc) =>
                    if isMemberVisibleInEnv (env, slot, lid) then
                      [mkDimMember (slot, CubeDim.memberById (h, lid))] :: acc
                    else acc) [] lvs)
                end
            | _ => ValSet []
          end

      (* ---- Calendar & Time Intelligence (10) ---- *)
      | "YTD" => evalPeriodToDate (SOME CubeDim.TimeYears)
      | "QTD" => evalPeriodToDate (SOME CubeDim.TimeQuarters)
      | "MTD" => evalPeriodToDate (SOME CubeDim.TimeMonths)
      | "WTD" => evalPeriodToDate (SOME CubeDim.TimeWeeks)
      | "PERIODSTODATE" => evalPeriodToDate NONE

      | "PARALLELPERIOD" =>
          let
            val (lvlOpt, lagN, memOpt) =
              case argExprs of
                [] => (NONE, 1, NONE)
              | [lE] => (SOME lE, 1, NONE)
              | [lE, nE] =>
                  (SOME lE, Option.getOpt (CubeVal.toIntOpt (evalS nE), 1), NONE)
              | [lE, nE, mE] =>
                  (SOME lE, Option.getOpt (CubeVal.toIntOpt (evalS nE), 1), SOME mE)
              | _ => raise EvalFail "ParallelPeriod expects 0..3 arguments"
            val mItem =
              case memOpt of
                SOME mE =>
                  (case evalMemberArg mE of
                     SOME m => m
                   | NONE => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
              | NONE =>
                  (case lvlOpt of
                     SOME lE =>
                       (case evalE lE of
                          ValLevel (r, h, _) => currentMemberForSlot (env, ctx, getSlot (env, r, h))
                        | _ => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
                   | NONE => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
          in
            case mItem of
              DimMember {roleName, hierName, info, isCalc = false, ...} =>
                let
                  val slot = getSlot (env, roleName, hierName)
                  val h = #hier slot
                  val ancD =
                    case lvlOpt of
                      NONE => Int.max (0, #levelDepth info - 1)
                    | SOME lE =>
                        (case evalE lE of
                           ValLevel (_, _, li) => #depth li
                         | ValScalar CubeVal.Empty => Int.max (0, #levelDepth info - 1)
                         | _ => raise EvalFail "ParallelPeriod: expected level")
                in
                  case CubeDim.parallelPeriod (h, ancD, lagN, #id info) of
                    SOME tid =>
                      if isRoleMemberAllowed (env, slot, tid) then
                        ValMember (mkDimMember (slot, CubeDim.memberById (h, tid)))
                      else ValScalar CubeVal.Empty
                  | NONE => ValScalar CubeVal.Empty
                end
            | _ => ValScalar CubeVal.Empty
          end

      | "OPENINGPERIOD" =>
          let
            val (lvlOpt, memOpt) =
              case argExprs of
                [] => (NONE, NONE)
              | [lE] => (SOME lE, NONE)
              | [lE, mE] => (SOME lE, SOME mE)
              | _ => raise EvalFail "OpeningPeriod expects 0..2 arguments"
            val mItem =
              case memOpt of
                SOME mE =>
                  (case evalMemberArg mE of
                     SOME m => m
                   | NONE => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
              | NONE =>
                  (case lvlOpt of
                     SOME lE =>
                       (case evalE lE of
                          ValLevel (r, h, _) =>
                            let val sl = getSlot (env, r, h)
                            in mkDimMember (sl, CubeDim.memberById (#hier sl, #defaultId sl)) end
                        | _ => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
                   | NONE => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
          in
            case mItem of
              DimMember {roleName, hierName, info, isCalc = false, ...} =>
                let
                  val slot = getSlot (env, roleName, hierName)
                  val h = #hier slot
                  val td =
                    case lvlOpt of
                      NONE => #levelDepth info + 1
                    | SOME lE =>
                        (case evalE lE of
                           ValLevel (_, _, li) => #depth li
                         | ValScalar CubeVal.Empty => #levelDepth info + 1
                         | _ => raise EvalFail "OpeningPeriod: expected level")
                  val desc = CubeDim.descendants (h, #id info, SOME td)
                  val len = Vector.length desc
                  fun findFirst i =
                    if i >= len then ValScalar CubeVal.Empty
                    else
                      let val id = Vector.sub (desc, i)
                      in
                        if isMemberVisibleInEnv (env, slot, id) then
                          ValMember (mkDimMember (slot, CubeDim.memberById (h, id)))
                        else findFirst (i + 1)
                      end
                in
                  findFirst 0
                end
            | _ => ValScalar CubeVal.Empty
          end

      | "CLOSINGPERIOD" =>
          let
            val (lvlOpt, memOpt) =
              case argExprs of
                [] => (NONE, NONE)
              | [lE] => (SOME lE, NONE)
              | [lE, mE] => (SOME lE, SOME mE)
              | _ => raise EvalFail "ClosingPeriod expects 0..2 arguments"
            val mItem =
              case memOpt of
                SOME mE =>
                  (case evalMemberArg mE of
                     SOME m => m
                   | NONE => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
              | NONE =>
                  (case lvlOpt of
                     SOME lE =>
                       (case evalE lE of
                          ValLevel (r, h, _) =>
                            let val sl = getSlot (env, r, h)
                            in mkDimMember (sl, CubeDim.memberById (#hier sl, #defaultId sl)) end
                        | _ => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
                   | NONE => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
          in
            case mItem of
              DimMember {roleName, hierName, info, isCalc = false, ...} =>
                let
                  val slot = getSlot (env, roleName, hierName)
                  val h = #hier slot
                  val td =
                    case lvlOpt of
                      NONE => #levelDepth info + 1
                    | SOME lE =>
                        (case evalE lE of
                           ValLevel (_, _, li) => #depth li
                         | ValScalar CubeVal.Empty => #levelDepth info + 1
                         | _ => raise EvalFail "ClosingPeriod: expected level")
                  val desc = CubeDim.descendants (h, #id info, SOME td)
                  val len = Vector.length desc
                  fun findLast i =
                    if i < 0 then ValScalar CubeVal.Empty
                    else
                      let val id = Vector.sub (desc, i)
                      in
                        if isMemberVisibleInEnv (env, slot, id) then
                          ValMember (mkDimMember (slot, CubeDim.memberById (h, id)))
                        else findLast (i - 1)
                      end
                in
                  findLast (len - 1)
                end
            | _ => ValScalar CubeVal.Empty
          end

      | "LASTPERIODS" =>
          let
            val (n, memOpt) =
              case argExprs of
                [nE] => (Option.getOpt (CubeVal.toIntOpt (evalS nE), 0), NONE)
              | [nE, mE] => (Option.getOpt (CubeVal.toIntOpt (evalS nE), 0), SOME mE)
              | _ => raise EvalFail "LastPeriods expects 1 or 2 arguments"
            val mItem =
              case memOpt of
                SOME mE =>
                  (case evalMemberArg mE of
                     SOME m => m
                   | NONE => currentMemberForSlot (env, ctx, defaultTimeSlot ()))
              | NONE => currentMemberForSlot (env, ctx, defaultTimeSlot ())
          in
            if n = 0 then ValSet []
            else
              case mItem of
                DimMember {roleName, hierName, info, isCalc = false, ...} =>
                  let
                    val slot = getSlot (env, roleName, hierName)
                    val h = #hier slot
                    val id = #id info
                  in
                    if n > 0 then
                      let
                        fun collect (k, acc) =
                          if k < 0 then List.rev acc
                          else
                            case CubeDim.lag (h, id, k) of
                              NONE => collect (k - 1, acc)
                            | SOME tid =>
                                if isMemberVisibleInEnv (env, slot, tid) then
                                  collect (k - 1, [mkDimMember (slot, CubeDim.memberById (h, tid))] :: acc)
                                else collect (k - 1, acc)
                      in
                        ValSet (collect (n - 1, []))
                      end
                    else
                      let
                        val cnt = ~n
                        fun collect (k, acc) =
                          if k >= cnt then List.rev acc
                          else
                            case CubeDim.lag (h, id, ~k) of
                              NONE => collect (k + 1, acc)
                            | SOME tid =>
                                if isMemberVisibleInEnv (env, slot, tid) then
                                  collect (k + 1, [mkDimMember (slot, CubeDim.memberById (h, tid))] :: acc)
                                else collect (k + 1, acc)
                      in
                        ValSet (collect (0, []))
                      end
                  end
              | _ => ValSet []
          end

      | "PERIODSBETWEEN" =>
          (case argExprs of
             [m1E, m2E] => evalBinOp (env, ctx, MdxAst.BinRange, m1E, m2E)
           | _ => raise EvalFail "PeriodsBetween expects 2 arguments")

      (* ---- Aggregation & Statistical (18, lib/math Stats) ---- *)
      | "SUM" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "Sum expects 1 or 2 arguments"
          in
            ValScalar (sumCellVals (collectNumericValues (env, ctx, s, nOpt)))
          end

      | "AGGREGATE" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "Aggregate expects 1 or 2 arguments"
          in
            case nOpt of
              SOME _ => ValScalar (sumCellVals (collectNumericValues (env, ctx, s, nOpt)))
            | NONE =>
                let
                  val mName =
                    let
                      val foundInSet =
                        List.find (fn t => List.exists (fn MeasMember _ => true | _ => false) t) s
                    in
                      case foundInSet of
                        SOME t =>
                          (case List.find (fn MeasMember _ => true | _ => false) t of
                             SOME (MeasMember {info, ...}) => #name info
                           | _ => #measName ctx)
                      | NONE => #measName ctx
                    end
                  val aggKind =
                    case StringMap.find (#measMap env, lowerAscii mName) of
                      SOME (md, _) => #aggKind md
                    | NONE => CubeSchema.AggSum
                  val vs = collectNumericValues (env, ctx, s, NONE)
                in
                  ValScalar (
                    case aggKind of
                      CubeSchema.AggMin => minCellVals vs
                    | CubeSchema.AggMax => maxCellVals vs
                    | CubeSchema.AggAvg => avgCellVals vs
                    | CubeSchema.AggAvgOfChildren => avgCellVals vs
                    | _ => sumCellVals vs)
                end
          end

      | "AVG" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "Avg expects 1 or 2 arguments"
          in
            ValScalar (avgCellVals (collectNumericValues (env, ctx, s, nOpt)))
          end

      | "MIN" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "Min expects 1 or 2 arguments"
          in
            ValScalar (minCellVals (collectNumericValues (env, ctx, s, nOpt)))
          end

      | "MAX" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "Max expects 1 or 2 arguments"
          in
            ValScalar (maxCellVals (collectNumericValues (env, ctx, s, nOpt)))
          end

      | "COUNT" =>
          let
            val (s, excludeEmpty) =
              case argExprs of
                [sE] => (evalSetArg sE, false)
              | [sE, fE] => (evalSetArg sE, evalFlag fE = "EXCLUDEEMPTY")
              | _ => raise EvalFail "Count expects 1 or 2 arguments"
            val cnt =
              if not excludeEmpty then List.length s
              else
                List.length (List.filter (fn t =>
                  not (CubeVal.isEmpty ((#evalCtxCell env) (overlayTuple (env, ctx, t))))) s)
          in
            ValScalar (CubeVal.VInt64 (Int64.fromInt cnt))
          end

      | "DISTINCTCOUNT" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "DistinctCount expects 1 or 2 arguments"
            fun valDistinctKey (v : CubeVal.cell_val) : string option =
              case v of
                CubeVal.Empty => NONE
              | CubeVal.VError e => raise EvalFail (CubeVal.errorTag e)
              | CubeVal.VBool b => SOME (if b then "B:1" else "B:0")
              | CubeVal.VString str => SOME ("S:" ^ str)
              | CubeVal.VDate d => SOME ("D:" ^ CalendarFormat.toIsoDate d)
              | CubeVal.VInt64 i => SOME ("N:" ^ Rational.toString (Rational.fromIntInf (Int64.toLarge i)))
              | CubeVal.VRational q => SOME ("N:" ^ Rational.toString q)
              | CubeVal.VReal r =>
                  if Real.isNan r then NONE
                  else
                    (case Rational.fromRealExact r of
                       SOME q => SOME ("N:" ^ Rational.toString q)
                     | NONE => SOME ("R:" ^ Real.toString r))
            val seen =
              List.foldl (fn (t, st) =>
                let
                  val c' = overlayTuple (env, ctx, t)
                  val v =
                    case nOpt of
                      SOME e => (#evalScalar env) c' e
                    | NONE => (#evalCtxCell env) c'
                in
                  case valDistinctKey v of
                    NONE => st
                  | SOME k => StringSet.add (st, k)
                end) StringSet.empty s
          in
            ValScalar (CubeVal.VInt64 (Int64.fromInt (StringSet.size seen)))
          end

      | "MEDIAN" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "Median expects 1 or 2 arguments"
            val rs = collectFiniteReals (env, ctx, s, nOpt)
          in
            ValScalar (
              if List.null rs then CubeVal.Empty
              else wrapStatsOp (fn () => CubeVal.VReal (#median (Stats.summarize (Vector.fromList rs)))))
          end

      | "STDDEV" => evalFuncCall (env, ctx, "STDEV", argExprs)
      | "STDEV" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "Stddev expects 1 or 2 arguments"
            val rs = collectFiniteReals (env, ctx, s, nOpt)
          in
            ValScalar (
              if List.length rs < 2 then CubeVal.Empty
              else wrapStatsOp (fn () => CubeVal.VReal (#sd (Stats.summarize (Vector.fromList rs)))))
          end

      | "STDDEVP" => evalFuncCall (env, ctx, "STDEVP", argExprs)
      | "STDEVP" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "StddevP expects 1 or 2 arguments"
            val rs = collectFiniteReals (env, ctx, s, nOpt)
            val n = List.length rs
          in
            ValScalar (
              if n = 0 then CubeVal.Empty
              else if n = 1 then CubeVal.VReal 0.0
              else wrapStatsOp (fn () =>
                let
                  val vSample = #variance (Stats.summarize (Vector.fromList rs))
                  val vPop = Real.max (0.0, vSample * Real.fromInt (n - 1) / Real.fromInt n)
                in
                  CubeVal.VReal (Math.sqrt vPop)
                end))
          end

      | "VAR" => evalFuncCall (env, ctx, "VARIANCE", argExprs)
      | "VARIANCE" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "Var expects 1 or 2 arguments"
            val rs = collectFiniteReals (env, ctx, s, nOpt)
          in
            ValScalar (
              if List.length rs < 2 then CubeVal.Empty
              else wrapStatsOp (fn () => CubeVal.VReal (#variance (Stats.summarize (Vector.fromList rs)))))
          end

      | "VARP" =>
          let
            val (s, nOpt) =
              case argExprs of
                [sE] => (evalSetArg sE, NONE)
              | [sE, nE] => (evalSetArg sE, SOME nE)
              | _ => raise EvalFail "VarP expects 1 or 2 arguments"
            val rs = collectFiniteReals (env, ctx, s, nOpt)
            val n = List.length rs
          in
            ValScalar (
              if n = 0 then CubeVal.Empty
              else if n = 1 then CubeVal.VReal 0.0
              else wrapStatsOp (fn () =>
                let val vSample = #variance (Stats.summarize (Vector.fromList rs))
                in CubeVal.VReal (vSample * Real.fromInt (n - 1) / Real.fromInt n) end))
          end

      | "PERCENTILE" =>
          (case argExprs of
             [sE, vE, pE] =>
               let
                 val s = evalSetArg sE
                 val rs = collectFiniteReals (env, ctx, s, SOME vE)
                 val pOpt = CubeVal.toRealOpt (evalS pE)
               in
                 ValScalar (
                   if List.null rs then CubeVal.Empty
                   else
                     case pOpt of
                       NONE => CubeVal.VError (CubeVal.TypeError "Percentile requires numeric percent")
                     | SOME p =>
                         if not (Real.isFinite p) orelse p < 0.0 orelse p > 100.0 then
                           CubeVal.VError (CubeVal.EvalError "Percentile must be in [0, 100]")
                         else
                           wrapStatsOp (fn () =>
                             CubeVal.VReal (Stats.quantile Stats.R7 (Vector.fromList rs, p / 100.0))))
               end
           | _ => raise EvalFail "Percentile expects 3 arguments")

      | "RANK" =>
          let
            val (tE, sE, byOpt) =
              case argExprs of
                [tE, sE] => (tE, sE, NONE)
              | [tE, sE, bE] => (tE, sE, SOME bE)
              | _ => raise EvalFail "Rank expects 2 or 3 arguments"
            val targetT =
              case coerceToTuple (evalE tE) of
                SOME t => t
              | NONE => raise EvalFail "Rank: expected tuple or member as 1st argument"
            val s = evalSetArg sE
          in
            ValScalar (
              case byOpt of
                NONE =>
                  let
                    fun findIdx (_, []) = 0
                      | findIdx (i, t :: rest) =
                          if tupleSame (t, targetT) then i else findIdx (i + 1, rest)
                  in
                    CubeVal.VInt64 (Int64.fromInt (findIdx (1, s)))
                  end
              | SOME bE =>
                  let
                    val inSet = List.exists (fn t => tupleSame (t, targetT)) s
                  in
                    if not inSet then CubeVal.VInt64 (0 : Int64.int)
                    else
                      let
                        val tv = (#evalScalar env) (overlayTuple (env, ctx, targetT)) bE
                      in
                        case tv of
                          CubeVal.VError err => CubeVal.VError err
                        | _ =>
                            let
                              val betterCount =
                                List.foldl (fn (t, acc) =>
                                  let val v = (#evalScalar env) (overlayTuple (env, ctx, t)) bE
                                  in
                                    case mdxCompareVals (v, tv) of
                                      SOME GREATER => acc + 1
                                    | _ => acc
                                  end) 0 s
                            in
                              CubeVal.VInt64 (Int64.fromInt (1 + betterCount))
                            end
                      end
                  end)
          end

      | "LINREGSLOPE" =>
          (case argExprs of
             [sE, yE, xE] =>
               let
                 val s = evalSetArg sE
                 val (xs, ys) = collectPairedFiniteReals (env, ctx, s, yE, xE)
                 val n = List.length xs
               in
                 ValScalar (
                   if n < 2 then CubeVal.Empty
                   else if n = 2 then
                     (case (xs, ys) of
                        ([x0, x1], [y0, y1]) =>
                          if Real.== (x0, x1) then CubeVal.Empty
                          else CubeVal.VReal ((y1 - y0) / (x1 - x0))
                      | _ => CubeVal.Empty)
                   else
                     wrapStatsOp (fn () =>
                       CubeVal.VReal (#slope (Stats.ols (Vector.fromList xs, Vector.fromList ys)))))
               end
           | _ => raise EvalFail "LinRegSlope expects 3 arguments")

      | "LINREGINTERCEPT" =>
          (case argExprs of
             [sE, yE, xE] =>
               let
                 val s = evalSetArg sE
                 val (xs, ys) = collectPairedFiniteReals (env, ctx, s, yE, xE)
                 val n = List.length xs
               in
                 ValScalar (
                   if n < 2 then CubeVal.Empty
                   else if n = 2 then
                     (case (xs, ys) of
                        ([x0, x1], [y0, y1]) =>
                          if Real.== (x0, x1) then CubeVal.Empty
                          else
                            let val sl = (y1 - y0) / (x1 - x0)
                            in CubeVal.VReal (y0 - sl * x0) end
                      | _ => CubeVal.Empty)
                   else
                     wrapStatsOp (fn () =>
                       CubeVal.VReal (#intercept (Stats.ols (Vector.fromList xs, Vector.fromList ys)))))
               end
           | _ => raise EvalFail "LinRegIntercept expects 3 arguments")

      | "LINREGR2" =>
          (case argExprs of
             [sE, yE, xE] =>
               let
                 val s = evalSetArg sE
                 val (xs, ys) = collectPairedFiniteReals (env, ctx, s, yE, xE)
                 val n = List.length xs
               in
                 ValScalar (
                   if n < 2 then CubeVal.Empty
                   else if n = 2 then
                     (case xs of
                        [x0, x1] => if Real.== (x0, x1) then CubeVal.Empty else CubeVal.VReal 1.0
                      | _ => CubeVal.Empty)
                   else
                     wrapStatsOp (fn () =>
                       CubeVal.VReal (#rSquared (Stats.ols (Vector.fromList xs, Vector.fromList ys)))))
               end
           | _ => raise EvalFail "LinRegR2 expects 3 arguments")

      | "LINREGPOINT" =>
          (case argExprs of
             [xValE, sE, yE, xE] =>
               let
                 val xValOpt = CubeVal.toRealOpt (evalS xValE)
                 val s = evalSetArg sE
                 val (xs, ys) = collectPairedFiniteReals (env, ctx, s, yE, xE)
                 val n = List.length xs
               in
                 ValScalar (
                   case xValOpt of
                     NONE => CubeVal.Empty
                   | SOME xv =>
                       if not (Real.isFinite xv) then CubeVal.VError CubeVal.Overflow
                       else if n < 2 then CubeVal.Empty
                       else if n = 2 then
                         (case (xs, ys) of
                            ([x0, x1], [y0, y1]) =>
                              if Real.== (x0, x1) then CubeVal.Empty
                              else
                                let
                                  val sl = (y1 - y0) / (x1 - x0)
                                  val ic = y0 - sl * x0
                                in
                                  CubeVal.VReal (ic + sl * xv)
                                end
                          | _ => CubeVal.Empty)
                       else
                         wrapStatsOp (fn () =>
                           let val fit = Stats.ols (Vector.fromList xs, Vector.fromList ys)
                           in CubeVal.VReal (#mean (#predict fit xv)) end))
               end
           | _ => raise EvalFail "LinRegPoint expects 4 arguments")

      | "LINREGVARIANCE" =>
          (case argExprs of
             [sE, yE, xE] =>
               let
                 val s = evalSetArg sE
                 val (xs, ys) = collectPairedFiniteReals (env, ctx, s, yE, xE)
                 val n = List.length xs
               in
                 ValScalar (
                   if n < 3 then
                     (case xs of
                        [x0, x1] => if Real.== (x0, x1) then CubeVal.Empty else CubeVal.VReal 0.0
                      | _ => CubeVal.Empty)
                   else
                     wrapStatsOp (fn () =>
                       let val fit = Stats.ols (Vector.fromList xs, Vector.fromList ys)
                           val se = #residualSe fit
                       in CubeVal.VReal (se * se) end))
               end
           | _ => raise EvalFail "LinRegVariance expects 3 arguments")

      | "CORRELATION" =>
          (case argExprs of
             [sE, yE, xE] =>
               let
                 val s = evalSetArg sE
                 val (xs, ys) = collectPairedFiniteReals (env, ctx, s, yE, xE)
               in
                 ValScalar (
                   if List.length xs < 2 then CubeVal.Empty
                   else wrapStatsOp (fn () =>
                     CubeVal.VReal (Stats.corPearson (Vector.fromList xs, Vector.fromList ys))))
               end
           | _ => raise EvalFail "Correlation expects 3 arguments")

      | "COVARIANCE" =>
          (case argExprs of
             [sE, yE, xE] =>
               let
                 val s = evalSetArg sE
                 val (xs, ys) = collectPairedFiniteReals (env, ctx, s, yE, xE)
                 val n = List.length xs
               in
                 ValScalar (
                   if n < 1 then CubeVal.Empty
                   else if n = 1 then CubeVal.VReal 0.0
                   else
                     wrapStatsOp (fn () =>
                       let
                         val mat = Stats.covMatrix (Vector.fromList [Vector.fromList xs, Vector.fromList ys])
                         val covSample = RealVector.sub (Vector.sub (mat, 0), 1)
                         val covPop = covSample * Real.fromInt (n - 1) / Real.fromInt n
                       in
                         CubeVal.VReal covPop
                       end))
               end
           | _ => raise EvalFail "Covariance expects 3 arguments")

      | "COVARIANCEN" =>
          (case argExprs of
             [sE, yE, xE] =>
               let
                 val s = evalSetArg sE
                 val (xs, ys) = collectPairedFiniteReals (env, ctx, s, yE, xE)
                 val n = List.length xs
               in
                 ValScalar (
                   if n < 2 then CubeVal.Empty
                   else
                     wrapStatsOp (fn () =>
                       let
                         val mat = Stats.covMatrix (Vector.fromList [Vector.fromList xs, Vector.fromList ys])
                       in
                         CubeVal.VReal (RealVector.sub (Vector.sub (mat, 0), 1))
                       end))
               end
           | _ => raise EvalFail "CovarianceN expects 3 arguments")

      (* ---- Logical, Numeric, String & Metadata ---- *)
      | "COALESCEEMPTY" =>
          let
            fun pick [] = CubeVal.Empty
              | pick (e :: rest) =
                  let val v = evalS e
                  in
                    case v of
                      CubeVal.Empty => pick rest
                    | _ => v
                  end
          in
            ValScalar (pick argExprs)
          end

      | "ISEMPTY" =>
          (case argExprs of
             [e] => ValScalar (CubeVal.VBool (CubeVal.isEmpty (evalS e)))
           | _ => raise EvalFail "IsEmpty expects 1 argument")

      | "ISERROR" =>
          (case argExprs of
             [e] => ValScalar (CubeVal.VBool (CubeVal.isError (evalS e)))
           | _ => raise EvalFail "IsError expects 1 argument")

      | "ISANCESTOR" =>
          (case argExprs of
             [m1E, m2E] =>
               ValScalar (CubeVal.VBool (
                 case (evalMemberArg m1E, evalMemberArg m2E) of
                   (SOME (DimMember {roleName = r1, hierName = h1, info = i1, isCalc = false, ...}),
                    SOME (DimMember {roleName = r2, hierName = h2, info = i2, isCalc = false, ...})) =>
                     lowerAscii r1 = lowerAscii r2
                     andalso lowerAscii h1 = lowerAscii h2
                     andalso #id i1 <> #id i2
                     andalso List.exists (fn a => a = #id i1) (CubeDim.ancestors (#hier (getSlot (env, r1, h1)), #id i2))
                 | _ => false))
           | _ => raise EvalFail "IsAncestor expects 2 arguments")

      | "ISLEAF" =>
          (case argExprs of
             [mE] =>
               ValScalar (CubeVal.VBool (
                 case evalMemberArg mE of
                   SOME m => #isLeaf (memberItemInfo m)
                 | NONE => false))
           | _ => raise EvalFail "IsLeaf expects 1 argument")

      | "ISSIBLING" =>
          (case argExprs of
             [m1E, m2E] =>
               ValScalar (CubeVal.VBool (
                 case (evalMemberArg m1E, evalMemberArg m2E) of
                   (SOME (DimMember {roleName = r1, hierName = h1, info = i1, isCalc = false, ...}),
                    SOME (DimMember {roleName = r2, hierName = h2, info = i2, isCalc = false, ...})) =>
                     lowerAscii r1 = lowerAscii r2
                     andalso lowerAscii h1 = lowerAscii h2
                     andalso #parent i1 = #parent i2
                 | (SOME m1, SOME m2) => memberItemSame (m1, m2)
                 | _ => false))
           | _ => raise EvalFail "IsSibling expects 2 arguments")

      | "ISGENERATION" =>
          (case argExprs of
             [mE, gE] =>
               let
                 val genN = Option.getOpt (CubeVal.toIntOpt (evalS gE), ~1)
               in
                 ValScalar (CubeVal.VBool (
                   case evalMemberArg mE of
                     SOME (DimMember {roleName, hierName, info, isCalc = false, ...}) =>
                       let
                         val sl = getSlot (env, roleName, hierName)
                         val h = #hier sl
                         val myId = #id info
                         val maxD =
                           if #isLeaf info then #levelDepth info
                           else
                             Vector.foldl (fn (did, mx) =>
                               Int.max (mx, #levelDepth (CubeDim.memberById (h, did))))
                               (#levelDepth info) (CubeDim.descendants (h, myId, NONE))
                       in
                         (maxD - #levelDepth info) = genN
                       end
                   | _ => false))
               end
           | _ => raise EvalFail "IsGeneration expects 2 arguments")

      | "ABS" =>
          (case argExprs of
             [e] =>
               let val v = evalS e
               in
                 ValScalar (
                   case v of
                     CubeVal.Empty => CubeVal.Empty
                   | CubeVal.VError err => CubeVal.VError err
                   | CubeVal.VInt64 i => (CubeVal.VInt64 (Int64.abs i) handle General.Overflow => CubeVal.VError CubeVal.Overflow)
                   | CubeVal.VRational q => CubeVal.VRational (Rational.abs q)
                   | CubeVal.VReal r =>
                       if Real.isFinite r then CubeVal.VReal (Real.abs r)
                       else CubeVal.VError CubeVal.Overflow
                   | _ => CubeVal.VError (CubeVal.TypeError "Abs expects numeric argument"))
               end
           | _ => raise EvalFail "Abs expects 1 argument")

      | "ROUND" =>
          let
            val (vE, dEOpt) =
              case argExprs of
                [vE] => (vE, NONE)
              | [vE, dE] => (vE, SOME dE)
              | _ => raise EvalFail "Round expects 1 or 2 arguments"
            val v = evalS vE
            val digits =
              case dEOpt of
                NONE => 0
              | SOME dE => Option.getOpt (CubeVal.toIntOpt (evalS dE), 0)
            fun pow10 (k : int) : IntInf.int =
              let
                fun go (base, exp, acc) =
                  if exp <= 0 then acc
                  else
                    let
                      val acc' = if exp mod 2 = 1 then IntInf.* (acc, base) else acc
                    in
                      go (IntInf.* (base, base), exp div 2, acc')
                    end
              in
                go (IntInf.fromInt 10, k, IntInf.fromInt 1)
              end
          in
            ValScalar (
              case v of
                CubeVal.Empty => CubeVal.Empty
              | CubeVal.VError err => CubeVal.VError err
              | CubeVal.VInt64 i =>
                  if digits >= 0 then v
                  else if digits <= ~20 then CubeVal.VInt64 (Int64.fromInt 0)
                  else
                    let
                      val scale = pow10 (~digits)
                      val rInt = IntInf.* (Rational.round (Rational.make (Int64.toLarge i, scale)), scale)
                    in
                      CubeVal.VInt64 (Int64.fromLarge rInt)
                      handle General.Overflow => CubeVal.VRational (Rational.fromIntInf rInt)
                    end
              | CubeVal.VRational q =>
                  if digits = 0 then CubeVal.VRational (Rational.fromIntInf (Rational.round q))
                  else if digits > 300 then CubeVal.VRational q
                  else if digits < ~300 then CubeVal.VRational Rational.zero
                  else if digits > 0 then
                    let
                      val scale = pow10 digits
                      val rInt = Rational.round (Rational.* (q, Rational.fromIntInf scale))
                    in
                      CubeVal.VRational (Rational.make (rInt, scale))
                    end
                  else
                    let
                      val scale = pow10 (~digits)
                      val rInt = Rational.round (Rational./ (q, Rational.fromIntInf scale))
                    in
                      CubeVal.VRational (Rational.fromIntInf (IntInf.* (rInt, scale)))
                    end
              | CubeVal.VReal r =>
                  if not (Real.isFinite r) then CubeVal.VError CubeVal.Overflow
                  else if digits = 0 then CubeVal.VReal (Real.realRound r)
                  else if digits > 308 then CubeVal.VReal r
                  else if digits < ~308 then CubeVal.VReal 0.0
                  else
                    let
                      val scale = Math.pow (10.0, Real.fromInt digits)
                      val scaled = r * scale
                    in
                      if Real.isFinite scale andalso not (Real.== (scale, 0.0)) andalso Real.isFinite scaled then
                        let val res = Real.realRound scaled / scale
                        in
                          if Real.isFinite res then CubeVal.VReal res
                          else CubeVal.VError CubeVal.Overflow
                        end
                      else if digits > 0 then CubeVal.VReal r
                      else CubeVal.VReal 0.0
                    end
              | _ => CubeVal.VError (CubeVal.TypeError "Round expects numeric argument"))
          end

      | "INT" =>
          (case argExprs of
             [e] =>
               let val v = evalS e
               in
                 ValScalar (
                   case v of
                     CubeVal.Empty => CubeVal.Empty
                   | CubeVal.VError err => CubeVal.VError err
                   | CubeVal.VInt64 _ => v
                   | CubeVal.VRational q =>
                       (CubeVal.VInt64 (Int64.fromLarge (Rational.floor q))
                        handle General.Overflow => CubeVal.VRational (Rational.fromIntInf (Rational.floor q)))
                   | CubeVal.VReal r =>
                       if not (Real.isFinite r) then CubeVal.VError CubeVal.Overflow
                       else
                         (CubeVal.VInt64 (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_NEGINF r))
                          handle General.Overflow => CubeVal.VReal (Real.realFloor r))
                   | _ => CubeVal.VError (CubeVal.TypeError "Int expects numeric argument"))
               end
           | _ => raise EvalFail "Int expects 1 argument")

      | "FLOOR" =>
          (case argExprs of
             [e] =>
               let val v = evalS e
               in
                 ValScalar (
                   case v of
                     CubeVal.Empty => CubeVal.Empty
                   | CubeVal.VError err => CubeVal.VError err
                   | CubeVal.VInt64 _ => v
                   | CubeVal.VRational q => CubeVal.VRational (Rational.fromIntInf (Rational.floor q))
                   | CubeVal.VReal r =>
                       if Real.isFinite r then CubeVal.VReal (Real.realFloor r)
                       else CubeVal.VError CubeVal.Overflow
                   | _ => CubeVal.VError (CubeVal.TypeError "Floor expects numeric argument"))
               end
           | _ => raise EvalFail "Floor expects 1 argument")

      | "CEILING" =>
          (case argExprs of
             [e] =>
               let val v = evalS e
               in
                 ValScalar (
                   case v of
                     CubeVal.Empty => CubeVal.Empty
                   | CubeVal.VError err => CubeVal.VError err
                   | CubeVal.VInt64 _ => v
                   | CubeVal.VRational q => CubeVal.VRational (Rational.fromIntInf (Rational.ceil q))
                   | CubeVal.VReal r =>
                       if Real.isFinite r then CubeVal.VReal (Real.realCeil r)
                       else CubeVal.VError CubeVal.Overflow
                   | _ => CubeVal.VError (CubeVal.TypeError "Ceiling expects numeric argument"))
               end
           | _ => raise EvalFail "Ceiling expects 1 argument")

      | "SQRT" =>
          (case argExprs of
             [e] =>
               let val v = evalS e
               in
                 ValScalar (
                   case v of
                     CubeVal.Empty => CubeVal.Empty
                   | CubeVal.VError err => CubeVal.VError err
                   | _ =>
                       (case CubeVal.toRealOpt v of
                          SOME r =>
                            if not (Real.isFinite r) orelse r < 0.0 then CubeVal.VError CubeVal.Overflow
                            else CubeVal.VReal (Math.sqrt r)
                        | NONE => CubeVal.VError (CubeVal.TypeError "Sqrt expects numeric argument")))
               end
           | _ => raise EvalFail "Sqrt expects 1 argument")

      | "LN" =>
          (case argExprs of
             [e] =>
               let val v = evalS e
               in
                 ValScalar (
                   case v of
                     CubeVal.Empty => CubeVal.Empty
                   | CubeVal.VError err => CubeVal.VError err
                   | _ =>
                       (case CubeVal.toRealOpt v of
                          SOME r =>
                            if not (Real.isFinite r) orelse r <= 0.0 then CubeVal.VError CubeVal.Overflow
                            else CubeVal.VReal (Math.ln r)
                        | NONE => CubeVal.VError (CubeVal.TypeError "Ln expects numeric argument")))
               end
           | _ => raise EvalFail "Ln expects 1 argument")

      | "LOG10" =>
          (case argExprs of
             [e] =>
               let val v = evalS e
               in
                 ValScalar (
                   case v of
                     CubeVal.Empty => CubeVal.Empty
                   | CubeVal.VError err => CubeVal.VError err
                   | _ =>
                       (case CubeVal.toRealOpt v of
                          SOME r =>
                            if not (Real.isFinite r) orelse r <= 0.0 then CubeVal.VError CubeVal.Overflow
                            else CubeVal.VReal (Math.log10 r)
                        | NONE => CubeVal.VError (CubeVal.TypeError "Log10 expects numeric argument")))
               end
           | _ => raise EvalFail "Log10 expects 1 argument")

      | "EXP" =>
          (case argExprs of
             [e] =>
               let val v = evalS e
               in
                 ValScalar (
                   case v of
                     CubeVal.Empty => CubeVal.Empty
                   | CubeVal.VError err => CubeVal.VError err
                   | _ =>
                       (case CubeVal.toRealOpt v of
                          SOME r =>
                            let val res = Math.exp r
                            in if Real.isFinite res then CubeVal.VReal res else CubeVal.VError CubeVal.Overflow end
                        | NONE => CubeVal.VError (CubeVal.TypeError "Exp expects numeric argument")))
               end
           | _ => raise EvalFail "Exp expects 1 argument")

      | "POWER" =>
          (case argExprs of
             [aE, bE] => evalBinOp (env, ctx, MdxAst.BinPow, aE, bE)
           | _ => raise EvalFail "Power expects 2 arguments")

      | "PROPERTIES" =>
          (case argExprs of
             [pE] =>
               (case #curTuple ctx of
                  SOME (m :: _) => evalMethodCall (env, ctx, ValMember m, "PROPERTIES", [pE])
                | _ => ValScalar CubeVal.Empty)
           | [mE, pE] => evalMethodCall (env, ctx, evalE mE, "PROPERTIES", [pE])
           | _ => raise EvalFail "Properties expects 1 or 2 arguments")

      | "STRTOMEMBER" =>
          (case argExprs of
             sE :: _ =>
               let
                 val s = CubeVal.toString (evalS sE)
                 val segs = MdxParse.parseMun s
                   handle MdxParse.SyntaxError {message, ...} => raise EvalFail message
               in
                 resolveMun (env, ctx, segs)
               end
           | _ => raise EvalFail "StrToMember expects 1 or 2 arguments")

      | "STRTOSET" =>
          (case argExprs of
             sE :: _ =>
               let
                 val s = CubeVal.toString (evalS sE)
                 val expr = MdxParse.parseExpr s
                   handle MdxParse.SyntaxError {message, ...} => raise EvalFail message
               in
                 ValSet (evalSetArg expr)
               end
           | _ => raise EvalFail "StrToSet expects 1 or 2 arguments")

      | "STRTOTUPLE" =>
          (case argExprs of
             sE :: _ =>
               let
                 val s = CubeVal.toString (evalS sE)
                 val expr = MdxParse.parseExpr s
                   handle MdxParse.SyntaxError {message, ...} => raise EvalFail message
               in
                 case coerceToTuple (evalE expr) of
                   SOME t => ValTuple t
                 | NONE => raise EvalFail "StrToTuple: parsed expression is not a tuple"
               end
           | _ => raise EvalFail "StrToTuple expects 1 or 2 arguments")

      | "MEMBERTOSTR" =>
          (case argExprs of
             [mE] =>
               (case evalMemberArg mE of
                  SOME m => ValScalar (CubeVal.VString (#uniqueName (memberItemInfo m)))
                | NONE => ValScalar (CubeVal.VString ""))
           | _ => raise EvalFail "MemberToStr expects 1 argument")

      | "TUPLETOSTR" =>
          (case argExprs of
             [tE] =>
               (case coerceToTuple (evalE tE) of
                  SOME t =>
                    ValScalar (CubeVal.VString
                      ("(" ^ String.concatWith ", " (List.map (fn m => #uniqueName (memberItemInfo m)) t) ^ ")"))
                | NONE => ValScalar (CubeVal.VString "()"))
           | _ => raise EvalFail "TupleToStr expects 1 argument")

      | "SETTOSTR" =>
          (case argExprs of
             [sE] =>
               let
                 val s = evalSetArg sE
                 fun tStr t =
                   case t of
                     [m] => #uniqueName (memberItemInfo m)
                   | _ => "(" ^ String.concatWith ", " (List.map (fn m => #uniqueName (memberItemInfo m)) t) ^ ")"
               in
                 ValScalar (CubeVal.VString ("{" ^ String.concatWith ", " (List.map tStr s) ^ "}"))
               end
           | _ => raise EvalFail "SetToStr expects 1 argument")

      | "AXIS" =>
          (case argExprs of
             [nE] =>
               let val idx = Option.getOpt (CubeVal.toIntOpt (evalS nE), ~1)
               in
                 case IntMap.find (#axisSets env, idx) of
                   SOME s => ValSet s
                 | NONE => ValSet []
               end
           | _ => raise EvalFail "Axis expects 1 integer argument")

      | "ITEM" =>
          (case argExprs of
             [xE, iE] => evalMethodCall (env, ctx, evalE xE, "ITEM", [iE])
           | _ => raise EvalFail "Item expects 2 arguments")

      | "VALUE" =>
          (case argExprs of
             [xE] => ValScalar (evalS xE)
           | _ => raise EvalFail "Value expects 1 argument")

      | "NAME" =>
          (case argExprs of
             [xE] => evalDotProp (env, ctx, evalE xE, "NAME")
           | _ => raise EvalFail "Name expects 1 argument")

      | "UNIQUENAME" =>
          (case argExprs of
             [xE] => evalDotProp (env, ctx, evalE xE, "UNIQUENAME")
           | _ => raise EvalFail "UniqueName expects 1 argument")

      | "CAPTION" =>
          (case argExprs of
             [xE] => evalDotProp (env, ctx, evalE xE, "CAPTION")
           | _ => raise EvalFail "Caption expects 1 argument")

      | _ => raise EvalFail ("Unsupported MDX function: " ^ fnName)
    end
end
