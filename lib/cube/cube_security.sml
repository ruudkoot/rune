(* Pure-value role-based dimension security, cell read/write masks, and
   Perspective schema projection.

   Implements: CUBE_SECURITY *)
structure CubeSecurity :> CUBE_SECURITY =
struct
  (* ---- Types ---- *)

  type hierarchy_grant = {
    dimName : string,
    hierName : string,
    allowedMembers : string list option,
    deniedMembers : string list,
    visualTotals : bool,
    defaultMember : string option
  }

  type cell_grant = {
    readExpr : MdxAst.expr option,
    writeExpr : MdxAst.expr option
  }

  type role = {
    name : string,
    allowedCubes : string list option,
    allowedMeasures : string list option,
    deniedMeasures : string list,
    hierarchyGrants : hierarchy_grant list,
    cellGrant : cell_grant,
    drillthroughAllowed : bool,
    writebackAllowed : bool
  }

  (* ---- String Helpers ---- *)

  fun lowerAscii (s : string) : string = String.map Char.toLower s

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun left i =
        if i < n andalso Char.isSpace (String.sub (s, i)) then left (i + 1)
        else i
      fun right j =
        if j > 0 andalso Char.isSpace (String.sub (s, j - 1)) then right (j - 1)
        else j
      val l = left 0
      val r = right n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

  fun unescapeBrackets (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"]" andalso i + 1 < n andalso String.sub (s, i + 1) = #"]" then
              loop (i + 2, #"]" :: acc)
            else
              loop (i + 1, c :: acc)
          end
    in
      loop (0, [])
    end

  fun stripSingleBracket (s : string) : string =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n >= 2 andalso String.sub (t, 0) = #"[" andalso String.sub (t, n - 1) = #"]" then
        unescapeBrackets (String.substring (t, 1, n - 2))
      else t
    end

  fun extractLeafName (s : string) : string =
    let
      val t = trimAscii s
      val n = String.size t
      fun findLastOpen i =
        if i < 0 then ~1
        else if String.sub (t, i) = #"[" then
          (* Make sure it isn't preceded by `]]` issue; scan forward is safer if escaped,
             but findLastOpen is fine for standard MUNs, or scan from left. *)
          i
        else findLastOpen (i - 1)
    in
      if n >= 2 andalso String.sub (t, n - 1) = #"]" then
        let val oi = findLastOpen (n - 2)
        in
          if oi >= 0 then unescapeBrackets (String.substring (t, oi + 1, n - oi - 2))
          else t
        end
      else t
    end

  fun eqCi (a : string, b : string) : bool =
    lowerAscii (trimAscii a) = lowerAscii (trimAscii b)

  fun eqCubeName (a : string, b : string) : bool =
    eqCi (a, b) orelse eqCi (stripSingleBracket a, stripSingleBracket b)

  fun eqMeasureRef (a : string, b : string) : bool =
    eqCi (a, b) orelse eqCi (extractLeafName a, extractLeafName b)

  (* ---- Constructors & Enforcement Helpers ---- *)

  val allowAll : role = {
    name = "allowAll",
    allowedCubes = NONE,
    allowedMeasures = NONE,
    deniedMeasures = [],
    hierarchyGrants = [],
    cellGrant = {readExpr = NONE, writeExpr = NONE},
    drillthroughAllowed = true,
    writebackAllowed = true
  }

  val readOnlyAll : role = {
    name = "readOnlyAll",
    allowedCubes = NONE,
    allowedMeasures = NONE,
    deniedMeasures = [],
    hierarchyGrants = [],
    cellGrant = {readExpr = NONE, writeExpr = NONE},
    drillthroughAllowed = true,
    writebackAllowed = false
  }

  fun canAccessCube (r : role, cubeName : string) : bool =
    case #allowedCubes r of
      NONE => true
    | SOME names => List.exists (fn n => eqCubeName (n, cubeName)) names

  fun canAccessMeasure (r : role, measureName : string) : bool =
    let
      val denied = List.exists (fn d => eqMeasureRef (d, measureName)) (#deniedMeasures r)
    in
      if denied then false
      else
        case #allowedMeasures r of
          NONE => true
        | SOME names => List.exists (fn a => eqMeasureRef (a, measureName)) names
    end

  fun grantForHierarchy (r : role, dimName : string, hierName : string) : hierarchy_grant option =
    let
      val hClean = trimAscii hierName
      val dimGrants = List.filter (fn (g : hierarchy_grant) => eqCi (#dimName g, dimName)) (#hierarchyGrants r)
      fun findExact [] = NONE
        | findExact ((g : hierarchy_grant) :: gs) =
            if eqCi (#hierName g, hierName) then SOME g
            else findExact gs
      fun findWildcard [] = NONE
        | findWildcard ((g : hierarchy_grant) :: gs) =
            if trimAscii (#hierName g) = "" then SOME g
            else findWildcard gs
    in
      if hClean = "" then
        (case findWildcard dimGrants of
           SOME g => SOME g
         | NONE =>
             (case dimGrants of
                g :: _ => SOME g
              | [] => NONE))
      else
        case findExact dimGrants of
          SOME g => SOME g
        | NONE => findWildcard dimGrants
    end

  local
    fun resolveMuns (h : CubeDim.hierarchy, muns : string list) : CubeDim.member_id list =
      List.foldr (fn (mun, acc) =>
        case CubeDim.memberByUniqueName (h, mun) of
          SOME info => #id info :: acc
        | NONE => acc) [] muns

    fun anyInSet (s : IntSet.set, ids : CubeDim.member_id list) : bool =
      List.exists (fn x => IntSet.member (s, x)) ids

    fun buildGrantPredicate (g : hierarchy_grant, h : CubeDim.hierarchy) : CubeDim.member_id -> bool =
      let
        val n = CubeDim.memberCount h
        val deniedIds = resolveMuns (h, #deniedMembers g)
        val deniedSet = IntSet.fromList deniedIds

        val isDenied : CubeDim.member_id -> bool =
          if IntSet.isEmpty deniedSet then (fn _ => false)
          else (fn id => anyInSet (deniedSet, CubeDim.ancestors (h, id)))

        val hasSyntheticAll =
          case CubeDim.allMember h of
            SOME _ => true
          | NONE => false

        val isInAllowed : CubeDim.member_id -> bool =
          case #allowedMembers g of
            NONE => (fn _ => true)
          | SOME [] => (fn _ => false)
          | SOME muns =>
              let
                val allowedIds = resolveMuns (h, muns)
                val allowedRoots = IntSet.fromList allowedIds
                val allowedAncestors =
                  List.foldl (fn (aid, acc) =>
                    List.foldl (fn (x, s) => IntSet.add (s, x)) acc (CubeDim.ancestors (h, aid)))
                    IntSet.empty allowedIds
              in
                fn id =>
                  (hasSyntheticAll andalso #isAll (CubeDim.memberById (h, id)))
                  orelse IntSet.member (allowedAncestors, id)
                  orelse (not (IntSet.isEmpty allowedRoots)
                          andalso anyInSet (allowedRoots, CubeDim.ancestors (h, id)))
              end
      in
        fn id =>
          if id < 0 orelse id >= n then false
          else (not (isDenied id)) andalso isInAllowed id
      end
  in
    fun isMemberAllowed (r : role, h : CubeDim.hierarchy, id : CubeDim.member_id) : bool =
      let
        val n = CubeDim.memberCount h
      in
        if id < 0 orelse id >= n then false
        else
          let
            val dimNm = #dimName (CubeDim.memberById (h, 0))
          in
            case grantForHierarchy (r, dimNm, CubeDim.hierName h) of
              NONE => true
            | SOME g => buildGrantPredicate (g, h) id
          end
      end

    fun visibleMembers (r : role, h : CubeDim.hierarchy, ids : CubeDim.member_id vector) : CubeDim.member_id vector =
      let
        val n = CubeDim.memberCount h
      in
        if n = 0 then Vector.fromList []
        else
          let
            val dimNm = #dimName (CubeDim.memberById (h, 0))
          in
            case grantForHierarchy (r, dimNm, CubeDim.hierName h) of
              NONE =>
                let
                  fun allInBounds i =
                    if i >= Vector.length ids then true
                    else
                      let val id = Vector.sub (ids, i)
                      in id >= 0 andalso id < n andalso allInBounds (i + 1)
                      end
                in
                  if allInBounds 0 then ids
                  else
                    let
                      val dyn = DynArray.new (Vector.length ids, 0)
                      val () = Vector.app (fn id =>
                        if id >= 0 andalso id < n then DynArray.push (dyn, id) else ()) ids
                    in
                      DynArray.toVector dyn
                    end
                end
            | SOME g =>
                let
                  val pred = buildGrantPredicate (g, h)
                  val dyn = DynArray.new (Vector.length ids, 0)
                  val () = Vector.app (fn id =>
                    if pred id then DynArray.push (dyn, id) else ()) ids
                in
                  DynArray.toVector dyn
                end
          end
      end
  end

  (* ---- Perspective Projection ---- *)

  fun applyPerspective (persp : CubeSchema.perspective_def, schema : CubeSchema.cube_def) : CubeSchema.cube_def =
    let
      val measSet =
        List.foldl (fn (m, s) =>
          let
            val ml = lowerAscii (trimAscii m)
            val leaf = lowerAscii (extractLeafName m)
          in
            StringSet.add (StringSet.add (s, ml), leaf)
          end) StringSet.empty (#measures persp)

      val dimSet =
        List.foldl (fn (d, s) =>
          let
            val dl = lowerAscii (trimAscii d)
            val ds = lowerAscii (stripSingleBracket d)
          in
            StringSet.add (StringSet.add (s, dl), ds)
          end) StringSet.empty (#dimensions persp)

      val setSet =
        List.foldl (fn (nm, s) =>
          let
            val nl = lowerAscii (trimAscii nm)
            val ns = lowerAscii (stripSingleBracket nm)
          in
            StringSet.add (StringSet.add (s, nl), ns)
          end) StringSet.empty (#namedSets persp)

      fun hasMeas (nm : string) : bool =
        StringSet.member (measSet, lowerAscii (trimAscii nm))
        orelse StringSet.member (measSet, lowerAscii (extractLeafName nm))

      fun hasDim (nm : string) : bool =
        StringSet.member (dimSet, lowerAscii (trimAscii nm))
        orelse StringSet.member (dimSet, lowerAscii (stripSingleBracket nm))

      fun hasNamedSet (nm : string) : bool =
        StringSet.member (setSet, lowerAscii (trimAscii nm))
        orelse StringSet.member (setSet, lowerAscii (stripSingleBracket nm))

      val filteredGroups =
        List.map (fn (mg : CubeSchema.measure_group) =>
          {
            name = #name mg,
            factTable = #factTable mg,
            dimUsages = List.filter (fn (du : CubeSchema.dim_usage) => hasDim (#roleName du)) (#dimUsages mg),
            measures = List.filter (fn (m : CubeSchema.measure_def) => hasMeas (#name m)) (#measures mg),
            ignoreUnrelatedDims = #ignoreUnrelatedDims mg
          }) (#measureGroups schema)

      val nonEmptyGroups =
        List.filter (fn (mg : CubeSchema.measure_group) => not (List.null (#measures mg))) filteredGroups

      val finalGroups =
        if not (List.null nonEmptyGroups) then nonEmptyGroups
        else filteredGroups

      val finalCalcMembers =
        List.filter (fn (cm : CubeSchema.calc_member_def) => hasMeas (#uniqueName cm)) (#calcMembers schema)

      val finalNamedSets =
        List.filter (fn (ns : CubeSchema.named_set_def) => hasNamedSet (#name ns)) (#namedSets schema)

      val survivingMeasNames =
        List.foldl (fn (mg : CubeSchema.measure_group, s) =>
          List.foldl (fn (m : CubeSchema.measure_def, s') =>
            StringSet.add (s', lowerAscii (trimAscii (#name m)))) s (#measures mg))
          StringSet.empty finalGroups

      val survivingCalcNames =
        List.foldl (fn (cm : CubeSchema.calc_member_def, s) =>
          StringSet.add (StringSet.add (s, lowerAscii (trimAscii (#uniqueName cm))),
                         lowerAscii (extractLeafName (#uniqueName cm))))
          survivingMeasNames finalCalcMembers

      fun measureSurvives (mRef : string) : bool =
        StringSet.member (survivingCalcNames, lowerAscii (trimAscii mRef))
        orelse StringSet.member (survivingCalcNames, lowerAscii (extractLeafName mRef))

      fun firstSurvivingMeasure () : string option =
        let
          fun findInGroups [] =
                (case finalCalcMembers of
                   cm :: _ => SOME (#uniqueName cm)
                 | [] => NONE)
            | findInGroups ((mg : CubeSchema.measure_group) :: rest) =
                (case #measures mg of
                   m :: _ => SOME (#name m)
                 | [] => findInGroups rest)
        in
          findInGroups finalGroups
        end

      val finalDefaultMeasure =
        case #defaultMeasure schema of
          NONE => NONE
        | SOME dm =>
            if measureSurvives dm then SOME dm
            else firstSurvivingMeasure ()
    in
      {
        name = #name schema,
        description = #description schema,
        measureGroups = finalGroups,
        calcMembers = finalCalcMembers,
        namedSets = finalNamedSets,
        mdxScript = #mdxScript schema,
        perspectives = #perspectives schema,
        defaultMeasure = finalDefaultMeasure,
        defaultDialect = #defaultDialect schema
      }
    end
end
