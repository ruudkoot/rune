(* Direct WAM-lite to Rune `Mid.program` lowering (wam_to_mid_sig.sml).

   Implements: WAM_TO_MID *)
structure WamToMid : WAM_TO_MID =
struct
  structure M = Mid
  structure B = MidBuilder

  exception LowerError of string

  type term_types = {
    attrEntryStamp : int,
    bindingStamp : int,
    termStamp : int,
    attrEntryTy : Ty.ty,
    bindingTy : Ty.ty,
    termTy : Ty.ty
  }

  datatype builtin_conv =
      ConvTermToTerm
    | ConvTermToBool
    | ConvTermToUnit
    | ConvUnitToTerm
    | ConvUnitToUnit

  type builtin_binding = {
    builtin : string,
    symbol : string,
    conv : builtin_conv
  }

  datatype entry_mode =
      EntryNone
    | EntryLibrary
    | EntryInit
    | EntryFirst of Wam.pi
    | EntryAll of Wam.pi * int option

  type meta_alias = {
    aliasMod : string,
    aliasName : string,
    arity : int,
    tgtMod : string,
    tgtName : string,
    exported : bool
  }

  type unit_meta = {
    initRuntime : bool,
    bootIso : bool,
    autoExt : bool,
    exportedPis : Wam.pi list,
    aliases : meta_alias list,
    synthesizeMetaCall : bool
  }

  val emptyUnitMeta : unit_meta = {
    initRuntime = true,
    bootIso = false,
    autoExt = false,
    exportedPis = [],
    aliases = [],
    synthesizeMetaCall = false
  }

  type config_spec = {
    swiMode : bool,
    quintusMode : bool,
    unknownFail : bool,
    occursCheck : PlTerm.occurs_check,
    entryModule : string,
    extensions : string list
  }

  type imported_proc = {
    pi : Wam.pi,
    cpsKey : Link.key,
    directKey : Link.key option,
    det : Wam.det
  }

  type exported_proc = {
    pi : Wam.pi,
    cpsKey : Link.key,
    directKey : Link.key option,
    det : Wam.det
  }

  type options = {
    standalone : bool,
    support : SupportAbi.layer option,
    builtins : builtin_binding list,
    importedProcs : imported_proc list,
    occursCheck : PlTerm.occurs_check,
    swiMode : bool,
    entry : entry_mode,
    reportOutcome : bool,
    wakeupHook : Wam.pi option
  }

  val defaultOptions : options = {
    standalone = true,
    support = NONE,
    builtins = [],
    importedProcs = [],
    occursCheck = PlTerm.OccursFalse,
    swiMode = false,
    entry = EntryInit,
    reportOutcome = false,
    wakeupHook = NONE
  }

  type lowered = {
    mid : Mid.program,
    imports : (int * Link.key * Mid.scheme * bool) list,
    exports : (int * string) list,
    procExports : {pi : Wam.pi, cpsName : string, directName : string option, det : Wam.det} list,
    termTypes : term_types
  }

  type unit_options = {
    identity : string,
    lower : options
  }

  (* ---- Built-in Mid types and PlTerm alphabetical constructor tags ---- *)

  val realTy : Ty.ty = B.realTy
  val intinfTy : Ty.ty = B.intinfTy
  fun arrayTy (t : Ty.ty) : Ty.ty = B.arrayTy t
  fun vectorTy (t : Ty.ty) : Ty.ty = B.vectorTy t

  val fkTy : Ty.ty = Ty.arrow (Ty.unit, Ty.unit)
  val skTy : Ty.ty = Ty.arrow (fkTy, Ty.unit)

  (* Alphabetical constructor tags matching PlTerm exactly *)
  val tagAttrEntry = 0
  val tagAttrNil = 1

  val tagBound = 0
  val tagUnbound = 1

  val tagAtom = 0
  val tagBlob = 1
  val tagDict = 2
  val tagFix = 3
  val tagFloat = 4
  val tagInt = 5
  val tagList = 6
  val tagRat = 7
  val tagStr = 8
  val tagStr1 = 9
  val tagStr2 = 10
  val tagStr3 = 11
  val tagString = 12
  val tagVar = 13

  val maxDirectArity = 60

  fun registerTermTypes () : term_types =
    let
      val attrTc = Types.freshTycon ("attr_entry", 0, false)
      val bindTc = Types.freshTycon ("binding", 0, false)
      val termTc = Types.freshTycon ("term", 0, false)
      val attrS = #stamp attrTc
      val bindS = #stamp bindTc
      val termS = #stamp termTc
      val attrTy = Ty.con (attrS, "attr_entry", [])
      val bindTy = Ty.con (bindS, "binding", [])
      val termTy = Ty.con (termS, "term", [])
      val () =
        Ty.bindDatatypeDirect (attrS, {
          params = [],
          cons = [
            (tagAttrEntry, "AttrEntry", SOME (Ty.tuple [Ty.int, termTy, attrTy])),
            (tagAttrNil, "AttrNil", NONE)
          ]
        })
      val () =
        Ty.bindDatatypeDirect (bindS, {
          params = [],
          cons = [
            (tagBound, "Bound", SOME termTy),
            (tagUnbound, "Unbound", SOME (Ty.tuple [Ty.int, Ty.int, attrTy]))
          ]
        })
      val () =
        Ty.bindDatatypeDirect (termS, {
          params = [],
          cons = [
            (tagAtom, "Atom", SOME Ty.int),
            (tagBlob, "Blob", SOME (Ty.tuple [Ty.int, Ty.int])),
            (tagDict, "Dict", SOME (Ty.tuple [termTy, Ty.refTy (vectorTy (Ty.tuple [Ty.int, termTy]))])),
            (tagFix, "Fix", SOME Ty.int),
            (tagFloat, "Float", SOME realTy),
            (tagInt, "Int", SOME intinfTy),
            (tagList, "List", SOME (Ty.tuple [termTy, termTy])),
            (tagRat, "Rat", SOME (Ty.tuple [intinfTy, intinfTy])),
            (tagStr, "Str", SOME (Ty.tuple [Ty.int, vectorTy termTy])),
            (tagStr1, "Str1", SOME (Ty.tuple [Ty.int, termTy])),
            (tagStr2, "Str2", SOME (Ty.tuple [Ty.int, termTy, termTy])),
            (tagStr3, "Str3", SOME (Ty.tuple [Ty.int, termTy, termTy, termTy])),
            (tagString, "String", SOME Ty.string),
            (tagVar, "Var", SOME (Ty.refTy bindTy))
          ]
        })
    in
      {attrEntryStamp = attrS,
       bindingStamp = bindS,
       termStamp = termS,
       attrEntryTy = attrTy,
       bindingTy = bindTy,
       termTy = termTy}
    end

  type ctrl_types = {
    delimTy : Ty.ty,
    catcherTy : Ty.ty,
    promptTy : Ty.ty,
    contTy : Ty.ty,
    cutTy : Ty.ty,
    wakeupTy : Ty.ty,
    ftrailTy : Ty.ty
  }

  fun registerCtrlTypes (tt : term_types) : ctrl_types =
    let
      val termTy = #termTy tt
      val bindTy = #bindingTy tt
      val attrTy = #attrEntryTy tt
      val delimTy = Ty.tuple [Ty.int, skTy]
      val catcherTc = Types.freshTycon ("pl_catcher", 0, false)
      val promptTc = Types.freshTycon ("pl_prompt", 0, false)
      val contTc = Types.freshTycon ("pl_cont", 0, false)
      val cutTc = Types.freshTycon ("pl_cut", 0, false)
      val catcherTy = Ty.con (#stamp catcherTc, "pl_catcher", [])
      val promptTy = Ty.con (#stamp promptTc, "pl_prompt", [])
      val contTy = Ty.con (#stamp contTc, "pl_cont", [])
      val cutTy = Ty.con (#stamp cutTc, "pl_cut", [])
      val ftrailTy = vectorTy (Ty.tuple [Ty.refTy bindTy, bindTy])
      val wakeupTy = Ty.tuple [Ty.refTy bindTy, attrTy, termTy]
      val () =
        Ty.bindDatatypeDirect (#stamp catcherTc, {
          params = [],
          cons = [(0, "PlCatcher",
                   SOME (Ty.tuple [Ty.int, Ty.int, Ty.int, Ty.int,
                                   Ty.list catcherTy, Ty.list promptTy, Ty.list delimTy,
                                   fkTy, Ty.bool,
                                   Ty.arrow (Ty.tuple [termTy, fkTy, Ty.bool], Ty.unit)]))]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp promptTc, {
          params = [],
          cons = [(0, "PlPrompt",
                   SOME (Ty.tuple [Ty.int, Ty.int, Ty.list catcherTy, skTy,
                                   Ty.arrow (Ty.tuple [termTy, termTy, fkTy], Ty.unit)]))]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp contTc, {
          params = [],
          cons = [(0, "PlCont",
                   SOME (Ty.tuple [Ty.int, skTy, Ty.int, Ty.list delimTy, Ty.list catcherTy]))]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp cutTc, {
          params = [],
          cons = [(0, "PlCut", SOME (Ty.tuple [fkTy, Ty.int, Ty.int]))]
        })
    in
      {delimTy = delimTy,
       catcherTy = catcherTy,
       promptTy = promptTy,
       contTy = contTy,
       cutTy = cutTy,
       wakeupTy = wakeupTy,
       ftrailTy = ftrailTy}
    end

  val exportNumber = B.exportNumber

  (* ---- Small Mid AST builder combinators (delegated to MidBuilder) ---- *)

  val fresh = B.fresh
  val aVar = B.aVar
  val aGlob = B.aGlob
  val cInt = B.cInt
  val cIntInf = B.cIntInf
  val cBool = B.cBool
  val cStr = B.cStr
  val cNil = B.cNil
  val let1 = B.let1
  val letU = B.letU
  val prim1 = B.prim1
  val prim2 = B.prim2
  val prim3 = B.prim3
  val appG = B.appG
  val app1 = B.app1
  val mkConN = B.mkConN
  val deconN = B.deconN
  val mkCons = B.mkCons
  val mkFun1 = B.mkFun1
  val mkJoin = B.mkJoin
  val emitIntInf = B.emitIntInf
  val emitReal = B.emitReal
  val emitVector = B.emitVector

  fun decon2 (tag, dtTy, elemTys, scrut, k) =
    deconN (tag, dtTy, elemTys, scrut, fn [a, b] => k (a, b) | _ => raise LowerError "decon2")
  fun decon3 (tag, dtTy, elemTys, scrut, k) =
    deconN (tag, dtTy, elemTys, scrut, fn [a, b, c] => k (a, b, c) | _ => raise LowerError "decon3")
  fun decon4 (tag, dtTy, elemTys, scrut, k) =
    deconN (tag, dtTy, elemTys, scrut, fn [a, b, c, d] => k (a, b, c, d) | _ => raise LowerError "decon4")
  fun decon5 (tag, dtTy, elemTys, scrut, k) =
    deconN (tag, dtTy, elemTys, scrut, fn [a, b, c, d, e] => k (a, b, c, d, e) | _ => raise LowerError "decon5")
  fun decon10 (tag, dtTy, elemTys, scrut, k) =
    deconN (tag, dtTy, elemTys, scrut, fn [a, b, c, d, e, f, g, h, i, j] => k (a, b, c, d, e, f, g, h, i, j) | _ => raise LowerError "decon10")

  fun mkJoin0 (paramTys, mkBody, k) =
    mkJoin (paramTys, fn [] => mkBody () | _ => raise LowerError "mkJoin0", k)
  fun mkJoin1 (paramTys, mkBody, k) =
    mkJoin (paramTys, fn [a] => mkBody a | _ => raise LowerError "mkJoin1", k)
  fun mkJoin2 (paramTys, mkBody, k) =
    mkJoin (paramTys, fn [a, b] => mkBody (a, b) | _ => raise LowerError "mkJoin2", k)
  fun mkJoin3 (paramTys, mkBody, k) =
    mkJoin (paramTys, fn [a, b, c] => mkBody (a, b, c) | _ => raise LowerError "mkJoin3", k)

  (* ---- Static helpers on Wam.program ---- *)

  fun findAtomId (atoms : string vector, name : string, fallback : int) : int =
    let
      val n = Vector.length atoms
      fun go i =
        if i >= n then fallback
        else if Vector.sub (atoms, i) = name then i
        else go (i + 1)
    in
      go 0
    end

  fun findFunctorId (functors : (int * int) vector, aid : int, arity : int) : int option =
    let
      val n = Vector.length functors
      fun go i =
        if i >= n then NONE
        else
          let val (a, ar) = Vector.sub (functors, i)
          in if a = aid andalso ar = arity then SOME i else go (i + 1) end
    in
      go 0
    end

  fun dedupSortedAsc (xs : (int * 'a) list) : (int * 'a) list =
    case xs of
      [] => []
    | (k, v) :: rest =>
        let
          fun go (_, [], acc) = List.rev acc
            | go (prevK, (p as (k', _)) :: ps, acc) =
                if k' = prevK then go (prevK, ps, acc)
                else go (k', ps, p :: acc)
        in
          go (k, rest, [(k, v)])
        end

  fun sortDictEntries (kvs : (int * Wam.reg) list) : (int * Wam.reg) list =
    let
      val revSorted =
        ListSort.sort (fn ((k1, _), (k2, _)) => Int.compare (k1, k2)) (List.rev kvs)
    in
      dedupSortedAsc revSorted
    end

  (* Deduplicate and sort `(int * 'a)` list by ascending key, keeping first occurrence. *)
  fun sortIntEntries (xs : (int * 'a) list) : (int * 'a) list =
    let
      val sorted = ListSort.sort (fn ((k1, _), (k2, _)) => Int.compare (k1, k2)) xs
    in
      dedupSortedAsc sorted
    end

  (* Emit an integer switch using dense `Mid.Case` (`SwitchInt`), small linear
     tests, or binary halving on sparse tables (`D22`). *)
  fun emitIntSwitch (v : M.atom, entries : (int * (unit -> M.exp)) list, defaultExp : unit -> M.exp) : M.exp =
    let
      val sorted = sortIntEntries entries
      fun isDense (xs : (int * (unit -> M.exp)) list) : bool =
        case xs of
          [] => false
        | (lo, _) :: _ =>
            let
              val n = List.length xs
              val (hi, _) = List.last xs
              val span = IntInf.- (IntInf.fromInt hi, IntInf.fromInt lo)
            in
              n >= 3
              andalso IntInf.< (span, IntInf.fromInt (4 * n + 8))
              andalso IntInf.< (span, IntInf.fromInt 1000000)
              andalso lo >= ~1073741824 andalso hi <= 1073741823
            end
      fun linear [] = defaultExp ()
        | linear ((k, th) :: rest) =
            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, v, cInt k), fn eq =>
              M.If (eq, th (), linear rest))
      fun go xs =
        let val n = List.length xs
        in
          if n = 0 then defaultExp ()
          else if isDense xs then
            M.Case (v, List.map (fn (k, th) => (k, th ())) xs, SOME (defaultExp ()))
          else if n <= 4 then
            linear xs
          else
            let
              val h = n div 2
              val left = List.take (xs, h)
              val right = List.drop (xs, h)
              val (midK, _) = List.hd right
            in
              let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, v, cInt midK), fn lt =>
                M.If (lt, go left, go right))
            end
        end
    in
      go sorted
    end

  (* ---- Runtime state & helper globals table ---- *)

  type pl_support_syms = {
    rtInit : int,
    rtSetAtoms : int,
    rtSetFunctors : int,
    rtInternAtom : int,
    rtAtomName : int,
    rtInternFunctor : int,
    rtFreshVar : int,
    rtUnify : int,
    rtUnifyOc : int,
    rtCopyTerm : int,
    rtTermEq : int,
    rtTermCompare : int,
    rtTrailMark : int,
    rtTrailUndo : int,
    rtCpGen : int,
    rtBumpCpGen : int,
    rtTidyTrail : int,
    rtSolverMark : int,
    rtSolverRestore : int,
    rtPromptPush : int,
    rtPromptPop : int,
    rtPromptDepth : int,
    rtTrailSlice : int,
    rtTrailReplay : int,
    rtHasWakeups : int,
    rtTakeWakeups : int,
    rtClearWakeups : int,
    rtBuiltinVec : int,
    rtLastResult : int,
    rtWriteString : int,
    rtConfigure : int,
    rtModeFlags : int,
    rtEntryModule : int,
    rtUnknownIsFail : int,
    rtFunctorAtom : int,
    rtFunctorArity : int,
    rtRaiseUncaught : int,
    rtRaiseDirectFail : int,
    rtRaiseDirectSucceeded : int,
    rtExnKind : int,
    rtUncaughtBall : int,
    rtEscapeCdd : int,
    rtEscapeInvoke : int,
    rtEscapeBall : int,
    rtSaveCtrl : int,
    rtDirectDepth : int,
    rtSetDirectDepth : int,
    rtAllocCut : int,
    rtSetCutMeta : int,
    rtCutCount : int,
    rtCutFk : int,
    rtCutMark : int,
    rtCutGen : int,
    rtCatchCpsPush : int,
    rtCatchSetInvoke : int,
    rtCatchRemove : int,
    rtCatchSaveAndRemove : int,
    rtCatchHFk : int,
    rtCatchReanc : int,
    rtThrow : int,
    rtResetBegin : int,
    rtResetSetShift : int,
    rtResetEnd : int,
    rtResetRestoreFn : int,
    rtResetFail : int,
    rtShiftBegin : int,
    rtShiftCommit : int,
    rtShiftFinish : int,
    rtShiftCont : int,
    rtShiftFk : int,
    rtContValid : int,
    rtContSlice : int,
    rtContBegin : int,
    rtContRestoreFn : int,
    rtContSetSk : int,
    rtContCommit : int,
    rtRegisterPredMeta : int,
    rtRegisterPredFn : int,
    rtRegisterAlias : int,
    rtFindPred : int,
    rtFoundPred : int,
    rtMetaSetSk : int,
    rtMetaGetSk : int,
    rtMetaSetFk : int,
    rtMetaGetFk : int,
    rtBuiltinMeta : int,
    rtIsDynamicPred : int,
    rtFindCallDynamic : int,
    rtSetWakeupHook : int,
    rtHasWakeupHook : int,
    rtWakeupSetSk : int,
    rtWakeupGetSk : int,
    rtWakeupSetFk : int,
    rtWakeupGetFk : int,
    rtWakeupCall : int
  }

  type rt = {
    tt : term_types,
    ct : ctrl_types,
    useRemap : bool,
    initRuntime : bool,
    (* Well-known atom ids for this program *)
    idNil : int,
    idCons : int,
    idTrue : int,
    idFail : int,
    idFalse : int,
    idError : int,
    idRepError : int,
    idTerm : int,
    idUnify : int,
    idExistError : int,
    idReset : int,
    idShift : int,
    fidError2 : int,
    fidRep1 : int,
    fidExist2 : int,
    standaloneAtoms : string list,
    standaloneFunctors : (int * int) list,
    consFid : int option,
    (* Global value stamps *)
    gAttrNil : int,
    gDummyBind : int,
    gDummyRef : int,
    gNilAtom : int,
    gTrueAtom : int,
    gFalseAtom : int,
    gEmptyTermVec : int,
    gTrailRefs : int,
    gTrailOld : int,
    gTrailTop : int,
    gCpGen : int,
    gNextVid : int,
    gPromptDepth : int,
    gOccursCheck : int,
    gWakeups : int,
    gCatchers : int,
    gPrompts : int,
    gDelims : int,
    gNextId : int,
    gDirectDepth : int,
    gDummyCut : int,
    gCuts : int,
    gCutCount : int,
    gDummyCont : int,
    gConts : int,
    gContCount : int,
    gDummySlice : int,
    gSlices : int,
    gSliceCount : int,
    gAtomNames : int,
    gAtomMap : int,
    gFunctorAtoms : int,
    gFunctorArities : int,
    gFunctorSpecs : int,
    gFunctorMap : int,
    gExnUncaught : int,
    gExnDirectEscape : int,
    gExnDirectFail : int,
    gExnDirectSucceeded : int,
    gExnFirstFound : int,
    gExnDone : int,
    (* Runtime helper function stamps *)
    fDeref : int,
    fFreshVar : int,
    fCpGen : int,
    fBumpCpGen : int,
    fAllocId : int,
    fGrowTrail : int,
    fPushTrail : int,
    fBind : int,
    fTrailMark : int,
    fTrailUndo : int,
    fTidyLoop : int,
    fTidyTrail : int,
    fSolverMark : int,
    fSolverRestore : int,
    fTrailSlice : int,
    fTrailReplay : int,
    fAllocSlice : int,
    fLookupSlice : int,
    fCaptureSlice : int,
    fReplaySlice : int,
    fFloatEq : int,
    fOccursIn : int,
    fUnifySeen : int,
    fUnifyGo : int,
    fUnifyVec : int,
    fUnifyDict : int,
    fUnify : int,
    fUnifyOccurs : int,
    fTermEqGo : int,
    fTermEqVec : int,
    fTermEqDict : int,
    fTermEq : int,
    fAtomName : int,
    fTermRank : int,
    fTermCompareGo : int,
    fTermCompareVec : int,
    fTermCompare : int,
    fCopyLookupVar : int,
    fCopyGo : int,
    fCopyTerm : int,
    fGroundGo : int,
    fGround : int,
    fAcyclicGo : int,
    fAcyclic : int,
    fPutAttr : int,
    fGetAttr : int,
    fDelAttr : int,
    fAllocCut : int,
    fLookupCut : int,
    fAllocCont : int,
    fLookupCont : int,
    fListLenPrompts : int,
    fSyncPromptDepth : int,
    fRemoveCatcher : int,
    fSplitCatchers : int,
    fPopDelim : int,
    fAppendDelims : int,
    fAppendCatchers : int,
    fReanchorCatchers : int,
    fHasWakeups : int,
    fClearWakeups : int,
    fRevWakeups : int,
    fFlushWakeups : int,
    fDoThrow : int,
    fMakeSimpleError : int,
    fMakeOccursError : int,
    fMakeShiftError : int,
    fPrintIntInf : int,
    fPrintTerm : int,
    fEvalArith : int,
    fNoopFk : int
  }

  fun allocRt (tt : term_types, ct : ctrl_types, prog : Wam.program, useRemap : bool, initRuntime : bool) : rt =
    let
      val atoms = #atoms prog
      val functors = #functors prog
      val idNil = findAtomId (atoms, "[]", PlTerm.atomNil)
      val idCons = findAtomId (atoms, ".", PlTerm.atomCons)
      val idTrue = findAtomId (atoms, "true", PlTerm.atomTrue)
      val idFail = findAtomId (atoms, "fail", PlTerm.atomFail)
      val idFalse = findAtomId (atoms, "false", PlTerm.atomFalse)
      val consFid = findFunctorId (functors, idCons, 2)
      (* Ensure ISO error atoms and functors have valid indices for standalone mode *)
      val atomMapRef = ref StringMap.empty
      val atomNextRef = ref 0
      val stAtomsRevRef = ref ([] : string list)
      val () =
        Vector.app
          (fn s =>
             let val i = !atomNextRef in
               atomNextRef := i + 1;
               stAtomsRevRef := s :: !stAtomsRevRef;
               if StringMap.member (!atomMapRef, s) then ()
               else atomMapRef := StringMap.insert (!atomMapRef, s, i)
             end)
          atoms
      fun internStAtom (name : string) : int =
        case StringMap.find (!atomMapRef, name) of
          SOME i => i
        | NONE =>
            let val idx = !atomNextRef in
              atomNextRef := idx + 1;
              stAtomsRevRef := name :: !stAtomsRevRef;
              atomMapRef := StringMap.insert (!atomMapRef, name, idx);
              idx
            end
      fun functorKey (aid : int, ar : int) : string =
        Int.toString aid ^ ":" ^ Int.toString ar
      val functorMapRef = ref StringMap.empty
      val functorNextRef = ref 0
      val stFunctorsRevRef = ref ([] : (int * int) list)
      val () =
        Vector.app
          (fn (a, r) =>
             let
               val i = !functorNextRef
               val k = functorKey (a, r)
             in
               functorNextRef := i + 1;
               stFunctorsRevRef := (a, r) :: !stFunctorsRevRef;
               if StringMap.member (!functorMapRef, k) then ()
               else functorMapRef := StringMap.insert (!functorMapRef, k, i)
             end)
          functors
      fun internStFunctor (aid : int, ar : int) : int =
        let val k = functorKey (aid, ar) in
          case StringMap.find (!functorMapRef, k) of
            SOME i => i
          | NONE =>
              let val idx = !functorNextRef in
                functorNextRef := idx + 1;
                stFunctorsRevRef := (aid, ar) :: !stFunctorsRevRef;
                functorMapRef := StringMap.insert (!functorMapRef, k, idx);
                idx
              end
        end
      val idError = internStAtom "error"
      val idRepError = internStAtom "representation_error"
      val idTerm = internStAtom "term"
      val idUnify = internStAtom "unify"
      val idExistError = internStAtom "existence_error"
      val idReset = internStAtom "reset"
      val idShift = internStAtom "shift"
      val fidError2 = internStFunctor (idError, 2)
      val fidRep1 = internStFunctor (idRepError, 1)
      val fidExist2 = internStFunctor (idExistError, 2)
    in
      {tt = tt, ct = ct,
       useRemap = useRemap, initRuntime = initRuntime,
       idNil = idNil, idCons = idCons, idTrue = idTrue,
       idFail = idFail, idFalse = idFalse, idError = idError,
       idRepError = idRepError, idTerm = idTerm, idUnify = idUnify,
       idExistError = idExistError, idReset = idReset, idShift = idShift,
       fidError2 = fidError2, fidRep1 = fidRep1, fidExist2 = fidExist2,
       standaloneAtoms = List.rev (!stAtomsRevRef),
       standaloneFunctors = List.rev (!stFunctorsRevRef),
       consFid = consFid,
       gAttrNil = fresh (), gDummyBind = fresh (), gDummyRef = fresh (),
       gNilAtom = fresh (), gTrueAtom = fresh (), gFalseAtom = fresh (),
       gEmptyTermVec = fresh (),
       gTrailRefs = fresh (), gTrailOld = fresh (), gTrailTop = fresh (),
       gCpGen = fresh (), gNextVid = fresh (), gPromptDepth = fresh (),
       gOccursCheck = fresh (), gWakeups = fresh (),
       gCatchers = fresh (), gPrompts = fresh (), gDelims = fresh (),
       gNextId = fresh (), gDirectDepth = fresh (),
       gDummyCut = fresh (), gCuts = fresh (), gCutCount = fresh (),
       gDummyCont = fresh (), gConts = fresh (), gContCount = fresh (),
       gDummySlice = fresh (), gSlices = fresh (), gSliceCount = fresh (),
       gAtomNames = fresh (), gAtomMap = fresh (),
       gFunctorAtoms = fresh (), gFunctorArities = fresh (),
       gFunctorSpecs = fresh (), gFunctorMap = fresh (),
       gExnUncaught = fresh (), gExnDirectEscape = fresh (),
       gExnDirectFail = fresh (), gExnDirectSucceeded = fresh (),
       gExnFirstFound = fresh (), gExnDone = fresh (),
       fDeref = fresh (), fFreshVar = fresh (), fCpGen = fresh (), fBumpCpGen = fresh (), fAllocId = fresh (),
       fGrowTrail = fresh (), fPushTrail = fresh (), fBind = fresh (),
       fTrailMark = fresh (), fTrailUndo = fresh (), fTidyLoop = fresh (), fTidyTrail = fresh (),
       fSolverMark = fresh (), fSolverRestore = fresh (),
       fTrailSlice = fresh (), fTrailReplay = fresh (),
       fAllocSlice = fresh (), fLookupSlice = fresh (),
       fCaptureSlice = fresh (), fReplaySlice = fresh (),
       fFloatEq = fresh (), fOccursIn = fresh (),
       fUnifySeen = fresh (), fUnifyGo = fresh (), fUnifyVec = fresh (), fUnifyDict = fresh (),
       fUnify = fresh (), fUnifyOccurs = fresh (),
       fTermEqGo = fresh (), fTermEqVec = fresh (), fTermEqDict = fresh (), fTermEq = fresh (),
       fAtomName = fresh (), fTermRank = fresh (),
       fTermCompareGo = fresh (), fTermCompareVec = fresh (), fTermCompare = fresh (),
       fCopyLookupVar = fresh (), fCopyGo = fresh (), fCopyTerm = fresh (),
       fGroundGo = fresh (), fGround = fresh (),
       fAcyclicGo = fresh (), fAcyclic = fresh (),
       fPutAttr = fresh (), fGetAttr = fresh (), fDelAttr = fresh (),
       fAllocCut = fresh (), fLookupCut = fresh (),
       fAllocCont = fresh (), fLookupCont = fresh (),
       fListLenPrompts = fresh (), fSyncPromptDepth = fresh (),
       fRemoveCatcher = fresh (), fSplitCatchers = fresh (),
       fPopDelim = fresh (), fAppendDelims = fresh (), fAppendCatchers = fresh (), fReanchorCatchers = fresh (),
       fHasWakeups = fresh (), fClearWakeups = fresh (),
       fRevWakeups = fresh (), fFlushWakeups = fresh (),
       fDoThrow = fresh (), fMakeSimpleError = fresh (),
       fMakeOccursError = fresh (), fMakeShiftError = fresh (),
       fPrintIntInf = fresh (), fPrintTerm = fresh (),
       fEvalArith = fresh (), fNoopFk = fresh ()}
    end

  (* 1-step inline deref peeling (`D22`): checks Var -> ref_get -> Bound -> Var
     before calling `fDeref`, with the continuation emitted once via `Mid.Join`. *)
  fun emitDeref (rt : rt, t0 : M.atom, k : M.atom -> M.exp) : M.exp =
    let
      val termTy = #termTy (#tt rt)
      val bindTy = #bindingTy (#tt rt)
      val bindRefTy = Ty.refTy bindTy
    in
      mkJoin1 ([termTy], fn td => k td, fn jUse =>
        M.Case (t0, [
          (tagVar,
           let1 (bindRefTy, M.Decon (tagVar, termTy, t0), fn r1 =>
             let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, r1), fn b1 =>
               M.Case (b1, [
                 (tagBound,
                  let1 (termTy, M.Decon (tagBound, bindTy, b1), fn n1 =>
                    M.Case (n1, [
                      (tagVar,
                       let1 (termTy, appG (#fDeref rt, [n1]), fn fin =>
                         M.Jump (jUse, [fin])))
                    ], SOME (M.Jump (jUse, [n1])))))
               ], SOME (M.Jump (jUse, [t0]))))))
        ], SOME (M.Jump (jUse, [t0]))))
    end

  fun lookupAtomId (rt : rt, localAid : int, k : M.atom -> M.exp) : M.exp =
    if not (#useRemap rt) then k (cInt localAid)
    else
      let1 (Ty.int, prim2 ("array_sub", arrayTy Ty.int, Ty.int, Ty.int, aGlob (#gAtomMap rt), cInt localAid), k)

  fun lookupFunctorId (rt : rt, localFid : int, k : M.atom -> M.exp) : M.exp =
    if not (#useRemap rt) then k (cInt localFid)
    else
      let1 (Ty.int, prim2 ("array_sub", arrayTy Ty.int, Ty.int, Ty.int, aGlob (#gFunctorMap rt), cInt localFid), k)

  (* Build all runtime global `Mid.Val` definitions. *)
  fun buildRuntimeVals (rt : rt, opts : options, prog : Wam.program, usePlSupport : bool) : M.def list =
    let
      val termTy = #termTy (#tt rt)
      val bindTy = #bindingTy (#tt rt)
      val attrTy = #attrEntryTy (#tt rt)
      val bindRefTy = Ty.refTy bindTy
      val ct = #ct rt
      val occInt =
        case #occursCheck opts of
          PlTerm.OccursFalse => 0
        | PlTerm.OccursTrue => 1
        | PlTerm.OccursError => 2
      val atomElems = List.map cStr (#standaloneAtoms rt)
      val funcSpecList = #standaloneFunctors rt
      val funcAtoms = List.map (fn (a, _) => cInt a) funcSpecList
      val funcArities = List.map (fn (_, ar) => cInt ar) funcSpecList
      val pairIntTy = Ty.tuple [Ty.int, Ty.int]
      fun emitFunctorSpecs ([], acc) =
            let1 (pairIntTy, M.Tuple [cInt 0, cInt 0], fn dp =>
              emitVector (pairIntTy, dp, List.rev acc, fn v => M.Return (M.Atom v)))
        | emitFunctorSpecs ((a, ar) :: rest, acc) =
            let1 (pairIntTy, M.Tuple [cInt a, cInt ar], fn p => emitFunctorSpecs (rest, p :: acc))
      fun vdef (g, ty, e) = M.Val (g, ([], ty), e)
      val nilIdInit = if usePlSupport andalso not (#initRuntime rt) then PlTerm.atomNil else #idNil rt
      val trueIdInit = if usePlSupport andalso not (#initRuntime rt) then PlTerm.atomTrue else #idTrue rt
      val falseIdInit = if usePlSupport andalso not (#initRuntime rt) then PlTerm.atomFalse else #idFalse rt
      val remapVals =
        if not (#useRemap rt) then []
        else
          [
            vdef (#gAtomMap rt, arrayTy Ty.int,
                  M.Return (prim2 ("array_new", Ty.int, Ty.int, arrayTy Ty.int,
                                   cInt (List.length atomElems), cInt 0))),
            vdef (#gFunctorMap rt, arrayTy Ty.int,
                  M.Return (prim2 ("array_new", Ty.int, Ty.int, arrayTy Ty.int,
                                   cInt (List.length funcSpecList), cInt 0)))
          ]
      val standaloneVals =
        if usePlSupport then []
        else
          [
            vdef (#gAttrNil rt, attrTy, M.Return (M.Atom (M.Con0 (tagAttrNil, attrTy)))),
            vdef (#gDummyBind rt, bindTy,
                  mkConN (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy],
                          [cInt 0, cInt 0, aGlob (#gAttrNil rt)], fn b => M.Return (M.Atom b))),
            vdef (#gDummyRef rt, bindRefTy,
                  M.Return (prim1 ("ref_new", bindTy, bindRefTy, aGlob (#gDummyBind rt)))),
            vdef (#gTrailRefs rt, Ty.refTy (arrayTy bindRefTy),
                  let1 (arrayTy bindRefTy, prim2 ("array_new", Ty.int, bindRefTy, arrayTy bindRefTy, cInt 4096, aGlob (#gDummyRef rt)), fn a =>
                    M.Return (prim1 ("ref_new", arrayTy bindRefTy, Ty.refTy (arrayTy bindRefTy), a)))),
            vdef (#gTrailOld rt, Ty.refTy (arrayTy bindTy),
                  let1 (arrayTy bindTy, prim2 ("array_new", Ty.int, bindTy, arrayTy bindTy, cInt 4096, aGlob (#gDummyBind rt)), fn a =>
                    M.Return (prim1 ("ref_new", arrayTy bindTy, Ty.refTy (arrayTy bindTy), a)))),
            vdef (#gTrailTop rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 0))),
            vdef (#gCpGen rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 0))),
            vdef (#gNextVid rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 1))),
            vdef (#gPromptDepth rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 0))),
            vdef (#gOccursCheck rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt occInt))),
            vdef (#gWakeups rt, Ty.refTy (Ty.list (#wakeupTy ct)),
                  M.Return (prim1 ("ref_new", Ty.list (#wakeupTy ct), Ty.refTy (Ty.list (#wakeupTy ct)), cNil (#wakeupTy ct)))),
            vdef (#gDummySlice rt, #ftrailTy ct,
                  let1 (Ty.tuple [bindRefTy, bindTy], M.Tuple [aGlob (#gDummyRef rt), aGlob (#gDummyBind rt)], fn dp =>
                    let1 (arrayTy (Ty.tuple [bindRefTy, bindTy]),
                          prim2 ("array_new", Ty.int, Ty.tuple [bindRefTy, bindTy], arrayTy (Ty.tuple [bindRefTy, bindTy]), cInt 0, dp), fn da =>
                      M.Return (prim1 ("array_to_vector", arrayTy (Ty.tuple [bindRefTy, bindTy]), #ftrailTy ct, da))))),
            vdef (#gSlices rt, Ty.refTy (arrayTy (#ftrailTy ct)),
                  let1 (arrayTy (#ftrailTy ct), prim2 ("array_new", Ty.int, #ftrailTy ct, arrayTy (#ftrailTy ct), cInt 32, aGlob (#gDummySlice rt)), fn a =>
                    M.Return (prim1 ("ref_new", arrayTy (#ftrailTy ct), Ty.refTy (arrayTy (#ftrailTy ct)), a)))),
            vdef (#gSliceCount rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 0))),
            vdef (#gCatchers rt, Ty.refTy (Ty.list (#catcherTy ct)),
                  M.Return (prim1 ("ref_new", Ty.list (#catcherTy ct), Ty.refTy (Ty.list (#catcherTy ct)), cNil (#catcherTy ct)))),
            vdef (#gPrompts rt, Ty.refTy (Ty.list (#promptTy ct)),
                  M.Return (prim1 ("ref_new", Ty.list (#promptTy ct), Ty.refTy (Ty.list (#promptTy ct)), cNil (#promptTy ct)))),
            vdef (#gDelims rt, Ty.refTy (Ty.list (#delimTy ct)),
                  M.Return (prim1 ("ref_new", Ty.list (#delimTy ct), Ty.refTy (Ty.list (#delimTy ct)), cNil (#delimTy ct)))),
            vdef (#gNextId rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 0))),
            vdef (#gDirectDepth rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 0))),
            vdef (#gDummyCut rt, #cutTy ct,
                  mkFun1 (NONE, Ty.unit, Ty.unit, fn _ => M.Return (M.Atom M.Unit), fn fnoop =>
                    mkConN (0, #cutTy ct, [fkTy, Ty.int, Ty.int], [fnoop, cInt 0, cInt 0], fn c => M.Return (M.Atom c)))),
            vdef (#gCuts rt, Ty.refTy (arrayTy (#cutTy ct)),
                  let1 (arrayTy (#cutTy ct), prim2 ("array_new", Ty.int, #cutTy ct, arrayTy (#cutTy ct), cInt 64, aGlob (#gDummyCut rt)), fn a =>
                    M.Return (prim1 ("ref_new", arrayTy (#cutTy ct), Ty.refTy (arrayTy (#cutTy ct)), a)))),
            vdef (#gCutCount rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 0))),
            vdef (#gDummyCont rt, #contTy ct,
                  mkFun1 (NONE, fkTy, Ty.unit, fn _ => M.Return (M.Atom M.Unit), fn snoop =>
                    mkConN (0, #contTy ct, [Ty.int, skTy, Ty.int, Ty.list (#delimTy ct), Ty.list (#catcherTy ct)],
                            [cInt 0, snoop, cInt 0, cNil (#delimTy ct), cNil (#catcherTy ct)], fn c => M.Return (M.Atom c)))),
            vdef (#gConts rt, Ty.refTy (arrayTy (#contTy ct)),
                  let1 (arrayTy (#contTy ct), prim2 ("array_new", Ty.int, #contTy ct, arrayTy (#contTy ct), cInt 64, aGlob (#gDummyCont rt)), fn a =>
                    M.Return (prim1 ("ref_new", arrayTy (#contTy ct), Ty.refTy (arrayTy (#contTy ct)), a)))),
            vdef (#gContCount rt, Ty.refTy Ty.int, M.Return (prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 0))),
            vdef (#gExnUncaught rt, Ty.exnCon, M.Return (M.NewExn "PlUncaught")),
            vdef (#gExnDirectEscape rt, Ty.exnCon, M.Return (M.NewExn "PlDirectEscape")),
            vdef (#gExnDirectFail rt, Ty.exnCon, M.Return (M.NewExn "PlDirectFail")),
            vdef (#gExnDirectSucceeded rt, Ty.exnCon, M.Return (M.NewExn "PlDirectSucceeded"))
          ]
    in
      [
        vdef (#gNilAtom rt, termTy, M.Return (M.Con (tagAtom, termTy, cInt nilIdInit))),
        vdef (#gTrueAtom rt, termTy, M.Return (M.Con (tagAtom, termTy, cInt trueIdInit))),
        vdef (#gFalseAtom rt, termTy, M.Return (M.Con (tagAtom, termTy, cInt falseIdInit))),
        vdef (#gEmptyTermVec rt, vectorTy termTy,
              let1 (arrayTy termTy, prim2 ("array_new", Ty.int, termTy, arrayTy termTy, cInt 0, aGlob (#gNilAtom rt)), fn arr =>
                M.Return (prim1 ("array_to_vector", arrayTy termTy, vectorTy termTy, arr))))
      ]
      @ remapVals
      @ standaloneVals
      @ [
        vdef (#gAtomNames rt, vectorTy Ty.string, emitVector (Ty.string, cStr "", atomElems, fn v => M.Return (M.Atom v))),
        vdef (#gFunctorAtoms rt, vectorTy Ty.int, emitVector (Ty.int, cInt 0, funcAtoms, fn v => M.Return (M.Atom v))),
        vdef (#gFunctorArities rt, vectorTy Ty.int, emitVector (Ty.int, cInt 0, funcArities, fn v => M.Return (M.Atom v))),
        vdef (#gFunctorSpecs rt, vectorTy pairIntTy, emitFunctorSpecs (funcSpecList, [])),
        vdef (#gExnFirstFound rt, Ty.exnCon, M.Return (M.NewExn "PlFirstFound")),
        vdef (#gExnDone rt, Ty.exnCon, M.Return (M.NewExn "PlDone"))
      ]
    end

  (* Build Mid runtime helper functions (`Mid.fundef list`), either self-contained
     or delegating to the frozen `PlSupport` SML support layer. *)
  fun buildRuntimeFuns (rt : rt, plSupportOpt : pl_support_syms option, wakeupHookStampOpt : int option) : M.fundef list =
    let
      val termTy = #termTy (#tt rt)
      val bindTy = #bindingTy (#tt rt)
      val attrTy = #attrEntryTy (#tt rt)
      val bindRefTy = Ty.refTy bindTy
      val ct = #ct rt
      val catcherFieldTys = [
        Ty.int, Ty.int, Ty.int, Ty.int,
        Ty.list (#catcherTy ct), Ty.list (#promptTy ct), Ty.list (#delimTy ct),
        fkTy, Ty.bool,
        Ty.arrow (Ty.tuple [termTy, fkTy, Ty.bool], Ty.unit)
      ]
      val seenPairTy = Ty.tuple [termTy, termTy]
      val seenListTy = Ty.list seenPairTy
      val varMapEntryTy = Ty.tuple [bindRefTy, termTy]
      val varMapTy = Ty.list varMapEntryTy
      val nilTag = Types.nilTag ()
      val consTag = Types.consTag ()

      fun fd (name, lbl, ps, res, mkBody) : M.fundef =
        let
          val params = List.map (fn t => (fresh (), t)) ps
          val atoms = List.map (fn (v, _) => aVar v) params
        in
          {name = name, label = SOME lbl, place = NONE, tyvars = [], params = params, result = res, body = mkBody atoms}
        end
      fun fd1 (n, l, ps, r, k) = fd (n, l, ps, r, fn [a] => k a | _ => raise LowerError "fd1")
      fun fd2 (n, l, ps, r, k) = fd (n, l, ps, r, fn [a, b] => k (a, b) | _ => raise LowerError "fd2")
      fun fd3 (n, l, ps, r, k) = fd (n, l, ps, r, fn [a, b, c] => k (a, b, c) | _ => raise LowerError "fd3")
      fun fd4 (n, l, ps, r, k) = fd (n, l, ps, r, fn [a, b, c, d] => k (a, b, c, d) | _ => raise LowerError "fd4")
      fun fd5 (n, l, ps, r, k) = fd (n, l, ps, r, fn [a, b, c, d, e] => k (a, b, c, d, e) | _ => raise LowerError "fd5")
      fun fd6 (n, l, ps, r, k) = fd (n, l, ps, r, fn [a, b, c, d, e, f] => k (a, b, c, d, e, f) | _ => raise LowerError "fd6")
      fun fd7 (n, l, ps, r, k) = fd (n, l, ps, r, fn [a, b, c, d, e, f, g] => k (a, b, c, d, e, f, g) | _ => raise LowerError "fd7")
      fun fd8 (n, l, ps, r, k) = fd (n, l, ps, r, fn [a, b, c, d, e, f, g, h] => k (a, b, c, d, e, f, g, h) | _ => raise LowerError "fd8")

      (* Copy loop helper for array growth *)
      fun mkCopyLoop (elemTy : Ty.ty, src : M.atom, dst : M.atom, n : M.atom, k : M.exp) : M.exp =
        let
          val loopFn = fresh ()
          val iVar = fresh ()
          val loopDef : M.fundef = {
            name = loopFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.unit,
            body =
              let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, n), fn done =>
                M.If (done, M.Return (M.Atom M.Unit),
                  let1 (elemTy, prim2 ("array_sub", arrayTy elemTy, Ty.int, elemTy, src, aVar iVar), fn x =>
                    letU (prim3 ("array_update", arrayTy elemTy, Ty.int, elemTy, Ty.unit, dst, aVar iVar, x),
                      let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                        M.Return (M.App (aVar loopFn, [i1])))))))
          }
        in
          M.Fun ([loopDef], letU (M.App (aVar loopFn, [cInt 0]), k))
        end

      (* 1. deref *)
      val fnDeref = fd1 (#fDeref rt, "pl_deref", [termTy], termTy, fn t =>
        M.Case (t, [
          (tagVar,
           let1 (bindRefTy, M.Decon (tagVar, termTy, t), fn r =>
             let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, r), fn b =>
               M.Case (b, [
                 (tagBound,
                  let1 (termTy, M.Decon (tagBound, bindTy, b), fn next =>
                    M.Return (appG (#fDeref rt, [next]))))
               ], SOME (M.Return (M.Atom t))))))
        ], SOME (M.Return (M.Atom t))))

      (* 2. fresh_var *)
      val fnFreshVar = fd1 (#fFreshVar rt, "pl_fresh_var", [Ty.unit], termTy, fn _ =>
        let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gNextVid rt)), fn id =>
          let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, id, cInt 1), fn id1 =>
            letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gNextVid rt), id1),
              let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gCpGen rt)), fn gen =>
                mkConN (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy],
                        [id, gen, aGlob (#gAttrNil rt)], fn b =>
                  let1 (bindRefTy, prim1 ("ref_new", bindTy, bindRefTy, b), fn r =>
                    M.Return (M.Con (tagVar, termTy, r)))))))))

      (* 3. bump_cp_gen *)
      val fnBumpCpGen = fd1 (#fBumpCpGen rt, "pl_bump_cp_gen", [Ty.unit], Ty.int, fn _ =>
        let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gCpGen rt)), fn g =>
          let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, g, cInt 1), fn g1 =>
            letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gCpGen rt), g1),
              M.Return (M.Atom g1)))))

      (* 4. alloc_id *)
      val fnAllocId = fd1 (#fAllocId rt, "pl_alloc_id", [Ty.unit], Ty.int, fn _ =>
        let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gNextId rt)), fn id =>
          let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, id, cInt 1), fn id1 =>
            letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gNextId rt), id1),
              M.Return (M.Atom id)))))

      (* 5. grow_trail *)
      val fnGrowTrail = fd1 (#fGrowTrail rt, "pl_grow_trail", [Ty.unit], Ty.unit, fn _ =>
        let1 (arrayTy bindRefTy, prim1 ("ref_get", Ty.refTy (arrayTy bindRefTy), arrayTy bindRefTy, aGlob (#gTrailRefs rt)), fn oldR =>
          let1 (arrayTy bindTy, prim1 ("ref_get", Ty.refTy (arrayTy bindTy), arrayTy bindTy, aGlob (#gTrailOld rt)), fn oldB =>
            let1 (Ty.int, prim1 ("array_length", arrayTy bindRefTy, Ty.int, oldR), fn n =>
              let1 (Ty.int, prim2 ("int_mul", Ty.int, Ty.int, Ty.int, n, cInt 2), fn n2 =>
                let1 (arrayTy bindRefTy, prim2 ("array_new", Ty.int, bindRefTy, arrayTy bindRefTy, n2, aGlob (#gDummyRef rt)), fn newR =>
                  let1 (arrayTy bindTy, prim2 ("array_new", Ty.int, bindTy, arrayTy bindTy, n2, aGlob (#gDummyBind rt)), fn newB =>
                    mkCopyLoop (bindRefTy, oldR, newR, n,
                      mkCopyLoop (bindTy, oldB, newB, n,
                        letU (prim2 ("ref_set", Ty.refTy (arrayTy bindRefTy), arrayTy bindRefTy, Ty.unit, aGlob (#gTrailRefs rt), newR),
                          M.Return (prim2 ("ref_set", Ty.refTy (arrayTy bindTy), arrayTy bindTy, Ty.unit, aGlob (#gTrailOld rt), newB))))))))))))

      (* 6. push_trail *)
      val fnPushTrail = fd2 (#fPushTrail rt, "pl_push_trail", [bindRefTy, bindTy], Ty.unit, fn (cell, old) =>
        let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gTrailTop rt)), fn top =>
          let1 (arrayTy bindRefTy, prim1 ("ref_get", Ty.refTy (arrayTy bindRefTy), arrayTy bindRefTy, aGlob (#gTrailRefs rt)), fn rArr =>
            let1 (Ty.int, prim1 ("array_length", arrayTy bindRefTy, Ty.int, rArr), fn cap =>
              let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, top, cap), fn full =>
                mkJoin0 ([], fn () =>
                  let1 (arrayTy bindRefTy, prim1 ("ref_get", Ty.refTy (arrayTy bindRefTy), arrayTy bindRefTy, aGlob (#gTrailRefs rt)), fn rA =>
                    let1 (arrayTy bindTy, prim1 ("ref_get", Ty.refTy (arrayTy bindTy), arrayTy bindTy, aGlob (#gTrailOld rt)), fn bA =>
                      letU (prim3 ("array_update", arrayTy bindRefTy, Ty.int, bindRefTy, Ty.unit, rA, top, cell),
                        letU (prim3 ("array_update", arrayTy bindTy, Ty.int, bindTy, Ty.unit, bA, top, old),
                          let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, top, cInt 1), fn top1 =>
                            M.Return (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gTrailTop rt), top1))))))),
                fn jWrite =>
                  M.If (full,
                    letU (appG (#fGrowTrail rt, [M.Unit]), M.Jump (jWrite, [])),
                    M.Jump (jWrite, []))))))))

      (* 7. bind (conditional trailing + prompt-depth trailing + wakeup enqueue) *)
      val fnBind = fd2 (#fBind rt, "pl_bind", [bindRefTy, termTy], Ty.unit, fn (cell, value) =>
        let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, cell), fn old =>
          M.Case (old, [
            (tagUnbound,
             decon3 (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], old, fn (_, vgen, attrs) =>
               let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gCpGen rt)), fn curGen =>
                 let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gPromptDepth rt)), fn pdepth =>
                   mkJoin0 ([], fn () =>
                     let1 (bindTy, M.Con (tagBound, bindTy, value), fn bound =>
                       letU (prim2 ("ref_set", bindRefTy, bindTy, Ty.unit, cell, bound),
                         M.Case (attrs, [
                           (tagAttrNil, M.Return (M.Atom M.Unit))
                         ], SOME (
                           let1 (Ty.list (#wakeupTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#wakeupTy ct)), Ty.list (#wakeupTy ct), aGlob (#gWakeups rt)), fn ws =>
                             let1 (#wakeupTy ct, M.Tuple [cell, attrs, value], fn w =>
                               mkCons (#wakeupTy ct, w, ws, fn ws' =>
                                 M.Return (prim2 ("ref_set", Ty.refTy (Ty.list (#wakeupTy ct)), Ty.list (#wakeupTy ct), Ty.unit, aGlob (#gWakeups rt), ws'))))))))),
                   fn jSet =>
                     let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, vgen, curGen), fn ltGen =>
                       M.If (ltGen,
                         letU (appG (#fPushTrail rt, [cell, old]), M.Jump (jSet, [])),
                         let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, pdepth, cInt 0), fn inPrompt =>
                           M.If (inPrompt,
                             letU (appG (#fPushTrail rt, [cell, old]), M.Jump (jSet, [])),
                             M.Case (attrs, [
                               (tagAttrNil, M.Jump (jSet, []))
                             ], SOME (letU (appG (#fPushTrail rt, [cell, old]), M.Jump (jSet, [])))))))))))))
          ], SOME (M.Return (M.Atom M.Unit)))))

      (* 8. trail_undo *)
      val fnTrailUndo = fd1 (#fTrailUndo rt, "pl_trail_undo", [Ty.int], Ty.unit, fn mark =>
        let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gTrailTop rt)), fn top =>
          let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, top, mark), fn more =>
            M.If (more,
              let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, top, cInt 1), fn idx =>
                letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gTrailTop rt), idx),
                  let1 (arrayTy bindRefTy, prim1 ("ref_get", Ty.refTy (arrayTy bindRefTy), arrayTy bindRefTy, aGlob (#gTrailRefs rt)), fn rA =>
                    let1 (arrayTy bindTy, prim1 ("ref_get", Ty.refTy (arrayTy bindTy), arrayTy bindTy, aGlob (#gTrailOld rt)), fn bA =>
                      let1 (bindRefTy, prim2 ("array_sub", arrayTy bindRefTy, Ty.int, bindRefTy, rA, idx), fn cell =>
                        let1 (bindTy, prim2 ("array_sub", arrayTy bindTy, Ty.int, bindTy, bA, idx), fn old =>
                          letU (prim2 ("ref_set", bindRefTy, bindTy, Ty.unit, cell, old),
                            letU (prim3 ("array_update", arrayTy bindRefTy, Ty.int, bindRefTy, Ty.unit, rA, idx, aGlob (#gDummyRef rt)),
                              letU (prim3 ("array_update", arrayTy bindTy, Ty.int, bindTy, Ty.unit, bA, idx, aGlob (#gDummyBind rt)),
                                M.Return (appG (#fTrailUndo rt, [mark]))))))))))),
              M.Return (M.Atom M.Unit)))))

      (* 9. tidy_loop & tidy_trail (D21) *)
      val fnTidyLoop = fd4 (#fTidyLoop rt, "pl_tidy_loop", [Ty.int, Ty.int, Ty.int, Ty.int], Ty.int, fn (idx, dst, top, cutGen) =>
        let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, idx, top), fn done =>
          M.If (done, M.Return (M.Atom dst),
            let1 (arrayTy bindRefTy, prim1 ("ref_get", Ty.refTy (arrayTy bindRefTy), arrayTy bindRefTy, aGlob (#gTrailRefs rt)), fn rA =>
              let1 (arrayTy bindTy, prim1 ("ref_get", Ty.refTy (arrayTy bindTy), arrayTy bindTy, aGlob (#gTrailOld rt)), fn bA =>
                let1 (bindTy, prim2 ("array_sub", arrayTy bindTy, Ty.int, bindTy, bA, idx), fn old =>
                  let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, idx, cInt 1), fn idx1 =>
                    mkJoin0 ([], fn () =>
                      let1 (bindRefTy, prim2 ("array_sub", arrayTy bindRefTy, Ty.int, bindRefTy, rA, idx), fn cell =>
                        letU (prim3 ("array_update", arrayTy bindRefTy, Ty.int, bindRefTy, Ty.unit, rA, dst, cell),
                          letU (prim3 ("array_update", arrayTy bindTy, Ty.int, bindTy, Ty.unit, bA, dst, old),
                            let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, dst, cInt 1), fn dst1 =>
                              M.Return (appG (#fTidyLoop rt, [idx1, dst1, top, cutGen])))))),
                    fn jKeep =>
                      M.Case (old, [
                        (tagUnbound,
                         decon3 (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], old, fn (_, vgen, _) =>
                           let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, vgen, cutGen), fn keep =>
                             M.If (keep, M.Jump (jKeep, []),
                               letU (prim3 ("array_update", arrayTy bindRefTy, Ty.int, bindRefTy, Ty.unit, rA, idx, aGlob (#gDummyRef rt)),
                                 letU (prim3 ("array_update", arrayTy bindTy, Ty.int, bindTy, Ty.unit, bA, idx, aGlob (#gDummyBind rt)),
                                   M.Return (appG (#fTidyLoop rt, [idx1, dst, top, cutGen]))))))))
                      ], SOME (M.Jump (jKeep, [])))))))))))

      val fnTidyTrail = fd2 (#fTidyTrail rt, "pl_tidy_trail", [Ty.int, Ty.int], Ty.unit, fn (mark, cutGen) =>
        let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gPromptDepth rt)), fn pd =>
          let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, pd, cInt 0), fn inPrompt =>
            M.If (inPrompt, M.Return (M.Atom M.Unit),
              let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gTrailTop rt)), fn top =>
                let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, mark, top), fn empty =>
                  M.If (empty, M.Return (M.Atom M.Unit),
                    let1 (Ty.int, appG (#fTidyLoop rt, [mark, mark, top, cutGen]), fn newTop =>
                      let
                        val clrFn = fresh ()
                        val kVar = fresh ()
                        val clrDef : M.fundef = {
                          name = clrFn, label = NONE, place = NONE, tyvars = [], params = [(kVar, Ty.int)], result = Ty.unit,
                          body =
                            let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar kVar, top), fn done =>
                              M.If (done, M.Return (M.Atom M.Unit),
                                let1 (arrayTy bindRefTy, prim1 ("ref_get", Ty.refTy (arrayTy bindRefTy), arrayTy bindRefTy, aGlob (#gTrailRefs rt)), fn rA =>
                                  let1 (arrayTy bindTy, prim1 ("ref_get", Ty.refTy (arrayTy bindTy), arrayTy bindTy, aGlob (#gTrailOld rt)), fn bA =>
                                    letU (prim3 ("array_update", arrayTy bindRefTy, Ty.int, bindRefTy, Ty.unit, rA, aVar kVar, aGlob (#gDummyRef rt)),
                                      letU (prim3 ("array_update", arrayTy bindTy, Ty.int, bindTy, Ty.unit, bA, aVar kVar, aGlob (#gDummyBind rt)),
                                        let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar kVar, cInt 1), fn k1 =>
                                          M.Return (M.App (aVar clrFn, [k1])))))))))
                        }
                      in
                        M.Fun ([clrDef],
                          letU (M.App (aVar clrFn, [newTop]),
                            M.Return (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gTrailTop rt), newTop))))
                      end))))))))

      (* 10. trail_slice (forward trail capture for M18 Shift) *)
      val pairEntryTy = Ty.tuple [bindRefTy, bindTy]
      val fnTrailSlice = fd1 (#fTrailSlice rt, "pl_trail_slice", [Ty.int], #ftrailTy ct, fn base =>
        let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gTrailTop rt)), fn top =>
          let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, top, base), fn rawLen =>
            let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, rawLen, cInt 0), fn empty =>
              let1 (pairEntryTy, M.Tuple [aGlob (#gDummyRef rt), aGlob (#gDummyBind rt)], fn dp =>
                M.If (empty,
                  let1 (arrayTy pairEntryTy, prim2 ("array_new", Ty.int, pairEntryTy, arrayTy pairEntryTy, cInt 0, dp), fn arr =>
                    M.Return (prim1 ("array_to_vector", arrayTy pairEntryTy, #ftrailTy ct, arr))),
                  let1 (arrayTy pairEntryTy, prim2 ("array_new", Ty.int, pairEntryTy, arrayTy pairEntryTy, rawLen, dp), fn arr =>
                    let1 (arrayTy bindRefTy, prim1 ("ref_get", Ty.refTy (arrayTy bindRefTy), arrayTy bindRefTy, aGlob (#gTrailRefs rt)), fn rA =>
                      let
                        val loopFn = fresh ()
                        val iVar = fresh ()
                        val loopDef : M.fundef = {
                          name = loopFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.unit,
                          body =
                            let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, rawLen), fn done =>
                              M.If (done, M.Return (M.Atom M.Unit),
                                let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, base, aVar iVar), fn srcIdx =>
                                  let1 (bindRefTy, prim2 ("array_sub", arrayTy bindRefTy, Ty.int, bindRefTy, rA, srcIdx), fn cell =>
                                    let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, cell), fn curVal =>
                                      let1 (pairEntryTy, M.Tuple [cell, curVal], fn entry =>
                                        letU (prim3 ("array_update", arrayTy pairEntryTy, Ty.int, pairEntryTy, Ty.unit, arr, aVar iVar, entry),
                                          let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                                            M.Return (M.App (aVar loopFn, [i1]))))))))))
                        }
                      in
                        M.Fun ([loopDef],
                          letU (M.App (aVar loopFn, [cInt 0]),
                            M.Return (prim1 ("array_to_vector", arrayTy pairEntryTy, #ftrailTy ct, arr))))
                      end))))))))

      (* 11. trail_replay (forward trail replay for M18 call_continuation) *)
      val fnTrailReplay = fd1 (#fTrailReplay rt, "pl_trail_replay", [#ftrailTy ct], Ty.unit, fn slice =>
        let1 (Ty.int, prim1 ("vector_length", #ftrailTy ct, Ty.int, slice), fn len =>
          let
            val loopFn = fresh ()
            val iVar = fresh ()
            val loopDef : M.fundef = {
              name = loopFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.unit,
              body =
                let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, len), fn done =>
                  M.If (done, M.Return (M.Atom M.Unit),
                    let1 (pairEntryTy, prim2 ("vector_sub", #ftrailTy ct, Ty.int, pairEntryTy, slice, aVar iVar), fn entry =>
                      let1 (bindRefTy, M.Select (0, entry), fn cell =>
                        let1 (bindTy, M.Select (1, entry), fn saved =>
                          let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, cell), fn prev =>
                            letU (appG (#fPushTrail rt, [cell, prev]),
                              letU (prim2 ("ref_set", bindRefTy, bindTy, Ty.unit, cell, saved),
                                let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                                  M.Return (M.App (aVar loopFn, [i1])))))))))))
            }
          in
            M.Fun ([loopDef], M.Return (M.App (aVar loopFn, [cInt 0])))
          end))

      (* 12. float_eq (matching PlTerm: NaN == NaN, +0.0 <> -0.0) *)
      val fnFloatEq = fd2 (#fFloatEq rt, "pl_float_eq", [realTy, realTy], Ty.bool, fn (a, b) =>
        let1 (Ty.bool, prim1 ("real_is_nan", realTy, Ty.bool, a), fn na =>
          M.If (na, M.Return (prim1 ("real_is_nan", realTy, Ty.bool, b)),
            let1 (Ty.bool, prim1 ("real_is_nan", realTy, Ty.bool, b), fn nb =>
              M.If (nb, M.Return (M.Atom (cBool false)),
                let1 (Ty.bool, prim2 ("real_eq", realTy, realTy, Ty.bool, a, b), fn eq =>
                  M.If (eq,
                    let1 (Ty.bool, prim2 ("real_eq", realTy, realTy, Ty.bool, a, M.Const (Literal.CReal "0.0", realTy)), fn z =>
                      M.If (z,
                        let1 (Ty.bool, prim1 ("real_sign_bit", realTy, Ty.bool, a), fn sa =>
                          let1 (Ty.bool, prim1 ("real_sign_bit", realTy, Ty.bool, b), fn sb =>
                            M.Return (prim2 ("imm_eq", Ty.bool, Ty.bool, Ty.bool, sa, sb)))),
                        M.Return (M.Atom (cBool true)))),
                    M.Return (M.Atom (cBool false)))))))))

      (* 13. occurs_in (cell, t, depth) *)
      val fnOccursIn = fd3 (#fOccursIn rt, "pl_occurs_in", [bindRefTy, termTy, Ty.int], Ty.bool, fn (cell, t0, depth) =>
        let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, depth, cInt 256), fn tooDeep =>
          M.If (tooDeep, M.Return (M.Atom (cBool false)),
            emitDeref (rt, t0, fn t =>
              let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, depth, cInt 1), fn d1 =>
                M.Case (t, [
                  (tagVar,
                   let1 (bindRefTy, M.Decon (tagVar, termTy, t), fn r =>
                     M.Return (prim2 ("ptr_eq", bindRefTy, bindRefTy, Ty.bool, cell, r)))),
                  (tagList,
                   decon2 (tagList, termTy, [termTy, termTy], t, fn (h, tl) =>
                     let1 (Ty.bool, appG (#fOccursIn rt, [cell, h, d1]), fn oh =>
                       M.If (oh, M.Return (M.Atom (cBool true)), M.Return (appG (#fOccursIn rt, [cell, tl, d1])))))),
                  (tagStr1,
                   decon2 (tagStr1, termTy, [Ty.int, termTy], t, fn (_, a1) =>
                     M.Return (appG (#fOccursIn rt, [cell, a1, d1])))),
                  (tagStr2,
                   decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], t, fn (_, a1, a2) =>
                     let1 (Ty.bool, appG (#fOccursIn rt, [cell, a1, d1]), fn o1 =>
                       M.If (o1, M.Return (M.Atom (cBool true)), M.Return (appG (#fOccursIn rt, [cell, a2, d1])))))),
                  (tagStr3,
                   decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], t, fn (_, a1, a2, a3) =>
                     let1 (Ty.bool, appG (#fOccursIn rt, [cell, a1, d1]), fn o1 =>
                       M.If (o1, M.Return (M.Atom (cBool true)),
                         let1 (Ty.bool, appG (#fOccursIn rt, [cell, a2, d1]), fn o2 =>
                           M.If (o2, M.Return (M.Atom (cBool true)), M.Return (appG (#fOccursIn rt, [cell, a3, d1])))))))),
                  (tagStr,
                   decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], t, fn (_, vec) =>
                     let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn len =>
                       let
                         val lFn = fresh ()
                         val iVar = fresh ()
                         val lDef : M.fundef = {
                           name = lFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.bool,
                           body =
                             let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, len), fn done =>
                               M.If (done, M.Return (M.Atom (cBool false)),
                                 let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, aVar iVar), fn elem =>
                                   let1 (Ty.bool, appG (#fOccursIn rt, [cell, elem, d1]), fn hit =>
                                     M.If (hit, M.Return (M.Atom (cBool true)),
                                       let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                                         M.Return (M.App (aVar lFn, [i1]))))))))
                         }
                       in
                         M.Fun ([lDef], M.Return (M.App (aVar lFn, [cInt 0])))
                       end))),
                  (tagDict,
                   decon2 (tagDict, termTy, [termTy, Ty.refTy (vectorTy (Ty.tuple [Ty.int, termTy]))], t, fn (tg, kvsRef) =>
                     let1 (vectorTy (Ty.tuple [Ty.int, termTy]),
                           prim1 ("ref_get", Ty.refTy (vectorTy (Ty.tuple [Ty.int, termTy])),
                                  vectorTy (Ty.tuple [Ty.int, termTy]), kvsRef), fn kvs =>
                       let1 (Ty.bool, appG (#fOccursIn rt, [cell, tg, d1]), fn ot =>
                         M.If (ot, M.Return (M.Atom (cBool true)),
                           let1 (Ty.int, prim1 ("vector_length", vectorTy (Ty.tuple [Ty.int, termTy]), Ty.int, kvs), fn len =>
                             let
                               val lFn = fresh ()
                               val iVar = fresh ()
                               val lDef : M.fundef = {
                                 name = lFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.bool,
                                 body =
                                   let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, len), fn done =>
                                     M.If (done, M.Return (M.Atom (cBool false)),
                                       let1 (Ty.tuple [Ty.int, termTy], prim2 ("vector_sub", vectorTy (Ty.tuple [Ty.int, termTy]), Ty.int, Ty.tuple [Ty.int, termTy], kvs, aVar iVar), fn kv =>
                                         let1 (termTy, M.Select (1, kv), fn elem =>
                                           let1 (Ty.bool, appG (#fOccursIn rt, [cell, elem, d1]), fn hit =>
                                             M.If (hit, M.Return (M.Atom (cBool true)),
                                               let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                                                 M.Return (M.App (aVar lFn, [i1])))))))))
                               }
                             in
                               M.Fun ([lDef], M.Return (M.App (aVar lFn, [cInt 0])))
                             end))))))
                ], SOME (M.Return (M.Atom (cBool false)))))))))

      (* 14. unify_seen: pointer-equality check in seen pair list *)
      val fnUnifySeen = fd3 (#fUnifySeen rt, "pl_pair_seen", [termTy, termTy, seenListTy], Ty.bool, fn (a, b, seen) =>
        M.Case (seen, [
          (nilTag, M.Return (M.Atom (cBool false))),
          (consTag,
           decon2 (consTag, seenListTy, [seenPairTy, seenListTy], seen, fn (p, rest) =>
             let1 (termTy, M.Select (0, p), fn pa =>
               let1 (termTy, M.Select (1, p), fn pb =>
                 let1 (Ty.bool, prim2 ("ptr_eq", termTy, termTy, Ty.bool, a, pa), fn e1 =>
                   M.If (e1,
                     let1 (Ty.bool, prim2 ("ptr_eq", termTy, termTy, Ty.bool, b, pb), fn e2 =>
                       M.If (e2, M.Return (M.Atom (cBool true)), M.Return (appG (#fUnifySeen rt, [a, b, rest])))),
                     M.Return (appG (#fUnifySeen rt, [a, b, rest]))))))))
        ], NONE))

      (* 15. unify_vec & unify_dict & unify_go (returns 0=Ok, 1=Fail, 2=OccursError) *)
      val fnUnifyVec = fd7 (#fUnifyVec rt, "pl_unify_vec",
                           [vectorTy termTy, vectorTy termTy, Ty.int, Ty.int, Ty.int, Ty.int, seenListTy],
                           Ty.int, fn (v1, v2, i, len, mode, depth, seen) =>
        let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, i, len), fn done =>
          M.If (done, M.Return (M.Atom (cInt 0)),
            let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v1, i), fn e1 =>
              let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v2, i), fn e2 =>
                let1 (Ty.int, appG (#fUnifyGo rt, [e1, e2, mode, depth, seen]), fn r =>
                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, r, cInt 0), fn ok =>
                    M.If (ok,
                      let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, i, cInt 1), fn i1 =>
                        M.Return (appG (#fUnifyVec rt, [v1, v2, i1, len, mode, depth, seen]))),
                      M.Return (M.Atom r)))))))))

      val kvTy = Ty.tuple [Ty.int, termTy]
      val fnUnifyDict = fd7 (#fUnifyDict rt, "pl_unify_dict",
                            [vectorTy kvTy, vectorTy kvTy, Ty.int, Ty.int, Ty.int, Ty.int, seenListTy],
                            Ty.int, fn (v1, v2, i, len, mode, depth, seen) =>
        let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, i, len), fn done =>
          M.If (done, M.Return (M.Atom (cInt 0)),
            let1 (kvTy, prim2 ("vector_sub", vectorTy kvTy, Ty.int, kvTy, v1, i), fn p1 =>
              let1 (kvTy, prim2 ("vector_sub", vectorTy kvTy, Ty.int, kvTy, v2, i), fn p2 =>
                let1 (Ty.int, M.Select (0, p1), fn k1 =>
                  let1 (Ty.int, M.Select (0, p2), fn k2 =>
                    let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, k1, k2), fn keq =>
                      M.If (keq,
                        let1 (termTy, M.Select (1, p1), fn e1 =>
                          let1 (termTy, M.Select (1, p2), fn e2 =>
                            let1 (Ty.int, appG (#fUnifyGo rt, [e1, e2, mode, depth, seen]), fn r =>
                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, r, cInt 0), fn ok =>
                                M.If (ok,
                                  let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, i, cInt 1), fn i1 =>
                                    M.Return (appG (#fUnifyDict rt, [v1, v2, i1, len, mode, depth, seen]))),
                                  M.Return (M.Atom r)))))),
                        M.Return (M.Atom (cInt 1)))))))))))

      (* Helper to bind `cell` to `other` with mode-aware occurs check *)
      fun emitBindChecked (cell, other, mode) =
        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, mode, cInt 0), fn noOcc =>
          M.If (noOcc,
            letU (appG (#fBind rt, [cell, other]), M.Return (M.Atom (cInt 0))),
            let1 (Ty.bool, appG (#fOccursIn rt, [cell, other, cInt 0]), fn occ =>
              M.If (occ,
                let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, mode, cInt 2), fn errMode =>
                  M.If (errMode, M.Return (M.Atom (cInt 2)), M.Return (M.Atom (cInt 1)))),
                letU (appG (#fBind rt, [cell, other]), M.Return (M.Atom (cInt 0)))))))

      fun emitSeqUnify (a1, b1, restExp, mode, d1, seen') =
        let1 (Ty.int, appG (#fUnifyGo rt, [a1, b1, mode, d1, seen']), fn r =>
          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, r, cInt 0), fn ok =>
            M.If (ok, restExp, M.Return (M.Atom r))))

      val fnUnifyGo = fd5 (#fUnifyGo rt, "pl_unify_go", [termTy, termTy, Ty.int, Ty.int, seenListTy], Ty.int,
        fn (a0, b0, mode, depth, seen) =>
          emitDeref (rt, a0, fn a =>
            emitDeref (rt, b0, fn b =>
              let1 (Ty.bool, prim2 ("ptr_eq", termTy, termTy, Ty.bool, a, b), fn samePtr =>
                M.If (samePtr, M.Return (M.Atom (cInt 0)),
                  M.Case (a, [
                    (tagVar,
                     let1 (bindRefTy, M.Decon (tagVar, termTy, a), fn ra =>
                       M.Case (b, [
                         (tagVar,
                          let1 (bindRefTy, M.Decon (tagVar, termTy, b), fn rb =>
                            let1 (Ty.bool, prim2 ("ptr_eq", bindRefTy, bindRefTy, Ty.bool, ra, rb), fn eqr =>
                              M.If (eqr, M.Return (M.Atom (cInt 0)),
                                letU (appG (#fBind rt, [ra, b]), M.Return (M.Atom (cInt 0)))))))
                       ], SOME (emitBindChecked (ra, b, mode)))))
                  ], SOME (
                    M.Case (b, [
                      (tagVar,
                       let1 (bindRefTy, M.Decon (tagVar, termTy, b), fn rb =>
                         emitBindChecked (rb, a, mode)))
                    ], SOME (
                      let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, depth, cInt 64), fn checkCyc =>
                        mkJoin1 ([seenListTy], fn seen' =>
                          let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, depth, cInt 1), fn d1 =>
                            M.Case (a, [
                              (tagAtom,
                               M.Case (b, [
                                 (tagAtom,
                                  let1 (Ty.int, M.Decon (tagAtom, termTy, a), fn ia =>
                                    let1 (Ty.int, M.Decon (tagAtom, termTy, b), fn ib =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ia, ib), fn eq =>
                                        M.If (eq, M.Return (M.Atom (cInt 0)), M.Return (M.Atom (cInt 1)))))))
                               ], SOME (M.Return (M.Atom (cInt 1))))),
                              (tagBlob,
                               M.Case (b, [
                                 (tagBlob,
                                  decon2 (tagBlob, termTy, [Ty.int, Ty.int], a, fn (ka, ha) =>
                                    decon2 (tagBlob, termTy, [Ty.int, Ty.int], b, fn (kb, hb) =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ka, kb), fn ek =>
                                        M.If (ek,
                                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ha, hb), fn eh =>
                                            M.If (eh, M.Return (M.Atom (cInt 0)), M.Return (M.Atom (cInt 1)))),
                                          M.Return (M.Atom (cInt 1)))))))
                               ], SOME (M.Return (M.Atom (cInt 1))))),
                              (tagFix,
                               let1 (Ty.int, M.Decon (tagFix, termTy, a), fn ia =>
                                 M.Case (b, [
                                   (tagFix,
                                    let1 (Ty.int, M.Decon (tagFix, termTy, b), fn ib =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ia, ib), fn eq =>
                                        M.If (eq, M.Return (M.Atom (cInt 0)), M.Return (M.Atom (cInt 1)))))),
                                   (tagInt,
                                    let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, ia), fn za =>
                                      let1 (intinfTy, M.Decon (tagInt, termTy, b), fn zb =>
                                        let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, za, zb), fn eq =>
                                          M.If (eq, M.Return (M.Atom (cInt 0)), M.Return (M.Atom (cInt 1)))))))
                                 ], SOME (M.Return (M.Atom (cInt 1)))))),
                              (tagFloat,
                               M.Case (b, [
                                 (tagFloat,
                                  let1 (realTy, M.Decon (tagFloat, termTy, a), fn fa =>
                                    let1 (realTy, M.Decon (tagFloat, termTy, b), fn fb =>
                                      let1 (Ty.bool, appG (#fFloatEq rt, [fa, fb]), fn eq =>
                                        M.If (eq, M.Return (M.Atom (cInt 0)), M.Return (M.Atom (cInt 1)))))))
                               ], SOME (M.Return (M.Atom (cInt 1))))),
                              (tagInt,
                               let1 (intinfTy, M.Decon (tagInt, termTy, a), fn za =>
                                 M.Case (b, [
                                   (tagInt,
                                    let1 (intinfTy, M.Decon (tagInt, termTy, b), fn zb =>
                                      let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, za, zb), fn eq =>
                                        M.If (eq, M.Return (M.Atom (cInt 0)), M.Return (M.Atom (cInt 1)))))),
                                   (tagFix,
                                    let1 (Ty.int, M.Decon (tagFix, termTy, b), fn ib =>
                                      let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, ib), fn zb =>
                                        let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, za, zb), fn eq =>
                                          M.If (eq, M.Return (M.Atom (cInt 0)), M.Return (M.Atom (cInt 1)))))))
                                 ], SOME (M.Return (M.Atom (cInt 1)))))),
                              (tagString,
                               M.Case (b, [
                                 (tagString,
                                  let1 (Ty.string, M.Decon (tagString, termTy, a), fn sa =>
                                    let1 (Ty.string, M.Decon (tagString, termTy, b), fn sb =>
                                      let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, sa, sb), fn eq =>
                                        M.If (eq, M.Return (M.Atom (cInt 0)), M.Return (M.Atom (cInt 1)))))))
                               ], SOME (M.Return (M.Atom (cInt 1))))),
                              (tagRat,
                               M.Case (b, [
                                 (tagRat,
                                  decon2 (tagRat, termTy, [intinfTy, intinfTy], a, fn (pa, qa) =>
                                    decon2 (tagRat, termTy, [intinfTy, intinfTy], b, fn (pb, qb) =>
                                      let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, pa, pb), fn ep =>
                                        M.If (ep,
                                          let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, qa, qb), fn eq =>
                                            M.If (eq, M.Return (M.Atom (cInt 0)), M.Return (M.Atom (cInt 1)))),
                                          M.Return (M.Atom (cInt 1)))))))
                               ], SOME (M.Return (M.Atom (cInt 1))))),
                              (tagList,
                               M.Case (b, [
                                 (tagList,
                                  decon2 (tagList, termTy, [termTy, termTy], a, fn (ha, ta) =>
                                    decon2 (tagList, termTy, [termTy, termTy], b, fn (hb, tb) =>
                                      emitSeqUnify (ha, hb, M.Return (appG (#fUnifyGo rt, [ta, tb, mode, d1, seen'])), mode, d1, seen'))))
                               ], SOME (M.Return (M.Atom (cInt 1))))),
                              (tagStr1,
                               decon2 (tagStr1, termTy, [Ty.int, termTy], a, fn (fa, a1) =>
                                 M.Case (b, [
                                   (tagStr1,
                                    decon2 (tagStr1, termTy, [Ty.int, termTy], b, fn (fb, b1) =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                        M.If (ef, M.Return (appG (#fUnifyGo rt, [a1, b1, mode, d1, seen'])),
                                              M.Return (M.Atom (cInt 1)))))),
                                   (tagStr,
                                    decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], b, fn (fb, vb) =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                        M.If (ef,
                                          let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vb), fn lb =>
                                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, lb, cInt 1), fn l1 =>
                                              M.If (l1,
                                                let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 0), fn b1 =>
                                                  M.Return (appG (#fUnifyGo rt, [a1, b1, mode, d1, seen']))),
                                                M.Return (M.Atom (cInt 1))))),
                                          M.Return (M.Atom (cInt 1))))))
                                 ], SOME (M.Return (M.Atom (cInt 1)))))),
                              (tagStr2,
                               decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], a, fn (fa, a1, a2) =>
                                 M.Case (b, [
                                   (tagStr2,
                                    decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], b, fn (fb, b1, b2) =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                        M.If (ef,
                                          emitSeqUnify (a1, b1, M.Return (appG (#fUnifyGo rt, [a2, b2, mode, d1, seen'])), mode, d1, seen'),
                                          M.Return (M.Atom (cInt 1)))))),
                                   (tagStr,
                                    decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], b, fn (fb, vb) =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                        M.If (ef,
                                          let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vb), fn lb =>
                                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, lb, cInt 2), fn l2 =>
                                              M.If (l2,
                                                let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 0), fn b1 =>
                                                  let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 1), fn b2 =>
                                                    emitSeqUnify (a1, b1, M.Return (appG (#fUnifyGo rt, [a2, b2, mode, d1, seen'])), mode, d1, seen'))),
                                                M.Return (M.Atom (cInt 1))))),
                                          M.Return (M.Atom (cInt 1))))))
                                 ], SOME (M.Return (M.Atom (cInt 1)))))),
                              (tagStr3,
                               decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], a, fn (fa, a1, a2, a3) =>
                                 M.Case (b, [
                                   (tagStr3,
                                    decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], b, fn (fb, b1, b2, b3) =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                        M.If (ef,
                                          emitSeqUnify (a1, b1,
                                            emitSeqUnify (a2, b2, M.Return (appG (#fUnifyGo rt, [a3, b3, mode, d1, seen'])), mode, d1, seen'),
                                            mode, d1, seen'),
                                          M.Return (M.Atom (cInt 1)))))),
                                   (tagStr,
                                    decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], b, fn (fb, vb) =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                        M.If (ef,
                                          let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vb), fn lb =>
                                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, lb, cInt 3), fn l3 =>
                                              M.If (l3,
                                                let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 0), fn b1 =>
                                                  let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 1), fn b2 =>
                                                    let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 2), fn b3 =>
                                                      emitSeqUnify (a1, b1,
                                                        emitSeqUnify (a2, b2, M.Return (appG (#fUnifyGo rt, [a3, b3, mode, d1, seen'])), mode, d1, seen'),
                                                        mode, d1, seen')))),
                                                M.Return (M.Atom (cInt 1))))),
                                          M.Return (M.Atom (cInt 1))))))
                                 ], SOME (M.Return (M.Atom (cInt 1)))))),
                              (tagStr,
                               decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], a, fn (fa, va) =>
                                 M.Case (b, [
                                   (tagStr,
                                    decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], b, fn (fb, vb) =>
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                        M.If (ef,
                                          let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, va), fn la =>
                                            let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vb), fn lb =>
                                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, la, lb), fn el =>
                                                M.If (el, M.Return (appG (#fUnifyVec rt, [va, vb, cInt 0, la, mode, d1, seen'])),
                                                      M.Return (M.Atom (cInt 1)))))),
                                          M.Return (M.Atom (cInt 1)))))),
                                   (tagStr1, M.Return (appG (#fUnifyGo rt, [b, a, mode, d1, seen']))),
                                   (tagStr2, M.Return (appG (#fUnifyGo rt, [b, a, mode, d1, seen']))),
                                   (tagStr3, M.Return (appG (#fUnifyGo rt, [b, a, mode, d1, seen'])))
                                 ], SOME (M.Return (M.Atom (cInt 1)))))),
                              (tagDict,
                               decon2 (tagDict, termTy, [termTy, Ty.refTy (vectorTy kvTy)], a, fn (tga, kvaRef) =>
                                 M.Case (b, [
                                   (tagDict,
                                    decon2 (tagDict, termTy, [termTy, Ty.refTy (vectorTy kvTy)], b, fn (tgb, kvbRef) =>
                                      let1 (vectorTy kvTy, prim1 ("ref_get", Ty.refTy (vectorTy kvTy), vectorTy kvTy, kvaRef), fn kva =>
                                        let1 (vectorTy kvTy, prim1 ("ref_get", Ty.refTy (vectorTy kvTy), vectorTy kvTy, kvbRef), fn kvb =>
                                          let1 (Ty.int, prim1 ("vector_length", vectorTy kvTy, Ty.int, kva), fn la =>
                                            let1 (Ty.int, prim1 ("vector_length", vectorTy kvTy, Ty.int, kvb), fn lb =>
                                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, la, lb), fn el =>
                                                M.If (el,
                                                  emitSeqUnify (tga, tgb,
                                                    M.Return (appG (#fUnifyDict rt, [kva, kvb, cInt 0, la, mode, d1, seen'])),
                                                    mode, d1, seen'),
                                                  M.Return (M.Atom (cInt 1))))))))))
                                 ], SOME (M.Return (M.Atom (cInt 1))))))
                            ], SOME (M.Return (M.Atom (cInt 1))))),
                        fn jBody =>
                          M.If (checkCyc,
                            let1 (Ty.bool, appG (#fUnifySeen rt, [a, b, seen]), fn already =>
                              M.If (already, M.Return (M.Atom (cInt 0)),
                                let1 (seenPairTy, M.Tuple [a, b], fn pair =>
                                  mkCons (seenPairTy, pair, seen, fn seen2 => M.Jump (jBody, [seen2]))))),
                            M.Jump (jBody, [seen])))))))))))))

      val fnUnify = fd2 (#fUnify rt, "pl_unify", [termTy, termTy], Ty.int, fn (a, b) =>
        case plSupportOpt of
          SOME ps =>
            let1 (Ty.int, appG (#rtModeFlags ps, [M.Unit]), fn flags =>
              let1 (Ty.int, prim2 ("int_div", Ty.int, Ty.int, Ty.int, flags, cInt 16), fn sh =>
                let1 (Ty.int, prim2 ("int_mod", Ty.int, Ty.int, Ty.int, sh, cInt 4), fn mode =>
                  M.Return (appG (#fUnifyGo rt, [a, b, mode, cInt 0, cNil seenPairTy])))))
        | NONE =>
            let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gOccursCheck rt)), fn mode =>
              M.Return (appG (#fUnifyGo rt, [a, b, mode, cInt 0, cNil seenPairTy]))))

      val fnUnifyOccurs = fd2 (#fUnifyOccurs rt, "pl_unify_occurs", [termTy, termTy], Ty.int, fn (a, b) =>
        M.Return (appG (#fUnifyGo rt, [a, b, cInt 1, cInt 0, cNil seenPairTy])))

      (* 16. Cycle-safe term_eq (==/2) *)
      val fnTermEqVec = fd6 (#fTermEqVec rt, "pl_term_eq_vec",
                            [vectorTy termTy, vectorTy termTy, Ty.int, Ty.int, Ty.int, seenListTy],
                            Ty.bool, fn (v1, v2, i, len, depth, seen) =>
        let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, i, len), fn done =>
          M.If (done, M.Return (M.Atom (cBool true)),
            let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v1, i), fn e1 =>
              let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v2, i), fn e2 =>
                let1 (Ty.bool, appG (#fTermEqGo rt, [e1, e2, depth, seen]), fn ok =>
                  M.If (ok,
                    let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, i, cInt 1), fn i1 =>
                      M.Return (appG (#fTermEqVec rt, [v1, v2, i1, len, depth, seen]))),
                    M.Return (M.Atom (cBool false)))))))))

      val fnTermEqDict = fd6 (#fTermEqDict rt, "pl_term_eq_dict",
                             [vectorTy kvTy, vectorTy kvTy, Ty.int, Ty.int, Ty.int, seenListTy],
                             Ty.bool, fn (v1, v2, i, len, depth, seen) =>
        let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, i, len), fn done =>
          M.If (done, M.Return (M.Atom (cBool true)),
            let1 (kvTy, prim2 ("vector_sub", vectorTy kvTy, Ty.int, kvTy, v1, i), fn p1 =>
              let1 (kvTy, prim2 ("vector_sub", vectorTy kvTy, Ty.int, kvTy, v2, i), fn p2 =>
                let1 (Ty.int, M.Select (0, p1), fn k1 =>
                  let1 (Ty.int, M.Select (0, p2), fn k2 =>
                    let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, k1, k2), fn ek =>
                      M.If (ek,
                        let1 (termTy, M.Select (1, p1), fn e1 =>
                          let1 (termTy, M.Select (1, p2), fn e2 =>
                            let1 (Ty.bool, appG (#fTermEqGo rt, [e1, e2, depth, seen]), fn ok =>
                              M.If (ok,
                                let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, i, cInt 1), fn i1 =>
                                  M.Return (appG (#fTermEqDict rt, [v1, v2, i1, len, depth, seen]))),
                                M.Return (M.Atom (cBool false)))))),
                        M.Return (M.Atom (cBool false)))))))))))

      val fnTermEqGo = fd4 (#fTermEqGo rt, "pl_term_eq_go", [termTy, termTy, Ty.int, seenListTy], Ty.bool,
        fn (a0, b0, depth, seen) =>
          emitDeref (rt, a0, fn a =>
            emitDeref (rt, b0, fn b =>
              let1 (Ty.bool, prim2 ("ptr_eq", termTy, termTy, Ty.bool, a, b), fn same =>
                M.If (same, M.Return (M.Atom (cBool true)),
                  let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, depth, cInt 64), fn chk =>
                    mkJoin1 ([seenListTy], fn seen' =>
                      let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, depth, cInt 1), fn d1 =>
                        M.Case (a, [
                          (tagVar,
                           M.Case (b, [
                             (tagVar,
                              let1 (bindRefTy, M.Decon (tagVar, termTy, a), fn ra =>
                                let1 (bindRefTy, M.Decon (tagVar, termTy, b), fn rb =>
                                  M.Return (prim2 ("ptr_eq", bindRefTy, bindRefTy, Ty.bool, ra, rb)))))
                           ], SOME (M.Return (M.Atom (cBool false))))),
                          (tagAtom,
                           M.Case (b, [
                             (tagAtom,
                              let1 (Ty.int, M.Decon (tagAtom, termTy, a), fn ia =>
                                let1 (Ty.int, M.Decon (tagAtom, termTy, b), fn ib =>
                                  M.Return (prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ia, ib)))))
                           ], SOME (M.Return (M.Atom (cBool false))))),
                          (tagBlob,
                           M.Case (b, [
                             (tagBlob,
                              decon2 (tagBlob, termTy, [Ty.int, Ty.int], a, fn (ka, ha) =>
                                decon2 (tagBlob, termTy, [Ty.int, Ty.int], b, fn (kb, hb) =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ka, kb), fn ek =>
                                    M.If (ek, M.Return (prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ha, hb)),
                                          M.Return (M.Atom (cBool false)))))))
                           ], SOME (M.Return (M.Atom (cBool false))))),
                          (tagFix,
                           let1 (Ty.int, M.Decon (tagFix, termTy, a), fn ia =>
                             M.Case (b, [
                               (tagFix,
                                let1 (Ty.int, M.Decon (tagFix, termTy, b), fn ib =>
                                  M.Return (prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ia, ib)))),
                               (tagInt,
                                let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, ia), fn za =>
                                  let1 (intinfTy, M.Decon (tagInt, termTy, b), fn zb =>
                                    M.Return (prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, za, zb)))))
                             ], SOME (M.Return (M.Atom (cBool false)))))),
                          (tagFloat,
                           M.Case (b, [
                             (tagFloat,
                              let1 (realTy, M.Decon (tagFloat, termTy, a), fn fa =>
                                let1 (realTy, M.Decon (tagFloat, termTy, b), fn fb =>
                                  M.Return (appG (#fFloatEq rt, [fa, fb])))))
                           ], SOME (M.Return (M.Atom (cBool false))))),
                          (tagInt,
                           let1 (intinfTy, M.Decon (tagInt, termTy, a), fn za =>
                             M.Case (b, [
                               (tagInt,
                                let1 (intinfTy, M.Decon (tagInt, termTy, b), fn zb =>
                                  M.Return (prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, za, zb)))),
                               (tagFix,
                                let1 (Ty.int, M.Decon (tagFix, termTy, b), fn ib =>
                                  let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, ib), fn zb =>
                                    M.Return (prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, za, zb)))))
                             ], SOME (M.Return (M.Atom (cBool false)))))),
                          (tagString,
                           M.Case (b, [
                             (tagString,
                              let1 (Ty.string, M.Decon (tagString, termTy, a), fn sa =>
                                let1 (Ty.string, M.Decon (tagString, termTy, b), fn sb =>
                                  M.Return (prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, sa, sb)))))
                           ], SOME (M.Return (M.Atom (cBool false))))),
                          (tagRat,
                           M.Case (b, [
                             (tagRat,
                              decon2 (tagRat, termTy, [intinfTy, intinfTy], a, fn (pa, qa) =>
                                decon2 (tagRat, termTy, [intinfTy, intinfTy], b, fn (pb, qb) =>
                                  let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, pa, pb), fn ep =>
                                    M.If (ep, M.Return (prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, qa, qb)),
                                          M.Return (M.Atom (cBool false)))))))
                           ], SOME (M.Return (M.Atom (cBool false))))),
                          (tagList,
                           M.Case (b, [
                             (tagList,
                              decon2 (tagList, termTy, [termTy, termTy], a, fn (ha, ta) =>
                                decon2 (tagList, termTy, [termTy, termTy], b, fn (hb, tb) =>
                                  let1 (Ty.bool, appG (#fTermEqGo rt, [ha, hb, d1, seen']), fn eh =>
                                    M.If (eh, M.Return (appG (#fTermEqGo rt, [ta, tb, d1, seen'])),
                                          M.Return (M.Atom (cBool false)))))))
                           ], SOME (M.Return (M.Atom (cBool false))))),
                          (tagStr1,
                           decon2 (tagStr1, termTy, [Ty.int, termTy], a, fn (fa, a1) =>
                             M.Case (b, [
                               (tagStr1,
                                decon2 (tagStr1, termTy, [Ty.int, termTy], b, fn (fb, b1) =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                    M.If (ef, M.Return (appG (#fTermEqGo rt, [a1, b1, d1, seen'])),
                                          M.Return (M.Atom (cBool false)))))),
                               (tagStr,
                                decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], b, fn (fb, vb) =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                    M.If (ef,
                                      let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vb), fn lb =>
                                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, lb, cInt 1), fn l1 =>
                                          M.If (l1,
                                            let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 0), fn b1 =>
                                              M.Return (appG (#fTermEqGo rt, [a1, b1, d1, seen']))),
                                            M.Return (M.Atom (cBool false))))),
                                      M.Return (M.Atom (cBool false))))))
                             ], SOME (M.Return (M.Atom (cBool false)))))),
                          (tagStr2,
                           decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], a, fn (fa, a1, a2) =>
                             M.Case (b, [
                               (tagStr2,
                                decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], b, fn (fb, b1, b2) =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                    M.If (ef,
                                      let1 (Ty.bool, appG (#fTermEqGo rt, [a1, b1, d1, seen']), fn e1 =>
                                        M.If (e1, M.Return (appG (#fTermEqGo rt, [a2, b2, d1, seen'])),
                                              M.Return (M.Atom (cBool false)))),
                                      M.Return (M.Atom (cBool false)))))),
                               (tagStr,
                                decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], b, fn (fb, vb) =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                    M.If (ef,
                                      let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vb), fn lb =>
                                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, lb, cInt 2), fn l2 =>
                                          M.If (l2,
                                            let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 0), fn b1 =>
                                              let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 1), fn b2 =>
                                                let1 (Ty.bool, appG (#fTermEqGo rt, [a1, b1, d1, seen']), fn e1 =>
                                                  M.If (e1, M.Return (appG (#fTermEqGo rt, [a2, b2, d1, seen'])),
                                                        M.Return (M.Atom (cBool false)))))),
                                            M.Return (M.Atom (cBool false))))),
                                      M.Return (M.Atom (cBool false))))))
                             ], SOME (M.Return (M.Atom (cBool false)))))),
                          (tagStr3,
                           decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], a, fn (fa, a1, a2, a3) =>
                             M.Case (b, [
                               (tagStr3,
                                decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], b, fn (fb, b1, b2, b3) =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                    M.If (ef,
                                      let1 (Ty.bool, appG (#fTermEqGo rt, [a1, b1, d1, seen']), fn e1 =>
                                        M.If (e1,
                                          let1 (Ty.bool, appG (#fTermEqGo rt, [a2, b2, d1, seen']), fn e2 =>
                                            M.If (e2, M.Return (appG (#fTermEqGo rt, [a3, b3, d1, seen'])),
                                                  M.Return (M.Atom (cBool false)))),
                                          M.Return (M.Atom (cBool false)))),
                                      M.Return (M.Atom (cBool false)))))),
                               (tagStr,
                                decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], b, fn (fb, vb) =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                    M.If (ef,
                                      let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vb), fn lb =>
                                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, lb, cInt 3), fn l3 =>
                                          M.If (l3,
                                            let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 0), fn b1 =>
                                              let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 1), fn b2 =>
                                                let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vb, cInt 2), fn b3 =>
                                                  let1 (Ty.bool, appG (#fTermEqGo rt, [a1, b1, d1, seen']), fn e1 =>
                                                    M.If (e1,
                                                      let1 (Ty.bool, appG (#fTermEqGo rt, [a2, b2, d1, seen']), fn e2 =>
                                                        M.If (e2, M.Return (appG (#fTermEqGo rt, [a3, b3, d1, seen'])),
                                                              M.Return (M.Atom (cBool false)))),
                                                      M.Return (M.Atom (cBool false))))))),
                                            M.Return (M.Atom (cBool false))))),
                                      M.Return (M.Atom (cBool false))))))
                             ], SOME (M.Return (M.Atom (cBool false)))))),
                          (tagStr,
                           decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], a, fn (fa, va) =>
                             M.Case (b, [
                               (tagStr,
                                decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], b, fn (fb, vb) =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fa, fb), fn ef =>
                                    M.If (ef,
                                      let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, va), fn la =>
                                        let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vb), fn lb =>
                                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, la, lb), fn el =>
                                            M.If (el, M.Return (appG (#fTermEqVec rt, [va, vb, cInt 0, la, d1, seen'])),
                                                  M.Return (M.Atom (cBool false)))))),
                                      M.Return (M.Atom (cBool false)))))),
                               (tagStr1, M.Return (appG (#fTermEqGo rt, [b, a, d1, seen']))),
                               (tagStr2, M.Return (appG (#fTermEqGo rt, [b, a, d1, seen']))),
                               (tagStr3, M.Return (appG (#fTermEqGo rt, [b, a, d1, seen'])))
                             ], SOME (M.Return (M.Atom (cBool false)))))),
                          (tagDict,
                           decon2 (tagDict, termTy, [termTy, Ty.refTy (vectorTy kvTy)], a, fn (tga, kvaRef) =>
                             M.Case (b, [
                               (tagDict,
                                decon2 (tagDict, termTy, [termTy, Ty.refTy (vectorTy kvTy)], b, fn (tgb, kvbRef) =>
                                  let1 (vectorTy kvTy, prim1 ("ref_get", Ty.refTy (vectorTy kvTy), vectorTy kvTy, kvaRef), fn kva =>
                                    let1 (vectorTy kvTy, prim1 ("ref_get", Ty.refTy (vectorTy kvTy), vectorTy kvTy, kvbRef), fn kvb =>
                                      let1 (Ty.int, prim1 ("vector_length", vectorTy kvTy, Ty.int, kva), fn la =>
                                        let1 (Ty.int, prim1 ("vector_length", vectorTy kvTy, Ty.int, kvb), fn lb =>
                                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, la, lb), fn el =>
                                            M.If (el,
                                              let1 (Ty.bool, appG (#fTermEqGo rt, [tga, tgb, d1, seen']), fn et =>
                                                M.If (et, M.Return (appG (#fTermEqDict rt, [kva, kvb, cInt 0, la, d1, seen'])),
                                                      M.Return (M.Atom (cBool false)))),
                                              M.Return (M.Atom (cBool false))))))))))
                             ], SOME (M.Return (M.Atom (cBool false))))))
                        ], NONE)),
                    fn jBody =>
                      M.If (chk,
                        let1 (Ty.bool, appG (#fUnifySeen rt, [a, b, seen]), fn already =>
                          M.If (already, M.Return (M.Atom (cBool true)),
                            let1 (seenPairTy, M.Tuple [a, b], fn pair =>
                              mkCons (seenPairTy, pair, seen, fn seen2 => M.Jump (jBody, [seen2]))))),
                        M.Jump (jBody, [seen])))))))))

      val fnTermEq = fd2 (#fTermEq rt, "pl_term_eq", [termTy, termTy], Ty.bool, fn (a, b) =>
        M.Return (appG (#fTermEqGo rt, [a, b, cInt 0, cNil seenPairTy])))

      (* 17. Standard term order (ISO 7.2.1): returns ~1 (LT), 0 (EQ), 1 (GT) *)
      val fnAtomName = fd1 (#fAtomName rt, "pl_atom_name", [Ty.int], Ty.string, fn aid =>
        let1 (Ty.int, prim1 ("vector_length", vectorTy Ty.string, Ty.int, aGlob (#gAtomNames rt)), fn len =>
          let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aid, cInt 0), fn ge0 =>
            M.If (ge0,
              let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, aid, len), fn lt =>
                M.If (lt, M.Return (prim2 ("vector_sub", vectorTy Ty.string, Ty.int, Ty.string, aGlob (#gAtomNames rt), aid)),
                      M.Return (prim1 ("int_to_string", Ty.int, Ty.string, aid)))),
              M.Return (prim1 ("int_to_string", Ty.int, Ty.string, aid))))))

      val fnTermRank = fd1 (#fTermRank rt, "pl_term_rank", [termTy], Ty.int, fn t =>
        M.Case (t, [
          (tagVar, M.Return (M.Atom (cInt 0))),
          (tagFloat, M.Return (M.Atom (cInt 1))),
          (tagFix, M.Return (M.Atom (cInt 2))),
          (tagInt, M.Return (M.Atom (cInt 2))),
          (tagRat, M.Return (M.Atom (cInt 3))),
          (tagAtom, M.Return (M.Atom (cInt 4))),
          (tagString, M.Return (M.Atom (cInt 5))),
          (tagBlob, M.Return (M.Atom (cInt 6))),
          (tagList, M.Return (M.Atom (cInt 7))),
          (tagStr, M.Return (M.Atom (cInt 7))),
          (tagStr1, M.Return (M.Atom (cInt 7))),
          (tagStr2, M.Return (M.Atom (cInt 7))),
          (tagStr3, M.Return (M.Atom (cInt 7))),
          (tagDict, M.Return (M.Atom (cInt 8)))
        ], NONE))

      fun emitIntCmp (x, y) =
        let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, x, y), fn lt =>
          M.If (lt, M.Return (M.Atom (cInt ~1)),
            let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, x, y), fn gt =>
              M.If (gt, M.Return (M.Atom (cInt 1)), M.Return (M.Atom (cInt 0))))))

      fun emitStrCmp (s1, s2) =
        let1 (Ty.bool, prim2 ("string_lt", Ty.string, Ty.string, Ty.bool, s1, s2), fn lt =>
          M.If (lt, M.Return (M.Atom (cInt ~1)),
            let1 (Ty.bool, prim2 ("string_gt", Ty.string, Ty.string, Ty.bool, s1, s2), fn gt =>
              M.If (gt, M.Return (M.Atom (cInt 1)), M.Return (M.Atom (cInt 0))))))

      fun emitIntInfCmp (x, y) =
        let1 (Ty.bool, prim2 ("intinf_lt", intinfTy, intinfTy, Ty.bool, x, y), fn lt =>
          M.If (lt, M.Return (M.Atom (cInt ~1)),
            let1 (Ty.bool, prim2 ("intinf_gt", intinfTy, intinfTy, Ty.bool, x, y), fn gt =>
              M.If (gt, M.Return (M.Atom (cInt 1)), M.Return (M.Atom (cInt 0))))))

      val fnTermCompareVec = fd6 (#fTermCompareVec rt, "pl_term_cmp_vec",
                                 [vectorTy termTy, vectorTy termTy, Ty.int, Ty.int, Ty.int, seenListTy],
                                 Ty.int, fn (v1, v2, i, len, depth, seen) =>
        let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, i, len), fn done =>
          M.If (done, M.Return (M.Atom (cInt 0)),
            let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v1, i), fn e1 =>
              let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v2, i), fn e2 =>
                let1 (Ty.int, appG (#fTermCompareGo rt, [e1, e2, depth, seen]), fn c =>
                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, c, cInt 0), fn eq =>
                    M.If (eq,
                      let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, i, cInt 1), fn i1 =>
                        M.Return (appG (#fTermCompareVec rt, [v1, v2, i1, len, depth, seen]))),
                      M.Return (M.Atom c)))))))))

      (* Extract compound (arity, functorName, argsVec) uniformly for ISO comparison *)
      fun compoundParts (t : M.atom, k : M.atom * M.atom * M.atom -> M.exp) : M.exp =
        let
          fun lookupFName (fid, k2) =
            let1 (Ty.int, prim2 ("vector_sub", vectorTy Ty.int, Ty.int, Ty.int, aGlob (#gFunctorAtoms rt), fid), fn aid =>
              let1 (Ty.string, appG (#fAtomName rt, [aid]), k2))
        in
          mkJoin3 ([Ty.int, Ty.string, vectorTy termTy], fn (ar, nm, vec) => k (ar, nm, vec), fn jDone =>
            M.Case (t, [
              (tagList,
               decon2 (tagList, termTy, [termTy, termTy], t, fn (h, tl) =>
                 emitVector (termTy, h, [h, tl], fn vec =>
                   let1 (Ty.string, appG (#fAtomName rt, [cInt (#idCons rt)]), fn nm =>
                     M.Jump (jDone, [cInt 2, nm, vec]))))),
              (tagStr1,
               decon2 (tagStr1, termTy, [Ty.int, termTy], t, fn (fid, a1) =>
                 emitVector (termTy, a1, [a1], fn vec =>
                   lookupFName (fid, fn nm => M.Jump (jDone, [cInt 1, nm, vec]))))),
              (tagStr2,
               decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], t, fn (fid, a1, a2) =>
                 emitVector (termTy, a1, [a1, a2], fn vec =>
                   lookupFName (fid, fn nm => M.Jump (jDone, [cInt 2, nm, vec]))))),
              (tagStr3,
               decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], t, fn (fid, a1, a2, a3) =>
                 emitVector (termTy, a1, [a1, a2, a3], fn vec =>
                   lookupFName (fid, fn nm => M.Jump (jDone, [cInt 3, nm, vec]))))),
              (tagStr,
               decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], t, fn (fid, vec) =>
                 let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn ar =>
                   lookupFName (fid, fn nm => M.Jump (jDone, [ar, nm, vec])))))
            ], SOME (M.Jump (jDone, [cInt 0, cStr "", aGlob (#gEmptyTermVec rt)]))))
        end

      val fnTermCompareGo = fd4 (#fTermCompareGo rt, "pl_term_cmp_go", [termTy, termTy, Ty.int, seenListTy], Ty.int,
        fn (a0, b0, depth, seen) =>
          emitDeref (rt, a0, fn a =>
            emitDeref (rt, b0, fn b =>
              let1 (Ty.bool, prim2 ("ptr_eq", termTy, termTy, Ty.bool, a, b), fn same =>
                M.If (same, M.Return (M.Atom (cInt 0)),
                  let1 (Ty.int, appG (#fTermRank rt, [a]), fn ra =>
                    let1 (Ty.int, appG (#fTermRank rt, [b]), fn rb =>
                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ra, rb), fn sameRank =>
                        M.If (sameRank,
                          let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, depth, cInt 64), fn chk =>
                            mkJoin1 ([seenListTy], fn seen' =>
                              let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, depth, cInt 1), fn d1 =>
                                M.Case (ra, [
                                  (0, (* Var by var_id *)
                                   M.Case (a, [
                                     (tagVar,
                                      M.Case (b, [
                                        (tagVar,
                                         let1 (bindRefTy, M.Decon (tagVar, termTy, a), fn va =>
                                           let1 (bindRefTy, M.Decon (tagVar, termTy, b), fn vb =>
                                             let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, va), fn ba =>
                                               let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, vb), fn bb =>
                                                 M.Case (ba, [
                                                   (tagUnbound,
                                                    decon3 (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], ba, fn (ida, _, _) =>
                                                      M.Case (bb, [
                                                        (tagUnbound,
                                                         decon3 (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], bb, fn (idb, _, _) =>
                                                           emitIntCmp (ida, idb)))
                                                      ], SOME (M.Return (M.Atom (cInt 0))))))
                                                 ], SOME (M.Return (M.Atom (cInt 0)))))))))
                                      ], SOME (M.Return (M.Atom (cInt 0)))))
                                   ], SOME (M.Return (M.Atom (cInt 0))))),
                                  (1, (* Float *)
                                   M.Case (a, [
                                     (tagFloat,
                                      M.Case (b, [
                                        (tagFloat,
                                         let1 (realTy, M.Decon (tagFloat, termTy, a), fn fa =>
                                           let1 (realTy, M.Decon (tagFloat, termTy, b), fn fb =>
                                             let1 (Ty.bool, prim2 ("real_lt", realTy, realTy, Ty.bool, fa, fb), fn lt =>
                                               M.If (lt, M.Return (M.Atom (cInt ~1)),
                                                 let1 (Ty.bool, prim2 ("real_gt", realTy, realTy, Ty.bool, fa, fb), fn gt =>
                                                   M.If (gt, M.Return (M.Atom (cInt 1)), M.Return (M.Atom (cInt 0)))))))))
                                      ], SOME (M.Return (M.Atom (cInt 0)))))
                                   ], SOME (M.Return (M.Atom (cInt 0))))),
                                  (2, (* Fix / Int *)
                                   M.Case (a, [
                                     (tagFix,
                                      let1 (Ty.int, M.Decon (tagFix, termTy, a), fn ia =>
                                        M.Case (b, [
                                          (tagFix,
                                           let1 (Ty.int, M.Decon (tagFix, termTy, b), fn ib =>
                                             emitIntCmp (ia, ib))),
                                          (tagInt,
                                           let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, ia), fn za =>
                                             let1 (intinfTy, M.Decon (tagInt, termTy, b), fn zb =>
                                               emitIntInfCmp (za, zb))))
                                        ], SOME (M.Return (M.Atom (cInt 0)))))),
                                     (tagInt,
                                      let1 (intinfTy, M.Decon (tagInt, termTy, a), fn za =>
                                        M.Case (b, [
                                          (tagInt,
                                           let1 (intinfTy, M.Decon (tagInt, termTy, b), fn zb =>
                                             emitIntInfCmp (za, zb))),
                                          (tagFix,
                                           let1 (Ty.int, M.Decon (tagFix, termTy, b), fn ib =>
                                             let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, ib), fn zb =>
                                               emitIntInfCmp (za, zb))))
                                        ], SOME (M.Return (M.Atom (cInt 0))))))
                                   ], SOME (M.Return (M.Atom (cInt 0))))),
                                  (3, (* Rat: p1*q2 vs p2*q1 *)
                                   M.Case (a, [
                                     (tagRat,
                                      M.Case (b, [
                                        (tagRat,
                                         decon2 (tagRat, termTy, [intinfTy, intinfTy], a, fn (pa, qa) =>
                                           decon2 (tagRat, termTy, [intinfTy, intinfTy], b, fn (pb, qb) =>
                                             let1 (intinfTy, prim2 ("intinf_mul", intinfTy, intinfTy, intinfTy, pa, qb), fn lhs =>
                                               let1 (intinfTy, prim2 ("intinf_mul", intinfTy, intinfTy, intinfTy, pb, qa), fn rhs =>
                                                 emitIntInfCmp (lhs, rhs))))))
                                      ], SOME (M.Return (M.Atom (cInt 0)))))
                                   ], SOME (M.Return (M.Atom (cInt 0))))),
                                  (4, (* Atom by name *)
                                   M.Case (a, [
                                     (tagAtom,
                                      M.Case (b, [
                                        (tagAtom,
                                         let1 (Ty.int, M.Decon (tagAtom, termTy, a), fn ia =>
                                           let1 (Ty.int, M.Decon (tagAtom, termTy, b), fn ib =>
                                             let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ia, ib), fn sameA =>
                                               M.If (sameA, M.Return (M.Atom (cInt 0)),
                                                 let1 (Ty.string, appG (#fAtomName rt, [ia]), fn na =>
                                                   let1 (Ty.string, appG (#fAtomName rt, [ib]), fn nb =>
                                                     emitStrCmp (na, nb))))))))
                                      ], SOME (M.Return (M.Atom (cInt 0)))))
                                   ], SOME (M.Return (M.Atom (cInt 0))))),
                                  (5, (* String *)
                                   M.Case (a, [
                                     (tagString,
                                      M.Case (b, [
                                        (tagString,
                                         let1 (Ty.string, M.Decon (tagString, termTy, a), fn sa =>
                                           let1 (Ty.string, M.Decon (tagString, termTy, b), fn sb =>
                                             emitStrCmp (sa, sb))))
                                      ], SOME (M.Return (M.Atom (cInt 0)))))
                                   ], SOME (M.Return (M.Atom (cInt 0))))),
                                  (6, (* Blob *)
                                   M.Case (a, [
                                     (tagBlob,
                                      M.Case (b, [
                                        (tagBlob,
                                         decon2 (tagBlob, termTy, [Ty.int, Ty.int], a, fn (ka, ha) =>
                                           decon2 (tagBlob, termTy, [Ty.int, Ty.int], b, fn (kb, hb) =>
                                             let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ka, kb), fn ek =>
                                               M.If (ek, emitIntCmp (ha, hb), emitIntCmp (ka, kb))))))
                                      ], SOME (M.Return (M.Atom (cInt 0)))))
                                   ], SOME (M.Return (M.Atom (cInt 0))))),
                                  (7, (* Compound: arity, then functor name, then args *)
                                   compoundParts (a, fn (ara, nma, va) =>
                                     compoundParts (b, fn (arb, nmb, vb) =>
                                       let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ara, arb), fn ear =>
                                         M.If (ear,
                                           let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nma, nmb), fn enm =>
                                             M.If (enm,
                                               M.Return (appG (#fTermCompareVec rt, [va, vb, cInt 0, ara, d1, seen'])),
                                               emitStrCmp (nma, nmb))),
                                           emitIntCmp (ara, arb))))))
                                ], SOME (M.Return (M.Atom (cInt 0))))),
                            fn jBody =>
                              M.If (chk,
                                let1 (Ty.bool, appG (#fUnifySeen rt, [a, b, seen]), fn already =>
                                  M.If (already, M.Return (M.Atom (cInt 0)),
                                    let1 (seenPairTy, M.Tuple [a, b], fn pair =>
                                      mkCons (seenPairTy, pair, seen, fn seen2 => M.Jump (jBody, [seen2]))))),
                                M.Jump (jBody, [seen])))),
                          emitIntCmp (ra, rb))))))))))

      val fnTermCompare = fd2 (#fTermCompare rt, "pl_term_compare", [termTy, termTy], Ty.int, fn (a, b) =>
        M.Return (appG (#fTermCompareGo rt, [a, b, cInt 0, cNil seenPairTy])))

      (* 18. copy_term (preserves variable sharing; strips attributes) *)
      val fnCopyLookupVar = fd2 (#fCopyLookupVar rt, "pl_copy_lookup_var", [bindRefTy, Ty.refTy varMapTy], termTy, fn (cell, mapRef) =>
        let1 (varMapTy, prim1 ("ref_get", Ty.refTy varMapTy, varMapTy, mapRef), fn cur =>
          let
            val lFn = fresh ()
            val xsVar = fresh ()
            val lDef : M.fundef = {
              name = lFn, label = NONE, place = NONE, tyvars = [], params = [(xsVar, varMapTy)], result = termTy,
              body =
                M.Case (aVar xsVar, [
                  (nilTag,
                   let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn nv =>
                     let1 (varMapEntryTy, M.Tuple [cell, nv], fn entry =>
                       mkCons (varMapEntryTy, entry, cur, fn next =>
                         letU (prim2 ("ref_set", Ty.refTy varMapTy, varMapTy, Ty.unit, mapRef, next),
                           M.Return (M.Atom nv)))))),
                  (consTag,
                   decon2 (consTag, varMapTy, [varMapEntryTy, varMapTy], aVar xsVar, fn (hdEntry, rest) =>
                     let1 (bindRefTy, M.Select (0, hdEntry), fn r =>
                       let1 (Ty.bool, prim2 ("ptr_eq", bindRefTy, bindRefTy, Ty.bool, cell, r), fn hit =>
                         M.If (hit, M.Return (M.Select (1, hdEntry)), M.Return (M.App (aVar lFn, [rest])))))))
                ], NONE)
            }
          in
            M.Fun ([lDef], M.Return (M.App (aVar lFn, [cur])))
          end))

      val fnCopyGo = fd3 (#fCopyGo rt, "pl_copy_go", [termTy, Ty.refTy varMapTy, Ty.int], termTy, fn (t0, mapRef, depth) =>
        let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, depth, cInt 256), fn lim =>
          M.If (lim, M.Return (M.Atom t0),
            emitDeref (rt, t0, fn t =>
              let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, depth, cInt 1), fn d1 =>
                M.Case (t, [
                  (tagVar,
                   let1 (bindRefTy, M.Decon (tagVar, termTy, t), fn r =>
                     M.Return (appG (#fCopyLookupVar rt, [r, mapRef])))),
                  (tagList,
                   decon2 (tagList, termTy, [termTy, termTy], t, fn (h, tl) =>
                     let1 (termTy, appG (#fCopyGo rt, [h, mapRef, d1]), fn h' =>
                       let1 (termTy, appG (#fCopyGo rt, [tl, mapRef, d1]), fn tl' =>
                         mkConN (tagList, termTy, [termTy, termTy], [h', tl'], fn r => M.Return (M.Atom r)))))),
                  (tagStr1,
                   decon2 (tagStr1, termTy, [Ty.int, termTy], t, fn (fid, a1) =>
                     let1 (termTy, appG (#fCopyGo rt, [a1, mapRef, d1]), fn a1' =>
                       mkConN (tagStr1, termTy, [Ty.int, termTy], [fid, a1'], fn r => M.Return (M.Atom r))))),
                  (tagStr2,
                   decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], t, fn (fid, a1, a2) =>
                     let1 (termTy, appG (#fCopyGo rt, [a1, mapRef, d1]), fn a1' =>
                       let1 (termTy, appG (#fCopyGo rt, [a2, mapRef, d1]), fn a2' =>
                         mkConN (tagStr2, termTy, [Ty.int, termTy, termTy], [fid, a1', a2'], fn r => M.Return (M.Atom r)))))),
                  (tagStr3,
                   decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], t, fn (fid, a1, a2, a3) =>
                     let1 (termTy, appG (#fCopyGo rt, [a1, mapRef, d1]), fn a1' =>
                       let1 (termTy, appG (#fCopyGo rt, [a2, mapRef, d1]), fn a2' =>
                         let1 (termTy, appG (#fCopyGo rt, [a3, mapRef, d1]), fn a3' =>
                           mkConN (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], [fid, a1', a2', a3'], fn r => M.Return (M.Atom r))))))),
                  (tagStr,
                   decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], t, fn (fid, vec) =>
                     let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn len =>
                       let1 (arrayTy termTy, prim2 ("array_new", Ty.int, termTy, arrayTy termTy, len, aGlob (#gNilAtom rt)), fn arr =>
                         let
                           val lFn = fresh ()
                           val iVar = fresh ()
                           val lDef : M.fundef = {
                             name = lFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.unit,
                             body =
                               let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, len), fn done =>
                                 M.If (done, M.Return (M.Atom M.Unit),
                                   let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, aVar iVar), fn e =>
                                     let1 (termTy, appG (#fCopyGo rt, [e, mapRef, d1]), fn e' =>
                                       letU (prim3 ("array_update", arrayTy termTy, Ty.int, termTy, Ty.unit, arr, aVar iVar, e'),
                                         let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                                           M.Return (M.App (aVar lFn, [i1]))))))))
                           }
                         in
                           M.Fun ([lDef],
                             letU (M.App (aVar lFn, [cInt 0]),
                               let1 (vectorTy termTy, prim1 ("array_to_vector", arrayTy termTy, vectorTy termTy, arr), fn vec' =>
                                 mkConN (tagStr, termTy, [Ty.int, vectorTy termTy], [fid, vec'], fn r => M.Return (M.Atom r)))))
                         end)))),
                  (tagDict,
                   decon2 (tagDict, termTy, [termTy, Ty.refTy (vectorTy kvTy)], t, fn (tg, kvsRef) =>
                     let1 (vectorTy kvTy, prim1 ("ref_get", Ty.refTy (vectorTy kvTy), vectorTy kvTy, kvsRef), fn kvs =>
                       let1 (termTy, appG (#fCopyGo rt, [tg, mapRef, d1]), fn tg' =>
                         let1 (Ty.int, prim1 ("vector_length", vectorTy kvTy, Ty.int, kvs), fn len =>
                           let1 (kvTy, M.Tuple [cInt 0, aGlob (#gNilAtom rt)], fn dk =>
                             let1 (arrayTy kvTy, prim2 ("array_new", Ty.int, kvTy, arrayTy kvTy, len, dk), fn arr =>
                               let
                                 val lFn = fresh ()
                                 val iVar = fresh ()
                                 val lDef : M.fundef = {
                                   name = lFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.unit,
                                   body =
                                     let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, len), fn done =>
                                       M.If (done, M.Return (M.Atom M.Unit),
                                         let1 (kvTy, prim2 ("vector_sub", vectorTy kvTy, Ty.int, kvTy, kvs, aVar iVar), fn p =>
                                           let1 (Ty.int, M.Select (0, p), fn k =>
                                             let1 (termTy, M.Select (1, p), fn v =>
                                               let1 (termTy, appG (#fCopyGo rt, [v, mapRef, d1]), fn v' =>
                                                 let1 (kvTy, M.Tuple [k, v'], fn p' =>
                                                   letU (prim3 ("array_update", arrayTy kvTy, Ty.int, kvTy, Ty.unit, arr, aVar iVar, p'),
                                                     let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                                                       M.Return (M.App (aVar lFn, [i1])))))))))))
                                 }
                               in
                                 M.Fun ([lDef],
                                   letU (M.App (aVar lFn, [cInt 0]),
                                     let1 (vectorTy kvTy, prim1 ("array_to_vector", arrayTy kvTy, vectorTy kvTy, arr), fn kvs' =>
                                       let1 (Ty.refTy (vectorTy kvTy), prim1 ("ref_new", vectorTy kvTy, Ty.refTy (vectorTy kvTy), kvs'), fn kvsRef' =>
                                         mkConN (tagDict, termTy, [termTy, Ty.refTy (vectorTy kvTy)], [tg', kvsRef'], fn r => M.Return (M.Atom r))))))
                               end)))))))
                ], SOME (M.Return (M.Atom t))))))))

      val fnCopyTerm = fd1 (#fCopyTerm rt, "pl_copy_term", [termTy], termTy, fn t =>
        let1 (Ty.refTy varMapTy, prim1 ("ref_new", varMapTy, Ty.refTy varMapTy, cNil varMapEntryTy), fn m =>
          M.Return (appG (#fCopyGo rt, [t, m, cInt 0]))))

      (* 19. ground & acyclic_term (cycle-safe via pointer path list) *)
      val termListTy = Ty.list termTy
      fun memTerm (x : M.atom, xs : M.atom, onHit : M.exp, onMiss : M.exp) : M.exp =
        let
          val mFn = fresh ()
          val lVar = fresh ()
          val mDef : M.fundef = {
            name = mFn, label = NONE, place = NONE, tyvars = [], params = [(lVar, termListTy)], result = Ty.bool,
            body =
              M.Case (aVar lVar, [
                (nilTag, M.Return (M.Atom (cBool false))),
                (consTag,
                 decon2 (consTag, termListTy, [termTy, termListTy], aVar lVar, fn (h, tl) =>
                   let1 (Ty.bool, prim2 ("ptr_eq", termTy, termTy, Ty.bool, x, h), fn eq =>
                     M.If (eq, M.Return (M.Atom (cBool true)), M.Return (M.App (aVar mFn, [tl]))))))
              ], NONE)
          }
        in
          M.Fun ([mDef],
            let1 (Ty.bool, M.App (aVar mFn, [xs]), fn hit => M.If (hit, onHit, onMiss)))
        end

      fun mkCompoundPred (self : int, onVar : bool, onCycle : bool) : M.atom * M.atom -> M.exp =
        fn (t0, seen) =>
          emitDeref (rt, t0, fn t =>
            M.Case (t, [
              (tagVar, M.Return (M.Atom (cBool onVar))),
              (tagList,
               memTerm (t, seen, M.Return (M.Atom (cBool onCycle)),
                 mkCons (termTy, t, seen, fn s' =>
                   decon2 (tagList, termTy, [termTy, termTy], t, fn (h, tl) =>
                     let1 (Ty.bool, appG (self, [h, s']), fn ok =>
                       M.If (ok, M.Return (appG (self, [tl, s'])), M.Return (M.Atom (cBool false)))))))),
              (tagStr1,
               memTerm (t, seen, M.Return (M.Atom (cBool onCycle)),
                 mkCons (termTy, t, seen, fn s' =>
                   decon2 (tagStr1, termTy, [Ty.int, termTy], t, fn (_, a1) =>
                     M.Return (appG (self, [a1, s'])))))),
              (tagStr2,
               memTerm (t, seen, M.Return (M.Atom (cBool onCycle)),
                 mkCons (termTy, t, seen, fn s' =>
                   decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], t, fn (_, a1, a2) =>
                     let1 (Ty.bool, appG (self, [a1, s']), fn ok =>
                       M.If (ok, M.Return (appG (self, [a2, s'])), M.Return (M.Atom (cBool false)))))))),
              (tagStr3,
               memTerm (t, seen, M.Return (M.Atom (cBool onCycle)),
                 mkCons (termTy, t, seen, fn s' =>
                   decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], t, fn (_, a1, a2, a3) =>
                     let1 (Ty.bool, appG (self, [a1, s']), fn o1 =>
                       M.If (o1,
                         let1 (Ty.bool, appG (self, [a2, s']), fn o2 =>
                           M.If (o2, M.Return (appG (self, [a3, s'])), M.Return (M.Atom (cBool false)))),
                         M.Return (M.Atom (cBool false)))))))),
              (tagStr,
               memTerm (t, seen, M.Return (M.Atom (cBool onCycle)),
                 mkCons (termTy, t, seen, fn s' =>
                   decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], t, fn (_, vec) =>
                     let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn len =>
                       let
                         val lFn = fresh ()
                         val iVar = fresh ()
                         val lDef : M.fundef = {
                           name = lFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.bool,
                           body =
                             let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, len), fn done =>
                               M.If (done, M.Return (M.Atom (cBool true)),
                                 let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, aVar iVar), fn e =>
                                   let1 (Ty.bool, appG (self, [e, s']), fn ok =>
                                     M.If (ok,
                                       let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                                         M.Return (M.App (aVar lFn, [i1]))),
                                       M.Return (M.Atom (cBool false)))))))
                         }
                       in
                         M.Fun ([lDef], M.Return (M.App (aVar lFn, [cInt 0])))
                       end))))),
              (tagDict,
               memTerm (t, seen, M.Return (M.Atom (cBool onCycle)),
                 mkCons (termTy, t, seen, fn s' =>
                   decon2 (tagDict, termTy, [termTy, Ty.refTy (vectorTy kvTy)], t, fn (tg, kvsRef) =>
                     let1 (vectorTy kvTy, prim1 ("ref_get", Ty.refTy (vectorTy kvTy), vectorTy kvTy, kvsRef), fn kvs =>
                       let1 (Ty.bool, appG (self, [tg, s']), fn ot =>
                         M.If (ot,
                           let1 (Ty.int, prim1 ("vector_length", vectorTy kvTy, Ty.int, kvs), fn len =>
                             let
                               val lFn = fresh ()
                               val iVar = fresh ()
                               val lDef : M.fundef = {
                                 name = lFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.bool,
                                 body =
                                   let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, len), fn done =>
                                     M.If (done, M.Return (M.Atom (cBool true)),
                                       let1 (kvTy, prim2 ("vector_sub", vectorTy kvTy, Ty.int, kvTy, kvs, aVar iVar), fn p =>
                                         let1 (termTy, M.Select (1, p), fn v =>
                                           let1 (Ty.bool, appG (self, [v, s']), fn ok =>
                                             M.If (ok,
                                               let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                                                 M.Return (M.App (aVar lFn, [i1]))),
                                               M.Return (M.Atom (cBool false))))))))
                               }
                             in
                               M.Fun ([lDef], M.Return (M.App (aVar lFn, [cInt 0])))
                             end),
                           M.Return (M.Atom (cBool false)))))))))
            ], SOME (M.Return (M.Atom (cBool true)))))

      val fnGroundGo = fd2 (#fGroundGo rt, "pl_ground_go", [termTy, termListTy], Ty.bool, fn (t, s) =>
        mkCompoundPred (#fGroundGo rt, false, true) (t, s))
      val fnGround = fd1 (#fGround rt, "pl_ground", [termTy], Ty.bool, fn t =>
        M.Return (appG (#fGroundGo rt, [t, cNil termTy])))

      val fnAcyclicGo = fd2 (#fAcyclicGo rt, "pl_acyclic_go", [termTy, termListTy], Ty.bool, fn (t, s) =>
        mkCompoundPred (#fAcyclicGo rt, true, false) (t, s))
      val fnAcyclic = fd1 (#fAcyclic rt, "pl_acyclic", [termTy], Ty.bool, fn t =>
        M.Return (appG (#fAcyclicGo rt, [t, cNil termTy])))

      (* 20. Attributed variable helpers: put_attr / get_attr / del_attr *)
      val fnPutAttr = fd3 (#fPutAttr rt, "pl_put_attr", [termTy, Ty.int, termTy], Ty.bool, fn (t0, modId, aval) =>
        emitDeref (rt, t0, fn t =>
          M.Case (t, [
            (tagVar,
             let1 (bindRefTy, M.Decon (tagVar, termTy, t), fn cell =>
               let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, cell), fn old =>
                 M.Case (old, [
                   (tagUnbound,
                    decon3 (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], old, fn (vid, vgen, attrs) =>
                      let
                        val updFn = fresh ()
                        val aVar' = fresh ()
                        val updDef : M.fundef = {
                          name = updFn, label = NONE, place = NONE, tyvars = [], params = [(aVar', attrTy)], result = attrTy,
                          body =
                            M.Case (aVar aVar', [
                              (tagAttrNil,
                               mkConN (tagAttrEntry, attrTy, [Ty.int, termTy, attrTy], [modId, aval, aGlob (#gAttrNil rt)], fn r => M.Return (M.Atom r))),
                              (tagAttrEntry,
                               decon3 (tagAttrEntry, attrTy, [Ty.int, termTy, attrTy], aVar aVar', fn (m, v, rest) =>
                                 let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, m, modId), fn eq =>
                                   M.If (eq,
                                     mkConN (tagAttrEntry, attrTy, [Ty.int, termTy, attrTy], [modId, aval, rest], fn r => M.Return (M.Atom r)),
                                     let1 (attrTy, M.App (aVar updFn, [rest]), fn rest' =>
                                       mkConN (tagAttrEntry, attrTy, [Ty.int, termTy, attrTy], [m, v, rest'], fn r => M.Return (M.Atom r)))))))
                            ], NONE)
                        }
                      in
                        M.Fun ([updDef],
                          let1 (attrTy, M.App (aVar updFn, [attrs]), fn attrs' =>
                            letU (appG (#fPushTrail rt, [cell, old]),
                              mkConN (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], [vid, vgen, attrs'], fn nb =>
                                letU (prim2 ("ref_set", bindRefTy, bindTy, Ty.unit, cell, nb),
                                  M.Return (M.Atom (cBool true)))))))
                      end))
                 ], SOME (M.Return (M.Atom (cBool false)))))))
          ], SOME (M.Return (M.Atom (cBool false))))))

      val fnGetAttr = fd2 (#fGetAttr rt, "pl_get_attr", [termTy, Ty.int], Ty.tuple [Ty.bool, termTy], fn (t0, modId) =>
        emitDeref (rt, t0, fn t =>
          M.Case (t, [
            (tagVar,
             let1 (bindRefTy, M.Decon (tagVar, termTy, t), fn cell =>
               let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, cell), fn b =>
                 M.Case (b, [
                   (tagUnbound,
                    decon3 (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], b, fn (_, _, attrs) =>
                      let
                        val fFn = fresh ()
                        val aVar' = fresh ()
                        val fDef : M.fundef = {
                          name = fFn, label = NONE, place = NONE, tyvars = [], params = [(aVar', attrTy)],
                          result = Ty.tuple [Ty.bool, termTy],
                          body =
                            M.Case (aVar aVar', [
                              (tagAttrNil, M.Return (M.Tuple [cBool false, aGlob (#gNilAtom rt)])),
                              (tagAttrEntry,
                               decon3 (tagAttrEntry, attrTy, [Ty.int, termTy, attrTy], aVar aVar', fn (m, v, rest) =>
                                 let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, m, modId), fn eq =>
                                   M.If (eq, M.Return (M.Tuple [cBool true, v]), M.Return (M.App (aVar fFn, [rest]))))))
                            ], NONE)
                        }
                      in
                        M.Fun ([fDef], M.Return (M.App (aVar fFn, [attrs])))
                      end))
                 ], SOME (M.Return (M.Tuple [cBool false, aGlob (#gNilAtom rt)]))))))
          ], SOME (M.Return (M.Tuple [cBool false, aGlob (#gNilAtom rt)])))))

      val fnDelAttr = fd2 (#fDelAttr rt, "pl_del_attr", [termTy, Ty.int], Ty.unit, fn (t0, modId) =>
        emitDeref (rt, t0, fn t =>
          M.Case (t, [
            (tagVar,
             let1 (bindRefTy, M.Decon (tagVar, termTy, t), fn cell =>
               let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, cell), fn old =>
                 M.Case (old, [
                   (tagUnbound,
                    decon3 (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], old, fn (vid, vgen, attrs) =>
                      let
                        val dFn = fresh ()
                        val aVar' = fresh ()
                        val dDef : M.fundef = {
                          name = dFn, label = NONE, place = NONE, tyvars = [], params = [(aVar', attrTy)], result = attrTy,
                          body =
                            M.Case (aVar aVar', [
                              (tagAttrNil, M.Return (M.Atom (aGlob (#gAttrNil rt)))),
                              (tagAttrEntry,
                               decon3 (tagAttrEntry, attrTy, [Ty.int, termTy, attrTy], aVar aVar', fn (m, v, rest) =>
                                 let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, m, modId), fn eq =>
                                   M.If (eq, M.Return (M.Atom rest),
                                     let1 (attrTy, M.App (aVar dFn, [rest]), fn rest' =>
                                       mkConN (tagAttrEntry, attrTy, [Ty.int, termTy, attrTy], [m, v, rest'], fn r => M.Return (M.Atom r)))))))
                            ], NONE)
                        }
                      in
                        M.Fun ([dDef],
                          let1 (attrTy, M.App (aVar dFn, [attrs]), fn attrs' =>
                            letU (appG (#fPushTrail rt, [cell, old]),
                              mkConN (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], [vid, vgen, attrs'], fn nb =>
                                M.Return (prim2 ("ref_set", bindRefTy, bindTy, Ty.unit, cell, nb))))))
                      end))
                 ], SOME (M.Return (M.Atom M.Unit))))))
          ], SOME (M.Return (M.Atom M.Unit)))))

      (* 21. Cut handle & Cont handle tables *)
      fun mkTableFuns (elemTy, arrRefG, cntRefG, dummyG, fAlloc, fLookup, lblPrefix) =
        let
          val allocF = fd1 (fAlloc, lblPrefix ^ "_alloc", [elemTy], Ty.int, fn v =>
            let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob cntRefG), fn id =>
              let1 (arrayTy elemTy, prim1 ("ref_get", Ty.refTy (arrayTy elemTy), arrayTy elemTy, aGlob arrRefG), fn arr =>
                let1 (Ty.int, prim1 ("array_length", arrayTy elemTy, Ty.int, arr), fn cap =>
                  let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, id, cap), fn full =>
                    mkJoin1 ([arrayTy elemTy], fn a' =>
                      letU (prim3 ("array_update", arrayTy elemTy, Ty.int, elemTy, Ty.unit, a', id, v),
                        let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, id, cInt 1), fn id1 =>
                          letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob cntRefG, id1),
                            M.Return (M.Atom id)))),
                    fn jStore =>
                      M.If (full,
                        let1 (Ty.int, prim2 ("int_mul", Ty.int, Ty.int, Ty.int, cap, cInt 2), fn cap2 =>
                          let1 (arrayTy elemTy, prim2 ("array_new", Ty.int, elemTy, arrayTy elemTy, cap2, aGlob dummyG), fn next =>
                            mkCopyLoop (elemTy, arr, next, cap,
                              letU (prim2 ("ref_set", Ty.refTy (arrayTy elemTy), arrayTy elemTy, Ty.unit, aGlob arrRefG, next),
                                M.Jump (jStore, [next]))))),
                        M.Jump (jStore, [arr]))))))))
          val lookupF = fd1 (fLookup, lblPrefix ^ "_lookup", [Ty.int], elemTy, fn id =>
            let1 (arrayTy elemTy, prim1 ("ref_get", Ty.refTy (arrayTy elemTy), arrayTy elemTy, aGlob arrRefG), fn arr =>
              M.Return (prim2 ("array_sub", arrayTy elemTy, Ty.int, elemTy, arr, id))))
        in
          (allocF, lookupF)
        end

      val (fnAllocCut, fnLookupCut) =
        mkTableFuns (#cutTy ct, #gCuts rt, #gCutCount rt, #gDummyCut rt, #fAllocCut rt, #fLookupCut rt, "pl_cut")
      val (fnAllocCont, fnLookupCont) =
        mkTableFuns (#contTy ct, #gConts rt, #gContCount rt, #gDummyCont rt, #fAllocCont rt, #fLookupCont rt, "pl_cont")
      val (fnAllocSlice, fnLookupSlice) =
        mkTableFuns (#ftrailTy ct, #gSlices rt, #gSliceCount rt, #gDummySlice rt, #fAllocSlice rt, #fLookupSlice rt, "pl_slice")

      val fnCpGen = fd1 (#fCpGen rt, "pl_cp_gen", [Ty.unit], Ty.int, fn _ =>
        M.Return (prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gCpGen rt))))
      val fnTrailMark = fd1 (#fTrailMark rt, "pl_trail_mark", [Ty.unit], Ty.int, fn _ =>
        M.Return (prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gTrailTop rt))))
      val fnSolverMark = fd1 (#fSolverMark rt, "pl_solver_mark", [Ty.unit], Ty.int, fn _ =>
        M.Return (M.Atom (cInt 0)))
      val fnSolverRestore = fd1 (#fSolverRestore rt, "pl_solver_restore", [Ty.int], Ty.unit, fn _ =>
        M.Return (M.Atom M.Unit))
      val fnCaptureSlice = fd1 (#fCaptureSlice rt, "pl_capture_slice", [Ty.int], Ty.int, fn base =>
        let1 (#ftrailTy ct, appG (#fTrailSlice rt, [base]), fn sl =>
          M.Return (appG (#fAllocSlice rt, [sl]))))
      val fnReplaySlice = fd1 (#fReplaySlice rt, "pl_replay_slice", [Ty.int], Ty.unit, fn hid =>
        let1 (#ftrailTy ct, appG (#fLookupSlice rt, [hid]), fn sl =>
          M.Return (appG (#fTrailReplay rt, [sl]))))
      val fnHasWakeups = fd1 (#fHasWakeups rt, "pl_has_wakeups", [Ty.unit], Ty.bool, fn _ =>
        let1 (Ty.list (#wakeupTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#wakeupTy ct)), Ty.list (#wakeupTy ct), aGlob (#gWakeups rt)), fn ws =>
          M.Case (ws, [
            (nilTag, M.Return (M.Atom (cBool false)))
          ], SOME (M.Return (M.Atom (cBool true))))))
      val fnClearWakeups = fd1 (#fClearWakeups rt, "pl_clear_wakeups", [Ty.unit], Ty.unit, fn _ =>
        M.Return (prim2 ("ref_set", Ty.refTy (Ty.list (#wakeupTy ct)), Ty.list (#wakeupTy ct), Ty.unit, aGlob (#gWakeups rt), cNil (#wakeupTy ct))))

      (* 22. Control stack helpers: prompt depth, catchers, delims *)
      val fnListLenPrompts = fd2 (#fListLenPrompts rt, "pl_len_prompts", [Ty.list (#promptTy ct), Ty.int], Ty.int, fn (ps, acc) =>
        M.Case (ps, [
          (nilTag, M.Return (M.Atom acc)),
          (consTag,
           decon2 (consTag, Ty.list (#promptTy ct), [#promptTy ct, Ty.list (#promptTy ct)], ps, fn (_, rest) =>
             let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, acc, cInt 1), fn a1 =>
               M.Return (appG (#fListLenPrompts rt, [rest, a1])))))
        ], NONE))

      val fnSyncPromptDepth = fd1 (#fSyncPromptDepth rt, "pl_sync_prompt_depth", [Ty.unit], Ty.unit, fn _ =>
        let1 (Ty.list (#promptTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), aGlob (#gPrompts rt)), fn ps =>
          let1 (Ty.int, appG (#fListLenPrompts rt, [ps, cInt 0]), fn n =>
            M.Return (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gPromptDepth rt), n)))))

      val fnRemoveCatcher = fd2 (#fRemoveCatcher rt, "pl_remove_catcher", [Ty.int, Ty.list (#catcherTy ct)], Ty.list (#catcherTy ct), fn (cid, cs) =>
        M.Case (cs, [
          (nilTag, M.Return (M.Atom (cNil (#catcherTy ct)))),
          (consTag,
           decon2 (consTag, Ty.list (#catcherTy ct), [#catcherTy ct, Ty.list (#catcherTy ct)], cs, fn (ce, rest) =>
             decon10 (0, #catcherTy ct, catcherFieldTys, ce, fn (id, _, _, _, _, _, _, _, _, _) =>
               let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, id, cid), fn hit =>
                 M.If (hit, M.Return (M.Atom rest),
                   let1 (Ty.list (#catcherTy ct), appG (#fRemoveCatcher rt, [cid, rest]), fn rest' =>
                     mkCons (#catcherTy ct, ce, rest', fn r => M.Return (M.Atom r))))))))
        ], NONE))

      val fnSplitCatchers = fd2 (#fSplitCatchers rt, "pl_split_catchers",
                                [Ty.list (#catcherTy ct), Ty.list (#catcherTy ct)],
                                Ty.list (#catcherTy ct), fn (base, cur) =>
        let
          val goFn = fresh ()
          val xsVar = fresh ()
          val baseIdVar = fresh ()
          val goDef : M.fundef = {
            name = goFn, label = NONE, place = NONE, tyvars = [],
            params = [(xsVar, Ty.list (#catcherTy ct))],
            result = Ty.list (#catcherTy ct),
            body =
              M.Case (aVar xsVar, [
                (nilTag, M.Return (M.Atom (cNil (#catcherTy ct)))),
                (consTag,
                 decon2 (consTag, Ty.list (#catcherTy ct), [#catcherTy ct, Ty.list (#catcherTy ct)], aVar xsVar, fn (ce, rest) =>
                   decon10 (0, #catcherTy ct, catcherFieldTys, ce, fn (id, _, _, _, _, _, _, _, _, _) =>
                     let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, id, aVar baseIdVar), fn stop =>
                       M.If (stop, M.Return (M.Atom (cNil (#catcherTy ct))),
                         let1 (Ty.list (#catcherTy ct), M.App (aVar goFn, [rest]), fn r =>
                           mkCons (#catcherTy ct, ce, r, fn res => M.Return (M.Atom res))))))))
              ], NONE)
          }
        in
          mkJoin1 ([Ty.int], fn bid =>
            M.Let (baseIdVar, ([], Ty.int), M.Atom bid,
              M.Fun ([goDef], M.Return (M.App (aVar goFn, [cur])))),
          fn jStart =>
            M.Case (base, [
              (nilTag, M.Jump (jStart, [cInt ~1])),
              (consTag,
               decon2 (consTag, Ty.list (#catcherTy ct), [#catcherTy ct, Ty.list (#catcherTy ct)], base, fn (ce, _) =>
                 decon10 (0, #catcherTy ct, catcherFieldTys, ce, fn (id, _, _, _, _, _, _, _, _, _) => M.Jump (jStart, [id]))))
            ], NONE))
        end)

      (* pop_delim (pid, ds) -> (found : bool, retSk : skTy, above : delim list, below : delim list) *)
      val popDelimResTy = Ty.tuple [Ty.bool, skTy, Ty.list (#delimTy ct), Ty.list (#delimTy ct)]
      val fnPopDelim = fd2 (#fPopDelim rt, "pl_pop_delim", [Ty.int, Ty.list (#delimTy ct)], popDelimResTy, fn (pid, ds) =>
        M.Case (ds, [
          (nilTag,
           mkFun1 (NONE, fkTy, Ty.unit, fn _ => M.Return (M.Atom M.Unit), fn dummySk =>
             M.Return (M.Tuple [cBool false, dummySk, cNil (#delimTy ct), cNil (#delimTy ct)]))),
          (consTag,
           decon2 (consTag, Ty.list (#delimTy ct), [#delimTy ct, Ty.list (#delimTy ct)], ds, fn (d, rest) =>
             let1 (Ty.int, M.Select (0, d), fn p =>
               let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, p, pid), fn hit =>
                 M.If (hit,
                   let1 (skTy, M.Select (1, d), fn rsk =>
                     M.Return (M.Tuple [cBool true, rsk, cNil (#delimTy ct), rest])),
                   let1 (popDelimResTy, appG (#fPopDelim rt, [pid, rest]), fn sub =>
                     let1 (Ty.bool, M.Select (0, sub), fn ok =>
                       let1 (skTy, M.Select (1, sub), fn rsk =>
                         let1 (Ty.list (#delimTy ct), M.Select (2, sub), fn above =>
                           let1 (Ty.list (#delimTy ct), M.Select (3, sub), fn below =>
                             mkCons (#delimTy ct, d, above, fn above' =>
                               M.Return (M.Tuple [ok, rsk, above', below]))))))))))))
        ], NONE))

      fun mkAppendFn (elemTy, fStamp, lbl) =
        fd2 (fStamp, lbl, [Ty.list elemTy, Ty.list elemTy], Ty.list elemTy, fn (xs, ys) =>
          M.Case (xs, [
            (nilTag, M.Return (M.Atom ys)),
            (consTag,
             decon2 (consTag, Ty.list elemTy, [elemTy, Ty.list elemTy], xs, fn (h, tl) =>
               let1 (Ty.list elemTy, appG (fStamp, [tl, ys]), fn rest =>
                 mkCons (elemTy, h, rest, fn r => M.Return (M.Atom r)))))
          ], NONE))

      val fnAppendDelims = mkAppendFn (#delimTy ct, #fAppendDelims rt, "pl_append_delims")
      val fnAppendCatchers = mkAppendFn (#catcherTy ct, #fAppendCatchers rt, "pl_append_catchers")

      val fnReanchorCatchers = fd8 (#fReanchorCatchers rt, "pl_reanchor_catchers",
        [Ty.list (#catcherTy ct), Ty.list (#catcherTy ct), Ty.list (#promptTy ct),
         Ty.list (#delimTy ct), Ty.int, Ty.int, Ty.int, fkTy],
        Ty.list (#catcherTy ct),
        fn (cs, baseC, liveP, liveD, mark, smark, curDD, rFk) =>
          M.Case (cs, [
            (nilTag, M.Return (M.Atom baseC)),
            (consTag,
             decon2 (consTag, Ty.list (#catcherTy ct), [#catcherTy ct, Ty.list (#catcherTy ct)], cs, fn (ce, rest) =>
               let1 (Ty.list (#catcherTy ct),
                     appG (#fReanchorCatchers rt, [rest, baseC, liveP, liveD, mark, smark, curDD, rFk]),
                     fn tail =>
                       decon10 (0, #catcherTy ct, catcherFieldTys, ce, fn (cid, _, _, _, _, _, _, _, _, inv) =>
                         mkConN (0, #catcherTy ct, catcherFieldTys,
                                 [cid, mark, smark, curDD, tail, liveP, liveD, rFk, cBool true, inv], fn ce' =>
                           mkCons (#catcherTy ct, ce', tail, fn res => M.Return (M.Atom res)))))))
          ], NONE))

      (* 23. Wakeups: reverse queue for FIFO and dispatch *)
      val fnRevWakeups = fd2 (#fRevWakeups rt, "pl_rev_wakeups",
                             [Ty.list (#wakeupTy ct), Ty.list (#wakeupTy ct)],
                             Ty.list (#wakeupTy ct), fn (xs, acc) =>
        M.Case (xs, [
          (nilTag, M.Return (M.Atom acc)),
          (consTag,
           decon2 (consTag, Ty.list (#wakeupTy ct), [#wakeupTy ct, Ty.list (#wakeupTy ct)], xs, fn (h, tl) =>
             mkCons (#wakeupTy ct, h, acc, fn acc' => M.Return (appG (#fRevWakeups rt, [tl, acc'])))))
        ], NONE))

      val fnFlushWakeups = fd2 (#fFlushWakeups rt, "pl_flush_wakeups", [skTy, fkTy], Ty.unit, fn (sk, fk) =>
        (* Keep sk in a local ref cell so Simplify never specialises pl_flush_wakeups on contSk closures (O(N^2) blowup). *)
        let1 (Ty.refTy skTy, prim1 ("ref_new", skTy, Ty.refTy skTy, sk), fn skRef =>
        let1 (Ty.list (#wakeupTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#wakeupTy ct)), Ty.list (#wakeupTy ct), aGlob (#gWakeups rt)), fn ws =>
          M.Case (ws, [
            (nilTag, let1 (skTy, prim1 ("ref_get", Ty.refTy skTy, skTy, skRef), fn skVal => M.Return (app1 (skVal, fk))))
          ], SOME (
            letU (prim2 ("ref_set", Ty.refTy (Ty.list (#wakeupTy ct)), Ty.list (#wakeupTy ct), Ty.unit, aGlob (#gWakeups rt), cNil (#wakeupTy ct)),
              case wakeupHookStampOpt of
                NONE => let1 (skTy, prim1 ("ref_get", Ty.refTy skTy, skTy, skRef), fn skVal => M.Return (app1 (skVal, fk)))
              | SOME hookG =>
                  let1 (Ty.list (#wakeupTy ct), appG (#fRevWakeups rt, [ws, cNil (#wakeupTy ct)]), fn fifo =>
                    let
                      val runWs = fresh ()
                      val remVar = fresh ()
                      val curFkVar = fresh ()
                      val runAttrs = fresh ()
                      val aVar' = fresh ()
                      val vTermVar = fresh ()
                      val restWsVar = fresh ()
                      val fkVar2 = fresh ()
                      (* runAttrs(attrs, boundVal, restWs, curFk) *)
                      val runAttrsDef : M.fundef = {
                        name = runAttrs, label = NONE, place = NONE, tyvars = [],
                        params = [(aVar', attrTy), (vTermVar, termTy), (restWsVar, Ty.list (#wakeupTy ct)), (fkVar2, fkTy)],
                        result = Ty.unit,
                        body =
                          M.Case (aVar aVar', [
                            (tagAttrNil, M.Return (M.App (aVar runWs, [aVar restWsVar, aVar fkVar2]))),
                            (tagAttrEntry,
                             decon3 (tagAttrEntry, attrTy, [Ty.int, termTy, attrTy], aVar aVar', fn (modId, aval, moreAttrs) =>
                               let1 (termTy, M.Con (tagAtom, termTy, modId), fn modTerm =>
                                 mkFun1 (NONE, fkTy, Ty.unit, fn fkNext =>
                                   M.Return (M.App (aVar runAttrs, [moreAttrs, aVar vTermVar, aVar restWsVar, fkNext])),
                                 fn skNext =>
                                   M.Return (appG (hookG, [modTerm, aval, aVar vTermVar, skNext, aVar fkVar2]))))))
                          ], NONE)
                      }
                      and runWsDef : M.fundef = {
                        name = runWs, label = NONE, place = NONE, tyvars = [],
                        params = [(remVar, Ty.list (#wakeupTy ct)), (curFkVar, fkTy)],
                        result = Ty.unit,
                        body =
                          M.Case (aVar remVar, [
                            (nilTag, let1 (skTy, prim1 ("ref_get", Ty.refTy skTy, skTy, skRef), fn skVal => M.Return (appG (#fFlushWakeups rt, [skVal, aVar curFkVar])))),
                            (consTag,
                             decon2 (consTag, Ty.list (#wakeupTy ct), [#wakeupTy ct, Ty.list (#wakeupTy ct)], aVar remVar, fn (w, rest) =>
                               let1 (attrTy, M.Select (1, w), fn attrs =>
                                 let1 (termTy, M.Select (2, w), fn bval =>
                                   M.Return (M.App (aVar runAttrs, [attrs, bval, rest, aVar curFkVar]))))))
                          ], NONE)
                      }
                    in
                      M.Fun ([runWsDef, runAttrsDef], M.Return (M.App (aVar runWs, [fifo, fk])))
                    end)))))))

      (* 24. do_throw (explicit catcher stack + solver restore + direct-depth escape!) *)
      val escapePayloadTy = Ty.tuple [Ty.int, Ty.arrow (termTy, Ty.unit), termTy]
      val fnDoThrow = fd1 (#fDoThrow rt, "pl_do_throw", [termTy], Ty.unit, fn ball =>
        let1 (termTy, appG (#fCopyTerm rt, [ball]), fn ballCopy =>
          let1 (Ty.list (#catcherTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), aGlob (#gCatchers rt)), fn cs =>
            M.Case (cs, [
              (nilTag,
               let1 (Ty.exn, M.MkExn (aGlob (#gExnUncaught rt), ballCopy), fn ex => M.Raise ex)),
              (consTag,
               decon2 (consTag, Ty.list (#catcherTy ct), [#catcherTy ct, Ty.list (#catcherTy ct)], cs, fn (ce, _) =>
                 decon10 (0, #catcherTy ct, catcherFieldTys, ce, fn (_, mark, smark, cdd, savedC, savedP, savedD, hFk, isReanc, invoke) =>
                   letU (appG (#fTrailUndo rt, [mark]),
                     letU (appG (#fSolverRestore rt, [smark]),
                       letU (appG (#fClearWakeups rt, [M.Unit]),
                         letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), savedC),
                           letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), savedP),
                             letU (appG (#fSyncPromptDepth rt, [M.Unit]),
                               letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), savedD),
                                 let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gDirectDepth rt)), fn curDD =>
                                   let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, curDD, cdd), fn needUnwind =>
                                     M.If (needUnwind,
                                       mkFun1 (NONE, termTy, Ty.unit, fn bArg =>
                                         let1 (Ty.tuple [termTy, fkTy, Ty.bool], M.Tuple [bArg, hFk, isReanc], fn triple =>
                                           M.Return (app1 (invoke, triple))),
                                       fn wrappedInv =>
                                         let1 (escapePayloadTy, M.Tuple [cdd, wrappedInv, ballCopy], fn ep =>
                                           let1 (Ty.exn, M.MkExn (aGlob (#gExnDirectEscape rt), ep), fn ex => M.Raise ex))),
                                       let1 (Ty.tuple [termTy, fkTy, Ty.bool], M.Tuple [ballCopy, hFk, isReanc], fn triple =>
                                         M.Return (app1 (invoke, triple))))))))))))))))
            ], NONE))))

      (* 25. make_simple_error & canonical ISO occurs/shift error builders *)
      val fnMakeSimpleError = fd2 (#fMakeSimpleError rt, "pl_make_error", [Ty.int, Ty.string], termTy, fn (_, msg) =>
        M.Return (M.Con (tagString, termTy, msg)))

      val fnMakeOccursError = fd1 (#fMakeOccursError rt, "pl_make_occurs_error", [Ty.unit], termTy, fn _ =>
        let1 (termTy, M.Con (tagAtom, termTy, cInt (#idTerm rt)), fn tTerm =>
          mkConN (tagStr1, termTy, [Ty.int, termTy], [cInt (#fidRep1 rt), tTerm], fn inner =>
            let1 (termTy, M.Con (tagAtom, termTy, cInt (#idUnify rt)), fn ctx =>
              mkConN (tagStr2, termTy, [Ty.int, termTy, termTy], [cInt (#fidError2 rt), inner, ctx], fn res =>
                M.Return (M.Atom res))))))

      val fnMakeShiftError = fd1 (#fMakeShiftError rt, "pl_make_shift_error", [termTy], termTy, fn ballVal =>
        let1 (termTy, M.Con (tagAtom, termTy, cInt (#idReset rt)), fn tReset =>
          mkConN (tagStr2, termTy, [Ty.int, termTy, termTy], [cInt (#fidExist2 rt), tReset, ballVal], fn inner =>
            let1 (termTy, M.Con (tagAtom, termTy, cInt (#idShift rt)), fn ctx =>
              mkConN (tagStr2, termTy, [Ty.int, termTy, termTy], [cInt (#fidError2 rt), inner, ctx], fn res =>
                M.Return (M.Atom res))))))

      (* 26. print_intinf & print_term *)
      val fnPrintIntInf = fd1 (#fPrintIntInf rt, "pl_print_intinf", [intinfTy], Ty.unit, fn z =>
        let1 (Ty.bool, prim1 ("intinf_is_small", intinfTy, Ty.bool, z), fn sm =>
          M.If (sm,
            let1 (Ty.int, prim1 ("intinf_to_int", intinfTy, Ty.int, z), fn i =>
              let1 (Ty.string, prim1 ("int_to_string", Ty.int, Ty.string, i), fn s =>
                M.Return (prim1 ("print", Ty.string, Ty.unit, s)))),
            emitIntInf (IntInf.fromInt 0, fn z0 =>
              let1 (Ty.bool, prim2 ("intinf_lt", intinfTy, intinfTy, Ty.bool, z, z0), fn neg =>
                M.If (neg,
                  letU (prim1 ("print", Ty.string, Ty.unit, cStr "-"),
                    let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, z), fn nz =>
                      M.Return (appG (#fPrintIntInf rt, [nz])))),
                  emitIntInf (IntInf.fromInt 1000000000, fn b9 =>
                    let1 (intinfTy, prim2 ("intinf_quot", intinfTy, intinfTy, intinfTy, z, b9), fn q =>
                      let1 (intinfTy, prim2 ("intinf_rem", intinfTy, intinfTy, intinfTy, z, b9), fn r =>
                        letU (appG (#fPrintIntInf rt, [q]),
                          let1 (Ty.int, prim1 ("intinf_to_int", intinfTy, Ty.int, r), fn ri =>
                            let
                              val padFn = fresh ()
                              val sVar = fresh ()
                              val padDef : M.fundef = {
                                name = padFn, label = NONE, place = NONE, tyvars = [], params = [(sVar, Ty.string)], result = Ty.string,
                                body =
                                  let1 (Ty.int, prim1 ("string_size", Ty.string, Ty.int, aVar sVar), fn sz =>
                                    let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, sz, cInt 9), fn need =>
                                      M.If (need,
                                        let1 (Ty.string, prim2 ("string_concat", Ty.string, Ty.string, Ty.string, cStr "0", aVar sVar), fn s' =>
                                          M.Return (M.App (aVar padFn, [s']))),
                                        M.Return (M.Atom (aVar sVar)))))
                              }
                            in
                              let1 (Ty.string, prim1 ("int_to_string", Ty.int, Ty.string, ri), fn rs =>
                                M.Fun ([padDef],
                                  let1 (Ty.string, M.App (aVar padFn, [rs]), fn ps =>
                                    M.Return (prim1 ("print", Ty.string, Ty.unit, ps)))))
                            end)))))))))))

      val fnPrintTerm = fd1 (#fPrintTerm rt, "pl_print_term", [termTy], Ty.unit, fn t0 =>
        emitDeref (rt, t0, fn t =>
          M.Case (t, [
            (tagAtom,
             let1 (Ty.int, M.Decon (tagAtom, termTy, t), fn aid =>
               let1 (Ty.string, appG (#fAtomName rt, [aid]), fn s =>
                 M.Return (prim1 ("print", Ty.string, Ty.unit, s))))),
            (tagFix,
             let1 (Ty.int, M.Decon (tagFix, termTy, t), fn n =>
               let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, n, cInt 0), fn neg =>
                 M.If (neg,
                   let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, B.cIntInf (B.fixMin ())), fn isMin =>
                     M.If (isMin,
                       let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, n), fn z =>
                         M.Return (appG (#fPrintIntInf rt, [z]))),
                       letU (prim1 ("print", Ty.string, Ty.unit, cStr "-"),
                         let1 (Ty.int, prim1 ("int_neg", Ty.int, Ty.int, n), fn posN =>
                           let1 (Ty.string, prim1 ("int_to_string", Ty.int, Ty.string, posN), fn s =>
                             M.Return (prim1 ("print", Ty.string, Ty.unit, s))))))),
                   let1 (Ty.string, prim1 ("int_to_string", Ty.int, Ty.string, n), fn s =>
                     M.Return (prim1 ("print", Ty.string, Ty.unit, s))))))),
            (tagInt,
             let1 (intinfTy, M.Decon (tagInt, termTy, t), fn z =>
               M.Return (appG (#fPrintIntInf rt, [z])))),
            (tagFloat,
             let1 (realTy, M.Decon (tagFloat, termTy, t), fn r =>
               let1 (Ty.string, prim1 ("real_to_string", realTy, Ty.string, r), fn s =>
                 M.Return (prim1 ("print", Ty.string, Ty.unit, s))))),
            (tagString,
             let1 (Ty.string, M.Decon (tagString, termTy, t), fn s =>
               M.Return (prim1 ("print", Ty.string, Ty.unit, s)))),
            (tagVar,
             let1 (bindRefTy, M.Decon (tagVar, termTy, t), fn r =>
               let1 (bindTy, prim1 ("ref_get", bindRefTy, bindTy, r), fn b =>
                 M.Case (b, [
                   (tagUnbound,
                    decon3 (tagUnbound, bindTy, [Ty.int, Ty.int, attrTy], b, fn (vid, _, _) =>
                      letU (prim1 ("print", Ty.string, Ty.unit, cStr "_"),
                        let1 (Ty.string, prim1 ("int_to_string", Ty.int, Ty.string, vid), fn vs =>
                          M.Return (prim1 ("print", Ty.string, Ty.unit, vs))))))
                 ], SOME (M.Return (prim1 ("print", Ty.string, Ty.unit, cStr "_?")))))))
          ], SOME (
            let
               fun functorAtomOf (fid : M.atom, k : M.atom -> M.exp) : M.exp =
                 case plSupportOpt of
                   SOME ps => let1 (Ty.int, appG (#rtFunctorAtom ps, [fid]), k)
                 | NONE => let1 (Ty.int, prim2 ("vector_sub", vectorTy Ty.int, Ty.int, Ty.int, aGlob (#gFunctorAtoms rt), fid), k)
             in
               M.Case (t, [
              (tagList,
               decon2 (tagList, termTy, [termTy, termTy], t, fn (h, tl) =>
                 letU (prim1 ("print", Ty.string, Ty.unit, cStr "["),
                   letU (appG (#fPrintTerm rt, [h]),
                     letU (prim1 ("print", Ty.string, Ty.unit, cStr "|"),
                       letU (appG (#fPrintTerm rt, [tl]),
                         M.Return (prim1 ("print", Ty.string, Ty.unit, cStr "]")))))))),
              (tagStr1,
               decon2 (tagStr1, termTy, [Ty.int, termTy], t, fn (fid, a1) =>
                 functorAtomOf (fid, fn aid =>
                   let1 (Ty.string, appG (#fAtomName rt, [aid]), fn nm =>
                     letU (prim1 ("print", Ty.string, Ty.unit, nm),
                       letU (prim1 ("print", Ty.string, Ty.unit, cStr "("),
                         letU (appG (#fPrintTerm rt, [a1]),
                           M.Return (prim1 ("print", Ty.string, Ty.unit, cStr ")"))))))))),
              (tagStr2,
               decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], t, fn (fid, a1, a2) =>
                 functorAtomOf (fid, fn aid =>
                   let1 (Ty.string, appG (#fAtomName rt, [aid]), fn nm =>
                     letU (prim1 ("print", Ty.string, Ty.unit, nm),
                       letU (prim1 ("print", Ty.string, Ty.unit, cStr "("),
                         letU (appG (#fPrintTerm rt, [a1]),
                           letU (prim1 ("print", Ty.string, Ty.unit, cStr ","),
                             letU (appG (#fPrintTerm rt, [a2]),
                               M.Return (prim1 ("print", Ty.string, Ty.unit, cStr ")"))))))))))),
              (tagStr3,
               decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], t, fn (fid, a1, a2, a3) =>
                 functorAtomOf (fid, fn aid =>
                   let1 (Ty.string, appG (#fAtomName rt, [aid]), fn nm =>
                     letU (prim1 ("print", Ty.string, Ty.unit, nm),
                       letU (prim1 ("print", Ty.string, Ty.unit, cStr "("),
                         letU (appG (#fPrintTerm rt, [a1]),
                           letU (prim1 ("print", Ty.string, Ty.unit, cStr ","),
                             letU (appG (#fPrintTerm rt, [a2]),
                               letU (prim1 ("print", Ty.string, Ty.unit, cStr ","),
                                 letU (appG (#fPrintTerm rt, [a3]),
                                   M.Return (prim1 ("print", Ty.string, Ty.unit, cStr ")"))))))))))))),
              (tagStr,
               decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], t, fn (fid, vec) =>
                 functorAtomOf (fid, fn aid =>
                   let1 (Ty.string, appG (#fAtomName rt, [aid]), fn nm =>
                     letU (prim1 ("print", Ty.string, Ty.unit, nm),
                       letU (prim1 ("print", Ty.string, Ty.unit, cStr "("),
                         let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn len =>
                           let
                             val lFn = fresh ()
                             val iVar = fresh ()
                             val lDef : M.fundef = {
                               name = lFn, label = NONE, place = NONE, tyvars = [], params = [(iVar, Ty.int)], result = Ty.unit,
                               body =
                                 let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iVar, len), fn done =>
                                   M.If (done, M.Return (M.Atom M.Unit),
                                     let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, aVar iVar, cInt 0), fn sep =>
                                       mkJoin0 ([], fn () =>
                                         let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, aVar iVar), fn e =>
                                           letU (appG (#fPrintTerm rt, [e]),
                                             let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iVar, cInt 1), fn i1 =>
                                               M.Return (M.App (aVar lFn, [i1]))))),
                                       fn jElem =>
                                         M.If (sep, letU (prim1 ("print", Ty.string, Ty.unit, cStr ","), M.Jump (jElem, [])),
                                               M.Jump (jElem, []))))))
                             }
                           in
                             M.Fun ([lDef],
                               letU (M.App (aVar lFn, [cInt 0]),
                                 M.Return (prim1 ("print", Ty.string, Ty.unit, cStr ")"))))
                           end)))))))
            ], SOME (M.Return (prim1 ("print", Ty.string, Ty.unit, cStr "<term>")))) end))))

      val fnEvalArith = fd1 (#fEvalArith rt, "pl_eval_arith", [termTy], termTy, fn expr0 =>
        emitDeref (rt, expr0, fn expr =>
          let
            fun throwEval msg =
              let1 (termTy, appG (#fMakeSimpleError rt, [cInt (#idError rt), cStr msg]), fn ball =>
                letU (appG (#fDoThrow rt, [ball]), M.Return (M.Atom expr)))
            fun retFix i =
              let1 (termTy, M.Con (tagFix, termTy, i), fn tr => M.Return (M.Atom tr))
            fun retInt z =
              mkJoin1 ([termTy], fn tr => M.Return (M.Atom tr), fn jRet =>
                let1 (Ty.bool, prim1 ("intinf_is_small", intinfTy, Ty.bool, z), fn sm =>
                  M.If (sm,
                    let1 (Ty.int, prim1 ("intinf_to_int", intinfTy, Ty.int, z), fn zi =>
                      let1 (termTy, M.Con (tagFix, termTy, zi), fn tf => M.Jump (jRet, [tf]))),
                    let1 (termTy, M.Con (tagInt, termTy, z), fn ti => M.Jump (jRet, [ti])))))
            fun retReal r =
              let1 (termTy, M.Con (tagFloat, termTy, r), fn tr => M.Return (M.Atom tr))
            fun intToReal (z, k) =
              let1 (Ty.int, prim1 ("intinf_to_int", intinfTy, Ty.int, z), fn zi =>
                let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, zi), k))
            fun evalBin (fid, a1, a2) =
              let1 (Ty.int, prim2 ("vector_sub", vectorTy Ty.int, Ty.int, Ty.int, aGlob (#gFunctorAtoms rt), fid), fn aid =>
                let1 (Ty.string, appG (#fAtomName rt, [aid]), fn nm =>
                  let1 (termTy, appG (#fEvalArith rt, [a1]), fn v1 =>
                    let1 (termTy, appG (#fEvalArith rt, [a2]), fn v2 =>
                      let
                        fun isNm s = prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr s)
                        fun condChain ([], dflt) = dflt
                          | condChain ((s, k) :: rest, dflt) =
                              let1 (Ty.bool, isNm s, fn hit =>
                                M.If (hit, k (), condChain (rest, dflt)))
                        fun safeIntDiv (primNm, opNm, z1, z2) =
                          emitIntInf (IntInf.fromInt 0, fn z0 =>
                            let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, z2, z0), fn iz =>
                              M.If (iz, throwEval ("evaluation_error(zero_divisor, " ^ opNm ^ ")"),
                                let1 (intinfTy, prim2 (primNm, intinfTy, intinfTy, intinfTy, z1, z2), retInt))))
                        fun binIntOp (z1, z2) =
                          condChain ([
                            ("+", fn () => let1 (intinfTy, prim2 ("intinf_add", intinfTy, intinfTy, intinfTy, z1, z2), retInt)),
                            ("-", fn () => let1 (intinfTy, prim2 ("intinf_sub", intinfTy, intinfTy, intinfTy, z1, z2), retInt)),
                            ("*", fn () => let1 (intinfTy, prim2 ("intinf_mul", intinfTy, intinfTy, intinfTy, z1, z2), retInt)),
                            ("//", fn () => safeIntDiv ("intinf_quot", "//", z1, z2)),
                            ("div", fn () => safeIntDiv ("intinf_div", "div", z1, z2)),
                            ("mod", fn () => safeIntDiv ("intinf_mod", "mod", z1, z2)),
                            ("rem", fn () => safeIntDiv ("intinf_rem", "rem", z1, z2)),
                            ("/", fn () =>
                              intToReal (z1, fn r1 =>
                                intToReal (z2, fn r2 =>
                                  let1 (realTy, prim2 ("real_div", realTy, realTy, realTy, r1, r2), retReal)))),
                            ("min", fn () =>
                              let1 (Ty.bool, prim2 ("intinf_lt", intinfTy, intinfTy, Ty.bool, z1, z2), fn lt =>
                                M.If (lt, M.Return (M.Atom v1), M.Return (M.Atom v2)))),
                            ("max", fn () =>
                              let1 (Ty.bool, prim2 ("intinf_gt", intinfTy, intinfTy, Ty.bool, z1, z2), fn gt =>
                                M.If (gt, M.Return (M.Atom v1), M.Return (M.Atom v2))))
                          ], throwEval "type_error(evaluable, is)")
                        fun binFixOp (x1, x2) =
                          let
                            fun inSafeRange (lo, hi, a, b, onOk, onOver) =
                              let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, a, B.cIntInf lo), fn a1 =>
                                M.If (a1,
                                  let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, a, B.cIntInf hi), fn a2 =>
                                    M.If (a2,
                                      let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, b, B.cIntInf lo), fn b1 =>
                                        M.If (b1,
                                          let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, b, B.cIntInf hi), fn b2 =>
                                            M.If (b2, onOk (), onOver ())),
                                          onOver ())),
                                      onOver ())),
                                  onOver ()))
                            fun promoteAnd (k) =
                              let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, x1), fn z1 =>
                                let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, x2), fn z2 => k (z1, z2)))
                            fun safeFixDiv (primFix, primBig, opNm) =
                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x2, cInt 0), fn iz =>
                                M.If (iz, throwEval ("evaluation_error(zero_divisor, " ^ opNm ^ ")"),
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x1, B.cIntInf (B.fixMin ())), fn isMin =>
                                    M.If (isMin,
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x2, cInt ~1), fn isM1 =>
                                        M.If (isM1,
                                          promoteAnd (fn (z1, z2) =>
                                            let1 (intinfTy, prim2 (primBig, intinfTy, intinfTy, intinfTy, z1, z2), retInt)),
                                          let1 (Ty.int, prim2 (primFix, Ty.int, Ty.int, Ty.int, x1, x2), retFix))),
                                      let1 (Ty.int, prim2 (primFix, Ty.int, Ty.int, Ty.int, x1, x2), retFix)))))
                          in
                            condChain ([
                              ("+", fn () =>
                                inSafeRange (B.addSafeMin (), B.addSafeMax (), x1, x2,
                                  fn () => let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, x1, x2), retFix),
                                  fn () => promoteAnd (fn (z1, z2) => let1 (intinfTy, prim2 ("intinf_add", intinfTy, intinfTy, intinfTy, z1, z2), retInt)))),
                              ("-", fn () =>
                                inSafeRange (B.addSafeMin (), B.addSafeMax (), x1, x2,
                                  fn () => let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, x1, x2), retFix),
                                  fn () => promoteAnd (fn (z1, z2) => let1 (intinfTy, prim2 ("intinf_sub", intinfTy, intinfTy, intinfTy, z1, z2), retInt)))),
                              ("*", fn () =>
                                inSafeRange (B.mulSafeMin (), B.mulSafeMax (), x1, x2,
                                  fn () => let1 (Ty.int, prim2 ("int_mul", Ty.int, Ty.int, Ty.int, x1, x2), retFix),
                                  fn () => promoteAnd (fn (z1, z2) => let1 (intinfTy, prim2 ("intinf_mul", intinfTy, intinfTy, intinfTy, z1, z2), retInt)))),
                              ("//", fn () => safeFixDiv ("int_quot", "intinf_quot", "//")),
                              ("div", fn () => safeFixDiv ("int_div", "intinf_div", "div")),
                              ("mod", fn () => safeFixDiv ("int_mod", "intinf_mod", "mod")),
                              ("rem", fn () => safeFixDiv ("int_rem", "intinf_rem", "rem")),
                              ("/", fn () =>
                                let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, x1), fn r1 =>
                                  let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, x2), fn r2 =>
                                    let1 (realTy, prim2 ("real_div", realTy, realTy, realTy, r1, r2), retReal)))),
                              ("min", fn () =>
                                let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, x1, x2), fn lt =>
                                  M.If (lt, M.Return (M.Atom v1), M.Return (M.Atom v2)))),
                              ("max", fn () =>
                                let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, x1, x2), fn gt =>
                                  M.If (gt, M.Return (M.Atom v1), M.Return (M.Atom v2))))
                            ], throwEval "type_error(evaluable, is)")
                          end
                        fun binRealOp (r1, r2) =
                          condChain ([
                            ("+", fn () => let1 (realTy, prim2 ("real_add", realTy, realTy, realTy, r1, r2), retReal)),
                            ("-", fn () => let1 (realTy, prim2 ("real_sub", realTy, realTy, realTy, r1, r2), retReal)),
                            ("*", fn () => let1 (realTy, prim2 ("real_mul", realTy, realTy, realTy, r1, r2), retReal)),
                            ("/", fn () => let1 (realTy, prim2 ("real_div", realTy, realTy, realTy, r1, r2), retReal)),
                            ("min", fn () =>
                              let1 (Ty.bool, prim2 ("real_lt", realTy, realTy, Ty.bool, r1, r2), fn lt =>
                                M.If (lt, retReal r1, retReal r2))),
                            ("max", fn () =>
                              let1 (Ty.bool, prim2 ("real_gt", realTy, realTy, Ty.bool, r1, r2), fn gt =>
                                M.If (gt, retReal r1, retReal r2)))
                          ], throwEval "type_error(evaluable, is)")
                      in
                        M.Case (v1, [
                          (tagFix,
                           let1 (Ty.int, M.Decon (tagFix, termTy, v1), fn x1 =>
                             M.Case (v2, [
                               (tagFix,
                                let1 (Ty.int, M.Decon (tagFix, termTy, v2), fn x2 => binFixOp (x1, x2))),
                               (tagInt,
                                let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, x1), fn z1 =>
                                  let1 (intinfTy, M.Decon (tagInt, termTy, v2), fn z2 => binIntOp (z1, z2)))),
                               (tagFloat,
                                let1 (realTy, M.Decon (tagFloat, termTy, v2), fn r2 =>
                                  let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, x1), fn r1 =>
                                    binRealOp (r1, r2))))
                             ], SOME (throwEval "type_error(evaluable, is)")))),
                          (tagInt,
                           let1 (intinfTy, M.Decon (tagInt, termTy, v1), fn z1 =>
                             M.Case (v2, [
                               (tagFix,
                                let1 (Ty.int, M.Decon (tagFix, termTy, v2), fn x2 =>
                                  let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, x2), fn z2 =>
                                    binIntOp (z1, z2)))),
                               (tagInt,
                                let1 (intinfTy, M.Decon (tagInt, termTy, v2), fn z2 => binIntOp (z1, z2))),
                               (tagFloat,
                                let1 (realTy, M.Decon (tagFloat, termTy, v2), fn r2 =>
                                  intToReal (z1, fn r1 => binRealOp (r1, r2))))
                             ], SOME (throwEval "type_error(evaluable, is)")))),
                          (tagFloat,
                           let1 (realTy, M.Decon (tagFloat, termTy, v1), fn r1 =>
                             M.Case (v2, [
                               (tagFloat,
                                let1 (realTy, M.Decon (tagFloat, termTy, v2), fn r2 => binRealOp (r1, r2))),
                               (tagFix,
                                let1 (Ty.int, M.Decon (tagFix, termTy, v2), fn x2 =>
                                  let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, x2), fn r2 =>
                                    binRealOp (r1, r2)))),
                               (tagInt,
                                let1 (intinfTy, M.Decon (tagInt, termTy, v2), fn z2 =>
                                  intToReal (z2, fn r2 => binRealOp (r1, r2))))
                             ], SOME (throwEval "type_error(evaluable, is)"))))
                        ], SOME (throwEval "type_error(evaluable, is)"))
                      end))))
            fun evalUn (fid, a1) =
              let1 (Ty.int, prim2 ("vector_sub", vectorTy Ty.int, Ty.int, Ty.int, aGlob (#gFunctorAtoms rt), fid), fn aid =>
                let1 (Ty.string, appG (#fAtomName rt, [aid]), fn nm =>
                  let1 (termTy, appG (#fEvalArith rt, [a1]), fn v1 =>
                    let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "-"), fn isNeg =>
                      M.If (isNeg,
                        M.Case (v1, [
                          (tagFix, let1 (Ty.int, M.Decon (tagFix, termTy, v1), fn x =>
                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x, B.cIntInf (B.fixMin ())), fn isMin =>
                              M.If (isMin,
                                let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, x), fn z =>
                                  let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, z), retInt)),
                                let1 (Ty.int, prim1 ("int_neg", Ty.int, Ty.int, x), retFix))))),
                          (tagInt, let1 (intinfTy, M.Decon (tagInt, termTy, v1), fn z =>
                            let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, z), retInt))),
                          (tagFloat, let1 (realTy, M.Decon (tagFloat, termTy, v1), fn r =>
                            let1 (realTy, prim1 ("real_neg", realTy, realTy, r), retReal)))
                        ], SOME (throwEval "type_error(evaluable, -)")),
                        let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "+"), fn isPos =>
                          M.If (isPos, M.Return (M.Atom v1),
                            let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "abs"), fn isAbs =>
                              M.If (isAbs,
                                M.Case (v1, [
                                  (tagFix, let1 (Ty.int, M.Decon (tagFix, termTy, v1), fn x =>
                                    let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, x, cInt 0), fn neg =>
                                      M.If (neg,
                                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x, B.cIntInf (B.fixMin ())), fn isMin =>
                                          M.If (isMin,
                                            let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, x), fn z =>
                                              let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, z), retInt)),
                                            let1 (Ty.int, prim1 ("int_neg", Ty.int, Ty.int, x), retFix))),
                                        M.Return (M.Atom v1))))),
                                  (tagInt, let1 (intinfTy, M.Decon (tagInt, termTy, v1), fn z =>
                                    emitIntInf (IntInf.fromInt 0, fn z0 =>
                                      let1 (Ty.bool, prim2 ("intinf_lt", intinfTy, intinfTy, Ty.bool, z, z0), fn neg =>
                                        M.If (neg,
                                          let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, z), retInt),
                                          M.Return (M.Atom v1)))))),
                                  (tagFloat, let1 (realTy, M.Decon (tagFloat, termTy, v1), fn r =>
                                    let1 (realTy, prim1 ("real_abs", realTy, realTy, r), retReal)))
                                ], SOME (throwEval "type_error(evaluable, abs)")),
                                throwEval "type_error(evaluable, is)")))))))))
          in
            M.Case (expr, [
              (tagVar, throwEval "instantiation_error(is)"),
              (tagFix, M.Return (M.Atom expr)),
              (tagInt, M.Return (M.Atom expr)),
              (tagFloat, M.Return (M.Atom expr)),
              (tagStr1, decon2 (tagStr1, termTy, [Ty.int, termTy], expr, evalUn)),
              (tagStr2, decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], expr, evalBin))
            ], SOME (throwEval "type_error(evaluable, is)"))
          end))

      val fnNoopFk = fd1 (#fNoopFk rt, "pl_noop_fk", [Ty.unit], Ty.unit, fn _ =>
        M.Return (M.Atom M.Unit))

      fun plSupportFuns (ps : pl_support_syms) : M.fundef list =
        let
          fun mapUnifyStatus (res : M.atom) : M.exp =
            (* PlSupport: 0=Fail, 1=Ok, 2=OccursError -> Mid internal: 0=Ok, 1=Fail, 2=OccursError *)
            M.Case (res, [
              (1, M.Return (M.Atom (cInt 0))),
              (0, M.Return (M.Atom (cInt 1)))
            ], SOME (M.Return (M.Atom (cInt 2))))

          val fnFreshVarPs = fd1 (#fFreshVar rt, "pl_fresh_var", [Ty.unit], termTy, fn _ =>
            M.Return (appG (#rtFreshVar ps, [M.Unit])))
          val fnCpGenPs = fd1 (#fCpGen rt, "pl_cp_gen", [Ty.unit], Ty.int, fn _ =>
            M.Return (appG (#rtCpGen ps, [M.Unit])))
          val fnBumpCpGenPs = fd1 (#fBumpCpGen rt, "pl_bump_cp_gen", [Ty.unit], Ty.int, fn _ =>
            M.Return (appG (#rtBumpCpGen ps, [M.Unit])))
          val fnBindPs = fd2 (#fBind rt, "pl_bind", [bindRefTy, termTy], Ty.unit, fn (cell, value) =>
            let1 (termTy, M.Con (tagVar, termTy, cell), fn vTerm =>
              mkConN (tagList, termTy, [termTy, termTy], [vTerm, value], fn pair =>
                let1 (Ty.int, appG (#rtUnify ps, [pair]), fn _ => M.Return (M.Atom M.Unit)))))
          val fnTrailMarkPs = fd1 (#fTrailMark rt, "pl_trail_mark", [Ty.unit], Ty.int, fn _ =>
            M.Return (appG (#rtTrailMark ps, [M.Unit])))
          val fnTrailUndoPs = fd1 (#fTrailUndo rt, "pl_trail_undo", [Ty.int], Ty.unit, fn mark =>
            M.Return (appG (#rtTrailUndo ps, [mark])))
          val fnTidyTrailPs = fd2 (#fTidyTrail rt, "pl_tidy_trail", [Ty.int, Ty.int], Ty.unit, fn (mark, cutGen) =>
            let1 (termTy, M.Con (tagFix, termTy, mark), fn mt =>
              let1 (termTy, M.Con (tagFix, termTy, cutGen), fn gt =>
                mkConN (tagList, termTy, [termTy, termTy], [mt, gt], fn pair =>
                  M.Return (appG (#rtTidyTrail ps, [pair]))))))
          val fnSolverMarkPs = fd1 (#fSolverMark rt, "pl_solver_mark", [Ty.unit], Ty.int, fn _ =>
            M.Return (appG (#rtSolverMark ps, [M.Unit])))
          val fnSolverRestorePs = fd1 (#fSolverRestore rt, "pl_solver_restore", [Ty.int], Ty.unit, fn sm =>
            M.Return (appG (#rtSolverRestore ps, [sm])))
          val fnCaptureSlicePs = fd1 (#fCaptureSlice rt, "pl_capture_slice", [Ty.int], Ty.int, fn base =>
            M.Return (appG (#rtTrailSlice ps, [base])))
          val fnReplaySlicePs = fd1 (#fReplaySlice rt, "pl_replay_slice", [Ty.int], Ty.unit, fn hid =>
            M.Return (appG (#rtTrailReplay ps, [hid])))
          val fnUnifyPs = fd2 (#fUnify rt, "pl_unify", [termTy, termTy], Ty.int, fn (a, b) =>
            mkConN (tagList, termTy, [termTy, termTy], [a, b], fn pair =>
              let1 (Ty.int, appG (#rtUnify ps, [pair]), mapUnifyStatus)))
          val fnUnifyOccursPs = fd2 (#fUnifyOccurs rt, "pl_unify_occurs", [termTy, termTy], Ty.int, fn (a, b) =>
            mkConN (tagList, termTy, [termTy, termTy], [a, b], fn pair =>
              let1 (Ty.int, appG (#rtUnifyOc ps, [pair]), mapUnifyStatus)))
          val fnTermEqPs = fd2 (#fTermEq rt, "pl_term_eq", [termTy, termTy], Ty.bool, fn (a, b) =>
            mkConN (tagList, termTy, [termTy, termTy], [a, b], fn pair =>
              M.Return (appG (#rtTermEq ps, [pair]))))
          val fnAtomNamePs = fd1 (#fAtomName rt, "pl_atom_name", [Ty.int], Ty.string, fn aid =>
            M.Return (appG (#rtAtomName ps, [aid])))
          val fnTermComparePs = fd2 (#fTermCompare rt, "pl_term_compare", [termTy, termTy], Ty.int, fn (a, b) =>
            mkConN (tagList, termTy, [termTy, termTy], [a, b], fn pair =>
              M.Return (appG (#rtTermCompare ps, [pair]))))
          val fnCopyTermPs = fd1 (#fCopyTerm rt, "pl_copy_term", [termTy], termTy, fn t =>
            M.Return (appG (#rtCopyTerm ps, [t])))
          val fnSyncPromptDepthPs = fd1 (#fSyncPromptDepth rt, "pl_sync_prompt_depth", [Ty.unit], Ty.unit, fn _ =>
            M.Return (M.Atom M.Unit))
          val fnHasWakeupsPs = fd1 (#fHasWakeups rt, "pl_has_wakeups", [Ty.unit], Ty.bool, fn _ =>
            M.Return (appG (#rtHasWakeups ps, [M.Unit])))
          val fnClearWakeupsPs = fd1 (#fClearWakeups rt, "pl_clear_wakeups", [Ty.unit], Ty.unit, fn _ =>
            M.Return (appG (#rtClearWakeups ps, [M.Unit])))
          val fnLookupCutPs = fd1 (#fLookupCut rt, "pl_cut_lookup", [Ty.int], #cutTy ct, fn cid =>
            let1 (fkTy, appG (#rtCutFk ps, [cid]), fn tFk =>
              let1 (Ty.int, appG (#rtCutMark ps, [cid]), fn tMark =>
                let1 (Ty.int, appG (#rtCutGen ps, [cid]), fn tGen =>
                  mkConN (0, #cutTy ct, [fkTy, Ty.int, Ty.int], [tFk, tMark, tGen], fn c => M.Return (M.Atom c))))))
          val fnDoThrowPs = fd1 (#fDoThrow rt, "pl_do_throw", [termTy], Ty.unit, fn ball =>
            M.Return (appG (#rtThrow ps, [ball])))
          val fnFlushWakeupsPs = fd2 (#fFlushWakeups rt, "pl_flush_wakeups", [skTy, fkTy], Ty.unit, fn (sk, fk) =>
            (* Keep sk in a local ref cell so Simplify never specialises pl_flush_wakeups on contSk closures (O(N^2) blowup). *)
            let1 (Ty.refTy skTy, prim1 ("ref_new", skTy, Ty.refTy skTy, sk), fn skRef =>
            let1 (Ty.bool, appG (#rtHasWakeups ps, [M.Unit]), fn hasW =>
              M.If (hasW,
                case wakeupHookStampOpt of
                  SOME hookG =>
                    let1 (termTy, appG (#rtTakeWakeups ps, [M.Unit]), fn wlist =>
                      let
                        val runWs = fresh ()
                        val remVar = fresh ()
                        val curFkVar = fresh ()
                        val runWsDef : M.fundef = {
                          name = runWs, label = NONE, place = NONE, tyvars = [],
                          params = [(remVar, termTy), (curFkVar, fkTy)],
                          result = Ty.unit,
                          body =
                            M.Case (aVar remVar, [
                              (tagList,
                               decon2 (tagList, termTy, [termTy, termTy], aVar remVar, fn (item, rest) =>
                                 M.Case (item, [
                                   (tagStr,
                                    decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], item, fn (_, vec) =>
                                      let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt 1), fn modTerm =>
                                        let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt 2), fn aval =>
                                          let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt 3), fn bval =>
                                            mkFun1 (NONE, fkTy, Ty.unit, fn fkNext =>
                                              M.Return (M.App (aVar runWs, [rest, fkNext])),
                                            fn skNext =>
                                              M.Return (appG (hookG, [modTerm, aval, bval, skNext, aVar curFkVar]))))))))
                                 ], SOME (M.Return (M.App (aVar runWs, [rest, aVar curFkVar]))))))
                            ], SOME (let1 (skTy, prim1 ("ref_get", Ty.refTy skTy, skTy, skRef), fn skVal => M.Return (appG (#fFlushWakeups rt, [skVal, aVar curFkVar])))))
                        }
                      in
                        M.Fun ([runWsDef], M.Return (M.App (aVar runWs, [wlist, fk])))
                      end)
                | NONE =>
                    let1 (Ty.bool, appG (#rtHasWakeupHook ps, [M.Unit]), fn hasHook =>
                      M.If (hasHook,
                        let1 (termTy, appG (#rtTakeWakeups ps, [M.Unit]), fn wlist =>
                          let
                            val runWs = fresh ()
                            val remVar = fresh ()
                            val curFkVar = fresh ()
                            val runWsDef : M.fundef = {
                              name = runWs, label = NONE, place = NONE, tyvars = [],
                              params = [(remVar, termTy), (curFkVar, fkTy)],
                              result = Ty.unit,
                              body =
                                M.Case (aVar remVar, [
                                  (tagList,
                                   decon2 (tagList, termTy, [termTy, termTy], aVar remVar, fn (item, rest) =>
                                     mkFun1 (NONE, fkTy, Ty.unit, fn fkNext =>
                                       M.Return (M.App (aVar runWs, [rest, fkNext])),
                                     fn skNext =>
                                       letU (appG (#rtWakeupSetSk ps, [skNext]),
                                         letU (appG (#rtWakeupSetFk ps, [aVar curFkVar]),
                                           M.Return (appG (#rtWakeupCall ps, [item])))))))
                                ], SOME (let1 (skTy, prim1 ("ref_get", Ty.refTy skTy, skTy, skRef), fn skVal => M.Return (appG (#fFlushWakeups rt, [skVal, aVar curFkVar])))))
                            }
                          in
                            M.Fun ([runWsDef], M.Return (M.App (aVar runWs, [wlist, fk])))
                          end),
                        letU (appG (#rtClearWakeups ps, [M.Unit]), let1 (skTy, prim1 ("ref_get", Ty.refTy skTy, skTy, skRef), fn skVal => M.Return (app1 (skVal, fk)))))),
                let1 (skTy, prim1 ("ref_get", Ty.refTy skTy, skTy, skRef), fn skVal => M.Return (app1 (skVal, fk)))))))
          fun internFPs (aid : M.atom, ar : int, k : M.atom -> M.exp) : M.exp =
            let1 (termTy, M.Con (tagFix, termTy, aid), fn at =>
              let1 (termTy, M.Con (tagFix, termTy, cInt ar), fn rt' =>
                mkConN (tagList, termTy, [termTy, termTy], [at, rt'], fn pair =>
                  let1 (Ty.int, appG (#rtInternFunctor ps, [pair]), k))))

          val fnMakeOccursErrorPs = fd1 (#fMakeOccursError rt, "pl_make_occurs_error", [Ty.unit], termTy, fn _ =>
            let1 (Ty.int, appG (#rtInternAtom ps, [cStr "error"]), fn idErr =>
              let1 (Ty.int, appG (#rtInternAtom ps, [cStr "representation_error"]), fn idRep =>
                let1 (Ty.int, appG (#rtInternAtom ps, [cStr "term"]), fn idTrm =>
                  let1 (Ty.int, appG (#rtInternAtom ps, [cStr "unify"]), fn idUni =>
                    internFPs (idErr, 2, fn fidErr2 =>
                      internFPs (idRep, 1, fn fidRep1 =>
                        let1 (termTy, M.Con (tagAtom, termTy, idTrm), fn tTerm =>
                          mkConN (tagStr1, termTy, [Ty.int, termTy], [fidRep1, tTerm], fn inner =>
                            let1 (termTy, M.Con (tagAtom, termTy, idUni), fn ctx =>
                              mkConN (tagStr2, termTy, [Ty.int, termTy, termTy], [fidErr2, inner, ctx], fn res =>
                                M.Return (M.Atom res))))))))))))

          val fnMakeShiftErrorPs = fd1 (#fMakeShiftError rt, "pl_make_shift_error", [termTy], termTy, fn ballVal =>
            let1 (Ty.int, appG (#rtInternAtom ps, [cStr "error"]), fn idErr =>
              let1 (Ty.int, appG (#rtInternAtom ps, [cStr "existence_error"]), fn idEx =>
                let1 (Ty.int, appG (#rtInternAtom ps, [cStr "reset"]), fn idRst =>
                  let1 (Ty.int, appG (#rtInternAtom ps, [cStr "shift"]), fn idShf =>
                    internFPs (idErr, 2, fn fidErr2 =>
                      internFPs (idEx, 2, fn fidEx2 =>
                        let1 (termTy, M.Con (tagAtom, termTy, idRst), fn tReset =>
                          mkConN (tagStr2, termTy, [Ty.int, termTy, termTy], [fidEx2, tReset, ballVal], fn inner =>
                            let1 (termTy, M.Con (tagAtom, termTy, idShf), fn ctx =>
                              mkConN (tagStr2, termTy, [Ty.int, termTy, termTy], [fidErr2, inner, ctx], fn res =>
                                M.Return (M.Atom res))))))))))))
        in
          [fnFreshVarPs, fnCpGenPs, fnBumpCpGenPs, fnBindPs,
           fnTrailMarkPs, fnTrailUndoPs, fnTidyTrailPs,
           fnSolverMarkPs, fnSolverRestorePs,
           fnCaptureSlicePs, fnReplaySlicePs,
           fnUnifyPs, fnUnifyOccursPs, fnTermEqPs, fnAtomNamePs, fnTermComparePs, fnCopyTermPs,
           fnSyncPromptDepthPs, fnHasWakeupsPs, fnClearWakeupsPs, fnLookupCutPs, fnDoThrowPs, fnFlushWakeupsPs,
           fnMakeOccursErrorPs, fnMakeShiftErrorPs]
        end

      val sharedFuns =
        [fnDeref, fnFloatEq,
         fnGroundGo, fnGround, fnAcyclicGo, fnAcyclic,
         fnMakeSimpleError, fnPrintIntInf, fnPrintTerm, fnNoopFk]

      val standaloneOnlyFuns =
        [fnAllocId, fnAllocCut, fnLookupCut, fnAllocCont, fnLookupCont,
         fnListLenPrompts, fnRemoveCatcher, fnSplitCatchers,
         fnPopDelim, fnAppendDelims, fnAppendCatchers, fnReanchorCatchers,
         fnDoThrow,
         fnFreshVar, fnCpGen, fnBumpCpGen,
         fnGrowTrail, fnPushTrail, fnBind, fnTrailMark, fnTrailUndo, fnTidyLoop, fnTidyTrail,
         fnSolverMark, fnSolverRestore,
         fnTrailSlice, fnTrailReplay, fnAllocSlice, fnLookupSlice, fnCaptureSlice, fnReplaySlice,
         fnOccursIn, fnUnifySeen, fnUnifyVec, fnUnifyDict, fnUnifyGo, fnUnify, fnUnifyOccurs,
         fnTermEqVec, fnTermEqDict, fnTermEqGo, fnTermEq,
         fnAtomName, fnTermRank, fnTermCompareVec, fnTermCompareGo, fnTermCompare,
         fnCopyLookupVar, fnCopyGo, fnCopyTerm,
         fnPutAttr, fnGetAttr, fnDelAttr,
         fnSyncPromptDepth, fnHasWakeups, fnClearWakeups, fnRevWakeups, fnFlushWakeups,
         fnEvalArith,
         fnMakeOccursError, fnMakeShiftError]
    in
      case plSupportOpt of
        SOME ps => sharedFuns @ plSupportFuns ps
      | NONE => sharedFuns @ standaloneOnlyFuns
    end

  (* ---- Static CFG analysis per procedure (liveness, in-degree, back-edges, direct eligibility) ---- *)

  fun addRegs (rs : int list, s : unit IntMap.map) : unit IntMap.map =
    List.foldl (fn (r, m) => IntMap.insert (m, r, ())) s rs

  fun delRegs (rs : int list, s : unit IntMap.map) : unit IntMap.map =
    List.foldl (fn (r, m) => if IntMap.member (m, r) then IntMap.remove (m, r) else m) s rs

  fun unionSets (a : unit IntMap.map, b : unit IntMap.map) : unit IntMap.map =
    IntMap.unionWith (fn ((), ()) => ()) (a, b)

  fun instrDefUse (ins : Wam.instr) : int list * int list =
    case ins of
      Wam.GetVar (dst, src) => ([dst], [src])
    | Wam.GetVal (r1, r2) => ([], [r1, r2])
    | Wam.GetAtom (_, r) => ([], [r])
    | Wam.GetInt (_, r) => ([], [r])
    | Wam.GetFloat (_, r) => ([], [r])
    | Wam.GetString (_, r) => ([], [r])
    | Wam.GetRat (_, _, r) => ([], [r])
    | Wam.GetList (src, rh, rt) => ([rh, rt], [src])
    | Wam.GetStr (_, _, src, args) => (args, [src])
    | Wam.PutVar dst => ([dst], [])
    | Wam.PutAtom (dst, _) => ([dst], [])
    | Wam.PutInt (dst, _) => ([dst], [])
    | Wam.PutFloat (dst, _) => ([dst], [])
    | Wam.PutString (dst, _) => ([dst], [])
    | Wam.PutRat (dst, _, _) => ([dst], [])
    | Wam.PutList (dst, rh, rt) => ([dst], [rh, rt])
    | Wam.PutStr (dst, _, args) => ([dst], args)
    | Wam.PutDict (dst, tg, kvs) => ([dst], tg :: List.map #2 kvs)
    | Wam.GetLevel dst => ([dst], [])
    | Wam.Cut r => ([], [r])
    | Wam.NeckCut => ([], [])
    | Wam.DirectCall (_, args, SOME dst) => ([dst], args)
    | Wam.DirectCall (_, args, NONE) => ([], args)
    | Wam.Shift r => ([], [r])
    | Wam.Builtin (_, args, SOME dst) => ([dst], args)
    | Wam.Builtin (_, args, NONE) => ([], args)
    | Wam.Span _ => ([], [])
    | _ => ([], [])

  fun computeLiveness (proc : Wam.proc) : int list IntMap.map =
    let
      val blocks = #blocks proc
      fun liveOf (m, l) = case IntMap.find (m, l) of SOME s => s | NONE => IntMap.empty
      fun liveOpt (m, SOME l) = liveOf (m, l)
        | liveOpt (_, NONE) = IntMap.empty
      fun termLive (m, ins) =
        case ins of
          Wam.SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str, l_other} =>
            addRegs ([arg],
              List.foldl (fn (opt, acc) => unionSets (acc, liveOpt (m, opt)))
                         IntMap.empty [l_var, l_atom, l_int, l_float, l_list, l_str, l_other])
        | Wam.SwitchOnConst {arg, atoms, ints, default} =>
            addRegs ([arg],
              List.foldl (fn ((_, l), acc) => unionSets (acc, liveOf (m, l)))
                         (List.foldl (fn ((_, l), acc) => unionSets (acc, liveOf (m, l)))
                                     (liveOpt (m, default)) atoms) ints)
        | Wam.SwitchOnStruct {arg, table, default} =>
            addRegs ([arg],
              List.foldl (fn ((_, l), acc) => unionSets (acc, liveOf (m, l)))
                         (liveOpt (m, default)) table)
        | Wam.Try (b, a) => unionSets (liveOf (m, b), liveOf (m, a))
        | Wam.Retry (b, a) => unionSets (liveOf (m, b), liveOf (m, a))
        | Wam.Trust b => liveOf (m, b)
        | Wam.Jump b => liveOf (m, b)
        | Wam.Call (_, args, cont) => addRegs (args, liveOf (m, cont))
        | Wam.Execute (_, args) => addRegs (args, IntMap.empty)
        | Wam.Proceed => IntMap.empty
        | Wam.Fail => IntMap.empty
        | Wam.BranchBool (r, lt, lf) => addRegs ([r], unionSets (liveOf (m, lt), liveOf (m, lf)))
        | Wam.Catch (body, ballReg, handler) =>
            unionSets (liveOf (m, body), delRegs ([ballReg], liveOf (m, handler)))
        | Wam.Throw r => addRegs ([r], IntMap.empty)
        | Wam.Reset (body, ballReg, contReg, after) =>
            unionSets (liveOf (m, body), delRegs ([ballReg, contReg], liveOf (m, after)))
        | _ => IntMap.empty
      fun blockLive (m, instrs) =
        case List.rev instrs of
          [] => IntMap.empty
        | last :: revInit =>
            List.foldl (fn (ins, live) =>
                          let val (ds, us) = instrDefUse ins
                          in addRegs (us, delRegs (ds, live)) end)
                       (termLive (m, last)) revInit
      fun step m =
        List.foldl (fn (b : Wam.block, (m', ch)) =>
                      let
                        val old = liveOf (m, #label b)
                        val nw = blockLive (m, #instrs b)
                        val changed = IntMap.size nw <> IntMap.size old
                      in
                        (IntMap.insert (m', #label b, nw), ch orelse changed)
                      end)
                   (m, false) blocks
      fun fix m =
        let val (m', ch) = step m
        in if ch then fix m' else m' end
      val finalMap = fix IntMap.empty
    in
      IntMap.map IntMap.keys finalMap
    end

  fun blockTermTargets (b : Wam.block) : int list =
    case List.rev (#instrs b) of
      [] => []
    | Wam.Reset (body, _, _, after) :: _ => [body, after, after]
    | last :: _ => Wam.targetLabels last

  (* Compute which blocks in `proc` need their own `Mid.Funs` helper function:
     blocks with in-degree >= 2 or targeted by a DFS back-edge (cycle). *)
  fun computeBlockFuns (proc : Wam.proc) : unit IntMap.map =
    let
      val bmap =
        List.foldl (fn (b : Wam.block, m) => IntMap.insert (m, #label b, b)) IntMap.empty (#blocks proc)
      val indeg : int IntMap.map ref = ref (IntMap.insert (IntMap.empty, #entry proc, 1))
      fun bump l =
        let val c = case IntMap.find (!indeg, l) of SOME k => k | NONE => 0
        in indeg := IntMap.insert (!indeg, l, c + 1) end
      val () =
        List.app (fn b => List.app bump (blockTermTargets b)) (#blocks proc)
      val visited : unit IntMap.map ref = ref IntMap.empty
      val onStack : unit IntMap.map ref = ref IntMap.empty
      val backTargets : unit IntMap.map ref = ref IntMap.empty
      fun dfs l =
        if IntMap.member (!visited, l) then ()
        else
          (visited := IntMap.insert (!visited, l, ());
           onStack := IntMap.insert (!onStack, l, ());
           (case IntMap.find (bmap, l) of
              SOME b =>
                List.app (fn t =>
                            if IntMap.member (!onStack, t) then
                              backTargets := IntMap.insert (!backTargets, t, ())
                            else dfs t)
                         (blockTermTargets b)
            | NONE => ());
           onStack := IntMap.remove (!onStack, l))
      val () = dfs (#entry proc)
      val () = List.app (fn (b : Wam.block) => dfs (#label b)) (#blocks proc)
      val multi =
        IntMap.foldli (fn (l, c, acc) => if c >= 2 then IntMap.insert (acc, l, ()) else acc)
                      (!backTargets) (!indeg)
    in
      multi
    end

  fun procUsesB0 (proc : Wam.proc) : bool =
    List.exists (fn (b : Wam.block) =>
                   List.exists (fn Wam.GetLevel _ => true | Wam.NeckCut => true | _ => false) (#instrs b))
                (#blocks proc)

  fun programHasDelimited (prog : Wam.program) : bool =
    List.exists (fn (p : Wam.proc) =>
                   List.exists (fn (b : Wam.block) =>
                                  List.exists (fn Wam.Reset _ => true | Wam.Shift _ => true
                                                | Wam.Builtin ("call_continuation", _, _) => true | _ => false)
                                              (#instrs b))
                               (#blocks p))
                (#procs prog)

  fun programHasCatch (prog : Wam.program) : bool =
    List.exists (fn (p : Wam.proc) =>
                   List.exists (fn (b : Wam.block) =>
                                  List.exists (fn Wam.Catch _ => true | Wam.Throw _ => true | _ => false)
                                              (#instrs b))
                               (#blocks p))
                (#procs prog)

  (* ---- Predicate table & direct-style eligibility fixed point ---- *)

  fun piKey (pi : Wam.pi) : string = Wam.piToString pi

  type proc_entry = {
    pi : Wam.pi,
    arity : int,
    det : Wam.det,
    cpsStamp : int,
    directStamp : int option,
    unboxedStamp : int option,
    outMask : bool list,
    pureDirect : bool,
    imported : bool
  }

  fun pureNonBindingBuiltin (nm : string) : bool =
    case nm of
      "var" => true
    | "nonvar" => true
    | "atom" => true
    | "integer" => true
    | "float" => true
    | "rational" => true
    | "number" => true
    | "atomic" => true
    | "compound" => true
    | "callable" => true
    | "ground" => true
    | "acyclic_term" => true
    | "term_eq" => true
    | "term_neq" => true
    | "term_lt" => true
    | "term_le" => true
    | "term_gt" => true
    | "term_ge" => true
    | "arith_eq" => true
    | "arith_neq" => true
    | "arith_lt" => true
    | "arith_le" => true
    | "arith_gt" => true
    | "arith_ge" => true
    | "int_eq" => true
    | "int_neq" => true
    | "int_lt" => true
    | "int_le" => true
    | "int_gt" => true
    | "int_ge" => true
    | _ => false

  fun tryReachOk (proc : Wam.proc, bfMap : unit IntMap.map) : bool =
    let
      val bmap =
        List.foldl (fn (b : Wam.block, m) => IntMap.insert (m, #label b, b)) IntMap.empty (#blocks proc)
      fun checkFrom (startLbl : int) : bool =
        let
          val vis : unit IntMap.map ref = ref IntMap.empty
          fun keyOf (l, bc) = l * 2 + (if bc then 1 else 0)
          fun dfs (lbl : int, beforeCut : bool) : bool =
            let val k = keyOf (lbl, beforeCut) in
              if IntMap.member (!vis, k) then true
              else if beforeCut andalso IntMap.member (bfMap, lbl) then false
              else
                (vis := IntMap.insert (!vis, k, ());
                 case IntMap.find (bmap, lbl) of
                   NONE => true
                 | SOME b =>
                     let
                       fun walk ([], _) = true
                         | walk (ins :: rest, bc) =
                             case ins of
                               Wam.NeckCut => walk (rest, false)
                             | Wam.Cut _ => walk (rest, false)
                             | Wam.Jump l => dfs (l, bc)
                             | Wam.Trust l => dfs (l, bc)
                             | Wam.Try (bl, al) => dfs (bl, true) andalso dfs (al, bc)
                             | Wam.Retry (bl, al) => dfs (bl, true) andalso dfs (al, bc)
                             | Wam.BranchBool (_, lt, lf) => dfs (lt, bc) andalso dfs (lf, bc)
                             | Wam.SwitchOnTerm {l_var, l_atom, l_int, l_float, l_list, l_str, l_other, ...} =>
                                 List.all (fn NONE => true | SOME l => dfs (l, bc))
                                   [l_var, l_atom, l_int, l_float, l_list, l_str, l_other]
                             | Wam.SwitchOnConst {atoms, ints, default, ...} =>
                                 List.all (fn (_, l) => dfs (l, bc)) atoms
                                 andalso List.all (fn (_, l) => dfs (l, bc)) ints
                                 andalso (case default of NONE => true | SOME l => dfs (l, bc))
                             | Wam.SwitchOnStruct {table, default, ...} =>
                                 List.all (fn (_, l) => dfs (l, bc)) table
                                 andalso (case default of NONE => true | SOME l => dfs (l, bc))
                             | Wam.Call (_, _, cont) => dfs (cont, bc)
                             | _ => walk (rest, bc)
                     in
                       walk (#instrs b, beforeCut)
                     end)
            end
        in
          dfs (startLbl, true)
        end
    in
      List.all (fn (b : Wam.block) =>
        List.all (fn ins =>
          case ins of
            Wam.Try (bl, _) => checkFrom bl
          | Wam.Retry (bl, _) => checkFrom bl
          | _ => true) (#instrs b)) (#blocks proc)
    end

  fun computePureDirect (procs : Wam.proc list, imported : imported_proc list) : bool StringMap.map =
    let
      fun instrOk (knownDirect : bool StringMap.map) (ins : Wam.instr) : bool =
        case ins of
          Wam.Catch _ => false
        | Wam.Reset _ => false
        | Wam.Shift _ => false
        | Wam.Builtin ("call_continuation", _, _) => false
        | Wam.Call (callee, _, _) =>
            (case StringMap.find (knownDirect, piKey callee) of SOME true => true | _ => false)
        | Wam.Execute (callee, _) =>
            (case StringMap.find (knownDirect, piKey callee) of SOME true => true | _ => false)
        | _ => true
      fun initEligible (p : Wam.proc) =
        #shift_free p andalso not (#dynamic p)
        andalso (#det p = Wam.Det orelse #det p = Wam.Semidet)
        andalso tryReachOk (p, computeBlockFuns p)
      val initMap =
        List.foldl (fn (ip : imported_proc, m) =>
                      StringMap.insert (m, piKey (#pi ip), isSome (#directKey ip)))
                   (List.foldl (fn (p : Wam.proc, m) =>
                                  StringMap.insert (m, piKey (#pi p), initEligible p))
                               StringMap.empty procs)
                   imported
      fun refine m =
        let
          val (m', changed) =
            List.foldl
              (fn (p : Wam.proc, (acc, ch)) =>
                 let val k = piKey (#pi p)
                 in
                   case StringMap.find (acc, k) of
                     SOME true =>
                       let
                         val ok =
                           List.all (fn (b : Wam.block) => List.all (instrOk acc) (#instrs b)) (#blocks p)
                       in
                         if ok then (acc, ch)
                         else (StringMap.insert (acc, k, false), true)
                       end
                   | _ => (acc, ch)
                 end)
              (m, false) procs
        in
          if changed then refine m' else m'
        end
    in
      refine initMap
    end

  (* Infer per-parameter output masks for local pureDirect Det/Semidet procedures.
     An argument i is in outMask iff across every execution path:
     - it is never inspected/branched/deconstructed as an input,
     - it is bound ONLY via GetAtom/GetInt/GetFloat/GetString/GetRat, GetVal from
       a non-out term, structural output sinking (GetList/GetStr whose children are
       also constructed outputs), supported output Builtins, or an outMask slot
       of a local pureDirect call,
     - no two outMask arguments alias or merge incompatibly at a blockFun join. *)
  fun computeOutMasks (procs : Wam.proc list, pureMap : bool StringMap.map) : bool list StringMap.map =
    let
      fun isPure (p : Wam.proc) =
        case StringMap.find (pureMap, piKey (#pi p)) of SOME true => true | _ => false
      val pureProcs = List.filter (fn p => isPure p andalso #arity p > 0) procs
      val maskMap : bool array StringMap.map =
        List.foldl (fn (p, m) =>
          StringMap.insert (m, piKey (#pi p), Array.array (#arity p, true)))
          StringMap.empty pureProcs

      datatype slot_orig = ORoot of int | OSub of int
      fun origRoot (ORoot i) = i | origRoot (OSub i) = i

      fun analyzeProc (p : Wam.proc, changed : bool ref) : unit =
        let
          val arity = #arity p
          val arr = valOf (StringMap.find (maskMap, piKey (#pi p)))
          val bfMap = computeBlockFuns p
          val bmap =
            List.foldl (fn (b : Wam.block, m) => IntMap.insert (m, #label b, b)) IntMap.empty (#blocks p)

          fun downgrade i =
            if i >= 0 andalso i < arity andalso Array.sub (arr, i) then
              (Array.update (arr, i, false); changed := true)
            else ()

          fun downgradeOpt NONE = ()
            | downgradeOpt (SOME oinfo) = downgrade (origRoot oinfo)

          fun initOrigs () =
            let
              fun go (i, m) =
                if i >= arity then m
                else if Array.sub (arr, i) then go (i + 1, IntMap.insert (m, i, ORoot i))
                else go (i + 1, m)
            in
              go (0, IntMap.empty)
            end

          (* Walk blocks tracking currently-open unassigned output registers.
             If a bfMap join block is reached with ANY open unassigned output, downgrade it. *)
          val vis : unit IntMap.map ref = ref IntMap.empty
          fun walkBlock (lbl : int, unass : slot_orig IntMap.map) : unit =
            let
              fun dropOpen () =
                IntMap.app (fn oinfo => downgrade (origRoot oinfo)) unass
            in
              if IntMap.member (bfMap, lbl) andalso not (IntMap.isEmpty unass) then
                dropOpen ()
              else if IntMap.member (!vis, lbl) then ()
              else
                (vis := IntMap.insert (!vis, lbl, ());
                 case IntMap.find (bmap, lbl) of
                   NONE => ()
                 | SOME b => walkInstrs (#instrs b, unass))
            end

          and walkInstrs ([], unass) = ()
            | walkInstrs (ins :: rest, unass) =
                let
                  fun findU r = IntMap.find (unass, r)
                  fun rmU r = if IntMap.member (unass, r) then IntMap.remove (unass, r) else unass
                  fun checkRead r = downgradeOpt (findU r)
                  fun clearWrite r = (downgradeOpt (findU r); rmU r)
                  fun checkCall (callee : Wam.pi, args : int list, allowOut : bool) =
                    let
                      val calleeArrOpt = StringMap.find (maskMap, piKey callee)
                      fun hasDupIn (_, []) = false
                        | hasDupIn (x, y :: ys) = x = y orelse hasDupIn (x, ys)
                      fun checkDups [] = false
                        | checkDups (x :: xs) = hasDupIn (x, xs) orelse checkDups xs
                      val dup = checkDups args
                    in
                      let
                        fun go (_, [], u) = u
                          | go (idx, a :: restArgs, u) =
                              case IntMap.find (u, a) of
                                NONE => go (idx + 1, restArgs, u)
                              | SOME oinfo =>
                                  let
                                    val okOut =
                                      allowOut andalso not dup andalso
                                      (case calleeArrOpt of
                                         SOME ca => idx < Array.length ca andalso Array.sub (ca, idx)
                                       | NONE => false)
                                  in
                                    if okOut then go (idx + 1, restArgs, IntMap.remove (u, a))
                                    else (downgrade (origRoot oinfo); go (idx + 1, restArgs, IntMap.remove (u, a)))
                                  end
                      in
                        go (0, args, unass)
                      end
                    end
                in
                  case ins of
                    Wam.Span _ => walkInstrs (rest, unass)
                  | Wam.GetVar (dst, src) =>
                      (checkRead src; walkInstrs (rest, clearWrite dst))
                  | Wam.GetAtom (_, r) => walkInstrs (rest, rmU r)
                  | Wam.GetInt (_, r) => walkInstrs (rest, rmU r)
                  | Wam.GetFloat (_, r) => walkInstrs (rest, rmU r)
                  | Wam.GetString (_, r) => walkInstrs (rest, rmU r)
                  | Wam.GetRat (_, _, r) => walkInstrs (rest, rmU r)
                  | Wam.GetVal (r1, r2) =>
                      (case (findU r1, findU r2) of
                         (NONE, NONE) => walkInstrs (rest, unass)
                       | (SOME o1, NONE) => walkInstrs (rest, rmU r1)
                       | (NONE, SOME o2) => walkInstrs (rest, rmU r2)
                       | (SOME (ORoot i1), SOME (ORoot i2)) =>
                           (* Prefer earlier parameter as input, later as output unless equal *)
                           (if i1 < i2 then (downgrade i1; walkInstrs (rest, rmU r2))
                            else if i2 < i1 then (downgrade i2; walkInstrs (rest, rmU r1))
                            else (downgrade i1; walkInstrs (rest, rmU r1)))
                       | (SOME (OSub i1), SOME (ORoot i2)) =>
                           (downgrade i1; walkInstrs (rest, rmU r2))
                       | (SOME (ORoot i1), SOME (OSub i2)) =>
                           (downgrade i2; walkInstrs (rest, rmU r1))
                       | (SOME o1, SOME o2) =>
                           (downgrade (origRoot o1); downgrade (origRoot o2);
                            walkInstrs (rest, rmU r1)))
                  | Wam.GetList (src, rh, rtReg) =>
                      (case findU src of
                         SOME oinfo =>
                           let
                             val rtIdx = origRoot oinfo
                             val u1 = rmU src
                             val _ = downgradeOpt (IntMap.find (u1, rh))
                             val _ = downgradeOpt (IntMap.find (u1, rtReg))
                             val u2 = IntMap.insert (IntMap.insert (u1, rh, OSub rtIdx), rtReg, OSub rtIdx)
                           in
                             walkInstrs (rest, u2)
                           end
                       | NONE =>
                           let
                             val _ = downgradeOpt (findU rh)
                             val _ = downgradeOpt (findU rtReg)
                             val u1 = rmU rh
                             val u2 = if IntMap.member (u1, rtReg) then IntMap.remove (u1, rtReg) else u1
                           in
                             walkInstrs (rest, u2)
                           end)
                  | Wam.GetStr (_, _, src, args) =>
                      (case findU src of
                         SOME oinfo =>
                           let
                             val rtIdx = origRoot oinfo
                             val u1 = rmU src
                             val u2 = List.foldl (fn (r, m) => (downgradeOpt (IntMap.find (m, r)); IntMap.insert (m, r, OSub rtIdx))) u1 args
                           in
                             walkInstrs (rest, u2)
                           end
                       | NONE =>
                           let
                             val u2 = List.foldl (fn (r, m) => (downgradeOpt (IntMap.find (m, r)); if IntMap.member (m, r) then IntMap.remove (m, r) else m)) unass args
                           in
                             walkInstrs (rest, u2)
                           end)
                  | Wam.PutVar dst => walkInstrs (rest, clearWrite dst)
                  | Wam.PutAtom (dst, _) => walkInstrs (rest, clearWrite dst)
                  | Wam.PutInt (dst, _) => walkInstrs (rest, clearWrite dst)
                  | Wam.PutFloat (dst, _) => walkInstrs (rest, clearWrite dst)
                  | Wam.PutString (dst, _) => walkInstrs (rest, clearWrite dst)
                  | Wam.PutRat (dst, _, _) => walkInstrs (rest, clearWrite dst)
                  | Wam.PutList (dst, h, t) =>
                      (checkRead h; checkRead t; walkInstrs (rest, clearWrite dst))
                  | Wam.PutStr (dst, _, args) =>
                      (List.app checkRead args; walkInstrs (rest, clearWrite dst))
                  | Wam.PutDict (dst, tg, kvs) =>
                      (checkRead tg; List.app (fn (_, v) => checkRead v) kvs; walkInstrs (rest, clearWrite dst))
                  | Wam.GetLevel dst => walkInstrs (rest, clearWrite dst)
                  | Wam.Cut r => (checkRead r; walkInstrs (rest, unass))
                  | Wam.NeckCut => walkInstrs (rest, unass)
                  | Wam.Builtin (nm, args, dstOpt) =>
                      let
                        val outPosOpt =
                          case (nm, List.length args, dstOpt) of
                            ("is", 2, NONE) => SOME 0
                          | ("copy_term", 2, NONE) => SOME 1
                          | ("atom_length", 2, NONE) => SOME 1
                          | ("string_length", 2, NONE) => SOME 1
                          | ("arg", 3, NONE) => SOME 2
                          | _ => NONE
                        fun checkIdx (_, [], u) = u
                          | checkIdx (i, a :: as', u) =
                              if SOME i = outPosOpt then
                                checkIdx (i + 1, as', if IntMap.member (u, a) then IntMap.remove (u, a) else u)
                              else
                                (downgradeOpt (IntMap.find (u, a));
                                 checkIdx (i + 1, as', if IntMap.member (u, a) then IntMap.remove (u, a) else u))
                        val u1 = checkIdx (0, args, unass)
                        val u2 =
                          case dstOpt of
                            NONE => u1
                          | SOME d => (downgradeOpt (IntMap.find (u1, d)); if IntMap.member (u1, d) then IntMap.remove (u1, d) else u1)
                      in
                        walkInstrs (rest, u2)
                      end
                  | Wam.DirectCall (callee, args, dstOpt) =>
                      let
                        val u1 = checkCall (callee, args, true)
                        val u2 =
                          case dstOpt of
                            NONE => u1
                          | SOME d => (downgradeOpt (IntMap.find (u1, d)); if IntMap.member (u1, d) then IntMap.remove (u1, d) else u1)
                      in
                        walkInstrs (rest, u2)
                      end
                  | Wam.Call (callee, args, contLbl) =>
                      let val u1 = checkCall (callee, args, true) in
                        walkBlock (contLbl, u1)
                      end
                  | Wam.Execute (callee, args) =>
                      ignore (checkCall (callee, args, true))
                  | Wam.Proceed => ()
                  | Wam.Fail => ()
                  | Wam.Throw r => checkRead r
                  | Wam.Jump l => walkBlock (l, unass)
                  | Wam.Trust l => walkBlock (l, unass)
                  | Wam.Try (b, a) => (walkBlock (b, unass); walkBlock (a, unass))
                  | Wam.Retry (b, a) => (walkBlock (b, unass); walkBlock (a, unass))
                  | Wam.BranchBool (r, lt, lf) => (checkRead r; walkBlock (lt, unass); walkBlock (lf, unass))
                  | Wam.SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str, l_other} =>
                      (checkRead arg;
                       List.app (fn NONE => () | SOME l => walkBlock (l, unass))
                         [l_var, l_atom, l_int, l_float, l_list, l_str, l_other])
                  | Wam.SwitchOnConst {arg, atoms, ints, default} =>
                      (checkRead arg;
                       List.app (fn (_, l) => walkBlock (l, unass)) atoms;
                       List.app (fn (_, l) => walkBlock (l, unass)) ints;
                       case default of NONE => () | SOME l => walkBlock (l, unass))
                  | Wam.SwitchOnStruct {arg, table, default} =>
                      (checkRead arg;
                       List.app (fn (_, l) => walkBlock (l, unass)) table;
                       case default of NONE => () | SOME l => walkBlock (l, unass))
                  | Wam.Catch (b, _, h) => (walkBlock (b, unass); walkBlock (h, unass))
                  | Wam.Reset (b, _, _, a) => (walkBlock (b, unass); walkBlock (a, unass))
                  | Wam.Shift r => checkRead r
                end
        in
          walkBlock (#entry p, initOrigs ())
        end

      fun fix () =
        let val ch = ref false in
          List.app (fn p => analyzeProc (p, ch)) pureProcs;
          if !ch then fix () else ()
        end
      val () = fix ()
    in
      List.foldl (fn (p, m) =>
        let
          val arr = valOf (StringMap.find (maskMap, piKey (#pi p)))
          val mask = List.tabulate (Array.length arr, fn i => Array.sub (arr, i))
          val inCount = List.length (List.filter (fn b => not b) mask)
          val hasOut = List.exists (fn b => b) mask
        in
          if hasOut andalso inCount <= maxDirectArity then
            StringMap.insert (m, piKey (#pi p), mask)
          else m
        end) StringMap.empty pureProcs
    end

  (* ---- Import registry for SupportAbi & external Prolog units ---- *)

  type import_reg = B.import_registry
  val newImportReg = B.newImportRegistry
  val registerImport = B.registerImport

  fun resolvePlSupport (opts : options, imports : import_reg, termTy : Ty.ty) : pl_support_syms option =
    if #standalone opts then NONE
    else
      case #support opts of
        NONE => NONE
      | SOME layer =>
          case SupportAbi.findWithArity (layer, "PlSupport.rt_builtin_vec", 1) of
            NONE => NONE
          | SOME _ =>
              let
                fun req (symName : string, paramTy : Ty.ty, resTy : Ty.ty) : int =
                  case SupportAbi.findWithArity (layer, symName, 1) of
                    SOME sym => registerImport (imports, #key sym, [paramTy], resTy, true)
                  | NONE => raise LowerError ("PlSupport layer missing symbol \"" ^ symName ^ "\"")
                val initSym = if #swiMode opts then "PlSupport.rt_init_swi" else "PlSupport.rt_init"
                val pairIntTy = Ty.tuple [Ty.int, Ty.int]
              in
                SOME {
                  rtInit = req (initSym, Ty.unit, Ty.unit),
                  rtSetAtoms = req ("PlSupport.rt_set_atoms", vectorTy Ty.string, Ty.unit),
                  rtSetFunctors = req ("PlSupport.rt_set_functors", vectorTy pairIntTy, Ty.unit),
                  rtInternAtom = req ("PlSupport.rt_intern_atom", Ty.string, Ty.int),
                  rtAtomName = req ("PlSupport.rt_atom_name", Ty.int, Ty.string),
                  rtInternFunctor = req ("PlSupport.rt_intern_functor", termTy, Ty.int),
                  rtFreshVar = req ("PlSupport.rt_fresh_var", Ty.unit, termTy),
                  rtUnify = req ("PlSupport.rt_unify", termTy, Ty.int),
                  rtUnifyOc = req ("PlSupport.rt_unify_oc", termTy, Ty.int),
                  rtCopyTerm = req ("PlSupport.rt_copy_term", termTy, termTy),
                  rtTermEq = req ("PlSupport.rt_term_eq", termTy, Ty.bool),
                  rtTermCompare = req ("PlSupport.rt_term_compare", termTy, Ty.int),
                  rtTrailMark = req ("PlSupport.rt_trail_mark", Ty.unit, Ty.int),
                  rtTrailUndo = req ("PlSupport.rt_trail_undo", Ty.int, Ty.unit),
                  rtCpGen = req ("PlSupport.rt_cp_gen", Ty.unit, Ty.int),
                  rtBumpCpGen = req ("PlSupport.rt_bump_cp_gen", Ty.unit, Ty.int),
                  rtTidyTrail = req ("PlSupport.rt_tidy_trail", termTy, Ty.unit),
                  rtSolverMark = req ("PlSupport.rt_solver_mark", Ty.unit, Ty.int),
                  rtSolverRestore = req ("PlSupport.rt_solver_restore", Ty.int, Ty.unit),
                  rtPromptPush = req ("PlSupport.rt_prompt_push", termTy, Ty.int),
                  rtPromptPop = req ("PlSupport.rt_prompt_pop", Ty.unit, termTy),
                  rtPromptDepth = req ("PlSupport.rt_prompt_depth", Ty.unit, Ty.int),
                  rtTrailSlice = req ("PlSupport.rt_trail_slice", Ty.int, Ty.int),
                  rtTrailReplay = req ("PlSupport.rt_trail_replay", Ty.int, Ty.unit),
                  rtHasWakeups = req ("PlSupport.rt_has_wakeups", Ty.unit, Ty.bool),
                  rtTakeWakeups = req ("PlSupport.rt_take_wakeups", Ty.unit, termTy),
                  rtClearWakeups = req ("PlSupport.rt_clear_wakeups", Ty.unit, Ty.unit),
                  rtBuiltinVec = req ("PlSupport.rt_builtin_vec", vectorTy termTy, Ty.int),
                  rtLastResult = req ("PlSupport.rt_last_result", Ty.unit, termTy),
                  rtWriteString = req ("PlSupport.rt_write_string", Ty.string, Ty.unit),
                  rtConfigure = req ("PlSupport.rt_configure", termTy, Ty.unit),
                  rtModeFlags = req ("PlSupport.rt_mode_flags", Ty.unit, Ty.int),
                  rtEntryModule = req ("PlSupport.rt_entry_module", Ty.unit, Ty.string),
                  rtUnknownIsFail = req ("PlSupport.rt_unknown_is_fail", Ty.unit, Ty.bool),
                  rtFunctorAtom = req ("PlSupport.rt_functor_atom", Ty.int, Ty.int),
                  rtFunctorArity = req ("PlSupport.rt_functor_arity", Ty.int, Ty.int),
                  rtRaiseUncaught = req ("PlSupport.rt_raise_uncaught", termTy, Ty.unit),
                  rtRaiseDirectFail = req ("PlSupport.rt_raise_direct_fail", Ty.unit, Ty.unit),
                  rtRaiseDirectSucceeded = req ("PlSupport.rt_raise_direct_succeeded", Ty.unit, Ty.unit),
                  rtExnKind = req ("PlSupport.rt_exn_kind", Ty.exn, Ty.int),
                  rtUncaughtBall = req ("PlSupport.rt_uncaught_ball", Ty.exn, termTy),
                  rtEscapeCdd = req ("PlSupport.rt_escape_cdd", Ty.exn, Ty.int),
                  rtEscapeInvoke = req ("PlSupport.rt_escape_invoke", Ty.exn, Ty.arrow (termTy, Ty.unit)),
                  rtEscapeBall = req ("PlSupport.rt_escape_ball", Ty.exn, termTy),
                  rtSaveCtrl = req ("PlSupport.rt_save_ctrl", Ty.unit, fkTy),
                  rtDirectDepth = req ("PlSupport.rt_direct_depth", Ty.unit, Ty.int),
                  rtSetDirectDepth = req ("PlSupport.rt_set_direct_depth", Ty.int, Ty.unit),
                  rtAllocCut = req ("PlSupport.rt_alloc_cut", fkTy, Ty.int),
                  rtSetCutMeta = req ("PlSupport.rt_set_cut_meta", termTy, Ty.unit),
                  rtCutCount = req ("PlSupport.rt_cut_count", Ty.unit, Ty.int),
                  rtCutFk = req ("PlSupport.rt_cut_fk", Ty.int, fkTy),
                  rtCutMark = req ("PlSupport.rt_cut_mark", Ty.int, Ty.int),
                  rtCutGen = req ("PlSupport.rt_cut_gen", Ty.int, Ty.int),
                  rtCatchCpsPush = req ("PlSupport.rt_catch_cps_push", fkTy, Ty.int),
                  rtCatchSetInvoke = req ("PlSupport.rt_catch_set_invoke", Ty.arrow (termTy, Ty.unit), Ty.unit),
                  rtCatchRemove = req ("PlSupport.rt_catch_remove", Ty.int, Ty.unit),
                  rtCatchSaveAndRemove = req ("PlSupport.rt_catch_save_and_remove", Ty.int, fkTy),
                  rtCatchHFk = req ("PlSupport.rt_catch_hfk", Ty.unit, fkTy),
                  rtCatchReanc = req ("PlSupport.rt_catch_reanc", Ty.unit, Ty.bool),
                  rtThrow = req ("PlSupport.rt_throw", termTy, Ty.unit),
                  rtResetBegin = req ("PlSupport.rt_reset_begin", skTy, Ty.int),
                  rtResetSetShift = req ("PlSupport.rt_reset_set_shift", Ty.arrow (termTy, Ty.unit), Ty.unit),
                  rtResetEnd = req ("PlSupport.rt_reset_end", Ty.int, skTy),
                  rtResetRestoreFn = req ("PlSupport.rt_reset_restore_fn", Ty.unit, fkTy),
                  rtResetFail = req ("PlSupport.rt_reset_fail", Ty.int, Ty.unit),
                  rtShiftBegin = req ("PlSupport.rt_shift_begin", Ty.unit, Ty.bool),
                  rtShiftCommit = req ("PlSupport.rt_shift_commit", skTy, Ty.int),
                  rtShiftFinish = req ("PlSupport.rt_shift_finish", fkTy, Ty.arrow (termTy, Ty.unit)),
                  rtShiftCont = req ("PlSupport.rt_shift_cont", Ty.unit, termTy),
                  rtShiftFk = req ("PlSupport.rt_shift_fk", Ty.unit, fkTy),
                  rtContValid = req ("PlSupport.rt_cont_valid", Ty.int, Ty.bool),
                  rtContSlice = req ("PlSupport.rt_cont_slice", Ty.int, Ty.int),
                  rtContBegin = req ("PlSupport.rt_cont_begin", termTy, Ty.unit),
                  rtContRestoreFn = req ("PlSupport.rt_cont_restore_fn", Ty.unit, fkTy),
                  rtContSetSk = req ("PlSupport.rt_cont_set_sk", skTy, Ty.unit),
                  rtContCommit = req ("PlSupport.rt_cont_commit", fkTy, skTy),
                  rtRegisterPredMeta = req ("PlSupport.rt_register_pred_meta", termTy, Ty.unit),
                  rtRegisterPredFn = req ("PlSupport.rt_register_pred_fn", Ty.arrow (termTy, Ty.unit), Ty.unit),
                  rtRegisterAlias = req ("PlSupport.rt_register_alias", termTy, Ty.unit),
                  rtFindPred = req ("PlSupport.rt_find_pred", termTy, Ty.int),
                  rtFoundPred = req ("PlSupport.rt_found_pred", Ty.unit, Ty.arrow (termTy, Ty.unit)),
                  rtMetaSetSk = req ("PlSupport.rt_meta_set_sk", skTy, Ty.unit),
                  rtMetaGetSk = req ("PlSupport.rt_meta_get_sk", Ty.unit, skTy),
                  rtMetaSetFk = req ("PlSupport.rt_meta_set_fk", fkTy, Ty.unit),
                  rtMetaGetFk = req ("PlSupport.rt_meta_get_fk", Ty.unit, fkTy),
                  rtBuiltinMeta = req ("PlSupport.rt_builtin_meta", termTy, Ty.int),
                  rtIsDynamicPred = req ("PlSupport.rt_is_dynamic_pred", termTy, Ty.bool),
                  rtFindCallDynamic = req ("PlSupport.rt_find_call_dynamic", Ty.unit, Ty.bool),
                  rtSetWakeupHook = req ("PlSupport.rt_set_wakeup_hook", Ty.arrow (termTy, Ty.unit), Ty.unit),
                  rtHasWakeupHook = req ("PlSupport.rt_has_wakeup_hook", Ty.unit, Ty.bool),
                  rtWakeupSetSk = req ("PlSupport.rt_wakeup_set_sk", skTy, Ty.unit),
                  rtWakeupGetSk = req ("PlSupport.rt_wakeup_get_sk", Ty.unit, skTy),
                  rtWakeupSetFk = req ("PlSupport.rt_wakeup_set_fk", fkTy, Ty.unit),
                  rtWakeupGetFk = req ("PlSupport.rt_wakeup_get_fk", Ty.unit, fkTy),
                  rtWakeupCall = req ("PlSupport.rt_wakeup_call", termTy, Ty.unit)
                }
              end

  (* ---- Lowering context ---- *)

  type ctx = {
    rt : rt,
    opts : options,
    prog : Wam.program,
    procs : proc_entry StringMap.map,
    importedSpecs : imported_proc StringMap.map,
    importedCache : proc_entry StringMap.map ref,
    imports : import_reg,
    plSupport : pl_support_syms option,
    hasDelimited : bool,
    hasCatch : bool
  }

  fun cpsSigTypes (termTy : Ty.ty, arity : int) : Ty.ty list =
    if arity > maxDirectArity then [vectorTy termTy, skTy, fkTy]
    else List.tabulate (arity, fn _ => termTy) @ [skTy, fkTy]

  fun directSigTypes (termTy : Ty.ty, arity : int, det : Wam.det) : Ty.ty list * Ty.ty =
    let
      val pTys =
        if arity = 0 then [Ty.unit]
        else if arity > maxDirectArity then [vectorTy termTy]
        else List.tabulate (arity, fn _ => termTy)
      val rTy = case det of Wam.Det => Ty.unit | _ => Ty.bool
    in
      (pTys, rTy)
    end

  fun lookupProc (cx : ctx, pi : Wam.pi) : proc_entry =
    let val k = piKey pi in
      case StringMap.find (#procs cx, k) of
        SOME e => e
      | NONE =>
          case StringMap.find (!(#importedCache cx), k) of
            SOME e => e
          | NONE =>
              case StringMap.find (#importedSpecs cx, k) of
                SOME ip =>
                  let
                    val termTy = #termTy (#tt (#rt cx))
                    val arity = #arity pi
                    val cpsSt = registerImport (#imports cx, #cpsKey ip, cpsSigTypes (termTy, arity), Ty.unit, true)
                    val dirStOpt =
                      case #directKey ip of
                        NONE => NONE
                      | SOME dk =>
                          let val (pTys, rTy) = directSigTypes (termTy, arity, #det ip)
                          in SOME (registerImport (#imports cx, dk, pTys, rTy, true)) end
                    val entry : proc_entry = {
                      pi = pi, arity = arity, det = #det ip,
                      cpsStamp = cpsSt, directStamp = dirStOpt,
                      unboxedStamp = NONE, outMask = [],
                      pureDirect = isSome dirStOpt, imported = true
                    }
                  in
                    #importedCache cx := StringMap.insert (!(#importedCache cx), k, entry);
                    entry
                  end
              | NONE => raise LowerError ("undefined Prolog procedure " ^ Wam.piToString pi)
    end

  fun emitPackArgs (cx : ctx, arity : int, argAtoms : M.atom list, k : M.atom list -> M.exp) : M.exp =
    if arity > maxDirectArity then
      emitVector (#termTy (#tt (#rt cx)), aGlob (#gNilAtom (#rt cx)), argAtoms, fn v => k [v])
    else
      k argAtoms

  fun emitPackDirectArgs (cx : ctx, arity : int, argAtoms : M.atom list, k : M.atom list -> M.exp) : M.exp =
    if arity = 0 then k [M.Unit]
    else if arity > maxDirectArity then
      emitVector (#termTy (#tt (#rt cx)), aGlob (#gNilAtom (#rt cx)), argAtoms, fn v => k [v])
    else
      k argAtoms

  (* Resolve a Span to a Mid.Mark position *)
  fun spanToPos (file : string, line : int, col : int) : M.pos =
    case MidBuilder.placeAt {file = file, line = line, col = col} of
      SOME sp => (sp, [])
    | NONE =>
        ({file = file, start = Int.max (0, line), stop = Int.max (0, col)}, [])

  (* The place of a procedure: of its first clause, the first position in its blocks. *)
  fun placeOfProc (proc : Wam.proc) : Source.span option =
    let
      fun inInstrs [] = NONE
        | inInstrs (Wam.Span (file, line, col) :: _) = SOME {file = file, line = line, col = col}
        | inInstrs (_ :: rest) = inInstrs rest
      fun inBlocks [] = NONE
        | inBlocks ((b : Wam.block) :: rest) = case inInstrs (#instrs b) of NONE => inBlocks rest | found => found
    in Option.mapPartial MidBuilder.placeAt (inBlocks (#blocks proc)) end

  (* ---- Shared builtin lowering (works for both CPS and Direct mode!) ---- *)

  fun resolveSupportBinding (cx : ctx, name : string, nargs : int)
      : (SupportAbi.symbol * builtin_conv * bool) option =
    case #support (#opts cx) of
      NONE => NONE
    | SOME layer =>
        let
          fun pickSym (symName, conv) =
            case conv of
              ConvUnitToTerm =>
                Option.map (fn s => (s, conv, false)) (SupportAbi.findWithArity (layer, symName, 1))
            | ConvUnitToUnit =>
                Option.map (fn s => (s, conv, false)) (SupportAbi.findWithArity (layer, symName, 1))
            | _ =>
                if nargs <= 1 then
                  Option.map (fn s => (s, conv, false)) (SupportAbi.findWithArity (layer, symName, 1))
                else
                  (case SupportAbi.findWithArity (layer, symName, nargs) of
                     SOME s => SOME (s, conv, false)
                   | NONE =>
                       Option.map (fn s => (s, conv, true)) (SupportAbi.findWithArity (layer, symName, 1)))
        in
          case List.find (fn (b : builtin_binding) => #builtin b = name) (#builtins (#opts cx)) of
            SOME {symbol, conv, ...} =>
              (case pickSym (symbol, conv) of
                 SOME r => SOME r
               | NONE => raise LowerError ("support layer missing symbol \"" ^ symbol ^ "\" for builtin \"" ^ name ^ "\""))
          | NONE =>
              (* Also allow direct `"Mod.fn"` lookup when present in the loaded support layer *)
              (case SupportAbi.find (layer, name) of
                 NONE => NONE
               | SOME s0 =>
                   let
                     val conv =
                       if #resultRep s0 = Low.repCode Low.RCon0 then ConvTermToBool
                       else if #resultRep s0 = Low.repCode Low.RUnit then
                         if nargs = 0 then ConvUnitToUnit else ConvTermToUnit
                       else
                         if nargs = 0 then ConvUnitToTerm else ConvTermToTerm
                   in
                     pickSym (name, conv)
                   end)
        end

  (* Emit a non-`call_continuation` builtin given argument atoms and continuations:
     - `onOk (resOpt : M.atom option)`
     - `onFail ()` *)
  fun emitBuiltin (cx : ctx, name : string, args : M.atom list,
                   onOk : M.atom option -> M.exp, onFail : unit -> M.exp) : M.exp =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
      val nargs = List.length args
    in
      mkJoin0 ([], onFail, fn jFail =>
        let
          fun failJ () = M.Jump (jFail, [])
          fun okNone () = onOk NONE
          fun okTerm a = onOk (SOME a)
          fun throwMsg msg =
            let1 (termTy, appG (#fMakeSimpleError rt, [cInt (#idError rt), cStr msg]), fn ball =>
              letU (appG (#fDoThrow rt, [ball]), failJ ()))
          fun throwOccurs () =
            let1 (termTy, appG (#fMakeOccursError rt, [M.Unit]), fn ball =>
              letU (appG (#fDoThrow rt, [ball]), failJ ()))
          fun retCanonInt (zA : M.atom, k : M.atom -> M.exp) : M.exp =
            let1 (Ty.bool, prim1 ("intinf_is_small", intinfTy, Ty.bool, zA), fn sm =>
              M.If (sm,
                let1 (Ty.int, prim1 ("intinf_to_int", intinfTy, Ty.int, zA), fn zi =>
                  let1 (termTy, M.Con (tagFix, termTy, zi), k)),
                let1 (termTy, M.Con (tagInt, termTy, zA), k)))
          fun promoteFixPair (xa : M.atom, xb : M.atom, k : M.atom * M.atom -> M.exp) : M.exp =
            let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xa), fn za =>
              let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xb), fn zb => k (za, zb)))
          fun inSafeRange (lo : IntInf.int, hi : IntInf.int, xa : M.atom, xb : M.atom,
                           onSafe : unit -> M.exp, onOver : unit -> M.exp) : M.exp =
            mkJoin0 ([], onOver, fn jOver =>
              let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, xa, B.cIntInf lo), fn a1 =>
                M.If (a1,
                  let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, xa, B.cIntInf hi), fn a2 =>
                    M.If (a2,
                      let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, xb, B.cIntInf lo), fn b1 =>
                        M.If (b1,
                          let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, xb, B.cIntInf hi), fn b2 =>
                            M.If (b2, onSafe (), M.Jump (jOver, []))),
                          M.Jump (jOver, []))),
                      M.Jump (jOver, []))),
                  M.Jump (jOver, []))))
          fun binInt (a, b, fixPrimOpt, primName, safeRangeOpt) =
            emitDeref (rt, a, fn da =>
              emitDeref (rt, b, fn db =>
                mkJoin1 ([termTy], okTerm, fn jRes =>
                  mkJoin0 ([], fn () => throwMsg ("type_error(integer, " ^ name ^ ")"), fn jErr =>
                    let
                      fun doBig (za, zb) =
                        let1 (intinfTy, prim2 (primName, intinfTy, intinfTy, intinfTy, za, zb), fn zr =>
                          retCanonInt (zr, fn tr => M.Jump (jRes, [tr])))
                    in
                      M.Case (da, [
                        (tagFix,
                         let1 (Ty.int, M.Decon (tagFix, termTy, da), fn xa =>
                           M.Case (db, [
                             (tagFix,
                              let1 (Ty.int, M.Decon (tagFix, termTy, db), fn xb =>
                                case (fixPrimOpt, safeRangeOpt) of
                                  (SOME fPrim, SOME (lo, hi)) =>
                                    inSafeRange (lo, hi, xa, xb,
                                      fn () =>
                                        let1 (Ty.int, prim2 (fPrim, Ty.int, Ty.int, Ty.int, xa, xb), fn xr =>
                                          let1 (termTy, M.Con (tagFix, termTy, xr), fn tr => M.Jump (jRes, [tr]))),
                                      fn () => promoteFixPair (xa, xb, doBig))
                                | _ => promoteFixPair (xa, xb, doBig))),
                             (tagInt,
                              let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xa), fn za =>
                                let1 (intinfTy, M.Decon (tagInt, termTy, db), fn zb => doBig (za, zb))))
                           ], SOME (M.Jump (jErr, []))))),
                        (tagInt,
                         let1 (intinfTy, M.Decon (tagInt, termTy, da), fn za =>
                           M.Case (db, [
                             (tagFix,
                              let1 (Ty.int, M.Decon (tagFix, termTy, db), fn xb =>
                                let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xb), fn zb => doBig (za, zb)))),
                             (tagInt,
                              let1 (intinfTy, M.Decon (tagInt, termTy, db), fn zb => doBig (za, zb)))
                           ], SOME (M.Jump (jErr, [])))))
                      ], SOME (M.Jump (jErr, [])))
                    end))))
          fun binIntDiv (a, b, fixPrim, primName) =
            emitDeref (rt, a, fn da =>
              emitDeref (rt, b, fn db =>
                mkJoin1 ([termTy], okTerm, fn jRes =>
                  mkJoin0 ([], fn () => throwMsg ("type_error(integer, " ^ name ^ ")"), fn jErr =>
                    mkJoin0 ([], fn () => throwMsg ("evaluation_error(zero_divisor, " ^ name ^ ")"), fn jZero =>
                      let
                        fun doBig (za, zb) =
                          emitIntInf (IntInf.fromInt 0, fn z0 =>
                            let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, zb, z0), fn isZero =>
                              M.If (isZero, M.Jump (jZero, []),
                                let1 (intinfTy, prim2 (primName, intinfTy, intinfTy, intinfTy, za, zb), fn zr =>
                                  retCanonInt (zr, fn tr => M.Jump (jRes, [tr]))))))
                      in
                        M.Case (da, [
                          (tagFix,
                           let1 (Ty.int, M.Decon (tagFix, termTy, da), fn xa =>
                             M.Case (db, [
                               (tagFix,
                                let1 (Ty.int, M.Decon (tagFix, termTy, db), fn xb =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, xb, cInt 0), fn isZero =>
                                    M.If (isZero, M.Jump (jZero, []),
                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, xa, B.cIntInf (B.fixMin ())), fn isMin =>
                                        M.If (isMin,
                                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, xb, cInt ~1), fn isM1 =>
                                            M.If (isM1, promoteFixPair (xa, xb, doBig),
                                              let1 (Ty.int, prim2 (fixPrim, Ty.int, Ty.int, Ty.int, xa, xb), fn xr =>
                                                let1 (termTy, M.Con (tagFix, termTy, xr), fn tr => M.Jump (jRes, [tr]))))),
                                          let1 (Ty.int, prim2 (fixPrim, Ty.int, Ty.int, Ty.int, xa, xb), fn xr =>
                                            let1 (termTy, M.Con (tagFix, termTy, xr), fn tr => M.Jump (jRes, [tr]))))))))),
                               (tagInt,
                                let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xa), fn za =>
                                  let1 (intinfTy, M.Decon (tagInt, termTy, db), fn zb => doBig (za, zb))))
                             ], SOME (M.Jump (jErr, []))))),
                          (tagInt,
                           let1 (intinfTy, M.Decon (tagInt, termTy, da), fn za =>
                             M.Case (db, [
                               (tagFix,
                                let1 (Ty.int, M.Decon (tagFix, termTy, db), fn xb =>
                                  let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xb), fn zb => doBig (za, zb)))),
                               (tagInt,
                                let1 (intinfTy, M.Decon (tagInt, termTy, db), fn zb => doBig (za, zb)))
                             ], SOME (M.Jump (jErr, [])))))
                        ], SOME (M.Jump (jErr, [])))
                      end)))))
          fun cmpInt (a, b, fixPrim, primName, invert) =
            emitDeref (rt, a, fn da =>
              emitDeref (rt, b, fn db =>
                mkJoin1 ([Ty.bool], fn c =>
                  if invert then M.If (c, failJ (), okTerm (aGlob (#gTrueAtom rt)))
                  else M.If (c, okTerm (aGlob (#gTrueAtom rt)), failJ ()),
                fn jCmp =>
                  mkJoin0 ([], fn () => throwMsg ("type_error(integer, " ^ name ^ ")"), fn jErr =>
                    M.Case (da, [
                      (tagFix,
                       let1 (Ty.int, M.Decon (tagFix, termTy, da), fn xa =>
                         M.Case (db, [
                           (tagFix,
                            let1 (Ty.int, M.Decon (tagFix, termTy, db), fn xb =>
                              let1 (Ty.bool, prim2 (fixPrim, Ty.int, Ty.int, Ty.bool, xa, xb), fn c => M.Jump (jCmp, [c])))),
                           (tagInt,
                            let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xa), fn za =>
                              let1 (intinfTy, M.Decon (tagInt, termTy, db), fn zb =>
                                let1 (Ty.bool, prim2 (primName, intinfTy, intinfTy, Ty.bool, za, zb), fn c => M.Jump (jCmp, [c])))))
                         ], SOME (M.Jump (jErr, []))))),
                      (tagInt,
                       let1 (intinfTy, M.Decon (tagInt, termTy, da), fn za =>
                         M.Case (db, [
                           (tagFix,
                            let1 (Ty.int, M.Decon (tagFix, termTy, db), fn xb =>
                              let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xb), fn zb =>
                                let1 (Ty.bool, prim2 (primName, intinfTy, intinfTy, Ty.bool, za, zb), fn c => M.Jump (jCmp, [c]))))),
                           (tagInt,
                            let1 (intinfTy, M.Decon (tagInt, termTy, db), fn zb =>
                              let1 (Ty.bool, prim2 (primName, intinfTy, intinfTy, Ty.bool, za, zb), fn c => M.Jump (jCmp, [c]))))
                         ], SOME (M.Jump (jErr, [])))))
                    ], SOME (M.Jump (jErr, [])))))))

          fun dispatchSlowWith (kNone : unit -> M.exp, kTerm : M.atom -> M.exp) : M.exp =
            case #plSupport cx of
              SOME ps =>
                let
                  fun dispatchSupportWith (onRes : M.atom -> M.exp) (bName : string, bArgs : M.atom list) : M.exp =
                    let1 (termTy, M.Con (tagString, termTy, cStr bName), fn nmTerm =>
                      emitVector (termTy, aGlob (#gNilAtom rt), nmTerm :: bArgs, fn vec =>
                        let1 (Ty.int, appG (#rtBuiltinVec ps, [vec]), fn status =>
                          M.Case (status, [
                            (0, failJ ()),
                            (1, let1 (termTy, appG (#rtLastResult ps, [M.Unit]), onRes))
                          ], SOME (
                            let1 (termTy, appG (#rtLastResult ps, [M.Unit]), fn ball =>
                              letU (appG (#fDoThrow rt, [ball]), failJ ())))))))
                  fun dispatchSupport (bName : string, bArgs : M.atom list) : M.exp =
                    dispatchSupportWith kTerm (bName, bArgs)
                in
                  case (name, args) of
                    ("print_term", [a]) => dispatchSupport ("write", [a])
                  | ("print_string", [a]) =>
                      emitDeref (rt, a, fn da =>
                        mkJoin0 ([], kNone, fn jOk =>
                          M.Case (da, [
                            (tagString,
                             let1 (Ty.string, M.Decon (tagString, termTy, da), fn s =>
                               letU (appG (#rtWriteString ps, [s]), M.Jump (jOk, [])))),
                            (tagAtom,
                             let1 (Ty.int, M.Decon (tagAtom, termTy, da), fn aid =>
                               let1 (Ty.string, appG (#fAtomName rt, [aid]), fn s =>
                                 letU (appG (#rtWriteString ps, [s]), M.Jump (jOk, [])))))
                          ], SOME (dispatchSupportWith (fn _ => M.Jump (jOk, [])) ("write", [da])))))
                  | _ => dispatchSupport (name, args)
                end
            | NONE =>
                case (name, args) of
                  ("put_attr", [v, m, aval]) =>
                    emitDeref (rt, m, fn dm =>
                      M.Case (dm, [
                        (tagAtom,
                         let1 (Ty.int, M.Decon (tagAtom, termTy, dm), fn mid =>
                           let1 (Ty.bool, appG (#fPutAttr rt, [v, mid, aval]), fn ok =>
                             M.If (ok, kNone (), failJ ()))))
                      ], SOME (throwMsg "type_error(atom, put_attr)")))
                | ("get_attr", [v, m]) =>
                    emitDeref (rt, m, fn dm =>
                      M.Case (dm, [
                        (tagAtom,
                         let1 (Ty.int, M.Decon (tagAtom, termTy, dm), fn mid =>
                           let1 (Ty.tuple [Ty.bool, termTy], appG (#fGetAttr rt, [v, mid]), fn res =>
                             let1 (Ty.bool, M.Select (0, res), fn ok =>
                               M.If (ok, let1 (termTy, M.Select (1, res), fn av => kTerm av), failJ ())))))
                      ], SOME (throwMsg "type_error(atom, get_attr)")))
                | ("del_attr", [v, m]) =>
                    emitDeref (rt, m, fn dm =>
                      M.Case (dm, [
                        (tagAtom,
                         let1 (Ty.int, M.Decon (tagAtom, termTy, dm), fn mid =>
                           letU (appG (#fDelAttr rt, [v, mid]), kNone ())))
                      ], SOME (throwMsg "type_error(atom, del_attr)")))
                | ("is", [lhs, rhs]) =>
                    let1 (termTy, appG (#fEvalArith rt, [rhs]), fn valT =>
                      let1 (Ty.int, appG (#fUnify rt, [lhs, valT]), fn ures =>
                        M.Case (ures, [
                          (0, kNone ()),
                          (1, failJ ())
                        ], SOME (throwOccurs ()))))
                | ("arith_eq", [a, b]) => emitStandaloneCmpWith (a, b, "imm_eq", "poly_eq", "real_eq", false, kNone)
                | ("arith_neq", [a, b]) => emitStandaloneCmpWith (a, b, "imm_eq", "poly_eq", "real_eq", true, kNone)
                | ("arith_lt", [a, b]) => emitStandaloneCmpWith (a, b, "int_lt", "intinf_lt", "real_lt", false, kNone)
                | ("arith_le", [a, b]) => emitStandaloneCmpWith (a, b, "int_le", "intinf_le", "real_le", false, kNone)
                | ("arith_gt", [a, b]) => emitStandaloneCmpWith (a, b, "int_gt", "intinf_gt", "real_gt", false, kNone)
                | ("arith_ge", [a, b]) => emitStandaloneCmpWith (a, b, "int_ge", "intinf_ge", "real_ge", false, kNone)
                | ("write", [a]) => letU (appG (#fPrintTerm rt, [a]), kNone ())
                | ("print_term", [a]) => letU (appG (#fPrintTerm rt, [a]), kNone ())
                | ("print_string", [a]) =>
                    emitDeref (rt, a, fn da =>
                      mkJoin0 ([], kNone, fn jOk =>
                        M.Case (da, [
                          (tagString,
                           let1 (Ty.string, M.Decon (tagString, termTy, da), fn s =>
                             letU (prim1 ("print", Ty.string, Ty.unit, s), M.Jump (jOk, [])))),
                          (tagAtom,
                           let1 (Ty.int, M.Decon (tagAtom, termTy, da), fn aid =>
                             let1 (Ty.string, appG (#fAtomName rt, [aid]), fn s =>
                               letU (prim1 ("print", Ty.string, Ty.unit, s), M.Jump (jOk, [])))))
                        ], SOME (letU (appG (#fPrintTerm rt, [da]), M.Jump (jOk, []))))))
                | ("nl", []) => letU (prim1 ("print", Ty.string, Ty.unit, cStr "\n"), kNone ())
                | _ => raise LowerError ("unknown WAM builtin \"" ^ name ^ "\"/" ^ Int.toString nargs)

          and emitStandaloneCmpWith (a : M.atom, b : M.atom, fixPrim : string, infPrim : string,
                                     realPrim : string, invert : bool, kNone : unit -> M.exp) : M.exp =
            let1 (termTy, appG (#fEvalArith rt, [a]), fn va =>
              let1 (termTy, appG (#fEvalArith rt, [b]), fn vb =>
                mkJoin1 ([Ty.bool], fn c =>
                  if invert then M.If (c, failJ (), kNone ())
                  else M.If (c, kNone (), failJ ()),
                fn jCmp =>
                  M.Case (va, [
                    (tagFix, let1 (Ty.int, M.Decon (tagFix, termTy, va), fn xa =>
                      M.Case (vb, [
                        (tagFix, let1 (Ty.int, M.Decon (tagFix, termTy, vb), fn xb =>
                          let1 (Ty.bool, prim2 (fixPrim, Ty.int, Ty.int, Ty.bool, xa, xb), fn c => M.Jump (jCmp, [c])))),
                        (tagInt, let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xa), fn za =>
                          let1 (intinfTy, M.Decon (tagInt, termTy, vb), fn zb =>
                            let1 (Ty.bool, prim2 (infPrim, intinfTy, intinfTy, Ty.bool, za, zb), fn c => M.Jump (jCmp, [c]))))),
                        (tagFloat, let1 (realTy, M.Decon (tagFloat, termTy, vb), fn rb =>
                          let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, xa), fn ra =>
                            let1 (Ty.bool, prim2 (realPrim, realTy, realTy, Ty.bool, ra, rb), fn c => M.Jump (jCmp, [c])))))
                      ], SOME (failJ ())))),
                    (tagInt, let1 (intinfTy, M.Decon (tagInt, termTy, va), fn za =>
                      M.Case (vb, [
                        (tagFix, let1 (Ty.int, M.Decon (tagFix, termTy, vb), fn xb =>
                          let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, xb), fn zb =>
                            let1 (Ty.bool, prim2 (infPrim, intinfTy, intinfTy, Ty.bool, za, zb), fn c => M.Jump (jCmp, [c]))))),
                        (tagInt, let1 (intinfTy, M.Decon (tagInt, termTy, vb), fn zb =>
                          let1 (Ty.bool, prim2 (infPrim, intinfTy, intinfTy, Ty.bool, za, zb), fn c => M.Jump (jCmp, [c])))),
                        (tagFloat, let1 (realTy, M.Decon (tagFloat, termTy, vb), fn rb =>
                          let1 (Ty.int, prim1 ("intinf_to_int", intinfTy, Ty.int, za), fn zia =>
                            let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, zia), fn ra =>
                              let1 (Ty.bool, prim2 (realPrim, realTy, realTy, Ty.bool, ra, rb), fn c => M.Jump (jCmp, [c]))))))
                      ], SOME (failJ ())))),
                    (tagFloat, let1 (realTy, M.Decon (tagFloat, termTy, va), fn ra =>
                      M.Case (vb, [
                        (tagFloat, let1 (realTy, M.Decon (tagFloat, termTy, vb), fn rb =>
                          let1 (Ty.bool, prim2 (realPrim, realTy, realTy, Ty.bool, ra, rb), fn c => M.Jump (jCmp, [c])))),
                        (tagFix, let1 (Ty.int, M.Decon (tagFix, termTy, vb), fn xb =>
                          let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, xb), fn rb =>
                            let1 (Ty.bool, prim2 (realPrim, realTy, realTy, Ty.bool, ra, rb), fn c => M.Jump (jCmp, [c]))))),
                        (tagInt, let1 (intinfTy, M.Decon (tagInt, termTy, vb), fn zb =>
                          let1 (Ty.int, prim1 ("intinf_to_int", intinfTy, Ty.int, zb), fn zib =>
                            let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, zib), fn rb =>
                              let1 (Ty.bool, prim2 (realPrim, realTy, realTy, Ty.bool, ra, rb), fn c => M.Jump (jCmp, [c]))))))
                      ], SOME (failJ ()))))
                  ], SOME (failJ ())))))

          fun dispatchSlow () = dispatchSlowWith (okNone, okTerm)

          fun unifyAtom (a, b, kOk, kFail) =
            let1 (Ty.int, appG (#fUnify rt, [a, b]), fn ures =>
              M.Case (ures, [
                (0, kOk ()),
                (1, kFail ())
              ], SOME (throwOccurs ())))

          fun arithCmpInline (a, b, fixPrim : string, realPrim : string, invert : bool) : M.exp =
            mkJoin0 ([], okNone, fn jOk =>
              mkJoin0 ([], fn () => dispatchSlowWith (fn () => M.Jump (jOk, []), fn _ => M.Jump (jOk, [])), fn jSlow =>
                mkJoin1 ([Ty.bool], fn c =>
                  if invert then M.If (c, failJ (), M.Jump (jOk, []))
                  else M.If (c, M.Jump (jOk, []), failJ ()),
                fn jCmp =>
                  emitDeref (rt, a, fn da =>
                    emitDeref (rt, b, fn db =>
                      M.Case (da, [
                        (tagFix,
                         let1 (Ty.int, M.Decon (tagFix, termTy, da), fn xa =>
                           M.Case (db, [
                             (tagFix,
                              let1 (Ty.int, M.Decon (tagFix, termTy, db), fn xb =>
                                let1 (Ty.bool, prim2 (fixPrim, Ty.int, Ty.int, Ty.bool, xa, xb), fn c => M.Jump (jCmp, [c]))))
                           ], SOME (M.Jump (jSlow, []))))),
                        (tagFloat,
                         let1 (realTy, M.Decon (tagFloat, termTy, da), fn ra =>
                           M.Case (db, [
                             (tagFloat,
                              let1 (realTy, M.Decon (tagFloat, termTy, db), fn rb =>
                                let1 (realTy, prim2 ("real_sub", realTy, realTy, realTy, ra, ra), fn da0 =>
                                  let1 (Ty.bool, prim2 ("real_eq", realTy, realTy, Ty.bool, da0, M.Const (Literal.CReal "0.0", realTy)), fn fa =>
                                    M.If (fa,
                                      let1 (realTy, prim2 ("real_sub", realTy, realTy, realTy, rb, rb), fn db0 =>
                                        let1 (Ty.bool, prim2 ("real_eq", realTy, realTy, Ty.bool, db0, M.Const (Literal.CReal "0.0", realTy)), fn fb =>
                                          M.If (fb,
                                            let1 (Ty.bool, prim2 (realPrim, realTy, realTy, Ty.bool, ra, rb), fn c => M.Jump (jCmp, [c])),
                                            M.Jump (jSlow, [])))),
                                      M.Jump (jSlow, []))))))
                           ], SOME (M.Jump (jSlow, [])))))
                      ], SOME (M.Jump (jSlow, []))))))))

          fun functorAtomOf (fid : M.atom, k : M.atom -> M.exp) : M.exp =
            case #plSupport cx of
              SOME ps => let1 (Ty.int, appG (#rtFunctorAtom ps, [fid]), k)
            | NONE => let1 (Ty.int, prim2 ("vector_sub", vectorTy Ty.int, Ty.int, Ty.int, aGlob (#gFunctorAtoms rt), fid), k)
        in
          case resolveSupportBinding (cx, name, nargs) of
            SOME (sym, conv, packTuple) =>
              let
                val resTy =
                  case conv of
                    ConvTermToTerm => termTy
                  | ConvUnitToTerm => termTy
                  | ConvTermToBool => Ty.bool
                  | ConvTermToUnit => Ty.unit
                  | ConvUnitToUnit => Ty.unit
                val (paramTys, emitCallArgs) =
                  case conv of
                    ConvUnitToTerm => ([Ty.unit], fn k => k [M.Unit])
                  | ConvUnitToUnit => ([Ty.unit], fn k => k [M.Unit])
                  | _ =>
                      if nargs = 0 then ([Ty.unit], fn k => k [M.Unit])
                      else if packTuple then
                        let val tupTy = Ty.tuple (List.tabulate (nargs, fn _ => termTy))
                        in ([tupTy], fn k => let1 (tupTy, M.Tuple args, fn tup => k [tup])) end
                      else
                        (List.tabulate (nargs, fn _ => termTy), fn k => k args)
                val impStamp = registerImport (#imports cx, #key sym, paramTys, resTy, true)
              in
                emitCallArgs (fn callArgs =>
                  let1 (resTy, appG (impStamp, callArgs), fn res =>
                    case conv of
                      ConvTermToTerm => okTerm res
                    | ConvUnitToTerm => okTerm res
                    | ConvTermToBool => M.If (res, okTerm (aGlob (#gTrueAtom rt)), failJ ())
                    | ConvTermToUnit => okNone ()
                    | ConvUnitToUnit => okNone ()))
              end
          | NONE =>
              case (name, args) of
                ("unify", [a, b]) =>
                  unifyAtom (a, b, okNone, failJ)
              | ("unify_with_occurs_check", [a, b]) =>
                  let1 (Ty.int, appG (#fUnifyOccurs rt, [a, b]), fn r =>
                    M.Case (r, [
                      (0, okNone ()),
                      (1, failJ ())
                    ], SOME (throwOccurs ())))
              | ("not_unify", [a, b]) =>
                  let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                    let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                      let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                        let1 (Ty.int, appG (#fUnify rt, [a, b]), fn r =>
                          letU (appG (#fTrailUndo rt, [mark]),
                            letU (appG (#fSolverRestore rt, [smark]),
                              letU (appG (#fClearWakeups rt, [M.Unit]),
                                M.Case (r, [
                                  (0, failJ ()),
                                  (1, okNone ())
                                ], SOME (throwOccurs ())))))))))
              | ("term_eq", [a, b]) =>
                  let1 (Ty.bool, appG (#fTermEq rt, [a, b]), fn ok =>
                    M.If (ok, okTerm (aGlob (#gTrueAtom rt)), failJ ()))
              | ("term_neq", [a, b]) =>
                  let1 (Ty.bool, appG (#fTermEq rt, [a, b]), fn ok =>
                    M.If (ok, failJ (), okTerm (aGlob (#gTrueAtom rt))))
              | ("term_lt", [a, b]) =>
                  let1 (Ty.int, appG (#fTermCompare rt, [a, b]), fn c =>
                    let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, c, cInt 0), fn ok =>
                      M.If (ok, okTerm (aGlob (#gTrueAtom rt)), failJ ())))
              | ("term_le", [a, b]) =>
                  let1 (Ty.int, appG (#fTermCompare rt, [a, b]), fn c =>
                    let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, c, cInt 0), fn ok =>
                      M.If (ok, okTerm (aGlob (#gTrueAtom rt)), failJ ())))
              | ("term_gt", [a, b]) =>
                  let1 (Ty.int, appG (#fTermCompare rt, [a, b]), fn c =>
                    let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, c, cInt 0), fn ok =>
                      M.If (ok, okTerm (aGlob (#gTrueAtom rt)), failJ ())))
              | ("term_ge", [a, b]) =>
                  let1 (Ty.int, appG (#fTermCompare rt, [a, b]), fn c =>
                    let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, c, cInt 0), fn ok =>
                      M.If (ok, okTerm (aGlob (#gTrueAtom rt)), failJ ())))
              | ("var", [a]) =>
                  emitDeref (rt, a, fn d =>
                    M.Case (d, [(tagVar, okTerm (aGlob (#gTrueAtom rt)))], SOME (failJ ())))
              | ("nonvar", [a]) =>
                  emitDeref (rt, a, fn d =>
                    M.Case (d, [(tagVar, failJ ())], SOME (okTerm (aGlob (#gTrueAtom rt)))))
              | ("atom", [a]) =>
                  emitDeref (rt, a, fn d =>
                    M.Case (d, [(tagAtom, okTerm (aGlob (#gTrueAtom rt)))], SOME (failJ ())))
              | ("integer", [a]) =>
                  emitDeref (rt, a, fn d =>
                    mkJoin0 ([], fn () => okTerm (aGlob (#gTrueAtom rt)), fn jOk =>
                      M.Case (d, [
                        (tagFix, M.Jump (jOk, [])),
                        (tagInt, M.Jump (jOk, []))
                      ], SOME (failJ ()))))
              | ("float", [a]) =>
                  emitDeref (rt, a, fn d =>
                    M.Case (d, [(tagFloat, okTerm (aGlob (#gTrueAtom rt)))], SOME (failJ ())))
              | ("number", [a]) =>
                  emitDeref (rt, a, fn d =>
                    mkJoin0 ([], fn () => okTerm (aGlob (#gTrueAtom rt)), fn jOk =>
                      M.Case (d, [
                        (tagFix, M.Jump (jOk, [])),
                        (tagInt, M.Jump (jOk, [])),
                        (tagFloat, M.Jump (jOk, [])),
                        (tagRat, M.Jump (jOk, []))
                      ], SOME (failJ ()))))
              | ("atomic", [a]) =>
                  emitDeref (rt, a, fn d =>
                    mkJoin0 ([], fn () => okTerm (aGlob (#gTrueAtom rt)), fn jOk =>
                      M.Case (d, [
                        (tagAtom, M.Jump (jOk, [])),
                        (tagFix, M.Jump (jOk, [])),
                        (tagInt, M.Jump (jOk, [])),
                        (tagFloat, M.Jump (jOk, [])),
                        (tagRat, M.Jump (jOk, [])),
                        (tagString, M.Jump (jOk, [])),
                        (tagBlob, M.Jump (jOk, []))
                      ], SOME (failJ ()))))
              | ("compound", [a]) =>
                  emitDeref (rt, a, fn d =>
                    mkJoin0 ([], fn () => okTerm (aGlob (#gTrueAtom rt)), fn jOk =>
                      M.Case (d, [
                        (tagList, M.Jump (jOk, [])),
                        (tagStr, M.Jump (jOk, [])),
                        (tagStr1, M.Jump (jOk, [])),
                        (tagStr2, M.Jump (jOk, [])),
                        (tagStr3, M.Jump (jOk, []))
                      ], SOME (failJ ()))))
              | ("ground", [a]) =>
                  let1 (Ty.bool, appG (#fGround rt, [a]), fn ok =>
                    M.If (ok, okTerm (aGlob (#gTrueAtom rt)), failJ ()))
              | ("acyclic_term", [a]) =>
                  let1 (Ty.bool, appG (#fAcyclic rt, [a]), fn ok =>
                    M.If (ok, okTerm (aGlob (#gTrueAtom rt)), failJ ()))
              | ("is", [lhs, rhs]) =>
                  mkJoin0 ([], okNone, fn jOk =>
                    mkJoin0 ([], fn () => dispatchSlowWith (fn () => M.Jump (jOk, []), fn _ => M.Jump (jOk, [])), fn jSlow =>
                      mkJoin1 ([termTy], fn valT => unifyAtom (lhs, valT, fn () => M.Jump (jOk, []), failJ), fn jUni =>
                        emitDeref (rt, rhs, fn dr =>
                          M.Case (dr, [
                            (tagFix, M.Jump (jUni, [dr])),
                            (tagInt, M.Jump (jUni, [dr])),
                            (tagFloat,
                             let1 (realTy, M.Decon (tagFloat, termTy, dr), fn rf =>
                               let1 (realTy, prim2 ("real_sub", realTy, realTy, realTy, rf, rf), fn d0 =>
                                 let1 (Ty.bool, prim2 ("real_eq", realTy, realTy, Ty.bool, d0, M.Const (Literal.CReal "0.0", realTy)), fn okF =>
                                   M.If (okF, M.Jump (jUni, [dr]), M.Jump (jSlow, []))))))
                          ], SOME (M.Jump (jSlow, [])))))))
              | ("arith_eq", [a, b]) => arithCmpInline (a, b, "imm_eq", "real_eq", false)
              | ("arith_neq", [a, b]) => arithCmpInline (a, b, "imm_eq", "real_eq", true)
              | ("arith_lt", [a, b]) => arithCmpInline (a, b, "int_lt", "real_lt", false)
              | ("arith_le", [a, b]) => arithCmpInline (a, b, "int_le", "real_le", false)
              | ("arith_gt", [a, b]) => arithCmpInline (a, b, "int_gt", "real_gt", false)
              | ("arith_ge", [a, b]) => arithCmpInline (a, b, "int_ge", "real_ge", false)
              | ("arg", [nT, termT, argT]) =>
                  mkJoin0 ([], okNone, fn jOkDone =>
                    mkJoin0 ([], fn () => dispatchSlowWith (fn () => M.Jump (jOkDone, []), fn _ => M.Jump (jOkDone, [])), fn jSlow =>
                      emitDeref (rt, nT, fn dn =>
                        M.Case (dn, [
                          (tagFix,
                           let1 (Ty.int, M.Decon (tagFix, termTy, dn), fn n =>
                             let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, n, cInt 1), fn pos =>
                               M.If (pos,
                                 emitDeref (rt, termT, fn dt =>
                                   mkJoin1 ([termTy], fn elem => unifyAtom (argT, elem, fn () => M.Jump (jOkDone, []), failJ), fn jOk =>
                                     M.Case (dt, [
                                       (tagList,
                                        decon2 (tagList, termTy, [termTy, termTy], dt, fn (h, tl) =>
                                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, cInt 1), fn i1 =>
                                            M.If (i1, M.Jump (jOk, [h]),
                                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, cInt 2), fn i2 =>
                                                M.If (i2, M.Jump (jOk, [tl]), failJ ())))))),
                                       (tagStr1,
                                        decon2 (tagStr1, termTy, [Ty.int, termTy], dt, fn (_, a1) =>
                                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, cInt 1), fn i1 =>
                                            M.If (i1, M.Jump (jOk, [a1]), failJ ())))),
                                       (tagStr2,
                                        decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], dt, fn (_, a1, a2) =>
                                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, cInt 1), fn i1 =>
                                            M.If (i1, M.Jump (jOk, [a1]),
                                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, cInt 2), fn i2 =>
                                                M.If (i2, M.Jump (jOk, [a2]), failJ ())))))),
                                       (tagStr3,
                                        decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], dt, fn (_, a1, a2, a3) =>
                                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, cInt 1), fn i1 =>
                                            M.If (i1, M.Jump (jOk, [a1]),
                                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, cInt 2), fn i2 =>
                                                M.If (i2, M.Jump (jOk, [a2]),
                                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, cInt 3), fn i3 =>
                                                    M.If (i3, M.Jump (jOk, [a3]), failJ ())))))))),
                                       (tagStr,
                                        decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], dt, fn (_, vec) =>
                                          let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn len =>
                                            let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, n, len), fn inB =>
                                              M.If (inB,
                                                let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, n, cInt 1), fn idx =>
                                                  let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, idx), fn elem =>
                                                    M.Jump (jOk, [elem]))),
                                                failJ ())))))
                                     ], SOME (M.Jump (jSlow, []))))),
                                 M.Jump (jSlow, []))))),
                          (tagVar, M.Jump (jSlow, []))
                        ], SOME (M.Jump (jSlow, []))))))
              | ("functor", [t, nm, ar]) =>
                  mkJoin0 ([], okNone, fn jOkDone =>
                    mkJoin0 ([], fn () => dispatchSlowWith (fn () => M.Jump (jOkDone, []), fn _ => M.Jump (jOkDone, [])), fn jSlow =>
                      emitDeref (rt, t, fn dt =>
                        mkJoin2 ([termTy, Ty.int], fn (nmRes, arRes) =>
                          let1 (termTy, M.Con (tagFix, termTy, arRes), fn arTerm =>
                            unifyAtom (nm, nmRes, fn () => unifyAtom (ar, arTerm, fn () => M.Jump (jOkDone, []), failJ), failJ)),
                        fn jPair =>
                          let
                            fun byFid (fid, arAtom) =
                              functorAtomOf (fid, fn aid =>
                                let1 (termTy, M.Con (tagAtom, termTy, aid), fn aT =>
                                  M.Jump (jPair, [aT, arAtom])))
                            val listArm =
                              case #consFid rt of
                                NONE => []
                              | SOME cfid =>
                                  [(tagList,
                                    lookupFunctorId (rt, cfid, fn cfidA =>
                                      byFid (cfidA, cInt 2)))]
                          in
                            M.Case (dt,
                              [(tagAtom, M.Jump (jPair, [dt, cInt 0])),
                               (tagFix, M.Jump (jPair, [dt, cInt 0])),
                               (tagInt, M.Jump (jPair, [dt, cInt 0])),
                               (tagFloat, M.Jump (jPair, [dt, cInt 0])),
                               (tagString, M.Jump (jPair, [dt, cInt 0])),
                               (tagStr1, decon2 (tagStr1, termTy, [Ty.int, termTy], dt, fn (fid, _) => byFid (fid, cInt 1))),
                               (tagStr2, decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], dt, fn (fid, _, _) => byFid (fid, cInt 2))),
                               (tagStr3, decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], dt, fn (fid, _, _, _) => byFid (fid, cInt 3))),
                               (tagStr, decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], dt, fn (fid, vec) =>
                                 let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn len =>
                                   byFid (fid, len))))] @ listArm,
                              SOME (M.Jump (jSlow, [])))
                          end))))
              | ("int_add", [a, b]) => binInt (a, b, SOME "int_add", "intinf_add", SOME (B.addSafeMin (), B.addSafeMax ()))
              | ("int_sub", [a, b]) => binInt (a, b, SOME "int_sub", "intinf_sub", SOME (B.addSafeMin (), B.addSafeMax ()))
              | ("int_mul", [a, b]) => binInt (a, b, SOME "int_mul", "intinf_mul", SOME (B.mulSafeMin (), B.mulSafeMax ()))
              | ("int_div", [a, b]) => binIntDiv (a, b, "int_div", "intinf_div")
              | ("int_mod", [a, b]) => binIntDiv (a, b, "int_mod", "intinf_mod")
              | ("int_quot", [a, b]) => binIntDiv (a, b, "int_quot", "intinf_quot")
              | ("int_rem", [a, b]) => binIntDiv (a, b, "int_rem", "intinf_rem")
              | ("int_neg", [a]) =>
                  emitDeref (rt, a, fn da =>
                    mkJoin1 ([termTy], okTerm, fn jRes =>
                      M.Case (da, [
                        (tagFix,
                         let1 (Ty.int, M.Decon (tagFix, termTy, da), fn x =>
                           let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x, B.cIntInf (B.fixMin ())), fn isMin =>
                             M.If (isMin,
                               let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, x), fn z =>
                                 let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, z), fn zr =>
                                   retCanonInt (zr, fn tr => M.Jump (jRes, [tr])))),
                               let1 (Ty.int, prim1 ("int_neg", Ty.int, Ty.int, x), fn xr =>
                                 let1 (termTy, M.Con (tagFix, termTy, xr), fn tr => M.Jump (jRes, [tr]))))))),
                        (tagInt,
                         let1 (intinfTy, M.Decon (tagInt, termTy, da), fn z =>
                           let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, z), fn zr =>
                             retCanonInt (zr, fn tr => M.Jump (jRes, [tr])))))
                      ], SOME (throwMsg "type_error(integer, int_neg)"))))
              | ("int_abs", [a]) =>
                  emitDeref (rt, a, fn da =>
                    mkJoin1 ([termTy], okTerm, fn jRes =>
                      M.Case (da, [
                        (tagFix,
                         let1 (Ty.int, M.Decon (tagFix, termTy, da), fn x =>
                           let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, x, cInt 0), fn neg =>
                             M.If (neg,
                               let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x, B.cIntInf (B.fixMin ())), fn isMin =>
                                 M.If (isMin,
                                   let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, x), fn z =>
                                     let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, z), fn zr =>
                                       retCanonInt (zr, fn tr => M.Jump (jRes, [tr])))),
                                   let1 (Ty.int, prim1 ("int_neg", Ty.int, Ty.int, x), fn xr =>
                                     let1 (termTy, M.Con (tagFix, termTy, xr), fn tr => M.Jump (jRes, [tr]))))),
                               M.Jump (jRes, [da]))))),
                        (tagInt,
                         let1 (intinfTy, M.Decon (tagInt, termTy, da), fn z =>
                           emitIntInf (IntInf.fromInt 0, fn z0 =>
                             let1 (Ty.bool, prim2 ("intinf_lt", intinfTy, intinfTy, Ty.bool, z, z0), fn neg =>
                               M.If (neg,
                                 let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, z), fn zr =>
                                   retCanonInt (zr, fn tr => M.Jump (jRes, [tr]))),
                                 M.Jump (jRes, [da]))))))
                      ], SOME (throwMsg "type_error(integer, int_abs)"))))
              | ("int_eq", [a, b]) => cmpInt (a, b, "imm_eq", "poly_eq", false)
              | ("int_neq", [a, b]) => cmpInt (a, b, "imm_eq", "poly_eq", true)
              | ("int_lt", [a, b]) => cmpInt (a, b, "int_lt", "intinf_lt", false)
              | ("int_le", [a, b]) => cmpInt (a, b, "int_le", "intinf_le", false)
              | ("int_gt", [a, b]) => cmpInt (a, b, "int_gt", "intinf_gt", false)
              | ("int_ge", [a, b]) => cmpInt (a, b, "int_ge", "intinf_ge", false)
              | ("copy_term", [a]) =>
                  let1 (termTy, appG (#fCopyTerm rt, [a]), fn c => okTerm c)
              | _ => dispatchSlow ()
        end)
    end

  (* ---- Shared instruction helpers (Get/Put/Switch) used by both CPS and Direct lowering ---- *)

  fun regGet (env : M.atom IntMap.map, rt : rt, r : int) : M.atom =
    case IntMap.find (env, r) of
      SOME a => a
    | NONE => aGlob (#gNilAtom rt)

  fun regSet (env : M.atom IntMap.map, r : int, a : M.atom) : M.atom IntMap.map =
    IntMap.insert (env, r, a)

  (* Emit head/term GetList (two-stream read/write, with 1-step peeled deref) *)
  fun emitGetList (rt : rt, src : M.atom, onOk : M.atom * M.atom -> M.exp, onFail : unit -> M.exp) : M.exp =
    let
      val termTy = #termTy (#tt rt)
      val bindRefTy = Ty.refTy (#bindingTy (#tt rt))
    in
      emitDeref (rt, src, fn d =>
        mkJoin2 ([termTy, termTy], fn (h, tl) => onOk (h, tl), fn jOk =>
          let
            fun mkExtraArms cfidA =
              [(tagStr2,
                decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], d, fn (fid', h, tl) =>
                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', cfidA), fn eq =>
                    M.If (eq, M.Jump (jOk, [h, tl]), onFail ())))),
               (tagStr,
                decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], d, fn (fid', vec) =>
                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', cfidA), fn eq =>
                    M.If (eq,
                      let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn len =>
                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, len, cInt 2), fn l2 =>
                          M.If (l2,
                            let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt 0), fn h =>
                              let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt 1), fn tl =>
                                M.Jump (jOk, [h, tl]))),
                            onFail ()))),
                      onFail ()))))]
            fun wrapWithArms extra =
              M.Case (d,
                (tagList, decon2 (tagList, termTy, [termTy, termTy], d, fn (h, tl) => M.Jump (jOk, [h, tl])))
                :: (tagVar,
                    let1 (bindRefTy, M.Decon (tagVar, termTy, d), fn cell =>
                      let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn vh =>
                        let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn vt =>
                          mkConN (tagList, termTy, [termTy, termTy], [vh, vt], fn cellVal =>
                            letU (appG (#fBind rt, [cell, cellVal]), M.Jump (jOk, [vh, vt])))))))
                :: extra,
                SOME (onFail ()))
          in
            case #consFid rt of
              NONE => wrapWithArms []
            | SOME cfid => lookupFunctorId (rt, cfid, fn cfidA => wrapWithArms (mkExtraArms cfidA))
          end))
    end

  (* Emit PutStr using flat Str1/Str2/Str3 (D20) or List for `.`/2 or Str for 0 / >=4 *)
  fun emitPutStr (rt : rt, fid : int, argAtoms : M.atom list, k : M.atom -> M.exp) : M.exp =
    let
      val termTy = #termTy (#tt rt)
    in
      case argAtoms of
        [a1] => lookupFunctorId (rt, fid, fn fidA => mkConN (tagStr1, termTy, [Ty.int, termTy], [fidA, a1], k))
      | [a1, a2] =>
          if #consFid rt = SOME fid then
            mkConN (tagList, termTy, [termTy, termTy], [a1, a2], k)
          else
            lookupFunctorId (rt, fid, fn fidA => mkConN (tagStr2, termTy, [Ty.int, termTy, termTy], [fidA, a1, a2], k))
      | [a1, a2, a3] =>
          lookupFunctorId (rt, fid, fn fidA => mkConN (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], [fidA, a1, a2, a3], k))
      | [] =>
          lookupFunctorId (rt, fid, fn fidA => mkConN (tagStr, termTy, [Ty.int, vectorTy termTy], [fidA, aGlob (#gEmptyTermVec rt)], k))
      | _ =>
          lookupFunctorId (rt, fid, fn fidA =>
            emitVector (termTy, aGlob (#gNilAtom rt), argAtoms, fn vec =>
              mkConN (tagStr, termTy, [Ty.int, vectorTy termTy], [fidA, vec], k)))
    end

  (* Emit GetStr two-stream read/write using flat Str1/Str2/Str3 (D20) *)
  fun emitGetStr (rt : rt, fid : int, arity : int, src : M.atom,
                  onOk : M.atom list -> M.exp, onFail : unit -> M.exp) : M.exp =
    let
      val termTy = #termTy (#tt rt)
      val bindRefTy = Ty.refTy (#bindingTy (#tt rt))
      fun allocFreshN (0, acc, k) = k (List.rev acc)
        | allocFreshN (n, acc, k) =
            let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn v => allocFreshN (n - 1, v :: acc, k))
      fun extractVecN (vec, i, acc, k) =
        if i >= arity then k (List.rev acc)
        else
          let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt i), fn e =>
            extractVecN (vec, i + 1, e :: acc, k))
    in
      emitDeref (rt, src, fn d =>
        mkJoin (List.tabulate (arity, fn _ => termTy), onOk, fn jOk =>
          lookupFunctorId (rt, fid, fn fidA =>
            let
              val writeArm =
                (tagVar,
                 let1 (bindRefTy, M.Decon (tagVar, termTy, d), fn cell =>
                   allocFreshN (arity, [], fn vs =>
                     emitPutStr (rt, fid, vs, fn built =>
                       letU (appG (#fBind rt, [cell, built]), M.Jump (jOk, vs))))))
              val strVecArm =
                (tagStr,
                 decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], d, fn (fid', vec) =>
                   let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', fidA), fn ef =>
                     M.If (ef,
                       let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn len =>
                         let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, len, cInt arity), fn el =>
                           M.If (el, extractVecN (vec, 0, [], fn vs => M.Jump (jOk, vs)), onFail ()))),
                       onFail ()))))
              val readArms =
                case arity of
                  1 =>
                    [(tagStr1,
                      decon2 (tagStr1, termTy, [Ty.int, termTy], d, fn (fid', a1) =>
                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', fidA), fn ef =>
                          M.If (ef, M.Jump (jOk, [a1]), onFail ())))),
                     strVecArm]
                | 2 =>
                    let
                      val base2 =
                        [(tagStr2,
                          decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], d, fn (fid', a1, a2) =>
                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', fidA), fn ef =>
                              M.If (ef, M.Jump (jOk, [a1, a2]), onFail ())))),
                         strVecArm]
                    in
                      if #consFid rt = SOME fid then
                        (tagList, decon2 (tagList, termTy, [termTy, termTy], d, fn (h, tl) => M.Jump (jOk, [h, tl]))) :: base2
                      else base2
                    end
                | 3 =>
                    [(tagStr3,
                      decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], d, fn (fid', a1, a2, a3) =>
                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', fidA), fn ef =>
                          M.If (ef, M.Jump (jOk, [a1, a2, a3]), onFail ())))),
                     strVecArm]
                | _ => [strVecArm]
            in
              M.Case (d, readArms @ [writeArm], SOME (onFail ()))
            end)))
    end

  (* Emit PutDict with compile-time sorting (standalone) or runtime sorting (remap) *)
  fun emitPutDict (rt : rt, tagAtom : M.atom, kvs : (int * M.atom) list, k : M.atom -> M.exp) : M.exp =
    let
      val termTy = #termTy (#tt rt)
      val kvTy = Ty.tuple [Ty.int, termTy]
      val kvVecTy = vectorTy kvTy
      val n = List.length kvs
      fun buildPairs ([], acc) =
            let1 (kvTy, M.Tuple [cInt 0, aGlob (#gNilAtom rt)], fn dk =>
              emitVector (kvTy, dk, List.rev acc, fn vec =>
                let1 (Ty.refTy kvVecTy, prim1 ("ref_new", kvVecTy, Ty.refTy kvVecTy, vec), fn vecRef =>
                  mkConN (tagDict, termTy, [termTy, Ty.refTy kvVecTy], [tagAtom, vecRef], k))))
        | buildPairs ((keyId, vAtom) :: rest, acc) =
            let1 (kvTy, M.Tuple [cInt keyId, vAtom], fn p => buildPairs (rest, p :: acc))
      fun buildRemapped () =
        let1 (kvTy, M.Tuple [cInt 0, aGlob (#gNilAtom rt)], fn dk =>
          let1 (arrayTy kvTy, prim2 ("array_new", Ty.int, kvTy, arrayTy kvTy, cInt n, dk), fn arr =>
            let
              fun fill (_, []) =
                    let
                      val sortBody =
                        if n <= 1 then
                          let1 (kvVecTy, prim1 ("array_to_vector", arrayTy kvTy, kvVecTy, arr), fn vec =>
                            let1 (Ty.refTy kvVecTy, prim1 ("ref_new", kvVecTy, Ty.refTy kvVecTy, vec), fn vecRef =>
                              mkConN (tagDict, termTy, [termTy, Ty.refTy kvVecTy], [tagAtom, vecRef], k)))
                        else
                          let
                            val outerFn = fresh ()
                            val innerFn = fresh ()
                            val iV = fresh ()
                            val jV = fresh ()
                            val kpV = fresh ()
                            val kkV = fresh ()
                            val innerDef : M.fundef = {
                              name = innerFn, label = NONE, place = NONE, tyvars = [],
                              params = [(jV, Ty.int), (kpV, kvTy), (kkV, Ty.int)],
                              result = Ty.unit,
                              body =
                                let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, aVar jV, cInt 0), fn done =>
                                  M.If (done,
                                    let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar jV, cInt 1), fn j1 =>
                                      M.Return (prim3 ("array_update", arrayTy kvTy, Ty.int, kvTy, Ty.unit, arr, j1, aVar kpV))),
                                    let1 (kvTy, prim2 ("array_sub", arrayTy kvTy, Ty.int, kvTy, arr, aVar jV), fn curP =>
                                      let1 (Ty.int, M.Select (0, curP), fn curK =>
                                        let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, curK, aVar kkV), fn swap =>
                                          M.If (swap,
                                            let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar jV, cInt 1), fn j1 =>
                                              letU (prim3 ("array_update", arrayTy kvTy, Ty.int, kvTy, Ty.unit, arr, j1, curP),
                                                let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, aVar jV, cInt 1), fn jPrev =>
                                                  M.Return (M.App (aVar innerFn, [jPrev, aVar kpV, aVar kkV]))))),
                                            let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar jV, cInt 1), fn j1 =>
                                              M.Return (prim3 ("array_update", arrayTy kvTy, Ty.int, kvTy, Ty.unit, arr, j1, aVar kpV)))))))))
                            }
                            val outerDef : M.fundef = {
                              name = outerFn, label = NONE, place = NONE, tyvars = [], params = [(iV, Ty.int)], result = Ty.unit,
                              body =
                                let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iV, cInt n), fn done =>
                                  M.If (done, M.Return (M.Atom M.Unit),
                                    let1 (kvTy, prim2 ("array_sub", arrayTy kvTy, Ty.int, kvTy, arr, aVar iV), fn kp =>
                                      let1 (Ty.int, M.Select (0, kp), fn kk =>
                                        let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, aVar iV, cInt 1), fn j0 =>
                                          letU (M.App (aVar innerFn, [j0, kp, kk]),
                                            let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iV, cInt 1), fn i1 =>
                                              M.Return (M.App (aVar outerFn, [i1])))))))))
                            }
                          in
                            M.Fun ([innerDef, outerDef],
                              letU (M.App (aVar outerFn, [cInt 1]),
                                let1 (kvVecTy, prim1 ("array_to_vector", arrayTy kvTy, kvVecTy, arr), fn vec =>
                                  let1 (Ty.refTy kvVecTy, prim1 ("ref_new", kvVecTy, Ty.refTy kvVecTy, vec), fn vecRef =>
                                    mkConN (tagDict, termTy, [termTy, Ty.refTy kvVecTy], [tagAtom, vecRef], k)))))
                          end
                    in
                      sortBody
                    end
                | fill (idx, (keyId, vAtom) :: rest) =
                    lookupAtomId (rt, keyId, fn gKey =>
                      let1 (kvTy, M.Tuple [gKey, vAtom], fn p =>
                        letU (prim3 ("array_update", arrayTy kvTy, Ty.int, kvTy, Ty.unit, arr, cInt idx, p),
                          fill (idx + 1, rest))))
            in
              fill (0, kvs)
            end))
    in
      if #useRemap rt andalso n > 0 then buildRemapped ()
      else buildPairs (kvs, [])
    end

  (* Emit SwitchOnTerm / SwitchOnConst / SwitchOnStruct *)
  fun emitSwitchOnTerm (rt : rt, arg : M.atom,
                        {l_var, l_atom, l_int, l_float, l_list, l_str, l_other},
                        jumpLbl : int -> M.exp, onFail : unit -> M.exp) : M.exp =
    let
      fun jumpOpt (SOME l) = jumpLbl l
        | jumpOpt NONE = onFail ()
      fun wrapOpt (SOME l, k) = mkJoin0 ([], fn () => jumpLbl l, fn j => k (fn () => M.Jump (j, [])))
        | wrapOpt (NONE, k) = k onFail
    in
      emitDeref (rt, arg, fn d =>
        wrapOpt (l_str, fn goStr =>
          wrapOpt (l_other, fn goOther =>
            M.Case (d, [
              (tagAtom, jumpOpt l_atom),
              (tagBlob, goOther ()),
              (tagDict, goOther ()),
              (tagFix, jumpOpt l_int),
              (tagFloat, jumpOpt l_float),
              (tagInt, jumpOpt l_int),
              (tagList, jumpOpt l_list),
              (tagRat, goOther ()),
              (tagStr, goStr ()),
              (tagStr1, goStr ()),
              (tagStr2, goStr ()),
              (tagStr3, goStr ()),
              (tagString, goOther ()),
              (tagVar, jumpOpt l_var)
            ], NONE))))
    end

  fun emitSwitchOnConst (rt : rt, arg : M.atom,
                         {atoms, ints, default},
                         jumpLbl : int -> M.exp, onFail : unit -> M.exp) : M.exp =
    let
      val termTy = #termTy (#tt rt)
      fun defExp () = case default of SOME l => jumpLbl l | NONE => onFail ()
      val (smallInts, bigInts) =
        List.partition (fn (z, _) => B.fitsFixnum z) ints
    in
      emitDeref (rt, arg, fn d =>
        mkJoin0 ([], fn () => defExp (), fn jDef =>
          let
            fun goDef () = M.Jump (jDef, [])
            val atomArm =
              if null atoms then []
              else
                [(tagAtom,
                  let1 (Ty.int, M.Decon (tagAtom, termTy, d), fn aid =>
                    if not (#useRemap rt) then
                      emitIntSwitch (aid, List.map (fn (k, l) => (k, fn () => jumpLbl l)) atoms, goDef)
                    else
                      let
                        val deduped = sortIntEntries atoms
                        fun chain [] = goDef ()
                          | chain ((k, l) :: rest) =
                              lookupAtomId (rt, k, fn kg =>
                                let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, aid, kg), fn eq =>
                                  M.If (eq, jumpLbl l, chain rest)))
                      in
                        chain deduped
                      end))]
            fun checkBigs (_, []) = goDef ()
              | checkBigs (z, (k, l) :: rest) =
                  emitIntInf (k, fn kz =>
                    let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, z, kz), fn eq =>
                      M.If (eq, jumpLbl l, checkBigs (z, rest))))
            val smallSwitchArms =
              List.map (fn (k, l) => (IntInf.toInt k, fn () => jumpLbl l)) smallInts
            val fixArm =
              if null smallInts then []
              else
                [(tagFix,
                  let1 (Ty.int, M.Decon (tagFix, termTy, d), fn zi =>
                    emitIntSwitch (zi, smallSwitchArms, goDef)))]
            val intArm =
              if null ints then []
              else
                [(tagInt,
                  let1 (intinfTy, M.Decon (tagInt, termTy, d), fn z =>
                    if null smallInts then checkBigs (z, bigInts)
                    else
                      let1 (Ty.bool, prim1 ("intinf_is_small", intinfTy, Ty.bool, z), fn sm =>
                        M.If (sm,
                          let1 (Ty.int, prim1 ("intinf_to_int", intinfTy, Ty.int, z), fn zi =>
                            emitIntSwitch (zi, smallSwitchArms, goDef)),
                          checkBigs (z, bigInts)))))]
          in
            M.Case (d, atomArm @ fixArm @ intArm, SOME (goDef ()))
          end))
    end

  fun emitSwitchOnStruct (rt : rt, arg : M.atom,
                          {table, default},
                          jumpLbl : int -> M.exp, onFail : unit -> M.exp) : M.exp =
    let
      val termTy = #termTy (#tt rt)
      fun defExp () = case default of SOME l => jumpLbl l | NONE => onFail ()
    in
      emitDeref (rt, arg, fn d =>
        mkJoin0 ([], fn () => defExp (), fn jDef =>
          mkJoin1 ([Ty.int], fn fid =>
            if not (#useRemap rt) then
              emitIntSwitch (fid, List.map (fn (k, l) => (k, fn () => jumpLbl l)) table, fn () => M.Jump (jDef, []))
            else
              let
                val deduped = sortIntEntries table
                fun chain [] = M.Jump (jDef, [])
                  | chain ((k, l) :: rest) =
                      lookupFunctorId (rt, k, fn kg =>
                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid, kg), fn eq =>
                          M.If (eq, jumpLbl l, chain rest)))
              in
                chain deduped
              end,
          fn jDisp =>
            let
              val listArm =
                case #consFid rt of
                  NONE => []
                | SOME cfid =>
                    (case List.find (fn (k, _) => k = cfid) table of
                       SOME (_, lCons) =>
                         if #useRemap rt then [(tagList, jumpLbl lCons)]
                         else [(tagList, M.Jump (jDisp, [cInt cfid]))]
                     | NONE => [])
            in
              M.Case (d,
                (tagStr, decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], d, fn (fid, _) => M.Jump (jDisp, [fid])))
                :: (tagStr1, decon2 (tagStr1, termTy, [Ty.int, termTy], d, fn (fid, _) => M.Jump (jDisp, [fid])))
                :: (tagStr2, decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], d, fn (fid, _, _) => M.Jump (jDisp, [fid])))
                :: (tagStr3, decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], d, fn (fid, _, _, _) => M.Jump (jDisp, [fid])))
                :: listArm,
                SOME (M.Jump (jDef, [])))
            end)))
    end

  (* Emit BranchBool *)
  fun emitBranchBool (rt : rt, rAtom : M.atom, onTrue : unit -> M.exp, onFalse : unit -> M.exp) : M.exp =
    let
      val termTy = #termTy (#tt rt)
    in
      emitDeref (rt, rAtom, fn d =>
        mkJoin0 ([], onTrue, fn jTrue =>
          mkJoin0 ([], onFalse, fn jFalse =>
            M.Case (d, [
              (tagAtom,
               let1 (Ty.int, M.Decon (tagAtom, termTy, d), fn aid =>
                 lookupAtomId (rt, #idTrue rt, fn idT =>
                   let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, aid, idT), fn isT =>
                     M.If (isT, M.Jump (jTrue, []), M.Jump (jFalse, [])))))),
              (tagFix,
               let1 (Ty.int, M.Decon (tagFix, termTy, d), fn z =>
                 let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, z, cInt 0), fn is0 =>
                   M.If (is0, M.Jump (jFalse, []), M.Jump (jTrue, []))))),
              (tagInt,
               let1 (intinfTy, M.Decon (tagInt, termTy, d), fn z =>
                 emitIntInf (IntInf.fromInt 0, fn z0 =>
                   let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, z, z0), fn is0 =>
                     M.If (is0, M.Jump (jFalse, []), M.Jump (jTrue, []))))))
            ], SOME (M.Jump (jFalse, []))))))
    end

  (* ---- Block register state tracking: deref/tag elimination, lazy PutVar/arith ---- *)

  datatype known_tag =
      KTExact of int
    | KTIntOrFix
    | KTNonVar

  datatype pending_val =
      PVTerm of M.atom
    | PVFreshVar
    | PVInt of IntInf.int
    | PVFloat of real
    | PVAtom of int
    | PVArithStr of int * pending_val list

  type reg_state = {
    vals : pending_val IntMap.map,
    derefed : bool IntMap.map,
    tags : known_tag IntMap.map
  }

  val emptyRegState : reg_state = {
    vals = IntMap.empty,
    derefed = IntMap.empty,
    tags = IntMap.empty
  }

  fun regStateFromEnv (env : M.atom IntMap.map) : reg_state = {
    vals = IntMap.map PVTerm env,
    derefed = IntMap.empty,
    tags = IntMap.empty
  }

  fun setStateVal (st : reg_state, r : int, pv : pending_val, defd : bool, tagOpt : known_tag option) : reg_state =
    {
      vals = IntMap.insert (#vals st, r, pv),
      derefed = if defd then IntMap.insert (#derefed st, r, true)
                else if IntMap.member (#derefed st, r) then IntMap.remove (#derefed st, r)
                else #derefed st,
      tags = case tagOpt of
               SOME tg => IntMap.insert (#tags st, r, tg)
             | NONE => if IntMap.member (#tags st, r) then IntMap.remove (#tags st, r) else #tags st
    }

  fun setStateTerm (st : reg_state, r : int, a : M.atom, tagOpt : known_tag option) : reg_state =
    setStateVal (st, r, PVTerm a, Option.isSome tagOpt, tagOpt)

  fun tagIsImmutable (KTNonVar) = true
    | tagIsImmutable (KTIntOrFix) = true
    | tagIsImmutable (KTExact t) = t <> tagVar

  (* Non-Var term tags are immutable in Prolog; only Var / Unknown tags reset on binding. *)
  fun invalidateState (st : reg_state) : reg_state =
    let
      val tags' =
        IntMap.foldli (fn (r, tg, m) =>
          if tagIsImmutable tg then IntMap.insert (m, r, tg) else m)
          IntMap.empty (#tags st)
      val derefed' =
        IntMap.foldli (fn (r, d, m) =>
          if d andalso IntMap.member (tags', r) then IntMap.insert (m, r, true) else m)
          IntMap.empty (#derefed st)
    in
      {vals = #vals st, derefed = derefed', tags = tags'}
    end

  fun findKnownTag (st : reg_state, r : int) : known_tag option =
    IntMap.find (#tags st, r)

  fun isRegDerefed (st : reg_state, r : int) : bool =
    case IntMap.find (#derefed st, r) of
      SOME true => true
    | _ => false

  fun isRegFreshVar (st : reg_state, r : int) : bool =
    case IntMap.find (#vals st, r) of
      SOME PVFreshVar => true
    | _ => false

  fun isArithFunctor (cx : ctx, fid : int, ar : int) : string option =
    let
      val fvec = #functors (#prog cx)
      val avec = #atoms (#prog cx)
    in
      if fid < 0 orelse fid >= Vector.length fvec then NONE
      else
        let
          val (aid, far) = Vector.sub (fvec, fid)
          val nm = if aid >= 0 andalso aid < Vector.length avec then Vector.sub (avec, aid) else ""
        in
          if far <> ar then NONE
          else
            case (nm, ar) of
              ("+", 2) => SOME "+"
            | ("-", 2) => SOME "-"
            | ("*", 2) => SOME "*"
            | ("//", 2) => SOME "//"
            | ("div", 2) => SOME "div"
            | ("mod", 2) => SOME "mod"
            | ("rem", 2) => SOME "rem"
            | ("min", 2) => SOME "min"
            | ("max", 2) => SOME "max"
            | ("-", 1) => SOME "neg"
            | ("abs", 1) => SOME "abs"
            | ("+", 1) => SOME "pos"
            | _ => NONE
        end
    end

  fun materializeVal (rt : rt, pv : pending_val, k : M.atom -> M.exp) : M.exp =
    let val termTy = #termTy (#tt rt) in
      case pv of
        PVTerm a => k a
      | PVFreshVar => let1 (termTy, appG (#fFreshVar rt, [M.Unit]), k)
      | PVInt z =>
          if B.fitsFixnum z then
            let1 (termTy, M.Con (tagFix, termTy, cInt (IntInf.toInt z)), k)
          else
            emitIntInf (z, fn zA => let1 (termTy, M.Con (tagInt, termTy, zA), k))
      | PVFloat f =>
          emitReal (f, fn fA => let1 (termTy, M.Con (tagFloat, termTy, fA), k))
      | PVAtom aid =>
          lookupAtomId (rt, aid, fn aidG =>
            let1 (termTy, M.Con (tagAtom, termTy, aidG), k))
      | PVArithStr (fid, args) =>
          let
            fun matList ([], acc, kL) = kL (List.rev acc)
              | matList (x :: xs, acc, kL) =
                  materializeVal (rt, x, fn a => matList (xs, a :: acc, kL))
          in
            matList (args, [], fn argAtoms => emitPutStr (rt, fid, argAtoms, k))
          end
    end

  fun useReg (rt : rt, st : reg_state, r : int, k : M.atom * reg_state -> M.exp) : M.exp =
    case IntMap.find (#vals st, r) of
      NONE => k (aGlob (#gNilAtom rt), st)
    | SOME (PVTerm a) => k (a, st)
    | SOME pv =>
        let
          val tagOpt =
            case pv of
              PVFreshVar => SOME (KTExact tagVar)
            | PVInt z => SOME (KTExact (if B.fitsFixnum z then tagFix else tagInt))
            | PVFloat _ => SOME (KTExact tagFloat)
            | PVAtom _ => SOME (KTExact tagAtom)
            | PVArithStr (_, [_]) => SOME (KTExact tagStr1)
            | PVArithStr (_, [_, _]) => SOME (KTExact tagStr2)
            | _ => NONE
        in
          materializeVal (rt, pv, fn a => k (a, setStateTerm (st, r, a, tagOpt)))
        end

  fun useRegs (rt : rt, st : reg_state, rs : int list, k : M.atom list * reg_state -> M.exp) : M.exp =
    let
      fun go ([], curSt, acc) = k (List.rev acc, curSt)
        | go (r :: rest, curSt, acc) =
            useReg (rt, curSt, r, fn (a, nextSt) => go (rest, nextSt, a :: acc))
    in
      go (rs, st, [])
    end

  fun flushStateLive (rt : rt, st : reg_state, liveRegs : int list, k : M.atom IntMap.map -> M.exp) : M.exp =
    useRegs (rt, st, liveRegs, fn (_, st') =>
      let
        val env =
          IntMap.foldli (fn (r, pv, m) =>
            case pv of PVTerm a => IntMap.insert (m, r, a) | _ => m)
            IntMap.empty (#vals st')
      in
        k env
      end)

  fun emitDerefState (rt : rt, st : reg_state, r : int, k : M.atom * reg_state -> M.exp) : M.exp =
    useReg (rt, st, r, fn (a, st1) =>
      if isRegDerefed (st1, r) then k (a, st1)
      else
        emitDeref (rt, a, fn d =>
          let
            val st2 = {
              vals = IntMap.insert (#vals st1, r, PVTerm d),
              derefed = IntMap.insert (#derefed st1, r, true),
              tags = #tags st1
            }
          in
            k (d, st2)
          end))

  (* Evaluate a `pending_val` (constant, term, or deferred arithmetic tree) inline
     for unboxed Fix63 (`tagFix`) fast arithmetic, branching to `onSlow ()` on
     overflow, division by zero, floats, bignums, or unknown functors. *)
  fun emitEvalFixArith (cx : ctx, st : reg_state, regOpt : int option, pv : pending_val,
                        onSlow : unit -> M.exp, kFix : M.atom * reg_state -> M.exp) : M.exp =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
    in
      mkJoin0 ([], onSlow, fn jSlow =>
        let
          fun slowJ () = M.Jump (jSlow, [])
          fun inRange (lo, hi, xa, xb, onSafe) =
            let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, xa, B.cIntInf lo), fn a1 =>
              M.If (a1,
                let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, xa, B.cIntInf hi), fn a2 =>
                  M.If (a2,
                    let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, xb, B.cIntInf lo), fn b1 =>
                      M.If (b1,
                        let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, xb, B.cIntInf hi), fn b2 =>
                          M.If (b2, onSafe (), slowJ ())),
                        slowJ ())),
                    slowJ ())),
                slowJ ()))
          fun safeFixDivOp (primOp, x1, x2, stOut) =
            mkJoin1 ([Ty.int], fn r => kFix (r, stOut), fn jRes =>
              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x2, cInt 0), fn iz =>
                M.If (iz, slowJ (),
                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x1, B.cIntInf (B.fixMin ())), fn isMin =>
                    M.If (isMin,
                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x2, cInt ~1), fn isM1 =>
                        M.If (isM1, slowJ (),
                          let1 (Ty.int, prim2 (primOp, Ty.int, Ty.int, Ty.int, x1, x2), fn r => M.Jump (jRes, [r])))),
                      let1 (Ty.int, prim2 (primOp, Ty.int, Ty.int, Ty.int, x1, x2), fn r => M.Jump (jRes, [r])))))))
          fun evalLeaf (curSt, rOpt, v) =
            case v of
              PVInt z =>
                if B.fitsFixnum z then kFix (cInt (IntInf.toInt z), curSt)
                else slowJ ()
            | PVArithStr (fid, args) =>
                (case (isArithFunctor (cx, fid, List.length args), args) of
                   (SOME "neg", [a1]) =>
                     emitEvalFixArith (cx, curSt, NONE, a1, slowJ, fn (x, st1) =>
                       let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x, B.cIntInf (B.fixMin ())), fn isMin =>
                         M.If (isMin, slowJ (),
                           let1 (Ty.int, prim1 ("int_neg", Ty.int, Ty.int, x), fn xr => kFix (xr, st1)))))
                 | (SOME "pos", [a1]) =>
                     emitEvalFixArith (cx, curSt, NONE, a1, slowJ, kFix)
                 | (SOME "abs", [a1]) =>
                     emitEvalFixArith (cx, curSt, NONE, a1, slowJ, fn (x, st1) =>
                       mkJoin1 ([Ty.int], fn xr => kFix (xr, st1), fn jRes =>
                         let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, x, cInt 0), fn neg =>
                           M.If (neg,
                             let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, x, B.cIntInf (B.fixMin ())), fn isMin =>
                               M.If (isMin, slowJ (),
                                 let1 (Ty.int, prim1 ("int_neg", Ty.int, Ty.int, x), fn xr => M.Jump (jRes, [xr])))),
                             M.Jump (jRes, [x])))))
                 | (SOME opNm, [a1, a2]) =>
                     emitEvalFixArith (cx, curSt, NONE, a1, slowJ, fn (x1, st1) =>
                       emitEvalFixArith (cx, st1, NONE, a2, slowJ, fn (x2, st2) =>
                         case opNm of
                           "+" => inRange (B.addSafeMin (), B.addSafeMax (), x1, x2, fn () =>
                                    let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, x1, x2), fn r => kFix (r, st2)))
                         | "-" => inRange (B.addSafeMin (), B.addSafeMax (), x1, x2, fn () =>
                                    let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, x1, x2), fn r => kFix (r, st2)))
                         | "*" => inRange (B.mulSafeMin (), B.mulSafeMax (), x1, x2, fn () =>
                                    let1 (Ty.int, prim2 ("int_mul", Ty.int, Ty.int, Ty.int, x1, x2), fn r => kFix (r, st2)))
                         | "//" => safeFixDivOp ("int_quot", x1, x2, st2)
                         | "div" => safeFixDivOp ("int_div", x1, x2, st2)
                         | "mod" => safeFixDivOp ("int_mod", x1, x2, st2)
                         | "rem" => safeFixDivOp ("int_rem", x1, x2, st2)
                         | "min" =>
                             mkJoin1 ([Ty.int], fn r => kFix (r, st2), fn jRes =>
                               let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, x1, x2), fn lt =>
                                 M.If (lt, M.Jump (jRes, [x1]), M.Jump (jRes, [x2]))))
                         | "max" =>
                             mkJoin1 ([Ty.int], fn r => kFix (r, st2), fn jRes =>
                               let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, x1, x2), fn gt =>
                                 M.If (gt, M.Jump (jRes, [x1]), M.Jump (jRes, [x2]))))
                         | _ => slowJ ()))
                 | _ => slowJ ())
            | PVTerm a =>
                let
                  fun deconFix (d, nextSt) =
                    case rOpt of
                      SOME r =>
                        (case findKnownTag (nextSt, r) of
                           SOME (KTExact t) =>
                             if t = tagFix then
                               let1 (Ty.int, M.Decon (tagFix, termTy, d), fn xi => kFix (xi, nextSt))
                             else slowJ ()
                         | _ =>
                             M.Case (d, [
                               (tagFix,
                                let1 (Ty.int, M.Decon (tagFix, termTy, d), fn xi =>
                                  kFix (xi, setStateTerm (nextSt, r, d, SOME (KTExact tagFix)))))
                             ], SOME (slowJ ())))
                    | NONE =>
                        M.Case (d, [
                          (tagFix,
                           let1 (Ty.int, M.Decon (tagFix, termTy, d), fn xi => kFix (xi, nextSt)))
                        ], SOME (slowJ ()))
                in
                  case rOpt of
                    SOME r =>
                      if isRegDerefed (curSt, r) then deconFix (a, curSt)
                      else emitDerefState (rt, curSt, r, fn (d, st1) => deconFix (d, st1))
                  | NONE =>
                      emitDeref (rt, a, fn d => deconFix (d, curSt))
                end
            | _ => slowJ ()
        in
          evalLeaf (st, regOpt, pv)
        end)
    end

  fun emitGetListState (rt : rt, st : reg_state, src : int, rh : int, rtReg : int,
                        onOk : reg_state -> M.exp, onFail : unit -> M.exp) : M.exp =
    let
      val termTy = #termTy (#tt rt)
      fun fallbackGet () =
        emitDerefState (rt, st, src, fn (d, st1) =>
          emitGetList (rt, d, fn (h, tl) =>
            let
              val st2 = invalidateState st1
              val stSrc = setStateVal (st2, src, PVTerm d, false, NONE)
              val st3 = setStateTerm (setStateTerm (stSrc, rh, h, NONE), rtReg, tl, NONE)
            in onOk st3 end, onFail))
    in
      case findKnownTag (st, src) of
        SOME (KTExact t) =>
          if t = tagList then
            useReg (rt, st, src, fn (d, st1) =>
              decon2 (tagList, termTy, [termTy, termTy], d, fn (h, tl) =>
                let val st2 = setStateTerm (setStateTerm (st1, rh, h, NONE), rtReg, tl, NONE) in
                  onOk st2
                end))
          else fallbackGet ()
      | _ => fallbackGet ()
    end

  fun emitSwitchOnTermState (rt : rt, st : reg_state, arg : int,
                             {l_var, l_atom, l_int, l_float, l_list, l_str, l_other},
                             jumpLbl : int * reg_state -> M.exp, onFail : unit -> M.exp) : M.exp =
    let
      fun jumpOpt (SOME l, tag) =
            useReg (rt, st, arg, fn (d, st1) => jumpLbl (l, setStateTerm (st1, arg, d, SOME tag)))
        | jumpOpt (NONE, _) = onFail ()
    in
      case findKnownTag (st, arg) of
        SOME (KTExact t) =>
          if t = tagAtom then jumpOpt (l_atom, KTExact tagAtom)
          else if t = tagFix orelse t = tagInt then jumpOpt (l_int, KTExact t)
          else if t = tagFloat then jumpOpt (l_float, KTExact tagFloat)
          else if t = tagList then jumpOpt (l_list, KTExact tagList)
          else if t = tagStr orelse t = tagStr1 orelse t = tagStr2 orelse t = tagStr3 then jumpOpt (l_str, KTExact t)
          else if t = tagVar then jumpOpt (l_var, KTExact tagVar)
          else jumpOpt (l_other, KTNonVar)
      | _ =>
          emitDerefState (rt, st, arg, fn (d, st1) =>
            let
              fun jumpWith (SOME l, tg) = jumpLbl (l, setStateTerm (st1, arg, d, SOME tg))
                | jumpWith (NONE, _) = onFail ()
              fun wrapOpt (SOME l, tg, k) =
                    mkJoin0 ([], fn () => jumpLbl (l, setStateTerm (st1, arg, d, SOME tg)), fn j => k (fn () => M.Jump (j, [])))
                | wrapOpt (NONE, _, k) = k onFail
            in
              wrapOpt (l_str, KTNonVar, fn goStr =>
                wrapOpt (l_other, KTNonVar, fn goOther =>
                  M.Case (d, [
                    (tagAtom, jumpWith (l_atom, KTExact tagAtom)),
                    (tagBlob, goOther ()),
                    (tagDict, goOther ()),
                    (tagFix, jumpWith (l_int, KTExact tagFix)),
                    (tagFloat, jumpWith (l_float, KTExact tagFloat)),
                    (tagInt, jumpWith (l_int, KTExact tagInt)),
                    (tagList, jumpWith (l_list, KTExact tagList)),
                    (tagRat, goOther ()),
                    (tagStr, goStr ()),
                    (tagStr1, goStr ()),
                    (tagStr2, goStr ()),
                    (tagStr3, goStr ()),
                    (tagString, goOther ()),
                    (tagVar, jumpWith (l_var, KTExact tagVar))
                  ], NONE)))
            end)
    end

  fun tryEmitFusedBranchState (cx : ctx, st : reg_state, name : string, argRegs : int list,
                               jumpState : int * reg_state -> M.exp, lTrue : int, lFalse : int,
                               fallbackFn : reg_state -> M.exp) : M.exp =
    let
      val rt = #rt cx
      fun cmpFixPrim "arith_eq" = SOME ("imm_eq", false)
        | cmpFixPrim "arith_neq" = SOME ("imm_eq", true)
        | cmpFixPrim "arith_lt" = SOME ("int_lt", false)
        | cmpFixPrim "arith_le" = SOME ("int_le", false)
        | cmpFixPrim "arith_gt" = SOME ("int_gt", false)
        | cmpFixPrim "arith_ge" = SOME ("int_ge", false)
        | cmpFixPrim _ = NONE
      fun regPv r =
        case IntMap.find (#vals st, r) of SOME pv => pv | NONE => PVTerm (aGlob (#gNilAtom rt))
      fun markPlainRegFix (curSt, r) =
        case IntMap.find (#vals curSt, r) of
          SOME (PVTerm d) => setStateTerm (curSt, r, d, SOME (KTExact tagFix))
        | _ => curSt
    in
      case (name, argRegs) of
        ("var", [r]) =>
          emitDerefState (rt, st, r, fn (d, st1) =>
            M.Case (d, [
              (tagVar, jumpState (lTrue, setStateTerm (st1, r, d, SOME (KTExact tagVar))))
            ], SOME (jumpState (lFalse, setStateTerm (st1, r, d, SOME KTNonVar)))))
      | ("nonvar", [r]) =>
          emitDerefState (rt, st, r, fn (d, st1) =>
            M.Case (d, [
              (tagVar, jumpState (lFalse, setStateTerm (st1, r, d, SOME (KTExact tagVar))))
            ], SOME (jumpState (lTrue, setStateTerm (st1, r, d, SOME KTNonVar)))))
      | ("atom", [r]) =>
          emitDerefState (rt, st, r, fn (d, st1) =>
            M.Case (d, [
              (tagAtom, jumpState (lTrue, setStateTerm (st1, r, d, SOME (KTExact tagAtom))))
            ], SOME (jumpState (lFalse, st1))))
      | ("integer", [r]) =>
          emitDerefState (rt, st, r, fn (d, st1) =>
            M.Case (d, [
              (tagFix, jumpState (lTrue, setStateTerm (st1, r, d, SOME (KTExact tagFix)))),
              (tagInt, jumpState (lTrue, setStateTerm (st1, r, d, SOME (KTExact tagInt))))
            ], SOME (jumpState (lFalse, st1))))
      | ("float", [r]) =>
          emitDerefState (rt, st, r, fn (d, st1) =>
            M.Case (d, [
              (tagFloat, jumpState (lTrue, setStateTerm (st1, r, d, SOME (KTExact tagFloat))))
            ], SOME (jumpState (lFalse, st1))))
      | (_, [ra, rb]) =>
          (case cmpFixPrim name of
             NONE => fallbackFn st
           | SOME (fixPrim, invert) =>
               mkJoin0 ([], fn () => fallbackFn st, fn jSlow =>
                 emitEvalFixArith (cx, st, SOME ra, regPv ra, fn () => M.Jump (jSlow, []), fn (xa, st1) =>
                   emitEvalFixArith (cx, st1, SOME rb, regPv rb, fn () => M.Jump (jSlow, []), fn (xb, st2) =>
                     let1 (Ty.bool, prim2 (fixPrim, Ty.int, Ty.int, Ty.bool, xa, xb), fn c =>
                       if invert then M.If (c, jumpState (lFalse, st2), jumpState (lTrue, st2))
                       else M.If (c, jumpState (lTrue, st2), jumpState (lFalse, st2)))))))
      | _ => fallbackFn st
    end

  (* ---- Shared state-aware lowering for basic WAM instructions & fast builtins ---- *)

  fun emitGetStrKnown (rt : rt, fid : int, arity : int, src : M.atom,
                       knownNonVar : bool, onOk : M.atom list -> M.exp, onFail : unit -> M.exp) : M.exp =
    if not knownNonVar then emitGetStr (rt, fid, arity, src, onOk, onFail)
    else
      let
        val termTy = #termTy (#tt rt)
        fun extractVecN (vec, i, acc, k) =
          if i >= arity then k (List.rev acc)
          else
            let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt i), fn e =>
              extractVecN (vec, i + 1, e :: acc, k))
      in
        mkJoin (List.tabulate (arity, fn _ => termTy), onOk, fn jOk =>
          lookupFunctorId (rt, fid, fn fidA =>
            let
              val strVecArm =
                (tagStr,
                 decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], src, fn (fid', vec) =>
                   let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', fidA), fn ef =>
                     M.If (ef,
                       let1 (Ty.int, prim1 ("vector_length", vectorTy termTy, Ty.int, vec), fn len =>
                         let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, len, cInt arity), fn el =>
                           M.If (el, extractVecN (vec, 0, [], fn vs => M.Jump (jOk, vs)), onFail ()))),
                       onFail ()))))
              val readArms =
                case arity of
                  1 =>
                    [(tagStr1,
                      decon2 (tagStr1, termTy, [Ty.int, termTy], src, fn (fid', a1) =>
                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', fidA), fn ef =>
                          M.If (ef, M.Jump (jOk, [a1]), onFail ())))),
                     strVecArm]
                | 2 =>
                    let
                      val base2 =
                        [(tagStr2,
                          decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], src, fn (fid', a1, a2) =>
                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', fidA), fn ef =>
                              M.If (ef, M.Jump (jOk, [a1, a2]), onFail ())))),
                         strVecArm]
                    in
                      if #consFid rt = SOME fid then
                        (tagList, decon2 (tagList, termTy, [termTy, termTy], src, fn (h, tl) => M.Jump (jOk, [h, tl]))) :: base2
                      else base2
                    end
                | 3 =>
                    [(tagStr3,
                      decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], src, fn (fid', a1, a2, a3) =>
                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, fid', fidA), fn ef =>
                          M.If (ef, M.Jump (jOk, [a1, a2, a3]), onFail ())))),
                     strVecArm]
                | _ => [strVecArm]
            in
              M.Case (src, readArms, SOME (onFail ()))
            end))
      end

  fun emitFastBuiltinState (
    cx : ctx,
    name : string,
    argRegs : int list,
    dstOpt : int option,
    st : reg_state,
    cont : reg_state -> M.exp,
    fail : unit -> M.exp
  ) : M.exp =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
      val bindRefTy = Ty.refTy (#bindingTy (#tt rt))
      fun regPv curSt r =
        case IntMap.find (#vals curSt, r) of SOME pv => pv | NONE => PVTerm (aGlob (#gNilAtom rt))
      fun cmpFixPrim "arith_eq" = SOME ("imm_eq", false)
        | cmpFixPrim "arith_neq" = SOME ("imm_eq", true)
        | cmpFixPrim "arith_lt" = SOME ("int_lt", false)
        | cmpFixPrim "arith_le" = SOME ("int_le", false)
        | cmpFixPrim "arith_gt" = SOME ("int_gt", false)
        | cmpFixPrim "arith_ge" = SOME ("int_ge", false)
        | cmpFixPrim _ = NONE
    in
      mkJoin0 ([], fail, fn jFail =>
        let
          fun failJ () = M.Jump (jFail, [])
          fun slow () =
            useRegs (rt, st, argRegs, fn (argAtoms, st1) =>
              let
                val nextBase = if pureNonBindingBuiltin name then st1 else invalidateState st1
              in
                emitBuiltin (cx, name, argAtoms,
                  fn resOpt =>
                    let
                      val st2 =
                        case (dstOpt, resOpt) of
                          (SOME dst, SOME v) => setStateTerm (nextBase, dst, v, NONE)
                        | (SOME dst, NONE) => setStateTerm (nextBase, dst, aGlob (#gTrueAtom rt), SOME (KTExact tagAtom))
                        | (NONE, _) => nextBase
                    in cont st2 end,
                  failJ)
              end)
        in
          case (name, argRegs, dstOpt) of
            ("is", [lhs, rhs], NONE) =>
              mkJoin1 ([termTy], fn lhsAtom => cont (setStateTerm (invalidateState st, lhs, lhsAtom, SOME KTNonVar)), fn jIsOk =>
                mkJoin0 ([], fn () =>
                  useRegs (rt, st, argRegs, fn (argAtoms, st1) =>
                    let val nextBase = invalidateState st1 in
                      emitBuiltin (cx, "is", argAtoms,
                        fn _ =>
                          useReg (rt, nextBase, lhs, fn (la, _) =>
                            emitDeref (rt, la, fn dl => M.Jump (jIsOk, [dl]))),
                        failJ)
                    end),
                fn jSlow =>
                  emitEvalFixArith (cx, st, SOME rhs, regPv st rhs, fn () => M.Jump (jSlow, []), fn (resInt, st1) =>
                    let1 (termTy, M.Con (tagFix, termTy, resInt), fn resTerm =>
                      if isRegFreshVar (st1, lhs) then
                        M.Jump (jIsOk, [resTerm])
                      else
                        emitDerefState (rt, st1, lhs, fn (dl, st2) =>
                          let
                            fun doSlowUnify () =
                              let1 (Ty.int, appG (#fUnify rt, [dl, resTerm]), fn ures =>
                                M.Case (ures, [
                                  (0, M.Jump (jIsOk, [resTerm])),
                                  (1, failJ ())
                                ], SOME (
                                  let1 (termTy, appG (#fMakeOccursError rt, [M.Unit]), fn ball =>
                                    letU (appG (#fDoThrow rt, [ball]), failJ ())))))
                          in
                            case findKnownTag (st2, lhs) of
                              SOME (KTExact t) =>
                                if t = tagFix then
                                  let1 (Ty.int, M.Decon (tagFix, termTy, dl), fn lx =>
                                    let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, lx, resInt), fn eq =>
                                      M.If (eq, M.Jump (jIsOk, [dl]), failJ ())))
                                else if t <> tagVar then failJ ()
                                else
                                  let1 (bindRefTy, M.Decon (tagVar, termTy, dl), fn cell =>
                                    letU (appG (#fBind rt, [cell, resTerm]),
                                      M.Jump (jIsOk, [resTerm])))
                            | _ =>
                                M.Case (dl, [
                                  (tagFix,
                                   let1 (Ty.int, M.Decon (tagFix, termTy, dl), fn lx =>
                                     let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, lx, resInt), fn eq =>
                                       M.If (eq, M.Jump (jIsOk, [dl]), failJ ())))),
                                  (tagVar,
                                   let1 (bindRefTy, M.Decon (tagVar, termTy, dl), fn cell =>
                                     letU (appG (#fBind rt, [cell, resTerm]),
                                       M.Jump (jIsOk, [resTerm]))))
                                ], SOME (doSlowUnify ()))
                          end)))))
          | (_, [ra, rb], _) =>
              (case cmpFixPrim name of
                 NONE => slow ()
               | SOME (fixPrim, invert) =>
                   (case dstOpt of
                      NONE =>
                        mkJoin0 ([], fn () => cont st, fn jCmpOk =>
                          mkJoin0 ([], fn () =>
                            useRegs (rt, st, argRegs, fn (argAtoms, st1) =>
                              let val nextBase = if pureNonBindingBuiltin name then st1 else invalidateState st1 in
                                emitBuiltin (cx, name, argAtoms, fn _ => M.Jump (jCmpOk, []), failJ)
                              end),
                          fn jSlow =>
                            emitEvalFixArith (cx, st, SOME ra, regPv st ra, fn () => M.Jump (jSlow, []), fn (xa, st1) =>
                              emitEvalFixArith (cx, st1, SOME rb, regPv st1 rb, fn () => M.Jump (jSlow, []), fn (xb, _) =>
                                let1 (Ty.bool, prim2 (fixPrim, Ty.int, Ty.int, Ty.bool, xa, xb), fn c =>
                                  if invert then M.If (c, failJ (), M.Jump (jCmpOk, []))
                                  else M.If (c, M.Jump (jCmpOk, []), failJ ()))))))
                    | SOME dst =>
                        mkJoin1 ([termTy], fn bA => cont (setStateTerm (st, dst, bA, SOME (KTExact tagAtom))), fn jCmpDst =>
                          mkJoin0 ([], fn () =>
                            useRegs (rt, st, argRegs, fn (argAtoms, _) =>
                              emitBuiltin (cx, name, argAtoms,
                                fn resOpt =>
                                  let val v = case resOpt of SOME x => x | NONE => aGlob (#gTrueAtom rt) in
                                    M.Jump (jCmpDst, [v])
                                  end,
                                failJ)),
                          fn jSlow =>
                            emitEvalFixArith (cx, st, SOME ra, regPv st ra, fn () => M.Jump (jSlow, []), fn (xa, st1) =>
                              emitEvalFixArith (cx, st1, SOME rb, regPv st1 rb, fn () => M.Jump (jSlow, []), fn (xb, _) =>
                                let1 (Ty.bool, prim2 (fixPrim, Ty.int, Ty.int, Ty.bool, xa, xb), fn c =>
                                  let val onT = M.Jump (jCmpDst, [aGlob (#gTrueAtom rt)])
                                      val onF = M.Jump (jCmpDst, [aGlob (#gFalseAtom rt)])
                                  in
                                    if invert then M.If (c, onF, onT) else M.If (c, onT, onF)
                                  end)))))))
          | _ => slow ()
        end)
    end

  fun emitBasicStateInstr (
    cx : ctx,
    ins : Wam.instr,
    st : reg_state,
    cont : reg_state -> M.exp,
    jumpLbl : int * reg_state -> M.exp,
    fail : unit -> M.exp,
    onOccursThrow : M.atom -> M.exp
  ) : M.exp option =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
      val bindRefTy = Ty.refTy (#bindingTy (#tt rt))
    in
      case ins of
        Wam.Span (file, line, col) =>
          SOME (M.Mark (spanToPos (file, line, col), cont st))

      | Wam.GetVar (dst, src) =>
          SOME (useReg (rt, st, src, fn (a, st1) =>
            let
              val tg = findKnownTag (st1, src)
              val df = isRegDerefed (st1, src)
            in
              cont (setStateVal (st1, dst, PVTerm a, df, tg))
            end))

      | Wam.GetVal (r1, r2) =>
          SOME (useReg (rt, st, r1, fn (a1, st1) =>
            useReg (rt, st1, r2, fn (a2, st2) =>
              let1 (Ty.int, appG (#fUnify rt, [a1, a2]), fn res =>
                M.Case (res, [
                  (0, cont (invalidateState st2)),
                  (1, fail ())
                ], SOME (
                  let1 (termTy, appG (#fMakeOccursError rt, [M.Unit]), fn ball =>
                    onOccursThrow ball)))))))

      | Wam.GetAtom (aid, r) =>
          SOME (
            emitDerefState (rt, st, r, fn (d, st1) =>
              mkJoin0 ([], fail, fn jFail =>
                lookupAtomId (rt, aid, fn aidG =>
                  let
                    fun afterBind () = cont (setStateVal (invalidateState st1, r, PVTerm d, false, NONE))
                    fun bindAtom k =
                      let1 (bindRefTy, M.Decon (tagVar, termTy, d), fn cell =>
                        let1 (termTy, M.Con (tagAtom, termTy, aidG), fn at =>
                          letU (appG (#fBind rt, [cell, at]), k ())))
                  in
                    case findKnownTag (st1, r) of
                      SOME (KTExact t) =>
                        if t = tagAtom then
                          let1 (Ty.int, M.Decon (tagAtom, termTy, d), fn a' =>
                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, a', aidG), fn eq =>
                              M.If (eq, cont st1, M.Jump (jFail, []))))
                        else if t = tagVar then bindAtom afterBind
                        else M.Jump (jFail, [])
                    | _ =>
                        mkJoin0 ([], afterBind, fn jOk =>
                          M.Case (d, [
                            (tagAtom,
                             let1 (Ty.int, M.Decon (tagAtom, termTy, d), fn a' =>
                               let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, a', aidG), fn eq =>
                                 M.If (eq, M.Jump (jOk, []), M.Jump (jFail, []))))),
                            (tagVar, bindAtom (fn () => M.Jump (jOk, [])))
                          ], SOME (M.Jump (jFail, []))))
                  end))))

      | Wam.GetInt (z, r) =>
          SOME (
            emitDerefState (rt, st, r, fn (d, st1) =>
              mkJoin0 ([], fail, fn jFail =>
                mkJoin0 ([], fn () => cont (setStateVal (invalidateState st1, r, PVTerm d, false, NONE)), fn jOk =>
                  if B.fitsFixnum z then
                    let val zi = cInt (IntInf.toInt z) in
                      M.Case (d, [
                        (tagFix,
                         let1 (Ty.int, M.Decon (tagFix, termTy, d), fn z' =>
                           let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, z', zi), fn eq =>
                             M.If (eq, M.Jump (jOk, []), M.Jump (jFail, []))))),
                        (tagInt,
                         emitIntInf (z, fn zAtom =>
                           let1 (intinfTy, M.Decon (tagInt, termTy, d), fn z' =>
                             let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, z', zAtom), fn eq =>
                               M.If (eq, M.Jump (jOk, []), M.Jump (jFail, [])))))),
                        (tagVar,
                         let1 (bindRefTy, M.Decon (tagVar, termTy, d), fn cell =>
                           let1 (termTy, M.Con (tagFix, termTy, zi), fn it =>
                             letU (appG (#fBind rt, [cell, it]), M.Jump (jOk, [])))))
                      ], SOME (M.Jump (jFail, [])))
                    end
                  else
                    emitIntInf (z, fn zAtom =>
                      M.Case (d, [
                        (tagInt,
                         let1 (intinfTy, M.Decon (tagInt, termTy, d), fn z' =>
                           let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, z', zAtom), fn eq =>
                             M.If (eq, M.Jump (jOk, []), M.Jump (jFail, []))))),
                        (tagVar,
                         let1 (bindRefTy, M.Decon (tagVar, termTy, d), fn cell =>
                           let1 (termTy, M.Con (tagInt, termTy, zAtom), fn it =>
                             letU (appG (#fBind rt, [cell, it]), M.Jump (jOk, [])))))
                      ], SOME (M.Jump (jFail, []))))))))

      | Wam.GetFloat (f, r) =>
          SOME (
            emitDerefState (rt, st, r, fn (d, st1) =>
              mkJoin0 ([], fail, fn jFail =>
                mkJoin0 ([], fn () => cont (setStateVal (invalidateState st1, r, PVTerm d, false, NONE)), fn jOk =>
                  emitReal (f, fn fAtom =>
                    M.Case (d, [
                      (tagFloat,
                       let1 (realTy, M.Decon (tagFloat, termTy, d), fn f' =>
                         let1 (Ty.bool, appG (#fFloatEq rt, [f', fAtom]), fn eq =>
                           M.If (eq, M.Jump (jOk, []), M.Jump (jFail, []))))),
                      (tagVar,
                       let1 (bindRefTy, M.Decon (tagVar, termTy, d), fn cell =>
                         let1 (termTy, M.Con (tagFloat, termTy, fAtom), fn ft =>
                           letU (appG (#fBind rt, [cell, ft]), M.Jump (jOk, [])))))
                    ], SOME (M.Jump (jFail, []))))))))

      | Wam.GetString (s, r) =>
          SOME (
            emitDerefState (rt, st, r, fn (d, st1) =>
              mkJoin0 ([], fail, fn jFail =>
                mkJoin0 ([], fn () => cont (setStateVal (invalidateState st1, r, PVTerm d, false, NONE)), fn jOk =>
                  M.Case (d, [
                    (tagString,
                     let1 (Ty.string, M.Decon (tagString, termTy, d), fn s' =>
                       let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, s', cStr s), fn eq =>
                         M.If (eq, M.Jump (jOk, []), M.Jump (jFail, []))))),
                    (tagVar,
                     let1 (bindRefTy, M.Decon (tagVar, termTy, d), fn cell =>
                       let1 (termTy, M.Con (tagString, termTy, cStr s), fn stT =>
                         letU (appG (#fBind rt, [cell, stT]), M.Jump (jOk, [])))))
                  ], SOME (M.Jump (jFail, [])))))))

      | Wam.GetRat (p, q, r) =>
          SOME (
            emitDerefState (rt, st, r, fn (d, st1) =>
              mkJoin0 ([], fail, fn jFail =>
                mkJoin0 ([], fn () => cont (setStateVal (invalidateState st1, r, PVTerm d, false, NONE)), fn jOk =>
                  emitIntInf (p, fn pA =>
                    emitIntInf (q, fn qA =>
                      M.Case (d, [
                        (tagRat,
                         decon2 (tagRat, termTy, [intinfTy, intinfTy], d, fn (p', q') =>
                           let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, p', pA), fn ep =>
                             M.If (ep,
                               let1 (Ty.bool, prim2 ("poly_eq", intinfTy, intinfTy, Ty.bool, q', qA), fn eq =>
                                 M.If (eq, M.Jump (jOk, []), M.Jump (jFail, []))),
                               M.Jump (jFail, []))))),
                        (tagVar,
                         let1 (bindRefTy, M.Decon (tagVar, termTy, d), fn cell =>
                           mkConN (tagRat, termTy, [intinfTy, intinfTy], [pA, qA], fn rt' =>
                             letU (appG (#fBind rt, [cell, rt']), M.Jump (jOk, [])))))
                      ], SOME (M.Jump (jFail, [])))))))))

      | Wam.GetList (src, rh, rtReg) =>
          SOME (emitGetListState (rt, st, src, rh, rtReg, cont, fail))

      | Wam.GetStr (fid, arity, src, argRegs) =>
          SOME (
            emitDerefState (rt, st, src, fn (d, st1) =>
              let
                val nonVar =
                  case findKnownTag (st1, src) of
                    SOME tg => tagIsImmutable tg
                  | NONE => false
              in
                emitGetStrKnown (rt, fid, arity, d, nonVar, fn vs =>
                  let
                    val st2 = if nonVar then st1 else invalidateState st1
                    val st3 = if nonVar then setStateTerm (st2, src, d, SOME KTNonVar)
                              else setStateVal (st2, src, PVTerm d, false, NONE)
                    val st4 = ListPair.foldl (fn (r, v, s) => setStateTerm (s, r, v, NONE)) st3 (argRegs, vs)
                  in
                    cont st4
                  end,
                  fail)
              end))

      | Wam.PutVar dst =>
          SOME (cont (setStateVal (st, dst, PVFreshVar, true, SOME (KTExact tagVar))))

      | Wam.PutAtom (dst, aid) =>
          SOME (cont (setStateVal (st, dst, PVAtom aid, true, SOME (KTExact tagAtom))))

      | Wam.PutInt (dst, z) =>
          SOME (cont (setStateVal (st, dst, PVInt z, true, SOME (KTExact (if B.fitsFixnum z then tagFix else tagInt)))))

      | Wam.PutFloat (dst, f) =>
          SOME (cont (setStateVal (st, dst, PVFloat f, true, SOME (KTExact tagFloat))))

      | Wam.PutString (dst, s) =>
          SOME (let1 (termTy, M.Con (tagString, termTy, cStr s), fn v =>
            cont (setStateTerm (st, dst, v, SOME (KTExact tagString)))))

      | Wam.PutRat (dst, p, q) =>
          SOME (
            emitIntInf (p, fn pA =>
              emitIntInf (q, fn qA =>
                mkConN (tagRat, termTy, [intinfTy, intinfTy], [pA, qA], fn v =>
                  cont (setStateTerm (st, dst, v, SOME (KTExact tagRat)))))))

      | Wam.PutList (dst, rh, rtReg) =>
          SOME (useReg (rt, st, rh, fn (vh, st1) =>
            useReg (rt, st1, rtReg, fn (vt, st2) =>
              mkConN (tagList, termTy, [termTy, termTy], [vh, vt], fn v =>
                cont (setStateTerm (st2, dst, v, SOME (KTExact tagList)))))))

      | Wam.PutStr (dst, fid, argRegs) =>
          SOME (
            let
              val canDefer =
                Option.isSome (isArithFunctor (cx, fid, List.length argRegs))
                andalso not (List.exists (fn r => isRegFreshVar (st, r)) argRegs)
            in
              if canDefer then
                let
                  val capArgs =
                    List.map (fn r =>
                      case IntMap.find (#vals st, r) of
                        SOME pv => pv
                      | NONE => PVTerm (aGlob (#gNilAtom rt))) argRegs
                  val tg =
                    case argRegs of
                      [_] => SOME (KTExact tagStr1)
                    | [_, _] => SOME (KTExact tagStr2)
                    | _ => SOME (KTExact tagStr)
                in
                  cont (setStateVal (st, dst, PVArithStr (fid, capArgs), true, tg))
                end
              else
                useRegs (rt, st, argRegs, fn (argAtoms, st1) =>
                  emitPutStr (rt, fid, argAtoms, fn v =>
                    let
                      val tg =
                        case argAtoms of
                          [_] => SOME (KTExact tagStr1)
                        | [_, _] => SOME (KTExact (if #consFid rt = SOME fid then tagList else tagStr2))
                        | [_, _, _] => SOME (KTExact tagStr3)
                        | _ => SOME (KTExact tagStr)
                    in
                      cont (setStateTerm (st1, dst, v, tg))
                    end))
            end)

      | Wam.PutDict (dst, tgReg, kvs) =>
          SOME (
            let
              val sorted = sortDictEntries kvs
              fun matKvs ([], curSt, acc) =
                    useReg (rt, curSt, tgReg, fn (tgA, stFin) =>
                      emitPutDict (rt, tgA, List.rev acc, fn v =>
                        cont (setStateTerm (stFin, dst, v, SOME (KTExact tagDict)))))
                | matKvs ((k, r) :: rest, curSt, acc) =
                    useReg (rt, curSt, r, fn (va, st1) => matKvs (rest, st1, (k, va) :: acc))
            in
              matKvs (sorted, st, [])
            end)

      | Wam.SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str, l_other} =>
          SOME (
            emitSwitchOnTermState (rt, st, arg,
              {l_var = l_var, l_atom = l_atom, l_int = l_int, l_float = l_float,
               l_list = l_list, l_str = l_str, l_other = l_other},
              jumpLbl, fail))

      | Wam.SwitchOnConst {arg, atoms, ints, default} =>
          SOME (
            emitDerefState (rt, st, arg, fn (d, st1) =>
              emitSwitchOnConst (rt, d, {atoms = atoms, ints = ints, default = default},
                fn l => jumpLbl (l, st1), fail)))

      | Wam.SwitchOnStruct {arg, table, default} =>
          SOME (
            emitDerefState (rt, st, arg, fn (d, st1) =>
              emitSwitchOnStruct (rt, d, {table = table, default = default},
                fn l => jumpLbl (l, setStateTerm (st1, arg, d, SOME KTNonVar)), fail)))

      | Wam.BranchBool (r, lTrue, lFalse) =>
          SOME (
            useReg (rt, st, r, fn (a, st1) =>
              emitBranchBool (rt, a, fn () => jumpLbl (lTrue, st1), fn () => jumpLbl (lFalse, st1))))

      | Wam.Trust lbl => SOME (jumpLbl (lbl, st))
      | Wam.Jump lbl => SOME (jumpLbl (lbl, st))
      | _ => NONE
    end

  fun splitUnboxedArgs (mask : bool list, xs : 'a list) : 'a list * 'a list =
    let
      fun go ([], [], ins, outs) = (List.rev ins, List.rev outs)
        | go (true :: ms, x :: xs', ins, outs) = go (ms, xs', ins, x :: outs)
        | go (false :: ms, x :: xs', ins, outs) = go (ms, xs', x :: ins, outs)
        | go (_, _, ins, outs) = (List.rev ins, List.rev outs)
    in
      go (mask, xs, [], [])
    end

  fun regsDisjointAndDistinct (inRegs : int list, outRegs : int list) : bool =
    let
      fun mem (x, []) = false
        | mem (x, y :: ys) = x = y orelse mem (x, ys)
      fun noDup [] = true
        | noDup (x :: xs) = not (mem (x, xs)) andalso noDup xs
    in
      noDup outRegs andalso List.all (fn r => not (mem (r, inRegs))) outRegs
    end

  fun unboxedResType (termTy : Ty.ty, det : Wam.det, outCount : int) : Ty.ty =
    let
      val outTys = List.tabulate (outCount, fn _ => termTy)
    in
      case det of
        Wam.Det =>
          (case outTys of
             [t] => t
           | ts => Ty.tuple ts)
      | _ => Ty.tuple (Ty.bool :: outTys)
    end

  fun packUnboxedInArgs (cx : ctx, inAtoms : M.atom list, k : M.atom list -> M.exp) : M.exp =
    let val termTy = #termTy (#tt (#rt cx)) in
      case inAtoms of
        [] => k [M.Unit]
      | _ =>
          if List.length inAtoms > maxDirectArity then
            emitVector (termTy, aGlob (#gNilAtom (#rt cx)), inAtoms, fn v => k [v])
          else
            k inAtoms
    end

  (* ---- CPS Lowering for a general procedure ---- *)

  type b0_state = (M.atom * M.atom * M.atom) option (* (b0_fk, b0_mark, b0_gen) *)

  fun lowerProcCps (cx : ctx, proc : Wam.proc, entryStamp : int) : M.fundef list =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
      val bindRefTy = Ty.refTy (#bindingTy (#tt rt))
      val ct = #ct rt
      val usesB0 = procUsesB0 proc
      val liveMap = computeLiveness proc
      val blockFuns = computeBlockFuns proc
      val bmap =
        List.foldl (fn (b : Wam.block, m) => IntMap.insert (m, #label b, b)) IntMap.empty (#blocks proc)
      fun liveOf l = case IntMap.find (liveMap, l) of SOME rs => rs | NONE => []
      fun blockOf l =
        case IntMap.find (bmap, l) of
          SOME b => b
        | NONE => raise LowerError ("missing block " ^ Int.toString l ^ " in " ^ Wam.piToString (#pi proc))

      (* Allocate a Mid.Funs stamp for each shared / cyclic block *)
      val blockFunStamps : int IntMap.map =
        IntMap.foldli (fn (l, (), m) => IntMap.insert (m, l, fresh ())) IntMap.empty blockFuns

      fun packLive (rs : int list) : bool =
        List.length rs + (if usesB0 then 5 else 2) > maxDirectArity

      fun emitFlush (fk : M.atom, body : M.atom -> M.exp) : M.exp =
        if isSome (#wakeupHook (#opts cx)) orelse isSome (#plSupport cx) then
          mkFun1 (NONE, fkTy, Ty.unit, body, fn contSk =>
            let1 (Ty.bool, appG (#fHasWakeups rt, [M.Unit]), fn hasW =>
              M.If (hasW,
                M.Return (appG (#fFlushWakeups rt, [contSk, fk])),
                M.Return (app1 (contSk, fk)))))
        else
          mkJoin0 ([], fn () => body fk, fn jAfter =>
            let1 (Ty.bool, appG (#fHasWakeups rt, [M.Unit]), fn hasW =>
              M.If (hasW,
                letU (appG (#fClearWakeups rt, [M.Unit]), M.Jump (jAfter, [])),
                M.Jump (jAfter, []))))

      fun callBlock (visiting : unit IntMap.map, lbl : int, st : reg_state,
                     sk : M.atom, fk : M.atom, b0 : b0_state) : M.exp =
        case IntMap.find (blockFunStamps, lbl) of
          SOME bfStamp =>
            let
              val live = liveOf lbl
            in
              flushStateLive (rt, st, live, fn env =>
                let
                  val liveAtoms = List.map (fn r => regGet (env, rt, r)) live
                  val b0Atoms =
                    case b0 of
                      SOME (bfk, bm, bg) => [bfk, bm, bg]
                    | NONE => []
                in
                  if packLive live then
                    emitVector (termTy, aGlob (#gNilAtom rt), liveAtoms, fn vec =>
                      M.Return (appG (bfStamp, vec :: b0Atoms @ [sk, fk])))
                  else
                    M.Return (appG (bfStamp, liveAtoms @ b0Atoms @ [sk, fk]))
                end)
            end
        | NONE =>
            if IntMap.member (visiting, lbl) then
              raise LowerError ("unexpected cycle at non-fun block " ^ Int.toString lbl)
            else
              lowerInstrs (IntMap.insert (visiting, lbl, ()), #instrs (blockOf lbl), st, sk, fk, b0)

      and lowerInstrs (visiting, instrs, st, sk, fk, b0) : M.exp =
        let
          fun fail () = M.Return (app1 (fk, M.Unit))
          fun jumpLbl (l, st') = callBlock (visiting, l, st', sk, fk, b0)
        in
          case instrs of
            [] => fail ()
          | ins :: rest =>
              let
                fun cont (st', fk') = lowerInstrs (visiting, rest, st', sk, fk', b0)
              in
                case emitBasicStateInstr (cx, ins, st, fn st' => cont (st', fk), jumpLbl, fail,
                                            fn ball => M.Return (appG (#fDoThrow rt, [ball]))) of
                    SOME exp => exp
                  | NONE =>
                      case ins of
                        Wam.Try (bodyLbl, altLbl) =>
                          emitChoice (visiting, bodyLbl, altLbl, st, sk, fk, b0)

                      | Wam.Retry (bodyLbl, altLbl) =>
                          emitChoice (visiting, bodyLbl, altLbl, st, sk, fk, b0)

                      | Wam.GetLevel dst =>
                          (case b0 of
                             SOME (b0Fk, b0Mark, b0Gen) =>
                               (case #plSupport cx of
                                  NONE =>
                                    mkConN (0, #cutTy ct, [fkTy, Ty.int, Ty.int], [b0Fk, b0Mark, b0Gen], fn cutVal =>
                                      let1 (Ty.int, appG (#fAllocCut rt, [cutVal]), fn cid =>
                                        mkConN (tagBlob, termTy, [Ty.int, Ty.int], [cInt PlTerm.blobCut, cid], fn blob =>
                                          cont (setStateTerm (st, dst, blob, SOME (KTExact tagBlob)), fk))))
                                | SOME ps =>
                                    let1 (Ty.int, appG (#rtAllocCut ps, [b0Fk]), fn cid =>
                                      let1 (termTy, M.Con (tagFix, termTy, cid), fn ct' =>
                                        let1 (termTy, M.Con (tagFix, termTy, b0Mark), fn mt =>
                                          let1 (termTy, M.Con (tagFix, termTy, b0Gen), fn gt =>
                                            mkConN (tagList, termTy, [termTy, termTy], [mt, gt], fn p2 =>
                                              mkConN (tagList, termTy, [termTy, termTy], [ct', p2], fn spec =>
                                                letU (appG (#rtSetCutMeta ps, [spec]),
                                                  mkConN (tagBlob, termTy, [Ty.int, Ty.int], [cInt PlTerm.blobCut, cid], fn blob =>
                                                    cont (setStateTerm (st, dst, blob, SOME (KTExact tagBlob)), fk))))))))))
                           | NONE => raise LowerError "GetLevel without b0 state")

                      | Wam.Cut r =>
                          emitFlush (fk, fn fk' =>
                            emitDerefState (rt, st, r, fn (d, st1) =>
                              M.Case (d, [
                                (tagBlob,
                                 decon2 (tagBlob, termTy, [Ty.int, Ty.int], d, fn (_, cid) =>
                                   let1 (#cutTy ct, appG (#fLookupCut rt, [cid]), fn cutVal =>
                                     decon3 (0, #cutTy ct, [fkTy, Ty.int, Ty.int], cutVal, fn (tFk, tMark, tGen) =>
                                       letU (appG (#fTidyTrail rt, [tMark, tGen]),
                                         cont (st1, tFk))))))
                              ], SOME (M.Return (app1 (fk', M.Unit))))))

                      | Wam.NeckCut =>
                          (case b0 of
                             SOME (b0Fk, b0Mark, b0Gen) =>
                               emitFlush (fk, fn _ =>
                                 letU (appG (#fTidyTrail rt, [b0Mark, b0Gen]),
                                   cont (st, b0Fk)))
                           | NONE => raise LowerError "NeckCut without b0 state")

                      | Wam.Call (callee, argRegs, contLbl) =>
                          let
                            val pe = lookupProc (cx, callee)
                          in
                            useRegs (rt, st, argRegs, fn (argAtoms, st1) =>
                              emitFlush (fk, fn fk' =>
                                mkFun1 (NONE, fkTy, Ty.unit, fn fkCont =>
                                  callBlock (visiting, contLbl, invalidateState st1, sk, fkCont, b0),
                                fn skCont =>
                                  emitPackArgs (cx, #arity pe, argAtoms, fn callArgs =>
                                    M.Return (appG (#cpsStamp pe, callArgs @ [skCont, fk']))))))
                          end

                      | Wam.Execute (callee, argRegs) =>
                          let
                            val pe = lookupProc (cx, callee)
                          in
                            useRegs (rt, st, argRegs, fn (argAtoms, _) =>
                              emitFlush (fk, fn fk' =>
                                emitPackArgs (cx, #arity pe, argAtoms, fn callArgs =>
                                  M.Return (appG (#cpsStamp pe, callArgs @ [sk, fk'])))))
                          end

                      | Wam.Proceed =>
                          if isSome (#wakeupHook (#opts cx)) orelse isSome (#plSupport cx) then
                            let1 (Ty.bool, appG (#fHasWakeups rt, [M.Unit]), fn hasW =>
                              M.If (hasW,
                                M.Return (appG (#fFlushWakeups rt, [sk, fk])),
                                M.Return (app1 (sk, fk))))
                          else
                            let1 (Ty.bool, appG (#fHasWakeups rt, [M.Unit]), fn hasW =>
                              M.If (hasW,
                                letU (appG (#fClearWakeups rt, [M.Unit]), M.Return (app1 (sk, fk))),
                                M.Return (app1 (sk, fk))))

                      | Wam.Fail => fail ()

                      | Wam.DirectCall (callee, argRegs, dstOpt) =>
                          let
                            val pe = lookupProc (cx, callee)
                            val canUnbox =
                              case #unboxedStamp pe of
                                NONE => NONE
                              | SOME uStamp =>
                                  let
                                    val (inRegs, outRegs) = splitUnboxedArgs (#outMask pe, argRegs)
                                  in
                                    if regsDisjointAndDistinct (inRegs, outRegs)
                                       andalso List.all (fn r => isRegFreshVar (st, r)) outRegs
                                    then SOME (uStamp, inRegs, outRegs)
                                    else NONE
                                  end
                          in
                            emitFlush (fk, fn fk' =>
                              case canUnbox of
                                SOME (uStamp, inRegs, outRegs) =>
                                  useRegs (rt, st, inRegs, fn (inAtoms, stIn) =>
                                    let
                                      val stAfter = invalidateState stIn
                                      val outCount = List.length outRegs
                                      val uResTy = unboxedResType (termTy, #det pe, outCount)
                                      val outTys = List.tabulate (outCount, fn _ => termTy)
                                      val nilPad = List.tabulate (outCount, fn _ => aGlob (#gNilAtom rt))
                                      fun extractOutAtoms (resVal : M.atom, kOut : M.atom list -> M.exp) =
                                        let
                                          val baseOff = if #det pe = Wam.Det then 0 else 1
                                          fun go (i, acc) =
                                            if i >= outCount then kOut (List.rev acc)
                                            else if outCount = 1 andalso #det pe = Wam.Det then
                                              kOut [resVal]
                                            else
                                              let1 (termTy, M.Select (baseOff + i, resVal), fn v =>
                                                go (i + 1, v :: acc))
                                        in
                                          go (0, [])
                                        end
                                      fun bindOutAtoms (baseSt, [], []) = baseSt
                                        | bindOutAtoms (baseSt, rOut :: rsOut, v :: vs) =
                                            bindOutAtoms (setStateTerm (baseSt, rOut, v, NONE), rsOut, vs)
                                        | bindOutAtoms (baseSt, _, _) = baseSt
                                      fun runWithHandler (emitCall, onOkBody, onFailBody) =
                                        case #plSupport cx of
                                          SOME ps =>
                                            let1 (Ty.int, appG (#rtDirectDepth ps, [M.Unit]), fn dd0 =>
                                              let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, dd0, cInt 1), fn dd1 =>
                                                let
                                                  val invokeRefTy = Ty.refTy (Ty.arrow (termTy, Ty.unit))
                                                  val ballRefTy = Ty.refTy termTy
                                                  val dummyInv = fresh ()
                                                  val dummyInvDef : M.fundef = {
                                                    name = dummyInv, label = NONE, place = NONE, tyvars = [],
                                                    params = [(fresh (), termTy)], result = Ty.unit,
                                                    body = M.Return (M.Atom M.Unit)
                                                  }
                                                in
                                                  M.Fun ([dummyInvDef],
                                                    let1 (invokeRefTy, prim1 ("ref_new", Ty.arrow (termTy, Ty.unit), invokeRefTy, aVar dummyInv), fn invRef =>
                                                      let1 (ballRefTy, prim1 ("ref_new", termTy, ballRefTy, aGlob (#gNilAtom rt)), fn ballRef =>
                                                        mkJoin (Ty.int :: outTys, fn args =>
                                                          let
                                                            val status = List.hd args
                                                            val outVals = List.tl args
                                                          in
                                                            M.Case (status, [
                                                              (1, onOkBody outVals),
                                                              (0, onFailBody)
                                                            ], SOME (
                                                              let1 (Ty.arrow (termTy, Ty.unit), prim1 ("ref_get", invokeRefTy, Ty.arrow (termTy, Ty.unit), invRef), fn inv =>
                                                                let1 (termTy, prim1 ("ref_get", ballRefTy, termTy, ballRef), fn ball =>
                                                                  M.Return (app1 (inv, ball))))))
                                                          end,
                                                        fn jDone =>
                                                          let val exV = fresh () in
                                                            M.Handle (
                                                              letU (appG (#rtSetDirectDepth ps, [dd1]), emitCall (dd0, jDone)),
                                                              exV,
                                                              letU (appG (#rtSetDirectDepth ps, [dd0]),
                                                                let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                                                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 2), fn isF =>
                                                                    M.If (isF, M.Jump (jDone, cInt 0 :: nilPad),
                                                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 4), fn isE =>
                                                                        M.If (isE,
                                                                          let1 (Ty.int, appG (#rtEscapeCdd ps, [aVar exV]), fn cdd =>
                                                                            let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, dd0, cdd), fn keepU =>
                                                                              M.If (keepU, M.Raise (aVar exV),
                                                                                let1 (Ty.arrow (termTy, Ty.unit), appG (#rtEscapeInvoke ps, [aVar exV]), fn inv =>
                                                                                  let1 (termTy, appG (#rtEscapeBall ps, [aVar exV]), fn ball =>
                                                                                    letU (prim2 ("ref_set", invokeRefTy, Ty.arrow (termTy, Ty.unit), Ty.unit, invRef, inv),
                                                                                      letU (prim2 ("ref_set", ballRefTy, termTy, Ty.unit, ballRef, ball),
                                                                                        M.Jump (jDone, cInt 2 :: nilPad)))))))),
                                                                          M.Raise (aVar exV))))))))
                                                          end))))
                                                end))
                                        | NONE =>
                                            let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gDirectDepth rt)), fn dd0 =>
                                              let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, dd0, cInt 1), fn dd1 =>
                                                let
                                                  val escapePayloadTy = Ty.tuple [Ty.int, Ty.arrow (termTy, Ty.unit), termTy]
                                                  val invokeRefTy = Ty.refTy (Ty.arrow (termTy, Ty.unit))
                                                  val ballRefTy = Ty.refTy termTy
                                                  val dummyInv = fresh ()
                                                  val dummyInvDef : M.fundef = {
                                                    name = dummyInv, label = NONE, place = NONE, tyvars = [],
                                                    params = [(fresh (), termTy)], result = Ty.unit,
                                                    body = M.Return (M.Atom M.Unit)
                                                  }
                                                in
                                                  M.Fun ([dummyInvDef],
                                                    let1 (invokeRefTy, prim1 ("ref_new", Ty.arrow (termTy, Ty.unit), invokeRefTy, aVar dummyInv), fn invRef =>
                                                      let1 (ballRefTy, prim1 ("ref_new", termTy, ballRefTy, aGlob (#gNilAtom rt)), fn ballRef =>
                                                        mkJoin (Ty.int :: outTys, fn args =>
                                                          let
                                                            val status = List.hd args
                                                            val outVals = List.tl args
                                                          in
                                                            M.Case (status, [
                                                              (1, onOkBody outVals),
                                                              (0, onFailBody)
                                                            ], SOME (
                                                              let1 (Ty.arrow (termTy, Ty.unit), prim1 ("ref_get", invokeRefTy, Ty.arrow (termTy, Ty.unit), invRef), fn inv =>
                                                                let1 (termTy, prim1 ("ref_get", ballRefTy, termTy, ballRef), fn ball =>
                                                                  M.Return (app1 (inv, ball))))))
                                                          end,
                                                        fn jDone =>
                                                          let val exV = fresh () in
                                                            M.Handle (
                                                              letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd1),
                                                                emitCall (dd0, jDone)),
                                                              exV,
                                                              letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0),
                                                                let1 (Ty.exnCon, M.ExnCon (aVar exV), fn econ =>
                                                                  let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, econ, aGlob (#gExnDirectFail rt)), fn isF =>
                                                                    M.If (isF, M.Jump (jDone, cInt 0 :: nilPad),
                                                                      let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, econ, aGlob (#gExnDirectEscape rt)), fn isE =>
                                                                        M.If (isE,
                                                                          let1 (escapePayloadTy, M.ExnArg (escapePayloadTy, aVar exV), fn ep =>
                                                                            let1 (Ty.int, M.Select (0, ep), fn cdd =>
                                                                              let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, dd0, cdd), fn keepU =>
                                                                                M.If (keepU, M.Raise (aVar exV),
                                                                                  let1 (Ty.arrow (termTy, Ty.unit), M.Select (1, ep), fn inv =>
                                                                                    let1 (termTy, M.Select (2, ep), fn ball =>
                                                                                      letU (prim2 ("ref_set", invokeRefTy, Ty.arrow (termTy, Ty.unit), Ty.unit, invRef, inv),
                                                                                        letU (prim2 ("ref_set", ballRefTy, termTy, Ty.unit, ballRef, ball),
                                                                                          M.Jump (jDone, cInt 2 :: nilPad))))))))),
                                                                          M.Raise (aVar exV))))))))
                                                          end))))
                                                end))
                                      fun emitCallUnboxed (dd0, jDone) =
                                        packUnboxedInArgs (cx, inAtoms, fn uArgs =>
                                          let1 (uResTy, appG (uStamp, uArgs), fn uRes =>
                                            let
                                              val setDd =
                                                case #plSupport cx of
                                                  SOME ps => appG (#rtSetDirectDepth ps, [dd0])
                                                | NONE => prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0)
                                            in
                                              letU (setDd,
                                                case #det pe of
                                                  Wam.Det =>
                                                    extractOutAtoms (uRes, fn outVals =>
                                                      M.Jump (jDone, cInt 1 :: outVals))
                                                | _ =>
                                                    let1 (Ty.bool, M.Select (0, uRes), fn ok =>
                                                      M.If (ok,
                                                        extractOutAtoms (uRes, fn outVals =>
                                                          M.Jump (jDone, cInt 1 :: outVals)),
                                                        M.Jump (jDone, cInt 0 :: nilPad))))
                                            end))
                                      fun allocFailFreshVars (n, acc, k) =
                                        if n <= 0 then k (List.rev acc)
                                        else
                                          let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn fv =>
                                            allocFailFreshVars (n - 1, fv :: acc, k))
                                    in
                                      case dstOpt of
                                        SOME dst =>
                                          mkJoin (termTy :: outTys, fn args =>
                                            let
                                              val resAtom = List.hd args
                                              val outVals = List.tl args
                                              val stOut = bindOutAtoms (stAfter, outRegs, outVals)
                                            in
                                              cont (setStateTerm (stOut, dst, resAtom, SOME (KTExact tagAtom)), fk')
                                            end,
                                          fn jDst =>
                                            let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                              let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                                let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                                                  runWithHandler (
                                                    emitCallUnboxed,
                                                    fn outVals => M.Jump (jDst, aGlob (#gTrueAtom rt) :: outVals),
                                                    letU (appG (#fTrailUndo rt, [mark]),
                                                      letU (appG (#fSolverRestore rt, [smark]),
                                                        letU (appG (#fClearWakeups rt, [M.Unit]),
                                                          allocFailFreshVars (outCount, [], fn fvs =>
                                                            M.Jump (jDst, aGlob (#gFalseAtom rt) :: fvs))))))))))
                                      | NONE =>
                                          runWithHandler (
                                            emitCallUnboxed,
                                            fn outVals => cont (bindOutAtoms (stAfter, outRegs, outVals), fk'),
                                            M.Return (app1 (fk', M.Unit)))
                                    end)
                              | NONE =>
                                  useRegs (rt, st, argRegs, fn (argAtoms, st1) =>
                                    let val stAfter = invalidateState st1 in
                                      case #directStamp pe of
                                        SOME dStamp =>
                                          let
                                            fun runDirectWithHandler (afterOk : M.exp, afterFail : M.exp) =
                                              case #plSupport cx of
                                                SOME ps =>
                                                  let1 (Ty.int, appG (#rtDirectDepth ps, [M.Unit]), fn dd0 =>
                                                    let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, dd0, cInt 1), fn dd1 =>
                                                      let
                                                        val invokeRefTy = Ty.refTy (Ty.arrow (termTy, Ty.unit))
                                                        val ballRefTy = Ty.refTy termTy
                                                        val dummyInv = fresh ()
                                                        val dummyInvDef : M.fundef = {
                                                          name = dummyInv, label = NONE, place = NONE, tyvars = [],
                                                          params = [(fresh (), termTy)], result = Ty.unit,
                                                          body = M.Return (M.Atom M.Unit)
                                                        }
                                                      in
                                                        M.Fun ([dummyInvDef],
                                                          let1 (invokeRefTy, prim1 ("ref_new", Ty.arrow (termTy, Ty.unit), invokeRefTy, aVar dummyInv), fn invRef =>
                                                            let1 (ballRefTy, prim1 ("ref_new", termTy, ballRefTy, aGlob (#gNilAtom rt)), fn ballRef =>
                                                              mkJoin1 ([Ty.int], fn status =>
                                                                M.Case (status, [
                                                                  (1, afterOk),
                                                                  (0, afterFail)
                                                                ], SOME (
                                                                  let1 (Ty.arrow (termTy, Ty.unit), prim1 ("ref_get", invokeRefTy, Ty.arrow (termTy, Ty.unit), invRef), fn inv =>
                                                                    let1 (termTy, prim1 ("ref_get", ballRefTy, termTy, ballRef), fn ball =>
                                                                      M.Return (app1 (inv, ball)))))),
                                                              fn jDone =>
                                                                let val exV = fresh () in
                                                                  M.Handle (
                                                                    letU (appG (#rtSetDirectDepth ps, [dd1]),
                                                                      emitPackDirectArgs (cx, #arity pe, argAtoms, fn dArgs =>
                                                                        case #det pe of
                                                                          Wam.Det =>
                                                                            letU (appG (dStamp, dArgs),
                                                                              letU (appG (#rtSetDirectDepth ps, [dd0]),
                                                                                M.Jump (jDone, [cInt 1])))
                                                                        | _ =>
                                                                            let1 (Ty.bool, appG (dStamp, dArgs), fn ok =>
                                                                              letU (appG (#rtSetDirectDepth ps, [dd0]),
                                                                                M.If (ok, M.Jump (jDone, [cInt 1]), M.Jump (jDone, [cInt 0])))))),
                                                                    exV,
                                                                    letU (appG (#rtSetDirectDepth ps, [dd0]),
                                                                      let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                                                                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 2), fn isF =>
                                                                          M.If (isF, M.Jump (jDone, [cInt 0]),
                                                                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 4), fn isE =>
                                                                              M.If (isE,
                                                                                let1 (Ty.int, appG (#rtEscapeCdd ps, [aVar exV]), fn cdd =>
                                                                                  let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, dd0, cdd), fn keepU =>
                                                                                    M.If (keepU, M.Raise (aVar exV),
                                                                                      let1 (Ty.arrow (termTy, Ty.unit), appG (#rtEscapeInvoke ps, [aVar exV]), fn inv =>
                                                                                        let1 (termTy, appG (#rtEscapeBall ps, [aVar exV]), fn ball =>
                                                                                          letU (prim2 ("ref_set", invokeRefTy, Ty.arrow (termTy, Ty.unit), Ty.unit, invRef, inv),
                                                                                            letU (prim2 ("ref_set", ballRefTy, termTy, Ty.unit, ballRef, ball),
                                                                                              M.Jump (jDone, [cInt 2])))))))),
                                                                                M.Raise (aVar exV))))))))
                                                                end))))
                                                      end))
                                              | NONE =>
                                                  let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gDirectDepth rt)), fn dd0 =>
                                                    let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, dd0, cInt 1), fn dd1 =>
                                                      let
                                                        val escapePayloadTy = Ty.tuple [Ty.int, Ty.arrow (termTy, Ty.unit), termTy]
                                                        val invokeRefTy = Ty.refTy (Ty.arrow (termTy, Ty.unit))
                                                        val ballRefTy = Ty.refTy termTy
                                                        val dummyInv = fresh ()
                                                        val dummyInvDef : M.fundef = {
                                                          name = dummyInv, label = NONE, place = NONE, tyvars = [],
                                                          params = [(fresh (), termTy)], result = Ty.unit,
                                                          body = M.Return (M.Atom M.Unit)
                                                        }
                                                      in
                                                        M.Fun ([dummyInvDef],
                                                          let1 (invokeRefTy, prim1 ("ref_new", Ty.arrow (termTy, Ty.unit), invokeRefTy, aVar dummyInv), fn invRef =>
                                                            let1 (ballRefTy, prim1 ("ref_new", termTy, ballRefTy, aGlob (#gNilAtom rt)), fn ballRef =>
                                                              mkJoin1 ([Ty.int], fn status =>
                                                                M.Case (status, [
                                                                  (1, afterOk),
                                                                  (0, afterFail)
                                                                ], SOME (
                                                                  let1 (Ty.arrow (termTy, Ty.unit), prim1 ("ref_get", invokeRefTy, Ty.arrow (termTy, Ty.unit), invRef), fn inv =>
                                                                    let1 (termTy, prim1 ("ref_get", ballRefTy, termTy, ballRef), fn ball =>
                                                                      M.Return (app1 (inv, ball)))))),
                                                              fn jDone =>
                                                                let val exV = fresh () in
                                                                  M.Handle (
                                                                    letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd1),
                                                                      emitPackDirectArgs (cx, #arity pe, argAtoms, fn dArgs =>
                                                                        case #det pe of
                                                                          Wam.Det =>
                                                                            letU (appG (dStamp, dArgs),
                                                                              letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0),
                                                                                M.Jump (jDone, [cInt 1])))
                                                                        | _ =>
                                                                            let1 (Ty.bool, appG (dStamp, dArgs), fn ok =>
                                                                              letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0),
                                                                                M.If (ok, M.Jump (jDone, [cInt 1]), M.Jump (jDone, [cInt 0])))))),
                                                                    exV,
                                                                    letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0),
                                                                      let1 (Ty.exnCon, M.ExnCon (aVar exV), fn econ =>
                                                                        let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, econ, aGlob (#gExnDirectFail rt)), fn isF =>
                                                                          M.If (isF, M.Jump (jDone, [cInt 0]),
                                                                            let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, econ, aGlob (#gExnDirectEscape rt)), fn isE =>
                                                                              M.If (isE,
                                                                                let1 (escapePayloadTy, M.ExnArg (escapePayloadTy, aVar exV), fn ep =>
                                                                                  let1 (Ty.int, M.Select (0, ep), fn cdd =>
                                                                                    let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, dd0, cdd), fn keepU =>
                                                                                      M.If (keepU, M.Raise (aVar exV),
                                                                                        let1 (Ty.arrow (termTy, Ty.unit), M.Select (1, ep), fn inv =>
                                                                                          let1 (termTy, M.Select (2, ep), fn ball =>
                                                                                            letU (prim2 ("ref_set", invokeRefTy, Ty.arrow (termTy, Ty.unit), Ty.unit, invRef, inv),
                                                                                              letU (prim2 ("ref_set", ballRefTy, termTy, Ty.unit, ballRef, ball),
                                                                                                M.Jump (jDone, [cInt 2]))))))))),
                                                                                M.Raise (aVar exV))))))))
                                                                end))))
                                                      end))
                                          in
                                            case dstOpt of
                                              SOME dst =>
                                                mkJoin1 ([termTy], fn resAtom => cont (setStateTerm (stAfter, dst, resAtom, SOME (KTExact tagAtom)), fk'), fn jDst =>
                                                  let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                                    let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                                      let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                                                        runDirectWithHandler (
                                                          M.Jump (jDst, [aGlob (#gTrueAtom rt)]),
                                                          letU (appG (#fTrailUndo rt, [mark]),
                                                            letU (appG (#fSolverRestore rt, [smark]),
                                                              letU (appG (#fClearWakeups rt, [M.Unit]),
                                                                M.Jump (jDst, [aGlob (#gFalseAtom rt)])))))))))
                                            | NONE =>
                                                runDirectWithHandler (
                                                  cont (stAfter, fk'),
                                                  M.Return (app1 (fk', M.Unit)))
                                          end
                                      | NONE =>
                                          mkFun1 (NONE, fkTy, Ty.unit, fn fkNext =>
                                            let
                                              val st' = case dstOpt of SOME d => setStateTerm (stAfter, d, aGlob (#gTrueAtom rt), SOME (KTExact tagAtom)) | NONE => stAfter
                                            in cont (st', fkNext) end,
                                          fn skOne =>
                                            emitPackArgs (cx, #arity pe, argAtoms, fn callArgs =>
                                              M.Return (appG (#cpsStamp pe, callArgs @ [skOne, fk']))))
                                    end))
                          end

                | Wam.Catch (bodyLbl, ballReg, handlerLbl) =>
                    flushStateLive (rt, st, liveOf bodyLbl @ liveOf handlerLbl, fn env0 =>
                      let val st0 = regStateFromEnv env0 in
                        emitFlush (fk, fn fk' =>
                          case #plSupport cx of
                            SOME ps =>
                              let1 (Ty.int, appG (#rtCatchCpsPush ps, [fk']), fn cid =>
                                let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                  let1 (Ty.int, appG (#fCpGen rt, [M.Unit]), fn catchGen =>
                                    mkFun1 (NONE, termTy, Ty.unit, fn ballVal =>
                                      let1 (fkTy, appG (#rtCatchHFk ps, [M.Unit]), fn hFk =>
                                        let1 (Ty.bool, appG (#rtCatchReanc ps, [M.Unit]), fn isReanc =>
                                          let val stH = setStateTerm (st0, ballReg, ballVal, NONE) in
                                            case b0 of
                                              NONE =>
                                                callBlock (visiting, handlerLbl, stH, sk, hFk, NONE)
                                            | SOME (b0Fk, b0Mark, b0Gen) =>
                                                mkJoin3 ([fkTy, Ty.int, Ty.int], fn (hbFk, hbMark, hbGen) =>
                                                  callBlock (visiting, handlerLbl, stH, sk, hFk, SOME (hbFk, hbMark, hbGen)),
                                                fn jH =>
                                                  M.If (isReanc,
                                                    let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn hm =>
                                                      let1 (Ty.int, appG (#fCpGen rt, [M.Unit]), fn hg =>
                                                        M.Jump (jH, [hFk, hm, hg]))),
                                                    M.Jump (jH, [b0Fk, b0Mark, b0Gen])))
                                          end)),
                                    fn invokeHandler =>
                                      letU (appG (#rtCatchSetInvoke ps, [invokeHandler]),
                                        mkFun1 (NONE, fkTy, Ty.unit, fn fkEnd =>
                                          let1 (fkTy, appG (#rtCatchSaveAndRemove ps, [cid]), fn restoreC =>
                                            mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                              letU (app1 (restoreC, M.Unit), M.Return (app1 (fkEnd, M.Unit))),
                                            fn fkRestore => M.Return (app1 (sk, fkRestore)))),
                                        fn bodySk =>
                                          mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                            letU (appG (#rtCatchRemove ps, [cid]), M.Return (app1 (fk', M.Unit))),
                                          fn bodyFk =>
                                            let val b0Body = if usesB0 then SOME (bodyFk, mark, catchGen) else NONE
                                            in callBlock (visiting, bodyLbl, st0, bodySk, bodyFk, b0Body) end)))))))
                          | NONE =>
                              let1 (Ty.list (#catcherTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), aGlob (#gCatchers rt)), fn prevC =>
                            let1 (Ty.list (#promptTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), aGlob (#gPrompts rt)), fn prevP =>
                              let1 (Ty.list (#delimTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), aGlob (#gDelims rt)), fn prevD =>
                                let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                  let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                    let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn catchGen =>
                                      let1 (Ty.int, appG (#fAllocId rt, [M.Unit]), fn cid =>
                                        let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gDirectDepth rt)), fn dd =>
                                          mkFun1 (NONE, Ty.tuple [termTy, fkTy, Ty.bool], Ty.unit, fn triple =>
                                            let1 (termTy, M.Select (0, triple), fn ballVal =>
                                              let1 (fkTy, M.Select (1, triple), fn hFk =>
                                                let1 (Ty.bool, M.Select (2, triple), fn isReanc =>
                                                  let val stH = setStateTerm (st0, ballReg, ballVal, NONE) in
                                                    case b0 of
                                                      NONE =>
                                                        callBlock (visiting, handlerLbl, stH, sk, hFk, NONE)
                                                    | SOME (b0Fk, b0Mark, b0Gen) =>
                                                        mkJoin3 ([fkTy, Ty.int, Ty.int], fn (hbFk, hbMark, hbGen) =>
                                                          callBlock (visiting, handlerLbl, stH, sk, hFk, SOME (hbFk, hbMark, hbGen)),
                                                        fn jH =>
                                                          M.If (isReanc,
                                                            let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn hm =>
                                                              let1 (Ty.int, appG (#fCpGen rt, [M.Unit]), fn hg =>
                                                                M.Jump (jH, [hFk, hm, hg]))),
                                                            M.Jump (jH, [b0Fk, b0Mark, b0Gen])))
                                                  end))),
                                          fn invokeHandler =>
                                            mkConN (0, #catcherTy ct,
                                                    [Ty.int, Ty.int, Ty.int, Ty.int, Ty.list (#catcherTy ct), Ty.list (#promptTy ct), Ty.list (#delimTy ct),
                                                     fkTy, Ty.bool, Ty.arrow (Ty.tuple [termTy, fkTy, Ty.bool], Ty.unit)],
                                                    [cid, mark, smark, dd, prevC, prevP, prevD, fk', cBool false, invokeHandler], fn entry =>
                                              mkFun1 (NONE, fkTy, Ty.unit, fn fkEnd =>
                                                let1 (Ty.list (#catcherTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), aGlob (#gCatchers rt)), fn beforePop =>
                                                  let1 (Ty.list (#catcherTy ct), appG (#fRemoveCatcher rt, [cid, beforePop]), fn popped =>
                                                    letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), popped),
                                                      mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                        letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), beforePop),
                                                          M.Return (app1 (fkEnd, M.Unit))),
                                                      fn fkRestore => M.Return (app1 (sk, fkRestore)))))),
                                              fn bodySk =>
                                                mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                  let1 (Ty.list (#catcherTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), aGlob (#gCatchers rt)), fn curC =>
                                                    let1 (Ty.list (#catcherTy ct), appG (#fRemoveCatcher rt, [cid, curC]), fn popped =>
                                                      letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), popped),
                                                        M.Return (app1 (fk', M.Unit))))),
                                                fn bodyFk =>
                                                  mkCons (#catcherTy ct, entry, prevC, fn nextC =>
                                                    letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), nextC),
                                                      let val b0Body = if usesB0 then SOME (bodyFk, mark, catchGen) else NONE
                                                      in callBlock (visiting, bodyLbl, st0, bodySk, bodyFk, b0Body) end)))))))))))))))
                      end)

                | Wam.Throw r =>
                    useReg (rt, st, r, fn (ball, _) =>
                      emitFlush (fk, fn _ => M.Return (appG (#fDoThrow rt, [ball]))))

                | Wam.Reset (bodyLbl, ballReg, contReg, afterLbl) =>
                    flushStateLive (rt, st, liveOf bodyLbl @ liveOf afterLbl, fn env0 =>
                      let val st0 = regStateFromEnv env0 in
                        emitFlush (fk, fn fk' =>
                          case #plSupport cx of
                            SOME ps =>
                              let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn trailBase =>
                                let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn solverBase =>
                                  let1 (Ty.int, appG (#fCpGen rt, [M.Unit]), fn curGen =>
                                    mkFun1 (NONE, fkTy, Ty.unit, fn fkEnd =>
                                      let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn freshBall =>
                                        let1 (termTy, M.Con (tagFix, termTy, cInt 0), fn zeroCont =>
                                          callBlock (visiting, afterLbl,
                                            setStateTerm (setStateTerm (st0, ballReg, freshBall, SOME (KTExact tagVar)), contReg, zeroCont, SOME (KTExact tagFix)),
                                            sk, fkEnd, b0))),
                                    fn onNormal =>
                                      let1 (Ty.int, appG (#rtResetBegin ps, [onNormal]), fn pid =>
                                        mkFun1 (NONE, termTy, Ty.unit, fn bVal =>
                                          let1 (termTy, appG (#rtShiftCont ps, [M.Unit]), fn cVal =>
                                            let1 (fkTy, appG (#rtShiftFk ps, [M.Unit]), fn fkShift =>
                                              callBlock (visiting, afterLbl,
                                                setStateTerm (setStateTerm (st0, ballReg, bVal, NONE), contReg, cVal, NONE),
                                                sk, fkShift, b0))),
                                        fn onShift =>
                                          letU (appG (#rtResetSetShift ps, [onShift]),
                                            mkFun1 (NONE, fkTy, Ty.unit, fn fkEnd =>
                                              let1 (skTy, appG (#rtResetEnd ps, [pid]), fn retSk =>
                                                let1 (fkTy, appG (#rtResetRestoreFn ps, [M.Unit]), fn restoreFn =>
                                                  mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                    letU (app1 (restoreFn, M.Unit), M.Return (app1 (fkEnd, M.Unit))),
                                                  fn fkRestore => M.Return (app1 (retSk, fkRestore))))),
                                            fn innerSk =>
                                              mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                letU (appG (#rtResetFail ps, [pid]),
                                                  letU (appG (#fTrailUndo rt, [trailBase]),
                                                    letU (appG (#fSolverRestore rt, [solverBase]),
                                                      M.Return (app1 (fk', M.Unit))))),
                                              fn innerFk =>
                                                let val b0Inner = if usesB0 then SOME (innerFk, trailBase, curGen) else NONE
                                                in callBlock (visiting, bodyLbl, st0, innerSk, innerFk, b0Inner) end)))))))))
                          | NONE =>
                              let1 (Ty.int, appG (#fAllocId rt, [M.Unit]), fn pid =>
                            let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn trailBase =>
                              let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn solverBase =>
                                let1 (Ty.int, appG (#fCpGen rt, [M.Unit]), fn curGen =>
                                let1 (Ty.list (#catcherTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), aGlob (#gCatchers rt)), fn baseCatchers =>
                                  mkFun1 (NONE, fkTy, Ty.unit, fn fkEnd =>
                                    let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn freshBall =>
                                      let1 (termTy, M.Con (tagFix, termTy, cInt 0), fn zeroCont =>
                                        callBlock (visiting, afterLbl,
                                          setStateTerm (setStateTerm (st0, ballReg, freshBall, SOME (KTExact tagVar)), contReg, zeroCont, SOME (KTExact tagFix)),
                                          sk, fkEnd, b0))),
                                  fn onNormal =>
                                    mkFun1 (NONE, Ty.tuple [termTy, termTy, fkTy], Ty.unit, fn triple =>
                                      let1 (termTy, M.Select (0, triple), fn bVal =>
                                        let1 (termTy, M.Select (1, triple), fn cVal =>
                                          let1 (fkTy, M.Select (2, triple), fn fkShift =>
                                            callBlock (visiting, afterLbl,
                                              setStateTerm (setStateTerm (st0, ballReg, bVal, NONE), contReg, cVal, NONE),
                                              sk, fkShift, b0)))),
                                    fn onShift =>
                                      mkConN (0, #promptTy ct,
                                              [Ty.int, Ty.int, Ty.list (#catcherTy ct), skTy, Ty.arrow (Ty.tuple [termTy, termTy, fkTy], Ty.unit)],
                                              [pid, trailBase, baseCatchers, onNormal, onShift], fn prompt =>
                                        mkFun1 (NONE, fkTy, Ty.unit, fn fkEnd =>
                                          let1 (Ty.list (#promptTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), aGlob (#gPrompts rt)), fn prevP =>
                                            let1 (Ty.list (#delimTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), aGlob (#gDelims rt)), fn prevD =>
                                              mkJoin0 ([], fn () =>
                                                let1 (Ty.tuple [Ty.bool, skTy, Ty.list (#delimTy ct), Ty.list (#delimTy ct)],
                                                      appG (#fPopDelim rt, [pid, prevD]), fn popped =>
                                                  let1 (skTy, M.Select (1, popped), fn retSk =>
                                                    let1 (Ty.list (#delimTy ct), M.Select (2, popped), fn above =>
                                                      let1 (Ty.list (#delimTy ct), M.Select (3, popped), fn below =>
                                                        let1 (Ty.list (#delimTy ct), appG (#fAppendDelims rt, [above, below]), fn nextD =>
                                                          letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), nextD),
                                                            mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                              letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), prevP),
                                                                letU (appG (#fSyncPromptDepth rt, [M.Unit]),
                                                                  letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), prevD),
                                                                    M.Return (app1 (fkEnd, M.Unit))))),
                                                            fn fkRestore => M.Return (app1 (retSk, fkRestore))))))))),
                                              fn jPopDelim =>
                                                M.Case (prevP, [
                                                  (Types.nilTag (), M.Jump (jPopDelim, [])),
                                                  (Types.consTag (),
                                                   decon2 (Types.consTag (), Ty.list (#promptTy ct), [#promptTy ct, Ty.list (#promptTy ct)], prevP, fn (pTop, ps) =>
                                                     decon5 (0, #promptTy ct,
                                                             [Ty.int, Ty.int, Ty.list (#catcherTy ct), skTy, Ty.arrow (Ty.tuple [termTy, termTy, fkTy], Ty.unit)],
                                                             pTop, fn (topPid, _, _, _, _) =>
                                                       let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, topPid, pid), fn same =>
                                                         M.If (same,
                                                           letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), ps),
                                                             letU (appG (#fSyncPromptDepth rt, [M.Unit]), M.Jump (jPopDelim, []))),
                                                           M.Jump (jPopDelim, []))))))
                                                ], NONE)))),
                                        fn innerSk =>
                                          mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                            let1 (Ty.list (#promptTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), aGlob (#gPrompts rt)), fn curP =>
                                              mkJoin0 ([], fn () =>
                                                let1 (Ty.list (#delimTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), aGlob (#gDelims rt)), fn curD =>
                                                  let1 (Ty.tuple [Ty.bool, skTy, Ty.list (#delimTy ct), Ty.list (#delimTy ct)],
                                                        appG (#fPopDelim rt, [pid, curD]), fn popped =>
                                                    let1 (Ty.bool, M.Select (0, popped), fn found =>
                                                      M.If (found,
                                                        let1 (Ty.list (#delimTy ct), M.Select (2, popped), fn above =>
                                                          let1 (Ty.list (#delimTy ct), M.Select (3, popped), fn below =>
                                                            let1 (Ty.list (#delimTy ct), appG (#fAppendDelims rt, [above, below]), fn nextD =>
                                                              letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), nextD),
                                                                letU (appG (#fTrailUndo rt, [trailBase]),
                                                                  letU (appG (#fSolverRestore rt, [solverBase]),
                                                                    M.Return (app1 (fk', M.Unit)))))))),
                                                        letU (appG (#fTrailUndo rt, [trailBase]),
                                                          letU (appG (#fSolverRestore rt, [solverBase]),
                                                            M.Return (app1 (fk', M.Unit)))))))),
                                              fn jDropD =>
                                                M.Case (curP, [
                                                  (Types.nilTag (), M.Jump (jDropD, [])),
                                                  (Types.consTag (),
                                                   decon2 (Types.consTag (), Ty.list (#promptTy ct), [#promptTy ct, Ty.list (#promptTy ct)], curP, fn (pTop, ps) =>
                                                     decon5 (0, #promptTy ct,
                                                             [Ty.int, Ty.int, Ty.list (#catcherTy ct), skTy, Ty.arrow (Ty.tuple [termTy, termTy, fkTy], Ty.unit)],
                                                             pTop, fn (topPid, _, _, _, _) =>
                                                       let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, topPid, pid), fn same =>
                                                         M.If (same,
                                                           letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), ps),
                                                             letU (appG (#fSyncPromptDepth rt, [M.Unit]), M.Jump (jDropD, []))),
                                                           M.Jump (jDropD, []))))))
                                                ], NONE))),
                                          fn innerFk =>
                                            let1 (Ty.list (#promptTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), aGlob (#gPrompts rt)), fn oldP =>
                                              mkCons (#promptTy ct, prompt, oldP, fn newP =>
                                                letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), newP),
                                                  letU (appG (#fSyncPromptDepth rt, [M.Unit]),
                                                    let1 (Ty.list (#delimTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), aGlob (#gDelims rt)), fn oldD =>
                                                      let1 (#delimTy ct, M.Tuple [pid, onNormal], fn de =>
                                                        mkCons (#delimTy ct, de, oldD, fn newD =>
                                                          letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), newD),
                                                            let val b0Inner = if usesB0 then SOME (innerFk, trailBase, curGen) else NONE
                                                            in callBlock (visiting, bodyLbl, st0, innerSk, innerFk, b0Inner) end)))))))))))))))))))
                      end)

                | Wam.Shift rBall =>
                    emitDerefState (rt, st, rBall, fn (ballVal, st1) =>
                      let val stAfter = invalidateState st1 in
                        emitFlush (fk, fn fk' =>
                          case #plSupport cx of
                            SOME ps =>
                              let1 (Ty.bool, appG (#rtShiftBegin ps, [M.Unit]), fn hasPrompt =>
                                M.If (hasPrompt,
                                  mkFun1 (NONE, fkTy, Ty.unit, fn resumeFk =>
                                    if usesB0 then
                                      let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn rMark =>
                                        let1 (Ty.int, appG (#fCpGen rt, [M.Unit]), fn rGen =>
                                          lowerInstrs (visiting, rest, stAfter, sk, resumeFk, SOME (resumeFk, rMark, rGen))))
                                    else
                                      lowerInstrs (visiting, rest, stAfter, sk, resumeFk, NONE),
                                  fn runCont =>
                                    let1 (Ty.int, appG (#rtShiftCommit ps, [runCont]), fn _ =>
                                      let1 (Ty.arrow (termTy, Ty.unit), appG (#rtShiftFinish ps, [fk']), fn onShift =>
                                        M.Return (app1 (onShift, ballVal))))),
                                  let1 (termTy, appG (#fMakeShiftError rt, [ballVal]), fn err =>
                                    M.Return (appG (#fDoThrow rt, [err])))))
                          | NONE =>
                              let1 (Ty.list (#promptTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), aGlob (#gPrompts rt)), fn prevP =>
                            M.Case (prevP, [
                              (Types.nilTag (),
                               let1 (termTy, appG (#fMakeShiftError rt, [ballVal]), fn err =>
                                 M.Return (appG (#fDoThrow rt, [err])))),
                              (Types.consTag (),
                               decon2 (Types.consTag (), Ty.list (#promptTy ct), [#promptTy ct, Ty.list (#promptTy ct)], prevP, fn (pTop, outerP) =>
                                 decon5 (0, #promptTy ct,
                                         [Ty.int, Ty.int, Ty.list (#catcherTy ct), skTy, Ty.arrow (Ty.tuple [termTy, termTy, fkTy], Ty.unit)],
                                         pTop, fn (pid, trailBase, baseCatchers, _, onShift) =>
                                   let1 (Ty.list (#delimTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), aGlob (#gDelims rt)), fn prevD =>
                                     let1 (Ty.list (#catcherTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), aGlob (#gCatchers rt)), fn prevC =>
                                       let1 (Ty.int, appG (#fCaptureSlice rt, [trailBase]), fn sliceId =>
                                         let1 (Ty.tuple [Ty.bool, skTy, Ty.list (#delimTy ct), Ty.list (#delimTy ct)],
                                               appG (#fPopDelim rt, [pid, prevD]), fn popped =>
                                           let1 (Ty.bool, M.Select (0, popped), fn found =>
                                             let1 (Ty.list (#delimTy ct), M.Select (2, popped), fn capD0 =>
                                               let1 (Ty.list (#delimTy ct), M.Select (3, popped), fn belD0 =>
                                                 mkJoin2 ([Ty.list (#delimTy ct), Ty.list (#delimTy ct)], fn (capD, belD) =>
                                                   let1 (Ty.list (#catcherTy ct), appG (#fSplitCatchers rt, [baseCatchers, prevC]), fn capC =>
                                                     mkFun1 (NONE, fkTy, Ty.unit, fn resumeFk =>
                                                       if usesB0 then
                                                         let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn rMark =>
                                                           let1 (Ty.int, appG (#fCpGen rt, [M.Unit]), fn rGen =>
                                                             lowerInstrs (visiting, rest, stAfter, sk, resumeFk, SOME (resumeFk, rMark, rGen))))
                                                       else
                                                         lowerInstrs (visiting, rest, stAfter, sk, resumeFk, NONE),
                                                     fn runCont =>
                                                       mkConN (0, #contTy ct,
                                                               [Ty.int, skTy, Ty.int, Ty.list (#delimTy ct), Ty.list (#catcherTy ct)],
                                                               [pid, runCont, sliceId, capD, capC], fn contObj =>
                                                         let1 (Ty.int, appG (#fAllocCont rt, [contObj]), fn cid =>
                                                           mkConN (tagBlob, termTy, [Ty.int, Ty.int], [cInt PlTerm.blobCont, cid], fn contBlob =>
                                                             mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                               letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), prevP),
                                                                 letU (appG (#fSyncPromptDepth rt, [M.Unit]),
                                                                   letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), prevD),
                                                                     letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), prevC),
                                                                       M.Return (app1 (fk', M.Unit)))))),
                                                             fn fkAfter =>
                                                               letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), outerP),
                                                                 letU (appG (#fSyncPromptDepth rt, [M.Unit]),
                                                                   letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), belD),
                                                                     letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), baseCatchers),
                                                                       let1 (Ty.tuple [termTy, termTy, fkTy], M.Tuple [ballVal, contBlob, fkAfter], fn argT =>
                                                                         M.Return (app1 (onShift, argT))))))))))))),
                                                 fn jCont =>
                                                   M.If (found, M.Jump (jCont, [capD0, belD0]),
                                                         M.Jump (jCont, [cNil (#delimTy ct), prevD])))))))))))))
                            ], NONE)))
                      end)

                | Wam.Builtin ("call_continuation", [rCont], dstOpt) =>
                    emitFlush (fk, fn fk' =>
                      emitDerefState (rt, st, rCont, fn (d, st1) =>
                        let val stAfter = invalidateState st1 in
                          case #plSupport cx of
                            SOME ps =>
                              M.Case (d, [
                                (tagBlob,
                                 decon2 (tagBlob, termTy, [Ty.int, Ty.int], d, fn (kind, cid) =>
                                   let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt PlTerm.blobCont), fn isCont =>
                                     M.If (isCont,
                                       let1 (Ty.bool, appG (#rtContValid ps, [cid]), fn inBounds =>
                                         M.If (inBounds,
                                           let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                             let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                               let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                                                 let1 (Ty.int, appG (#rtContSlice ps, [cid]), fn sliceId =>
                                                   letU (appG (#fReplaySlice rt, [sliceId]),
                                                     let1 (termTy, M.Con (tagFix, termTy, cid), fn cT =>
                                                       let1 (termTy, M.Con (tagFix, termTy, mark), fn mT =>
                                                         let1 (termTy, M.Con (tagFix, termTy, smark), fn sT =>
                                                           mkConN (tagList, termTy, [termTy, termTy], [mT, sT], fn p2 =>
                                                             mkConN (tagList, termTy, [termTy, termTy], [cT, p2], fn spec =>
                                                               letU (appG (#rtContBegin ps, [spec]),
                                                                 let1 (fkTy, appG (#rtContRestoreFn ps, [M.Unit]), fn restoreFn =>
                                                                   mkFun1 (NONE, fkTy, Ty.unit, fn fkDone =>
                                                                     let val st' = case dstOpt of SOME dst => setStateTerm (stAfter, dst, aGlob (#gTrueAtom rt), SOME (KTExact tagAtom)) | NONE => stAfter
                                                                     in cont (st', fkDone) end,
                                                                   fn resumeSk =>
                                                                     mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                                       letU (app1 (restoreFn, M.Unit), M.Return (app1 (fk', M.Unit))),
                                                                     fn resumeFk =>
                                                                       letU (appG (#rtContSetSk ps, [resumeSk]),
                                                                         let1 (skTy, appG (#rtContCommit ps, [resumeFk]), fn runCont =>
                                                                           M.Return (app1 (runCont, resumeFk)))))))))))))))))),
                                           M.Return (app1 (fk', M.Unit)))),
                                       M.Return (app1 (fk', M.Unit))))))
                              ], SOME (M.Return (app1 (fk', M.Unit))))
                          | NONE =>
                              M.Case (d, [
                            (tagBlob,
                             decon2 (tagBlob, termTy, [Ty.int, Ty.int], d, fn (kind, cid) =>
                               let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt PlTerm.blobCont), fn isCont =>
                                 M.If (isCont,
                                   let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gContCount rt)), fn cnt =>
                                     let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, cid, cnt), fn inBounds =>
                                       M.If (inBounds,
                                         let1 (#contTy ct, appG (#fLookupCont rt, [cid]), fn contObj =>
                                           decon5 (0, #contTy ct,
                                                   [Ty.int, skTy, Ty.int, Ty.list (#delimTy ct), Ty.list (#catcherTy ct)],
                                                   contObj, fn (pid, runCont, sliceId, savedD, savedC) =>
                                             let1 (Ty.list (#promptTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), aGlob (#gPrompts rt)), fn prevP =>
                                               let1 (Ty.list (#delimTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), aGlob (#gDelims rt)), fn prevD =>
                                                 let1 (Ty.list (#catcherTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), aGlob (#gCatchers rt)), fn prevC =>
                                                   let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gDirectDepth rt)), fn curDD =>
                                                     let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                                       let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                                         let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                                                           letU (appG (#fReplaySlice rt, [sliceId]),
                                                             mkFun1 (NONE, fkTy, Ty.unit, fn fkDone =>
                                                               let val st' = case dstOpt of SOME dst => setStateTerm (stAfter, dst, aGlob (#gTrueAtom rt), SOME (KTExact tagAtom)) | NONE => stAfter
                                                               in cont (st', fkDone) end,
                                                             fn resumeSk =>
                                                               mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                                 letU (appG (#fTrailUndo rt, [mark]),
                                                                   letU (appG (#fSolverRestore rt, [smark]),
                                                                     letU (appG (#fClearWakeups rt, [M.Unit]),
                                                                       letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), prevP),
                                                                         letU (appG (#fSyncPromptDepth rt, [M.Unit]),
                                                                           letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), prevD),
                                                                             letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), prevC),
                                                                               M.Return (app1 (fk', M.Unit))))))))),
                                                               fn resumeFk =>
                                                                 let1 (#delimTy ct, M.Tuple [pid, resumeSk], fn de =>
                                                                   mkCons (#delimTy ct, de, prevD, fn midD =>
                                                                     let1 (Ty.list (#delimTy ct), appG (#fAppendDelims rt, [savedD, midD]), fn newD =>
                                                                       let1 (Ty.list (#catcherTy ct), appG (#fReanchorCatchers rt, [savedC, prevC, prevP, newD, mark, smark, curDD, resumeFk]), fn newC =>
                                                                         letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), newD),
                                                                           letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), newC),
                                                                             M.Return (app1 (runCont, resumeFk)))))))))))))))))))),
                                         M.Return (app1 (fk', M.Unit))))),
                                   M.Return (app1 (fk', M.Unit))))))
                          ], SOME (M.Return (app1 (fk', M.Unit))))
                        end))

                | Wam.Builtin (name, argRegs, dstOpt) =>
                    emitFlush (fk, fn fk' =>
                      let
                        fun emitFallback stFallback =
                          emitFastBuiltinState (cx, name, argRegs, dstOpt, stFallback,
                            fn st' => lowerInstrs (visiting, rest, st', sk, fk', b0),
                            fn () => M.Return (app1 (fk', M.Unit)))
                      in
                        case (dstOpt, rest) of
                          (SOME bReg, [Wam.BranchBool (bReg', lTrue, lFalse)]) =>
                            if bReg = bReg' then
                              tryEmitFusedBranchState (cx, st, name, argRegs,
                                fn (lbl, st') => callBlock (visiting, lbl, st', sk, fk', b0),
                                lTrue, lFalse, emitFallback)
                            else emitFallback st
                        | _ => emitFallback st
                      end)
                | _ => raise LowerError ("unsupported instruction in CPS proc " ^ Wam.piToString (#pi proc))
              end
        end

      and emitChoice (visiting, bodyLbl, altLbl, st : reg_state, sk, fk, b0) : M.exp =
        flushStateLive (rt, st, liveOf bodyLbl @ liveOf altLbl, fn env0 =>
          let val st0 = regStateFromEnv env0 in
            let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
              let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                  case #plSupport cx of
                    SOME ps =>
                      let1 (fkTy, appG (#rtSaveCtrl ps, [M.Unit]), fn restoreCtrl =>
                        mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                          letU (appG (#fTrailUndo rt, [mark]),
                            letU (appG (#fSolverRestore rt, [smark]),
                              letU (appG (#fClearWakeups rt, [M.Unit]),
                                letU (app1 (restoreCtrl, M.Unit),
                                  callBlock (visiting, altLbl, st0, sk, fk, b0))))),
                        fn altFk => callBlock (visiting, bodyLbl, st0, sk, altFk, b0)))
                  | NONE =>
                      let
                    fun buildAltFk (savedPOpt, savedDOpt, savedCOpt) =
                      mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                        let
                          val base = callBlock (visiting, altLbl, st0, sk, fk, b0)
                          val e3 =
                            case savedCOpt of
                              SOME sc => letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), sc), base)
                            | NONE => base
                          val e2 =
                            case (savedPOpt, savedDOpt) of
                              (SOME sp, SOME sd) =>
                                letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), sp),
                                  letU (appG (#fSyncPromptDepth rt, [M.Unit]),
                                    letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), sd), e3)))
                            | _ => e3
                        in
                          letU (appG (#fTrailUndo rt, [mark]),
                            letU (appG (#fSolverRestore rt, [smark]),
                              letU (appG (#fClearWakeups rt, [M.Unit]), e2)))
                        end,
                      fn altFk => callBlock (visiting, bodyLbl, st0, sk, altFk, b0))
                  in
                    if #hasDelimited cx andalso #hasCatch cx then
                      let1 (Ty.list (#promptTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), aGlob (#gPrompts rt)), fn sp =>
                        let1 (Ty.list (#delimTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), aGlob (#gDelims rt)), fn sd =>
                          let1 (Ty.list (#catcherTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), aGlob (#gCatchers rt)), fn sc =>
                            buildAltFk (SOME sp, SOME sd, SOME sc))))
                    else if #hasDelimited cx then
                      let1 (Ty.list (#promptTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), aGlob (#gPrompts rt)), fn sp =>
                        let1 (Ty.list (#delimTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), aGlob (#gDelims rt)), fn sd =>
                          buildAltFk (SOME sp, SOME sd, NONE)))
                    else if #hasCatch cx then
                      let1 (Ty.list (#catcherTy ct), prim1 ("ref_get", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), aGlob (#gCatchers rt)), fn sc =>
                        buildAltFk (NONE, NONE, SOME sc))
                    else
                      buildAltFk (NONE, NONE, NONE)
                  end)))
          end)

      (* Build top-level procedure entry fundef *)
      val arity = #arity proc
      val skVar = fresh ()
      val fkVar = fresh ()
      val (entryParams, unpackEnv) =
        if arity > maxDirectArity then
          let
            val vecV = fresh ()
            fun unpack (i, env, k) =
              if i >= arity then k env
              else
                let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, aVar vecV, cInt i), fn ai =>
                  unpack (i + 1, regSet (env, i, ai), k))
          in
            ([(vecV, vectorTy termTy), (skVar, skTy), (fkVar, fkTy)],
             fn k => unpack (0, IntMap.empty, k))
          end
        else
          let
            val argVars = List.tabulate (arity, fn _ => (fresh (), termTy))
            val env0 =
              #2 (List.foldl (fn ((v, _), (i, m)) => (i + 1, regSet (m, i, aVar v))) (0, IntMap.empty) argVars)
          in
            (argVars @ [(skVar, skTy), (fkVar, fkTy)], fn k => k env0)
          end

      val entryBody =
        unpackEnv (fn env0 =>
          let val st0 = regStateFromEnv env0 in
            if usesB0 then
              let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn b0Mark =>
                let1 (Ty.int, appG (#fCpGen rt, [M.Unit]), fn b0Gen =>
                  callBlock (IntMap.empty, #entry proc, st0, aVar skVar, aVar fkVar, SOME (aVar fkVar, b0Mark, b0Gen))))
            else
              callBlock (IntMap.empty, #entry proc, st0, aVar skVar, aVar fkVar, NONE)
          end)

      val entryDef : M.fundef = {
        name = entryStamp,
        label = SOME (Wam.piToString (#pi proc)), place = placeOfProc proc,
        tyvars = [],
        params = entryParams,
        result = Ty.unit,
        body = entryBody
      }

      (* Build Mid.Funs helper definitions for every shared / cyclic block *)
      val blockDefs : M.fundef list =
        IntMap.foldli
          (fn (lbl, bfStamp, acc) =>
             let
               val live = liveOf lbl
               val skV = fresh ()
               val fkV = fresh ()
               val (b0Params, b0Val) =
                 if usesB0 then
                   let val bf = fresh () val bm = fresh () val bg = fresh ()
                   in ([(bf, fkTy), (bm, Ty.int), (bg, Ty.int)], SOME (aVar bf, aVar bm, aVar bg)) end
                 else ([], NONE)
               val (liveParams, unpackLive) =
                 if packLive live then
                   let
                     val vecV = fresh ()
                     fun unp (_, [], env, k) = k env
                       | unp (i, r :: rs, env, k) =
                           let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, aVar vecV, cInt i), fn v =>
                             unp (i + 1, rs, regSet (env, r, v), k))
                   in
                     ([(vecV, vectorTy termTy)], fn k => unp (0, live, IntMap.empty, k))
                   end
                 else
                   let
                     val ps = List.map (fn r => (r, fresh ())) live
                     val env0 = List.foldl (fn ((r, v), m) => regSet (m, r, aVar v)) IntMap.empty ps
                   in
                     (List.map (fn (_, v) => (v, termTy)) ps, fn k => k env0)
                   end
               val body =
                 unpackLive (fn env0 =>
                   lowerInstrs (IntMap.insert (IntMap.empty, lbl, ()),
                                #instrs (blockOf lbl), regStateFromEnv env0, aVar skV, aVar fkV, b0Val))
               val bfDef : M.fundef = {
                 name = bfStamp,
                 label = SOME (Wam.piToString (#pi proc) ^ "$b" ^ Int.toString lbl), place = placeOfProc proc,
                 tyvars = [],
                 params = liveParams @ b0Params @ [(skV, skTy), (fkV, fkTy)],
                 result = Ty.unit,
                 body = body
               }
             in
               bfDef :: acc
             end)
          [] blockFunStamps
    in
      entryDef :: List.rev blockDefs
    end

  (* ---- Direct-style lowering for shift-free Det / Semidet procedures (`D4` + `M8` unboxed) ---- *)

  datatype out_expr =
      OEHole of int
    | OEAtom of M.atom
    | OECons of out_expr * out_expr
    | OEStr of int * out_expr list

  type out_state = {
    unass : int IntMap.map,
    holeDefs : out_expr IntMap.map
  }

  val emptyOutState : out_state = {
    unass = IntMap.empty,
    holeDefs = IntMap.empty
  }

  fun lowerProcPureDirect (cx : ctx, proc : Wam.proc, cpsStamp : int, directStamp : int,
                           unboxedOpt : (int * bool list) option) : M.fundef list =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
      val bindRefTy = Ty.refTy (#bindingTy (#tt rt))
      val ct = #ct rt
      val isDet = #det proc = Wam.Det
      val dirResTy = if isDet then Ty.unit else Ty.bool
      val liveMap = computeLiveness proc
      val blockFuns = computeBlockFuns proc
      val bmap =
        List.foldl (fn (b : Wam.block, m) => IntMap.insert (m, #label b, b)) IntMap.empty (#blocks proc)
      fun liveOf l = case IntMap.find (liveMap, l) of SOME rs => rs | NONE => []
      fun blockOf l =
        case IntMap.find (bmap, l) of
          SOME b => b
        | NONE => raise LowerError ("missing block " ^ Int.toString l ^ " in " ^ Wam.piToString (#pi proc))

      fun canBindInPrefix (startLbl : int) : bool =
        let
          val vis : unit IntMap.map ref = ref IntMap.empty
          fun walkLbl lbl =
            if IntMap.member (!vis, lbl) then false
            else
              (vis := IntMap.insert (!vis, lbl, ());
               case IntMap.find (bmap, lbl) of
                 NONE => false
               | SOME b => walkInstrs (#instrs b))
          and walkInstrs [] = false
            | walkInstrs (ins :: rest) =
                case ins of
                  Wam.Span _ => walkInstrs rest
                | Wam.GetVar _ => walkInstrs rest
                | Wam.PutVar _ => walkInstrs rest
                | Wam.PutAtom _ => walkInstrs rest
                | Wam.PutInt _ => walkInstrs rest
                | Wam.PutFloat _ => walkInstrs rest
                | Wam.PutString _ => walkInstrs rest
                | Wam.PutRat _ => walkInstrs rest
                | Wam.PutList _ => walkInstrs rest
                | Wam.PutStr _ => walkInstrs rest
                | Wam.PutDict _ => walkInstrs rest
                | Wam.GetLevel _ => walkInstrs rest
                | Wam.NeckCut => false
                | Wam.Cut _ => false
                | Wam.Proceed => false
                | Wam.Fail => false
                | Wam.Throw _ => false
                | Wam.Jump l => walkLbl l
                | Wam.Trust l => walkLbl l
                | Wam.Try (b, a) => walkLbl b orelse walkLbl a
                | Wam.Retry (b, a) => walkLbl b orelse walkLbl a
                | Wam.BranchBool (_, lt, lf) => walkLbl lt orelse walkLbl lf
                | Wam.SwitchOnTerm {l_var, l_atom, l_int, l_float, l_list, l_str, l_other, ...} =>
                    List.exists (fn NONE => false | SOME l => walkLbl l)
                      [l_var, l_atom, l_int, l_float, l_list, l_str, l_other]
                | Wam.SwitchOnConst {atoms, ints, default, ...} =>
                    List.exists (fn (_, l) => walkLbl l) atoms
                    orelse List.exists (fn (_, l) => walkLbl l) ints
                    orelse (case default of NONE => false | SOME l => walkLbl l)
                | Wam.SwitchOnStruct {table, default, ...} =>
                    List.exists (fn (_, l) => walkLbl l) table
                    orelse (case default of NONE => false | SOME l => walkLbl l)
                | Wam.Builtin (nm, _, _) =>
                    if pureNonBindingBuiltin nm then walkInstrs rest else true
                | _ => true
        in
          walkLbl startLbl
        end

      fun lowerVariant (varStamp : int, uOpt : (int * bool list) option, labelSuffix : string) : M.fundef list =
        let
          val arity = #arity proc
          val (inIndices, outIndices) =
            case uOpt of
              NONE => (List.tabulate (arity, fn i => i), [])
            | SOME (_, mask) => splitUnboxedArgs (mask, List.tabulate (arity, fn i => i))
          val outCount = List.length outIndices
          val resTy =
            case uOpt of
              NONE => dirResTy
            | SOME _ => unboxedResType (termTy, #det proc, outCount)
          val rootHoles : int list = List.map (fn _ => fresh ()) outIndices
          val nilPad = List.tabulate (outCount, fn _ => aGlob (#gNilAtom rt))

          val blockFunStamps : int IntMap.map =
            IntMap.foldli (fn (l, (), m) => IntMap.insert (m, l, fresh ())) IntMap.empty blockFuns

          fun packLive (rs : int list) : bool =
            List.length rs + outCount > maxDirectArity

          fun evalOutExpr (ost : out_state, expr : out_expr, k : M.atom -> M.exp) : M.exp =
            case expr of
              OEAtom a => k a
            | OEHole h =>
                (case IntMap.find (#holeDefs ost, h) of
                   NONE => let1 (termTy, appG (#fFreshVar rt, [M.Unit]), k)
                 | SOME e' => evalOutExpr (ost, e', k))
            | OECons (h, t) =>
                evalOutExpr (ost, h, fn ah =>
                  evalOutExpr (ost, t, fn at =>
                    mkConN (tagList, termTy, [termTy, termTy], [ah, at], k)))
            | OEStr (fid, es) =>
                evalOutExprs (ost, es, [], fn args =>
                  emitPutStr (rt, fid, args, k))

          and evalOutExprs (_, [], acc, k) = k (List.rev acc)
            | evalOutExprs (ost, e :: es, acc, k) =
                evalOutExpr (ost, e, fn a => evalOutExprs (ost, es, a :: acc, k))

          fun evalRootHoles (ost : out_state, k : M.atom list -> M.exp) : M.exp =
            evalOutExprs (ost, List.map OEHole rootHoles, [], k)

          fun bindHole (ost : out_state, r : int, hid : int, e : out_expr) : out_state =
            {
              unass = if IntMap.member (#unass ost, r) then IntMap.remove (#unass ost, r) else #unass ost,
              holeDefs = IntMap.insert (#holeDefs ost, hid, e)
            }

          fun findU (ost : out_state, r : int) : int option = IntMap.find (#unass ost, r)

          fun isFreshOrHole (st : reg_state, ost : out_state, r : int) : bool =
            isRegFreshVar (st, r) orelse Option.isSome (findU (ost, r))

          fun directProcFail () : M.exp =
            case uOpt of
              NONE =>
                if isDet then
                  case #plSupport cx of
                    SOME ps => M.Return (appG (#rtRaiseDirectFail ps, [M.Unit]))
                  | NONE => let1 (Ty.exn, M.MkExn (aGlob (#gExnDirectFail rt), M.Unit), fn ex => M.Raise ex)
                else
                  M.Return (M.Atom (cBool false))
            | SOME _ =>
                if isDet then
                  case #plSupport cx of
                    SOME ps => M.Return (appG (#rtRaiseDirectFail ps, [M.Unit]))
                  | NONE => let1 (Ty.exn, M.MkExn (aGlob (#gExnDirectFail rt), M.Unit), fn ex => M.Raise ex)
                else
                  let1 (resTy, M.Tuple (cBool false :: nilPad), fn tup => M.Return (M.Atom tup))

          fun succeed (ost : out_state) : M.exp =
            case uOpt of
              NONE =>
                if isDet then M.Return (M.Atom M.Unit) else M.Return (M.Atom (cBool true))
            | SOME _ =>
                evalRootHoles (ost, fn outAtoms =>
                  case (#det proc, outAtoms) of
                    (Wam.Det, [a0]) => M.Return (M.Atom a0)
                  | (Wam.Det, _) => let1 (resTy, M.Tuple outAtoms, fn tup => M.Return (M.Atom tup))
                  | (_, _) => let1 (resTy, M.Tuple (cBool true :: outAtoms), fn tup => M.Return (M.Atom tup)))

          fun callBlock (visiting : unit IntMap.map, lbl : int, st : reg_state, ost : out_state,
                         inTry : bool, failFn : unit -> M.exp) : M.exp =
            case IntMap.find (blockFunStamps, lbl) of
              SOME bfStamp =>
                let
                  val live = liveOf lbl
                in
                  flushStateLive (rt, st, live, fn env =>
                    let
                      val liveAtoms = List.map (fn r => regGet (env, rt, r)) live
                    in
                      case uOpt of
                        NONE =>
                          if null live then M.Return (appG (bfStamp, [M.Unit]))
                          else if packLive live then
                            emitVector (termTy, aGlob (#gNilAtom rt), liveAtoms, fn vec => M.Return (appG (bfStamp, [vec])))
                          else
                            M.Return (appG (bfStamp, liveAtoms))
                      | SOME _ =>
                          evalRootHoles (ost, fn outAtoms =>
                            let val allAtoms = liveAtoms @ outAtoms in
                              if null allAtoms then M.Return (appG (bfStamp, [M.Unit]))
                              else if packLive live then
                                emitVector (termTy, aGlob (#gNilAtom rt), allAtoms, fn vec => M.Return (appG (bfStamp, [vec])))
                              else
                                M.Return (appG (bfStamp, allAtoms))
                            end)
                    end)
                end
            | NONE =>
                if IntMap.member (visiting, lbl) then
                  raise LowerError ("unexpected cycle at direct block " ^ Int.toString lbl)
                else
                  lowerInstrs (IntMap.insert (visiting, lbl, ()), #instrs (blockOf lbl), st, ost, inTry, failFn)

          and lowerInstrs (visiting : unit IntMap.map, instrs : Wam.instr list,
                           st : reg_state, ost : out_state, inTry : bool, failFn : unit -> M.exp) : M.exp =
            let
              fun jumpLbl (l, st') = callBlock (visiting, l, st', ost, inTry, failFn)
              fun onOccurs ball = letU (appG (#fDoThrow rt, [ball]), failFn ())

              fun emitCallWithDirect (pe : proc_entry, dStamp : int, argAtoms : M.atom list,
                                      stNext : reg_state, onOk : reg_state -> M.exp, onFail : unit -> M.exp) : M.exp =
                emitPackDirectArgs (cx, #arity pe, argAtoms, fn dArgs =>
                  case #det pe of
                    Wam.Det =>
                      if not inTry then
                        letU (appG (dStamp, dArgs), onOk stNext)
                      else
                        let val exV = fresh () in
                          mkJoin1 ([Ty.bool], fn ok =>
                            M.If (ok, onOk stNext, onFail ()),
                          fn jD =>
                            M.Handle (
                              letU (appG (dStamp, dArgs), M.Jump (jD, [cBool true])),
                              exV,
                              case #plSupport cx of
                                SOME ps =>
                                  let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                                    let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 2), fn isF =>
                                      M.If (isF, M.Jump (jD, [cBool false]), M.Raise (aVar exV))))
                              | NONE =>
                                  let1 (Ty.exnCon, M.ExnCon (aVar exV), fn ec =>
                                    let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnDirectFail rt)), fn isF =>
                                      M.If (isF, M.Jump (jD, [cBool false]), M.Raise (aVar exV))))))
                        end
                  | _ =>
                      let1 (Ty.bool, appG (dStamp, dArgs), fn ok =>
                        M.If (ok, onOk stNext, onFail ())))

              fun tryUnboxedDispatch (pe : proc_entry, argRegs : int list) : (int * int list * int list) option =
                case #unboxedStamp pe of
                  NONE => NONE
                | SOME uStamp =>
                    let val (inRegs, outRegs) = splitUnboxedArgs (#outMask pe, argRegs) in
                      if regsDisjointAndDistinct (inRegs, outRegs)
                         andalso List.all (fn r => not (Option.isSome (findU (ost, r)))) inRegs
                         andalso List.all (fn r => isFreshOrHole (st, ost, r)) outRegs
                      then SOME (uStamp, inRegs, outRegs)
                      else NONE
                    end

              fun emitCallUnboxed (pe : proc_entry, uStamp : int, inRegs : int list, outRegs : int list,
                                   onOk : reg_state * out_state -> M.exp, onFail : unit -> M.exp) : M.exp =
                useRegs (rt, st, inRegs, fn (inAtoms, stIn) =>
                  let
                    val stAfter = invalidateState stIn
                    val oc = List.length outRegs
                    val uResTy = unboxedResType (termTy, #det pe, oc)
                    val baseOff = if #det pe = Wam.Det then 0 else 1
                    fun applyOuts (outVals : M.atom list) : reg_state * out_state =
                      let
                        fun go ([], [], curSt, curOst) = (curSt, curOst)
                          | go (rOut :: rsOut, v :: vs, curSt, curOst) =
                              let
                                val curSt' = setStateTerm (curSt, rOut, v, NONE)
                                val curOst' =
                                  case findU (curOst, rOut) of
                                    SOME hid => bindHole (curOst, rOut, hid, OEAtom v)
                                  | NONE => curOst
                              in
                                go (rsOut, vs, curSt', curOst')
                              end
                          | go (_, _, curSt, curOst) = (curSt, curOst)
                      in
                        go (outRegs, outVals, stAfter, ost)
                      end
                    fun extractAndBind (uRes : M.atom) : M.exp =
                      let
                        fun go (i, acc) =
                          if i >= oc then
                            let val (stFinal, ostFinal) = applyOuts (List.rev acc) in
                              onOk (stFinal, ostFinal)
                            end
                          else if oc = 1 andalso #det pe = Wam.Det then
                            let val (stFinal, ostFinal) = applyOuts [uRes] in
                              onOk (stFinal, ostFinal)
                            end
                          else
                            let1 (termTy, M.Select (baseOff + i, uRes), fn v => go (i + 1, v :: acc))
                      in
                        go (0, [])
                      end
                    fun runCall () =
                      packUnboxedInArgs (cx, inAtoms, fn uArgs =>
                        let1 (uResTy, appG (uStamp, uArgs), fn uRes =>
                          case #det pe of
                            Wam.Det => extractAndBind uRes
                          | _ =>
                              let1 (Ty.bool, M.Select (0, uRes), fn ok =>
                                M.If (ok, extractAndBind uRes, onFail ()))))
                  in
                    if #det pe = Wam.Det andalso inTry then
                      let
                        val exV = fresh ()
                        val outTys = List.tabulate (oc, fn _ => termTy)
                        val nilP = List.tabulate (oc, fn _ => aGlob (#gNilAtom rt))
                      in
                        mkJoin (Ty.bool :: outTys, fn args =>
                          let val ok = List.hd args val vals = List.tl args in
                            M.If (ok,
                              let val (stFinal, ostFinal) = applyOuts vals in
                                onOk (stFinal, ostFinal)
                              end,
                              onFail ())
                          end,
                        fn jD =>
                          M.Handle (
                            packUnboxedInArgs (cx, inAtoms, fn uArgs =>
                              let1 (uResTy, appG (uStamp, uArgs), fn uRes =>
                                let
                                  fun ext (i, acc) =
                                    if i >= oc then M.Jump (jD, cBool true :: List.rev acc)
                                    else if oc = 1 then M.Jump (jD, [cBool true, uRes])
                                    else let1 (termTy, M.Select (i, uRes), fn v => ext (i + 1, v :: acc))
                                in
                                  ext (0, [])
                                end)),
                            exV,
                            case #plSupport cx of
                              SOME ps =>
                                let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                                  let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 2), fn isF =>
                                    M.If (isF, M.Jump (jD, cBool false :: nilP), M.Raise (aVar exV))))
                            | NONE =>
                                let1 (Ty.exnCon, M.ExnCon (aVar exV), fn ec =>
                                  let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnDirectFail rt)), fn isF =>
                                    M.If (isF, M.Jump (jD, cBool false :: nilP), M.Raise (aVar exV))))))
                      end
                    else
                      runCall ()
                  end)

              fun emitTryArm (bodyLbl, altLbl) : M.exp =
                let
                  val needMark = canBindInPrefix bodyLbl
                in
                  if needMark then
                    let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                      let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                        let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                          mkJoin0 ([], fn () =>
                            letU (appG (#fTrailUndo rt, [mark]),
                              letU (appG (#fSolverRestore rt, [smark]),
                                letU (appG (#fClearWakeups rt, [M.Unit]),
                                  callBlock (visiting, altLbl, st, ost, inTry, failFn)))),
                          fn jAlt =>
                            callBlock (visiting, bodyLbl, st, ost, true, fn () => M.Jump (jAlt, []))))))
                  else
                    mkJoin0 ([], fn () =>
                      callBlock (visiting, altLbl, st, ost, inTry, failFn),
                    fn jAlt =>
                      callBlock (visiting, bodyLbl, st, ost, true, fn () => M.Jump (jAlt, [])))
                end

              (* Attempt unboxed output binding for pure/builtin output slots in unboxed mode *)
              fun tryUnboxedOutputInstr (ins : Wam.instr, rest : Wam.instr list) : M.exp option =
                case uOpt of
                  NONE => NONE
                | SOME _ =>
                    let
                      fun contOut (st', ost') = lowerInstrs (visiting, rest, st', ost', inTry, failFn)
                      fun bindAtomOut (r, hid, atomVal, tagOpt) =
                        contOut (setStateTerm (st, r, atomVal, tagOpt), bindHole (ost, r, hid, OEAtom atomVal))
                    in
                      case ins of
                        Wam.GetAtom (aid, r) =>
                          (case findU (ost, r) of
                             NONE => NONE
                           | SOME hid =>
                               SOME (lookupAtomId (rt, aid, fn aidG =>
                                 let1 (termTy, M.Con (tagAtom, termTy, aidG), fn at =>
                                   bindAtomOut (r, hid, at, SOME (KTExact tagAtom))))))
                      | Wam.GetInt (z, r) =>
                          (case findU (ost, r) of
                             NONE => NONE
                           | SOME hid =>
                               SOME (
                                 if B.fitsFixnum z then
                                   let1 (termTy, M.Con (tagFix, termTy, cInt (IntInf.toInt z)), fn ft =>
                                     bindAtomOut (r, hid, ft, SOME (KTExact tagFix)))
                                 else
                                   emitIntInf (z, fn zA =>
                                     let1 (termTy, M.Con (tagInt, termTy, zA), fn it =>
                                       bindAtomOut (r, hid, it, SOME (KTExact tagInt))))))
                      | Wam.GetFloat (f, r) =>
                          (case findU (ost, r) of
                             NONE => NONE
                           | SOME hid =>
                               SOME (emitReal (f, fn fA =>
                                 let1 (termTy, M.Con (tagFloat, termTy, fA), fn ft =>
                                   bindAtomOut (r, hid, ft, SOME (KTExact tagFloat))))))
                      | Wam.GetString (s, r) =>
                          (case findU (ost, r) of
                             NONE => NONE
                           | SOME hid =>
                               SOME (let1 (termTy, M.Con (tagString, termTy, cStr s), fn stT =>
                                 bindAtomOut (r, hid, stT, SOME (KTExact tagString)))))
                      | Wam.GetRat (p, q, r) =>
                          (case findU (ost, r) of
                             NONE => NONE
                           | SOME hid =>
                               SOME (emitIntInf (p, fn pA =>
                                 emitIntInf (q, fn qA =>
                                   mkConN (tagRat, termTy, [intinfTy, intinfTy], [pA, qA], fn rt' =>
                                     bindAtomOut (r, hid, rt', SOME (KTExact tagRat)))))))
                      | Wam.GetVal (r1, r2) =>
                          (case (findU (ost, r1), findU (ost, r2)) of
                             (SOME hid1, NONE) =>
                               SOME (useReg (rt, st, r2, fn (a2, st1) =>
                                 contOut (setStateTerm (st1, r1, a2, findKnownTag (st1, r2)),
                                          bindHole (ost, r1, hid1, OEAtom a2))))
                           | (NONE, SOME hid2) =>
                               SOME (useReg (rt, st, r1, fn (a1, st1) =>
                                 contOut (setStateTerm (st1, r2, a1, findKnownTag (st1, r1)),
                                          bindHole (ost, r2, hid2, OEAtom a1))))
                           | _ => NONE)
                      | Wam.GetList (src, rh, rtReg) =>
                          (case findU (ost, src) of
                             NONE => NONE
                           | SOME hid =>
                               SOME (
                                 let
                                   val hh = fresh ()
                                   val ht = fresh ()
                                   val u0 = IntMap.remove (#unass ost, src)
                                   val u1 = if IntMap.member (u0, rh) then IntMap.remove (u0, rh) else u0
                                   val u2 = if IntMap.member (u1, rtReg) then IntMap.remove (u1, rtReg) else u1
                                   val u3 = IntMap.insert (IntMap.insert (u2, rh, hh), rtReg, ht)
                                   val hd3 = IntMap.insert (#holeDefs ost, hid, OECons (OEHole hh, OEHole ht))
                                 in
                                   contOut (st, {unass = u3, holeDefs = hd3})
                                 end))
                      | Wam.GetStr (fid, _, src, args) =>
                          (case findU (ost, src) of
                             NONE => NONE
                           | SOME hid =>
                               SOME (
                                 let
                                   val hs = List.map (fn _ => fresh ()) args
                                   val u0 = IntMap.remove (#unass ost, src)
                                   val u1 = List.foldl (fn (r, m) => if IntMap.member (m, r) then IntMap.remove (m, r) else m) u0 args
                                   val u2 = ListPair.foldl (fn (r, h, m) => IntMap.insert (m, r, h)) u1 (args, hs)
                                   val hd2 = IntMap.insert (#holeDefs ost, hid, OEStr (fid, List.map OEHole hs))
                                 in
                                   contOut (st, {unass = u2, holeDefs = hd2})
                                 end))
                      | Wam.Builtin ("is", [lhs, rhs], NONE) =>
                          (case findU (ost, lhs) of
                             NONE => NONE
                           | SOME hid =>
                               SOME (
                                 let
                                   fun regPv curSt r =
                                     case IntMap.find (#vals curSt, r) of SOME pv => pv | NONE => PVTerm (aGlob (#gNilAtom rt))
                                   fun slowIs () =
                                     let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn tmpVar =>
                                       useReg (rt, st, rhs, fn (rhsA, st1) =>
                                         emitBuiltin (cx, "is", [tmpVar, rhsA],
                                           fn _ =>
                                             emitDeref (rt, tmpVar, fn resD =>
                                               contOut (setStateTerm (invalidateState st1, lhs, resD, NONE),
                                                        bindHole (ost, lhs, hid, OEAtom resD))),
                                           failFn)))
                                 in
                                   mkJoin0 ([], slowIs, fn jSlow =>
                                     emitEvalFixArith (cx, st, SOME rhs, regPv st rhs, fn () => M.Jump (jSlow, []), fn (resInt, st1) =>
                                       let1 (termTy, M.Con (tagFix, termTy, resInt), fn resTerm =>
                                         contOut (setStateTerm (st1, lhs, resTerm, SOME (KTExact tagFix)),
                                                  bindHole (ost, lhs, hid, OEAtom resTerm)))))
                                 end))
                      | Wam.Builtin (nm, argRegs, NONE) =>
                          let
                            val outPosOpt =
                              case (nm, List.length argRegs) of
                                ("copy_term", 2) => SOME 1
                              | ("atom_length", 2) => SOME 1
                              | ("string_length", 2) => SOME 1
                              | ("arg", 3) => SOME 2
                              | _ => NONE
                          in
                            case outPosOpt of
                              NONE => NONE
                            | SOME outPos =>
                                let val outReg = List.nth (argRegs, outPos) in
                                  case findU (ost, outReg) of
                                    NONE => NONE
                                  | SOME hid =>
                                      SOME (
                                        let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn tmpVar =>
                                          let
                                            val stPre = setStateTerm (st, outReg, tmpVar, SOME (KTExact tagVar))
                                          in
                                            useRegs (rt, stPre, argRegs, fn (argAtoms, st1) =>
                                              emitBuiltin (cx, nm, argAtoms,
                                                fn _ =>
                                                  emitDeref (rt, tmpVar, fn resD =>
                                                    contOut (setStateTerm (invalidateState st1, outReg, resD, NONE),
                                                             bindHole (ost, outReg, hid, OEAtom resD))),
                                                failFn))
                                          end))
                                end
                          end
                      | _ => NONE
                    end
            in
              case instrs of
                [] => failFn ()
              | ins :: rest =>
                  case tryUnboxedOutputInstr (ins, rest) of
                    SOME exp => exp
                  | NONE =>
                      let fun cont st' = lowerInstrs (visiting, rest, st', ost, inTry, failFn) in
                        case emitBasicStateInstr (cx, ins, st, cont, jumpLbl, failFn, onOccurs) of
                          SOME exp => exp
                        | NONE =>
                            case ins of
                              Wam.Try (bodyLbl, altLbl) => emitTryArm (bodyLbl, altLbl)
                            | Wam.Retry (bodyLbl, altLbl) => emitTryArm (bodyLbl, altLbl)
                            | Wam.GetLevel dst =>
                                let1 (termTy, M.Con (tagFix, termTy, cInt 0), fn dummyLvl =>
                                  cont (setStateTerm (st, dst, dummyLvl, SOME (KTExact tagFix))))
                            | Wam.Cut _ =>
                                lowerInstrs (visiting, rest, st, ost, false, directProcFail)
                            | Wam.NeckCut =>
                                lowerInstrs (visiting, rest, st, ost, false, directProcFail)
                            | Wam.Call (callee, argRegs, contLbl) =>
                                let val pe = lookupProc (cx, callee) in
                                  case tryUnboxedDispatch (pe, argRegs) of
                                    SOME (uStamp, inRegs, outRegs) =>
                                      emitCallUnboxed (pe, uStamp, inRegs, outRegs,
                                        fn (st', ost') => callBlock (visiting, contLbl, st', ost', inTry, failFn),
                                        failFn)
                                  | NONE =>
                                      let val dStamp = valOf (#directStamp pe) in
                                        useRegs (rt, st, argRegs, fn (argAtoms, st1) =>
                                          emitCallWithDirect (pe, dStamp, argAtoms, invalidateState st1,
                                            fn st' => callBlock (visiting, contLbl, st', ost, inTry, failFn),
                                            failFn))
                                      end
                                end
                            | Wam.Execute (callee, argRegs) =>
                                let val pe = lookupProc (cx, callee) in
                                  case tryUnboxedDispatch (pe, argRegs) of
                                    SOME (uStamp, inRegs, outRegs) =>
                                      let
                                        val isDirectTailForward =
                                          isSome uOpt
                                          andalso not inTry
                                          andalso #det pe = #det proc
                                          andalso IntMap.isEmpty (#holeDefs ost)
                                          andalso (List.map (fn r => findU (ost, r)) outRegs = List.map SOME rootHoles)
                                      in
                                        if isDirectTailForward then
                                          useRegs (rt, st, inRegs, fn (inAtoms, _) =>
                                            packUnboxedInArgs (cx, inAtoms, fn uArgs =>
                                              M.Return (appG (uStamp, uArgs))))
                                        else
                                          emitCallUnboxed (pe, uStamp, inRegs, outRegs,
                                            fn (_, ost') => succeed ost',
                                            failFn)
                                      end
                                  | NONE =>
                                      let val dStamp = valOf (#directStamp pe) in
                                        useRegs (rt, st, argRegs, fn (argAtoms, _) =>
                                          case (uOpt, isDet, #det pe, inTry) of
                                            (NONE, true, Wam.Det, false) =>
                                              emitPackDirectArgs (cx, #arity pe, argAtoms, fn dArgs =>
                                                M.Return (appG (dStamp, dArgs)))
                                          | (NONE, false, Wam.Semidet, false) =>
                                              emitPackDirectArgs (cx, #arity pe, argAtoms, fn dArgs =>
                                                M.Return (appG (dStamp, dArgs)))
                                          | (NONE, false, Wam.Det, false) =>
                                              emitPackDirectArgs (cx, #arity pe, argAtoms, fn dArgs =>
                                                letU (appG (dStamp, dArgs), M.Return (M.Atom (cBool true))))
                                          | _ =>
                                              emitCallWithDirect (pe, dStamp, argAtoms, st,
                                                fn _ => succeed ost,
                                                failFn))
                                      end
                                end
                            | Wam.Proceed => succeed ost
                            | Wam.Fail => failFn ()
                            | Wam.DirectCall (callee, argRegs, dstOpt) =>
                                let val pe = lookupProc (cx, callee) in
                                  case tryUnboxedDispatch (pe, argRegs) of
                                    SOME (uStamp, inRegs, outRegs) =>
                                      (case dstOpt of
                                         SOME dst =>
                                           let
                                             val oc = List.length outRegs
                                             val outTys = List.tabulate (oc, fn _ => termTy)
                                           in
                                             mkJoin (termTy :: outTys, fn args =>
                                               let
                                                 val resAtom = List.hd args
                                                 val outVals = List.tl args
                                                 fun applyO ([], [], curSt, curOst) = (curSt, curOst)
                                                   | applyO (rOut :: rsOut, v :: vs, curSt, curOst) =
                                                       let
                                                         val curSt' = setStateTerm (curSt, rOut, v, NONE)
                                                         val curOst' =
                                                           case findU (curOst, rOut) of
                                                             SOME hid => bindHole (curOst, rOut, hid, OEAtom v)
                                                           | NONE => curOst
                                                       in
                                                         applyO (rsOut, vs, curSt', curOst')
                                                       end
                                                   | applyO (_, _, curSt, curOst) = (curSt, curOst)
                                                 val (st1, ost1) = applyO (outRegs, outVals, invalidateState st, ost)
                                               in
                                                 lowerInstrs (visiting, rest,
                                                   setStateTerm (st1, dst, resAtom, SOME (KTExact tagAtom)),
                                                   ost1, inTry, failFn)
                                               end,
                                             fn jDst =>
                                               let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                                 let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                                   let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                                                     useRegs (rt, st, inRegs, fn (inAtoms, _) =>
                                                       let
                                                         val uResTy = unboxedResType (termTy, #det pe, oc)
                                                         val baseOff = if #det pe = Wam.Det then 0 else 1
                                                         fun allocFailFvs (n, acc, k) =
                                                           if n <= 0 then k (List.rev acc)
                                                           else let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn fv => allocFailFvs (n - 1, fv :: acc, k))
                                                         fun doFailJoin () =
                                                           letU (appG (#fTrailUndo rt, [mark]),
                                                             letU (appG (#fSolverRestore rt, [smark]),
                                                               letU (appG (#fClearWakeups rt, [M.Unit]),
                                                                 allocFailFvs (oc, [], fn fvs =>
                                                                   M.Jump (jDst, aGlob (#gFalseAtom rt) :: fvs)))))
                                                         fun extOk (uRes : M.atom) =
                                                           let
                                                             fun go (i, acc) =
                                                               if i >= oc then M.Jump (jDst, aGlob (#gTrueAtom rt) :: List.rev acc)
                                                               else if oc = 1 andalso #det pe = Wam.Det then
                                                                 M.Jump (jDst, [aGlob (#gTrueAtom rt), uRes])
                                                               else
                                                                 let1 (termTy, M.Select (baseOff + i, uRes), fn v => go (i + 1, v :: acc))
                                                           in
                                                             go (0, [])
                                                           end
                                                       in
                                                         packUnboxedInArgs (cx, inAtoms, fn uArgs =>
                                                           case #det pe of
                                                             Wam.Det =>
                                                               let val exV = fresh () in
                                                                 M.Handle (
                                                                   let1 (uResTy, appG (uStamp, uArgs), extOk),
                                                                   exV,
                                                                   case #plSupport cx of
                                                                     SOME ps =>
                                                                       let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                                                                         let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 2), fn isF =>
                                                                           M.If (isF, doFailJoin (), M.Raise (aVar exV))))
                                                                   | NONE =>
                                                                       let1 (Ty.exnCon, M.ExnCon (aVar exV), fn ec =>
                                                                         let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnDirectFail rt)), fn isF =>
                                                                           M.If (isF, doFailJoin (), M.Raise (aVar exV)))))
                                                               end
                                                           | _ =>
                                                               let1 (uResTy, appG (uStamp, uArgs), fn uRes =>
                                                                 let1 (Ty.bool, M.Select (0, uRes), fn ok =>
                                                                   M.If (ok, extOk uRes, doFailJoin ()))))
                                                       end)))))
                                           end
                                       | NONE =>
                                           emitCallUnboxed (pe, uStamp, inRegs, outRegs,
                                             fn (st', ost') => lowerInstrs (visiting, rest, st', ost', inTry, failFn),
                                             failFn))
                                  | NONE =>
                                      let
                                        val dStamp = valOf (#directStamp pe)
                                      in
                                        useRegs (rt, st, argRegs, fn (argAtoms, st1) =>
                                          let val stAfter = invalidateState st1 in
                                            case dstOpt of
                                              SOME dst =>
                                                mkJoin1 ([termTy], fn resAtom =>
                                                  cont (setStateTerm (stAfter, dst, resAtom, SOME (KTExact tagAtom))),
                                                fn jDst =>
                                                  let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                                    let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                                      let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                                                        emitPackDirectArgs (cx, #arity pe, argAtoms, fn dArgs =>
                                                          case #det pe of
                                                            Wam.Det =>
                                                              let val exV = fresh () in
                                                                mkJoin1 ([Ty.bool], fn ok =>
                                                                  M.If (ok,
                                                                    M.Jump (jDst, [aGlob (#gTrueAtom rt)]),
                                                                    letU (appG (#fTrailUndo rt, [mark]),
                                                                      letU (appG (#fSolverRestore rt, [smark]),
                                                                        letU (appG (#fClearWakeups rt, [M.Unit]),
                                                                          M.Jump (jDst, [aGlob (#gFalseAtom rt)]))))),
                                                                fn jR =>
                                                                  M.Handle (
                                                                    letU (appG (dStamp, dArgs), M.Jump (jR, [cBool true])),
                                                                    exV,
                                                                    case #plSupport cx of
                                                                      SOME ps =>
                                                                        let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                                                                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 2), fn isF =>
                                                                            M.If (isF, M.Jump (jR, [cBool false]), M.Raise (aVar exV))))
                                                                    | NONE =>
                                                                        let1 (Ty.exnCon, M.ExnCon (aVar exV), fn ec =>
                                                                          let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnDirectFail rt)), fn isF =>
                                                                            M.If (isF, M.Jump (jR, [cBool false]), M.Raise (aVar exV))))))
                                                              end
                                                          | _ =>
                                                              let1 (Ty.bool, appG (dStamp, dArgs), fn ok =>
                                                                M.If (ok,
                                                                  M.Jump (jDst, [aGlob (#gTrueAtom rt)]),
                                                                  letU (appG (#fTrailUndo rt, [mark]),
                                                                    letU (appG (#fSolverRestore rt, [smark]),
                                                                      letU (appG (#fClearWakeups rt, [M.Unit]),
                                                                        M.Jump (jDst, [aGlob (#gFalseAtom rt)])))))))))))
                                            | NONE =>
                                                emitCallWithDirect (pe, dStamp, argAtoms, stAfter, cont, failFn)
                                          end)
                                      end
                                end
                            | Wam.Throw r =>
                                useReg (rt, st, r, fn (ball, _) =>
                                  letU (appG (#fDoThrow rt, [ball]), failFn ()))
                            | Wam.Builtin (name, argRegs, dstOpt) =>
                                let
                                  fun emitFallback stFallback =
                                    emitFastBuiltinState (cx, name, argRegs, dstOpt, stFallback,
                                      fn st' => lowerInstrs (visiting, rest, st', ost, inTry, failFn),
                                      failFn)
                                in
                                  case (dstOpt, rest) of
                                    (SOME bReg, [Wam.BranchBool (bReg', lTrue, lFalse)]) =>
                                      if bReg = bReg' then
                                        tryEmitFusedBranchState (cx, st, name, argRegs,
                                          fn (lbl, st') => callBlock (visiting, lbl, st', ost, inTry, failFn),
                                          lTrue, lFalse, emitFallback)
                                      else emitFallback st
                                  | _ => emitFallback st
                                end
                            | _ => raise LowerError ("unsupported instruction in pure direct proc " ^ Wam.piToString (#pi proc))
                      end
            end

          val initUnass : int IntMap.map =
            ListPair.foldl (fn (r, h, m) => IntMap.insert (m, r, h)) IntMap.empty (outIndices, rootHoles)
          val initOst : out_state = {unass = initUnass, holeDefs = IntMap.empty}

          val (entryParams, unpackEnv) =
            if null inIndices then
              ([(fresh (), Ty.unit)], fn k => k emptyRegState)
            else if List.length inIndices > maxDirectArity then
              let
                val vecV = fresh ()
                fun unpack (_, [], env, k) = k env
                  | unpack (pos, r :: rs, env, k) =
                      let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, aVar vecV, cInt pos), fn ai =>
                        unpack (pos + 1, rs, regSet (env, r, ai), k))
              in
                ([(vecV, vectorTy termTy)], fn k => unpack (0, inIndices, IntMap.empty, fn e => k (regStateFromEnv e)))
              end
            else
              let
                val ps = List.map (fn r => (r, fresh ())) inIndices
                val env0 = List.foldl (fn ((r, v), m) => regSet (m, r, aVar v)) IntMap.empty ps
              in
                (List.map (fn (_, v) => (v, termTy)) ps, fn k => k (regStateFromEnv env0))
              end

          val entryDef : M.fundef = {
            name = varStamp,
            label = SOME (Wam.piToString (#pi proc) ^ labelSuffix), place = placeOfProc proc,
            tyvars = [],
            params = entryParams,
            result = resTy,
            body = unpackEnv (fn st0 => callBlock (IntMap.empty, #entry proc, st0, initOst, false, directProcFail))
          }

          val blockDefs : M.fundef list =
            IntMap.foldli
              (fn (lbl, bfStamp, acc) =>
                 let
                   val live = liveOf lbl
                   val totalCount = List.length live + outCount
                   val pack = packLive live
                   val (liveParams, unpackLive) =
                     if totalCount = 0 then
                       ([(fresh (), Ty.unit)], fn k => k (emptyRegState, emptyOutState))
                     else if pack then
                       let
                         val vecV = fresh ()
                         fun unpLive (_, [], env, k) = k env
                           | unpLive (i, r :: rs, env, k) =
                               let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, aVar vecV, cInt i), fn v =>
                                 unpLive (i + 1, rs, regSet (env, r, v), k))
                         fun unpOut (_, [], hDefs, k) = k hDefs
                           | unpOut (i, h :: hs, hDefs, k) =
                               let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, aVar vecV, cInt i), fn ov =>
                                 unpOut (i + 1, hs, IntMap.insert (hDefs, h, OEAtom ov), k))
                       in
                         ([(vecV, vectorTy termTy)], fn k =>
                           unpLive (0, live, IntMap.empty, fn env =>
                             unpOut (List.length live, rootHoles, IntMap.empty, fn hDefs =>
                               k (regStateFromEnv env, {unass = IntMap.empty, holeDefs = hDefs}))))
                       end
                     else
                       let
                         val lps = List.map (fn r => (r, fresh ())) live
                         val ops = List.map (fn h => (h, fresh ())) rootHoles
                         val env0 = List.foldl (fn ((r, v), m) => regSet (m, r, aVar v)) IntMap.empty lps
                         val hDefs0 = List.foldl (fn ((h, v), m) => IntMap.insert (m, h, OEAtom (aVar v))) IntMap.empty ops
                       in
                         (List.map (fn (_, v) => (v, termTy)) (lps @ ops),
                          fn k => k (regStateFromEnv env0, {unass = IntMap.empty, holeDefs = hDefs0}))
                       end
                   val body =
                     unpackLive (fn (st0, ost0) =>
                       lowerInstrs (IntMap.insert (IntMap.empty, lbl, ()),
                                    #instrs (blockOf lbl), st0, ost0, false, directProcFail))
                   val bfDef : M.fundef = {
                     name = bfStamp,
                     label = SOME (Wam.piToString (#pi proc) ^ labelSuffix ^ "_b" ^ Int.toString lbl), place = placeOfProc proc,
                     tyvars = [],
                     params = liveParams,
                     result = resTy,
                     body = body
                   }
                 in bfDef :: acc end)
              [] blockFunStamps
        in
          entryDef :: List.rev blockDefs
        end

      val dirSuffix = if isDet then "$det" else "$semidet"
      val directDefs = lowerVariant (directStamp, NONE, dirSuffix)
      val unboxedDefs =
        case unboxedOpt of
          SOME (uStamp, outMask) => lowerVariant (uStamp, SOME (uStamp, outMask), "$unboxed")
        | NONE => []

      val arity = #arity proc
      (* CPS wrapper calling the direct twin, handling DirectFail & DirectEscape *)
      val skW = fresh ()
      val fkW = fresh ()
      val (cpsParams, dCallArgs) =
        if arity = 0 then
          ([(skW, skTy), (fkW, fkTy)], [M.Unit])
        else if arity > maxDirectArity then
          let val v = fresh () in ([(v, vectorTy termTy), (skW, skTy), (fkW, fkTy)], [aVar v]) end
        else
          let val ps = List.tabulate (arity, fn _ => (fresh (), termTy))
          in (ps @ [(skW, skTy), (fkW, fkTy)], List.map (fn (v, _) => aVar v) ps) end

      val escapePayloadTy = Ty.tuple [Ty.int, Ty.arrow (termTy, Ty.unit), termTy]
      val invokeRefTy = Ty.refTy (Ty.arrow (termTy, Ty.unit))
      val ballRefTy = Ty.refTy termTy
      val dummyInv = fresh ()
      val dummyInvDef : M.fundef = {
        name = dummyInv, label = NONE, place = NONE, tyvars = [],
        params = [(fresh (), termTy)], result = Ty.unit,
        body = M.Return (M.Atom M.Unit)
      }
      val cpsBody =
        let
          val exV = fresh ()
        in
          case #plSupport cx of
            SOME ps =>
              let1 (Ty.int, appG (#rtDirectDepth ps, [M.Unit]), fn dd0 =>
                let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, dd0, cInt 1), fn dd1 =>
                  M.Fun ([dummyInvDef],
                    let1 (invokeRefTy, prim1 ("ref_new", Ty.arrow (termTy, Ty.unit), invokeRefTy, aVar dummyInv), fn invRef =>
                      let1 (ballRefTy, prim1 ("ref_new", termTy, ballRefTy, aGlob (#gNilAtom rt)), fn ballRef =>
                        mkJoin1 ([Ty.int], fn st =>
                          M.Case (st, [
                            (1, M.Return (app1 (aVar skW, aVar fkW))),
                            (0, M.Return (app1 (aVar fkW, M.Unit)))
                          ], SOME (
                            let1 (Ty.arrow (termTy, Ty.unit), prim1 ("ref_get", invokeRefTy, Ty.arrow (termTy, Ty.unit), invRef), fn inv =>
                              let1 (termTy, prim1 ("ref_get", ballRefTy, termTy, ballRef), fn ball =>
                                M.Return (app1 (inv, ball)))))),
                        fn jDone =>
                          M.Handle (
                            letU (appG (#rtSetDirectDepth ps, [dd1]),
                              if isDet then
                                letU (appG (directStamp, dCallArgs),
                                  letU (appG (#rtSetDirectDepth ps, [dd0]),
                                    M.Jump (jDone, [cInt 1])))
                              else
                                let1 (Ty.bool, appG (directStamp, dCallArgs), fn ok =>
                                  letU (appG (#rtSetDirectDepth ps, [dd0]),
                                    M.If (ok, M.Jump (jDone, [cInt 1]), M.Jump (jDone, [cInt 0]))))),
                            exV,
                            letU (appG (#rtSetDirectDepth ps, [dd0]),
                              let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                                let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 2), fn isF =>
                                  M.If (isF, M.Jump (jDone, [cInt 0]),
                                    let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 4), fn isE =>
                                      M.If (isE,
                                        let1 (Ty.int, appG (#rtEscapeCdd ps, [aVar exV]), fn cdd =>
                                          let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, dd0, cdd), fn keepU =>
                                            M.If (keepU, M.Raise (aVar exV),
                                              let1 (Ty.arrow (termTy, Ty.unit), appG (#rtEscapeInvoke ps, [aVar exV]), fn inv =>
                                                let1 (termTy, appG (#rtEscapeBall ps, [aVar exV]), fn ball =>
                                                  letU (prim2 ("ref_set", invokeRefTy, Ty.arrow (termTy, Ty.unit), Ty.unit, invRef, inv),
                                                    letU (prim2 ("ref_set", ballRefTy, termTy, Ty.unit, ballRef, ball),
                                                      M.Jump (jDone, [cInt 2])))))))),
                                        M.Raise (aVar exV))))))))))))))
          | NONE =>
              let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gDirectDepth rt)), fn dd0 =>
                let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, dd0, cInt 1), fn dd1 =>
                  M.Fun ([dummyInvDef],
                    let1 (invokeRefTy, prim1 ("ref_new", Ty.arrow (termTy, Ty.unit), invokeRefTy, aVar dummyInv), fn invRef =>
                      let1 (ballRefTy, prim1 ("ref_new", termTy, ballRefTy, aGlob (#gNilAtom rt)), fn ballRef =>
                        mkJoin1 ([Ty.int], fn st =>
                          M.Case (st, [
                            (1, M.Return (app1 (aVar skW, aVar fkW))),
                            (0, M.Return (app1 (aVar fkW, M.Unit)))
                          ], SOME (
                            let1 (Ty.arrow (termTy, Ty.unit), prim1 ("ref_get", invokeRefTy, Ty.arrow (termTy, Ty.unit), invRef), fn inv =>
                              let1 (termTy, prim1 ("ref_get", ballRefTy, termTy, ballRef), fn ball =>
                                M.Return (app1 (inv, ball)))))),
                        fn jDone =>
                          M.Handle (
                            letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd1),
                              if isDet then
                                letU (appG (directStamp, dCallArgs),
                                  letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0),
                                    M.Jump (jDone, [cInt 1])))
                              else
                                let1 (Ty.bool, appG (directStamp, dCallArgs), fn ok =>
                                  letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0),
                                    M.If (ok, M.Jump (jDone, [cInt 1]), M.Jump (jDone, [cInt 0]))))),
                            exV,
                            letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0),
                              let1 (Ty.exnCon, M.ExnCon (aVar exV), fn ec =>
                                let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnDirectFail rt)), fn isF =>
                                  M.If (isF, M.Jump (jDone, [cInt 0]),
                                    let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnDirectEscape rt)), fn isE =>
                                      M.If (isE,
                                        let1 (escapePayloadTy, M.ExnArg (escapePayloadTy, aVar exV), fn ep =>
                                          let1 (Ty.int, M.Select (0, ep), fn cdd =>
                                            let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, dd0, cdd), fn keepU =>
                                              M.If (keepU, M.Raise (aVar exV),
                                                let1 (Ty.arrow (termTy, Ty.unit), M.Select (1, ep), fn inv =>
                                                  let1 (termTy, M.Select (2, ep), fn ball =>
                                                    letU (prim2 ("ref_set", invokeRefTy, Ty.arrow (termTy, Ty.unit), Ty.unit, invRef, inv),
                                                      letU (prim2 ("ref_set", ballRefTy, termTy, Ty.unit, ballRef, ball),
                                                        M.Jump (jDone, [cInt 2]))))))))),
                                        M.Raise (aVar exV))))))))))))))
        end

      val cpsDef : M.fundef = {
        name = cpsStamp,
        label = SOME (Wam.piToString (#pi proc)), place = placeOfProc proc,
        tyvars = [],
        params = cpsParams,
        result = Ty.unit,
        body = cpsBody
      }
    in
      directDefs @ (cpsDef :: unboxedDefs)
    end

  (* Build a direct-style wrapper around a CPS procedure (for shift-free Det/Semidet
     procedures that use local Try/Retry/Cut internally). *)
  fun mkDirectTwinFromCps (cx : ctx, proc : Wam.proc, cpsStamp : int, directStamp : int) : M.fundef =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
      val ct = #ct rt
      val isDet = #det proc = Wam.Det
      val resTy = if isDet then Ty.unit else Ty.bool
      val arity = #arity proc
      val (dirParams, cpsArgAtoms) =
        if arity = 0 then ([(fresh (), Ty.unit)], [])
        else if arity > maxDirectArity then
          let val v = fresh () in ([(v, vectorTy termTy)], [aVar v]) end
        else
          let val ps = List.tabulate (arity, fn _ => (fresh (), termTy))
          in (ps, List.map (fn (v, _) => aVar v) ps) end
      val exV = fresh ()
      val body =
        case #plSupport cx of
          SOME ps =>
            let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
              let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                  let1 (Ty.int, appG (#rtDirectDepth ps, [M.Unit]), fn dd0 =>
                    let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, dd0, cInt 1), fn dd1 =>
                      mkFun1 (NONE, fkTy, Ty.unit, fn _ =>
                        M.Return (appG (#rtRaiseDirectSucceeded ps, [M.Unit])),
                      fn skWin =>
                        mkFun1 (NONE, Ty.unit, Ty.unit, fn _ => M.Return (M.Atom M.Unit), fn fkStop =>
                          M.Handle (
                            letU (appG (#rtSetDirectDepth ps, [dd1]),
                              letU (appG (cpsStamp, cpsArgAtoms @ [skWin, fkStop]),
                                letU (appG (#rtSetDirectDepth ps, [dd0]),
                                  letU (appG (#fTrailUndo rt, [mark]),
                                    letU (appG (#fSolverRestore rt, [smark]),
                                      letU (appG (#fClearWakeups rt, [M.Unit]),
                                        if isDet then M.Return (appG (#rtRaiseDirectFail ps, [M.Unit]))
                                        else M.Return (M.Atom (cBool false)))))))),
                            exV,
                            letU (appG (#rtSetDirectDepth ps, [dd0]),
                              let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                                let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 3), fn isWin =>
                                  M.If (isWin,
                                    if isDet then M.Return (M.Atom M.Unit) else M.Return (M.Atom (cBool true)),
                                    M.Raise (aVar exV)))))))))))))
        | NONE =>
            let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
          let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
            let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
              let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (#gDirectDepth rt)), fn dd0 =>
                let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, dd0, cInt 1), fn dd1 =>
                  mkFun1 (NONE, fkTy, Ty.unit, fn _ =>
                    let1 (Ty.exn, M.MkExn (aGlob (#gExnDirectSucceeded rt), M.Unit), fn ex => M.Raise ex),
                  fn skWin =>
                    mkFun1 (NONE, Ty.unit, Ty.unit, fn _ => M.Return (M.Atom M.Unit), fn fkStop =>
                      M.Handle (
                        letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd1),
                          letU (appG (cpsStamp, cpsArgAtoms @ [skWin, fkStop]),
                            letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0),
                              letU (appG (#fTrailUndo rt, [mark]),
                                letU (appG (#fSolverRestore rt, [smark]),
                                  letU (appG (#fClearWakeups rt, [M.Unit]),
                                    if isDet then
                                      let1 (Ty.exn, M.MkExn (aGlob (#gExnDirectFail rt), M.Unit), fn ex => M.Raise ex)
                                    else M.Return (M.Atom (cBool false)))))))),
                        exV,
                        letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), dd0),
                          let1 (Ty.exnCon, M.ExnCon (aVar exV), fn ec =>
                            let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnDirectSucceeded rt)), fn isWin =>
                              M.If (isWin,
                                if isDet then M.Return (M.Atom M.Unit) else M.Return (M.Atom (cBool true)),
                                M.Raise (aVar exV)))))))))))))
    in
      {name = directStamp,
       label = SOME (Wam.piToString (#pi proc) ^ (if isDet then "$det" else "$semidet")), place = placeOfProc proc,
       tyvars = [],
       params = dirParams,
       result = resTy,
       body = body}
    end

  (* ---- Entry point builder (`Mid.Do`) ---- *)

  fun buildEntry (cx : ctx) : M.exp =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
      val ct = #ct rt
      val opts = #opts cx
      val report = #reportOutcome opts
      fun printIf s =
        if not report then M.Atom M.Unit
        else
          case #plSupport cx of
            SOME ps => appG (#rtWriteString ps, [cStr s])
          | NONE => prim1 ("print", Ty.string, Ty.unit, cStr s)

      fun initPlSupport (body : M.exp) : M.exp = body

      fun resetCtrl (mark, smark, restoreCtrlOpt, k) =
        let
          val base =
            case #plSupport cx of
              SOME ps =>
                let val k1 = letU (appG (#rtSetDirectDepth ps, [cInt 0]), k) in
                  case restoreCtrlOpt of
                    SOME rc => letU (app1 (rc, M.Unit), k1)
                  | NONE => k1
                end
            | NONE =>
                letU (prim2 ("ref_set", Ty.refTy (Ty.list (#catcherTy ct)), Ty.list (#catcherTy ct), Ty.unit, aGlob (#gCatchers rt), cNil (#catcherTy ct)),
                  letU (prim2 ("ref_set", Ty.refTy (Ty.list (#promptTy ct)), Ty.list (#promptTy ct), Ty.unit, aGlob (#gPrompts rt), cNil (#promptTy ct)),
                    letU (appG (#fSyncPromptDepth rt, [M.Unit]),
                      letU (prim2 ("ref_set", Ty.refTy (Ty.list (#delimTy ct)), Ty.list (#delimTy ct), Ty.unit, aGlob (#gDelims rt), cNil (#delimTy ct)),
                        letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (#gDirectDepth rt), cInt 0), k)))))
        in
          letU (appG (#fTrailUndo rt, [mark]),
            letU (appG (#fSolverRestore rt, [smark]),
              letU (appG (#fClearWakeups rt, [M.Unit]), base)))
        end

      fun runOneFirst (pi : Wam.pi, onSuccess : M.exp) : M.exp =
        let
          val pe = lookupProc (cx, pi)
          val () = if #arity pe = 0 then ()
                   else raise LowerError ("entry goal " ^ Wam.piToString pi ^ " must have arity 0")
          val exV = fresh ()
          fun handleUncaught (jDone, restoreCtrlOpt, mark, smark, kBody) =
            M.Handle (
              kBody,
              exV,
              let1 (Ty.exnCon, M.ExnCon (aVar exV), fn ec =>
                let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnFirstFound rt)), fn isFound =>
                  M.If (isFound, M.Jump (jDone, [cInt 0]),
                    case #plSupport cx of
                      SOME ps =>
                        let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 1), fn isUnc =>
                            M.If (isUnc, M.Jump (jDone, [cInt 2]), M.Raise (aVar exV))))
                    | NONE =>
                        let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnUncaught rt)), fn isUnc =>
                          M.If (isUnc, M.Jump (jDone, [cInt 2]), M.Raise (aVar exV)))))))
          fun withCtrlSaved k =
            case #plSupport cx of
              SOME ps =>
                let1 (fkTy, appG (#rtSaveCtrl ps, [M.Unit]), fn rc => k (SOME rc))
            | NONE => k NONE
        in
          let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
            let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
              let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                withCtrlSaved (fn restoreCtrlOpt =>
                  mkFun1 (NONE, fkTy, Ty.unit, fn _ =>
                    let1 (Ty.exn, M.MkExn (aGlob (#gExnFirstFound rt), M.Unit), fn ex => M.Raise ex),
                  fn topSk =>
                    mkFun1 (NONE, Ty.unit, Ty.unit, fn _ => M.Return (M.Atom M.Unit), fn topFk =>
                      mkJoin1 ([Ty.int], fn status =>
                        resetCtrl (mark, smark, restoreCtrlOpt,
                          M.Case (status, [
                            (0, onSuccess),
                            (1, letU (printIf "FAILURE\n",
                                  if report then M.Return (M.Atom M.Unit)
                                  else M.Return (prim1 ("exit", Ty.int, Ty.unit, cInt 1))))
                          ], SOME (
                            letU (printIf "UNCAUGHT\n",
                              if report then M.Return (M.Atom M.Unit)
                              else M.Return (prim1 ("exit", Ty.int, Ty.unit, cInt 2)))))),
                      fn jDone =>
                        handleUncaught (jDone, restoreCtrlOpt, mark, smark,
                          letU (appG (#cpsStamp pe, [topSk, topFk]), M.Jump (jDone, [cInt 1]))))))))))
        end

      fun runAllGoal (pi : Wam.pi, limOpt : int option) : M.exp =
        let
          val pe = lookupProc (cx, pi)
          val () = if #arity pe = 0 then ()
                   else raise LowerError ("entry goal " ^ Wam.piToString pi ^ " must have arity 0")
          val exV = fresh ()
          fun withCtrlSaved k =
            case #plSupport cx of
              SOME ps =>
                let1 (fkTy, appG (#rtSaveCtrl ps, [M.Unit]), fn rc => k (SOME rc))
            | NONE => k NONE
        in
          let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
            let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
              let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                withCtrlSaved (fn restoreCtrlOpt =>
                  let1 (Ty.refTy Ty.int, prim1 ("ref_new", Ty.int, Ty.refTy Ty.int, cInt 0), fn cntRef =>
                    mkFun1 (NONE, fkTy, Ty.unit, fn fk =>
                      let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, cntRef), fn c =>
                        let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, c, cInt 1), fn c1 =>
                          letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, cntRef, c1),
                            case limOpt of
                              SOME lim =>
                                let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, c1, cInt lim), fn stop =>
                                  M.If (stop,
                                    let1 (Ty.exn, M.MkExn (aGlob (#gExnDone rt), M.Unit), fn ex => M.Raise ex),
                                    M.Return (app1 (fk, M.Unit))))
                            | NONE => M.Return (app1 (fk, M.Unit))))),
                    fn topSk =>
                      mkFun1 (NONE, Ty.unit, Ty.unit, fn _ => M.Return (M.Atom M.Unit), fn topFk =>
                        mkJoin1 ([Ty.int], fn status =>
                          resetCtrl (mark, smark, restoreCtrlOpt,
                            M.Case (status, [
                              (0, M.Return (printIf "SUCCESS\n"))
                            ], SOME (M.Return (printIf "UNCAUGHT\n")))),
                        fn jDone =>
                          M.Handle (
                            letU (appG (#cpsStamp pe, [topSk, topFk]), M.Jump (jDone, [cInt 0])),
                            exV,
                            let1 (Ty.exnCon, M.ExnCon (aVar exV), fn ec =>
                              let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnDone rt)), fn isDone =>
                                M.If (isDone, M.Jump (jDone, [cInt 0]),
                                  case #plSupport cx of
                                    SOME ps =>
                                      let1 (Ty.int, appG (#rtExnKind ps, [aVar exV]), fn kind =>
                                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt 1), fn isUnc =>
                                          M.If (isUnc, M.Jump (jDone, [cInt 2]), M.Raise (aVar exV))))
                                  | NONE =>
                                      let1 (Ty.bool, prim2 ("ptr_eq", Ty.exnCon, Ty.exnCon, Ty.bool, ec, aGlob (#gExnUncaught rt)), fn isUnc =>
                                        M.If (isUnc, M.Jump (jDone, [cInt 2]), M.Raise (aVar exV)))))))))))))))
        end

      fun runInitList [] = M.Return (printIf "SUCCESS\n")
        | runInitList (pi :: rest) = runOneFirst (pi, runInitList rest)

      fun runInitListSilent [] = M.Return (M.Atom M.Unit)
        | runInitListSilent (pi :: rest) = runOneFirst (pi, runInitListSilent rest)
    in
      (fn (initWrap : M.exp -> M.exp) =>
         case #entry opts of
           EntryNone => M.Return (M.Atom M.Unit)
         | EntryLibrary =>
             initWrap (runInitListSilent (#init (#prog cx)))
         | EntryInit =>
             (case #init (#prog cx) of
                [] => if #initRuntime rt then M.Return (M.Atom M.Unit) else initWrap (M.Return (M.Atom M.Unit))
              | goals => initWrap (runInitList goals))
         | EntryFirst pi => initWrap (runOneFirst (pi, M.Return (printIf "SUCCESS\n")))
         | EntryAll (pi, limOpt) => initWrap (runAllGoal (pi, limOpt)))
      initPlSupport
    end

  fun hasDigitAfter (prefix : string, s : string) : bool =
    String.isPrefix prefix s
    andalso String.size s > String.size prefix
    andalso Char.isDigit (String.sub (s, String.size prefix))

  fun isPrivateHelper (nm : string) : bool =
    hasDigitAfter ("$ite_", nm) orelse hasDigitAfter ("$cond_", nm)
    orelse hasDigitAfter ("$catch_", nm) orelse hasDigitAfter ("$call_", nm)
    orelse hasDigitAfter ("$init_meta_", nm) orelse hasDigitAfter ("$init_dyn_", nm)
    orelse hasDigitAfter ("$init_tbl_", nm) orelse hasDigitAfter ("$init_", nm)
    orelse nm = "$query" orelse hasDigitAfter ("$query_", nm)

  fun isRuntimeDispatchStub (p : Wam.proc) : bool =
    let
      val metaOpaquePi : Wam.pi = {module = "system", name = "$meta_call_opaque", arity = 2}
      val callCompiledPi : Wam.pi = {module = "user", name = "$call_compiled", arity = 2}
    in
      not (Wam.piEq (#pi p, callCompiledPi))
      andalso
      (case #blocks p of
         [b] =>
           (case List.rev (#instrs b) of
              Wam.Execute (q, _) :: _ => Wam.piEq (q, metaOpaquePi)
            | _ => false)
       | _ => false)
    end

  fun buildConfigSpecTerm (termTy : Ty.ty, config : config_spec, k : M.atom -> M.exp) : M.exp =
    let
      val flags =
        (if #swiMode config then 1 else 0)
        + (if #quintusMode config then 2 else 0)
      val unkStr = if #unknownFail config then "fail" else "error"
      val ocStr =
        case #occursCheck config of
          PlTerm.OccursFalse => "false"
        | PlTerm.OccursTrue => "true"
        | PlTerm.OccursError => "error"
      fun buildExtList ([], cont) =
            let1 (termTy, M.Con (tagAtom, termTy, cInt PlTerm.atomNil), cont)
        | buildExtList (e :: es, cont) =
            buildExtList (es, fn tl =>
              let1 (termTy, M.Con (tagString, termTy, cStr e), fn hd =>
                mkConN (tagList, termTy, [termTy, termTy], [hd, tl], cont)))
    in
      buildExtList (#extensions config, fn extsT =>
        let1 (termTy, M.Con (tagString, termTy, cStr ocStr), fn ocT =>
          let1 (termTy, M.Con (tagString, termTy, cStr unkStr), fn unkT =>
            let1 (termTy, M.Con (tagString, termTy, cStr (#entryModule config)), fn emT =>
              let1 (termTy, M.Con (tagFix, termTy, cInt flags), fn fT =>
                mkConN (tagList, termTy, [termTy, termTy], [ocT, extsT], fn p3 =>
                  mkConN (tagList, termTy, [termTy, termTy], [unkT, p3], fn p2 =>
                    mkConN (tagList, termTy, [termTy, termTy], [emT, p2], fn p1 =>
                      mkConN (tagList, termTy, [termTy, termTy], [fT, p1], k)))))))))
    end

  fun buildEntryWithMeta
      (cx : ctx, umeta : unit_meta, wholeSupport : bool, configOpt : config_spec option,
       localProcs : (Wam.proc * proc_entry) list) : M.fundef list * M.exp =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
      val opts = #opts cx
      val expSet : unit StringMap.map =
        List.foldl (fn (pi, m) => StringMap.insert (m, piKey pi, ())) StringMap.empty (#exportedPis umeta)

      fun wrapUnitInit (body : M.exp) : M.fundef list * M.exp =
        case #plSupport cx of
          NONE => ([], body)
        | SOME ps =>
            let
              (* 6. Register predicates in PlSupport registry (skip private helpers, query driver, and dispatch stubs) *)
              fun isRegTarget (p : Wam.proc) =
                let val pi = #pi p in
                  not (isRuntimeDispatchStub p)
                  andalso not (isPrivateHelper (#name pi))
                  andalso not (#module pi = "user" andalso #name pi = "$rprolog_query_driver" andalso #arity pi = 0)
                end

              val initFunsRev : M.fundef list ref = ref []

              fun mkMetaWrapperDef (p : Wam.proc, pe : proc_entry) : int =
                let
                  val ar = #arity p
                  val wSt = fresh ()
                  val gV = fresh ()
                  val goal = aVar gV
                  val wBody =
                    let1 (skTy, appG (#rtMetaGetSk ps, [M.Unit]), fn sk =>
                      let1 (fkTy, appG (#rtMetaGetFk ps, [M.Unit]), fn fk =>
                        emitDeref (rt, goal, fn dg =>
                          if ar = 0 then
                            M.Return (appG (#cpsStamp pe, [sk, fk]))
                          else
                            let
                              fun unpackArgs kArgs =
                                case ar of
                                  1 =>
                                    M.Case (dg, [
                                      (tagStr1, decon2 (tagStr1, termTy, [Ty.int, termTy], dg, fn (_, a1) => kArgs [a1])),
                                      (tagStr, decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], dg, fn (_, v) =>
                                        let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v, cInt 0), fn a1 => kArgs [a1])))
                                    ], SOME (M.Return (app1 (fk, M.Unit))))
                                | 2 =>
                                    M.Case (dg, [
                                      (tagStr2, decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], dg, fn (_, a1, a2) => kArgs [a1, a2])),
                                      (tagList, decon2 (tagList, termTy, [termTy, termTy], dg, fn (h, tl) => kArgs [h, tl])),
                                      (tagStr, decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], dg, fn (_, v) =>
                                        let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v, cInt 0), fn a1 =>
                                          let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v, cInt 1), fn a2 =>
                                            kArgs [a1, a2]))))
                                    ], SOME (M.Return (app1 (fk, M.Unit))))
                                | 3 =>
                                    M.Case (dg, [
                                      (tagStr3, decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], dg, fn (_, a1, a2, a3) => kArgs [a1, a2, a3])),
                                      (tagStr, decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], dg, fn (_, v) =>
                                        let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v, cInt 0), fn a1 =>
                                          let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v, cInt 1), fn a2 =>
                                            let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v, cInt 2), fn a3 =>
                                              kArgs [a1, a2, a3])))))
                                    ], SOME (M.Return (app1 (fk, M.Unit))))
                                | _ =>
                                    M.Case (dg, [
                                      (tagStr, decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], dg, fn (_, v) =>
                                        let
                                          fun getN (i, acc) =
                                            if i >= ar then kArgs (List.rev acc)
                                            else
                                              let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, v, cInt i), fn ai =>
                                                getN (i + 1, ai :: acc))
                                        in
                                          getN (0, [])
                                        end))
                                    ], SOME (M.Return (app1 (fk, M.Unit))))
                            in
                              unpackArgs (fn args =>
                                emitPackArgs (cx, ar, args, fn callArgs =>
                                  M.Return (appG (#cpsStamp pe, callArgs @ [sk, fk]))))
                            end)))
                  val wDef : M.fundef = {
                    name = wSt, label = NONE, place = NONE, tyvars = [],
                    params = [(gV, termTy)], result = Ty.unit, body = wBody
                  }
                in
                  initFunsRev := wDef :: (!initFunsRev);
                  wSt
                end

              fun chunkList (n : int, xs : 'a list) : 'a list list =
                let
                  fun takeN (0, ys, acc) = (List.rev acc, ys)
                    | takeN (_, [], acc) = (List.rev acc, [])
                    | takeN (k, y :: ys, acc) = takeN (k - 1, ys, y :: acc)
                  fun go [] = []
                    | go ys =
                        let val (hdChunk, tl) = takeN (n, ys, []) in
                          hdChunk :: go tl
                        end
                in
                  go xs
                end

              fun emitRegPredItem ((p, pe), k : M.exp) : M.exp =
                let
                  val pi = #pi p
                  val isExp = #module pi = "user" orelse Option.isSome (StringMap.find (expSet, piKey pi))
                  val isPriv = String.isPrefix "$" (#name pi)
                  val isBootIso = (#bootIso umeta) andalso (#module pi = "user") andalso not isPriv
                  val isAutoExt = #autoExt umeta
                  val flags =
                    (if isExp then 1 else 0)
                    + (if isBootIso then 2 else 0)
                    + (if isAutoExt then 4 else 0)
                    + (if isPriv then 8 else 0)
                  val wSt = mkMetaWrapperDef (p, pe)
                in
                  let1 (termTy, M.Con (tagString, termTy, cStr (#module pi)), fn mT =>
                    let1 (termTy, M.Con (tagString, termTy, cStr (#name pi)), fn nT =>
                      let1 (termTy, M.Con (tagFix, termTy, cInt (#arity pi)), fn aT =>
                        let1 (termTy, M.Con (tagFix, termTy, cInt flags), fn fT =>
                          mkConN (tagList, termTy, [termTy, termTy], [aT, fT], fn p3 =>
                            mkConN (tagList, termTy, [termTy, termTy], [nT, p3], fn p2 =>
                              mkConN (tagList, termTy, [termTy, termTy], [mT, p2], fn spec =>
                                letU (appG (#rtRegisterPredMeta ps, [spec]),
                                  letU (appG (#rtRegisterPredFn ps, [aGlob wSt]), k)))))))))
                end

              fun regPreds (items, k : M.exp) : M.exp =
                let
                  val targets = List.filter (fn (p, _) => isRegTarget p) items
                  val chunks = chunkList (16, targets)
                  fun callChunks ([], rest) = rest
                    | callChunks (ch :: cs, rest) =
                        let
                          val cSt = fresh ()
                          val cBody = List.foldr emitRegPredItem (M.Return (M.Atom M.Unit)) ch
                          val cDef : M.fundef = {
                            name = cSt, label = NONE, place = NONE, tyvars = [],
                            params = [(fresh (), Ty.unit)], result = Ty.unit, body = cBody
                          }
                        in
                          initFunsRev := cDef :: (!initFunsRev);
                          letU (appG (cSt, [M.Unit]), callChunks (cs, rest))
                        end
                in
                  callChunks (chunks, k)
                end

              fun emitRegAliasItem (al : meta_alias, k : M.exp) : M.exp =
                let1 (termTy, M.Con (tagString, termTy, cStr (#aliasMod al)), fn amT =>
                  let1 (termTy, M.Con (tagString, termTy, cStr (#aliasName al)), fn anT =>
                    let1 (termTy, M.Con (tagFix, termTy, cInt (#arity al)), fn arT =>
                      let1 (termTy, M.Con (tagString, termTy, cStr (#tgtMod al)), fn tmT =>
                        let1 (termTy, M.Con (tagString, termTy, cStr (#tgtName al)), fn tnT =>
                          let1 (termTy, M.Con (tagFix, termTy, cInt (if #exported al then 1 else 0)), fn eT =>
                            mkConN (tagList, termTy, [termTy, termTy], [tnT, eT], fn p5 =>
                              mkConN (tagList, termTy, [termTy, termTy], [tmT, p5], fn p4 =>
                                mkConN (tagList, termTy, [termTy, termTy], [arT, p4], fn p3 =>
                                  mkConN (tagList, termTy, [termTy, termTy], [anT, p3], fn p2 =>
                                    mkConN (tagList, termTy, [termTy, termTy], [amT, p2], fn spec =>
                                      letU (appG (#rtRegisterAlias ps, [spec]), k))))))))))))

              fun regAliases (als : meta_alias list, k : M.exp) : M.exp =
                let
                  val chunks = chunkList (16, als)
                  fun callChunks ([], rest) = rest
                    | callChunks (ch :: cs, rest) =
                        let
                          val cSt = fresh ()
                          val cBody = List.foldr emitRegAliasItem (M.Return (M.Atom M.Unit)) ch
                          val cDef : M.fundef = {
                            name = cSt, label = NONE, place = NONE, tyvars = [],
                            params = [(fresh (), Ty.unit)], result = Ty.unit, body = cBody
                          }
                        in
                          initFunsRev := cDef :: (!initFunsRev);
                          letU (appG (cSt, [M.Unit]), callChunks (cs, rest))
                        end
                in
                  callChunks (chunks, k)
                end

              fun regWakeupHook k =
                case #wakeupHook opts of
                  NONE => k
                | SOME wpi =>
                    let val hookPe = lookupProc (cx, wpi) in
                      mkFun1 (NONE, termTy, Ty.unit, fn item =>
                        let1 (skTy, appG (#rtWakeupGetSk ps, [M.Unit]), fn wSk =>
                          let1 (fkTy, appG (#rtWakeupGetFk ps, [M.Unit]), fn wFk =>
                            M.Case (item, [
                              (tagStr,
                               decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], item, fn (_, vec) =>
                                 let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt 1), fn modTerm =>
                                   let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt 2), fn aval =>
                                     let1 (termTy, prim2 ("vector_sub", vectorTy termTy, Ty.int, termTy, vec, cInt 3), fn bval =>
                                       M.Return (appG (#cpsStamp hookPe, [modTerm, aval, bval, wSk, wFk])))))))
                            ], SOME (M.Return (app1 (wSk, wFk)))))),
                      fn hookWrapper =>
                        letU (appG (#rtSetWakeupHook ps, [hookWrapper]), k))
                    end

              fun initMapArrays k =
                let
                  val numAtoms = List.length (#standaloneAtoms rt)
                  val numFuncs = List.length (#standaloneFunctors rt)
                  val loopA = fresh ()
                  val iA = fresh ()
                  fun afterAtom (gAid : M.atom) =
                    letU (prim3 ("array_update", arrayTy Ty.int, Ty.int, Ty.int, Ty.unit, aGlob (#gAtomMap rt), aVar iA, gAid),
                      let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iA, cInt 1), fn i1 =>
                        M.Return (M.App (aVar loopA, [i1]))))
                  val loopADef : M.fundef = {
                    name = loopA, label = NONE, place = NONE, tyvars = [], params = [(iA, Ty.int)], result = Ty.unit,
                    body =
                      let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iA, cInt numAtoms), fn done =>
                        M.If (done, M.Return (M.Atom M.Unit),
                          if #initRuntime rt then afterAtom (aVar iA)
                          else
                            let1 (Ty.string, prim2 ("vector_sub", vectorTy Ty.string, Ty.int, Ty.string, aGlob (#gAtomNames rt), aVar iA), fn s =>
                              let1 (Ty.int, appG (#rtInternAtom ps, [s]), afterAtom))))
                  }
                  val loopF = fresh ()
                  val iF = fresh ()
                  val pairIntTy = Ty.tuple [Ty.int, Ty.int]
                  fun afterFun (gFid : M.atom) =
                    letU (prim3 ("array_update", arrayTy Ty.int, Ty.int, Ty.int, Ty.unit, aGlob (#gFunctorMap rt), aVar iF, gFid),
                      let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar iF, cInt 1), fn i1 =>
                        M.Return (M.App (aVar loopF, [i1]))))
                  val loopFDef : M.fundef = {
                    name = loopF, label = NONE, place = NONE, tyvars = [], params = [(iF, Ty.int)], result = Ty.unit,
                    body =
                      let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aVar iF, cInt numFuncs), fn done =>
                        M.If (done, M.Return (M.Atom M.Unit),
                          if #initRuntime rt then afterFun (aVar iF)
                          else
                            let1 (pairIntTy, prim2 ("vector_sub", vectorTy pairIntTy, Ty.int, pairIntTy, aGlob (#gFunctorSpecs rt), aVar iF), fn spec =>
                              let1 (Ty.int, M.Select (0, spec), fn la =>
                                let1 (Ty.int, M.Select (1, spec), fn ar =>
                                  let1 (Ty.int, prim2 ("array_sub", arrayTy Ty.int, Ty.int, Ty.int, aGlob (#gAtomMap rt), la), fn ga =>
                                    let1 (termTy, M.Con (tagFix, termTy, ga), fn at =>
                                      let1 (termTy, M.Con (tagFix, termTy, ar), fn rt' =>
                                        mkConN (tagList, termTy, [termTy, termTy], [at, rt'], fn pair =>
                                          let1 (Ty.int, appG (#rtInternFunctor ps, [pair]), afterFun))))))))))
                  }
                in
                  M.Fun ([loopADef],
                    letU (M.App (aVar loopA, [cInt 0]),
                      M.Fun ([loopFDef],
                        letU (M.App (aVar loopF, [cInt 0]), k))))
                end

              val initCore =
                if wholeSupport then
                  regWakeupHook body
                else
                  initMapArrays (regWakeupHook (regAliases (#aliases umeta, regPreds (localProcs, body))))
              val withRuntimeInit =
                if not (#initRuntime rt) then initCore
                else
                  let
                    val eOcc =
                      case configOpt of
                        SOME cfg =>
                          buildConfigSpecTerm (termTy, cfg, fn spec =>
                            letU (appG (#rtConfigure ps, [spec]), initCore))
                      | NONE =>
                          (case #occursCheck opts of
                             PlTerm.OccursFalse => initCore
                           | occ =>
                               let val valName = case occ of PlTerm.OccursTrue => "true" | _ => "error"
                               in
                                 let1 (termTy, M.Con (tagString, termTy, cStr "set_prolog_flag"), fn bName =>
                                   let1 (Ty.int, appG (#rtInternAtom ps, [cStr "occurs_check"]), fn fAid =>
                                     let1 (termTy, M.Con (tagAtom, termTy, fAid), fn fTerm =>
                                       let1 (Ty.int, appG (#rtInternAtom ps, [cStr valName]), fn vAid =>
                                         let1 (termTy, M.Con (tagAtom, termTy, vAid), fn vTerm =>
                                           emitVector (termTy, aGlob (#gNilAtom rt), [bName, fTerm, vTerm], fn vec =>
                                             let1 (Ty.int, appG (#rtBuiltinVec ps, [vec]), fn _ => initCore)))))))
                               end)
                    val eFunctors =
                      if not (null (#standaloneFunctors rt)) then
                        letU (appG (#rtSetFunctors ps, [aGlob (#gFunctorSpecs rt)]), eOcc)
                      else eOcc
                    val eAtoms =
                      if not (null (#standaloneAtoms rt)) then
                        letU (appG (#rtSetAtoms ps, [aGlob (#gAtomNames rt)]), eFunctors)
                      else eFunctors
                  in
                    letU (appG (#rtInit ps, [M.Unit]), eAtoms)
                  end
            in
              (List.rev (!initFunsRev), withRuntimeInit)
            end

      val entryOnly = buildEntry cx
    in
      case (#entry opts, #plSupport cx) of
        (EntryNone, _) => ([], M.Return (M.Atom M.Unit))
      | (EntryInit, SOME _) => wrapUnitInit entryOnly
      | (_, SOME _) => wrapUnitInit entryOnly
      | (_, NONE) => ([], entryOnly)
    end

  (* ---- Decoupled cross-unit $meta_call family ---- *)

  fun synthesizeDecoupledMetaFuns
      (cx : ctx, ps : pl_support_syms,
       stamps : {repeatSt : int, metaCall1St : int, opaque2St : int, cut3St : int,
                 expOpaque2St : int, expCut3St : int, callCompiled2St : int}) : M.fundef list =
    let
      val rt = #rt cx
      val termTy = #termTy (#tt rt)
      val ct = #ct rt
      val repeatSt = #repeatSt stamps
      val metaCall1St = #metaCall1St stamps
      val opaque2St = #opaque2St stamps
      val cut3St = #cut3St stamps
      val expOpaque2St = #expOpaque2St stamps
      val expCut3St = #expCut3St stamps
      val callCompiled2St = #callCompiled2St stamps

      fun internA (nm : string, k : M.atom -> M.exp) : M.exp =
        let1 (Ty.int, appG (#rtInternAtom ps, [cStr nm]), k)

      fun internF (nm : string, ar : int, k : M.atom -> M.exp) : M.exp =
        internA (nm, fn aid =>
          let1 (termTy, M.Con (tagFix, termTy, aid), fn at =>
            let1 (termTy, M.Con (tagFix, termTy, cInt ar), fn rt' =>
              mkConN (tagList, termTy, [termTy, termTy], [at, rt'], fn pair =>
                let1 (Ty.int, appG (#rtInternFunctor ps, [pair]), k)))))

      fun mkAtomTerm (nm : string, k : M.atom -> M.exp) : M.exp =
        internA (nm, fn aid => let1 (termTy, M.Con (tagAtom, termTy, aid), k))

      fun mkStr1Term (nm : string, a1 : M.atom, k : M.atom -> M.exp) : M.exp =
        internF (nm, 1, fn fid => mkConN (tagStr1, termTy, [Ty.int, termTy], [fid, a1], k))

      fun mkStr2Term (nm : string, a1 : M.atom, a2 : M.atom, k : M.atom -> M.exp) : M.exp =
        internF (nm, 2, fn fid => mkConN (tagStr2, termTy, [Ty.int, termTy, termTy], [fid, a1, a2], k))

      fun throwSimpleIso (errKind : string, arg1 : M.atom, arg2Opt : M.atom option, ctxName : string) : M.exp =
        let
          fun wrapCtx inner =
            mkAtomTerm (ctxName, fn ctxT =>
              mkStr2Term ("error", inner, ctxT, fn errT =>
                M.Return (appG (#fDoThrow rt, [errT]))))
        in
          case arg2Opt of
            NONE =>
              (case errKind of
                 "instantiation_error" => mkAtomTerm ("instantiation_error", wrapCtx)
               | _ => mkStr1Term (errKind, arg1, wrapCtx))
          | SOME arg2 => mkStr2Term (errKind, arg1, arg2, wrapCtx)
        end

      fun goalPiTerm (goal : M.atom, k : M.atom -> M.exp) : M.exp =
        let
          fun fromFid (fid : M.atom, jPi : int) =
            let1 (Ty.int, appG (#rtFunctorAtom ps, [fid]), fn aid =>
              let1 (Ty.int, appG (#rtFunctorArity ps, [fid]), fn ar =>
                let1 (termTy, M.Con (tagAtom, termTy, aid), fn nmT =>
                  let1 (termTy, M.Con (tagFix, termTy, ar), fn arT =>
                    mkStr2Term ("/", nmT, arT, fn piT => M.Jump (jPi, [piT]))))))
        in
          mkJoin1 ([termTy], k, fn jPi =>
            M.Case (goal, [
              (tagAtom,
               let1 (Ty.int, M.Decon (tagAtom, termTy, goal), fn aid =>
                 let1 (termTy, M.Con (tagAtom, termTy, aid), fn nmT =>
                   let1 (termTy, M.Con (tagFix, termTy, cInt 0), fn arT =>
                     mkStr2Term ("/", nmT, arT, fn piT => M.Jump (jPi, [piT])))))),
              (tagList,
               mkAtomTerm (".", fn dotT =>
                 let1 (termTy, M.Con (tagFix, termTy, cInt 2), fn arT =>
                   mkStr2Term ("/", dotT, arT, fn piT => M.Jump (jPi, [piT]))))),
              (tagStr1, decon2 (tagStr1, termTy, [Ty.int, termTy], goal, fn (fid, _) => fromFid (fid, jPi))),
              (tagStr2, decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], goal, fn (fid, _, _) => fromFid (fid, jPi))),
              (tagStr3, decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], goal, fn (fid, _, _, _) => fromFid (fid, jPi))),
              (tagStr, decon2 (tagStr, termTy, [Ty.int, vectorTy termTy], goal, fn (fid, _) => fromFid (fid, jPi)))
            ], SOME (M.Jump (jPi, [goal]))))
        end

      val repeatDef : M.fundef =
        let val skV = fresh () val fkV = fresh () in
          {name = repeatSt, label = SOME "system:$repeat/0", place = NONE, tyvars = [],
           params = [(skV, skTy), (fkV, fkTy)], result = Ty.unit,
           body =
             mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
               M.Return (appG (repeatSt, [aVar skV, aVar fkV])),
             fn repFk => M.Return (app1 (aVar skV, repFk)))}
        end

      val metaCall1Def : M.fundef =
        let val g0V = fresh () val skV = fresh () val fkV = fresh () in
          {name = metaCall1St, label = SOME "system:$meta_call/1", place = NONE, tyvars = [],
           params = [(g0V, termTy), (skV, skTy), (fkV, fkTy)], result = Ty.unit,
           body =
             emitDeref (rt, aVar g0V, fn goal =>
               let
                 fun defaultCall () =
                   let1 (Ty.int, appG (#rtModeFlags ps, [M.Unit]), fn flags =>
                     let1 (Ty.int, prim2 ("int_div", Ty.int, Ty.int, Ty.int, flags, cInt 2), fn d2 =>
                       let1 (Ty.int, prim2 ("int_mod", Ty.int, Ty.int, Ty.int, d2, cInt 2), fn qBit =>
                         let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, qBit, cInt 1), fn isQ =>
                           M.If (isQ,
                             let1 (Ty.string, appG (#rtEntryModule ps, [M.Unit]), fn defNm =>
                               let1 (Ty.int, appG (#rtInternAtom ps, [defNm]), fn defAid =>
                                 let1 (termTy, M.Con (tagAtom, termTy, defAid), fn defMod =>
                                   M.Return (appG (opaque2St, [defMod, goal, aVar skV, aVar fkV]))))),
                             mkAtomTerm ("user", fn userMod =>
                               M.Return (appG (opaque2St, [userMod, goal, aVar skV, aVar fkV]))))))))
                 fun unwrapColon (mArg, innerArg) =
                   emitDeref (rt, mArg, fn m =>
                     M.Case (m, [
                       (tagVar, throwSimpleIso ("instantiation_error", aGlob (#gNilAtom rt), NONE, "call")),
                       (tagAtom, M.Return (appG (opaque2St, [m, innerArg, aVar skV, aVar fkV])))
                     ], SOME (mkAtomTerm ("atom", fn atT =>
                                throwSimpleIso ("type_error", atT, SOME m, "call")))))
               in
                 M.Case (goal, [
                   (tagStr2,
                    decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], goal, fn (fid, mArg, innerArg) =>
                      let1 (Ty.int, appG (#rtFunctorAtom ps, [fid]), fn aid =>
                        internA (":", fn colonAid =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, aid, colonAid), fn isCol =>
                            M.If (isCol, unwrapColon (mArg, innerArg), defaultCall ()))))))
                 ], SOME (defaultCall ()))
               end)}
        end

      fun mkOpaqueDef (fnSt : int, nextSt : int, lbl : string) : M.fundef =
        let val mV = fresh () val gV = fresh () val skV = fresh () val fkV = fresh () in
          {name = fnSt, label = SOME lbl, place = NONE, tyvars = [],
           params = [(mV, termTy), (gV, termTy), (skV, skTy), (fkV, fkTy)], result = Ty.unit,
           body =
             let1 (Ty.int, appG (#rtAllocCut ps, [aVar fkV]), fn cid =>
               let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                 let1 (Ty.int, appG (#fCpGen rt, [M.Unit]), fn gen =>
                     let1 (termTy, M.Con (tagFix, termTy, cid), fn cT =>
                       let1 (termTy, M.Con (tagFix, termTy, mark), fn mT =>
                         let1 (termTy, M.Con (tagFix, termTy, gen), fn gT =>
                           mkConN (tagList, termTy, [termTy, termTy], [mT, gT], fn p2 =>
                             mkConN (tagList, termTy, [termTy, termTy], [cT, p2], fn spec =>
                               letU (appG (#rtSetCutMeta ps, [spec]),
                                 mkConN (tagBlob, termTy, [Ty.int, Ty.int], [cInt PlTerm.blobCut, cid], fn cutBlob =>
                                   M.Return (appG (nextSt, [aVar mV, aVar gV, cutBlob, aVar skV, aVar fkV]))))))))))))}
        end

      val opaque2Def = mkOpaqueDef (opaque2St, cut3St, "system:$meta_call_opaque/2")
      val expOpaque2Def = mkOpaqueDef (expOpaque2St, expCut3St, "system:$meta_call_exp_opaque/2")

      fun mkCutDef (fnSt : int, expOnly : bool, lbl : string) : M.fundef =
        let
          val m0V = fresh () val g0V = fresh () val cutV = fresh () val skV = fresh () val fkV = fresh ()
        in
          {name = fnSt, label = SOME lbl, place = NONE, tyvars = [],
           params = [(m0V, termTy), (g0V, termTy), (cutV, termTy), (skV, skTy), (fkV, fkTy)],
           result = Ty.unit,
           body =
             emitDeref (rt, aVar m0V, fn modT =>
               emitDeref (rt, aVar g0V, fn goal =>
                 let
                   val sk = aVar skV
                   val fk = aVar fkV
                   val cutT = aVar cutV

                   fun callContExpr (dc : M.atom, failExp : M.exp) : M.exp =
                     M.Case (dc, [
                       (tagBlob,
                        decon2 (tagBlob, termTy, [Ty.int, Ty.int], dc, fn (kind, cid) =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, kind, cInt PlTerm.blobCont), fn isCont =>
                            M.If (isCont,
                              let1 (Ty.bool, appG (#rtContValid ps, [cid]), fn inB =>
                                M.If (inB,
                                  let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                    let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                      let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                                        let1 (Ty.int, appG (#rtContSlice ps, [cid]), fn sliceId =>
                                          letU (appG (#fReplaySlice rt, [sliceId]),
                                            let1 (termTy, M.Con (tagFix, termTy, cid), fn cT =>
                                              let1 (termTy, M.Con (tagFix, termTy, mark), fn mT =>
                                                let1 (termTy, M.Con (tagFix, termTy, smark), fn sT =>
                                                  mkConN (tagList, termTy, [termTy, termTy], [mT, sT], fn p2 =>
                                                    mkConN (tagList, termTy, [termTy, termTy], [cT, p2], fn spec =>
                                                      letU (appG (#rtContBegin ps, [spec]),
                                                        let1 (fkTy, appG (#rtContRestoreFn ps, [M.Unit]), fn restoreFn =>
                                                          mkFun1 (NONE, fkTy, Ty.unit, fn fkDone =>
                                                            M.Return (app1 (sk, fkDone)),
                                                          fn resumeSk =>
                                                            mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                              letU (app1 (restoreFn, M.Unit), M.Return (app1 (fk, M.Unit))),
                                                            fn resumeFk =>
                                                              letU (appG (#rtContSetSk ps, [resumeSk]),
                                                                let1 (skTy, appG (#rtContCommit ps, [resumeFk]), fn runCont =>
                                                                  M.Return (app1 (runCont, resumeFk)))))))))))))))))),
                                  failExp)),
                              failExp))))
                     ], SOME failExp)

                   fun dynFallback () =
                     mkJoin0 ([], fn () =>
                       let1 (termTy, M.Con (tagFix, termTy, cInt (if expOnly then 1 else 0)), fn expT =>
                         mkConN (tagList, termTy, [termTy, termTy], [goal, expT], fn ge =>
                           mkConN (tagList, termTy, [termTy, termTy], [modT, ge], fn req =>
                             let1 (Ty.int, appG (#rtFindPred ps, [req]), fn found =>
                               M.Case (found, [
                                 (1,
                                  let1 (Ty.arrow (termTy, Ty.unit), appG (#rtFoundPred ps, [M.Unit]), fn pFn =>
                                    letU (appG (#rtMetaSetSk ps, [sk]),
                                      letU (appG (#rtMetaSetFk ps, [fk]),
                                        M.Return (app1 (pFn, goal)))))),
                                 (2,
                                  goalPiTerm (goal, fn piT =>
                                    mkStr2Term (":", modT, piT, fn culp =>
                                      mkAtomTerm ("access", fn acT =>
                                        mkAtomTerm ("private_procedure", fn ppT =>
                                          internF ("permission_error", 3, fn fidP =>
                                            mkConN (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], [fidP, acT, ppT, culp], fn inner =>
                                              mkAtomTerm ("call", fn ctxT =>
                                                mkStr2Term ("error", inner, ctxT, fn errT =>
                                                  M.Return (appG (#fDoThrow rt, [errT])))))))))))
                               ], SOME (
                                 let1 (Ty.int, appG (#rtBuiltinMeta ps, [goal]), fn bres =>
                                   M.Case (bres, [
                                     (1, M.Return (app1 (sk, fk))),
                                     (2, let1 (termTy, appG (#rtLastResult ps, [M.Unit]), fn ball =>
                                           M.Return (appG (#fDoThrow rt, [ball])))),
                                     (3, M.Return (app1 (fk, M.Unit)))
                                   ], SOME (
                                     mkConN (tagList, termTy, [termTy, termTy], [modT, goal], fn mgPair =>
                                       let1 (Ty.bool, appG (#rtIsDynamicPred ps, [mgPair]), fn isDyn =>
                                         M.If (isDyn,
                                           let1 (Ty.bool, appG (#rtFindCallDynamic ps, [M.Unit]), fn hasCd =>
                                             M.If (hasCd,
                                               let1 (Ty.arrow (termTy, Ty.unit), appG (#rtFoundPred ps, [M.Unit]), fn cdFn =>
                                                 letU (appG (#rtMetaSetSk ps, [sk]),
                                                   letU (appG (#rtMetaSetFk ps, [fk]),
                                                     M.Return (app1 (cdFn, mgPair))))),
                                               M.Return (app1 (fk, M.Unit)))),
                                           let1 (Ty.bool, appG (#rtUnknownIsFail ps, [M.Unit]), fn unkFail =>
                                             M.If (unkFail, M.Return (app1 (fk, M.Unit)),
                                               goalPiTerm (goal, fn piT =>
                                                 mkAtomTerm ("user", fn userT =>
                                                   let1 (Ty.bool, appG (#fTermEq rt, [modT, userT]), fn isUser =>
                                                     mkJoin1 ([termTy], fn culp =>
                                                       mkAtomTerm ("procedure", fn pT =>
                                                         throwSimpleIso ("existence_error", pT, SOME culp, "call")),
                                                     fn jExist =>
                                                       M.If (isUser, M.Jump (jExist, [piT]),
                                                         mkStr2Term (":", modT, piT, fn qpi => M.Jump (jExist, [qpi]))))))))))))))))))))),
                     fn jFb => M.Jump (jFb, []))

                   fun doCut () =
                     emitDeref (rt, cutT, fn dc =>
                       M.Case (dc, [
                         (tagBlob,
                          decon2 (tagBlob, termTy, [Ty.int, Ty.int], dc, fn (_, cid) =>
                            let1 (#cutTy ct, appG (#fLookupCut rt, [cid]), fn cutVal =>
                              decon3 (0, #cutTy ct, [fkTy, Ty.int, Ty.int], cutVal, fn (tFk, tMark, tGen) =>
                                letU (appG (#fTidyTrail rt, [tMark, tGen]),
                                  M.Return (app1 (sk, tFk)))))))
                       ], SOME (M.Return (app1 (sk, fk)))))

                   fun onAtom (aid : M.atom) =
                     let1 (Ty.string, appG (#rtAtomName ps, [aid]), fn nm =>
                       let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "true"), fn isTrue =>
                         M.If (isTrue, M.Return (app1 (sk, fk)),
                           let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "fail"), fn isFail =>
                             M.If (isFail, M.Return (app1 (fk, M.Unit)),
                               let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "false"), fn isFalse =>
                                 M.If (isFalse, M.Return (app1 (fk, M.Unit)),
                                   let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "!"), fn isCut =>
                                     M.If (isCut, doCut (),
                                       let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "repeat"), fn isRep =>
                                         M.If (isRep, M.Return (appG (repeatSt, [sk, fk])), dynFallback ())))))))))))

                   fun doDelimCheck (kDelim : M.exp) : M.exp =
                     let1 (Ty.int, appG (#rtModeFlags ps, [M.Unit]), fn flags =>
                       let1 (Ty.int, prim2 ("int_div", Ty.int, Ty.int, Ty.int, flags, cInt 8), fn d8 =>
                         let1 (Ty.int, prim2 ("int_mod", Ty.int, Ty.int, Ty.int, d8, cInt 2), fn delBit =>
                           let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, delBit, cInt 1), fn hasDel =>
                             M.If (hasDel, kDelim, dynFallback ())))))

                   fun onStr1 (fid : M.atom, a1 : M.atom) =
                     let1 (Ty.int, appG (#rtFunctorAtom ps, [fid]), fn aid =>
                       let1 (Ty.string, appG (#rtAtomName ps, [aid]), fn nm =>
                         let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "\\+"), fn isNot =>
                           M.If (isNot,
                             let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                               let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                 let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn _ =>
                                   let1 (fkTy, appG (#rtSaveCtrl ps, [M.Unit]), fn rc =>
                                     mkFun1 (NONE, fkTy, Ty.unit, fn _ =>
                                       letU (appG (#fTrailUndo rt, [mark]),
                                         letU (appG (#fSolverRestore rt, [smark]),
                                           letU (appG (#fClearWakeups rt, [M.Unit]),
                                             letU (app1 (rc, M.Unit), M.Return (app1 (fk, M.Unit)))))),
                                     fn thenSk =>
                                       mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                         letU (appG (#fTrailUndo rt, [mark]),
                                           letU (appG (#fSolverRestore rt, [smark]),
                                             letU (appG (#fClearWakeups rt, [M.Unit]),
                                               letU (app1 (rc, M.Unit), M.Return (app1 (sk, fk)))))),
                                       fn elseFk =>
                                         M.Return (appG (opaque2St, [modT, a1, thenSk, elseFk])))))))),
                             let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "once"), fn isOnce =>
                               M.If (isOnce,
                                 let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                   let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn gen =>
                                     mkFun1 (NONE, fkTy, Ty.unit, fn _ =>
                                       letU (appG (#fTidyTrail rt, [mark, gen]), M.Return (app1 (sk, fk))),
                                     fn onceSk => M.Return (appG (opaque2St, [modT, a1, onceSk, fk]))))),
                                 let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "call"), fn isCall =>
                                   M.If (isCall, M.Return (appG (opaque2St, [modT, a1, sk, fk])),
                                     let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "throw"), fn isThr =>
                                       M.If (isThr, M.Return (appG (#fDoThrow rt, [a1])),
                                         let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "shift"), fn isSh =>
                                           M.If (isSh,
                                             doDelimCheck (
                                               emitDeref (rt, a1, fn ballVal =>
                                                 let1 (Ty.bool, appG (#rtShiftBegin ps, [M.Unit]), fn hasPrompt =>
                                                   M.If (hasPrompt,
                                                     mkFun1 (NONE, fkTy, Ty.unit, fn resumeFk =>
                                                       M.Return (app1 (sk, resumeFk)),
                                                     fn runCont =>
                                                       let1 (Ty.int, appG (#rtShiftCommit ps, [runCont]), fn _ =>
                                                         let1 (Ty.arrow (termTy, Ty.unit), appG (#rtShiftFinish ps, [fk]), fn onShift =>
                                                           M.Return (app1 (onShift, ballVal))))),
                                                     let1 (termTy, appG (#fMakeShiftError rt, [ballVal]), fn err =>
                                                       M.Return (appG (#fDoThrow rt, [err]))))))),
                                             let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "call_continuation"), fn isCC =>
                                               M.If (isCC,
                                                 doDelimCheck (
                                                   emitDeref (rt, a1, fn dc =>
                                                     callContExpr (dc, M.Return (app1 (fk, M.Unit))))),
                                                 dynFallback ()))))))))))))))

                   fun onStr2 (fid : M.atom, a1 : M.atom, a2 : M.atom) =
                     let1 (Ty.int, appG (#rtFunctorAtom ps, [fid]), fn aid =>
                       let1 (Ty.string, appG (#rtAtomName ps, [aid]), fn nm =>
                         let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr ","), fn isConj =>
                           M.If (isConj,
                             mkFun1 (NONE, fkTy, Ty.unit, fn fk1 =>
                               M.Return (appG (fnSt, [modT, a2, cutT, sk, fk1])),
                             fn sk1 => M.Return (appG (fnSt, [modT, a1, cutT, sk1, fk]))),
                             let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr ";"), fn isDisj =>
                               M.If (isDisj,
                                 let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                   let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                     let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn gen =>
                                       let1 (fkTy, appG (#rtSaveCtrl ps, [M.Unit]), fn rc =>
                                         emitDeref (rt, a1, fn da1 =>
                                           let
                                             fun plainDisj () =
                                               mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                 letU (appG (#fTrailUndo rt, [mark]),
                                                   letU (appG (#fSolverRestore rt, [smark]),
                                                     letU (appG (#fClearWakeups rt, [M.Unit]),
                                                       letU (app1 (rc, M.Unit),
                                                         M.Return (appG (fnSt, [modT, a2, cutT, sk, fk])))))),
                                               fn elseFk => M.Return (appG (fnSt, [modT, a1, cutT, sk, elseFk])))
                                           in
                                             M.Case (da1, [
                                               (tagStr2,
                                                decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], da1, fn (f1, ic, it) =>
                                                  let1 (Ty.int, appG (#rtFunctorAtom ps, [f1]), fn a1id =>
                                                    let1 (Ty.string, appG (#rtAtomName ps, [a1id]), fn n1 =>
                                                      let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, n1, cStr "->"), fn isArr =>
                                                        M.If (isArr,
                                                          mkFun1 (NONE, fkTy, Ty.unit, fn _ =>
                                                            letU (appG (#fTidyTrail rt, [mark, gen]),
                                                              M.Return (appG (fnSt, [modT, it, cutT, sk, fk]))),
                                                          fn thenSk =>
                                                            mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                              letU (appG (#fTrailUndo rt, [mark]),
                                                                letU (appG (#fSolverRestore rt, [smark]),
                                                                  letU (appG (#fClearWakeups rt, [M.Unit]),
                                                                    letU (app1 (rc, M.Unit),
                                                                      M.Return (appG (fnSt, [modT, a2, cutT, sk, fk])))))),
                                                            fn elseFk => M.Return (appG (opaque2St, [modT, ic, thenSk, elseFk])))),
                                                          plainDisj ()))))))
                                             ], SOME (plainDisj ()))
                                           end))))),
                                 let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "->"), fn isArrow =>
                                   M.If (isArrow,
                                     let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                       let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn gen =>
                                         mkFun1 (NONE, fkTy, Ty.unit, fn _ =>
                                           letU (appG (#fTidyTrail rt, [mark, gen]),
                                             M.Return (appG (fnSt, [modT, a2, cutT, sk, fk]))),
                                         fn thenSk => M.Return (appG (opaque2St, [modT, a1, thenSk, fk]))))),
                                     let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "="), fn isUnif =>
                                       M.If (isUnif,
                                         let1 (Ty.int, appG (#fUnify rt, [a1, a2]), fn ures =>
                                           M.Case (ures, [
                                             (0, M.Return (app1 (sk, fk))),
                                             (1, M.Return (app1 (fk, M.Unit)))
                                           ], SOME (
                                             let1 (termTy, appG (#fMakeOccursError rt, [M.Unit]), fn ball =>
                                               M.Return (appG (#fDoThrow rt, [ball])))))),
                                         let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "\\="), fn isNUnif =>
                                           M.If (isNUnif,
                                             let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn mark =>
                                               let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn smark =>
                                                 let1 (Ty.int, appG (#fUnify rt, [a1, a2]), fn ures =>
                                                   M.Case (ures, [
                                                     (0, letU (appG (#fTrailUndo rt, [mark]),
                                                           letU (appG (#fSolverRestore rt, [smark]),
                                                             letU (appG (#fClearWakeups rt, [M.Unit]),
                                                               M.Return (app1 (fk, M.Unit)))))),
                                                     (1, M.Return (app1 (sk, fk)))
                                                   ], SOME (
                                                     let1 (termTy, appG (#fMakeOccursError rt, [M.Unit]), fn ball =>
                                                       M.Return (appG (#fDoThrow rt, [ball])))))))),
                                             let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr ":"), fn isCol =>
                                               M.If (isCol,
                                                 emitDeref (rt, a1, fn mD =>
                                                   M.Case (mD, [
                                                     (tagVar, throwSimpleIso ("instantiation_error", aGlob (#gNilAtom rt), NONE, "call")),
                                                     (tagAtom,
                                                      if expOnly then M.Return (appG (expCut3St, [mD, a2, cutT, sk, fk]))
                                                      else
                                                        let1 (Ty.int, appG (#rtModeFlags ps, [M.Unit]), fn flags =>
                                                          let1 (Ty.int, prim2 ("int_div", Ty.int, Ty.int, Ty.int, flags, cInt 2), fn d2 =>
                                                            let1 (Ty.int, prim2 ("int_mod", Ty.int, Ty.int, Ty.int, d2, cInt 2), fn qBit =>
                                                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, qBit, cInt 1), fn isQ =>
                                                                M.If (isQ, M.Return (appG (cut3St, [mD, a2, cutT, sk, fk])),
                                                                  let1 (Ty.bool, appG (#fTermEq rt, [modT, mD]), fn sameMod =>
                                                                    M.If (sameMod,
                                                                      M.Return (appG (cut3St, [mD, a2, cutT, sk, fk])),
                                                                      M.Return (appG (expCut3St, [mD, a2, cutT, sk, fk]))))))))))
                                                   ], SOME (mkAtomTerm ("atom", fn atT =>
                                                             throwSimpleIso ("type_error", atT, SOME mD, "call"))))),
                                                 dynFallback ()))))))))))))))

                   fun onStr3 (fid : M.atom, a1 : M.atom, a2 : M.atom, a3 : M.atom) =
                     let1 (Ty.int, appG (#rtFunctorAtom ps, [fid]), fn aid =>
                       let1 (Ty.string, appG (#rtAtomName ps, [aid]), fn nm =>
                         let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "catch"), fn isCatch =>
                           M.If (isCatch,
                             let1 (Ty.int, appG (#rtCatchCpsPush ps, [fk]), fn cid =>
                               mkFun1 (NONE, termTy, Ty.unit, fn ballVal =>
                                 let1 (fkTy, appG (#rtCatchHFk ps, [M.Unit]), fn hFk =>
                                   let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn hm =>
                                     let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn hsm =>
                                       let1 (Ty.int, appG (#fBumpCpGen rt, [M.Unit]), fn hgen =>
                                         let1 (Ty.int, appG (#fUnify rt, [ballVal, a2]), fn ures =>
                                           M.Case (ures, [
                                             (0, letU (appG (#fTidyTrail rt, [hm, hgen]),
                                                   M.Return (appG (opaque2St, [modT, a3, sk, hFk])))),
                                             (1, letU (appG (#fTrailUndo rt, [hm]),
                                                   letU (appG (#fSolverRestore rt, [hsm]),
                                                     letU (appG (#fClearWakeups rt, [M.Unit]),
                                                       M.Return (appG (#fDoThrow rt, [ballVal]))))))
                                           ], SOME (
                                             let1 (termTy, appG (#fMakeOccursError rt, [M.Unit]), fn err =>
                                               M.Return (appG (#fDoThrow rt, [err])))))))))),
                               fn invokeHandler =>
                                 letU (appG (#rtCatchSetInvoke ps, [invokeHandler]),
                                   mkFun1 (NONE, fkTy, Ty.unit, fn fkEnd =>
                                     let1 (fkTy, appG (#rtCatchSaveAndRemove ps, [cid]), fn restoreC =>
                                       mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                         letU (app1 (restoreC, M.Unit), M.Return (app1 (fkEnd, M.Unit))),
                                       fn fkRestore => M.Return (app1 (sk, fkRestore)))),
                                   fn bodySk =>
                                     mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                       letU (appG (#rtCatchRemove ps, [cid]), M.Return (app1 (fk, M.Unit))),
                                     fn bodyFk => M.Return (appG (opaque2St, [modT, a1, bodySk, bodyFk]))))))),
                             let1 (Ty.bool, prim2 ("string_eq", Ty.string, Ty.string, Ty.bool, nm, cStr "reset"), fn isRst =>
                               M.If (isRst,
                                 doDelimCheck (
                                   let1 (Ty.int, appG (#fTrailMark rt, [M.Unit]), fn trailBase =>
                                     let1 (Ty.int, appG (#fSolverMark rt, [M.Unit]), fn solverBase =>
                                       let
                                         fun finishReset (bVal, cVal, fkRes) =
                                           let1 (Ty.int, appG (#fUnify rt, [bVal, a2]), fn rb =>
                                             M.Case (rb, [
                                               (0,
                                                let1 (Ty.int, appG (#fUnify rt, [cVal, a3]), fn rc =>
                                                  M.Case (rc, [
                                                    (0, M.Return (app1 (sk, fkRes))),
                                                    (1, M.Return (app1 (fkRes, M.Unit)))
                                                  ], SOME (
                                                    let1 (termTy, appG (#fMakeOccursError rt, [M.Unit]), fn err =>
                                                      M.Return (appG (#fDoThrow rt, [err]))))))),
                                               (1, M.Return (app1 (fkRes, M.Unit)))
                                             ], SOME (
                                               let1 (termTy, appG (#fMakeOccursError rt, [M.Unit]), fn err =>
                                                 M.Return (appG (#fDoThrow rt, [err]))))))
                                       in
                                         mkFun1 (NONE, fkTy, Ty.unit, fn fkEnd =>
                                           let1 (termTy, appG (#fFreshVar rt, [M.Unit]), fn freshBall =>
                                             let1 (termTy, M.Con (tagFix, termTy, cInt 0), fn zeroCont =>
                                               finishReset (freshBall, zeroCont, fkEnd))),
                                         fn onNormal =>
                                           let1 (Ty.int, appG (#rtResetBegin ps, [onNormal]), fn pid =>
                                             mkFun1 (NONE, termTy, Ty.unit, fn bVal =>
                                               let1 (termTy, appG (#rtShiftCont ps, [M.Unit]), fn cVal =>
                                                 let1 (fkTy, appG (#rtShiftFk ps, [M.Unit]), fn fkShift =>
                                                   finishReset (bVal, cVal, fkShift))),
                                             fn onShift =>
                                               letU (appG (#rtResetSetShift ps, [onShift]),
                                                 mkFun1 (NONE, fkTy, Ty.unit, fn fkEnd =>
                                                   let1 (skTy, appG (#rtResetEnd ps, [pid]), fn retSk =>
                                                     let1 (fkTy, appG (#rtResetRestoreFn ps, [M.Unit]), fn restoreFn =>
                                                       mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                         letU (app1 (restoreFn, M.Unit), M.Return (app1 (fkEnd, M.Unit))),
                                                       fn fkRestore => M.Return (app1 (retSk, fkRestore))))),
                                                 fn innerSk =>
                                                   mkFun1 (NONE, Ty.unit, Ty.unit, fn _ =>
                                                     letU (appG (#rtResetFail ps, [pid]),
                                                       letU (appG (#fTrailUndo rt, [trailBase]),
                                                         letU (appG (#fSolverRestore rt, [solverBase]),
                                                           M.Return (app1 (fk, M.Unit))))),
                                                   fn innerFk =>
                                                     M.Return (appG (opaque2St, [modT, a1, innerSk, innerFk]))))))))
                                       end))),
                                 dynFallback ()))))))
                 in
                   M.Case (goal, [
                     (tagVar, throwSimpleIso ("instantiation_error", aGlob (#gNilAtom rt), NONE, "call")),
                     (tagAtom, let1 (Ty.int, M.Decon (tagAtom, termTy, goal), onAtom)),
                     (tagStr1, decon2 (tagStr1, termTy, [Ty.int, termTy], goal, onStr1)),
                     (tagStr2, decon3 (tagStr2, termTy, [Ty.int, termTy, termTy], goal, onStr2)),
                     (tagStr3, decon4 (tagStr3, termTy, [Ty.int, termTy, termTy, termTy], goal, onStr3)),
                     (tagBlob,
                      let1 (Ty.int, appG (#rtModeFlags ps, [M.Unit]), fn flags =>
                        let1 (Ty.int, prim2 ("int_div", Ty.int, Ty.int, Ty.int, flags, cInt 8), fn d8 =>
                          let1 (Ty.int, prim2 ("int_mod", Ty.int, Ty.int, Ty.int, d8, cInt 2), fn delBit =>
                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, delBit, cInt 1), fn hasDel =>
                              M.If (hasDel,
                                callContExpr (goal, M.Return (app1 (fk, M.Unit))),
                                mkAtomTerm ("callable", fn calT =>
                                  throwSimpleIso ("type_error", calT, SOME goal, "call")))))))),
                     (tagList, dynFallback ()),
                     (tagStr, dynFallback ())
                   ], SOME (mkAtomTerm ("callable", fn calT =>
                             throwSimpleIso ("type_error", calT, SOME goal, "call"))))
                 end))}
        end

      val cut3Def = mkCutDef (cut3St, false, "system:$meta_call_cut/3")
      val expCut3Def = mkCutDef (expCut3St, true, "system:$meta_call_exp_cut/3")

      val callCompiled2Def : M.fundef =
        let val mV = fresh () val gV = fresh () val skV = fresh () val fkV = fresh () in
          {name = callCompiled2St, label = SOME "user:$call_compiled/2", place = NONE, tyvars = [],
           params = [(mV, termTy), (gV, termTy), (skV, skTy), (fkV, fkTy)], result = Ty.unit,
           body = M.Return (appG (opaque2St, [aVar mV, aVar gV, aVar skV, aVar fkV]))}
        end
    in
      [repeatDef, metaCall1Def, opaque2Def, expOpaque2Def, cut3Def, expCut3Def, callCompiled2Def]
    end

  (* ---- Public lowering & compilation entry points ---- *)

  fun lowerInternal
      (opts : options, umeta : unit_meta, wholeSupport : bool,
       configOpt : config_spec option, prog : Wam.program) : lowered =
    let
      val tt = registerTermTypes ()
      val ct = registerCtrlTypes tt
      val imports = newImportReg ()
      val termTy = #termTy tt
      val plSupportOpt = resolvePlSupport (opts, imports, termTy)
      val useRemap = isSome plSupportOpt andalso not wholeSupport
      val rt = allocRt (tt, ct, prog, useRemap, #initRuntime umeta)

      val synthPis : Wam.pi list =
        if not (#synthesizeMetaCall umeta) orelse not (isSome plSupportOpt) then []
        else
          [
            {module = "system", name = "$repeat", arity = 0},
            {module = "system", name = "$meta_call", arity = 1},
            {module = "system", name = "$meta_call_opaque", arity = 2},
            {module = "system", name = "$meta_call_exp_opaque", arity = 2},
            {module = "system", name = "$meta_call_cut", arity = 3},
            {module = "system", name = "$meta_call_exp_cut", arity = 3},
            {module = "user", name = "$call_compiled", arity = 2}
          ]
      fun isSynthPi pi = List.exists (fn q => Wam.piEq (q, pi)) synthPis

      val progProcs =
        if null synthPis then #procs prog
        else List.filter (fn (p : Wam.proc) => not (isSynthPi (#pi p))) (#procs prog)

      val pureMap = computePureDirect (progProcs, #importedProcs opts)

      (* Register imported Prolog procedures lazily on lookup so unused imports do not enter UnitCode *)
      val importedSpecs : imported_proc StringMap.map =
        List.foldl
          (fn (ip : imported_proc, m) => StringMap.insert (m, piKey (#pi ip), ip))
          StringMap.empty (#importedProcs opts)

      (* Optional pre-allocated entries for decoupled $meta_call family *)
      val (synthStampsOpt, procMap0) =
        case (synthPis, plSupportOpt) of
          (_ :: _, SOME _) =>
            let
              val repS = fresh () val mc1S = fresh () val op2S = fresh () val eo2S = fresh ()
              val c3S = fresh () val ec3S = fresh () val cc2S = fresh ()
              val items = [
                ({module = "system", name = "$repeat", arity = 0}, repS),
                ({module = "system", name = "$meta_call", arity = 1}, mc1S),
                ({module = "system", name = "$meta_call_opaque", arity = 2}, op2S),
                ({module = "system", name = "$meta_call_exp_opaque", arity = 2}, eo2S),
                ({module = "system", name = "$meta_call_cut", arity = 3}, c3S),
                ({module = "system", name = "$meta_call_exp_cut", arity = 3}, ec3S),
                ({module = "user", name = "$call_compiled", arity = 2}, cc2S)
              ]
              val m' =
                List.foldl (fn ((pi, st), acc) =>
                  StringMap.insert (acc, piKey pi, {
                    pi = pi, arity = #arity pi, det = Wam.Nondet,
                    cpsStamp = st, directStamp = NONE,
                    unboxedStamp = NONE, outMask = [],
                    pureDirect = false, imported = false
                  })) StringMap.empty items
            in
              (SOME {repeatSt = repS, metaCall1St = mc1S, opaque2St = op2S, cut3St = c3S,
                     expOpaque2St = eo2S, expCut3St = ec3S, callCompiled2St = cc2S},
               m')
            end
        | _ => (NONE, StringMap.empty)

      val outMaskMap = computeOutMasks (progProcs, pureMap)

      (* Allocate stamps for local procedures *)
      val (procMap, localList) =
        List.foldl
          (fn (p : Wam.proc, (m, acc)) =>
             let
               val k = piKey (#pi p)
               val cpsSt = fresh ()
               val hasDirect =
                 #shift_free p andalso not (#dynamic p)
                 andalso (#det p = Wam.Det orelse #det p = Wam.Semidet)
               val dirStOpt = if hasDirect then SOME (fresh ()) else NONE
               val pure = case StringMap.find (pureMap, k) of SOME true => true | _ => false
               val (uStOpt, oMask) =
                 if pure then
                   case StringMap.find (outMaskMap, k) of
                     SOME mask => (SOME (fresh ()), mask)
                   | NONE => (NONE, [])
                 else (NONE, [])
               val entry : proc_entry = {
                 pi = #pi p, arity = #arity p, det = #det p,
                 cpsStamp = cpsSt, directStamp = dirStOpt,
                 unboxedStamp = uStOpt, outMask = oMask,
                 pureDirect = pure, imported = false
               }
             in
               (StringMap.insert (m, k, entry), (p, entry) :: acc)
             end)
          (procMap0, []) progProcs
      val localProcs = List.rev localList

      val cx : ctx = {
        rt = rt,
        opts = opts,
        prog = prog,
        procs = procMap,
        importedSpecs = importedSpecs,
        importedCache = ref StringMap.empty,
        imports = imports,
        plSupport = plSupportOpt,
        hasDelimited = programHasDelimited prog,
        hasCatch = programHasCatch prog
      }

      val wakeupHookStampOpt =
        case #wakeupHook opts of
          NONE => NONE
        | SOME pi => SOME (#cpsStamp (lookupProc (cx, pi)))

      val rtVals = buildRuntimeVals (rt, opts, prog, isSome plSupportOpt)
      val rtFuns = buildRuntimeFuns (rt, plSupportOpt, wakeupHookStampOpt)

      val synthFuns =
        case (synthStampsOpt, plSupportOpt) of
          (SOME sts, SOME ps) => synthesizeDecoupledMetaFuns (cx, ps, sts)
        | _ => []

      val synthExportEntries : proc_entry list =
        case synthStampsOpt of
          NONE => []
        | SOME sts =>
            [
              {pi = {module = "system", name = "$repeat", arity = 0}, arity = 0, det = Wam.Nondet, cpsStamp = #repeatSt sts, directStamp = NONE, unboxedStamp = NONE, outMask = [], pureDirect = false, imported = false},
              {pi = {module = "system", name = "$meta_call", arity = 1}, arity = 1, det = Wam.Nondet, cpsStamp = #metaCall1St sts, directStamp = NONE, unboxedStamp = NONE, outMask = [], pureDirect = false, imported = false},
              {pi = {module = "system", name = "$meta_call_opaque", arity = 2}, arity = 2, det = Wam.Nondet, cpsStamp = #opaque2St sts, directStamp = NONE, unboxedStamp = NONE, outMask = [], pureDirect = false, imported = false},
              {pi = {module = "system", name = "$meta_call_exp_opaque", arity = 2}, arity = 2, det = Wam.Nondet, cpsStamp = #expOpaque2St sts, directStamp = NONE, unboxedStamp = NONE, outMask = [], pureDirect = false, imported = false},
              {pi = {module = "system", name = "$meta_call_cut", arity = 3}, arity = 3, det = Wam.Nondet, cpsStamp = #cut3St sts, directStamp = NONE, unboxedStamp = NONE, outMask = [], pureDirect = false, imported = false},
              {pi = {module = "system", name = "$meta_call_exp_cut", arity = 3}, arity = 3, det = Wam.Nondet, cpsStamp = #expCut3St sts, directStamp = NONE, unboxedStamp = NONE, outMask = [], pureDirect = false, imported = false},
              {pi = {module = "user", name = "$call_compiled", arity = 2}, arity = 2, det = Wam.Nondet, cpsStamp = #callCompiled2St sts, directStamp = NONE, unboxedStamp = NONE, outMask = [], pureDirect = false, imported = false}
            ]

      val procFuns : M.fundef list =
        List.concat
          (List.map
             (fn (p, pe : proc_entry) =>
                case (#pureDirect pe, #directStamp pe) of
                  (true, SOME dSt) =>
                    let
                      val uOpt =
                        case #unboxedStamp pe of
                          SOME uSt => SOME (uSt, #outMask pe)
                        | NONE => NONE
                    in
                      lowerProcPureDirect (cx, p, #cpsStamp pe, dSt, uOpt)
                    end
                | (false, SOME dSt) =>
                    let
                      val cpsFuns = lowerProcCps (cx, p, #cpsStamp pe)
                      val dirWrap = mkDirectTwinFromCps (cx, p, #cpsStamp pe, dSt)
                    in dirWrap :: cpsFuns end
                | _ => lowerProcCps (cx, p, #cpsStamp pe))
             localProcs)

      val (initFuns, entryExp) = buildEntryWithMeta (cx, umeta, wholeSupport, configOpt, localProcs)
      val entryDef = M.Do ([], entryExp)
      val midProg : M.program = rtVals @ [M.Funs (rtFuns @ synthFuns @ procFuns @ initFuns), entryDef]

      (* Build exports list for separate compilation (omit unit-private helpers & dispatch stubs) *)
      val allExportPes =
        if wholeSupport then []
        else
          List.mapPartial
            (fn (p, pe : proc_entry) =>
              if isPrivateHelper (#name (#pi pe)) orelse isRuntimeDispatchStub p then NONE
              else SOME pe)
            localProcs @ synthExportEntries
      val (exportsRev, procExportsRev) =
        List.foldl
          (fn (pe : proc_entry, (exps, pexps)) =>
             let
               val cpsNm = "pl$cps$" ^ Wam.piToString (#pi pe)
               val (exps', dirNmOpt) =
                 case #directStamp pe of
                   NONE => ((#cpsStamp pe, cpsNm) :: exps, NONE)
                 | SOME dSt =>
                     let val dNm = "pl$dir$" ^ Wam.piToString (#pi pe)
                     in ((dSt, dNm) :: (#cpsStamp pe, cpsNm) :: exps, SOME dNm) end
             in
               (exps', {pi = #pi pe, cpsName = cpsNm, directName = dirNmOpt, det = #det pe} :: pexps)
             end)
          ([], []) allExportPes
    in
      {mid = midProg,
       imports = B.importEntries imports,
       exports = List.rev exportsRev,
       procExports = List.rev procExportsRev,
       termTypes = tt}
    end

  fun lowerWithMeta (opts : options, umeta : unit_meta, prog : Wam.program) : lowered =
    lowerInternal (opts, umeta, false, NONE, prog)

  fun lower (opts : options, prog : Wam.program) : lowered =
    lowerWithMeta (opts, emptyUnitMeta, prog)

  fun compileWhole (opts : options, prog : Wam.program) : Code.program =
    let
      val lowered = lower (opts, prog)
    in
      if null (#imports lowered) then B.compileWholeMid (#mid lowered)
      else raise LowerError "compileWhole cannot have external unit imports (use compileUnit + SupportAbi.linkWithSupport)"
    end

  fun compileUnitWithMeta ({identity, lower = opts} : unit_options, umeta : unit_meta, prog : Wam.program)
      : Link.unitCode * exported_proc list =
    let
      (* taken apart, so that nothing here keeps the unit's Mid while its
         passes make it anew *)
      val {mid, imports, exports, procExports, ...} = lowerWithMeta (opts, umeta, prog)
      val u = B.compileMidUnit {
        identity = identity,
        mid = mid,
        imports = imports,
        exports = exports,
        onError = LowerError
      }
      val procKeys : exported_proc list =
        List.map (fn {pi, cpsName, directName, det} =>
                    {pi = pi,
                     cpsKey = {unit = identity, number = exportNumber cpsName},
                     directKey = Option.map (fn n => {unit = identity, number = exportNumber n}) directName,
                     det = det})
                 procExports
    in
      (u, procKeys)
    end

  fun compileUnit (uopts : unit_options, prog : Wam.program)
      : Link.unitCode * exported_proc list =
    compileUnitWithMeta (uopts, emptyUnitMeta, prog)

  fun compileWholeWithSupport
      ({identity : string, lower = opts : options, config : config_spec}, prog : Wam.program) : Link.unitCode =
    let
      val {mid, imports, ...} = lowerInternal (opts, emptyUnitMeta, true, SOME config, prog)
    in
      B.compileMidUnit {
        identity = identity,
        mid = mid,
        imports = imports,
        exports = [],
        onError = LowerError
      }
    end

  fun compileConfigUnit {identity : string, support : SupportAbi.layer, config : config_spec} : Link.unitCode =
    let
      val tt = registerTermTypes ()
      val termTy = #termTy tt
      val imports = newImportReg ()
      val rtConfigSt =
        case SupportAbi.findWithArity (support, "PlSupport.rt_configure", 1) of
          SOME sym => registerImport (imports, #key sym, [termTy], Ty.unit, true)
        | NONE => raise LowerError "PlSupport layer missing symbol \"PlSupport.rt_configure\""
      val doBody =
        buildConfigSpecTerm (termTy, config, fn spec =>
          M.Return (appG (rtConfigSt, [spec])))
      val midProg : M.program = [M.Do ([], doBody)]
    in
      B.compileMidUnit {
        identity = identity,
        mid = midProg,
        imports = B.importEntries imports,
        exports = [],
        onError = LowerError
      }
    end
end
