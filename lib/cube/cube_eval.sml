(* Internal MDX pass-based evaluator, subcube batch extractor, SCOPE/FREEZE/
   SOLVE_ORDER engine, FromSubselect domain builder, Writeback/Security
   overlay, DRILLTHROUGH, and UPDATE CUBE execution core. *)
structure CubeEval =
struct
  exception EvalError of string

  (* ---- Core Cube State Representation ---- *)

  type cube_rep = {
    schema : CubeSchema.cube_def,
    baseSchema : CubeSchema.cube_def,
    perspName : string option,
    dims : CubeDim.dimension list,
    dimMap : CubeDim.dimension StringMap.map,
    facts : (string * CubeRolap.fact_source) list,
    mode : CubeStore.storage_mode,
    dialect : CubeSchema.dialect_mode,
    limits : CubeVal.limits,
    store : CubeStore.store,
    roleOpt : CubeSecurity.role option,
    scenarioOpt : CubeWriteback.scenario option,
    scriptStmts : MdxAst.script_stmt list,
    denseThreshold : real
  }

  (* ---- Small Helpers ---- *)

  val lowerAscii = CubeUtil.lowerAscii
  val upperAscii = CubeUtil.upperAscii
  val trimAscii = CubeUtil.trimAscii
  fun bracket (s : string) : string = CubeMdxFns.bracket s
  val stripBrackets = CubeUtil.stripBrackets

  fun dedupInts (xs : int list) : int list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (x :: rest, seen, acc) =
            if IntSet.member (seen, x) then go (rest, seen, acc)
            else go (rest, IntSet.add (seen, x), x :: acc)
    in
      go (xs, IntSet.empty, [])
    end

  fun dedupStringsCi (xs : string list) : string list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (x :: rest, seen, acc) =
            let val xl = lowerAscii x
            in
              if StringSet.member (seen, xl) then go (rest, seen, acc)
              else go (rest, StringSet.add (seen, xl), x :: acc)
            end
    in
      go (xs, StringSet.empty, [])
    end

  fun findFact (facts : (string * CubeRolap.fact_source) list, mgName : string) : CubeRolap.fact_source =
    let val mgLow = lowerAscii mgName
    in
      case List.find (fn (nm, _) => lowerAscii nm = mgLow) facts of
        SOME (_, f) => f
      | NONE => raise EvalError ("Fact source missing for measure group '" ^ mgName ^ "'")
    end

  (* ---- Dimension & Hierarchy Slot Indexing ---- *)

  fun findDimForUsage (dimMap : CubeDim.dimension StringMap.map, du : CubeSchema.dim_usage) : CubeDim.dimension =
    case StringMap.find (dimMap, lowerAscii (#roleName du)) of
      SOME d => d
    | NONE =>
        (case StringMap.find (dimMap, lowerAscii (#dimName du)) of
           SOME d => CubeDim.asRole (#roleName du, d)
         | NONE =>
             raise EvalError ("Dimension '" ^ #roleName du ^ "' (dimName '" ^ #dimName du
                              ^ "') not found in cube dimensions"))

  fun hierHasTimeRole (h : CubeDim.hierarchy) : bool =
    List.exists (fn (l : CubeDim.level_info) => #timeRole l <> CubeDim.TimeNone) (CubeDim.levels h)

  fun buildSlotInfo (cube : cube_rep) =
    let
      val schema = #schema cube
      val dimMap = #dimMap cube
      val roleOpt = #roleOpt cube

      val measMapRef = ref (StringMap.empty : (CubeSchema.measure_def * string) StringMap.map)
      val () =
        List.app (fn (mg : CubeSchema.measure_group) =>
          List.app (fn (md : CubeSchema.measure_def) =>
            measMapRef := StringMap.insert (!measMapRef, lowerAscii (#name md), (md, #name mg)))
            (#measures mg)) (#measureGroups schema)

      (* Collect unique (roleName, dim) across all measure groups *)
      val seenRoles = ref StringSet.empty
      val roleDimsRev = ref ([] : (string * CubeDim.dimension) list)
      val () =
        List.app (fn (mg : CubeSchema.measure_group) =>
          List.app (fn (du : CubeSchema.dim_usage) =>
            let val rl = lowerAscii (#roleName du)
            in
              if StringSet.member (!seenRoles, rl) then ()
              else
                (seenRoles := StringSet.add (!seenRoles, rl);
                 roleDimsRev := (#roleName du, findDimForUsage (dimMap, du)) :: (!roleDimsRev))
            end) (#dimUsages mg)) (#measureGroups schema)

      val roleDims = List.rev (!roleDimsRev)

      (* Check if any measure references a specific timeDim or accountDim *)
      val timeRoleSet =
        List.foldl (fn (mg : CubeSchema.measure_group, st) =>
          List.foldl (fn (md : CubeSchema.measure_def, s2) =>
            case #timeDim md of
              SOME td => StringSet.add (s2, lowerAscii td)
            | NONE => s2) st (#measures mg)) StringSet.empty (#measureGroups schema)

      val acctRoleSet =
        List.foldl (fn (mg : CubeSchema.measure_group, st) =>
          List.foldl (fn (md : CubeSchema.measure_def, s2) =>
            case #accountDim md of
              SOME ad => StringSet.add (s2, lowerAscii ad)
            | NONE => s2) st (#measures mg)) StringSet.empty (#measureGroups schema)

      fun resolveDefaultId (roleName : string, h : CubeDim.hierarchy) : CubeDim.member_id =
        let
          val baseDef = #id (CubeDim.defaultMember h)
          val roleDef =
            case roleOpt of
              NONE => baseDef
            | SOME r =>
                (case CubeSecurity.grantForHierarchy (r, roleName, CubeDim.hierName h) of
                   NONE => baseDef
                 | SOME g =>
                     (case #defaultMember g of
                        SOME mun =>
                          (case CubeDim.memberByUniqueName (h, mun) of
                             SOME mi => #id mi
                           | NONE => baseDef)
                      | NONE => baseDef))
        in
          case roleOpt of
            NONE => roleDef
          | SOME r =>
              if CubeSecurity.isMemberAllowed (r, h, roleDef) then roleDef
              else
                let
                  val vis = CubeSecurity.visibleMembers (r, h, Vector.map #id (CubeDim.allMembers h))
                in
                  if Vector.length vis > 0 then Vector.sub (vis, 0) else roleDef
                end
        end

      val slotsRev = ref ([] : CubeMdxFns.hier_slot list)
      val slotMapRef = ref (CubeMdxFns.HierMap.empty : CubeMdxFns.hier_slot CubeMdxFns.HierMap.map)
      val dimSlotsRef = ref (StringMap.empty : CubeMdxFns.hier_slot list StringMap.map)

      val () =
        List.app (fn (rName, dim) =>
          let
            val rLow = lowerAscii rName
            val hs = CubeDim.hierarchies dim
            val dimSlRev = ref ([] : CubeMdxFns.hier_slot list)
            val () =
              List.app (fn h =>
                let
                  val hName = CubeDim.hierName h
                  val key = (rLow, lowerAscii hName)
                  val isT = StringSet.member (timeRoleSet, rLow) orelse hierHasTimeRole h
                  val isA = StringSet.member (acctRoleSet, rLow) orelse CubeDim.hierKind h = CubeDim.ParentChild
                  val sl : CubeMdxFns.hier_slot = {
                    key = key,
                    roleName = rName,
                    dimName = CubeDim.dimName dim,
                    hierName = hName,
                    dim = dim,
                    hier = h,
                    defaultId = resolveDefaultId (rName, h),
                    isTime = isT,
                    isAccount = isA
                  }
                in
                  slotsRev := sl :: (!slotsRev);
                  dimSlRev := sl :: (!dimSlRev);
                  slotMapRef := CubeMdxFns.HierMap.insert (!slotMapRef, key, sl)
                end) hs
          in
            dimSlotsRef := StringMap.insert (!dimSlotsRef, rLow, List.rev (!dimSlRev))
          end) roleDims
    in
      {
        slots = List.rev (!slotsRev),
        slotMap = !slotMapRef,
        dimSlots = !dimSlotsRef,
        measMap = !measMapRef
      }
    end

  (* ---- Rule & Script Compilation ---- *)

  datatype compiled_rule_kind =
      RuleWithMember of {
        entry : CubeMdxFns.calc_member_entry,
        axisOrder : int
      }
    | RuleWithCellCalc of {
        name : string,
        subcube : MdxAst.expr list,
        expr : MdxAst.expr,
        solveOrder : int,
        condition : MdxAst.expr option,
        formatString : string option,
        ruleId : int
      }
    | RuleScriptAssign of {
        passNum : int,
        subcubes : MdxAst.expr list list,
        expr : MdxAst.expr,
        ruleId : int
      }
    | RuleScriptFreeze of {
        passNum : int,
        subcubes : MdxAst.expr list list,
        ruleId : int
      }

  fun stripCurrentCube (segs : MdxAst.mun_segment list) : MdxAst.mun_segment list =
    case segs of
      MdxAst.SegName s :: (rest as _ :: _) =>
        if upperAscii s = "CURRENTCUBE" then rest else segs
    | _ => segs

  fun parseCalcMemberTarget (munRaw : MdxAst.mun_segment list, slots : CubeMdxFns.hier_slot list,
                             dimSlots : CubeMdxFns.hier_slot list StringMap.map)
      : string * string * CubeDim.member_id option * int * string =
    let
      val mun = stripCurrentCube munRaw
      fun segName (MdxAst.SegName s) = s
        | segName (MdxAst.SegKey ks) = "&" ^ String.concatWith "&" ks
      val names = List.map segName mun
    in
      case names of
        [] => raise EvalError "Empty calculated member MUN"
      | [nm] => ("Measures", "Measures", NONE, 0, nm)
      | [d, nm] =>
          let val dl = lowerAscii d
          in
            if dl = "measures" then ("Measures", "Measures", NONE, 0, nm)
            else
              case StringMap.find (dimSlots, dl) of
                SOME (sl :: _) => (#roleName sl, #hierName sl, NONE, 0, nm)
              | _ =>
                  (* Maybe d is a parent member name? Check all slots *)
                  let
                    fun findP [] = ("Measures", "Measures", NONE, 0, nm)
                      | findP (sl :: rest) =
                          case CubeDim.memberByUniqueName (#hier sl, bracket d) of
                            SOME pi => (#roleName sl, #hierName sl, SOME (#id pi), #levelDepth pi + 1, nm)
                          | NONE => findP rest
                  in findP slots end
          end
      | [d, hOrP, nm] =>
          let val dl = lowerAscii d
          in
            case StringMap.find (dimSlots, dl) of
              SOME sls =>
                (case List.find (fn (sl : CubeMdxFns.hier_slot) => lowerAscii (#hierName sl) = lowerAscii hOrP) sls of
                   SOME sl => (#roleName sl, #hierName sl, NONE, 0, nm)
                 | NONE =>
                     let val sl = List.hd sls
                     in
                       case CubeDim.memberByUniqueName (#hier sl, bracket d ^ "." ^ bracket hOrP) of
                         SOME pi => (#roleName sl, #hierName sl, SOME (#id pi), #levelDepth pi + 1, nm)
                       | NONE => (#roleName sl, #hierName sl, NONE, 0, nm)
                     end)
            | NONE => ("Measures", "Measures", NONE, 0, nm)
          end
      | d :: h :: rest =>
          let
            val nm = List.last rest
            val parentPath = List.take (rest, List.length rest - 1)
            val sls = Option.getOpt (StringMap.find (dimSlots, lowerAscii d), [])
            val slOpt =
              case List.find (fn (sl : CubeMdxFns.hier_slot) => lowerAscii (#hierName sl) = lowerAscii h) sls of
                SOME s => SOME s
              | NONE => (case sls of s :: _ => SOME s | [] => NONE)
          in
            case slOpt of
              NONE => ("Measures", "Measures", NONE, 0, nm)
            | SOME sl =>
                let
                  val pMun = MdxAst.munToString (List.map MdxAst.SegName (d :: h :: parentPath))
                in
                  case CubeDim.memberByUniqueName (#hier sl, pMun) of
                    SOME pi => (#roleName sl, #hierName sl, SOME (#id pi), #levelDepth pi + 1, nm)
                  | NONE => (#roleName sl, #hierName sl, NONE, 0, nm)
                end
          end
    end

  fun compileAllRules (cube : cube_rep,
                       slots : CubeMdxFns.hier_slot list,
                       dimSlots : CubeMdxFns.hier_slot list StringMap.map,
                       withItems : MdxAst.with_item list) =
    let
      val nextRuleId = ref 1
      fun freshId () = let val i = !nextRuleId in nextRuleId := i + 1; i end

      val calcEntriesRev = ref ([] : CubeMdxFns.calc_member_entry list)
      val namedSetsRef = ref (StringMap.empty : CubeMdxFns.named_set_entry StringMap.map)
      val cellCalcsRev = ref ([] : compiled_rule_kind list)
      val scriptRulesRev = ref ([] : compiled_rule_kind list)
      val maxScriptPass = ref 0

      (* 1. Schema namedSets *)
      val () =
        List.app (fn (ns : CubeSchema.named_set_def) =>
          let
            val expr = MdxParse.parseExpr (#formulaMdx ns)
              handle MdxParse.SyntaxError {message, ...} => raise EvalError ("NamedSet '" ^ #name ns ^ "': " ^ message)
          in
            namedSetsRef := StringMap.insert (!namedSetsRef, lowerAscii (#name ns), {name = #name ns, expr = expr})
          end) (#namedSets (#schema cube))

      (* 2. Schema calcMembers (priority 2) *)
      val () =
        List.app (fn (cm : CubeSchema.calc_member_def) =>
          let
            val mun = MdxParse.parseMun (#uniqueName cm)
              handle MdxParse.SyntaxError {message, ...} => raise EvalError ("CalcMember '" ^ #uniqueName cm ^ "': " ^ message)
            val expr = MdxParse.parseExpr (#formulaMdx cm)
              handle MdxParse.SyntaxError {message, ...} => raise EvalError ("CalcMember '" ^ #uniqueName cm ^ "': " ^ message)
            val (dr, hn, pid, ld, nm) = parseCalcMemberTarget (mun, slots, dimSlots)
            val rid = freshId ()
            val entry : CubeMdxFns.calc_member_entry = {
              mun = mun,
              uniqueName = MdxAst.munToString mun,
              name = nm,
              dimRole = dr,
              hierName = hn,
              parentId = pid,
              levelDepth = ld,
              expr = expr,
              solveOrder = #solveOrder cm,
              priority = 2,
              formatString = #formatString cm,
              nonEmptyBehavior = [],
              visible = #visible cm,
              ruleId = rid
            }
          in
            calcEntriesRev := entry :: (!calcEntriesRev)
          end) (#calcMembers (#schema cube))

      (* 3. Script statements *)
      fun compileScript (scopeStack : MdxAst.expr list list, stmts : MdxAst.script_stmt list) =
        List.app (fn st =>
          case st of
            MdxAst.CalculateStmt => ()
          | MdxAst.ScopeStmt {subcube, body} =>
              compileScript (subcube :: scopeStack, body)
          | MdxAst.AssignStmt {target, expr} =>
              let
                val p = !maxScriptPass + 1
                val () = maxScriptPass := p
                val scubes =
                  case target of
                    NONE => List.rev scopeStack
                  | SOME te => List.rev ([te] :: scopeStack)
                val rid = freshId ()
              in
                scriptRulesRev := RuleScriptAssign {passNum = p, subcubes = scubes, expr = expr, ruleId = rid} :: (!scriptRulesRev)
              end
          | MdxAst.FreezeStmt subcube =>
              let
                val p = !maxScriptPass + 1
                val () = maxScriptPass := p
                val scubes = List.rev (subcube :: scopeStack)
                val rid = freshId ()
              in
                scriptRulesRev := RuleScriptFreeze {passNum = p, subcubes = scubes, ruleId = rid} :: (!scriptRulesRev)
              end
          | MdxAst.CreateMemberStmt {mun, expr, solveOrder, formatString} =>
              let
                val munClean = stripCurrentCube mun
                val (dr, hn, pid, ld, nm) = parseCalcMemberTarget (munClean, slots, dimSlots)
                val rid = freshId ()
                val entry : CubeMdxFns.calc_member_entry = {
                  mun = munClean,
                  uniqueName = MdxAst.munToString munClean,
                  name = nm,
                  dimRole = dr,
                  hierName = hn,
                  parentId = pid,
                  levelDepth = ld,
                  expr = expr,
                  solveOrder = Option.getOpt (solveOrder, 0),
                  priority = 2,
                  formatString = formatString,
                  nonEmptyBehavior = [],
                  visible = true,
                  ruleId = rid
                }
              in
                calcEntriesRev := entry :: (!calcEntriesRev)
              end
          | MdxAst.CreateSetStmt {name, expr} =>
              let
                val nameClean = stripCurrentCube name
                val nm =
                  case nameClean of
                    [MdxAst.SegName s] => s
                  | _ => MdxAst.munToString nameClean
              in
                namedSetsRef := StringMap.insert (!namedSetsRef, lowerAscii nm, {name = nm, expr = expr})
              end) stmts

      val () = compileScript ([], #scriptStmts cube)

      (* 4. Query WITH items (priority 3 / 4) *)
      val () =
        List.app (fn wi =>
          case wi of
            MdxAst.WithMember {mun, expr, solveOrder, formatString, nonEmptyBehavior, ...} =>
              let
                val munClean = stripCurrentCube mun
                val (dr, hn, pid, ld, nm) = parseCalcMemberTarget (munClean, slots, dimSlots)
                val rid = freshId ()
                val entry : CubeMdxFns.calc_member_entry = {
                  mun = munClean,
                  uniqueName = MdxAst.munToString munClean,
                  name = nm,
                  dimRole = dr,
                  hierName = hn,
                  parentId = pid,
                  levelDepth = ld,
                  expr = expr,
                  solveOrder = Option.getOpt (solveOrder, 0),
                  priority = 3,
                  formatString = formatString,
                  nonEmptyBehavior = nonEmptyBehavior,
                  visible = true,
                  ruleId = rid
                }
              in
                calcEntriesRev := entry :: (!calcEntriesRev)
              end
          | MdxAst.WithSet {name, expr} =>
              let
                val nm =
                  case name of
                    [MdxAst.SegName s] => s
                  | _ => MdxAst.munToString name
              in
                namedSetsRef := StringMap.insert (!namedSetsRef, lowerAscii nm, {name = nm, expr = expr})
              end
          | MdxAst.WithCellCalc {name, subcube, expr, solveOrder, condition, formatString, ...} =>
              let val rid = freshId ()
              in
                cellCalcsRev :=
                  RuleWithCellCalc {
                    name = name,
                    subcube = subcube,
                    expr = expr,
                    solveOrder = Option.getOpt (solveOrder, 0),
                    condition = condition,
                    formatString = formatString,
                    ruleId = rid
                  } :: (!cellCalcsRev)
              end) withItems

      (* Deduplicate calcMembers so later/higher-priority query WITH MEMBERs cleanly shadow earlier schema/script ones *)
      val dedupedCalcs =
        let
          fun go ([], _, acc) = acc
            | go ((cm : CubeMdxFns.calc_member_entry) :: rest, seen, acc) =
                let
                  val k = lowerAscii (#dimRole cm) ^ "\000" ^ lowerAscii (#hierName cm) ^ "\000" ^ lowerAscii (#name cm)
                in
                  if StringSet.member (seen, k) then go (rest, seen, acc)
                  else go (rest, StringSet.add (seen, k), cm :: acc)
                end
        in
          go (!calcEntriesRev, StringSet.empty, [])
        end
    in
      {
        calcMembers = dedupedCalcs,
        namedSets = !namedSetsRef,
        cellCalcs = List.rev (!cellCalcsRev),
        scriptRules = List.rev (!scriptRulesRev),
        maxScriptPass = !maxScriptPass
      }
    end

  (* ---- Writeback Scenario Pre-Indexing & Signed Parent-Child Multiplier ---- *)

  fun indexScenarioDeltas (scOpt : CubeWriteback.scenario option)
      : (CubeWriteback.leaf_coord * CubeVal.cell_val) list StringMap.map =
    case scOpt of
      NONE => StringMap.empty
    | SOME sc =>
        List.foldl (fn ((coord as (mName, _), delta), mp) =>
          let
            val ml = lowerAscii mName
            val prev = Option.getOpt (StringMap.find (mp, ml), [])
          in
            StringMap.insert (mp, ml, (coord, delta) :: prev)
          end) StringMap.empty (CubeWriteback.allDeltas sc)

  fun pcPathMultiplier (h : CubeDim.hierarchy, ancId : CubeDim.member_id, leafId : CubeDim.member_id)
      : Rational.t option =
    let
      fun walk (cur : CubeDim.member_id, mult : Rational.t) : Rational.t option =
        if cur = ancId then SOME mult
        else
          let val mi = CubeDim.memberById (h, cur)
          in
            case #parent mi of
              NONE => NONE
            | SOME p =>
                let
                  val w =
                    case #unaryOp mi of
                      CubeDim.OpPlus => Rational.one
                    | CubeDim.OpMinus => Rational.~ Rational.one
                    | CubeDim.OpIgnore => Rational.zero
                    | CubeDim.OpWeight q => q
                    | CubeDim.OpMul => Rational.one
                    | CubeDim.OpDiv => Rational.one
                in
                  if Rational.isZero w then SOME Rational.zero
                  else walk (p, Rational.* (mult, w))
                end
          end
    in
      walk (leafId, Rational.one)
    end

  fun computeScenarioDeltaForCell (slotsMap : CubeMdxFns.hier_slot CubeMdxFns.HierMap.map,
                                   dimUsageMap : CubeSchema.dim_usage StringMap.map,
                                   scenByMeas : (CubeWriteback.leaf_coord * CubeVal.cell_val) list StringMap.map,
                                   measDef : CubeSchema.measure_def,
                                   ctxCoords : CubeDim.member_id CubeMdxFns.HierMap.map)
      : CubeVal.cell_val =
    case StringMap.find (scenByMeas, lowerAscii (#name measDef)) of
      NONE => CubeVal.Empty
    | SOME entries =>
        let
          (* Map each dimRole in mg to active (slot, member_id) *)
          val activeDims =
            StringMap.foldli (fn (rLow, du, acc) =>
              let
                val matched =
                  CubeMdxFns.HierMap.foldli (fn ((rk, _), sl : CubeMdxFns.hier_slot, found) =>
                    if rk = rLow then
                      case CubeMdxFns.HierMap.find (ctxCoords, #key sl) of
                        SOME mid => SOME (sl, mid)
                      | NONE => found
                    else found) NONE slotsMap
              in
                case matched of
                  SOME pair => (rLow, pair) :: acc
                | NONE =>
                    (* Fallback to default hierarchy *)
                    (case CubeMdxFns.HierMap.foldli (fn ((rk, _), sl, found) =>
                       if rk = rLow then SOME (sl, #defaultId sl) else found) NONE slotsMap of
                       SOME pair => (rLow, pair) :: acc
                     | NONE => acc)
              end) [] dimUsageMap

          fun entryContribution (( (_, dimPairs), deltaVal ), accVal) : CubeVal.cell_val =
            let
              val leafMap =
                List.foldl (fn ((r, lid), mp) => StringMap.insert (mp, lowerAscii r, lid))
                  StringMap.empty dimPairs
              fun checkDims ([], multQ) = SOME multQ
                | checkDims ((rLow, (sl, targetId)) :: rest, multQ) =
                    if targetId < 0 then NONE
                    else
                      case StringMap.find (leafMap, rLow) of
                        NONE => NONE
                      | SOME leafId =>
                          if leafId = targetId then checkDims (rest, multQ)
                          else
                            case pcPathMultiplier (#hier sl, targetId, leafId) of
                              NONE => NONE
                            | SOME w =>
                                if Rational.isZero w then NONE
                                else checkDims (rest, Rational.* (multQ, w))
            in
              case checkDims (activeDims, Rational.one) of
                NONE => accVal
              | SOME w =>
                  let
                    val scaled =
                      if w = Rational.one then deltaVal
                      else if w = Rational.~ Rational.one then CubeVal.neg deltaVal
                      else
                        case #precision measDef of
                          CubeSchema.PrecRational => CubeVal.mul (CubeVal.VRational w, deltaVal)
                        | _ => CubeVal.mul (CubeVal.VReal (Rational.toReal w), deltaVal)
                  in
                    CubeVal.add (accVal, scaled)
                  end
            end
        in
          List.foldl entryContribution CubeVal.Empty entries
        end

  (* ---- Static Subcube Dependency Extraction (D8, B1, B7) ---- *)

  fun extractSubcubeRequests (cube : cube_rep,
                              slotsInfo : {
                                slots : CubeMdxFns.hier_slot list,
                                slotMap : CubeMdxFns.hier_slot CubeMdxFns.HierMap.map,
                                dimSlots : CubeMdxFns.hier_slot list StringMap.map,
                                measMap : (CubeSchema.measure_def * string) StringMap.map
                              },
                              rules : {
                                calcMembers : CubeMdxFns.calc_member_entry list,
                                namedSets : CubeMdxFns.named_set_entry StringMap.map,
                                cellCalcs : compiled_rule_kind list,
                                scriptRules : compiled_rule_kind list,
                                maxScriptPass : int
                              },
                              q : MdxAst.select_query)
      : {reqs : CubeRolap.subcube_req list,
         hierOverrides : (string * string) list,
         extraDimFilters : (string * string * CubeDim.member_id list) list,
         needDefaultHierOnly : bool} =
    let
      val MdxAst.SelectQuery sq = q
      val slots = #slots slotsInfo
      val slotMap = #slotMap slotsInfo
      val dimSlots = #dimSlots slotsInfo
      val measMap = #measMap slotsInfo

      val measSetRef = ref StringSet.empty
      (* Map (roleLow, hierLow) -> (IntSet.set of member IDs, expandAllLevel : bool) *)
      val hierIdsRef = ref (CubeMdxFns.HierMap.empty : (IntSet.set * bool) CubeMdxFns.HierMap.map)

      fun addHierIds (hk : CubeMdxFns.hier_key, ids : int list, expandAll : bool) =
        let
          val (prevIds, prevExp) = Option.getOpt (CubeMdxFns.HierMap.find (!hierIdsRef, hk), (IntSet.empty, false))
          val nextIds = List.foldl (fn (id, s) => IntSet.add (s, id)) prevIds ids
        in
          hierIdsRef := CubeMdxFns.HierMap.insert (!hierIdsRef, hk, (nextIds, prevExp orelse expandAll))
        end

      fun addSlotMembers (sl : CubeMdxFns.hier_slot, expandAll : bool) =
        let
          val h = #hier sl
          val vec = CubeDim.allMembers h
          val ids = Vector.foldr (fn (mi, acc) => #id mi :: acc) [] vec
        in
          addHierIds (#key sl, ids, expandAll)
        end

      fun addLevelMembers (sl : CubeMdxFns.hier_slot, depth : int, expandAll : bool) =
        let
          val vec = CubeDim.levelMembers (#hier sl, depth)
          val ids = Vector.foldr (fn (mi, acc) => #id mi :: acc) [] vec
        in
          addHierIds (#key sl, ids, expandAll)
        end

      fun defaultTimeSlotOpt () =
        List.find (fn (sl : CubeMdxFns.hier_slot) => #isTime sl) slots

      val seenNamedSets = ref StringSet.empty

      fun scanMun (segs : MdxAst.mun_segment list, expandSiblings : bool) : unit =
        case segs of
          [] => ()
        | [MdxAst.SegName s1] =>
            let val sl = lowerAscii s1
            in
              if sl = "measures" then
                StringMap.appi (fn (mk, _) => measSetRef := StringSet.add (!measSetRef, mk)) measMap
              else
                case StringMap.find (#namedSets rules, sl) of
                  SOME ns =>
                    if not (StringSet.member (!seenNamedSets, sl)) then
                      (seenNamedSets := StringSet.add (!seenNamedSets, sl);
                       scanExpr (#expr ns))
                    else ()
                | NONE =>
                    (case StringMap.find (dimSlots, sl) of
                       SOME (slot :: _) => addSlotMembers (slot, expandSiblings)
                     | _ =>
                         (* Unqualified member/level/hier/measure *)
                         (case StringMap.find (measMap, sl) of
                            SOME _ => measSetRef := StringSet.add (!measSetRef, sl)
                          | NONE =>
                              let val munStr = MdxAst.munToString segs
                              in
                                List.app (fn (slot : CubeMdxFns.hier_slot) =>
                                  case CubeDim.memberByUniqueName (#hier slot, munStr) of
                                    SOME mi =>
                                      if expandSiblings then addLevelMembers (slot, #levelDepth mi, true)
                                      else addHierIds (#key slot, [#id mi], false)
                                  | NONE =>
                                      case List.find (fn l => lowerAscii (#name l) = sl) (CubeDim.levels (#hier slot)) of
                                        SOME li => addLevelMembers (slot, #depth li, expandSiblings)
                                      | NONE => ()) slots
                              end))
            end
        | MdxAst.SegName s1 :: rest =>
            let val s1l = lowerAscii s1
            in
              if s1l = "measures" then
                (case rest of
                   [MdxAst.SegName mNm] =>
                     let val ml = lowerAscii mNm
                     in
                       if StringMap.member (measMap, ml) then
                         measSetRef := StringSet.add (!measSetRef, ml)
                       else ()
                     end
                 | _ => ())
              else
                case StringMap.find (dimSlots, s1l) of
                  SOME sls =>
                    let
                      val (slot, tailSegs) =
                        case rest of
                          MdxAst.SegName s2 :: r2 =>
                            (case List.find (fn (sl : CubeMdxFns.hier_slot) => lowerAscii (#hierName sl) = lowerAscii s2) sls of
                               SOME sl => (sl, r2)
                             | NONE => (List.hd sls, rest))
                        | _ => (List.hd sls, rest)
                      val munStr = MdxAst.munToString segs
                    in
                      case tailSegs of
                        [] => addSlotMembers (slot, expandSiblings)
                      | [MdxAst.SegName lvlOrMem] =>
                          (case CubeDim.memberByUniqueName (#hier slot, munStr) of
                             SOME mi =>
                               if expandSiblings then addLevelMembers (slot, #levelDepth mi, true)
                               else addHierIds (#key slot, [#id mi], false)
                           | NONE =>
                               case List.find (fn l => lowerAscii (#name l) = lowerAscii lvlOrMem) (CubeDim.levels (#hier slot)) of
                                 SOME li => addLevelMembers (slot, #depth li, expandSiblings)
                               | NONE => addSlotMembers (slot, expandSiblings))
                      | _ =>
                          (case CubeDim.memberByUniqueName (#hier slot, munStr) of
                             SOME mi =>
                               if expandSiblings then addLevelMembers (slot, #levelDepth mi, true)
                               else addHierIds (#key slot, [#id mi], false)
                           | NONE =>
                               (* Check Key segment *)
                               let
                                 val mOpt =
                                   case tailSegs of
                                     [MdxAst.SegKey ks] => CubeMdxFns.resolveKeySegInHier (#hier slot, NONE, ks)
                                   | [MdxAst.SegName lvlNm, MdxAst.SegKey ks] =>
                                       let
                                         val dOpt =
                                           Option.map #depth
                                             (List.find (fn l => lowerAscii (#name l) = lowerAscii lvlNm)
                                               (CubeDim.levels (#hier slot)))
                                       in
                                         CubeMdxFns.resolveKeySegInHier (#hier slot, dOpt, ks)
                                       end
                                   | _ => NONE
                               in
                                 case mOpt of
                                   SOME mi =>
                                     if expandSiblings then addLevelMembers (slot, #levelDepth mi, true)
                                     else addHierIds (#key slot, [#id mi], false)
                                 | NONE => addSlotMembers (slot, expandSiblings)
                               end)
                    end
                | NONE => ()
            end
        | MdxAst.SegKey ks :: _ =>
            List.app (fn (slot : CubeMdxFns.hier_slot) =>
              case CubeMdxFns.resolveKeySegInHier (#hier slot, NONE, ks) of
                SOME mi => addHierIds (#key slot, [#id mi], false)
              | NONE => ()) slots

      and scanExpr (e : MdxAst.expr) : unit =
        case e of
          MdxAst.LitVal _ => ()
        | MdxAst.ThisRef => ()
        | MdxAst.MunRef segs => scanMun (segs, false)
        | MdxAst.TupleExpr es => List.app scanExpr es
        | MdxAst.SetExpr es => List.app scanExpr es
        | MdxAst.UnOp (_, a) => scanExpr a
        | MdxAst.BinOp (MdxAst.BinRange, MdxAst.MunRef s1, MdxAst.MunRef s2) =>
            (scanMun (s1, true); scanMun (s2, true))
        | MdxAst.BinOp (_, a, b) => (scanExpr a; scanExpr b)
        | MdxAst.DotProp (lhs, prop) =>
            let val pUp = upperAscii prop
            in
              case lhs of
                MdxAst.MunRef segs =>
                  if pUp = "MEMBERS" orelse pUp = "ALLMEMBERS" then
                    scanMun (segs, true)
                  else if pUp = "CHILDREN" orelse pUp = "FIRSTCHILD" orelse pUp = "LASTCHILD" then
                    (scanMun (segs, false);
                     (* Also include children of resolved member *)
                     addChildrenForMun segs)
                  else if pUp = "SIBLINGS" orelse pUp = "FIRSTSIBLING" orelse pUp = "LASTSIBLING"
                          orelse pUp = "NEXTMEMBER" orelse pUp = "PREVMEMBER" orelse pUp = "PARENT" then
                    scanMun (segs, true)
                  else
                    scanMun (segs, false)
              | _ =>
                  (scanExpr lhs;
                   if pUp = "PREVMEMBER" orelse pUp = "NEXTMEMBER" orelse pUp = "SIBLINGS"
                      orelse pUp = "CHILDREN" orelse pUp = "PARENT" then
                     markTargetRelativelyExpanded lhs
                   else ())
            end
        | MdxAst.MethodCall (lhs, meth, args) =>
            let val mUp = upperAscii meth
            in
              scanExpr lhs;
              List.app scanExpr args;
              if mUp = "LAG" orelse mUp = "LEAD" then markTargetRelativelyExpanded lhs else ()
            end
        | MdxAst.FuncCall (fnNm, args) =>
            let val fUp = upperAscii fnNm
            in
              List.app scanExpr args;
              if fUp = "YTD" orelse fUp = "QTD" orelse fUp = "MTD" orelse fUp = "WTD"
                 orelse fUp = "PERIODSTODATE" orelse fUp = "PARALLELPERIOD"
                 orelse fUp = "LASTPERIODS" orelse fUp = "OPENINGPERIOD" orelse fUp = "CLOSINGPERIOD"
              then
                (case defaultTimeSlotOpt () of
                   SOME sl => addSlotMembers (sl, true)
                 | NONE => ())
              else if fUp = "VISUALTOTALS" orelse fUp = "DESCENDANTS" orelse fUp = "LEAVES"
                      orelse fUp = "DRILLDOWNLEVEL" orelse fUp = "DRILLDOWNMEMBER" then
                (case args of
                   a :: _ => markSubtreeExpanded a
                 | [] => ())
              else if fUp = "STRTOMEMBER" orelse fUp = "STRTOSET" orelse fUp = "STRTOTUPLE" then
                (case args of
                   [MdxAst.LitVal (CubeVal.VString s)] =>
                     ((if fUp = "STRTOMEMBER" then scanMun (MdxParse.parseMun s, false)
                       else scanExpr (MdxParse.parseExpr s))
                      handle MdxParse.SyntaxError _ => ())
                 | _ => ())
              else ()
            end
        | MdxAst.IIfExpr (c, t, f) => (scanExpr c; scanExpr t; scanExpr f)
        | MdxAst.CaseSimple (sc, bs, eo) =>
            (scanExpr sc;
             List.app (fn (k, v) => (scanExpr k; scanExpr v)) bs;
             Option.app scanExpr eo)
        | MdxAst.CaseSearched (bs, eo) =>
            (List.app (fn (p, v) => (scanExpr p; scanExpr v)) bs;
             Option.app scanExpr eo)

      and markTargetRelativelyExpanded (e : MdxAst.expr) : unit =
        case e of
          MdxAst.MunRef segs => scanMun (segs, true)
        | MdxAst.DotProp (MdxAst.MunRef segs, _) => scanMun (segs, true)
        | _ => ()

      and markSubtreeExpanded (e : MdxAst.expr) : unit =
        case e of
          MdxAst.MunRef segs =>
            let val munStr = MdxAst.munToString segs
            in
              List.app (fn (sl : CubeMdxFns.hier_slot) =>
                case CubeDim.memberByUniqueName (#hier sl, munStr) of
                  SOME mi =>
                    let
                      val desc = CubeDim.descendants (#hier sl, #id mi, NONE)
                      val ids = #id mi :: Vector.foldr op:: [] desc
                    in
                      addHierIds (#key sl, ids, true)
                    end
                | NONE => ()) slots
            end
        | MdxAst.SetExpr es => List.app markSubtreeExpanded es
        | _ => ()

      and addChildrenForMun (segs : MdxAst.mun_segment list) : unit =
        let val munStr = MdxAst.munToString segs
        in
          List.app (fn (sl : CubeMdxFns.hier_slot) =>
            case CubeDim.memberByUniqueName (#hier sl, munStr) of
              SOME mi =>
                let
                  val ch = CubeDim.children (#hier sl, #id mi)
                  val ids = #id mi :: Vector.foldr op:: [] ch
                in
                  addHierIds (#key sl, ids, false)
                end
            | NONE => ()) slots
        end

      (* Scan query axes and slicer *)
      val () =
        List.app (fn (ax : MdxAst.axis_spec) =>
          (scanExpr (#expr ax); Option.app scanExpr (#having ax))) (#axes sq)
      val () = Option.app scanExpr (#whereSlicer sq)

      (* Scan calculated members, cell calcs, and script rules *)
      val () =
        List.app (fn (cm : CubeMdxFns.calc_member_entry) =>
          scanExpr (#expr cm)) (#calcMembers rules)
      val () =
        List.app (fn r =>
          case r of
            RuleWithCellCalc {subcube, expr, condition, ...} =>
              (List.app scanExpr subcube; scanExpr expr; Option.app scanExpr condition)
          | RuleScriptAssign {subcubes, expr, ...} =>
              (List.app (List.app scanExpr) subcubes; scanExpr expr)
          | RuleScriptFreeze {subcubes, ...} =>
              List.app (List.app scanExpr) subcubes
          | RuleWithMember _ => ()) (#cellCalcs rules @ #scriptRules rules)

      (* Scan cellGrant.readExpr *)
      val () =
        case #roleOpt cube of
          SOME r => Option.app scanExpr (#readExpr (#cellGrant r))
        | NONE => ()

      (* If no base measures were explicitly found, add defaultMeasure (or all measures if needed) *)
      val () =
        if StringSet.isEmpty (!measSetRef) then
          case #defaultMeasure (#schema cube) of
            SOME dm =>
              if StringMap.member (measMap, lowerAscii dm) then
                measSetRef := StringSet.add (!measSetRef, lowerAscii dm)
              else
                StringMap.appi (fn (mk, _) => measSetRef := StringSet.add (!measSetRef, mk)) measMap
          | NONE =>
              StringMap.appi (fn (mk, _) => measSetRef := StringSet.add (!measSetRef, mk)) measMap
        else ()

      (* If any hierarchy has expandAll=true, expand its active levels in full *)
      val () =
        CubeMdxFns.HierMap.appi (fn (hk, (idSet, expAll)) =>
          if expAll then
            case CubeMdxFns.HierMap.find (slotMap, hk) of
              SOME sl =>
                let
                  val h = #hier sl
                  val depths =
                    IntSet.foldl (fn (id, ds) =>
                      if id >= 0 andalso id < CubeDim.memberCount h then
                        IntSet.add (ds, #levelDepth (CubeDim.memberById (h, id)))
                      else ds) IntSet.empty idSet
                in
                  IntSet.app (fn d => addLevelMembers (sl, d, true)) depths
                end
            | NONE => ()
          else ()) (!hierIdsRef)

      (* Determine active hierOverrides and whether only default hierarchies are used *)
      val activeHierSlots =
        CubeMdxFns.HierMap.foldli (fn (hk, (idSet, _), acc) =>
          if IntSet.isEmpty idSet then acc
          else
            case CubeMdxFns.HierMap.find (slotMap, hk) of
              SOME sl => (sl, IntSet.foldr op:: [] idSet) :: acc
            | NONE => acc) [] (!hierIdsRef)

      (* Group measures by measureGroup *)
      val byMgRef = ref (StringMap.empty : string list StringMap.map)
      val () =
        StringSet.app (fn mLow =>
          case StringMap.find (measMap, mLow) of
            SOME (md, mgName) =>
              let val prev = Option.getOpt (StringMap.find (!byMgRef, mgName), [])
              in byMgRef := StringMap.insert (!byMgRef, mgName, #name md :: prev) end
          | NONE => ()) (!measSetRef)

      val hierOverridesRef = ref ([] : (string * string) list)
      val seenOverrideRolesRef = ref StringSet.empty
      val extraDimFiltersRef = ref ([] : (string * string * CubeDim.member_id list) list)
      val needDefaultHierOnlyRef = ref true

      fun addHierOverride (rName : string, hName : string) =
        let val rl = lowerAscii rName
        in
          if StringSet.member (!seenOverrideRolesRef, rl) then ()
          else
            (seenOverrideRolesRef := StringSet.add (!seenOverrideRolesRef, rl);
             hierOverridesRef := (rName, hName) :: (!hierOverridesRef))
        end

      (* Build minimal subcube_req per measureGroup (ONLY including referenced dim roles!) *)
      val reqs =
        StringMap.foldli (fn (mgName, measList, acc) =>
          case List.find (fn (mg : CubeSchema.measure_group) => #name mg = mgName) (#measureGroups (#schema cube)) of
            NONE => acc
          | SOME mg =>
              let
                val mgRoleSet =
                  List.foldl (fn (du : CubeSchema.dim_usage, s) =>
                    StringSet.add (s, lowerAscii (#roleName du))) StringSet.empty (#dimUsages mg)
                val relevantSlots =
                  List.filter (fn (sl : CubeMdxFns.hier_slot, _) =>
                    StringSet.member (mgRoleSet, lowerAscii (#roleName sl))) activeHierSlots

                (* Group active slots by dimRole, separating non-All slots per hierarchy *)
                type role_slot_info = CubeMdxFns.hier_slot * int list * int list * bool * int
                val byRoleRef = ref (StringMap.empty : (string * role_slot_info list) StringMap.map)
                val () =
                  List.app (fn (sl : CubeMdxFns.hier_slot, ids) =>
                    let
                      val rName = #roleName sl
                      val rLow = lowerAscii rName
                      val h = #hier sl
                      val allIdOpt = Option.map #id (CubeDim.allMember h)
                      val nonAllIds =
                        List.filter (fn id =>
                          case allIdOpt of SOME aid => id <> aid | NONE => true) ids
                      val maxD =
                        List.foldl (fn (id, mx) =>
                          if id >= 0 andalso id < CubeDim.memberCount h then
                            let val mi = CubeDim.memberById (h, id)
                            in if #isAll mi then mx else Int.max (mx, #levelDepth mi) end
                          else mx) ~1 ids
                      val defH = CubeDim.hierName (CubeDim.defaultHierarchy (#dim sl))
                      val isOv = lowerAscii (#hierName sl) <> lowerAscii defH
                      val (_, prevList) = Option.getOpt (StringMap.find (!byRoleRef, rLow), (rName, []))
                    in
                      byRoleRef := StringMap.insert (!byRoleRef, rLow, (rName, (sl, ids, nonAllIds, isOv, maxD) :: prevList))
                    end) relevantSlots

                val dfAccRef = ref ([] : (string * int list) list)
                val cidAccRef = ref ([] : (string * int) list)
                val () =
                  StringMap.app (fn (rName, slotInfos) =>
                    let
                      val nonAllSlots =
                        List.filter (fn (_, _, nonAllIds, _, _) => not (List.null nonAllIds)) slotInfos
                    in
                      case nonAllSlots of
                        [] => ()
                      | [(sl, ids, _, isOv, maxD)] =>
                          (dfAccRef := (rName, dedupInts ids) :: (!dfAccRef);
                           if maxD > 0 then cidAccRef := (rName, maxD) :: (!cidAccRef) else ();
                           if isOv then (addHierOverride (rName, #hierName sl); needDefaultHierOnlyRef := false) else ())
                      | many =>
                          let
                            val _ = needDefaultHierOnlyRef := false
                            (* Prefer default hierarchy as primary if active *)
                            val (primOpt, othersRev) =
                              List.foldl (fn (info as (_, _, _, isOv, _), (pOpt, rest)) =>
                                case pOpt of
                                  NONE => if not isOv then (SOME info, rest) else (NONE, info :: rest)
                                | SOME _ => (pOpt, info :: rest)) (NONE, []) many
                            val ((pSl, pIds, _, pIsOv, pMaxD), secondaries) =
                              case primOpt of
                                SOME p => (p, List.rev othersRev)
                              | NONE => (List.hd many, List.tl many)
                            val allSecSingle =
                              List.all (fn (_, ids, _, _, _) => List.length ids = 1) secondaries
                          in
                            if pIsOv then addHierOverride (rName, #hierName pSl) else ();
                            if allSecSingle then
                              (dfAccRef := (rName, dedupInts pIds) :: (!dfAccRef);
                               if pMaxD > 0 then cidAccRef := (rName, pMaxD) :: (!cidAccRef) else ();
                               List.app (fn (sSl, sIds, _, _, _) =>
                                 extraDimFiltersRef := (rName, #hierName sSl, dedupInts sIds) :: (!extraDimFiltersRef))
                                 secondaries)
                            else ()
                          end
                    end) (!byRoleRef)
              in
                {
                  measureGroup = mgName,
                  measures = dedupStringsCi measList,
                  cuboidId = CubeMolap.normalizeId (!cidAccRef),
                  dimFilters = !dfAccRef
                } :: acc
              end) [] (!byMgRef)
    in
      {
        reqs = List.rev reqs,
        hierOverrides = !hierOverridesRef,
        extraDimFilters = !extraDimFiltersRef,
        needDefaultHierOnly = !needDefaultHierOnlyRef
      }
    end

  (* ---- Subselect Domain Extraction ---- *)

  fun extractDomainFromCellSet (slots : CubeMdxFns.hier_slot list, cs : CellSet.t)
      : IntSet.set CubeMdxFns.HierMap.map * StringSet.set option =
    let
      val hMapRef = ref (CubeMdxFns.HierMap.empty : IntSet.set CubeMdxFns.HierMap.map)
      val measSetRef = ref (NONE : StringSet.set option)

      fun addMember (mi : CubeDim.member_info) =
        let
          val dLow = lowerAscii (#dimName mi)
          val hLow = lowerAscii (#hierName mi)
        in
          if dLow = "measures" then
            let val prev = Option.getOpt (!measSetRef, StringSet.empty)
            in measSetRef := SOME (StringSet.add (prev, lowerAscii (#name mi))) end
          else
            let
              val key =
                case List.find (fn (sl : CubeMdxFns.hier_slot) =>
                       lowerAscii (#roleName sl) = dLow andalso lowerAscii (#hierName sl) = hLow) slots of
                  SOME sl => #key sl
                | NONE => (dLow, hLow)
              val prev = Option.getOpt (CubeMdxFns.HierMap.find (!hMapRef, key), IntSet.empty)
            in
              hMapRef := CubeMdxFns.HierMap.insert (!hMapRef, key, IntSet.add (prev, #id mi))
            end
        end

      val () =
        Vector.app (fn (ax : CellSet.axis) =>
          Vector.app (fn (pos : CellSet.axis_pos) =>
            List.app addMember (#members pos)) (#positions ax)) (CellSet.axes cs)
      val () = List.app addMember (CellSet.slicer cs)
    in
      (!hMapRef, !measSetRef)
    end

  (* ---- Main Query Execution & Planning ---- *)

  fun planSelectWithDepth (cube : cube_rep, depth : int, q : MdxAst.select_query) : CubePlan.t =
    let
      val () =
        if depth > #maxXmlDepth (#limits cube) then
          raise EvalError "Subselect nesting depth exceeds maxXmlDepth"
        else ()
      val MdxAst.SelectQuery sq = q
      val effectiveCube =
        case #from sq of
          MdxAst.FromCube _ => cube
        | MdxAst.FromSubselect _ => cube (* Subselect uses same underlying storage/schema *)
      val slotsInfo = buildSlotInfo effectiveCube
      val rules = compileAllRules (effectiveCube, #slots slotsInfo, #dimSlots slotsInfo, #withItems sq)
      val {reqs, hierOverrides, extraDimFilters = _, needDefaultHierOnly} = extractSubcubeRequests (effectiveCube, slotsInfo, rules, q)

      val effMode =
        if needDefaultHierOnly then #mode effectiveCube else CubeStore.ModeRolap

      val mgMap =
        List.foldl (fn (mg : CubeSchema.measure_group, mp) =>
          StringMap.insert (mp, lowerAscii (#name mg), mg)) StringMap.empty (#measureGroups (#schema effectiveCube))

      val planInfos =
        List.map (fn req =>
          let
            val mg = StringMap.lookup (mgMap, lowerAscii (#measureGroup req))
            val fact = findFact (#facts effectiveCube, #name mg)
          in
            CubeRolap.planSubcube {
              mg = mg,
              dims = #dims effectiveCube,
              fact = fact,
              mode = effMode,
              store = #store effectiveCube,
              roleOpt = #roleOpt effectiveCube,
              hierOverrides = hierOverrides,
              req = req
            }
          end) reqs

      fun routeToNode (pInfo : CubeRolap.plan_info) : CubePlan.plan_node =
        let
          val baseNode =
            case #route pInfo of
              CubeRolap.RouteMolap r => CubePlan.MolapCuboidScan r
            | CubeRolap.RouteRolapRel r => CubePlan.RolapRelScan r
            | CubeRolap.RouteRolapSqlite r => CubePlan.RolapSqlitePushdown r
          val withPc =
            List.foldl (fn ((dr, hn), nd) =>
              CubePlan.ParentChildRollup {dimRole = dr, hierName = hn, child = nd})
              baseNode (#parentChild pInfo)
          val withSemi =
            List.foldl (fn ((mNm, ak, td), nd) =>
              CubePlan.SemiAdditiveScan {measure = mNm, aggKind = ak, timeDim = td, child = nd})
              withPc (#semiAdditive pInfo)
        in
          withSemi
        end

      val leafNodes =
        case planInfos of
          [] =>
            [CubePlan.RolapRelScan {measureGroup = "", cuboidId = [], relPlanDesc = "empty"}]
        | _ => List.map routeToNode planInfos

      val totalCost = List.foldl (fn (pi, acc) => acc + #estimatedCost pi) 0.0 planInfos

      val calcNames = List.map (fn (cm : CubeMdxFns.calc_member_entry) => #uniqueName cm) (#calcMembers rules)
      val maxSo =
        List.foldl (fn (cm : CubeMdxFns.calc_member_entry, mx) => Int.max (mx, #solveOrder cm)) 0 (#calcMembers rules)
      val scopeCnt = List.length (#scriptRules rules) + List.length (#cellCalcs rules)

      val withCalc =
        if List.null calcNames andalso scopeCnt = 0 then
          (case leafNodes of [n] => n | ns => CubePlan.CalcPassEval {calcMembers = [], scopeCount = 0, maxSolveOrder = 0, children = ns})
        else
          CubePlan.CalcPassEval {
            calcMembers = calcNames,
            scopeCount = scopeCnt,
            maxSolveOrder = maxSo,
            children = leafNodes
          }

      val withWb =
        case #scenarioOpt effectiveCube of
          NONE => withCalc
        | SOME sc =>
            if CubeWriteback.deltaCount sc = 0 then withCalc
            else CubePlan.WritebackOverlay {
              scenarioName = CubeWriteback.name sc,
              deltaCount = CubeWriteback.deltaCount sc,
              child = withCalc
            }

      val withSec =
        case #roleOpt effectiveCube of
          NONE => withWb
        | SOME r =>
            let val vt = List.exists (fn (hg : CubeSecurity.hierarchy_grant) => #visualTotals hg) (#hierarchyGrants r)
            in CubePlan.SecurityFilter {roleName = #name r, visualTotals = vt, child = withWb} end

      val nonEmptyAxs =
        List.mapPartial (fn (ax : MdxAst.axis_spec) =>
          if #nonEmpty ax then SOME (MdxAst.axisOrdinal (#axis ax)) else NONE) (#axes sq)

      val rootNode = CubePlan.AxisAssemble {
        axisCount = List.length (#axes sq),
        nonEmptyAxes = nonEmptyAxs,
        dialect = #dialect effectiveCube,
        child = withSec
      }

      val planSubcubes : CubePlan.subcube_req list =
        List.map (fn r => {
          measureGroup = #measureGroup r,
          measures = #measures r,
          cuboidId = #cuboidId r,
          dimFilters = #dimFilters r
        }) reqs
    in
      CubePlan.make {
        cubeName = #name (#schema effectiveCube),
        mode = effMode,
        root = rootNode,
        subcubes = planSubcubes,
        estimatedCost = totalCost
      }
    end

  and exprUsesOneArgProperties (e : MdxAst.expr) : bool =
        case e of
          MdxAst.LitVal _ => false
        | MdxAst.ThisRef => false
        | MdxAst.MunRef _ => false
        | MdxAst.TupleExpr es => List.exists exprUsesOneArgProperties es
        | MdxAst.SetExpr es => List.exists exprUsesOneArgProperties es
        | MdxAst.UnOp (_, a) => exprUsesOneArgProperties a
        | MdxAst.BinOp (_, a, b) => exprUsesOneArgProperties a orelse exprUsesOneArgProperties b
        | MdxAst.DotProp (a, _) => exprUsesOneArgProperties a
        | MdxAst.MethodCall (a, _, args) =>
            exprUsesOneArgProperties a orelse List.exists exprUsesOneArgProperties args
        | MdxAst.FuncCall (fnNm, args) =>
            (upperAscii fnNm = "PROPERTIES" andalso List.length args = 1)
            orelse List.exists exprUsesOneArgProperties args
        | MdxAst.IIfExpr (c, t, f) =>
            exprUsesOneArgProperties c orelse exprUsesOneArgProperties t orelse exprUsesOneArgProperties f
        | MdxAst.CaseSimple (s, bs, elOpt) =>
            exprUsesOneArgProperties s
            orelse List.exists (fn (k, v) => exprUsesOneArgProperties k orelse exprUsesOneArgProperties v) bs
            orelse (case elOpt of SOME el => exprUsesOneArgProperties el | NONE => false)
        | MdxAst.CaseSearched (bs, elOpt) =>
            List.exists (fn (p, v) => exprUsesOneArgProperties p orelse exprUsesOneArgProperties v) bs
            orelse (case elOpt of SOME el => exprUsesOneArgProperties el | NONE => false)

  and executeSelectCore (cube : cube_rep, depth : int, q : MdxAst.select_query, positionsOnly : bool) : CellSet.t =
    let
      val () =
        if depth > #maxXmlDepth (#limits cube) then
          raise EvalError "Subselect nesting depth exceeds maxXmlDepth"
        else ()
      val MdxAst.SelectQuery sq = q

      (* Check cube access security *)
      val () =
        case #roleOpt cube of
          SOME r =>
            if not (CubeSecurity.canAccessCube (r, #name (#schema cube))) then
              raise EvalError ("Role '" ^ #name r ^ "' is not authorized to access cube '" ^ #name (#schema cube) ^ "'")
            else ()
        | NONE => ()

      val slotsInfo = buildSlotInfo cube
      val slots = #slots slotsInfo
      val slotMap = #slotMap slotsInfo
      val dimSlots = #dimSlots slotsInfo
      val measMap = #measMap slotsInfo

      (* Handle FROM (SELECT ...) subselect domain *)
      val (domainOpt, subselectVisMap) =
        case #from sq of
          MdxAst.FromCube _ => (NONE, CubeMdxFns.HierMap.empty)
        | MdxAst.FromSubselect subQ =>
            let
              val subCs = executeSelectWithDepth (cube, depth + 1, subQ)
              val dom as (hMap, _) = extractDomainFromCellSet (slots, subCs)
              val visMap =
                CubeMdxFns.HierMap.foldli (fn (hk, idSet, vAcc) =>
                  if IntSet.isEmpty idSet then vAcc
                  else
                    case CubeMdxFns.HierMap.find (slotMap, hk) of
                      NONE => vAcc
                    | SOME sl =>
                        let
                          val h = #hier sl
                          (* Find all ancestors of members in idSet that are NOT themselves in idSet *)
                          val ancToChildrenRef = ref (IntMap.empty : CubeMdxFns.member_item list IntMap.map)
                          val topIds =
                            List.filter (fn id =>
                              let val ancs = CubeDim.ancestors (h, id)
                              in not (List.exists (fn a => a <> id andalso IntSet.member (idSet, a)) ancs) end)
                              (IntSet.foldr op:: [] idSet)
                          val () =
                            if List.null topIds then ()
                            else
                              (* Collect all strict ancestors of topIds not in idSet *)
                              let
                                val ancSet =
                                  List.foldl (fn (tid, s) =>
                                    List.foldl (fn (a, s2) =>
                                      if a <> tid andalso not (IntSet.member (idSet, a)) then IntSet.add (s2, a)
                                      else s2) s (CubeDim.ancestors (h, tid))) IntSet.empty topIds
                              in
                                IntSet.app (fn ancId =>
                                  let
                                    val matching =
                                      List.mapPartial (fn tid =>
                                        if List.exists (fn a => a = ancId) (CubeDim.ancestors (h, tid)) then
                                          SOME (CubeMdxFns.mkDimMember (sl, CubeDim.memberById (h, tid)))
                                        else NONE) topIds
                                  in
                                    if not (List.null matching) then
                                      ancToChildrenRef := IntMap.insert (!ancToChildrenRef, ancId, matching)
                                    else ()
                                  end) ancSet
                              end
                        in
                          if IntMap.isEmpty (!ancToChildrenRef) then vAcc
                          else CubeMdxFns.HierMap.insert (vAcc, hk, !ancToChildrenRef)
                        end) CubeMdxFns.HierMap.empty hMap
            in
              (SOME dom, visMap)
            end

      val rules = compileAllRules (cube, slots, dimSlots, #withItems sq)
      val {reqs, hierOverrides, extraDimFilters, needDefaultHierOnly} =
        if positionsOnly then
          {reqs = [], hierOverrides = [], extraDimFilters = [], needDefaultHierOnly = true}
        else
          extractSubcubeRequests (cube, slotsInfo, rules, q)
      val effMode = if needDefaultHierOnly then #mode cube else CubeStore.ModeRolap

      (* Execute batched subcube requests upfront *)
      val initialBatch =
        if List.null reqs then {cache = CubeRolap.emptyCache, stats = CubeRolap.emptyStats}
        else
          CubeRolap.evalSubcubeBatches {
            schema = #schema cube,
            dims = #dims cube,
            facts = #facts cube,
            mode = effMode,
            store = #store cube,
            roleOpt = #roleOpt cube,
            hierOverrides = hierOverrides,
            extraDimFilters = extraDimFilters,
            reqs = reqs
          }

      (* Query-local mutable cache + pre-fetched domain tracker for rare dynamic misses *)
      val cacheRef = ref (#cache initialBatch)
      val statsRef = ref (#stats initialBatch)
      val fetchedDomainRef =
        ref (List.foldl (fn (req : CubeRolap.subcube_req, mp) =>
               let
                 val prevMeas = Option.getOpt (StringMap.find (mp, #measureGroup req), StringSet.empty)
                 val nextMeas = List.foldl (fn (m, s) => StringSet.add (s, lowerAscii m)) prevMeas (#measures req)
               in
                 StringMap.insert (mp, #measureGroup req, nextMeas)
               end) StringMap.empty reqs)

      val fetchedDimIdsRef : IntSet.set StringMap.map ref =
        ref (List.foldl (fn (req : CubeRolap.subcube_req, mp) =>
               List.foldl (fn ((rn, ids), m2) =>
                 let
                   val rl = lowerAscii rn
                   val prev = Option.getOpt (StringMap.find (m2, rl), IntSet.empty)
                   val next = List.foldl (fn (id, s) => IntSet.add (s, id)) prev ids
                 in
                   StringMap.insert (m2, rl, next)
                 end) mp (#dimFilters req)) StringMap.empty reqs)

      val scenByMeas = indexScenarioDeltas (#scenarioOpt cube)
      val hasScenarioDeltas = not (StringMap.isEmpty scenByMeas)

      fun normOverridesList (ovs : (string * string) list) : (string * string) list =
        ListSort.sort (fn ((r1, h1), (r2, h2)) =>
          case String.compare (lowerAscii r1, lowerAscii r2) of
            EQUAL => String.compare (lowerAscii h1, lowerAscii h2)
          | ord => ord)
          (List.map (fn (r, h) => (lowerAscii r, lowerAscii h)) ovs)

      fun normExtraDfsList (eds : (string * string * CubeDim.member_id list) list)
          : (string * string * CubeDim.member_id list) list =
        ListSort.sort (fn ((r1, h1, _), (r2, h2, _)) =>
          case String.compare (lowerAscii r1, lowerAscii r2) of
            EQUAL => String.compare (lowerAscii h1, lowerAscii h2)
          | ord => ord)
          (List.map (fn (r, h, ids) =>
            (lowerAscii r, lowerAscii h, ListSort.sort Int.compare ids)) eds)

      val normHierOverrides = normOverridesList hierOverrides
      val normExtraDimFilters = normExtraDfsList extraDimFilters

      (* Precompute per-measure-group metadata once per query *)
      type du_prep = {
        rName : string,
        rLow : string,
        matchingSlots : (CubeMdxFns.hier_slot * bool * int option) list,
        defaultSlot : CubeMdxFns.hier_slot,
        defaultSlotIsOv : bool
      }
      type mg_prep = {
        mg : CubeSchema.measure_group,
        dum : CubeSchema.dim_usage StringMap.map,
        unrelatedSlots : CubeMdxFns.hier_slot list,
        duPreps : du_prep list
      }

      val mgPrepMap : mg_prep StringMap.map =
        List.foldl (fn (mg : CubeSchema.measure_group, mp) =>
          let
            val dum = List.foldl (fn (du : CubeSchema.dim_usage, m2) =>
              StringMap.insert (m2, lowerAscii (#roleName du), du)) StringMap.empty (#dimUsages mg)
            val unrelated =
              if #ignoreUnrelatedDims mg then []
              else
                CubeMdxFns.HierMap.foldli (fn ((rLow, _), sl : CubeMdxFns.hier_slot, acc) =>
                  if StringMap.member (dum, rLow) then acc
                  else sl :: acc) [] slotMap
            val duPreps =
              List.map (fn (du : CubeSchema.dim_usage) =>
                let
                  val rName = #roleName du
                  val rLow = lowerAscii rName
                  val (nonOvRev, ovRev) =
                    CubeMdxFns.HierMap.foldri (fn ((rk, _), sl : CubeMdxFns.hier_slot, (nAcc, oAcc)) =>
                      if rk = rLow then
                        let
                          val defH = CubeDim.hierName (CubeDim.defaultHierarchy (#dim sl))
                          val isOv = lowerAscii (#hierName sl) <> lowerAscii defH
                          val allIdOpt = Option.map #id (CubeDim.allMember (#hier sl))
                          val entry = (sl, isOv, allIdOpt)
                        in
                          if isOv then (nAcc, entry :: oAcc) else (entry :: nAcc, oAcc)
                        end
                      else (nAcc, oAcc)) ([], []) slotMap
                  val matching = List.rev nonOvRev @ List.rev ovRev
                  val defSlot =
                    case StringMap.find (dimSlots, rLow) of
                      SOME (s :: _) => s
                    | _ => raise EvalError ("Missing slot for " ^ rName)
                  val defH = CubeDim.hierName (CubeDim.defaultHierarchy (#dim defSlot))
                  val defSlotIsOv = lowerAscii (#hierName defSlot) <> lowerAscii defH
                in
                  {
                    rName = rName,
                    rLow = rLow,
                    matchingSlots = matching,
                    defaultSlot = defSlot,
                    defaultSlotIsOv = defSlotIsOv
                  }
                end) (#dimUsages mg)
          in
            StringMap.insert (mp, lowerAscii (#name mg), {
              mg = mg,
              dum = dum,
              unrelatedSlots = unrelated,
              duPreps = duPreps
            })
          end) StringMap.empty (#measureGroups (#schema cube))

      (* Cache lowerAscii(measName) + measMap lookup *)
      val measRawTbl : (string * (CubeSchema.measure_def * string) option) StringTable.table =
        StringTable.new 32

      fun resolveMeasRaw (mName : string) : string * (CubeSchema.measure_def * string) option =
        case StringTable.find (measRawTbl, mName) of
          SOME hit => hit
        | NONE =>
            let
              val mLow = lowerAscii mName
              val found = StringMap.find (measMap, mLow)
              val res = (mLow, found)
            in
              StringTable.insert (measRawTbl, mName, res);
              res
            end

      val pass0MemoTbl : CubeVal.cell_val StringTable.table = StringTable.new 256

      (* Helper: Base Pass 0 cell lookup (with dynamic fallback if outside pre-fetched batch) *)
      fun lookupPass0With (mLow : string, measOpt : (CubeSchema.measure_def * string) option, cKey : string, ctx : CubeMdxFns.coord_ctx) : CubeVal.cell_val =
        case StringTable.find (pass0MemoTbl, cKey) of
          SOME v => v
        | NONE =>
            let
              val roleDenied =
                case #roleOpt cube of
                  NONE => false
                | SOME r =>
                    (case measOpt of
                       SOME (md, _) => not (CubeSecurity.canAccessMeasure (r, #name md))
                     | NONE => false)
                    orelse
                    CubeMdxFns.HierMap.foldli (fn (hk, mid, denied) =>
                      if denied then true
                      else if mid < 0 then false
                      else
                        case CubeMdxFns.HierMap.find (slotMap, hk) of
                          SOME sl => not (CubeSecurity.isMemberAllowed (r, #hier sl, mid))
                        | NONE => false) false (#coords ctx)
              val v =
                if roleDenied then CubeVal.VError CubeVal.SecurityDenied
                else
                case measOpt of
                  NONE => CubeVal.Empty
                | SOME (md, mgName) =>
                    let
                      val prep = StringMap.lookup (mgPrepMap, lowerAscii mgName)
                      val unrelatedNonAll =
                        List.exists (fn (sl : CubeMdxFns.hier_slot) =>
                          case CubeMdxFns.HierMap.find (#coords ctx, #key sl) of
                            SOME mid =>
                              mid >= 0 andalso mid < CubeDim.memberCount (#hier sl)
                              andalso not (#isAll (CubeDim.memberById (#hier sl, mid)))
                          | NONE => false) (#unrelatedSlots prep)
                    in
                      if unrelatedNonAll then CubeVal.Empty
                      else
                        let
                          fun buildDp ([], dpAcc, ovAcc, exAcc) =
                                (List.rev dpAcc, List.rev ovAcc, List.rev exAcc)
                            | buildDp ((dp : du_prep) :: rest, dpAcc, ovAcc, exAcc) =
                                let
                                  val nonAllActive =
                                    List.mapPartial (fn (sl : CubeMdxFns.hier_slot, isOv, allIdOpt) =>
                                      case CubeMdxFns.HierMap.find (#coords ctx, #key sl) of
                                        SOME id =>
                                          if id >= 0 then
                                            let
                                              val isAllId =
                                                case allIdOpt of
                                                  SOME aid => id = aid
                                                | NONE => false
                                            in
                                              if isAllId then NONE else SOME (sl, id, isOv)
                                            end
                                          else NONE
                                      | NONE => NONE) (#matchingSlots dp)
                                  val (sl, mid, isOv, exRest) =
                                    case nonAllActive of
                                      [] => (#defaultSlot dp, #defaultId (#defaultSlot dp), #defaultSlotIsOv dp, [])
                                    | [single] => (#1 single, #2 single, #3 single, [])
                                    | primary :: others =>
                                        let
                                          val exs = List.map (fn (sli, midi, _) => (#rName dp, #hierName sli, [midi])) others
                                        in
                                          (#1 primary, #2 primary, #3 primary, exs)
                                        end
                                  val ovAcc' =
                                    if isOv then (#rName dp, #hierName sl) :: ovAcc else ovAcc
                                  val exAcc' = List.foldl op:: exAcc exRest
                                in
                                  buildDp (rest, ((#rName dp, mid), #rLow dp, sl, mid) :: dpAcc, ovAcc', exAcc')
                                end
                          val (dpFull, curOverrides, curExtraDfs) = buildDp (#duPreps prep, [], [], [])
                          val dimPairs = List.map #1 dpFull

                          val measCovered =
                            case StringMap.find (!fetchedDomainRef, mgName) of
                              SOME s => StringSet.member (s, mLow)
                            | NONE => false
                          val dimsCovered =
                            List.all (fn ((_, _), rLow, sl, mid) =>
                              case StringMap.find (!fetchedDimIdsRef, rLow) of
                                SOME is => IntSet.member (is, mid)
                              | NONE => mid = #defaultId sl) dpFull

                          val sameOverrides =
                            (List.null curOverrides andalso List.null normHierOverrides)
                            orelse normOverridesList curOverrides = normHierOverrides
                          val sameExtraDfs =
                            (List.null curExtraDfs andalso List.null normExtraDimFilters)
                            orelse normExtraDfsList curExtraDfs = normExtraDimFilters
                          val sameQueryScope = sameOverrides andalso sameExtraDfs

                          val baseV =
                            if measCovered andalso dimsCovered andalso sameQueryScope then
                              Option.getOpt (CubeRolap.lookupCell (!cacheRef, #name md, dimPairs), CubeVal.Empty)
                            else
                              let
                                val df = List.map (fn (rName, mid) => (rName, [mid])) dimPairs
                                val cid =
                                  CubeMolap.normalizeId (
                                    List.mapPartial (fn ((rName, _), _, sl, mid) =>
                                      let val mi = CubeDim.memberById (#hier sl, mid)
                                      in if #isAll mi then NONE else SOME (rName, #levelDepth mi) end) dpFull)
                                val onDemandReq : CubeRolap.subcube_req = {
                                  measureGroup = mgName,
                                  measures = [#name md],
                                  cuboidId = cid,
                                  dimFilters = df
                                }
                                val res =
                                  CubeRolap.evalSubcubeBatches {
                                    schema = #schema cube,
                                    dims = #dims cube,
                                    facts = #facts cube,
                                    mode = if List.null curOverrides andalso List.null curExtraDfs then effMode else CubeStore.ModeRolap,
                                    store = #store cube,
                                    roleOpt = #roleOpt cube,
                                    hierOverrides = curOverrides,
                                    extraDimFilters = curExtraDfs,
                                    reqs = [onDemandReq]
                                  }
                              in
                                statsRef := CubeRolap.addStats (!statsRef, #stats res);
                                if sameQueryScope then
                                  (cacheRef := CubeRolap.mergeCaches (!cacheRef, #cache res);
                                   let
                                     val prevM = Option.getOpt (StringMap.find (!fetchedDomainRef, mgName), StringSet.empty)
                                   in
                                     fetchedDomainRef := StringMap.insert (!fetchedDomainRef, mgName, StringSet.add (prevM, mLow))
                                   end;
                                   List.app (fn ((_, _), rl, _, id) =>
                                     let
                                       val prev = Option.getOpt (StringMap.find (!fetchedDimIdsRef, rl), IntSet.empty)
                                     in
                                       fetchedDimIdsRef := StringMap.insert (!fetchedDimIdsRef, rl, IntSet.add (prev, id))
                                     end) dpFull;
                                   Option.getOpt (CubeRolap.lookupCell (!cacheRef, #name md, dimPairs), CubeVal.Empty))
                                else
                                  Option.getOpt (CubeRolap.lookupCell (#cache res, #name md, dimPairs), CubeVal.Empty)
                              end
                        in
                          if not hasScenarioDeltas then baseV
                          else
                            let
                              val scenDelta =
                                computeScenarioDeltaForCell (slotMap, #dum prep, scenByMeas, md, #coords ctx)
                            in
                              if CubeVal.isEmpty scenDelta then baseV
                              else CubeVal.add (baseV, scenDelta)
                            end
                        end
                    end
            in
              StringTable.insert (pass0MemoTbl, cKey, v);
              v
            end

      val nSlots = CubeMdxFns.HierMap.size slotMap

      (* Compact Context Key & Rule Evaluator *)
      fun ctxCoordKeyWith (mLow : string, ctx : CubeMdxFns.coord_ctx) : string =
        let
          val idList = CubeMdxFns.HierMap.foldr (fn (id, acc) => id :: acc) [] (#coords ctx)
        in
          if CubeMdxFns.HierMap.size (#coords ctx) = nSlots then
            (case idList of
               [] => mLow ^ "@"
             | [a] => mLow ^ "@" ^ Int.toString a
             | [a, b] => mLow ^ "@" ^ Int.toString a ^ "," ^ Int.toString b
             | [a, b, c] => mLow ^ "@" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c
             | _ => mLow ^ "@" ^ String.concatWith "," (List.map Int.toString idList))
          else
            let
              val parts =
                CubeMdxFns.HierMap.foldri (fn ((r, h), id, acc) =>
                  (r ^ "." ^ h ^ "=" ^ Int.toString id) :: acc) [] (#coords ctx)
            in
              mLow ^ "@" ^ String.concatWith "," (List.rev parts)
            end
        end

      fun ctxCoordKey (ctx : CubeMdxFns.coord_ctx) : string =
        ctxCoordKeyWith (#1 (resolveMeasRaw (#measName ctx)), ctx)

      val axisSetsRef = ref (IntMap.empty : CubeMdxFns.mdx_set IntMap.map)
      val axisPriorityRef = ref (CubeMdxFns.HierMap.empty : int CubeMdxFns.HierMap.map)

      datatype compiled_subcube_item =
        CSubMeas of string
      | CSubDim of {slot : CubeMdxFns.hier_slot, targetId : int, descSet : IntSet.set option}

      val compiledSubcubeCacheRef = ref (IntMap.empty : compiled_subcube_item list list list IntMap.map)

      (* Forward recursive evaluator references *)
      val evalExprRef : (CubeMdxFns.coord_ctx -> MdxAst.expr -> CubeMdxFns.mdx_val) ref =
        ref (fn _ => fn _ => CubeMdxFns.ValScalar CubeVal.Empty)
      val evalCtxCellRef : (CubeMdxFns.coord_ctx -> CubeVal.cell_val) ref =
        ref (fn _ => CubeVal.Empty)
      val evalCtxCellWithFormatRef : (CubeMdxFns.coord_ctx -> CubeVal.cell_val * string option * int) ref =
        ref (fn _ => (CubeVal.Empty, NONE, 0))

      val curEnvRef : CubeMdxFns.eval_env ref =
        ref {
          schema = #schema cube,
          slots = slots,
          slotMap = slotMap,
          dimSlots = dimSlots,
          measMap = measMap,
          calcMembers = #calcMembers rules,
          namedSets = #namedSets rules,
          roleOpt = #roleOpt cube,
          dialect = #dialect cube,
          limits = #limits cube,
          domainOpt = domainOpt,
          axisSets = IntMap.empty,
          evalExpr = fn _ => fn _ => CubeMdxFns.ValScalar CubeVal.Empty,
          evalScalar = fn _ => fn _ => CubeVal.Empty,
          evalCtxCell = fn _ => CubeVal.Empty
        }

      fun evalExprFn c e = (!evalExprRef) c e
      fun evalScalarFn c e = CubeMdxFns.coerceToScalar (!curEnvRef, c, (!evalExprRef) c e)
      fun evalCtxCellFn c = (!evalCtxCellRef) c

      fun rebuildEnv () : unit =
        curEnvRef := {
          schema = #schema cube,
          slots = slots,
          slotMap = slotMap,
          dimSlots = dimSlots,
          measMap = measMap,
          calcMembers = #calcMembers rules,
          namedSets = #namedSets rules,
          roleOpt = #roleOpt cube,
          dialect = #dialect cube,
          limits = #limits cube,
          domainOpt = domainOpt,
          axisSets = !axisSetsRef,
          evalExpr = evalExprFn,
          evalScalar = evalScalarFn,
          evalCtxCell = evalCtxCellFn
        }

      val () = rebuildEnv ()

      fun compiledTupleMatchesCtx (mLow : string, ctx : CubeMdxFns.coord_ctx, items : compiled_subcube_item list) : bool =
        List.all (fn item =>
          case item of
            CSubMeas targetLow => mLow = targetLow
          | CSubDim {slot, targetId, descSet} =>
              let
                val curId = CubeMdxFns.currentIdForSlot (ctx, slot)
              in
                if curId = targetId then true
                else
                  case descSet of
                    NONE => false
                  | SOME ds => curId >= 0 andalso IntSet.member (ds, curId)
              end) items

      fun evalSubcubeList (ruleId : int, subcubes : MdxAst.expr list list) : compiled_subcube_item list list list =
        case IntMap.find (!compiledSubcubeCacheRef, ruleId) of
          SOME cached => cached
        | NONE =>
            let
              val env = !curEnvRef
              val baseCtx : CubeMdxFns.coord_ctx = {
                coords = CubeMdxFns.HierMap.map (fn (sl : CubeMdxFns.hier_slot) => #defaultId sl) slotMap,
                measName = Option.getOpt (#defaultMeasure (#schema cube), ""),
                visMap = CubeMdxFns.HierMap.empty,
                curTuple = NONE,
                scriptPass = #maxScriptPass rules,
                activeStack = []
              }
              fun evalClause (e : MdxAst.expr) : CubeMdxFns.mdx_set =
                case (!evalExprRef) baseCtx e of
                  CubeMdxFns.ValSet s => s
                | CubeMdxFns.ValMember m => [[m]]
                | CubeMdxFns.ValTuple t => [t]
                | CubeMdxFns.ValLevel (r, h, li) =>
                    let val sl = CubeMdxFns.getSlot (env, r, h)
                    in List.map (fn m => [m]) (CubeMdxFns.levelMembersList (env, sl, #depth li, true)) end
                | CubeMdxFns.ValHierarchy sl =>
                    List.map (fn m => [m]) (CubeMdxFns.allHierMembers (env, sl, true))
                | CubeMdxFns.ValDimension (rn, _) =>
                    let val sl = CubeMdxFns.defaultSlotForDim (env, rn)
                    in List.map (fn m => [m]) (CubeMdxFns.allHierMembers (env, sl, true)) end
                | _ => []
              fun compileItem (item : CubeMdxFns.member_item) : compiled_subcube_item =
                case item of
                  CubeMdxFns.MeasMember {info, ...} => CSubMeas (lowerAscii (#name info))
                | CubeMdxFns.DimMember {roleName, hierName, info, isCalc, ...} =>
                    let
                      val sl = CubeMdxFns.getSlot (env, roleName, hierName)
                      val tid = if isCalc then ~1000000 - #id info else #id info
                      val dsOpt =
                        if isCalc orelse #isLeaf info then NONE
                        else
                          let
                            val vec = CubeDim.descendants (#hier sl, tid, NONE)
                            val s = Vector.foldl (fn (d, acc) => IntSet.add (acc, d)) (IntSet.singleton tid) vec
                          in
                            SOME s
                          end
                    in
                      CSubDim {slot = sl, targetId = tid, descSet = dsOpt}
                    end
              val compiled =
                List.map (fn exprList =>
                  let val rawSet = List.concat (List.map evalClause exprList)
                  in List.map (fn tup => List.map compileItem tup) rawSet end) subcubes
            in
              compiledSubcubeCacheRef := IntMap.insert (!compiledSubcubeCacheRef, ruleId, compiled);
              compiled
            end

      fun matchesSubcubes (mLow : string, ctx : CubeMdxFns.coord_ctx, ruleId : int, subcubes : MdxAst.expr list list) : bool =
        let val sets = evalSubcubeList (ruleId, subcubes)
        in List.all (fn s => List.exists (fn items => compiledTupleMatchesCtx (mLow, ctx, items)) s) sets end

      (* Pre-partition calcMembers & reverse scriptRules once per query *)
      val (measCalcByName, dimCalcList) =
        List.foldl (fn (cm : CubeMdxFns.calc_member_entry, (mAcc, dAcc)) =>
          let val rLow = lowerAscii (#dimRole cm)
          in
            if rLow = "measures" then
              let
                val nmLow = lowerAscii (#name cm)
                val prev = Option.getOpt (StringMap.find (mAcc, nmLow), [])
              in
                (StringMap.insert (mAcc, nmLow, prev @ [cm]), dAcc)
              end
            else
              let val hk = (rLow, lowerAscii (#hierName cm))
              in (mAcc, dAcc @ [(cm, hk, ~1000000 - #ruleId cm)]) end
          end) (StringMap.empty : CubeMdxFns.calc_member_entry list StringMap.map,
                [] : (CubeMdxFns.calc_member_entry * CubeMdxFns.hier_key * int) list) (#calcMembers rules)

      val revScriptRules = List.rev (#scriptRules rules)

      val hasOneArgProperties =
        List.exists (fn (cm : CubeMdxFns.calc_member_entry) => exprUsesOneArgProperties (#expr cm)) (#calcMembers rules)
        orelse List.exists (fn r =>
          case r of
            RuleWithCellCalc cc =>
              exprUsesOneArgProperties (#expr cc)
              orelse (case #condition cc of SOME ce => exprUsesOneArgProperties ce | NONE => false)
          | _ => false) (#cellCalcs rules)
        orelse List.exists (fn r =>
          case r of
            RuleScriptAssign a => exprUsesOneArgProperties (#expr a)
          | _ => false) (#scriptRules rules)
        orelse (case #roleOpt cube of
                  SOME r =>
                    (case #readExpr (#cellGrant r) of
                       SOME re => exprUsesOneArgProperties re
                     | NONE => false)
                | NONE => false)

      fun baseMeasureFormatOpt (measOpt : (CubeSchema.measure_def * string) option) : string option =
        case measOpt of
          SOME (md, _) => #formatString md
        | NONE => NONE

      val calcPassesRunRef = ref 0
      val munMemoTbl : CubeMdxFns.mdx_val StringTable.table = StringTable.new 64
      val cellMemoRef : ((CubeVal.cell_val * string option * int) * int) StringTable.table ref =
        ref (StringTable.new 512)
      val cycleOrLimitHitRef = ref 0
      val maxDepthReachedRef = ref 0
      val maxRecDepth = #maxRecursionDepth (#limits cube)
      val scriptPassPfxVec = Vector.tabulate (#maxScriptPass rules + 1, fn p => Int.toString p ^ "|")

      val cellCalcIdSet : IntSet.set =
        List.foldl (fn (RuleWithCellCalc cc, s) => IntSet.add (s, #ruleId cc)
                     | (_, s) => s) IntSet.empty (#cellCalcs rules)

      fun encodeVisItem (ch : CubeMdxFns.member_item) : string =
        case ch of
          CubeMdxFns.DimMember {info, visChildren = SOME sub, ...} =>
            Int.toString (#id info) ^ "(" ^ String.concatWith "," (List.map encodeVisItem sub) ^ ")"
        | _ => Int.toString (#id (CubeMdxFns.memberItemInfo ch))

      fun evalCellFull (ctx : CubeMdxFns.coord_ctx) : CubeVal.cell_val * string option * int =
        let
          val depth = List.length (#activeStack ctx)
          val () = if depth > !maxDepthReachedRef then maxDepthReachedRef := depth else ()
        in
          if depth >= maxRecDepth then
            (cycleOrLimitHitRef := !cycleOrLimitHitRef + 1;
             (CubeVal.VError (CubeVal.LimitExceeded "maxRecursionDepth"), NONE, 0))
          else
            let
              val (mLow, measOpt) = resolveMeasRaw (#measName ctx)
              val cKey = ctxCoordKeyWith (mLow, ctx)
              val curStack = #activeStack ctx
              val inSecCheck =
                not (List.null curStack)
                andalso List.exists (fn (_, r) => r = ~999999) curStack
              val cKeyInStack =
                not (List.null curStack)
                andalso List.exists (fn (ck, _) => ck = cKey) curStack
              val inCellCalcGuard =
                not (IntSet.isEmpty cellCalcIdSet)
                andalso List.exists (fn (_, r) =>
                  (r <= ~800000 andalso r > ~900000) orelse IntSet.member (cellCalcIdSet, r))
                  curStack
              val canMemo = not hasOneArgProperties andalso not inSecCheck andalso not inCellCalcGuard
              val visTag =
                if CubeMdxFns.HierMap.isEmpty (#visMap ctx) then ""
                else
                  let
                    val parts =
                      CubeMdxFns.HierMap.foldri (fn ((r, h), im, acc) =>
                        IntMap.foldri (fn (pid, chs, acc2) =>
                          let
                            val cIds = String.concatWith "," (List.map encodeVisItem chs)
                          in
                            (r ^ "." ^ h ^ ":" ^ Int.toString pid ^ "=[" ^ cIds ^ "]") :: acc2
                          end) acc im) [] (#visMap ctx)
                  in
                    "|V:" ^ String.concatWith ";" parts
                  end
              val memoKey =
                if canMemo then
                  let
                    val sp = #scriptPass ctx
                    val pfx =
                      if sp >= 0 andalso sp < Vector.length scriptPassPfxVec then
                        Vector.sub (scriptPassPfxVec, sp)
                      else Int.toString sp ^ "|"
                  in
                    if visTag = "" then pfx ^ cKey
                    else pfx ^ cKey ^ visTag
                  end
                else ""
              val earlyHitOpt =
                if canMemo andalso not cKeyInStack then
                  case StringTable.find (!cellMemoRef, memoKey) of
                    SOME (cachedRes, subDepth) =>
                      if depth + subDepth < maxRecDepth then
                        (if depth + subDepth > !maxDepthReachedRef then
                           maxDepthReachedRef := depth + subDepth
                         else ();
                         SOME cachedRes)
                      else NONE
                  | NONE => NONE
                else NONE
            in
              case earlyHitOpt of
                SOME hit => hit
              | NONE =>
                  let
                    (* Enforce role cellGrant.readExpr before calc members / SCOPE / VisualTotals / Pass 0 *)
                    val secAllowed =
                      case #roleOpt cube of
                        NONE => true
                      | SOME r =>
                          (case #readExpr (#cellGrant r) of
                             NONE => true
                           | SOME re =>
                               if inSecCheck then true
                               else
                                 let
                                   val secKey = ("__sec__", ~999999)
                                   val ctxSec : CubeMdxFns.coord_ctx = {
                                     coords = #coords ctx,
                                     measName = #measName ctx,
                                     visMap = #visMap ctx,
                                     curTuple = #curTuple ctx,
                                     scriptPass = #scriptPass ctx,
                                     activeStack = secKey :: curStack
                                   }
                                   val rv = CubeMdxFns.coerceToScalar (!curEnvRef, ctxSec, (!evalExprRef) ctxSec re)
                                 in
                                   CubeMdxFns.cellToBool rv
                                 end)
                  in
                    if not secAllowed then
                      let val deniedRes = (CubeVal.VError CubeVal.SecurityDenied, NONE, 0)
                      in
                        if canMemo then StringTable.insert (!cellMemoRef, memoKey, (deniedRes, 0)) else ();
                        deniedRes
                      end
                    else
                      let
                        fun axisRank (hk : CubeMdxFns.hier_key) : int =
                          Option.getOpt (CubeMdxFns.HierMap.find (!axisPriorityRef, hk), 9999)

                        fun betterCand ((so1, pr1, ax1, id1, _, _, _), (so2, pr2, ax2, id2, _, _, _)) =
                          case Int.compare (so1, so2) of
                            GREATER => true
                          | LESS => false
                          | EQUAL =>
                              (case Int.compare (pr1, pr2) of
                                 GREATER => true
                               | LESS => false
                               | EQUAL =>
                                   (case Int.compare (ax1, ax2) of
                                      LESS => true
                                    | GREATER => false
                                    | EQUAL => id1 > id2))

                        fun pickBest (cand, NONE) = SOME cand
                          | pickBest (cand, SOME b) = if betterCand (cand, b) then SOME cand else SOME b

                        (* Active WithCellCalc (skipping rules already active on cKey to allow CONDITION & pass-0 self-refs) *)
                        val bestFromCellCalcs =
                          if List.null (#cellCalcs rules) then NONE
                          else
                            List.foldl (fn (r, best) =>
                              case r of
                                RuleWithCellCalc cc =>
                                  let
                                    val rid = #ruleId cc
                                    val condTag = ~800000 - rid
                                    val alreadyActive =
                                      cKeyInStack
                                      andalso List.exists (fn (ck, rk) =>
                                        ck = cKey andalso (rk = rid orelse rk = condTag)) curStack
                                  in
                                    if alreadyActive then best
                                    else if matchesSubcubes (mLow, ctx, rid, [#subcube cc]) then
                                      let
                                        val condOk =
                                          case #condition cc of
                                            NONE => true
                                          | SOME ce =>
                                              let
                                                val ctxCond : CubeMdxFns.coord_ctx = {
                                                  coords = #coords ctx,
                                                  measName = #measName ctx,
                                                  visMap = #visMap ctx,
                                                  curTuple = #curTuple ctx,
                                                  scriptPass = #scriptPass ctx,
                                                  activeStack = (cKey, condTag) :: curStack
                                                }
                                              in
                                                CubeMdxFns.cellToBool ((#evalScalar (!curEnvRef)) ctxCond ce)
                                              end
                                      in
                                        if condOk then
                                          pickBest ((#solveOrder cc, 4, ~1, rid, #name cc,
                                                     #formatString cc, r), best)
                                        else best
                                      end
                                    else best
                                  end
                              | _ => best) NONE (#cellCalcs rules)

                        (* Active calcMembers (WithMember / CreateMember / SchemaCalc) *)
                        val bestFromMeas =
                          case StringMap.find (measCalcByName, mLow) of
                            NONE => bestFromCellCalcs
                          | SOME cms =>
                              let val rk = axisRank ("measures", "measures")
                              in
                                List.foldl (fn (cm : CubeMdxFns.calc_member_entry, best) =>
                                  pickBest ((#solveOrder cm, #priority cm, rk,
                                             #ruleId cm, #uniqueName cm, #formatString cm,
                                             RuleWithMember {entry = cm, axisOrder = rk}), best))
                                  bestFromCellCalcs cms
                              end

                        val bestCalcOpt =
                          if List.null dimCalcList then bestFromMeas
                          else
                            List.foldl (fn ((cm : CubeMdxFns.calc_member_entry, hk, negId), best) =>
                              case CubeMdxFns.HierMap.find (#coords ctx, hk) of
                                SOME mid =>
                                  if mid = negId then
                                    let val rk = axisRank hk
                                    in
                                      pickBest ((#solveOrder cm, #priority cm, rk,
                                                 #ruleId cm, #uniqueName cm, #formatString cm,
                                                 RuleWithMember {entry = cm, axisOrder = rk}), best)
                                    end
                                  else best
                              | NONE => best) bestFromMeas dimCalcList

                        val calcBeatsScript =
                          case bestCalcOpt of
                            SOME (so, pr, _, _, _, _, _) => so > 0 orelse (so = 0 andalso pr > 1)
                          | NONE => false

                        (* Active ScriptScope: only check if calc member didn't already strictly beat script (0, 1) *)
                        val winnerOpt =
                          if calcBeatsScript orelse List.null revScriptRules then bestCalcOpt
                          else
                            let
                              val curPass = #scriptPass ctx
                              fun findFirst [] = NONE
                                | findFirst (r :: rest) =
                                    case r of
                                      RuleScriptAssign a =>
                                        if #passNum a <= curPass andalso matchesSubcubes (mLow, ctx, #ruleId a, #subcubes a) then
                                          SOME (0, 1, 9999, #ruleId a, "SCOPE", NONE, r)
                                        else findFirst rest
                                    | RuleScriptFreeze f =>
                                        if #passNum f <= curPass andalso matchesSubcubes (mLow, ctx, #ruleId f, #subcubes f) then
                                          SOME (0, 1, 9999, #ruleId f, "FREEZE", NONE, r)
                                        else findFirst rest
                                    | _ => findFirst rest
                            in
                              case findFirst revScriptRules of
                                NONE => bestCalcOpt
                              | SOME sc => pickBest (sc, bestCalcOpt)
                            end
                      in
                        case winnerOpt of
                          SOME (so, _, _, rid, rName, fsOpt, rule) =>
                            if cKeyInStack andalso List.exists (fn (ck, r) => ck = cKey andalso r = rid) curStack then
                              (cycleOrLimitHitRef := !cycleOrLimitHitRef + 1;
                               (CubeVal.VError (CubeVal.Cycle rName), fsOpt, so))
                            else
                              let
                                val memoHitOpt =
                                  if canMemo andalso cKeyInStack then
                                    case StringTable.find (!cellMemoRef, memoKey) of
                                      SOME (cachedRes, subDepth) =>
                                        if depth + subDepth < maxRecDepth then
                                          (if depth + subDepth > !maxDepthReachedRef then
                                             maxDepthReachedRef := depth + subDepth
                                           else ();
                                           SOME cachedRes)
                                        else NONE
                                    | NONE => NONE
                                  else NONE
                              in
                                case memoHitOpt of
                                  SOME hit => hit
                                | NONE =>
                                    let
                                      val prevHits = !cycleOrLimitHitRef
                                      val prevMaxD = !maxDepthReachedRef
                                      val () = maxDepthReachedRef := depth
                                      val nextStack = (cKey, rid) :: curStack
                                      val () = calcPassesRunRef := !calcPassesRunRef + 1
                                      val res =
                                        case rule of
                                          RuleWithMember {entry, ...} =>
                                            let
                                              val ctx' : CubeMdxFns.coord_ctx = {
                                                coords = #coords ctx,
                                                measName = #measName ctx,
                                                visMap = #visMap ctx,
                                                curTuple = #curTuple ctx,
                                                scriptPass = #scriptPass ctx,
                                                activeStack = nextStack
                                              }
                                              val v = CubeMdxFns.coerceToScalar (!curEnvRef, ctx', (!evalExprRef) ctx' (#expr entry))
                                              val effFs =
                                                case fsOpt of
                                                  SOME _ => fsOpt
                                                | NONE => baseMeasureFormatOpt measOpt
                                            in
                                              (v, effFs, so)
                                            end
                                        | RuleWithCellCalc cc =>
                                            let
                                              val ctx' : CubeMdxFns.coord_ctx = {
                                                coords = #coords ctx,
                                                measName = #measName ctx,
                                                visMap = #visMap ctx,
                                                curTuple = #curTuple ctx,
                                                scriptPass = #scriptPass ctx,
                                                activeStack = nextStack
                                              }
                                              val v = CubeMdxFns.coerceToScalar (!curEnvRef, ctx', (!evalExprRef) ctx' (#expr cc))
                                              val effFs =
                                                case fsOpt of
                                                  SOME _ => fsOpt
                                                | NONE => baseMeasureFormatOpt measOpt
                                            in
                                              (v, effFs, so)
                                            end
                                        | RuleScriptAssign a =>
                                            let
                                              val ctx' : CubeMdxFns.coord_ctx = {
                                                coords = #coords ctx,
                                                measName = #measName ctx,
                                                visMap = #visMap ctx,
                                                curTuple = #curTuple ctx,
                                                scriptPass = #passNum a,
                                                activeStack = nextStack
                                              }
                                              val v = CubeMdxFns.coerceToScalar (!curEnvRef, ctx', (!evalExprRef) ctx' (#expr a))
                                            in
                                              (v, baseMeasureFormatOpt measOpt, so)
                                            end
                                        | RuleScriptFreeze f =>
                                            let
                                              val ctx' : CubeMdxFns.coord_ctx = {
                                                coords = #coords ctx,
                                                measName = #measName ctx,
                                                visMap = #visMap ctx,
                                                curTuple = #curTuple ctx,
                                                scriptPass = #passNum f - 1,
                                                activeStack = nextStack
                                              }
                                            in
                                              evalCellFull ctx'
                                            end
                                      val subtreeMaxD = Int.max (depth, !maxDepthReachedRef)
                                      val () = maxDepthReachedRef := Int.max (prevMaxD, subtreeMaxD)
                                      val noErr =
                                        case #1 res of
                                          CubeVal.VError (CubeVal.Cycle _) => false
                                        | CubeVal.VError (CubeVal.LimitExceeded _) => false
                                        | _ => true
                                    in
                                      if canMemo andalso !cycleOrLimitHitRef = prevHits andalso noErr then
                                        StringTable.insert (!cellMemoRef, memoKey, (res, subtreeMaxD - depth))
                                      else ();
                                      res
                                    end
                              end
                        | NONE =>
                            (* Pass 0: VisualTotals / subselect visMap override, else base storage + writeback scenario *)
                            let
                              val visMatchOpt =
                                if CubeMdxFns.HierMap.isEmpty (#visMap ctx) then NONE
                                else
                                  CubeMdxFns.HierMap.foldli (fn (hk, im, acc) =>
                                    case acc of
                                      SOME _ => acc
                                    | NONE =>
                                        (case CubeMdxFns.HierMap.find (#coords ctx, hk) of
                                           NONE => NONE
                                         | SOME curId =>
                                             (case IntMap.find (im, curId) of
                                                SOME chList => SOME (hk, curId, chList)
                                              | NONE => NONE))) NONE (#visMap ctx)
                              val memoHitOpt =
                                if canMemo andalso cKeyInStack then
                                  case StringTable.find (!cellMemoRef, memoKey) of
                                    SOME (cachedRes, subDepth) =>
                                      if depth + subDepth < maxRecDepth then
                                        (if depth + subDepth > !maxDepthReachedRef then
                                           maxDepthReachedRef := depth + subDepth
                                         else ();
                                         SOME cachedRes)
                                      else NONE
                                  | NONE => NONE
                                else NONE
                            in
                              case memoHitOpt of
                                SOME hit => hit
                              | NONE =>
                                  let
                                    val prevHits = !cycleOrLimitHitRef
                                    val prevMaxD = !maxDepthReachedRef
                                    val () = maxDepthReachedRef := depth
                                    val res =
                                      case visMatchOpt of
                                        SOME (_, curId, chList) =>
                                          let
                                            val stackKey = (cKey, ~9000 - curId)
                                          in
                                            if cKeyInStack andalso List.exists (fn p => p = stackKey) curStack then
                                              (cycleOrLimitHitRef := !cycleOrLimitHitRef + 1;
                                               (CubeVal.VError (CubeVal.Cycle "VisualTotals"), NONE, 0))
                                            else
                                              let
                                                val env = !curEnvRef
                                                val aggKind =
                                                  case measOpt of
                                                    SOME (md, _) => #aggKind md
                                                  | NONE => CubeSchema.AggSum
                                                val vals =
                                                  List.map (fn ch =>
                                                    let
                                                      val cSub = CubeMdxFns.overlayTuple (env, ctx, [ch])
                                                      val cSub2 : CubeMdxFns.coord_ctx = {
                                                        coords = #coords cSub,
                                                        measName = #measName cSub,
                                                        visMap = #visMap cSub,
                                                        curTuple = #curTuple cSub,
                                                        scriptPass = #scriptPass ctx,
                                                        activeStack = stackKey :: curStack
                                                      }
                                                    in
                                                      #1 (evalCellFull cSub2)
                                                    end) chList
                                                val aggVal =
                                                  case List.find CubeVal.isError vals of
                                                    SOME errV => errV
                                                  | NONE =>
                                                      let
                                                        val nonEmps = List.filter (fn v => not (CubeVal.isEmpty v)) vals
                                                      in
                                                        case aggKind of
                                                          CubeSchema.AggMin => CubeMdxFns.minCellVals nonEmps
                                                        | CubeSchema.AggMax => CubeMdxFns.maxCellVals nonEmps
                                                        | CubeSchema.AggAvg => CubeMdxFns.avgCellVals nonEmps
                                                        | _ => CubeMdxFns.sumCellVals nonEmps
                                                      end
                                              in
                                                (aggVal, baseMeasureFormatOpt measOpt, 0)
                                              end
                                          end
                                      | NONE =>
                                          (lookupPass0With (mLow, measOpt, cKey, ctx), baseMeasureFormatOpt measOpt, 0)
                                    val subtreeMaxD = Int.max (depth, !maxDepthReachedRef)
                                    val () = maxDepthReachedRef := Int.max (prevMaxD, subtreeMaxD)
                                    val noErr =
                                      case #1 res of
                                        CubeVal.VError (CubeVal.Cycle _) => false
                                      | CubeVal.VError (CubeVal.LimitExceeded _) => false
                                      | _ => true
                                  in
                                    if canMemo andalso !cycleOrLimitHitRef = prevHits andalso noErr then
                                      StringTable.insert (!cellMemoRef, memoKey, (res, subtreeMaxD - depth))
                                    else ();
                                    res
                                  end
                            end
                      end
                  end
            end
        end

      fun evalExprImpl (ctx : CubeMdxFns.coord_ctx) (e : MdxAst.expr) : CubeMdxFns.mdx_val =
        let
          val env = !curEnvRef
        in
          case e of
            MdxAst.LitVal cv => CubeMdxFns.ValScalar cv
          | MdxAst.ThisRef =>
              let
                val ctxPrev : CubeMdxFns.coord_ctx = {
                  coords = #coords ctx,
                  measName = #measName ctx,
                  visMap = #visMap ctx,
                  curTuple = #curTuple ctx,
                  scriptPass = Int.max (0, #scriptPass ctx - 1),
                  activeStack = #activeStack ctx
                }
              in
                CubeMdxFns.ValScalar (#1 (evalCellFull ctxPrev))
              end
          | MdxAst.MunRef segs =>
              let val key = MdxAst.munToString segs
              in
                case StringTable.find (munMemoTbl, key) of
                  SOME v => v
                | NONE =>
                    let val v = CubeMdxFns.resolveMun (env, ctx, segs)
                    in
                      (case v of
                         CubeMdxFns.ValMember _ => StringTable.insert (munMemoTbl, key, v)
                       | CubeMdxFns.ValLevel _ => StringTable.insert (munMemoTbl, key, v)
                       | CubeMdxFns.ValHierarchy _ => StringTable.insert (munMemoTbl, key, v)
                       | CubeMdxFns.ValDimension _ => StringTable.insert (munMemoTbl, key, v)
                       | _ => ());
                      v
                    end
              end
          | MdxAst.TupleExpr es =>
              let
                fun collect ([], acc) = CubeMdxFns.ValTuple (List.concat (List.rev acc))
                  | collect (subE :: rest, acc) =
                      case evalExprImpl ctx subE of
                        CubeMdxFns.ValMember m => collect (rest, [m] :: acc)
                      | CubeMdxFns.ValTuple t => collect (rest, t :: acc)
                      | CubeMdxFns.ValScalar CubeVal.Empty => CubeMdxFns.ValScalar CubeVal.Empty
                      | CubeMdxFns.ValScalar (CubeVal.VError err) => CubeMdxFns.ValScalar (CubeVal.VError err)
                      | _ => raise EvalError "Tuple element must evaluate to member or tuple"
              in
                collect (es, [])
              end
          | MdxAst.SetExpr es =>
              let
                val tuples =
                  List.concat (List.map (fn subE =>
                    case evalExprImpl ctx subE of
                      CubeMdxFns.ValMember m => [[m]]
                    | CubeMdxFns.ValTuple t => [t]
                    | CubeMdxFns.ValSet s => s
                    | CubeMdxFns.ValScalar CubeVal.Empty => []
                    | _ => raise EvalError "Set element must evaluate to member, tuple, or set") es)
              in
                CubeMdxFns.checkSetLimit (#limits cube, List.length tuples);
                CubeMdxFns.ValSet tuples
              end
          | MdxAst.UnOp (opr, a) => CubeMdxFns.evalUnOp (env, ctx, opr, a)
          | MdxAst.BinOp (opr, a, b) => CubeMdxFns.evalBinOp (env, ctx, opr, a, b)
          | MdxAst.DotProp (lhs, prop) =>
              CubeMdxFns.evalDotProp (env, ctx, evalExprImpl ctx lhs, prop)
          | MdxAst.MethodCall (lhs, meth, args) =>
              CubeMdxFns.evalMethodCall (env, ctx, evalExprImpl ctx lhs, meth, args)
          | MdxAst.FuncCall (fnNm, args) =>
              CubeMdxFns.evalFuncCall (env, ctx, fnNm, args)
          | MdxAst.IIfExpr (condE, thenE, elseE) =>
              let val cv = CubeMdxFns.coerceToScalar (env, ctx, evalExprImpl ctx condE)
              in
                case cv of
                  CubeVal.VError err => CubeMdxFns.ValScalar (CubeVal.VError err)
                | _ => if CubeMdxFns.cellToBool cv then evalExprImpl ctx thenE else evalExprImpl ctx elseE
              end
          | MdxAst.CaseSimple (scrutE, branches, elseOpt) =>
              let val sv = CubeMdxFns.coerceToScalar (env, ctx, evalExprImpl ctx scrutE)
              in
                case sv of
                  CubeVal.VError err => CubeMdxFns.ValScalar (CubeVal.VError err)
                | _ =>
                    let
                      fun matchBranch [] =
                            (case elseOpt of
                               SOME ee => evalExprImpl ctx ee
                             | NONE => CubeMdxFns.ValScalar CubeVal.Empty)
                        | matchBranch ((kE, vE) :: rest) =
                            let val kv = CubeMdxFns.coerceToScalar (env, ctx, evalExprImpl ctx kE)
                            in
                              case kv of
                                CubeVal.VError err => CubeMdxFns.ValScalar (CubeVal.VError err)
                              | _ =>
                                  (case CubeMdxFns.mdxCompareVals (sv, kv) of
                                     SOME EQUAL => evalExprImpl ctx vE
                                   | _ => matchBranch rest)
                            end
                    in
                      matchBranch branches
                    end
              end
          | MdxAst.CaseSearched (branches, elseOpt) =>
              let
                fun matchBranch [] =
                      (case elseOpt of
                         SOME ee => evalExprImpl ctx ee
                       | NONE => CubeMdxFns.ValScalar CubeVal.Empty)
                  | matchBranch ((pE, vE) :: rest) =
                      let val pv = CubeMdxFns.coerceToScalar (env, ctx, evalExprImpl ctx pE)
                      in
                        case pv of
                          CubeVal.VError err => CubeMdxFns.ValScalar (CubeVal.VError err)
                        | _ =>
                            if CubeMdxFns.cellToBool pv then evalExprImpl ctx vE
                            else matchBranch rest
                      end
              in
                matchBranch branches
              end
        end

      val () = evalExprRef := evalExprImpl
      val () = evalCtxCellRef := (fn c => #1 (evalCellFull c))
      val () = evalCtxCellWithFormatRef := evalCellFull

      (* ---- Evaluate Slicer & Axes ---- *)

      val defaultCoords =
        CubeMdxFns.HierMap.map (fn (sl : CubeMdxFns.hier_slot) => #defaultId sl) slotMap

      val defaultMeas =
        case #defaultMeasure (#schema cube) of
          SOME dm =>
            if CubeMdxFns.isMeasureVisibleInEnv (!curEnvRef, dm) then dm
            else
              (case CubeMdxFns.allMeasureMembers (!curEnvRef, true) of
                 m :: _ => #name (CubeMdxFns.memberItemInfo m)
               | [] => "")
        | NONE =>
            (case CubeMdxFns.allMeasureMembers (!curEnvRef, false) of
               m :: _ => #name (CubeMdxFns.memberItemInfo m)
             | [] =>
                 (case CubeMdxFns.allMeasureMembers (!curEnvRef, true) of
                    m :: _ => #name (CubeMdxFns.memberItemInfo m)
                  | [] => ""))

      val initCtx : CubeMdxFns.coord_ctx = {
        coords = defaultCoords,
        measName = defaultMeas,
        visMap = subselectVisMap,
        curTuple = NONE,
        scriptPass = #maxScriptPass rules,
        activeStack = []
      }

      val (slicerMembers, slicerCtx) =
        case #whereSlicer sq of
          NONE => ([], initCtx)
        | SOME se =>
            let
              val env = !curEnvRef
              val sv = evalExprImpl initCtx se
            in
              case sv of
                CubeMdxFns.ValMember m => ([m], CubeMdxFns.overlayTuple (env, initCtx, [m]))
              | CubeMdxFns.ValTuple tu => (tu, CubeMdxFns.overlayTuple (env, initCtx, tu))
              | CubeMdxFns.ValSet [] => ([], initCtx)
              | CubeMdxFns.ValSet [tu] => (tu, CubeMdxFns.overlayTuple (env, initCtx, tu))
              | CubeMdxFns.ValSet (ts as (_ :: _ :: _)) =>
                  let
                    val deduped = CubeMdxFns.dedupTuples ts
                    val singleDimMembersOpt =
                      let
                        fun check ([], hkOpt, acc) =
                              (case hkOpt of
                                 SOME hk => SOME (hk, List.rev acc)
                               | NONE => NONE)
                          | check ([m as CubeMdxFns.DimMember {roleName, hierName, isCalc = false, ...}] :: rest, hkOpt, acc) =
                              let val hk = (lowerAscii roleName, lowerAscii hierName)
                              in
                                case hkOpt of
                                  NONE => check (rest, SOME hk, m :: acc)
                                | SOME hk0 =>
                                    if hk = hk0 then check (rest, SOME hk0, m :: acc)
                                    else NONE
                              end
                          | check _ = NONE
                      in
                        check (deduped, NONE, [])
                      end
                  in
                    case singleDimMembersOpt of
                      SOME (hk, ms) =>
                        (case CubeMdxFns.HierMap.find (slotMap, hk) of
                           SOME sl =>
                             let
                               val defId = #defaultId sl
                               val prevIm = Option.getOpt (CubeMdxFns.HierMap.find (#visMap initCtx, hk), IntMap.empty)
                               val nextVisMap = CubeMdxFns.HierMap.insert (#visMap initCtx, hk, IntMap.insert (prevIm, defId, ms))
                               val nextCoords = CubeMdxFns.HierMap.insert (#coords initCtx, hk, defId)
                               val ctx' : CubeMdxFns.coord_ctx = {
                                 coords = nextCoords,
                                 measName = #measName initCtx,
                                 visMap = nextVisMap,
                                 curTuple = NONE,
                                 scriptPass = #scriptPass initCtx,
                                 activeStack = []
                               }
                             in
                               (ms, ctx')
                             end
                         | NONE => raise EvalError "WHERE slicer hierarchy not found")
                    | NONE =>
                        raise EvalError "Multi-tuple WHERE slicer must reference a single hierarchy"
                  end
              | CubeMdxFns.ValScalar (CubeVal.VError CubeVal.SecurityDenied) =>
                  raise EvalError "WHERE slicer denied by role security"
              | _ => raise EvalError "WHERE slicer must evaluate to a member, tuple, or single-hierarchy set"
            end

      val sortedAxisSpecs =
        ListSort.sort (fn (a1 : MdxAst.axis_spec, a2 : MdxAst.axis_spec) =>
          Int.compare (MdxAst.axisOrdinal (#axis a1), MdxAst.axisOrdinal (#axis a2))) (#axes sq)

      (* Evaluate axis sets in ordinal order *)
      val evaledAxesRaw =
        List.map (fn (ax : MdxAst.axis_spec) =>
          let
            val ord = MdxAst.axisOrdinal (#axis ax)
            val env = !curEnvRef
            val rawSet =
              CubeMdxFns.coerceSetOrRaise (env, slicerCtx, evalExprImpl slicerCtx (#expr ax))
            val () =
              if List.length rawSet > #maxAxisTuples (#limits cube) then
                raise EvalError ("Axis " ^ Int.toString ord ^ " tuple count exceeds maxAxisTuples")
              else ()
            (* Record axis set for Axis(n) and tie-break priority *)
            val () = axisSetsRef := IntMap.insert (!axisSetsRef, ord, rawSet)
            val () =
              case rawSet of
                t :: _ =>
                  List.app (fn item =>
                    let val hk = CubeMdxFns.memberItemHierKey item
                    in
                      if not (CubeMdxFns.HierMap.member (!axisPriorityRef, hk)) then
                        axisPriorityRef := CubeMdxFns.HierMap.insert (!axisPriorityRef, hk, ord)
                      else ()
                    end) t
              | [] => ()
            val () = rebuildEnv ()
            val () = cellMemoRef := StringTable.new 512
            val envAfter = !curEnvRef
            val filteredHaving =
              case #having ax of
                NONE => rawSet
              | SOME he =>
                  List.filter (fn t =>
                    let
                      val c' = CubeMdxFns.overlayTuple (envAfter, slicerCtx, t)
                      val hv = CubeMdxFns.coerceToScalar (envAfter, c', evalExprImpl c' he)
                    in
                      CubeMdxFns.cellToBool hv
                    end) rawSet
          in
            (ax, filteredHaving)
          end) sortedAxisSpecs

      fun buildCellAxes (axsList) =
        Vector.fromList (List.map (fn (ax : MdxAst.axis_spec, ts) =>
          let
            val hiers =
              case ts of
                t :: _ =>
                  List.map (fn m =>
                    bracket (CubeMdxFns.memberItemRole m) ^ "." ^ bracket (CubeMdxFns.memberItemHierName m)) t
              | [] => []
            val posVec =
              let
                fun buildPos (_, [], acc) = List.rev acc
                  | buildPos (idx, t :: rest, acc) =
                      buildPos (idx + 1, rest,
                        {ordinal = idx, members = List.map CubeMdxFns.memberItemInfo t} :: acc)
              in
                Vector.fromList (buildPos (0, ts, []))
              end
          in
            {
              axisId = #axis ax,
              hierarchies = hiers,
              positions = posVec
            } : CellSet.axis
          end) axsList)
    in
      if positionsOnly then
        let
          val cellAxes = buildCellAxes evaledAxesRaw
          val () =
            Vector.app (fn (ax : CellSet.axis) =>
              if Vector.length (#positions ax) <> 1 then
                raise EvalError "DRILLTHROUGH SELECT must resolve each axis to exactly 1 position"
              else ()) cellAxes
          val rawSt = !statsRef
          val finalStats : CellSet.exec_stats = {
            molapHits = #molapHits rawSt,
            rolapRelBatches = #rolapRelBatches rawSt,
            rolapSqliteBatches = #rolapSqliteBatches rawSt,
            sqliteRowsFetched = #sqliteRowsFetched rawSt,
            calcPasses = !calcPassesRunRef,
            cellsEvaluated = 0,
            cellsNonEmpty = 0,
            pushedSqls = #pushedSqls rawSt
          }
          val dummyCell : CellSet.cell = {
            ordinal = 0,
            coords = List.tabulate (Vector.length cellAxes, fn _ => 0),
            value = CubeVal.Empty,
            formatted = "",
            formatString = NONE,
            solveOrder = 0
          }
        in
          CellSet.make {
            cubeName = #name (#schema cube),
            slicer = List.map CubeMdxFns.memberItemInfo slicerMembers,
            axes = cellAxes,
            cells = Vector.fromList [dummyCell],
            stats = finalStats
          }
        end
      else
      let
      (* Handle NON EMPTY filtering across all axes *)
      val hasAnyNonEmpty = List.exists (fn (ax : MdxAst.axis_spec, _) => #nonEmpty ax) evaledAxesRaw

      val evaledAxes =
        if not hasAnyNonEmpty then evaledAxesRaw
        else
          let
            val axisVec = Vector.fromList evaledAxesRaw
            val nAxs = Vector.length axisVec
            val maxProbesInf =
              IntInf.max (IntInf.* (IntInf.fromInt (#maxCells (#limits cube)), IntInf.fromInt 4), IntInf.fromInt 10000)
            val probesRef = ref (IntInf.fromInt 0)
            fun evalTupleCellAt (aIdx : int, t : CubeMdxFns.mdx_tuple) : bool =
              let
                val env = !curEnvRef
                val c0 = CubeMdxFns.overlayTuple (env, slicerCtx, t)
                fun checkOther (j : int, curCtx : CubeMdxFns.coord_ctx) : bool =
                  if j >= nAxs then
                    let
                      val nextP = IntInf.+ (!probesRef, IntInf.fromInt 1)
                      val () = probesRef := nextP
                      val () =
                        if IntInf.> (nextP, maxProbesInf) then
                          raise EvalError ("NON EMPTY evaluation exceeded maxCells probe budget (" ^ IntInf.toString maxProbesInf ^ ")")
                        else ()
                    in
                      not (CubeVal.isEmpty (#1 (evalCellFull curCtx)))
                    end
                  else if j = aIdx then
                    checkOther (j + 1, curCtx)
                  else
                    let val (_, otherSet) = Vector.sub (axisVec, j)
                    in
                      List.exists (fn t2 =>
                        checkOther (j + 1, CubeMdxFns.overlayTuple (env, curCtx, t2))) otherSet
                    end
              in
                checkOther (0, c0)
              end
          in
            List.tabulate (nAxs, fn i =>
              let val (ax, ts) = Vector.sub (axisVec, i)
              in
                if not (#nonEmpty ax) then (ax, ts)
                else (ax, List.filter (fn t => evalTupleCellAt (i, t)) ts)
              end)
          end

      (* Check maxCells limit before allocating result tensor *)
      val totalCellsInf =
        List.foldl (fn ((_, ts), acc) => IntInf.* (acc, IntInf.fromInt (List.length ts)))
          (IntInf.fromInt 1) evaledAxes
      val () =
        if IntInf.> (totalCellsInf, IntInf.fromInt (#maxCells (#limits cube))) then
          raise EvalError ("CellSet size " ^ IntInf.toString totalCellsInf
                           ^ " exceeds maxCells " ^ Int.toString (#maxCells (#limits cube)))
        else ()

      (* Build CellSet.axis vector *)
      val cellAxes = buildCellAxes evaledAxes

      (* Evaluate result cells in CellSet linear ordinal order: i0 + len0 * (i1 + len1 * ...) *)
      val totalCells = IntInf.toInt totalCellsInf
      val nAxes = List.length evaledAxes
      val axisTupleVecs = Vector.fromList (List.map (fn (_, ts) => Vector.fromList ts) evaledAxes)
      val axisLens = Vector.map Vector.length axisTupleVecs
      val strides =
        let
          val arr = Array.array (nAxes, 1)
          fun fill (i, acc) =
            if i >= nAxes then Array.vector arr
            else
              let
                val len = Vector.sub (axisLens, i)
                val () = Array.update (arr, i, acc)
                val nextAcc = if totalCells = 0 orelse len = 0 then 0 else acc * len
              in
                fill (i + 1, nextAcc)
              end
        in
          fill (0, 1)
        end

      fun formatCellValue (fsOpt : string option, v : CubeVal.cell_val) : string =
        case fsOpt of
          NONE => CubeVal.toString v
        | SOME pat =>
            (CubeVal.formatWithString pat v
             handle CubeVal.FormatError _ => CubeVal.toString v)

      val nonEmptyCountRef = ref 0
      val cells =
        if nAxes = 2 andalso totalCells > 0 then
          let
            val colVec = Vector.sub (axisTupleVecs, 0)
            val rowVec = Vector.sub (axisTupleVecs, 1)
            val len0 = Vector.sub (axisLens, 0)
            val env = !curEnvRef
            val lastRowIdxRef = ref ~1
            val lastRowCtxRef = ref slicerCtx
          in
            Vector.tabulate (totalCells, fn ord =>
              let
                val i0 = ord mod len0
                val i1 = ord div len0
                val () =
                  if i1 <> !lastRowIdxRef then
                    (lastRowIdxRef := i1;
                     lastRowCtxRef := CubeMdxFns.overlayTuple (env, slicerCtx, Vector.sub (rowVec, i1)))
                  else ()
                val rowCtx = !lastRowCtxRef
                val colTup = Vector.sub (colVec, i0)
                val cellCtx =
                  case colTup of
                    [CubeMdxFns.MeasMember {info, ...}] =>
                      {
                        coords = #coords rowCtx,
                        measName = #name info,
                        visMap = #visMap rowCtx,
                        curTuple = SOME colTup,
                        scriptPass = #scriptPass rowCtx,
                        activeStack = []
                      }
                  | _ => CubeMdxFns.overlayTuple (env, rowCtx, colTup)
                val (v, fsOpt, so) = evalCellFull cellCtx
                val () = if CubeVal.isEmpty v then () else nonEmptyCountRef := !nonEmptyCountRef + 1
                val fmt = formatCellValue (fsOpt, v)
              in
                {
                  ordinal = ord,
                  coords = [i0, i1],
                  value = v,
                  formatted = fmt,
                  formatString = fsOpt,
                  solveOrder = so
                } : CellSet.cell
              end)
          end
        else
          Vector.tabulate (totalCells, fn ord =>
            let
              val coords =
                List.tabulate (nAxes, fn aIdx =>
                  let
                    val len = Vector.sub (axisLens, aIdx)
                    val st = Vector.sub (strides, aIdx)
                  in
                    (ord div st) mod len
                  end)
              val env = !curEnvRef
              val cellCtx =
                let
                  fun step (_, [], c) = c
                    | step (aIdx, ci :: rest, c) =
                        let val t = Vector.sub (Vector.sub (axisTupleVecs, aIdx), ci)
                        in step (aIdx + 1, rest, CubeMdxFns.overlayTuple (env, c, t)) end
                in
                  step (0, coords, slicerCtx)
                end
              val (v, fsOpt, so) = evalCellFull cellCtx
              val () = if CubeVal.isEmpty v then () else nonEmptyCountRef := !nonEmptyCountRef + 1
              val fmt = formatCellValue (fsOpt, v)
            in
              {
                ordinal = ord,
                coords = coords,
                value = v,
                formatted = fmt,
                formatString = fsOpt,
                solveOrder = so
              } : CellSet.cell
            end)

      val rawSt = !statsRef
      val finalStats : CellSet.exec_stats = {
        molapHits = #molapHits rawSt,
        rolapRelBatches = #rolapRelBatches rawSt,
        rolapSqliteBatches = #rolapSqliteBatches rawSt,
        sqliteRowsFetched = #sqliteRowsFetched rawSt,
        calcPasses = !calcPassesRunRef,
        cellsEvaluated = totalCells,
        cellsNonEmpty = !nonEmptyCountRef,
        pushedSqls = #pushedSqls rawSt
      }
    in
      CellSet.make {
        cubeName = #name (#schema cube),
        slicer = List.map CubeMdxFns.memberItemInfo slicerMembers,
        axes = cellAxes,
        cells = cells,
        stats = finalStats
      }
      end
    end
    handle CubeMdxFns.EvalFail msg => raise EvalError msg
         | CubeRolap.RolapError msg => raise EvalError msg
         | CubeStore.StoreError msg => raise EvalError msg
         | CubeDim.DimError msg => raise EvalError msg

  and executeSelectWithDepth (cube : cube_rep, depth : int, q : MdxAst.select_query) : CellSet.t =
    executeSelectCore (cube, depth, q, false)

  fun planSelect (cube : cube_rep) (q : MdxAst.select_query) : CubePlan.t =
    planSelectWithDepth (cube, 0, q)

  fun executeSelect (cube : cube_rep) (q : MdxAst.select_query) : CellSet.t =
    executeSelectWithDepth (cube, 0, q)

  (* ---- DRILLTHROUGH Execution ---- *)

  fun runDrillthroughWithMembers (cube : cube_rep,
                                  members : CubeDim.member_info list,
                                  maxRows : int option,
                                  firstRowset : int option,
                                  returnCols : MdxAst.mun_segment list list) : Rel.t =
    let
      val () =
        case #roleOpt cube of
          SOME r =>
            if not (CubeSecurity.canAccessCube (r, #name (#schema cube))) then
              raise EvalError ("Role '" ^ #name r ^ "' denies access to cube '" ^ #name (#schema cube) ^ "'")
            else if not (#drillthroughAllowed r) then
              raise EvalError ("Role '" ^ #name r ^ "' denies DRILLTHROUGH")
            else ()
        | NONE => ()

      (* Find measure if specified in members, else defaultMeasure *)
      val measOpt =
        List.find (fn (mi : CubeDim.member_info) => lowerAscii (#dimName mi) = "measures") members
      val mName =
        case measOpt of
          SOME mi => #name mi
        | NONE =>
            (case #defaultMeasure (#schema cube) of
               SOME dm => dm
             | NONE =>
                 (case CubeSchema.allMeasures (#schema cube) of
                    md :: _ => #name md
                  | [] => raise EvalError "No measures in cube for DRILLTHROUGH"))

      val () =
        case #roleOpt cube of
          SOME r =>
            if not (CubeSecurity.canAccessMeasure (r, mName)) then
              raise EvalError ("Role '" ^ #name r ^ "' denies access to measure '" ^ mName ^ "'")
            else ()
        | NONE => ()

      val slotsInfo = buildSlotInfo cube

      (* Enforce member-level and cellGrant.readExpr security on DRILLTHROUGH target *)
      val () =
        case #roleOpt cube of
          NONE => ()
        | SOME r =>
            (List.app (fn (mi : CubeDim.member_info) =>
               if lowerAscii (#dimName mi) = "measures" then ()
               else
                 case CubeMdxFns.HierMap.find (#slotMap slotsInfo, (lowerAscii (#dimName mi), lowerAscii (#hierName mi))) of
                   SOME sl =>
                     if CubeSecurity.isMemberAllowed (r, #hier sl, #id mi) then ()
                     else raise EvalError ("Role '" ^ #name r ^ "' denies DRILLTHROUGH on member '" ^ #uniqueName mi ^ "'")
                 | NONE => ()) members;
             case #readExpr (#cellGrant r) of
               NONE => ()
             | SOME _ =>
                 let
                   val tupleExprs =
                     MdxAst.MunRef [MdxAst.SegName "Measures", MdxAst.SegName mName] ::
                     List.mapPartial (fn (mi : CubeDim.member_info) =>
                       if lowerAscii (#dimName mi) = "measures" then NONE
                       else SOME (MdxAst.MunRef (MdxParse.parseMun (#uniqueName mi)))) members
                   val probeQ = MdxAst.SelectQuery {
                     withItems = [],
                     axes = [{
                       axis = MdxAst.AxisColumns,
                       nonEmpty = false,
                       expr = MdxAst.SetExpr [MdxAst.TupleExpr tupleExprs],
                       having = NONE,
                       dimProps = []
                     }],
                     from = MdxAst.FromCube (#name (#schema cube)),
                     whereSlicer = NONE,
                     cellProps = []
                   }
                   val csProbe = executeSelect cube probeQ
                 in
                   if CellSet.cellCount csProbe > 0 then
                     case CellSet.valueAt (csProbe, [0]) of
                       CubeVal.VError CubeVal.SecurityDenied =>
                         raise EvalError ("Role '" ^ #name r ^ "' cellGrant.readExpr denies DRILLTHROUGH")
                     | _ => ()
                   else ()
                 end)

      val mgName =
        case StringMap.find (#measMap slotsInfo, lowerAscii mName) of
          SOME (_, mn) => mn
        | NONE =>
            (* Fallback to first measure group if calculated measure *)
            (case #measureGroups (#schema cube) of
               mg :: _ => #name mg
             | [] => raise EvalError "Cube has no measure groups")

      val mg =
        case List.find (fn (g : CubeSchema.measure_group) => #name g = mgName) (#measureGroups (#schema cube)) of
          SOME g => g
        | NONE => raise EvalError ("Measure group '" ^ mgName ^ "' not found")

      val fact = findFact (#facts cube, #name mg)

      fun contribIdsInHier (h : CubeDim.hierarchy, id : CubeDim.member_id) : CubeDim.member_id list =
        if CubeDim.hierKind h = CubeDim.ParentChild then
          id :: Vector.foldr op:: [] (CubeDim.descendants (h, id, NONE))
        else
          Vector.foldr (fn ((lid, _), acc) => lid :: acc) [] (CubeDim.leaves (h, id))

      (* Build security-filtered dimFilters across all dimUsages (including non-default hierarchies) *)
      val dimFilters =
        List.mapPartial (fn (du : CubeSchema.dim_usage) =>
          let
            val rName = #roleName du
            val rLow = lowerAscii rName
            val dim = findDimForUsage (#dimMap cube, du)
            val defH = CubeDim.defaultHierarchy dim
            val defHLow = lowerAscii (CubeDim.hierName defH)
            val queried =
              List.filter (fn (mi : CubeDim.member_info) => lowerAscii (#dimName mi) = rLow) members
            val hasRoleGrantOnDim =
              case #roleOpt cube of
                NONE => false
              | SOME r =>
                  List.exists (fn h =>
                    Option.isSome (CubeSecurity.grantForHierarchy (r, rName, CubeDim.hierName h)))
                    (CubeDim.hierarchies dim)
            val allOnDefaultOnly =
              List.all (fn (mi : CubeDim.member_info) => lowerAscii (#hierName mi) = defHLow) queried
          in
            if not hasRoleGrantOnDim andalso allOnDefaultOnly then
              let
                val nonAll = List.filter (fn (mi : CubeDim.member_info) => not (#isAll mi)) queried
              in
                case nonAll of
                  [] => NONE
                | [mi] => SOME (rName, [#id mi])
                | ms =>
                    let
                      fun leafSetOf (mi : CubeDim.member_info) =
                        IntSet.fromList (contribIdsInHier (defH, #id mi))
                      val inter =
                        List.foldl (fn (mi, acc) => IntSet.intersection (acc, leafSetOf mi))
                          (leafSetOf (hd ms)) (tl ms)
                    in
                      SOME (rName, IntSet.foldr op:: [] inter)
                    end
              end
            else
              let
                val allDefContrib =
                  let
                    val rootId = #id (CubeDim.defaultMember defH)
                    val baseIds =
                      if Option.isSome (CubeDim.allMember defH) then contribIdsInHier (defH, rootId)
                      else
                        Vector.foldr (fn (mi : CubeDim.member_info, acc) =>
                          if CubeDim.hierKind defH = CubeDim.ParentChild orelse #isLeaf mi then #id mi :: acc
                          else acc) [] (CubeDim.allMembers defH)
                  in
                    IntSet.fromList baseIds
                  end

                fun mapHierMemberToDefIds (mi : CubeDim.member_info) : IntSet.set =
                  if lowerAscii (#hierName mi) = defHLow then
                    IntSet.fromList (contribIdsInHier (defH, #id mi))
                  else
                    case CubeDim.findHierarchy (dim, #hierName mi) of
                      NONE => IntSet.empty
                    | SOME h =>
                        let val cids = contribIdsInHier (h, #id mi)
                        in
                          List.foldl (fn (cid, st) =>
                            let val cmi = CubeDim.memberById (h, cid)
                            in
                              case CubeDim.memberByKey (defH, NONE, #key cmi) of
                                SOME dmi => IntSet.add (st, #id dmi)
                              | NONE => st
                            end) IntSet.empty cids
                        end

                val afterQueried =
                  List.foldl (fn (mi, acc) =>
                    IntSet.intersection (acc, mapHierMemberToDefIds mi)) allDefContrib queried

                val afterSec =
                  case #roleOpt cube of
                    NONE => afterQueried
                  | SOME r =>
                      let
                        val grantedHiers =
                          List.filter (fn h =>
                            Option.isSome (CubeSecurity.grantForHierarchy (r, rName, CubeDim.hierName h)))
                            (CubeDim.hierarchies dim)
                        fun defIdAllowed (did : CubeDim.member_id) : bool =
                          CubeSecurity.isMemberAllowed (r, defH, did)
                          andalso
                          let val dmi = CubeDim.memberById (defH, did)
                          in
                            List.all (fn h =>
                              if lowerAscii (CubeDim.hierName h) = defHLow then true
                              else
                                case CubeDim.memberByKey (h, NONE, #key dmi) of
                                  SOME hmi => CubeSecurity.isMemberAllowed (r, h, #id hmi)
                                | NONE => true) grantedHiers
                          end
                      in
                        IntSet.foldl (fn (did, st) =>
                          if defIdAllowed did then IntSet.add (st, did) else st) IntSet.empty afterQueried
                      end
              in
                SOME (rName, IntSet.foldr op:: [] afterSec)
              end
          end) (#dimUsages mg)

      val maxIntCap = Option.getOpt (Int.maxInt, 1073741823)
      val effectiveLimit =
        case (firstRowset, maxRows) of
          (SOME k, SOME n) =>
            let
              val k0 = Int.max (0, k)
              val n0 = Int.max (0, n)
              val sumInf = IntInf.+ (IntInf.fromInt k0, IntInf.fromInt n0)
            in
              if IntInf.> (sumInf, IntInf.fromInt maxIntCap) then SOME maxIntCap
              else SOME (IntInf.toInt sumInf)
            end
        | (NONE, SOME n) => SOME (Int.max (0, n))
        | _ => NONE

      val {rel, ...} =
        CubeRolap.drillthroughFact {
          mg = mg,
          dims = #dims cube,
          fact = fact,
          dimFilters = dimFilters,
          maxRows = effectiveLimit
        }

      val afterOffset =
        case firstRowset of
          NONE => rel
        | SOME k =>
            if k <= 0 then rel
            else
              let
                val nr = Rel.nrows rel
                val startIdx = Int.min (nr, k)
                val remRows = Int.max (0, nr - startIdx)
                val keepCount =
                  case maxRows of
                    NONE => remRows
                  | SOME mx => Int.min (remRows, Int.max (0, mx))
                val cols = Rel.columns rel
                val sliced =
                  List.map (fn cd =>
                    let val nm = RelCol.dataName cd
                    in
                      case RelCol.dataKind cd of
                        RelCol.KInt =>
                          let val c = RelCol.int nm
                          in RelCol.tabulateOpt c keepCount (fn i => RelCol.getOpt c (cd, startIdx + i)) end
                      | RelCol.KInt64 =>
                          let val c = RelCol.int64 nm
                          in RelCol.tabulateOpt c keepCount (fn i => RelCol.getOpt c (cd, startIdx + i)) end
                      | RelCol.KReal =>
                          let val c = RelCol.real nm
                          in RelCol.tabulateOpt c keepCount (fn i => RelCol.getOpt c (cd, startIdx + i)) end
                      | RelCol.KBool =>
                          let val c = RelCol.bool nm
                          in RelCol.tabulateOpt c keepCount (fn i => RelCol.getOpt c (cd, startIdx + i)) end
                      | RelCol.KString =>
                          let val c = RelCol.string nm
                          in RelCol.tabulateOpt c keepCount (fn i => RelCol.getOpt c (cd, startIdx + i)) end
                      | RelCol.KDate =>
                          let val c = RelCol.date nm
                          in RelCol.tabulateOpt c keepCount (fn i => RelCol.getOpt c (cd, startIdx + i)) end
                      | RelCol.KRational =>
                          let val c = RelCol.rational nm
                          in RelCol.tabulateOpt c keepCount (fn i => RelCol.getOpt c (cd, startIdx + i)) end
                      | _ =>
                          RelCol.tabulateOpt (RelCol.string nm) keepCount (fn i => RelCol.showOptAt (cd, startIdx + i))
                    end) cols
              in
                Rel.fromColumns sliced
              end
    in
      if List.null returnCols then afterOffset
      else
        let
          val allCols = Rel.columns afterOffset
          val reqNames =
            List.map (fn segs =>
              case List.rev segs of
                MdxAst.SegName s :: _ => lowerAscii s
              | _ => lowerAscii (MdxAst.munToString segs)) returnCols
          val sel =
            List.mapPartial (fn rn =>
              List.find (fn cd => lowerAscii (RelCol.dataName cd) = rn) allCols) reqNames
        in
          if List.null sel then afterOffset else Rel.fromColumns sel
        end
    end

  fun drillthroughSelect (cube : cube_rep)
                         {maxRows : int option,
                          firstRowset : int option,
                          query : MdxAst.select_query,
                          returnCols : MdxAst.mun_segment list list} : Rel.t =
    let
      val MdxAst.SelectQuery sq = query
      val canDirectResolve =
        (case #from sq of
           MdxAst.FromCube _ => true
         | MdxAst.FromSubselect _ => false)
        andalso not (List.exists (fn (ax : MdxAst.axis_spec) =>
          #nonEmpty ax orelse Option.isSome (#having ax)) (#axes sq))
      val cs =
        if canDirectResolve then executeSelectCore (cube, 0, query, true)
        else executeSelect cube query
      val axs = CellSet.axes cs
      val () =
        Vector.app (fn (ax : CellSet.axis) =>
          if Vector.length (#positions ax) <> 1 then
            raise EvalError "DRILLTHROUGH SELECT must resolve each axis to exactly 1 position"
          else ()) axs
      val axisMembers =
        Vector.foldr (fn (ax : CellSet.axis, acc) =>
          #members (Vector.sub (#positions ax, 0)) @ acc) [] axs
      val allMembers = axisMembers @ CellSet.slicer cs
    in
      runDrillthroughWithMembers (cube, allMembers, maxRows, firstRowset, returnCols)
    end

  fun drillthroughCell (cube : cube_rep)
                       {cellSet : CellSet.t,
                        coords : int list,
                        maxRows : int option} : Rel.t =
    let
      val _ = CellSet.cellAt (cellSet, coords)
      val axs = CellSet.axes cellSet
      val axisMembers =
        let
          fun collect (_, [], acc) = acc
            | collect (i, c :: cs, acc) =
                let
                  val ax = Vector.sub (axs, i)
                  val pos = Vector.sub (#positions ax, c)
                in
                  collect (i + 1, cs, acc @ (#members pos))
                end
        in
          collect (0, coords, [])
        end
    in
      runDrillthroughWithMembers (cube, axisMembers @ CellSet.slicer cellSet, maxRows, NONE, [])
    end

  (* ---- UPDATE CUBE Writeback Execution ---- *)

  fun updateCube (cube : cube_rep)
                 {cubeName : string, assignments : MdxAst.writeback_assign list}
      : cube_rep * CubeWriteback.alloc_result =
    let
      val () =
        if lowerAscii (stripBrackets cubeName) <> lowerAscii (#name (#schema cube)) then
          raise CubeWriteback.WritebackError ("UPDATE CUBE target '" ^ cubeName ^ "' does not match cube '" ^ #name (#schema cube) ^ "'")
        else ()
      val () =
        case #roleOpt cube of
          SOME r =>
            if not (CubeSecurity.canAccessCube (r, #name (#schema cube))) then
              raise CubeWriteback.WritebackError ("Role '" ^ #name r ^ "' denies access to cube '" ^ #name (#schema cube) ^ "'")
            else if not (#writebackAllowed r) then
              raise CubeWriteback.WritebackError ("Role '" ^ #name r ^ "' denies UPDATE CUBE writeback")
            else ()
        | NONE => ()

      val sc0 = Option.getOpt (#scenarioOpt cube, CubeWriteback.empty "default")
      val maxLeaves = #maxWritebackLeaves (#limits cube)
      val slotsInfo = buildSlotInfo cube
      val slots = #slots slotsInfo
      val slotMap = #slotMap slotsInfo
      val dimSlots = #dimSlots slotsInfo
      val measMap = #measMap slotsInfo

      fun evalSimpleExpr (ctxCoords : CubeDim.member_id CubeMdxFns.HierMap.map,
                          measName : string,
                          e : MdxAst.expr,
                          curSc : CubeWriteback.scenario) : CubeMdxFns.mdx_val =
        let
          val subCube : cube_rep = {
            schema = #schema cube,
            baseSchema = #baseSchema cube,
            perspName = #perspName cube,
            dims = #dims cube,
            dimMap = #dimMap cube,
            facts = #facts cube,
            mode = #mode cube,
            dialect = #dialect cube,
            limits = #limits cube,
            store = #store cube,
            roleOpt = #roleOpt cube,
            scenarioOpt = SOME curSc,
            scriptStmts = #scriptStmts cube,
            denseThreshold = #denseThreshold cube
          }
          val _ = subCube
          val envDummy : CubeMdxFns.eval_env = {
            schema = #schema cube,
            slots = slots,
            slotMap = slotMap,
            dimSlots = dimSlots,
            measMap = measMap,
            calcMembers = [],
            namedSets = StringMap.empty,
            roleOpt = #roleOpt cube,
            dialect = #dialect cube,
            limits = #limits cube,
            domainOpt = NONE,
            axisSets = IntMap.empty,
            evalExpr = fn _ => fn _ => CubeMdxFns.ValScalar CubeVal.Empty,
            evalScalar = fn _ => fn _ => CubeVal.Empty,
            evalCtxCell = fn _ => CubeVal.Empty
          }
          val dummyCtx : CubeMdxFns.coord_ctx = {
            coords = ctxCoords,
            measName = measName,
            visMap = CubeMdxFns.HierMap.empty,
            curTuple = NONE,
            scriptPass = 0,
            activeStack = []
          }
          fun stripCellGrant (rOpt : CubeSecurity.role option) : CubeSecurity.role option =
            Option.map (fn (r : CubeSecurity.role) => {
              name = #name r,
              allowedCubes = #allowedCubes r,
              allowedMeasures = #allowedMeasures r,
              deniedMeasures = #deniedMeasures r,
              hierarchyGrants = #hierarchyGrants r,
              cellGrant = {readExpr = NONE, writeExpr = NONE},
              drillthroughAllowed = #drillthroughAllowed r,
              writebackAllowed = #writebackAllowed r
            }) rOpt

          fun evalMdxExprAtCoord (cRep : cube_rep,
                                  coordsMap : CubeDim.member_id CubeMdxFns.HierMap.map,
                                  mName : string,
                                  ex : MdxAst.expr,
                                  bypassCellGrant : bool) : CubeVal.cell_val =
            let
              val cRep' : cube_rep =
                if not bypassCellGrant then cRep
                else {
                  schema = #schema cRep,
                  baseSchema = #baseSchema cRep,
                  perspName = #perspName cRep,
                  dims = #dims cRep,
                  dimMap = #dimMap cRep,
                  facts = #facts cRep,
                  mode = #mode cRep,
                  dialect = #dialect cRep,
                  limits = #limits cRep,
                  store = #store cRep,
                  roleOpt = stripCellGrant (#roleOpt cRep),
                  scenarioOpt = #scenarioOpt cRep,
                  scriptStmts = #scriptStmts cRep,
                  denseThreshold = #denseThreshold cRep
                }
              val dimExprs =
                CubeMdxFns.HierMap.foldli (fn ((rk, hk), id, acc) =>
                  if id < 0 then acc
                  else
                    case CubeMdxFns.HierMap.find (slotMap, (rk, hk)) of
                      SOME sl =>
                        let val mi = CubeDim.memberById (#hier sl, id)
                        in MdxAst.MunRef (MdxParse.parseMun (#uniqueName mi)) :: acc end
                    | NONE => acc) [] coordsMap
              val slicerExpr =
                case dimExprs of
                  [] => MdxAst.MunRef [MdxAst.SegName "Measures", MdxAst.SegName mName]
                | _ => MdxAst.TupleExpr (MdxAst.MunRef [MdxAst.SegName "Measures", MdxAst.SegName mName] :: dimExprs)
              val tmpMun = [MdxAst.SegName "Measures", MdxAst.SegName "__wb_eval"]
              val q = MdxAst.SelectQuery {
                withItems = [MdxAst.WithMember {
                  mun = tmpMun,
                  expr = ex,
                  solveOrder = SOME 999999,
                  formatString = NONE,
                  nonEmptyBehavior = [],
                  props = []
                }],
                axes = [{
                  axis = MdxAst.AxisColumns,
                  nonEmpty = false,
                  expr = MdxAst.SetExpr [MdxAst.MunRef tmpMun],
                  having = NONE,
                  dimProps = []
                }],
                from = MdxAst.FromCube (#name (#schema cRep')),
                whereSlicer = SOME slicerExpr,
                cellProps = []
              }
              val cs = executeSelect cRep' q
            in
              if CellSet.cellCount cs > 0 then CellSet.valueAt (cs, [0])
              else CubeVal.Empty
            end

          fun evalE c ex =
            case ex of
              MdxAst.LitVal cv => CubeMdxFns.ValScalar cv
            | MdxAst.MunRef segs => CubeMdxFns.resolveMun (envDummy, c, segs)
            | MdxAst.TupleExpr es =>
                let
                  fun collect ([], acc) = CubeMdxFns.ValTuple (List.rev acc)
                    | collect (x :: rest, acc) =
                        case evalE c x of
                          CubeMdxFns.ValMember m => collect (rest, m :: acc)
                        | CubeMdxFns.ValTuple t => collect (rest, List.revAppend (t, acc))
                        | CubeMdxFns.ValScalar CubeVal.Empty => CubeMdxFns.ValScalar CubeVal.Empty
                        | CubeMdxFns.ValScalar (CubeVal.VError err) => CubeMdxFns.ValScalar (CubeVal.VError err)
                        | _ => raise CubeWriteback.WritebackError "Invalid tuple element in UPDATE CUBE"
                in
                  collect (es, [])
                end
            | MdxAst.UnOp (u, a) =>
                (case (u, evalS c a) of
                   (MdxAst.UnNeg, v) => CubeMdxFns.ValScalar (CubeVal.neg v)
                 | (MdxAst.UnPos, v) => CubeMdxFns.ValScalar v
                 | (MdxAst.UnNot, v) => CubeMdxFns.ValScalar (CubeVal.VBool (not (CubeMdxFns.cellToBool v))))
            | MdxAst.BinOp (bop, lE, rE) =>
                let
                  val lv = evalS c lE
                  val rv = evalS c rE
                in
                  CubeMdxFns.ValScalar (
                    case bop of
                      MdxAst.BinAdd => CubeVal.add (lv, rv)
                    | MdxAst.BinSub => CubeVal.sub (lv, rv)
                    | MdxAst.BinMul => CubeVal.mul (lv, rv)
                    | MdxAst.BinDiv => CubeVal.divide (lv, rv)
                    | MdxAst.BinEq =>
                        CubeVal.VBool (CubeMdxFns.mdxCompareVals (lv, rv) = SOME EQUAL)
                    | MdxAst.BinNe =>
                        CubeVal.VBool (CubeMdxFns.mdxCompareVals (lv, rv) <> SOME EQUAL)
                    | MdxAst.BinGt =>
                        CubeVal.VBool (CubeMdxFns.mdxCompareVals (lv, rv) = SOME GREATER)
                    | MdxAst.BinGe =>
                        let val o1 = CubeMdxFns.mdxCompareVals (lv, rv)
                        in CubeVal.VBool (o1 = SOME GREATER orelse o1 = SOME EQUAL) end
                    | MdxAst.BinLt =>
                        CubeVal.VBool (CubeMdxFns.mdxCompareVals (lv, rv) = SOME LESS)
                    | MdxAst.BinLe =>
                        let val o1 = CubeMdxFns.mdxCompareVals (lv, rv)
                        in CubeVal.VBool (o1 = SOME LESS orelse o1 = SOME EQUAL) end
                    | MdxAst.BinAnd =>
                        CubeVal.VBool (CubeMdxFns.cellToBool lv andalso CubeMdxFns.cellToBool rv)
                    | MdxAst.BinOr =>
                        CubeVal.VBool (CubeMdxFns.cellToBool lv orelse CubeMdxFns.cellToBool rv)
                    | _ => evalMdxExprAtCoord (subCube, #coords c, #measName c, ex, false))
                end
            | _ => CubeMdxFns.ValScalar (evalMdxExprAtCoord (subCube, #coords c, #measName c, ex, false))
          and evalS c ex =
            case evalE c ex of
              CubeMdxFns.ValScalar v => v
            | CubeMdxFns.ValMember m =>
                let val c' = CubeMdxFns.overlayTuple (envDummy, c, [m])
                in evalCellWithCube (subCube, c') end
            | CubeMdxFns.ValTuple t =>
                let val c' = CubeMdxFns.overlayTuple (envDummy, c, t)
                in evalCellWithCube (subCube, c') end
            | _ => CubeVal.Empty
        in
          evalE dummyCtx e
        end

      and evalSimpleScalar (ctxCoords : CubeDim.member_id CubeMdxFns.HierMap.map,
                            measName : string,
                            e : MdxAst.expr,
                            curSc : CubeWriteback.scenario) : CubeVal.cell_val =
        case evalSimpleExpr (ctxCoords, measName, e, curSc) of
          CubeMdxFns.ValScalar cv => cv
        | CubeMdxFns.ValMember m =>
            let
              val envDummy : CubeMdxFns.eval_env = {
                schema = #schema cube,
                slots = slots,
                slotMap = slotMap,
                dimSlots = dimSlots,
                measMap = measMap,
                calcMembers = [],
                namedSets = StringMap.empty,
                roleOpt = #roleOpt cube,
                dialect = #dialect cube,
                limits = #limits cube,
                domainOpt = NONE,
                axisSets = IntMap.empty,
                evalExpr = fn _ => fn _ => CubeMdxFns.ValScalar CubeVal.Empty,
                evalScalar = fn _ => fn _ => CubeVal.Empty,
                evalCtxCell = fn _ => CubeVal.Empty
              }
              val c0 : CubeMdxFns.coord_ctx = {
                coords = ctxCoords,
                measName = measName,
                visMap = CubeMdxFns.HierMap.empty,
                curTuple = NONE,
                scriptPass = 0,
                activeStack = []
              }
              val c' = CubeMdxFns.overlayTuple (envDummy, c0, [m])
              val subCube : cube_rep = {
                schema = #schema cube,
                baseSchema = #baseSchema cube,
                perspName = #perspName cube,
                dims = #dims cube,
                dimMap = #dimMap cube,
                facts = #facts cube,
                mode = #mode cube,
                dialect = #dialect cube,
                limits = #limits cube,
                store = #store cube,
                roleOpt = #roleOpt cube,
                scenarioOpt = SOME curSc,
                scriptStmts = #scriptStmts cube,
                denseThreshold = #denseThreshold cube
              }
            in
              evalCellWithCube (subCube, c')
            end
        | CubeMdxFns.ValTuple t =>
            let
              val envDummy : CubeMdxFns.eval_env = {
                schema = #schema cube,
                slots = slots,
                slotMap = slotMap,
                dimSlots = dimSlots,
                measMap = measMap,
                calcMembers = [],
                namedSets = StringMap.empty,
                roleOpt = #roleOpt cube,
                dialect = #dialect cube,
                limits = #limits cube,
                domainOpt = NONE,
                axisSets = IntMap.empty,
                evalExpr = fn _ => fn _ => CubeMdxFns.ValScalar CubeVal.Empty,
                evalScalar = fn _ => fn _ => CubeVal.Empty,
                evalCtxCell = fn _ => CubeVal.Empty
              }
              val c0 : CubeMdxFns.coord_ctx = {
                coords = ctxCoords,
                measName = measName,
                visMap = CubeMdxFns.HierMap.empty,
                curTuple = NONE,
                scriptPass = 0,
                activeStack = []
              }
              val c' = CubeMdxFns.overlayTuple (envDummy, c0, t)
              val subCube : cube_rep = {
                schema = #schema cube,
                baseSchema = #baseSchema cube,
                perspName = #perspName cube,
                dims = #dims cube,
                dimMap = #dimMap cube,
                facts = #facts cube,
                mode = #mode cube,
                dialect = #dialect cube,
                limits = #limits cube,
                store = #store cube,
                roleOpt = #roleOpt cube,
                scenarioOpt = SOME curSc,
                scriptStmts = #scriptStmts cube,
                denseThreshold = #denseThreshold cube
              }
            in
              evalCellWithCube (subCube, c')
            end
        | _ => CubeVal.Empty

      and evalWriteExprFull (ctxCoords : CubeDim.member_id CubeMdxFns.HierMap.map,
                             measName : string,
                             we : MdxAst.expr,
                             curSc : CubeWriteback.scenario) : bool =
        let
          val roleNoCellGrant =
            Option.map (fn (r : CubeSecurity.role) => {
              name = #name r,
              allowedCubes = #allowedCubes r,
              allowedMeasures = #allowedMeasures r,
              deniedMeasures = #deniedMeasures r,
              hierarchyGrants = #hierarchyGrants r,
              cellGrant = {readExpr = NONE, writeExpr = NONE},
              drillthroughAllowed = #drillthroughAllowed r,
              writebackAllowed = #writebackAllowed r
            }) (#roleOpt cube)
          val subCube : cube_rep = {
            schema = #schema cube,
            baseSchema = #baseSchema cube,
            perspName = #perspName cube,
            dims = #dims cube,
            dimMap = #dimMap cube,
            facts = #facts cube,
            mode = #mode cube,
            dialect = #dialect cube,
            limits = #limits cube,
            store = #store cube,
            roleOpt = roleNoCellGrant,
            scenarioOpt = SOME curSc,
            scriptStmts = #scriptStmts cube,
            denseThreshold = #denseThreshold cube
          }
          val dimExprs =
            CubeMdxFns.HierMap.foldli (fn ((rk, hk), id, acc) =>
              if id < 0 then acc
              else
                case CubeMdxFns.HierMap.find (slotMap, (rk, hk)) of
                  SOME sl =>
                    let val mi = CubeDim.memberById (#hier sl, id)
                    in MdxAst.MunRef (MdxParse.parseMun (#uniqueName mi)) :: acc end
                | NONE => acc) [] ctxCoords
          val slicerExpr =
            case dimExprs of
              [] => MdxAst.MunRef [MdxAst.SegName "Measures", MdxAst.SegName measName]
            | _ => MdxAst.TupleExpr (MdxAst.MunRef [MdxAst.SegName "Measures", MdxAst.SegName measName] :: dimExprs)
          val tmpMun = [MdxAst.SegName "Measures", MdxAst.SegName "__wb_write_guard"]
          val q = MdxAst.SelectQuery {
            withItems = [MdxAst.WithMember {
              mun = tmpMun,
              expr = we,
              solveOrder = SOME 999999,
              formatString = NONE,
              nonEmptyBehavior = [],
              props = []
            }],
            axes = [{
              axis = MdxAst.AxisColumns,
              nonEmpty = false,
              expr = MdxAst.SetExpr [MdxAst.MunRef tmpMun],
              having = NONE,
              dimProps = []
            }],
            from = MdxAst.FromCube (#name (#schema subCube)),
            whereSlicer = SOME slicerExpr,
            cellProps = []
          }
          val cs = executeSelect subCube q
          val cv = if CellSet.cellCount cs > 0 then CellSet.valueAt (cs, [0]) else CubeVal.Empty
        in
          CubeMdxFns.cellToBool cv
        end

      and evalCellWithCube (cRep : cube_rep, c : CubeMdxFns.coord_ctx) : CubeVal.cell_val =
        let
          val mName = #measName c
          val args =
            CubeMdxFns.HierMap.foldli (fn ((_, _), id, acc) =>
              if id < 0 then acc else acc) [] (#coords c)
          val _ = args
          val tupleExprs =
            MdxAst.MunRef [MdxAst.SegName "Measures", MdxAst.SegName mName] ::
            CubeMdxFns.HierMap.foldli (fn ((rk, hk), id, acc) =>
              if id < 0 then acc
              else
                case CubeMdxFns.HierMap.find (slotMap, (rk, hk)) of
                  SOME sl =>
                    let val mi = CubeDim.memberById (#hier sl, id)
                    in (MdxAst.MunRef (MdxParse.parseMun (#uniqueName mi))) :: acc end
                | NONE => acc) [] (#coords c)
          val q = MdxAst.SelectQuery {
            withItems = [],
            axes = [{
              axis = MdxAst.AxisColumns,
              nonEmpty = false,
              expr = MdxAst.SetExpr [MdxAst.TupleExpr tupleExprs],
              having = NONE,
              dimProps = []
            }],
            from = MdxAst.FromCube (#name (#schema cRep)),
            whereSlicer = NONE,
            cellProps = []
          }
          val cs = executeSelect cRep q
        in
          if CellSet.cellCount cs > 0 then CellSet.valueAt (cs, [0])
          else CubeVal.Empty
        end

      val defaultCoords =
        CubeMdxFns.HierMap.map (fn (sl : CubeMdxFns.hier_slot) => #defaultId sl) slotMap
      val defaultMeas = Option.getOpt (#defaultMeasure (#schema cube), "")

      fun runAssign (assign : MdxAst.writeback_assign, (curSc, _)) =
        let
          val tupleVal =
            evalSimpleExpr (defaultCoords, defaultMeas, #tuple assign, curSc)
            handle CubeMdxFns.EvalFail msg => raise CubeWriteback.WritebackError msg
          val tupleItems =
            case tupleVal of
              CubeMdxFns.ValMember m => [m]
            | CubeMdxFns.ValTuple t => t
            | CubeMdxFns.ValScalar (CubeVal.VError CubeVal.SecurityDenied) =>
                raise CubeWriteback.WritebackError "Role denies writeback to target cell"
            | _ => raise CubeWriteback.WritebackError "UPDATE CUBE target must be a member or tuple"

          val targetMeas =
            case List.find (fn CubeMdxFns.MeasMember _ => true | _ => false) tupleItems of
              SOME (CubeMdxFns.MeasMember {info, isCalc}) =>
                if isCalc then raise CubeWriteback.WritebackError "Cannot writeback to calculated measure"
                else #name info
            | _ =>
                if defaultMeas = "" then raise CubeWriteback.WritebackError "No measure specified in UPDATE CUBE"
                else defaultMeas

          val (measDef, mgName) =
            case StringMap.find (measMap, lowerAscii targetMeas) of
              SOME p => p
            | NONE => raise CubeWriteback.WritebackError ("Measure '" ^ targetMeas ^ "' not found")

          val () =
            case #roleOpt cube of
              SOME r =>
                if not (CubeSecurity.canAccessMeasure (r, #name measDef)) then
                  raise CubeWriteback.WritebackError ("Role '" ^ #name r ^ "' denies writeback to measure '" ^ #name measDef ^ "'")
                else ()
            | NONE => ()

          val mg =
            case List.find (fn (g : CubeSchema.measure_group) => #name g = mgName) (#measureGroups (#schema cube)) of
              SOME g => g
            | NONE => raise CubeWriteback.WritebackError ("Measure group '" ^ mgName ^ "' not found")

          (* Build target coordinate per dimUsage and verify role member permissions *)
          val targetCoordsMap =
            List.foldl (fn (item, mp) =>
              case item of
                CubeMdxFns.MeasMember _ => mp
              | CubeMdxFns.DimMember {roleName, hierName, info, isCalc, ...} =>
                  if isCalc then raise CubeWriteback.WritebackError "Cannot writeback to calculated dimension member"
                  else
                    let
                      val hk = (lowerAscii roleName, lowerAscii hierName)
                      val () =
                        case (#roleOpt cube, CubeMdxFns.HierMap.find (slotMap, hk)) of
                          (SOME r, SOME sl) =>
                            if CubeSecurity.isMemberAllowed (r, #hier sl, #id info) then ()
                            else raise CubeWriteback.WritebackError ("Role '" ^ #name r ^ "' denies writeback to member '" ^ #uniqueName info ^ "'")
                        | _ => ()
                    in
                      CubeMdxFns.HierMap.insert (mp, hk, #id info)
                    end)
              defaultCoords tupleItems

          (* Verify cellGrant.writeExpr if present *)
          val () =
            case #roleOpt cube of
              SOME r =>
                (case #writeExpr (#cellGrant r) of
                   NONE => ()
                 | SOME we =>
                     if evalWriteExprFull (targetCoordsMap, #name measDef, we, curSc) then ()
                     else raise CubeWriteback.WritebackError "Cell writeback denied by role cellGrant.writeExpr")
            | NONE => ()

          val targetVal = evalSimpleScalar (targetCoordsMap, #name measDef, #value assign, curSc)

          (* Evaluate currentTotal at target cell (with curSc) *)
          val curCube : cube_rep = {
            schema = #schema cube,
            baseSchema = #baseSchema cube,
            perspName = #perspName cube,
            dims = #dims cube,
            dimMap = #dimMap cube,
            facts = #facts cube,
            mode = #mode cube,
            dialect = #dialect cube,
            limits = #limits cube,
            store = #store cube,
            roleOpt = #roleOpt cube,
            scenarioOpt = SOME curSc,
            scriptStmts = #scriptStmts cube,
            denseThreshold = #denseThreshold cube
          }
          val currentTotal = evalCellWithCube (curCube, {
            coords = targetCoordsMap,
            measName = #name measDef,
            visMap = CubeMdxFns.HierMap.empty,
            curTuple = NONE,
            scriptPass = 0,
            activeStack = []
          })

          (* Gather leaves per dimUsage of mg *)
          val dimLeafChoices =
            List.map (fn (du : CubeSchema.dim_usage) =>
              let
                val rName = #roleName du
                val rLow = lowerAscii rName
                val matchedSlot =
                  CubeMdxFns.HierMap.foldli (fn ((rk, _), sl : CubeMdxFns.hier_slot, acc) =>
                    if rk = rLow andalso List.exists (fn item =>
                      CubeMdxFns.memberItemHierKey item = #key sl) tupleItems then SOME sl
                    else acc) NONE slotMap
                val sl =
                  case matchedSlot of
                    SOME s => s
                  | NONE =>
                      (case StringMap.find (dimSlots, rLow) of
                         SOME (s :: _) => s
                       | _ => raise CubeWriteback.WritebackError ("Missing slot for " ^ rName))
                val targetId = Option.getOpt (CubeMdxFns.HierMap.find (targetCoordsMap, #key sl), #defaultId sl)
                val rawLeaves = CubeDim.leaves (#hier sl, targetId)
                val allowedLeaves =
                  Vector.foldr (fn ((lid, wq), acc) =>
                    if Rational.isZero wq then acc
                    else
                      let
                        val secOk =
                          case #roleOpt cube of
                            NONE => true
                          | SOME r => CubeSecurity.isMemberAllowed (r, #hier sl, lid)
                      in
                        if secOk then (lid, wq) :: acc else acc
                      end) [] rawLeaves
              in
                (sl, allowedLeaves)
              end) (#dimUsages mg)

          val totalLeafProdInf =
            List.foldl (fn ((_, ls), acc) => IntInf.* (acc, IntInf.fromInt (List.length ls)))
              (IntInf.fromInt 1) dimLeafChoices

          val fact = findFact (#facts cube, #name mg)
          val scenByMeas = indexScenarioDeltas (SOME curSc)
          val dum =
            List.foldl (fn (du : CubeSchema.dim_usage, mp) =>
              StringMap.insert (mp, lowerAscii (#roleName du), du)) StringMap.empty (#dimUsages mg)

          val directWeightMeasOpt =
            case #weightExpr assign of
              SOME (MdxAst.MunRef [MdxAst.SegName s1, MdxAst.SegName wMeas]) =>
                if lowerAscii s1 = "measures" then
                  case StringMap.find (measMap, lowerAscii wMeas) of
                    SOME (wMd, wMgName) =>
                      if wMgName = #name mg then SOME (#name wMd) else NONE
                  | NONE => NONE
                else NONE
            | _ => NONE

          val leafMeasures =
            case directWeightMeasOpt of
              SOME wm => dedupStringsCi [#name measDef, wm]
            | NONE => [#name measDef]

          (* Batch-fetch all non-empty base leaf values under target *)
          val leafSubcubeReq : CubeRolap.subcube_req = {
            measureGroup = #name mg,
            measures = leafMeasures,
            cuboidId =
              CubeMolap.normalizeId (
                List.map (fn (sl : CubeMdxFns.hier_slot, ls) =>
                  let
                    val maxD =
                      List.foldl (fn ((lid, _), mx) =>
                        Int.max (mx, #levelDepth (CubeDim.memberById (#hier sl, lid)))) 0 ls
                  in
                    (#roleName sl, maxD)
                  end) dimLeafChoices),
            dimFilters =
              List.map (fn (sl : CubeMdxFns.hier_slot, ls) =>
                (#roleName sl, List.map #1 ls)) dimLeafChoices
          }

          val leafHierOverrides =
            List.mapPartial (fn (sl : CubeMdxFns.hier_slot, _) =>
              let val defH = CubeDim.hierName (CubeDim.defaultHierarchy (#dim sl))
              in
                if lowerAscii (#hierName sl) <> lowerAscii defH then SOME (#roleName sl, #hierName sl)
                else NONE
              end) dimLeafChoices

          val useWeightedOnly =
            (case #alloc assign of
               MdxAst.UseWeightedAllocation => true
             | MdxAst.UseWeightedIncrement => true
             | _ => false) andalso not (Option.isSome (#weightExpr assign))

          val () =
            if not useWeightedOnly andalso IntInf.> (totalLeafProdInf, IntInf.fromInt maxLeaves) then
              raise CubeWriteback.WritebackError
                ("Writeback leaf count " ^ IntInf.toString totalLeafProdInf
                 ^ " exceeds maxWritebackLeaves " ^ Int.toString maxLeaves)
            else ()

          val leafBatch =
            if List.exists (fn (_, ls) => List.null ls) dimLeafChoices then
              {cache = CubeRolap.emptyCache, stats = CubeRolap.emptyStats}
            else
              CubeRolap.evalSubcubeBatches {
                schema = #schema cube,
                dims = #dims cube,
                facts = #facts cube,
                mode = if List.null leafHierOverrides then #mode cube else CubeStore.ModeRolap,
                store = #store cube,
                roleOpt = #roleOpt cube,
                hierOverrides = leafHierOverrides,
                extraDimFilters = [],
                reqs = [leafSubcubeReq]
              }

          fun readLeafBasePlusScen (dimPairs : (string * int) list) : CubeVal.cell_val =
            let
              val bv = Option.getOpt (CubeRolap.lookupCell (#cache leafBatch, #name measDef, dimPairs), CubeVal.Empty)
              val lc : CubeWriteback.leaf_coord = (#name measDef, dimPairs)
              val sd = CubeWriteback.lookupDelta (curSc, lc)
            in
              if CubeVal.isEmpty sd then bv else CubeVal.add (bv, sd)
            end

          (* Enumerate leaves *)
          fun cartesianLeafChoices ([]) = [([], Rational.one)]
            | cartesianLeafChoices ((sl : CubeMdxFns.hier_slot, ls) :: rest) =
                let val tails = cartesianLeafChoices rest
                in
                  List.concat (List.map (fn (lid, wq) =>
                    List.map (fn (tl, wAcc) =>
                      ((#roleName sl, lid) :: tl, Rational.* (wq, wAcc))) tails) ls)
                end

          val leafTuples : ((string * int) list * Rational.t) list =
            if useWeightedOnly andalso IntInf.> (totalLeafProdInf, IntInf.fromInt maxLeaves) then
              (* Stream non-empty leaves without materializing huge Cartesian list *)
              let
                val maxCandInf = IntInf.* (IntInf.fromInt maxLeaves, IntInf.fromInt 4)
                val checkedRef = ref (IntInf.fromInt 0)
                val keptCntRef = ref 0
                val keptRevRef = ref ([] : ((string * int) list * Rational.t) list)
                fun streamChoices ([], dpRev, wAcc) =
                      let
                        val nextC = IntInf.+ (!checkedRef, IntInf.fromInt 1)
                        val () = checkedRef := nextC
                        val () =
                          if IntInf.> (nextC, maxCandInf) then
                            raise CubeWriteback.WritebackError
                              ("Writeback leaf count exceeds maxWritebackLeaves " ^ Int.toString maxLeaves)
                          else ()
                        val dp = List.rev dpRev
                      in
                        if CubeVal.isEmpty (readLeafBasePlusScen dp) then ()
                        else
                          let val k' = !keptCntRef + 1
                          in
                            if k' > maxLeaves then
                              raise CubeWriteback.WritebackError
                                ("Writeback leaf count exceeds maxWritebackLeaves " ^ Int.toString maxLeaves)
                            else
                              (keptCntRef := k';
                               keptRevRef := (dp, wAcc) :: (!keptRevRef))
                          end
                      end
                  | streamChoices ((sl : CubeMdxFns.hier_slot, ls) :: rest, dpRev, wAcc) =
                      List.app (fn (lid, wq) =>
                        streamChoices (rest, (#roleName sl, lid) :: dpRev, Rational.* (wq, wAcc))) ls
              in
                streamChoices (dimLeafChoices, [], Rational.one);
                List.rev (!keptRevRef)
              end
            else
              cartesianLeafChoices dimLeafChoices

          val hasNonUnitSign = List.exists (fn (_, wq) => wq <> Rational.one) leafTuples

          val allocInputLeaves =
            List.map (fn (dimPairs, wq) =>
              let
                val lc : CubeWriteback.leaf_coord = (#name measDef, dimPairs)
                val vRaw = readLeafBasePlusScen dimPairs
                val vEff =
                  if wq = Rational.one then vRaw
                  else if wq = Rational.~ Rational.one then CubeVal.neg vRaw
                  else
                    case #precision measDef of
                      CubeSchema.PrecRational => CubeVal.mul (CubeVal.VRational wq, vRaw)
                    | _ => CubeVal.mul (CubeVal.VReal (Rational.toReal wq), vRaw)
                val wOpt =
                  case (#weightExpr assign, directWeightMeasOpt) of
                    (NONE, _) => NONE
                  | (SOME _, SOME wm) =>
                      let
                        val bv = Option.getOpt (CubeRolap.lookupCell (#cache leafBatch, wm, dimPairs), CubeVal.Empty)
                        val lcW : CubeWriteback.leaf_coord = (wm, dimPairs)
                        val sd = CubeWriteback.lookupDelta (curSc, lcW)
                      in
                        SOME (if CubeVal.isEmpty sd then bv else CubeVal.add (bv, sd))
                      end
                  | (SOME we, NONE) =>
                      let
                        val cMap =
                          List.foldl (fn ((sl : CubeMdxFns.hier_slot, _), mp) =>
                            case List.find (fn (rn, _) => lowerAscii rn = lowerAscii (#roleName sl)) dimPairs of
                              SOME (_, lid) => CubeMdxFns.HierMap.insert (mp, #key sl, lid)
                            | NONE => mp) defaultCoords dimLeafChoices
                      in
                        SOME (evalSimpleScalar (cMap, #name measDef, we, curSc))
                      end
              in
                (lc, vEff, wOpt)
              end) leafTuples

          val _ = scenByMeas
          val _ = dum
          val _ = fact
        in
          if not hasNonUnitSign then
            let
              val res =
                CubeWriteback.allocate {
                  allocMode = #alloc assign,
                  precision = #precision measDef,
                  currentTotal = currentTotal,
                  targetValue = targetVal,
                  leaves = allocInputLeaves,
                  maxLeaves = maxLeaves
                } curSc
            in
              (#scenario res, res)
            end
          else
            let
              val tmpRes =
                CubeWriteback.allocate {
                  allocMode = #alloc assign,
                  precision = #precision measDef,
                  currentTotal = currentTotal,
                  targetValue = targetVal,
                  leaves = allocInputLeaves,
                  maxLeaves = maxLeaves
                } (CubeWriteback.empty (CubeWriteback.name curSc))
              fun dpSignKey (dp : (string * int) list) : string =
                let
                  val sorted =
                    ListSort.sort (fn ((r1, i1), (r2, i2)) =>
                      case String.compare (lowerAscii r1, lowerAscii r2) of
                        EQUAL => Int.compare (i1, i2)
                      | ord => ord) dp
                in
                  String.concatWith "," (List.map (fn (r, i) => lowerAscii r ^ "=" ^ Int.toString i) sorted)
                end
              val signMap =
                List.foldl (fn ((dp, wq), mp) =>
                  StringMap.insert (mp, dpSignKey dp, wq)) StringMap.empty leafTuples
              val updatedSc =
                List.foldl (fn ((lc as (_, dp), dEff), scAcc) =>
                  let
                    val wq = Option.getOpt (StringMap.find (signMap, dpSignKey dp), Rational.one)
                    val dSigned =
                      if wq = Rational.one then dEff
                      else if wq = Rational.~ Rational.one then CubeVal.neg dEff
                      else
                        case #precision measDef of
                          CubeSchema.PrecRational => CubeVal.divide (dEff, CubeVal.VRational wq)
                        | _ => CubeVal.divide (dEff, CubeVal.VReal (Rational.toReal wq))
                    val r1 =
                      CubeWriteback.allocate {
                        allocMode = MdxAst.UseEqualIncrement,
                        precision = #precision measDef,
                        currentTotal = CubeVal.VInt64 (0 : Int64.int),
                        targetValue = dSigned,
                        leaves = [(lc, CubeVal.Empty, NONE)],
                        maxLeaves = maxLeaves
                      } scAcc
                  in
                    #scenario r1
                  end) curSc (CubeWriteback.allDeltas (#scenario tmpRes))
              val finalRes : CubeWriteback.alloc_result = {
                scenario = updatedSc,
                leavesUpdated = #leavesUpdated tmpRes,
                targetDelta = #targetDelta tmpRes,
                allocatedSum = #allocatedSum tmpRes
              }
            in
              (updatedSc, finalRes)
            end
        end

      val (finalSc, lastRes) =
        List.foldl runAssign (sc0, {
          scenario = sc0,
          leavesUpdated = 0,
          targetDelta = CubeVal.Empty,
          allocatedSum = CubeVal.Empty
        }) assignments

      val updatedCube : cube_rep = {
        schema = #schema cube,
        baseSchema = #baseSchema cube,
        perspName = #perspName cube,
        dims = #dims cube,
        dimMap = #dimMap cube,
        facts = #facts cube,
        mode = #mode cube,
        dialect = #dialect cube,
        limits = #limits cube,
        store = #store cube,
        roleOpt = #roleOpt cube,
        scenarioOpt = SOME finalSc,
        scriptStmts = #scriptStmts cube,
        denseThreshold = #denseThreshold cube
      }
    in
      (updatedCube, lastRes)
    end
end
