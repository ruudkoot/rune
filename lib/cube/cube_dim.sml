(* Multidimensional dimensions, balanced, ragged, and parent-child
   hierarchies with unary rollup operators, surrogate member indexing,
   intra-dimension auto-exists pruning, role-playing clones, and lib/calendar
   temporal dimension builders.

   Implements: CUBE_DIM *)
structure CubeDim :> CUBE_DIM =
struct
  (* ---- Types & Exceptions ---- *)

  type member_id = int

  datatype member_key =
      KInt of int
    | KInt64 of Int64.int
    | KReal of real
    | KString of string
    | KDate of CivilDate.t
    | KBool of bool

  datatype unary_op =
      OpPlus
    | OpMinus
    | OpMul
    | OpDiv
    | OpIgnore
    | OpWeight of Rational.t

  datatype hierarchy_kind =
      Balanced
    | Ragged
    | ParentChild

  datatype time_level_role =
      TimeNone
    | TimeYears
    | TimeHalfYears
    | TimeQuarters
    | TimeMonths
    | TimeWeeks
    | TimeDays

  type member_info = {
    id : member_id,
    dimName : string,
    hierName : string,
    levelName : string,
    levelDepth : int,
    name : string,
    uniqueName : string,
    key : member_key,
    parent : member_id option,
    unaryOp : unary_op,
    isAll : bool,
    isLeaf : bool,
    properties : (string * CubeVal.cell_val) list
  }

  type level_info = {
    name : string,
    uniqueName : string,
    depth : int,
    timeRole : time_level_role,
    keyCol : string,
    nameCol : string,
    memberCount : int
  }

  type level_spec = {
    name : string,
    keyCol : RelCol.any_col,
    nameCol : RelCol.any_col option,
    orderByCol : RelCol.any_col option,
    propCols : RelCol.any_col list,
    timeRole : time_level_role,
    hideEmpty : bool
  }

  exception DimError of string

  (* ---- Key & String Utilities ---- *)

  val lowerAscii = CubeUtil.lowerAscii
  val trimAscii = CubeUtil.trimAscii
  val tildeToMinus = CubeUtil.tildeToMinus

  fun memberKeyToString (k : member_key) : string =
    case k of
      KInt n => tildeToMinus (IntInf.toString (IntInf.fromInt n))
    | KInt64 n => tildeToMinus (IntInf.toString (Int64.toLarge n))
    | KReal r => CubeVal.toString (CubeVal.VReal r)
    | KString s => s
    | KDate d => CalendarFormat.toIsoDate d
    | KBool true => "true"
    | KBool false => "false"

  fun memberKeyToCellVal (k : member_key) : CubeVal.cell_val =
    case k of
      KInt n => CubeVal.VInt64 (Int64.fromInt n)
    | KInt64 n => CubeVal.VInt64 n
    | KReal r => CubeVal.VReal r
    | KString s => CubeVal.VString s
    | KDate d => CubeVal.VDate d
    | KBool b => CubeVal.VBool b

  fun keyRank (k : member_key) : int =
    case k of
      KInt _ => 0
    | KInt64 _ => 1
    | KReal _ => 2
    | KString _ => 3
    | KDate _ => 4
    | KBool _ => 5

  fun compareMemberKey (a : member_key, b : member_key) : order =
    let
      val ra = keyRank a
      val rb = keyRank b
    in
      if ra <> rb then Int.compare (ra, rb)
      else
        case (a, b) of
          (KInt x, KInt y) => Int.compare (x, y)
        | (KInt64 x, KInt64 y) => Int64.compare (x, y)
        | (KReal x, KReal y) => (#compare OrdHash.realTotal) (x, y)
        | (KString x, KString y) => String.compare (x, y)
        | (KDate x, KDate y) => CivilDate.compare (x, y)
        | (KBool x, KBool y) =>
            (case (x, y) of
               (false, true) => LESS
             | (true, false) => GREATER
             | _ => EQUAL)
        | _ => EQUAL
    end

  structure KeyOrd =
  struct
    type ord_key = member_key
    val compare = compareMemberKey
  end
  structure KeyMap = OrdMapFn (KeyOrd)

  fun escapeBracket (s : string) : string =
    let
      val n = String.size s
      fun hasRBracket i =
        if i >= n then false
        else if String.sub (s, i) = #"]" then true
        else hasRBracket (i + 1)
    in
      if not (hasRBracket 0) then s
      else String.translate (fn #"]" => "]]" | c => String.str c) s
    end

  fun bracket (s : string) : string = "[" ^ escapeBracket s ^ "]"

  (* ---- Column Extraction Helpers ---- *)

  fun requireColData (tbl : Rel.t, colName : string) : RelCol.col_data =
    if not (Rel.hasCol (tbl, colName)) then
      raise DimError ("Column not found in dimension table: " ^ colName)
    else
      Rel.colData (tbl, colName)
      handle Rel.ColumnNotFound msg => raise DimError msg

  fun checkColKind (col : RelCol.any_col, d : RelCol.col_data) : unit =
    let
      val k1 = RelCol.anyKind col
      val k2 = RelCol.dataKind d
    in
      if k1 = k2 then ()
      else
        raise DimError ("Column type mismatch for '" ^ RelCol.anyName col
                        ^ "': expected " ^ RelCol.kindToString k1
                        ^ ", got " ^ RelCol.kindToString k2)
    end

  fun requireAnyColData (tbl : Rel.t, col : RelCol.any_col) : RelCol.col_data =
    let
      val d = requireColData (tbl, RelCol.anyName col)
      val () = checkColKind (col, d)
    in
      d
    end

  datatype col_reader =
      RdInt of RelCol.col_data * int RelCol.col
    | RdInt64 of RelCol.col_data * Int64.int RelCol.col
    | RdReal of RelCol.col_data * real RelCol.col
    | RdBool of RelCol.col_data * bool RelCol.col
    | RdString of RelCol.col_data * string RelCol.col
    | RdDate of RelCol.col_data * CivilDate.t RelCol.col
    | RdRational of RelCol.col_data * Rational.t RelCol.col
    | RdShow of RelCol.col_data

  fun makeReader (d : RelCol.col_data) : col_reader =
    let val nm = RelCol.dataName d
    in
      case RelCol.dataKind d of
        RelCol.KInt => RdInt (d, RelCol.int nm)
      | RelCol.KInt64 => RdInt64 (d, RelCol.int64 nm)
      | RelCol.KReal => RdReal (d, RelCol.real nm)
      | RelCol.KBool => RdBool (d, RelCol.bool nm)
      | RelCol.KString => RdString (d, RelCol.string nm)
      | RelCol.KDate => RdDate (d, RelCol.date nm)
      | RelCol.KRational => RdRational (d, RelCol.rational nm)
      | _ => RdShow d
    end

  fun readKeyOpt (rd : col_reader, row : int) : member_key option =
    (case rd of
       RdInt (d, c) => Option.map KInt (RelCol.getOpt c (d, row))
     | RdInt64 (d, c) => Option.map KInt64 (RelCol.getOpt c (d, row))
     | RdReal (d, c) => Option.map KReal (RelCol.getOpt c (d, row))
     | RdBool (d, c) => Option.map KBool (RelCol.getOpt c (d, row))
     | RdString (d, c) => Option.map KString (RelCol.getOpt c (d, row))
     | RdDate (d, c) => Option.map KDate (RelCol.getOpt c (d, row))
     | RdRational (d, c) =>
         Option.map (fn q => KString (Rational.toString q)) (RelCol.getOpt c (d, row))
     | RdShow d => Option.map KString (RelCol.showOptAt (d, row)))
    handle RelCol.TypeMismatch msg => raise DimError msg

  fun readCellVal (rd : col_reader, row : int) : CubeVal.cell_val =
    (case rd of
       RdInt (d, c) =>
         (case RelCol.getOpt c (d, row) of
            NONE => CubeVal.Empty
          | SOME n => CubeVal.VInt64 (Int64.fromInt n))
     | RdInt64 (d, c) =>
         (case RelCol.getOpt c (d, row) of
            NONE => CubeVal.Empty
          | SOME n => CubeVal.VInt64 n)
     | RdReal (d, c) =>
         (case RelCol.getOpt c (d, row) of
            NONE => CubeVal.Empty
          | SOME r => CubeVal.VReal r)
     | RdBool (d, c) =>
         (case RelCol.getOpt c (d, row) of
            NONE => CubeVal.Empty
          | SOME b => CubeVal.VBool b)
     | RdString (d, c) =>
         (case RelCol.getOpt c (d, row) of
            NONE => CubeVal.Empty
          | SOME s => CubeVal.VString s)
     | RdDate (d, c) =>
         (case RelCol.getOpt c (d, row) of
            NONE => CubeVal.Empty
          | SOME dt => CubeVal.VDate dt)
     | RdRational (d, c) =>
         (case RelCol.getOpt c (d, row) of
            NONE => CubeVal.Empty
          | SOME q => CubeVal.VRational q)
     | RdShow d =>
         (case RelCol.showOptAt (d, row) of
            NONE => CubeVal.Empty
          | SOME s => CubeVal.VString s))
    handle RelCol.TypeMismatch msg => raise DimError msg

  fun readCaptionOpt (rd : col_reader, row : int) : string option =
    (case rd of
       RdString (d, c) => RelCol.getOpt c (d, row)
     | RdInt (d, c) => Option.map (fn n => tildeToMinus (IntInf.toString (IntInf.fromInt n))) (RelCol.getOpt c (d, row))
     | RdInt64 (d, c) => Option.map (fn n => tildeToMinus (IntInf.toString (Int64.toLarge n))) (RelCol.getOpt c (d, row))
     | RdReal (d, c) => Option.map (fn r => CubeVal.toString (CubeVal.VReal r)) (RelCol.getOpt c (d, row))
     | RdBool (d, c) => Option.map (fn true => "true" | false => "false") (RelCol.getOpt c (d, row))
     | RdDate (d, c) => Option.map CalendarFormat.toIsoDate (RelCol.getOpt c (d, row))
     | RdRational (d, c) => Option.map Rational.toString (RelCol.getOpt c (d, row))
     | RdShow d => RelCol.showOptAt (d, row))
    handle RelCol.TypeMismatch msg => raise DimError msg

  (* ---- Hierarchy Representation ---- *)

  type level_meta = {
    name : string,
    depth : int,
    timeRole : time_level_role,
    keyCol : string,
    nameCol : string,
    memberCount : int,
    hideEmpty : bool
  }

  (* Immutable shared core of a hierarchy so `asRole` is zero-copy over all arrays. *)
  type hier_core = {
    hierName : string,
    kind : hierarchy_kind,
    hasAll : bool,
    allCaption : string,
    levelsMeta : level_meta vector,
    parent : int vector,
    depth : int vector,
    tin : int vector,
    tout : int vector,
    childOffsets : int vector,
    childIds : int vector,
    levelOffsets : int vector,
    levelMembers : int vector,
    memLevelIdx : int vector,
    memLevelPos : int vector,
    memName : string vector,
    memNameLower : string vector,
    memKey : member_key vector,
    memUnaryOp : unary_op vector,
    memIsLeaf : bool vector,
    memProps : (string * CubeVal.cell_val) list vector,
    uniqueSuffix : string vector,
    allLeafIds : int vector,
    leafZeroCount : int vector,
    leafNzProd : Rational.t vector,
    keyIndex : member_id list KeyMap.map,
    nameIndex : member_id list StringMap.map
  }

  type hierarchy = {
    dimName : string,
    core : hier_core
  }

  (* ---- Hierarchy Compilation Kernel ---- *)

  type raw_node = {
    lvlIdx : int,
    key : member_key,
    name : string,
    sortKey : CubeVal.cell_val,
    unaryOp : unary_op,
    props : (string * CubeVal.cell_val) list,
    parentRaw : int,
    childrenRaw : int list ref
  }

  fun unaryOpLinearWeight (op0 : unary_op) : Rational.t option =
    case op0 of
      OpPlus => SOME Rational.one
    | OpMinus => SOME (Rational.fromInt ~1)
    | OpIgnore => SOME Rational.zero
    | OpWeight q => SOME q
    | OpMul => NONE
    | OpDiv => NONE

  fun compileHierarchy {
    dimName : string,
    hierName : string,
    kind : hierarchy_kind,
    hasAll : bool,
    allCaption : string,
    levelsMeta : level_meta list,
    nodes : raw_node vector,
    rootRawIds : int list
  } : hierarchy =
    let
      val nRaw = Vector.length nodes
      val totalM = if hasAll then nRaw + 1 else nRaw
      val nLvls = List.length levelsMeta

      (* Iterative DFS pre-order traversal assigning surrogate IDs 0 .. totalM - 1 *)
      val seqIdx = ref 0
      val rawToSurr = Array.array (nRaw, ~1)
      val surrToRaw = Array.array (totalM, ~1)
      val parentArr = Array.array (totalM, ~1)
      val depthArr = Array.array (totalM, 0)
      val tinArr = Array.array (totalM, 0)
      val toutArr = Array.array (totalM, 0)
      val lvlIdxArr = Array.array (totalM, 0)
      val zeroCountArr = Array.array (totalM, 0)
      val nzProdArr = Array.array (totalM, Rational.one)
      val childListsRev = Array.array (totalM, [] : int list)
      val childLists = Array.array (totalM, [] : int list)

      datatype dfs_frame =
          EnterRaw of int * int * int * Rational.t
        | ExitSurr of int

      fun runDfs [] = ()
        | runDfs (ExitSurr sId :: rest) =
            (Array.update (toutArr, sId, !seqIdx - 1);
             Array.update (childLists, sId, List.rev (Array.sub (childListsRev, sId)));
             runDfs rest)
        | runDfs (EnterRaw (rId, pSurr, pZero, pNz) :: rest) =
            let
              val sId = !seqIdx
              val () = seqIdx := sId + 1
              val nd = Vector.sub (nodes, rId)
              val () =
                if pSurr >= 0 then
                  Array.update (childListsRev, pSurr, sId :: Array.sub (childListsRev, pSurr))
                else ()
              val () = Array.update (rawToSurr, rId, sId)
              val () = Array.update (surrToRaw, sId, rId)
              val () = Array.update (parentArr, sId, pSurr)
              val () = Array.update (depthArr, sId, #lvlIdx nd)
              val () = Array.update (tinArr, sId, sId)
              val () = Array.update (lvlIdxArr, sId, #lvlIdx nd)
              val (myZero, myNz) =
                case unaryOpLinearWeight (#unaryOp nd) of
                  NONE => (pZero, pNz)
                | SOME w =>
                    if Rational.isZero w then (pZero + 1, pNz)
                    else (pZero, Rational.* (pNz, w))
              val () = Array.update (zeroCountArr, sId, myZero)
              val () = Array.update (nzProdArr, sId, myNz)
              (* childrenRaw is stored in reverse push order, so foldl pushes
                 the last child first and the first child on top of the stack. *)
              val nextStack =
                List.foldl (fn (cr, st) => EnterRaw (cr, sId, myZero, myNz) :: st)
                  (ExitSurr sId :: rest) (!(#childrenRaw nd))
            in
              runDfs nextStack
            end

      val () =
        if hasAll then
          let
            val () = seqIdx := 1
            val () = Array.update (parentArr, 0, ~1)
            val () = Array.update (depthArr, 0, 0)
            val () = Array.update (tinArr, 0, 0)
            val () = Array.update (lvlIdxArr, 0, 0)
            val () = Array.update (zeroCountArr, 0, 0)
            val () = Array.update (nzProdArr, 0, Rational.one)
            val initStack =
              List.foldl (fn (rId, st) => EnterRaw (rId, 0, 0, Rational.one) :: st)
                [ExitSurr 0] (List.rev rootRawIds)
          in
            runDfs initStack
          end
        else
          let
            val initStack =
              List.foldl (fn (rId, st) => EnterRaw (rId, ~1, 0, Rational.one) :: st)
                [] (List.rev rootRawIds)
          in
            runDfs initStack
          end

      (* Build CSR children *)
      val childOffArr = Array.array (totalM + 1, 0)
      val childDyn = DynArray.new (totalM, 0)
      val () =
        let
          fun fill i =
            if i >= totalM then Array.update (childOffArr, totalM, DynArray.length childDyn)
            else
              (Array.update (childOffArr, i, DynArray.length childDyn);
               List.app (fn c => DynArray.push (childDyn, c)) (Array.sub (childLists, i));
               fill (i + 1))
        in
          fill 0
        end

      (* Build CSR levelMembers *)
      val levelBuckets = Array.array (nLvls, DynArray.new (0, 0))
      val () =
        let
          fun initB l =
            if l >= nLvls then ()
            else (Array.update (levelBuckets, l, DynArray.new (8, 0)); initB (l + 1))
          fun fillB sId =
            if sId >= totalM then ()
            else
              let val l = Array.sub (lvlIdxArr, sId)
              in
                if l >= 0 andalso l < nLvls then
                  DynArray.push (Array.sub (levelBuckets, l), sId)
                else ();
                fillB (sId + 1)
              end
        in
          initB 0;
          fillB 0
        end

      val lvlOffArr = Array.array (nLvls + 1, 0)
      val lvlMemDyn = DynArray.new (totalM, 0)
      val memLvlPosArr = Array.array (totalM, 0)
      val () =
        let
          fun fillL l =
            if l >= nLvls then Array.update (lvlOffArr, nLvls, DynArray.length lvlMemDyn)
            else
              let
                val b = Array.sub (levelBuckets, l)
                val len = DynArray.length b
                val () = Array.update (lvlOffArr, l, DynArray.length lvlMemDyn)
                fun pushPos p =
                  if p >= len then ()
                  else
                    let val sId = DynArray.sub (b, p)
                    in
                      Array.update (memLvlPosArr, sId, p);
                      DynArray.push (lvlMemDyn, sId);
                      pushPos (p + 1)
                    end
              in
                pushPos 0;
                fillL (l + 1)
              end
        in
          fillL 0
        end

      val levelsMetaVec =
        Vector.fromList (List.map (fn lm =>
          let
            val l = #depth lm
            val cnt = DynArray.length (Array.sub (levelBuckets, l))
          in
            {
              name = #name lm,
              depth = l,
              timeRole = #timeRole lm,
              keyCol = #keyCol lm,
              nameCol = #nameCol lm,
              memberCount = cnt,
              hideEmpty = #hideEmpty lm
            }
          end) levelsMeta)

      (* Build member attribute vectors & indexes *)
      val nameArr = Array.array (totalM, "")
      val nameLowerArr = Array.array (totalM, "")
      val keyArr = Array.array (totalM, KString "")
      val opArr = Array.array (totalM, OpPlus)
      val isLeafArr = Array.array (totalM, false)
      val propsArr = Array.array (totalM, [] : (string * CubeVal.cell_val) list)
      val suffixArr = Array.array (totalM, "")
      val leafDyn = DynArray.new (totalM, 0)

      val keyMapRef = ref KeyMap.empty
      val nameMapRef = ref (StringMap.empty : member_id list StringMap.map)

      fun addKeyBinding (k, sId) =
        let
          val prev = case KeyMap.find (!keyMapRef, k) of SOME xs => xs | NONE => []
        in
          keyMapRef := KeyMap.insert (!keyMapRef, k, sId :: prev)
        end

      fun addNameBinding (nl, sId) =
        let
          val prev = case StringMap.find (!nameMapRef, nl) of SOME xs => xs | NONE => []
        in
          nameMapRef := StringMap.insert (!nameMapRef, nl, sId :: prev)
        end

      val () =
        let
          fun fillM sId =
            if sId >= totalM then ()
            else
              let
                val isLeaf = List.null (Array.sub (childLists, sId))
                val () = Array.update (isLeafArr, sId, isLeaf)
                val () = if isLeaf then DynArray.push (leafDyn, sId) else ()
              in
                if hasAll andalso sId = 0 then
                  (Array.update (nameArr, 0, allCaption);
                   Array.update (nameLowerArr, 0, lowerAscii allCaption);
                   Array.update (keyArr, 0, KString allCaption);
                   Array.update (opArr, 0, OpPlus);
                   Array.update (propsArr, 0, []);
                   Array.update (suffixArr, 0, bracket allCaption);
                   addNameBinding (lowerAscii allCaption, 0);
                   if lowerAscii allCaption <> "all" then addNameBinding ("all", 0) else ();
                   fillM 1)
                else
                  let
                    val rId = Array.sub (surrToRaw, sId)
                    val nd = Vector.sub (nodes, rId)
                    val nm = #name nd
                    val nml = lowerAscii nm
                    val k = #key nd
                  in
                    Array.update (nameArr, sId, nm);
                    Array.update (nameLowerArr, sId, nml);
                    Array.update (keyArr, sId, k);
                    Array.update (opArr, sId, #unaryOp nd);
                    Array.update (propsArr, sId, #props nd);
                    Array.update (suffixArr, sId, bracket nm);
                    addKeyBinding (k, sId);
                    addNameBinding (nml, sId);
                    fillM (sId + 1)
                  end
              end
        in
          fillM 0
        end

      val core : hier_core = {
        hierName = hierName,
        kind = kind,
        hasAll = hasAll,
        allCaption = allCaption,
        levelsMeta = levelsMetaVec,
        parent = Array.vector parentArr,
        depth = Array.vector depthArr,
        tin = Array.vector tinArr,
        tout = Array.vector toutArr,
        childOffsets = Array.vector childOffArr,
        childIds = DynArray.toVector childDyn,
        levelOffsets = Array.vector lvlOffArr,
        levelMembers = DynArray.toVector lvlMemDyn,
        memLevelIdx = Array.vector lvlIdxArr,
        memLevelPos = Array.vector memLvlPosArr,
        memName = Array.vector nameArr,
        memNameLower = Array.vector nameLowerArr,
        memKey = Array.vector keyArr,
        memUnaryOp = Array.vector opArr,
        memIsLeaf = Array.vector isLeafArr,
        memProps = Array.vector propsArr,
        uniqueSuffix = Array.vector suffixArr,
        allLeafIds = DynArray.toVector leafDyn,
        leafZeroCount = Array.vector zeroCountArr,
        leafNzProd = Array.vector nzProdArr,
        keyIndex = KeyMap.map List.rev (!keyMapRef),
        nameIndex = StringMap.map List.rev (!nameMapRef)
      }
    in
      {dimName = dimName, core = core}
    end

  (* ---- Balanced & Ragged Hierarchy Builders ---- *)

  structure TreeNodeKeyOrd =
  struct
    type ord_key = int * int * member_key
    fun compare ((p1, l1, k1), (p2, l2, k2)) =
      case Int.compare (p1, p2) of
        EQUAL =>
          (case Int.compare (l1, l2) of
             EQUAL => compareMemberKey (k1, k2)
           | ord => ord)
      | ord => ord
  end
  structure TreeNodeMap = OrdMapFn (TreeNodeKeyOrd)

  fun buildLevelHierarchy (kind : hierarchy_kind) {
    dimName : string,
    hierName : string,
    hasAll : bool,
    allCaption : string,
    levels : level_spec list,
    table : Rel.t
  } : hierarchy =
    let
      val () =
        if trimAscii dimName = "" then raise DimError "dimName must not be empty"
        else if trimAscii hierName = "" then raise DimError "hierName must not be empty"
        else if List.null levels then raise DimError "levels must not be empty"
        else ()

      val effAllCap = if allCaption = "" then "All" else allCaption
      val nRows = Rel.nrows table

      (* Prepare readers for each level *)
      val preparedLvls =
        List.map (fn sp =>
          let
            val () = if trimAscii (#name sp) = "" then raise DimError "Level name must not be empty" else ()
            val kd = requireAnyColData (table, #keyCol sp)
            val keyRd = makeReader kd
            val nameRdOpt = Option.map (fn c => makeReader (requireAnyColData (table, c))) (#nameCol sp)
            val orderRdOpt = Option.map (fn c => makeReader (requireAnyColData (table, c))) (#orderByCol sp)
            val propRds = List.map (fn c => (RelCol.anyName c, makeReader (requireAnyColData (table, c)))) (#propCols sp)
          in
            {
              spec = sp,
              keyRd = keyRd,
              nameRdOpt = nameRdOpt,
              orderRdOpt = orderRdOpt,
              propRds = propRds
            }
          end) levels

      val lvlBaseOffset = if hasAll then 1 else 0
      val lvlVec = Vector.fromList preparedLvls
      val nSpecLvls = Vector.length lvlVec

      val nodeDyn = DynArray.new (Int.max (16, nRows), {
        lvlIdx = 0,
        key = KString "",
        name = "",
        sortKey = CubeVal.Empty,
        unaryOp = OpPlus,
        props = [],
        parentRaw = ~1,
        childrenRaw = ref []
      } : raw_node)
      val nodeMapRef = ref TreeNodeMap.empty
      val rootListRef = ref ([] : int list)

      fun isEmptyKey (k : member_key) : bool =
        case k of
          KString "" => true
        | _ => false

      fun insertRow (row : int) : unit =
        let
          fun step (lIdx : int, curParent : int, insertedAny : bool) : bool =
            if lIdx >= nSpecLvls then insertedAny
            else
              let
                val lvl = Vector.sub (lvlVec, lIdx)
                val sp = #spec lvl
                val kOpt = readKeyOpt (#keyRd lvl, row)
                val skip =
                  case (kind, #hideEmpty sp, kOpt) of
                    (Ragged, true, NONE) => true
                  | (Ragged, true, SOME k) => isEmptyKey k
                  | (_, false, NONE) =>
                      raise DimError ("Null key at level '" ^ #name sp ^ "' row " ^ Int.toString row)
                  | (Balanced, true, NONE) =>
                      raise DimError ("Null key at balanced level '" ^ #name sp ^ "' row " ^ Int.toString row)
                  | _ => false
              in
                if skip then
                  step (lIdx + 1, curParent, insertedAny)
                else
                  let
                    val key = Option.valOf kOpt
                    val actualLvl = lIdx + lvlBaseOffset
                    val tKey = (curParent, actualLvl, key)
                    val nodeId =
                      case TreeNodeMap.find (!nodeMapRef, tKey) of
                        SOME nid => nid
                      | NONE =>
                          let
                            val nm =
                              case #nameRdOpt lvl of
                                NONE => memberKeyToString key
                              | SOME nrd =>
                                  (case readCaptionOpt (nrd, row) of
                                     SOME s => s
                                   | NONE => memberKeyToString key)
                            val sk =
                              case #orderRdOpt lvl of
                                NONE => memberKeyToCellVal key
                              | SOME ord => readCellVal (ord, row)
                            val props =
                              List.map (fn (pn, prd) => (pn, readCellVal (prd, row))) (#propRds lvl)
                            val nid = DynArray.length nodeDyn
                            val nd : raw_node = {
                              lvlIdx = actualLvl,
                              key = key,
                              name = nm,
                              sortKey = sk,
                              unaryOp = OpPlus,
                              props = props,
                              parentRaw = curParent,
                              childrenRaw = ref []
                            }
                            val () = DynArray.push (nodeDyn, nd)
                            val () = nodeMapRef := TreeNodeMap.insert (!nodeMapRef, tKey, nid)
                            val () =
                              if curParent < 0 then
                                rootListRef := nid :: (!rootListRef)
                              else
                                let val pnd = DynArray.sub (nodeDyn, curParent)
                                in #childrenRaw pnd := nid :: (!(#childrenRaw pnd)) end
                          in
                            nid
                          end
                  in
                    step (lIdx + 1, nodeId, true)
                  end
              end
          val ok = step (0, ~1, false)
        in
          if not ok then
            raise DimError ("Row " ^ Int.toString row ^ " has no non-empty level key")
          else ()
        end

      val () =
        let
          fun loop r =
            if r >= nRows then ()
            else (insertRow r; loop (r + 1))
        in
          loop 0
        end

      val rawVec = DynArray.toVector nodeDyn
      val nRaw = Vector.length rawVec

      fun cmpRaw (id1 : int, id2 : int) : order =
        let
          val n1 = Vector.sub (rawVec, id1)
          val n2 = Vector.sub (rawVec, id2)
        in
          case CubeVal.compare (#sortKey n1, #sortKey n2) of
            EQUAL =>
              (case compareMemberKey (#key n1, #key n2) of
                 EQUAL => Int.compare (id1, id2)
               | ord => ord)
          | ord => ord
        end

      (* Sort childrenRaw lists so DFS pre-order is deterministic and respects orderByCol *)
      val () =
        let
          fun sortChildren i =
            if i >= nRaw then ()
            else
              let
                val chRef = #childrenRaw (Vector.sub (rawVec, i))
                val sorted = ListSort.sort cmpRaw (!chRef)
              in
                (* compileHierarchy reverses childrenRaw assuming push-order, so store reversed sorted *)
                chRef := List.rev sorted;
                sortChildren (i + 1)
              end
        in
          sortChildren 0
        end

      val sortedRoots = ListSort.sort cmpRaw (!rootListRef)

      val levelsMeta : level_meta list =
        (if hasAll then
           [{
             name = effAllCap,
             depth = 0,
             timeRole = TimeNone,
             keyCol = "",
             nameCol = "",
             memberCount = 1,
             hideEmpty = false
           }]
         else [])
        @
        List.tabulate (nSpecLvls, fn i =>
          let
            val sp = #spec (Vector.sub (lvlVec, i))
            val kCol = RelCol.anyName (#keyCol sp)
            val nCol =
              case #nameCol sp of
                SOME nc => RelCol.anyName nc
              | NONE => kCol
          in
            {
              name = #name sp,
              depth = i + lvlBaseOffset,
              timeRole = #timeRole sp,
              keyCol = kCol,
              nameCol = nCol,
              memberCount = 0,
              hideEmpty = #hideEmpty sp
            }
          end)
    in
      compileHierarchy {
        dimName = dimName,
        hierName = hierName,
        kind = kind,
        hasAll = hasAll,
        allCaption = effAllCap,
        levelsMeta = levelsMeta,
        nodes = rawVec,
        rootRawIds = sortedRoots
      }
    end

  fun buildBalanced spec = buildLevelHierarchy Balanced spec
  fun buildRagged spec = buildLevelHierarchy Ragged spec

  (* ---- Parent-Child Hierarchy Builder ---- *)

  fun parseDecimalOrRational (s : string) : Rational.t option =
    let
      val t = trimAscii s
    in
      if t = "" then NONE
      else
        case Rational.fromString t of
          SOME q => SOME q
        | NONE =>
            (case CubeUtil.parseDecimalParts true t of
               NONE => NONE
             | SOME {neg, digits, exp10} =>
                 (case IntInf.fromString digits of
                    NONE => NONE
                  | SOME mag =>
                      let
                        val signed = if neg then IntInf.~ mag else mag
                        val ten = IntInf.fromInt 10
                      in
                        if exp10 >= 0 then
                          SOME (Rational.fromIntInf (IntInf.* (signed, IntInf.pow (ten, exp10))))
                        else
                          SOME (Rational.make (signed, IntInf.pow (ten, ~exp10)))
                      end))
    end

  fun parseUnaryOpStr (s : string) : unary_op =
    let val t = trimAscii s
    in
      case t of
        "" => OpPlus
      | "+" => OpPlus
      | "-" => OpMinus
      | "*" => OpMul
      | "/" => OpDiv
      | "~" => OpIgnore
      | _ =>
          (case parseDecimalOrRational t of
             SOME q => OpWeight q
           | NONE => raise DimError ("Invalid parent-child unaryOp: '" ^ s ^ "'"))
    end

  fun buildParentChild {
    dimName : string,
    hierName : string,
    hasAll : bool,
    allCaption : string,
    keyCol : RelCol.any_col,
    parentCol : RelCol.any_col,
    nameCol : RelCol.any_col option,
    unaryOpCol : string RelCol.col option,
    weightCol : Rational.t RelCol.col option,
    propCols : RelCol.any_col list,
    maxDepth : int,
    table : Rel.t
  } : hierarchy =
    let
      val () =
        if trimAscii dimName = "" then raise DimError "dimName must not be empty"
        else if trimAscii hierName = "" then raise DimError "hierName must not be empty"
        else if maxDepth < 0 then raise DimError "maxDepth must be non-negative"
        else ()

      val effAllCap = if allCaption = "" then "All" else allCaption
      val nRows = Rel.nrows table

      val keyData = requireAnyColData (table, keyCol)
      val parentData = requireAnyColData (table, parentCol)
      val keyRd = makeReader keyData
      val parentRd = makeReader parentData
      val nameRdOpt = Option.map (fn c => makeReader (requireAnyColData (table, c))) nameCol

      val opDataOpt =
        Option.map (fn c =>
          let val d = requireColData (table, RelCol.name c)
          in
            if RelCol.dataKind d = RelCol.KString then (c, d)
            else raise DimError ("unaryOpCol '" ^ RelCol.name c ^ "' must have string kind")
          end) unaryOpCol

      val weightDataOpt =
        Option.map (fn c =>
          let val d = requireColData (table, RelCol.name c)
          in
            if RelCol.dataKind d = RelCol.KRational then (c, d)
            else raise DimError ("weightCol '" ^ RelCol.name c ^ "' must have rational kind")
          end) weightCol

      val propRds = List.map (fn c => (RelCol.anyName c, makeReader (requireAnyColData (table, c)))) propCols

      (* 1. Read all rows and build key -> rowIdx map *)
      val rowKeys = Array.array (nRows, KString "")
      val rowNames = Array.array (nRows, "")
      val rowOps = Array.array (nRows, OpPlus)
      val rowProps = Array.array (nRows, [] : (string * CubeVal.cell_val) list)
      val rowParentKeys = Array.array (nRows, NONE : member_key option)
      val keyToRowRef = ref KeyMap.empty

      val () =
        let
          fun load i =
            if i >= nRows then ()
            else
              let
                val k =
                  case readKeyOpt (keyRd, i) of
                    SOME k => k
                  | NONE => raise DimError ("Null key in parent-child row " ^ Int.toString i)
                val () =
                  if KeyMap.member (!keyToRowRef, k) then
                    raise DimError ("Duplicate member key in parent-child hierarchy: " ^ memberKeyToString k)
                  else
                    keyToRowRef := KeyMap.insert (!keyToRowRef, k, i)
                val pOpt =
                  case readKeyOpt (parentRd, i) of
                    NONE => NONE
                  | SOME (KString "") => NONE
                  | SOME pk => SOME pk
                val nm =
                  case nameRdOpt of
                    NONE => memberKeyToString k
                  | SOME nrd =>
                      (case readCaptionOpt (nrd, i) of
                         SOME s => s
                       | NONE => memberKeyToString k)
                val baseOp =
                  case opDataOpt of
                    NONE => OpPlus
                  | SOME (uc, ud) =>
                      (case RelCol.getOpt uc (ud, i) of
                         NONE => OpPlus
                       | SOME s => parseUnaryOpStr s)
                val finalOp =
                  case weightDataOpt of
                    NONE => baseOp
                  | SOME (wc, wd) =>
                      (case RelCol.getOpt wc (wd, i) of
                         NONE => baseOp
                       | SOME w =>
                           (case baseOp of
                              OpIgnore => OpIgnore
                            | OpMul => OpMul
                            | OpDiv => OpDiv
                            | OpMinus => OpWeight (Rational.~ w)
                            | _ => OpWeight w))
                val props = List.map (fn (pn, prd) => (pn, readCellVal (prd, i))) propRds
              in
                Array.update (rowKeys, i, k);
                Array.update (rowNames, i, nm);
                Array.update (rowOps, i, finalOp);
                Array.update (rowProps, i, props);
                Array.update (rowParentKeys, i, pOpt);
                load (i + 1)
              end
        in
          load 0
        end

      val keyToRow = !keyToRowRef

      (* 2. Resolve parent indices and detect self-loops *)
      val parentRowArr = Array.array (nRows, ~1)
      val () =
        let
          fun resolve i =
            if i >= nRows then ()
            else
              let
                val pIdx =
                  case Array.sub (rowParentKeys, i) of
                    NONE => ~1
                  | SOME pk =>
                      if compareMemberKey (pk, Array.sub (rowKeys, i)) = EQUAL then
                        raise DimError ("Cycle detected in parent-child hierarchy (self-loop on key "
                                        ^ memberKeyToString pk ^ ")")
                      else
                        case KeyMap.find (keyToRow, pk) of
                          SOME p => p
                        | NONE => ~1
              in
                Array.update (parentRowArr, i, pIdx);
                resolve (i + 1)
              end
        in
          resolve 0
        end

      (* 3. Iterative 3-color cycle detection + exact depth calculation *)
      val colorArr = Array.array (nRows, 0) (* 0=white, 1=gray, 2=black *)
      val depthArr = Array.array (nRows, 0)
      val lvlBaseOffset = if hasAll then 1 else 0
      val maxActualDepthRef = ref 0

      fun checkDepthAndCycleIter (start : int) : unit =
        if Array.sub (colorArr, start) = 2 then ()
        else
          let
            fun walkUp (cur : int, path : int list) : int * int list =
              if cur < 0 then (lvlBaseOffset - 1, path)
              else
                case Array.sub (colorArr, cur) of
                  2 => (Array.sub (depthArr, cur), path)
                | 1 =>
                    raise DimError ("Cycle detected in parent-child hierarchy involving key "
                                    ^ memberKeyToString (Array.sub (rowKeys, cur)))
                | _ =>
                    (Array.update (colorArr, cur, 1);
                     walkUp (Array.sub (parentRowArr, cur), cur :: path))
            val (baseD, pathTopDown) = walkUp (start, [])
            fun assignDown ([], _) = ()
              | assignDown (u :: rest, d) =
                  (if d > maxDepth then
                     raise DimError ("Parent-child hierarchy exceeds maxDepth ("
                                     ^ Int.toString maxDepth ^ ") at key "
                                     ^ memberKeyToString (Array.sub (rowKeys, u)))
                   else ();
                   Array.update (depthArr, u, d);
                   Array.update (colorArr, u, 2);
                   if d > !maxActualDepthRef then maxActualDepthRef := d else ();
                   assignDown (rest, d + 1))
          in
            assignDown (pathTopDown, baseD + 1)
          end

      val () =
        let
          fun scan i =
            if i >= nRows then ()
            else (checkDepthAndCycleIter i; scan (i + 1))
        in
          scan 0
        end

      (* 4. Build child lists preserving row order and compile *)
      val childrenArr = Array.array (nRows, [] : int list)
      val rootsRevRef = ref ([] : int list)
      val () =
        let
          fun link i =
            if i >= nRows then ()
            else
              let val p = Array.sub (parentRowArr, i)
              in
                if p < 0 then rootsRevRef := i :: (!rootsRevRef)
                else Array.update (childrenArr, p, i :: Array.sub (childrenArr, p));
                link (i + 1)
              end
        in
          link 0
        end

      val rawVec =
        Vector.tabulate (nRows, fn i => {
          lvlIdx = Array.sub (depthArr, i),
          key = Array.sub (rowKeys, i),
          name = Array.sub (rowNames, i),
          sortKey = CubeVal.VInt64 (Int64.fromInt i),
          unaryOp = Array.sub (rowOps, i),
          props = Array.sub (rowProps, i),
          parentRaw = Array.sub (parentRowArr, i),
          childrenRaw = ref (Array.sub (childrenArr, i))
        })

      val roots = List.rev (!rootsRevRef)
      val kColName = RelCol.anyName keyCol
      val nColName =
        case nameCol of
          SOME nc => RelCol.anyName nc
        | NONE => kColName

      val maxD = !maxActualDepthRef
      val levelsMeta : level_meta list =
        if nRows = 0 then
          if hasAll then
            [{name = effAllCap, depth = 0, timeRole = TimeNone, keyCol = "", nameCol = "", memberCount = 1, hideEmpty = false}]
          else []
        else
          (if hasAll then
             [{name = effAllCap, depth = 0, timeRole = TimeNone, keyCol = "", nameCol = "", memberCount = 1, hideEmpty = false}]
           else [])
          @
          List.tabulate (maxD - lvlBaseOffset + 1, fn i =>
            let val d = i + lvlBaseOffset
            in
              {
                name = "Level " ^ Int.toString d,
                depth = d,
                timeRole = TimeNone,
                keyCol = kColName,
                nameCol = nColName,
                memberCount = 0,
                hideEmpty = false
              }
            end)
    in
      compileHierarchy {
        dimName = dimName,
        hierName = hierName,
        kind = ParentChild,
        hasAll = hasAll,
        allCaption = effAllCap,
        levelsMeta = levelsMeta,
        nodes = rawVec,
        rootRawIds = roots
      }
    end

  (* ---- Dimension & Auto-Exists Index ---- *)

  type dimension = {
    name : string,
    keyColName : string,
    hierList : hierarchy list,
    hierMap : hierarchy StringMap.map,
    hasAutoExists : bool,
    (* Per-hierarchy (indexed by lowercased hierName), for each member_id, sorted source row indices *)
    autoExistsIdx : int vector vector StringMap.map
  }

  fun buildAutoExistsForHier (tbl : Rel.t, dimKeyCol : RelCol.any_col, h : hierarchy) : int vector vector =
    let
      val c = #core h
      val nRows = Rel.nrows tbl
      val mCnt = Vector.length (#parent c)
      val rowArrs = Array.tabulate (mCnt, fn _ => DynArray.new (4, 0))

      val dimKeyName = RelCol.anyName dimKeyCol
      val dimKeyRdOpt =
        if Rel.hasCol (tbl, dimKeyName) then SOME (makeReader (requireAnyColData (tbl, dimKeyCol)))
        else NONE

      val lvlMeta = #levelsMeta c
      val nLvls = Vector.length lvlMeta
      val startLvl = if #hasAll c then 1 else 0

      val allLvlColsPresent =
        #kind c <> ParentChild andalso
        let
          fun check l =
            if l >= nLvls then true
            else
              let val kc = #keyCol (Vector.sub (lvlMeta, l))
              in kc <> "" andalso Rel.hasCol (tbl, kc) andalso check (l + 1) end
        in
          check startLvl
        end

      val lvlReaders =
        if allLvlColsPresent then
          Vector.tabulate (nLvls, fn l =>
            if l < startLvl then NONE
            else SOME (makeReader (requireColData (tbl, #keyCol (Vector.sub (lvlMeta, l))))))
        else Vector.fromList []

      (* O(M log M) parent+level+key -> childSurr index avoiding O(nRows * M) linear child scans *)
      val childIndex : member_id TreeNodeMap.map =
        if not allLvlColsPresent then TreeNodeMap.empty
        else
          let
            val parVec = #parent c
            val lvlVec = #memLevelIdx c
            val keyVec = #memKey c
            fun fill (mid, mp) =
              if mid >= mCnt then mp
              else if #hasAll c andalso mid = 0 then fill (mid + 1, mp)
              else
                let val tk = (Vector.sub (parVec, mid), Vector.sub (lvlVec, mid), Vector.sub (keyVec, mid))
                in fill (mid + 1, TreeNodeMap.insert (mp, tk, mid)) end
          in
            fill (0, TreeNodeMap.empty)
          end

      fun resolveRowMember (row : int) : member_id option =
        if allLvlColsPresent then
          let
            fun walk (l : int, curOpt : member_id option) : member_id option =
              if l >= nLvls then curOpt
              else
                case Vector.sub (lvlReaders, l) of
                  NONE => walk (l + 1, curOpt)
                | SOME rd =>
                    let
                      val hideEmptyLvl = #kind c = Ragged andalso #hideEmpty (Vector.sub (lvlMeta, l))
                      val pId = Option.getOpt (curOpt, ~1)
                    in
                      case readKeyOpt (rd, row) of
                        NONE => walk (l + 1, curOpt)
                      | SOME (KString "") =>
                          if hideEmptyLvl then walk (l + 1, curOpt)
                          else
                            (case TreeNodeMap.find (childIndex, (pId, l, KString "")) of
                               SOME cid => walk (l + 1, SOME cid)
                             | NONE => curOpt)
                      | SOME k =>
                          (case TreeNodeMap.find (childIndex, (pId, l, k)) of
                             SOME cid => walk (l + 1, SOME cid)
                           | NONE => curOpt)
                    end
          in
            walk (startLvl, if #hasAll c then SOME 0 else NONE)
          end
        else
          case dimKeyRdOpt of
            NONE => NONE
          | SOME rd =>
              (case readKeyOpt (rd, row) of
                 NONE => NONE
               | SOME k =>
                   (case KeyMap.find (#keyIndex c, k) of
                      SOME (mid :: _) => SOME mid
                    | _ => NONE))

      fun pushAncestors (mid : int, row : int) : unit =
        let
          fun up cur =
            if cur < 0 then ()
            else
              (DynArray.push (Array.sub (rowArrs, cur), row);
               up (Vector.sub (#parent c, cur)))
        in
          up mid
        end

      fun scan r =
        if r >= nRows then ()
        else
          (case resolveRowMember r of
             SOME mid => pushAncestors (mid, r)
           | NONE => ();
           scan (r + 1))
    in
      scan 0;
      Vector.tabulate (mCnt, fn i => DynArray.toVector (Array.sub (rowArrs, i)))
    end

  fun makeDimension {
    name : string,
    keyCol : RelCol.any_col,
    hierarchies : hierarchy list,
    sourceTable : Rel.t option
  } : dimension =
    let
      val () =
        if trimAscii name = "" then raise DimError "Dimension name must not be empty"
        else if List.null hierarchies then raise DimError "Dimension must have at least one hierarchy"
        else ()
      val retagged = List.map (fn h => {dimName = name, core = #core h}) hierarchies
      val hMap =
        List.foldl (fn (h, m) =>
          let val k = lowerAscii (#hierName (#core h))
          in
            if StringMap.member (m, k) then
              raise DimError ("Duplicate hierarchy name '" ^ #hierName (#core h) ^ "' in dimension '" ^ name ^ "'")
            else
              StringMap.insert (m, k, h)
          end) StringMap.empty retagged
      val (hasAe, aeMap) =
        case sourceTable of
          NONE => (false, StringMap.empty)
        | SOME tbl =>
            let
              val m =
                List.foldl (fn (h, acc) =>
                  let val k = lowerAscii (#hierName (#core h))
                  in StringMap.insert (acc, k, buildAutoExistsForHier (tbl, keyCol, h)) end
                ) StringMap.empty retagged
            in
              (true, m)
            end
    in
      {
        name = name,
        keyColName = RelCol.anyName keyCol,
        hierList = retagged,
        hierMap = hMap,
        hasAutoExists = hasAe,
        autoExistsIdx = aeMap
      }
    end

  fun asRole (newName : string, dim : dimension) : dimension =
    let
      val () = if trimAscii newName = "" then raise DimError "Role name must not be empty" else ()
      val newHiers = List.map (fn h => {dimName = newName, core = #core h}) (#hierList dim)
      val newHMap = StringMap.map (fn h => {dimName = newName, core = #core h}) (#hierMap dim)
    in
      {
        name = newName,
        keyColName = #keyColName dim,
        hierList = newHiers,
        hierMap = newHMap,
        hasAutoExists = #hasAutoExists dim,
        autoExistsIdx = #autoExistsIdx dim
      }
    end

  (* ---- Time Dimension Builder (`lib/calendar`) ---- *)

  fun grainTimeRole (g : CalendarSystem.grain) : time_level_role =
    case g of
      CalendarSystem.GrainEra => TimeNone
    | CalendarSystem.GrainYear => TimeYears
    | CalendarSystem.GrainHalfYear => TimeHalfYears
    | CalendarSystem.GrainQuarter => TimeQuarters
    | CalendarSystem.GrainMonth => TimeMonths
    | CalendarSystem.GrainWeek => TimeWeeks
    | CalendarSystem.GrainDay => TimeDays

  fun grainLevelName (g : CalendarSystem.grain) : string =
    case g of
      CalendarSystem.GrainEra => "Era"
    | CalendarSystem.GrainYear => "Year"
    | CalendarSystem.GrainHalfYear => "HalfYear"
    | CalendarSystem.GrainQuarter => "Quarter"
    | CalendarSystem.GrainMonth => "Month"
    | CalendarSystem.GrainWeek => "Week"
    | CalendarSystem.GrainDay => "Day"

  fun grainColPrefix (g : CalendarSystem.grain) : string =
    case g of
      CalendarSystem.GrainEra => "era"
    | CalendarSystem.GrainYear => "year"
    | CalendarSystem.GrainHalfYear => "half_year"
    | CalendarSystem.GrainQuarter => "quarter"
    | CalendarSystem.GrainMonth => "month"
    | CalendarSystem.GrainWeek => "week"
    | CalendarSystem.GrainDay => "day"

  fun pad2 (n : int) : string =
    if n < 0 then
      let val mag = IntInf.abs (IntInf.fromInt n)
      in "-" ^ (if IntInf.< (mag, IntInf.fromInt 10) then "0" ^ IntInf.toString mag else IntInf.toString mag) end
    else if n < 10 then "0" ^ Int.toString n
    else Int.toString n

  val cldrEraFull = CalendarFormat.compileCldr "GGGG"
  val cldrEraYear = CalendarFormat.compileCldr "G yyyy"
  val cldrYearQuarter = CalendarFormat.compileCldr "yyyy-'Q'q"
  val cldrYearMonth = CalendarFormat.compileCldr "yyyy-MM"
  val cldrYearWeek = CalendarFormat.compileCldr "yyyy-'W'ww"

  fun formatTimeBucket (loc : CalendarFormat.locale, sys : CalendarSystem.system, g : CalendarSystem.grain, b : CalendarSystem.bucket) : string * string =
    let
      val parts = CalendarSystem.bucketParts b
      val era = #era parts
      val yr = #year parts
      val idx = #index parts
      val leap = #isLeap parts
      val yrPrefix =
        case sys of
          CalendarSystem.Gregorian =>
            if era = 1 then Int.toString yr
            else CalendarFormat.formatBucket (loc, cldrEraYear) b
        | CalendarSystem.IsoWeek => Int.toString yr
        | CalendarSystem.Fiscal _ => Int.toString yr
        | _ => CalendarFormat.formatBucket (loc, cldrEraYear) b
    in
      case g of
        CalendarSystem.GrainEra =>
          let val s = CalendarFormat.formatBucket (loc, cldrEraFull) b
          in (s, s) end
      | CalendarSystem.GrainYear => (yrPrefix, yrPrefix)
      | CalendarSystem.GrainHalfYear =>
          let val s = yrPrefix ^ "-H" ^ Int.toString idx
          in (s, s) end
      | CalendarSystem.GrainQuarter =>
          let
            val keyS = yrPrefix ^ "-Q" ^ Int.toString idx
            val capS =
              case sys of
                CalendarSystem.Gregorian =>
                  if era = 1 then CalendarFormat.formatBucket (loc, cldrYearQuarter) b
                  else keyS
              | CalendarSystem.IsoWeek =>
                  CalendarFormat.formatBucket (loc, cldrYearQuarter) b
              | CalendarSystem.Fiscal _ =>
                  CalendarFormat.formatBucket (loc, cldrYearQuarter) b
              | _ => keyS
          in
            (keyS, capS)
          end
      | CalendarSystem.GrainMonth =>
          (case sys of
             CalendarSystem.Fiscal _ =>
               let val s = yrPrefix ^ "-P" ^ pad2 idx
               in (s, s) end
           | CalendarSystem.IsoWeek =>
               let val s = CalendarFormat.formatBucket (loc, cldrYearWeek) b
               in (s, s) end
           | CalendarSystem.Gregorian =>
               let
                 val s =
                   if era = 1 then CalendarFormat.formatBucket (loc, cldrYearMonth) b
                   else yrPrefix ^ "-" ^ pad2 idx
               in (s, s) end
           | _ =>
               let val s = yrPrefix ^ "-" ^ pad2 idx ^ (if leap then "L" else "")
               in (s, s) end)
      | CalendarSystem.GrainWeek =>
          let
            val keyS = yrPrefix ^ "-W" ^ pad2 idx
            val capS =
              case sys of
                CalendarSystem.IsoWeek => CalendarFormat.formatBucket (loc, cldrYearWeek) b
              | CalendarSystem.Fiscal _ => CalendarFormat.formatBucket (loc, cldrYearWeek) b
              | CalendarSystem.Gregorian =>
                  if era = 1 then CalendarFormat.formatBucket (loc, cldrYearWeek) b
                  else keyS
              | _ => keyS
          in
            (keyS, capS)
          end
      | CalendarSystem.GrainDay =>
          let
            val d =
              case DateRange.bounds (CalendarSystem.bucketRange b) of
                SOME {first, ...} => first
              | NONE => CivilDate.unixEpoch
            val s = CalendarFormat.toIsoDate d
          in
            (s, s)
          end
    end

  structure BucketOrd =
  struct
    type ord_key = CalendarSystem.bucket
    val compare = CalendarSystem.compareBucket
  end
  structure BucketMap = OrdMapFn (BucketOrd)

  fun buildTimeDimension {
    dimName : string,
    hierName : string,
    system : CalendarSystem.system,
    grains : CalendarSystem.grain list,
    range : DateRange.t,
    locale : CalendarFormat.locale option,
    hasAll : bool
  } : dimension * Rel.t =
    let
      val () =
        if trimAscii dimName = "" then raise DimError "dimName must not be empty"
        else if trimAscii hierName = "" then raise DimError "hierName must not be empty"
        else if List.null grains then raise DimError "grains must not be empty"
        else ()

      val () =
        case DateRange.bounds range of
          NONE => raise DimError "buildTimeDimension: date range is empty"
        | SOME _ => ()

      val maxDays = #maxSetSize CubeVal.defaultLimits
      val daysList =
        DateRange.toList {range = range, maxDays = maxDays}
        handle CivilDate.CalendarError msg => raise DimError msg
      val daysVec = Vector.fromList daysList
      val nDays = Vector.length daysVec
      val loc = Option.getOpt (locale, CalendarFormat.isoLocale)

      (* Validate no duplicate grains *)
      val () =
        let
          fun checkDups ([], _) = ()
            | checkDups (g :: gs, seen) =
                if List.exists (fn x => x = g) seen then
                  raise DimError ("Duplicate grain in buildTimeDimension: " ^ grainLevelName g)
                else checkDups (gs, g :: seen)
        in
          checkDups (grains, [])
        end

      val dateCol = RelCol.date "date"
      val dateColData = RelCol.fromVector dateCol daysVec

      fun buildGrainCols (g : CalendarSystem.grain) : level_spec * RelCol.col_data list =
        let
          val pfx = grainColPrefix g
          val buckets = Vector.map (fn d => CalendarSystem.bucketOf (system, g) d) daysVec
          val uniqBuckets = VectorSort.sortUnique CalendarSystem.compareBucket buckets
          val rankMap =
            Vector.foldli (fn (idx, b, m) => BucketMap.insert (m, b, idx)) BucketMap.empty uniqBuckets
          val ranks = Vector.map (fn b => BucketMap.lookup (rankMap, b)) buckets
          val ordCol = RelCol.int (pfx ^ "_order")
          val ordData = RelCol.fromVector ordCol ranks
          val uniqFormatted = Vector.map (fn b => formatTimeBucket (loc, system, g, b)) uniqBuckets
          val nameCol = RelCol.string (pfx ^ "_name")
          val nameData =
            RelCol.tabulate nameCol nDays (fn i =>
              #2 (Vector.sub (uniqFormatted, Vector.sub (ranks, i))))
        in
          case g of
            CalendarSystem.GrainDay =>
              let
                val lvl : level_spec = {
                  name = grainLevelName g,
                  keyCol = RelCol.any dateCol,
                  nameCol = SOME (RelCol.any nameCol),
                  orderByCol = SOME (RelCol.any ordCol),
                  propCols = [],
                  timeRole = TimeDays,
                  hideEmpty = false
                }
              in
                (lvl, [nameData, ordData])
              end
          | _ =>
              let
                val keyCol = RelCol.string (pfx ^ "_key")
                val keyData =
                  RelCol.tabulate keyCol nDays (fn i =>
                    #1 (Vector.sub (uniqFormatted, Vector.sub (ranks, i))))
                val lvl : level_spec = {
                  name = grainLevelName g,
                  keyCol = RelCol.any keyCol,
                  nameCol = SOME (RelCol.any nameCol),
                  orderByCol = SOME (RelCol.any ordCol),
                  propCols = [],
                  timeRole = grainTimeRole g,
                  hideEmpty = false
                }
              in
                (lvl, [keyData, nameData, ordData])
              end
        end

      val built = List.map buildGrainCols grains
      val lvlSpecs = List.map #1 built
      val extraCols = List.concat (List.map #2 built)
      val relTable = Rel.fromColumnsWithKey [RelCol.any dateCol] (dateColData :: extraCols)
      val hier = buildBalanced {
        dimName = dimName,
        hierName = hierName,
        hasAll = hasAll,
        allCaption = "All",
        levels = lvlSpecs,
        table = relTable
      }
      val dim = makeDimension {
        name = dimName,
        keyCol = RelCol.any dateCol,
        hierarchies = [hier],
        sourceTable = SOME relTable
      }
    in
      (dim, relTable)
    end

  (* ---- Dimension & Hierarchy Accessors ---- *)

  fun dimName (d : dimension) : string = #name d

  fun hierarchies (d : dimension) : hierarchy list = #hierList d

  fun defaultHierarchy (d : dimension) : hierarchy =
    case #hierList d of
      h :: _ => h
    | [] => raise DimError ("Dimension '" ^ #name d ^ "' has no hierarchies")

  fun findHierarchy (d : dimension, name : string) : hierarchy option =
    StringMap.find (#hierMap d, lowerAscii name)

  fun hierName (h : hierarchy) : string = #hierName (#core h)

  fun hierKind (h : hierarchy) : hierarchy_kind = #kind (#core h)

  fun levels (h : hierarchy) : level_info list =
    let
      val c = #core h
      val dName = #dimName h
      val hName = #hierName c
      val prefix = bracket dName ^ "." ^ bracket hName ^ "."
    in
      Vector.foldri (fn (_, lm : level_meta, acc) =>
        {
          name = #name lm,
          uniqueName = prefix ^ bracket (#name lm),
          depth = #depth lm,
          timeRole = #timeRole lm,
          keyCol = #keyCol lm,
          nameCol = #nameCol lm,
          memberCount = #memberCount lm
        } :: acc) [] (#levelsMeta c)
    end

  fun memberCount (h : hierarchy) : int = Vector.length (#parent (#core h))

  fun memberById (h : hierarchy, id : member_id) : member_info =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () =
        if id < 0 orelse id >= m then
          raise DimError ("Invalid member_id " ^ Int.toString id ^ " for hierarchy " ^ #hierName c)
        else ()
      val dName = #dimName h
      val hName = #hierName c
      val lIdx = Vector.sub (#memLevelIdx c, id)
      val lm = Vector.sub (#levelsMeta c, lIdx)
      val p = Vector.sub (#parent c, id)
      val suffix = Vector.sub (#uniqueSuffix c, id)
    in
      {
        id = id,
        dimName = dName,
        hierName = hName,
        levelName = #name lm,
        levelDepth = Vector.sub (#depth c, id),
        name = Vector.sub (#memName c, id),
        uniqueName = bracket dName ^ "." ^ bracket hName ^ "." ^ suffix,
        key = Vector.sub (#memKey c, id),
        parent = if p < 0 then NONE else SOME p,
        unaryOp = Vector.sub (#memUnaryOp c, id),
        isAll = (#hasAll c andalso id = 0),
        isLeaf = Vector.sub (#memIsLeaf c, id),
        properties = Vector.sub (#memProps c, id)
      }
    end

  fun defaultMember (h : hierarchy) : member_info =
    if memberCount h = 0 then
      raise DimError ("Hierarchy '" ^ #hierName (#core h) ^ "' has no members")
    else
      memberById (h, 0)

  fun allMember (h : hierarchy) : member_info option =
    let val c = #core h
    in
      if #hasAll c andalso memberCount h > 0 then SOME (memberById (h, 0))
      else NONE
    end

  fun memberByKey (h : hierarchy, levelDepthOpt : int option, k : member_key) : member_info option =
    let
      val c = #core h
      fun filterIds ids =
        case levelDepthOpt of
          NONE =>
            (case ids of
               mid :: _ => SOME (memberById (h, mid))
             | [] => NONE)
        | SOME targetD =>
            let
              fun findD [] = NONE
                | findD (mid :: rest) =
                    if Vector.sub (#depth c, mid) = targetD then SOME (memberById (h, mid))
                    else findD rest
            in
              findD ids
            end
      fun lookupExact key =
        case KeyMap.find (#keyIndex c, key) of
          SOME ids => filterIds ids
        | NONE => NONE
    in
      case lookupExact k of
        SOME m => SOME m
      | NONE =>
          (case k of
             KInt n => lookupExact (KInt64 (Int64.fromInt n))
           | KInt64 n =>
               (let val i = Int64.toInt n in lookupExact (KInt i) end
                handle General.Overflow => NONE)
           | _ => NONE)
    end

  (* ---- Unique Name Parsing & Case-Insensitive Resolution ---- *)

  datatype mun_seg = SegName of string | SegKey of string

  fun parseMunSegments (mun : string) : mun_seg list option =
    let
      val s = trimAscii mun
      val n = String.size s
      fun parseAt (i, acc) =
        if i >= n then SOME (List.rev acc)
        else
          let
            val (isKey, brStart) =
              if String.sub (s, i) = #"&" andalso i + 1 < n andalso String.sub (s, i + 1) = #"[" then
                (true, i + 1)
              else if String.sub (s, i) = #"[" then
                (false, i)
              else
                (false, ~1)
          in
            if brStart >= 0 then
              let
                val buf = CharBuf.new 16
                fun scanB j =
                  if j >= n then NONE
                  else
                    let val ch = String.sub (s, j)
                    in
                      if ch = #"]" then
                        if j + 1 < n andalso String.sub (s, j + 1) = #"]" then
                          (CharBuf.pushChar (buf, #"]"); scanB (j + 2))
                        else
                          let
                            val seg = if isKey then SegKey (CharBuf.toString buf) else SegName (CharBuf.toString buf)
                            val nextI = j + 1
                          in
                            if nextI >= n then SOME (List.rev (seg :: acc))
                            else if String.sub (s, nextI) = #"." then
                              if nextI + 1 >= n then NONE else parseAt (nextI + 1, seg :: acc)
                            else if String.sub (s, nextI) = #"&" then
                              if nextI + 1 >= n then NONE else parseAt (nextI, seg :: acc)
                            else NONE
                          end
                      else
                        (CharBuf.pushChar (buf, ch); scanB (j + 1))
                    end
              in
                scanB (brStart + 1)
              end
            else
              (* Unbracketed segment up to '.' *)
              let
                fun findDot j =
                  if j >= n then j
                  else if String.sub (s, j) = #"." then j
                  else findDot (j + 1)
                val dotJ = findDot i
                val part = trimAscii (String.substring (s, i, dotJ - i))
              in
                if part = "" then NONE
                else if dotJ >= n then SOME (List.rev (SegName part :: acc))
                else if dotJ + 1 >= n then NONE
                else parseAt (dotJ + 1, SegName part :: acc)
              end
          end
    in
      if n = 0 then NONE else parseAt (0, [])
    end

  fun resolveKeyStringClean (h : hierarchy, depthOpt : int option, ks : string) : member_info option =
    let
      val kl = lowerAscii ks
      fun tryReal () =
        case CubeUtil.parseStrictReal true ks of
          SOME r => memberByKey (h, depthOpt, KReal r)
        | NONE => NONE
      fun tryDate () =
        let val dOpt = SOME (CalendarFormat.fromIsoDate ks) handle CivilDate.CalendarError _ => NONE
        in
          case dOpt of
            SOME d =>
              (case memberByKey (h, depthOpt, KDate d) of
                 SOME m => SOME m
               | NONE => tryReal ())
          | NONE => tryReal ()
        end
    in
      case memberByKey (h, depthOpt, KString ks) of
        SOME m => SOME m
      | NONE =>
          (case CubeUtil.parseSignedInt ks of
             SOME n =>
               (case memberByKey (h, depthOpt, KInt n) of
                  SOME m => SOME m
                | NONE =>
                    (case memberByKey (h, depthOpt, KInt64 (Int64.fromInt n)) of
                       SOME m => SOME m
                     | NONE => tryDate ()))
           | NONE =>
               (case CubeUtil.parseSignedInt64 ks of
                  SOME n64 =>
                    (case memberByKey (h, depthOpt, KInt64 n64) of
                       SOME m => SOME m
                     | NONE => tryDate ())
                | NONE =>
                    if kl = "true" then memberByKey (h, depthOpt, KBool true)
                    else if kl = "false" then memberByKey (h, depthOpt, KBool false)
                    else tryDate ()))
    end

  fun memberByUniqueName (h : hierarchy, mun : string) : member_info option =
    let
      val c = #core h
      val dLower = lowerAscii (#dimName h)
      val hLower = lowerAscii (#hierName c)
      val allCapLower = lowerAscii (#allCaption c)

      fun findLevelDepth (lvlName : string) : int option =
        let
          val target = lowerAscii lvlName
          val vec = #levelsMeta c
          val n = Vector.length vec
          fun scan i =
            if i >= n then NONE
            else if lowerAscii (#name (Vector.sub (vec, i))) = target then SOME (#depth (Vector.sub (vec, i)))
            else scan (i + 1)
        in
          scan 0
        end

      fun matchNameAtDepth (depthOpt : int option, nm : string) : member_info option =
        let val nl = lowerAscii nm
        in
          if #hasAll c andalso (nl = "all" orelse nl = allCapLower)
             andalso (case depthOpt of NONE => true | SOME 0 => true | _ => false)
          then SOME (memberById (h, 0))
          else
            case StringMap.find (#nameIndex c, nl) of
              NONE => NONE
            | SOME ids =>
                (case depthOpt of
                   NONE =>
                     (case ids of
                        [mid] => SOME (memberById (h, mid))
                      | mid :: _ => SOME (memberById (h, mid))
                      | [] => NONE)
                 | SOME td =>
                     let
                       fun pick [] = NONE
                         | pick (mid :: rest) =
                             if Vector.sub (#depth c, mid) = td then SOME (memberById (h, mid))
                             else pick rest
                     in
                       pick ids
                     end)
        end

      fun matchSeg (depthOpt : int option, seg : mun_seg) : member_info option =
        case seg of
          SegKey ks => resolveKeyStringClean (h, depthOpt, ks)
        | SegName nm => matchNameAtDepth (depthOpt, nm)

      fun memberMatchesKeyStr (mid : member_id, ks : string) : bool =
        let
          val mk = Vector.sub (#memKey c, mid)
        in
          case mk of
            KString s => s = ks
          | KInt n =>
              (case CubeUtil.parseSignedInt ks of
                 SOME x => x = n
               | NONE => false)
          | KInt64 n =>
              (case CubeUtil.parseSignedInt64 ks of
                 SOME x => x = n
               | NONE => false)
          | KReal r =>
              (case CubeUtil.parseStrictReal true ks of
                 SOME x => (#compare OrdHash.realTotal) (x, r) = EQUAL
               | NONE => false)
          | KDate d =>
              (let val parsed = CalendarFormat.fromIsoDate ks
               in CivilDate.compare (parsed, d) = EQUAL end
               handle CivilDate.CalendarError _ => false)
          | KBool b =>
              let val kl = lowerAscii ks
              in (b andalso kl = "true") orelse (not b andalso kl = "false") end
        end

      fun walkPath (parentOpt : int option, segs : mun_seg list) : member_info option =
        case segs of
          [] => Option.map (fn pid => memberById (h, pid)) parentOpt
        | SegName nm :: rest =>
            let
              val nl = lowerAscii nm
              fun childMatch (lo, hi) =
                if lo >= hi then NONE
                else
                  let val cid = Vector.sub (#childIds c, lo)
                  in
                    if Vector.sub (#memNameLower c, cid) = nl then SOME cid
                    else childMatch (lo + 1, hi)
                  end
              val matchedOpt =
                case parentOpt of
                  NONE =>
                    if #hasAll c then
                      if nl = "all" orelse nl = allCapLower then SOME 0
                      else childMatch (Vector.sub (#childOffsets c, 0), Vector.sub (#childOffsets c, 1))
                    else if Vector.length (#levelOffsets c) > 1 then
                      let
                        val lo = Vector.sub (#levelOffsets c, 0)
                        val hi = Vector.sub (#levelOffsets c, 1)
                        fun scanRoot i =
                          if i >= hi then NONE
                          else
                            let val mid = Vector.sub (#levelMembers c, i)
                            in
                              if Vector.sub (#memNameLower c, mid) = nl then SOME mid
                              else scanRoot (i + 1)
                            end
                      in
                        scanRoot lo
                      end
                    else NONE
                | SOME pid =>
                    childMatch (Vector.sub (#childOffsets c, pid), Vector.sub (#childOffsets c, pid + 1))
            in
              case matchedOpt of
                NONE => NONE
              | SOME mid => walkPath (SOME mid, rest)
            end
        | SegKey ks :: rest =>
            let
              fun childKeyMatch (lo, hi) =
                if lo >= hi then NONE
                else
                  let val cid = Vector.sub (#childIds c, lo)
                  in
                    if memberMatchesKeyStr (cid, ks) then SOME cid
                    else childKeyMatch (lo + 1, hi)
                  end
              val matchedOpt =
                case parentOpt of
                  NONE =>
                    if #hasAll c then
                      childKeyMatch (Vector.sub (#childOffsets c, 0), Vector.sub (#childOffsets c, 1))
                    else if Vector.length (#levelOffsets c) > 1 then
                      let
                        val lo = Vector.sub (#levelOffsets c, 0)
                        val hi = Vector.sub (#levelOffsets c, 1)
                        fun scanRoot i =
                          if i >= hi then NONE
                          else
                            let val mid = Vector.sub (#levelMembers c, i)
                            in
                              if memberMatchesKeyStr (mid, ks) then SOME mid
                              else scanRoot (i + 1)
                            end
                      in
                        scanRoot lo
                      end
                    else NONE
                | SOME pid =>
                    childKeyMatch (Vector.sub (#childOffsets c, pid), Vector.sub (#childOffsets c, pid + 1))
            in
              case matchedOpt of
                NONE => NONE
              | SOME mid => walkPath (SOME mid, rest)
            end

      fun resolveTail (segs : mun_seg list) : member_info option =
        case segs of
          [] => NONE
        | [s] => matchSeg (NONE, s)
        | [SegName lvlOrParent, s] =>
            (case findLevelDepth lvlOrParent of
               SOME td =>
                 (case matchSeg (SOME td, s) of
                    SOME m => SOME m
                  | NONE => walkPath (NONE, segs))
             | NONE => walkPath (NONE, segs))
        | _ => walkPath (NONE, segs)
    in
      case parseMunSegments mun of
        NONE => NONE
      | SOME segs =>
          (case segs of
             [] => NONE
           | [s] => matchSeg (NONE, s)
           | SegName s1 :: rest =>
               let val s1l = lowerAscii s1
               in
                 if s1l = dLower then
                   (case rest of
                      SegName s2 :: rest2 =>
                        if lowerAscii s2 = hLower then
                          (case resolveTail rest2 of
                             SOME m => SOME m
                           | NONE =>
                               (* Also try treating s2 as level/parent if dimName = hierName *)
                               if dLower = hLower then resolveTail rest else NONE)
                        else
                          resolveTail rest
                    | _ => resolveTail rest)
                 else if s1l = hLower then
                   resolveTail rest
                 else
                   (* Check if s1 is a level name or ancestor path starting from root *)
                   resolveTail segs
               end
           | SegKey _ :: _ => NONE)
    end

  fun levelMembers (h : hierarchy, depth : int) : member_info vector =
    let
      val c = #core h
      val nLvls = Vector.length (#levelOffsets c) - 1
    in
      if depth < 0 orelse depth >= nLvls then Vector.fromList []
      else
        let
          val lo = Vector.sub (#levelOffsets c, depth)
          val hi = Vector.sub (#levelOffsets c, depth + 1)
        in
          Vector.tabulate (hi - lo, fn i => memberById (h, Vector.sub (#levelMembers c, lo + i)))
        end
    end

  fun allMembers (h : hierarchy) : member_info vector =
    Vector.tabulate (memberCount h, fn id => memberById (h, id))

  fun children (h : hierarchy, id : member_id) : member_id vector =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () = if id < 0 orelse id >= m then raise DimError ("Invalid member_id " ^ Int.toString id) else ()
      val lo = Vector.sub (#childOffsets c, id)
      val hi = Vector.sub (#childOffsets c, id + 1)
    in
      Vector.tabulate (hi - lo, fn i => Vector.sub (#childIds c, lo + i))
    end

  fun parent (h : hierarchy, id : member_id) : member_id option =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () = if id < 0 orelse id >= m then raise DimError ("Invalid member_id " ^ Int.toString id) else ()
      val p = Vector.sub (#parent c, id)
    in
      if p < 0 then NONE else SOME p
    end

  fun ancestors (h : hierarchy, id : member_id) : member_id list =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () = if id < 0 orelse id >= m then raise DimError ("Invalid member_id " ^ Int.toString id) else ()
      fun go (cur, acc) =
        let val p = Vector.sub (#parent c, cur)
        in
          if p < 0 then List.rev (cur :: acc)
          else go (p, cur :: acc)
        end
    in
      go (id, [])
    end

  fun descendants (h : hierarchy, id : member_id, targetDepthOpt : int option) : member_id vector =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () = if id < 0 orelse id >= m then raise DimError ("Invalid member_id " ^ Int.toString id) else ()
      val tIn = Vector.sub (#tin c, id)
      val tOut = Vector.sub (#tout c, id)
    in
      case targetDepthOpt of
        NONE =>
          if tOut <= tIn then Vector.fromList []
          else Vector.tabulate (tOut - tIn, fn i => tIn + 1 + i)
      | SOME td =>
          let
            val myD = Vector.sub (#depth c, id)
          in
            if td < myD then Vector.fromList []
            else if td = myD then Vector.fromList [id]
            else
              let
                val dyn = DynArray.new (8, 0)
                fun scan u =
                  if u > tOut then ()
                  else
                    (if Vector.sub (#depth c, u) = td then DynArray.push (dyn, u) else ();
                     scan (u + 1))
              in
                scan (tIn + 1);
                DynArray.toVector dyn
              end
          end
    end

  fun leaves (h : hierarchy, id : member_id) : (member_id * Rational.t) vector =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () = if id < 0 orelse id >= m then raise DimError ("Invalid member_id " ^ Int.toString id) else ()
    in
      if Vector.sub (#memIsLeaf c, id) then
        Vector.fromList [(id, Rational.one)]
      else
        let
          val tIn = Vector.sub (#tin c, id)
          val tOut = Vector.sub (#tout c, id)
          val allLeaves = #allLeafIds c
          val lo = BinarySearch.lowerBound Int.compare (allLeaves, tIn)
          val hi = BinarySearch.upperBound Int.compare (allLeaves, tOut)
          val zU = Vector.sub (#leafZeroCount c, id)
          val nzU = Vector.sub (#leafNzProd c, id)
        in
          Vector.tabulate (hi - lo, fn i =>
            let
              val lf = Vector.sub (allLeaves, lo + i)
              val zV = Vector.sub (#leafZeroCount c, lf)
              val w =
                if zV > zU then Rational.zero
                else Rational./ (Vector.sub (#leafNzProd c, lf), nzU)
            in
              (lf, w)
            end)
        end
    end

  fun siblings (h : hierarchy, id : member_id) : member_id vector =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () = if id < 0 orelse id >= m then raise DimError ("Invalid member_id " ^ Int.toString id) else ()
      val p = Vector.sub (#parent c, id)
    in
      if p >= 0 then children (h, p)
      else if #hasAll c then Vector.fromList [0]
      else if Vector.length (#levelOffsets c) <= 1 then Vector.fromList []
      else
        let
          val lo = Vector.sub (#levelOffsets c, 0)
          val hi = Vector.sub (#levelOffsets c, 1)
        in
          Vector.tabulate (hi - lo, fn i => Vector.sub (#levelMembers c, lo + i))
        end
    end

  fun lag (h : hierarchy, id : member_id, offset : int) : member_id option =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () = if id < 0 orelse id >= m then raise DimError ("Invalid member_id " ^ Int.toString id) else ()
      val lIdx = Vector.sub (#memLevelIdx c, id)
      val lo = Vector.sub (#levelOffsets c, lIdx)
      val hi = Vector.sub (#levelOffsets c, lIdx + 1)
      val len = hi - lo
      val pos = Vector.sub (#memLevelPos c, id)
    in
      if len <= 0 orelse offset > pos orelse offset < pos - (len - 1) then NONE
      else SOME (Vector.sub (#levelMembers c, lo + (pos - offset)))
    end

  fun parallelPeriod (h : hierarchy, ancestorDepth : int, lagOffset : int, id : member_id) : member_id option =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () = if id < 0 orelse id >= m then raise DimError ("Invalid member_id " ^ Int.toString id) else ()
      val idDepth = Vector.sub (#depth c, id)
    in
      if ancestorDepth < 0 orelse ancestorDepth > idDepth then NONE
      else
        let
          fun findChildIndex (p : int, ch : int) : int =
            let
              val lo = Vector.sub (#childOffsets c, p)
              val hi = Vector.sub (#childOffsets c, p + 1)
              fun scan k =
                if k >= hi then ~1
                else if Vector.sub (#childIds c, k) = ch then k - lo
                else scan (k + 1)
            in
              scan lo
            end

          fun collectPath (cur : int, acc : int list) : (int * int list) option =
            let val curD = Vector.sub (#depth c, cur)
            in
              if curD = ancestorDepth then SOME (cur, acc)
              else
                let val p = Vector.sub (#parent c, cur)
                in
                  if p < 0 then NONE
                  else collectPath (p, findChildIndex (p, cur) :: acc)
                end
            end

          fun walkDown (cur : int, []) : member_id option = SOME cur
            | walkDown (cur : int, idx :: rest) =
                let
                  val lo = Vector.sub (#childOffsets c, cur)
                  val hi = Vector.sub (#childOffsets c, cur + 1)
                in
                  if idx < 0 orelse lo + idx >= hi then NONE
                  else walkDown (Vector.sub (#childIds c, lo + idx), rest)
                end
        in
          case collectPath (id, []) of
            NONE => NONE
          | SOME (anc, path) =>
              (case lag (h, anc, lagOffset) of
                 NONE => NONE
               | SOME anc' => walkDown (anc', path))
        end
    end

  fun periodsToDate (h : hierarchy, ancestorDepth : int, id : member_id) : member_id vector =
    let
      val c = #core h
      val m = Vector.length (#parent c)
      val () = if id < 0 orelse id >= m then raise DimError ("Invalid member_id " ^ Int.toString id) else ()
      val idDepth = Vector.sub (#depth c, id)
    in
      if ancestorDepth < 0 orelse ancestorDepth > idDepth then Vector.fromList []
      else
        let
          fun findAnc cur =
            if Vector.sub (#depth c, cur) = ancestorDepth then SOME cur
            else
              let val p = Vector.sub (#parent c, cur)
              in if p < 0 then NONE else findAnc p end
        in
          case findAnc id of
            NONE => Vector.fromList []
          | SOME anc =>
              let
                val lIdx = Vector.sub (#memLevelIdx c, id)
                val lo = Vector.sub (#levelOffsets c, lIdx)
                val hi = Vector.sub (#levelOffsets c, lIdx + 1)
                val lvlMems = #levelMembers c
                val ancTin = Vector.sub (#tin c, anc)
                (* Members in lvlMems[lo..hi) are sorted by member_id = tin *)
                val startIdx =
                  BinarySearch.partitionPoint
                    (fn i => Vector.sub (lvlMems, i) < ancTin) (lo, hi)
                val endPos = lo + Vector.sub (#memLevelPos c, id)
              in
                if endPos < startIdx then Vector.fromList []
                else Vector.tabulate (endPos - startIdx + 1, fn i => Vector.sub (lvlMems, startIdx + i))
              end
        end
    end

  (* ---- Intra-Dimension Auto-Exists ---- *)

  fun intersectNonEmptyTwo (a : int vector, b : int vector) : bool =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun twoPtr (i, j) =
        if i >= na orelse j >= nb then false
        else
          let
            val xa = Vector.sub (a, i)
            val xb = Vector.sub (b, j)
          in
            if xa = xb then true
            else if xa < xb then twoPtr (i + 1, j)
            else twoPtr (i, j + 1)
          end
      fun binProbe (i, small, big) =
        if i >= Vector.length small then false
        else
          case BinarySearch.find Int.compare (big, Vector.sub (small, i)) of
            SOME _ => true
          | NONE => binProbe (i + 1, small, big)
    in
      if na = 0 orelse nb = 0 then false
      else if na * 8 < nb then binProbe (0, a, b)
      else if nb * 8 < na then binProbe (0, b, a)
      else twoPtr (0, 0)
    end

  fun intersectMany (sets : int vector list) : bool =
    let
      val sorted = ListSort.sort (fn (v1, v2) => Int.compare (Vector.length v1, Vector.length v2)) sets
    in
      case sorted of
        [] => true
      | [s] => Vector.length s > 0
      | [s1, s2] => intersectNonEmptyTwo (s1, s2)
      | s1 :: rest =>
          if Vector.length s1 = 0 then false
          else
            let
              fun filterVec (cand : int vector, target : int vector) : int vector =
                let
                  val nc = Vector.length cand
                  val nt = Vector.length target
                  val out = DynArray.new (Int.min (nc, nt), 0)
                  fun twoPtr (i, j) =
                    if i >= nc orelse j >= nt then ()
                    else
                      let
                        val xc = Vector.sub (cand, i)
                        val xt = Vector.sub (target, j)
                      in
                        if xc = xt then (DynArray.push (out, xc); twoPtr (i + 1, j + 1))
                        else if xc < xt then twoPtr (i + 1, j)
                        else twoPtr (i, j + 1)
                      end
                in
                  twoPtr (0, 0);
                  DynArray.toVector out
                end
              fun loop (cur, []) = Vector.length cur > 0
                | loop (cur, s :: ss) =
                    if Vector.length cur = 0 then false
                    else loop (filterVec (cur, s), ss)
            in
              loop (s1, rest)
            end
    end

  fun autoExistsValid (d : dimension, pairs : (string * member_id) list) : bool =
    if List.null pairs then true
    else if not (#hasAutoExists d) then
      List.all (fn (hn, mid) =>
        case findHierarchy (d, hn) of
          NONE => false
        | SOME h => mid >= 0 andalso mid < memberCount h) pairs
    else
      let
        fun resolveSets ([], acc) = SOME (List.rev acc)
          | resolveSets ((hn, mid) :: rest, acc) =
              let val hKey = lowerAscii hn
              in
                case StringMap.find (#autoExistsIdx d, hKey) of
                  NONE => NONE
                | SOME mVec =>
                    if mid < 0 orelse mid >= Vector.length mVec then NONE
                    else resolveSets (rest, Vector.sub (mVec, mid) :: acc)
              end
      in
        case resolveSets (pairs, []) of
          NONE => false
        | SOME [ _ ] => true
        | SOME sets => intersectMany sets
      end
end
