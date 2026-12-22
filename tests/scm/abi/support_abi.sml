(* End-to-end ABI, Mid lowering, and frozen SML support-layer tests for
   `ScmSupport` and `ScmSupportAbi` (docs/plans/language/scheme.md, D7,
   D19-D22, M7). *)
structure ScmSupportAbiTest =
struct
  structure M = Mid

  val tmpCounter = ref 0
  val tempDirs : string list ref = ref []

  fun readAllFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle e => (TextIO.closeIn ins; raise e)
      val () = TextIO.closeIn ins
    in
      s
    end

  fun shellQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun runCmd (cmd : string) : bool * string =
    let
      val idx = !tmpCounter
      val () = tmpCounter := idx + 1
      val outPath = "/tmp/rune_scm_abi_cmd_" ^ Int.toString idx ^ ".out"
      val status = OS.Process.system (cmd ^ " > " ^ shellQuote outPath ^ " 2>&1")
      val out = (readAllFile outPath) handle _ => ""
      val () = (OS.FileSys.remove outPath) handle _ => ()
    in
      (OS.Process.isSuccess status, out)
    end

  fun mkTempDir (tag : string) : string =
    let
      val idx = !tmpCounter
      val () = tmpCounter := idx + 1
      val dir = "/tmp/rune_scm_abi_" ^ tag ^ "_" ^ Int.toString idx
      val (ok, out) = runCmd ("rm -rf " ^ shellQuote dir ^ " && mkdir -p " ^ shellQuote dir)
      val () = if ok then () else raise Fail ("mkdir failed: " ^ out)
      val () = tempDirs := dir :: !tempDirs
    in
      dir
    end

  fun cleanupTempDirs () : unit =
    let fun rm d = ignore (OS.Process.system ("rm -rf " ^ shellQuote d)) in
      List.app rm (!tempDirs);
      tempDirs := []
    end

  fun needCmd (desc : string, cmd : string) : string =
    let val (ok, out) = runCmd cmd in
      if ok then out
      else raise Fail (desc ^ " failed:\n  cmd: " ^ cmd ^ "\n  output:\n" ^ out)
    end

  val vmHeapLimitFlag = "--heap-limit 536870912"

  (* ---- Shared ScmVal types registered via Ty.bindDatatypeDirect ---- *)

  val realTy : Ty.ty = Ty.con (#stamp Types.realTycon, #name Types.realTycon, [])
  val intinfTy : Ty.ty = Ty.con (#stamp Types.intinfTycon, #name Types.intinfTycon, [])
  val bytesTy : Ty.ty = Ty.con (#stamp Types.bytearrayTycon, #name Types.bytearrayTycon, [])
  fun arrayTy t = Ty.con (#stamp Types.arrayTycon, #name Types.arrayTycon, [t])
  fun vectorTy t = Ty.con (#stamp Types.vectorTycon, #name Types.vectorTycon, [t])

  type scm_types = {
    realNumTy : Ty.ty,
    scmTy : Ty.ty,
    procTy : Ty.ty,
    winderTy : Ty.ty,
    contTy : Ty.ty,
    promiseTy : Ty.ty,
    kTy : Ty.ty
  }

  (* Alphabetical constructor tags matching ScmVal *)
  val tagRealRBig = 0
  val tagRealRFix = 1
  val tagRealRFlo = 2
  val tagRealRRat = 3

  val tagBig = 0
  val tagBool = 1
  val tagBox = 2
  val tagBytevec = 3
  val tagChar = 4
  val tagComp = 5
  val tagCond = 6
  val tagCont = 7
  val tagEnumSet = 8
  val tagEnv = 9
  val tagEof = 10
  val tagFix = 11
  val tagFlo = 12
  val tagHashtab = 13
  val tagMultiVal = 14
  val tagNil = 15
  val tagPair = 16
  val tagParam = 17
  val tagPort = 18
  val tagProc = 19
  val tagPromise = 20
  val tagRat = 21
  val tagRecord = 22
  val tagStr = 23
  val tagSym = 24
  val tagSyntax = 25
  val tagUninit = 26
  val tagVec = 27
  val tagVoid = 28

  val tagCaseLam = 0
  val tagProc0 = 1
  val tagProc1 = 2
  val tagProc2 = 3
  val tagProc3 = 4
  val tagProc4 = 5
  val tagProcN = 6

  fun registerScmTypes () : scm_types =
    let
      val rnTc = Types.freshTycon ("real_num", 0, false)
      val scmTc = Types.freshTycon ("scm_val", 0, false)
      val procTc = Types.freshTycon ("proc_val", 0, false)
      val winTc = Types.freshTycon ("winder", 0, false)
      val contTc = Types.freshTycon ("cont_val", 0, false)
      val promTc = Types.freshTycon ("promise_state", 0, false)
      val opaqueTc = Types.freshTycon ("scm_opaque", 0, false)

      val rnTy = Ty.con (#stamp rnTc, "real_num", [])
      val scmTy = Ty.con (#stamp scmTc, "scm_val", [])
      val procTy = Ty.con (#stamp procTc, "proc_val", [])
      val winTy = Ty.con (#stamp winTc, "winder", [])
      val contTy = Ty.con (#stamp contTc, "cont_val", [])
      val promTy = Ty.con (#stamp promTc, "promise_state", [])
      val opqTy = Ty.con (#stamp opaqueTc, "scm_opaque", [])
      val kTy = Ty.arrow (scmTy, Ty.unit)

      val () =
        Ty.bindDatatypeDirect (#stamp opaqueTc, {
          params = [],
          cons = [(0, "ScmOpaque", SOME Ty.int)]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp rnTc, {
          params = [],
          cons = [
            (tagRealRBig, "RBig", SOME intinfTy),
            (tagRealRFix, "RFix", SOME Ty.int),
            (tagRealRFlo, "RFlo", SOME realTy),
            (tagRealRRat, "RRat", SOME opqTy)
          ]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp procTc, {
          params = [],
          cons = [
            (tagCaseLam, "CaseLam", SOME (Ty.tuple [procTy, procTy, procTy, procTy, procTy, procTy])),
            (tagProc0, "Proc0", SOME (Ty.arrow (kTy, Ty.unit))),
            (tagProc1, "Proc1", SOME (Ty.arrow (Ty.tuple [kTy, scmTy], Ty.unit))),
            (tagProc2, "Proc2", SOME (Ty.arrow (Ty.tuple [kTy, scmTy, scmTy], Ty.unit))),
            (tagProc3, "Proc3", SOME (Ty.arrow (Ty.tuple [kTy, scmTy, scmTy, scmTy], Ty.unit))),
            (tagProc4, "Proc4", SOME (Ty.arrow (Ty.tuple [kTy, scmTy, scmTy, scmTy, scmTy], Ty.unit))),
            (tagProcN, "ProcN", SOME (Ty.arrow (Ty.tuple [kTy, vectorTy scmTy], Ty.unit)))
          ]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp winTc, {
          params = [],
          cons = [(0, "Winder", SOME (Ty.tuple [Ty.int, procTy, procTy]))]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp contTc, {
          params = [],
          cons = [(0, "ContVal", SOME (Ty.tuple [kTy, Ty.list winTy, Ty.list procTy,
                                                 Ty.list (Ty.tuple [Ty.int, Ty.refTy scmTy])]))]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp promTc, {
          params = [],
          cons = [
            (0, "PromiseDone", SOME scmTy),
            (1, "PromiseLazy", SOME procTy)
          ]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp scmTc, {
          params = [],
          cons = [
            (tagBig, "Big", SOME intinfTy),
            (tagBool, "Bool", SOME Ty.bool),
            (tagBox, "Box", SOME (Ty.refTy scmTy)),
            (tagBytevec, "Bytevec", SOME (Ty.tuple [bytesTy, Ty.bool])),
            (tagChar, "Char", SOME Ty.int),
            (tagComp, "Comp", SOME (Ty.tuple [rnTy, rnTy])),
            (tagCond, "Cond", SOME (vectorTy scmTy)),
            (tagCont, "Cont", SOME contTy),
            (tagEnumSet, "EnumSet", SOME (Ty.tuple [opqTy, vectorTy Ty.bool])),
            (tagEnv, "Env", SOME Ty.exn),
            (tagEof, "Eof", NONE),
            (tagFix, "Fix", SOME Ty.int),
            (tagFlo, "Flo", SOME realTy),
            (tagHashtab, "Hashtab", SOME opqTy),
            (tagMultiVal, "MultiVal", SOME (vectorTy scmTy)),
            (tagNil, "Nil", NONE),
            (tagPair, "Pair", SOME (Ty.tuple [Ty.refTy scmTy, Ty.refTy scmTy, Ty.bool])),
            (tagParam, "Param", SOME (Ty.tuple [Ty.int, Ty.refTy scmTy, opqTy])),
            (tagPort, "Port", SOME opqTy),
            (tagProc, "Proc", SOME procTy),
            (tagPromise, "Promise", SOME (Ty.refTy promTy)),
            (tagRat, "Rat", SOME opqTy),
            (tagRecord, "Record", SOME (Ty.tuple [opqTy, arrayTy scmTy])),
            (tagStr, "Str", SOME (Ty.tuple [arrayTy Ty.int, Ty.bool])),
            (tagSym, "Sym", SOME (Ty.tuple [Ty.int, Ty.string])),
            (tagSyntax, "Syntax", SOME Ty.exn),
            (tagUninit, "Uninit", NONE),
            (tagVec, "Vec", SOME (Ty.tuple [arrayTy scmTy, Ty.bool])),
            (tagVoid, "Void", NONE)
          ]
        })
    in
      {realNumTy = rnTy, scmTy = scmTy, procTy = procTy, winderTy = winTy,
       contTy = contTy, promiseTy = promTy, kTy = kTy}
    end

  (* ---- Small Mid builder helpers ---- *)

  fun fresh () = Stamp.fresh ()
  fun aVar v = M.Var (v, [])
  fun aGlob g = M.Global (g, [])
  fun cInt n = M.Const (Literal.CInt (IntInf.fromInt n), Ty.int)
  fun cReal s = M.Const (Literal.CReal s, realTy)
  fun cStr s = M.Const (Literal.CString s, Ty.string)
  fun cBool b = M.Con0 (if b then 1 else 0, Ty.bool)
  val cUnit = M.Unit

  fun let1 (ty, r, k) =
    let val v = fresh () in M.Let (v, ([], ty), r, k (aVar v)) end

  fun letU (r, b) = M.Let (fresh (), ([], Ty.unit), r, b)

  fun prim1 (name, t1, res, a) = M.Prim (name, Ty.arrow (t1, res), [a])
  fun prim2 (name, t1, t2, res, a, b) = M.Prim (name, Ty.arrow (Ty.tuple [t1, t2], res), [a, b])
  fun prim3 (name, t1, t2, t3, res, a, b, c) = M.Prim (name, Ty.arrow (Ty.tuple [t1, t2, t3], res), [a, b, c])

  fun mkConN (tag, dtTy, elemTys, elems, k) =
    let1 (Ty.tuple elemTys, M.Tuple elems, fn tup =>
      let1 (dtTy, M.Con (tag, dtTy, tup), k))

  fun emitVector (elemTy : Ty.ty, defaultAtom : M.atom, elems : M.atom list, k : M.atom -> M.exp) : M.exp =
    let
      val n = List.length elems
    in
      let1 (arrayTy elemTy, prim2 ("array_new", Ty.int, elemTy, arrayTy elemTy, cInt n, defaultAtom), fn arr =>
        let
          fun fill (_, []) =
                let1 (vectorTy elemTy, prim1 ("array_to_vector", arrayTy elemTy, vectorTy elemTy, arr), k)
            | fill (i, a :: rest) =
                letU (prim3 ("array_update", arrayTy elemTy, Ty.int, elemTy, Ty.unit, arr, cInt i, a),
                      fill (i + 1, rest))
        in
          fill (0, elems)
        end)
    end

  fun boolToStrJoin (bAtom : M.atom, k : M.atom -> M.exp) : M.exp =
    let
      val j = fresh ()
      val s = fresh ()
    in
      M.Join (j, [(s, Ty.string)], k (aVar s),
        M.If (bAtom, M.Jump (j, [cStr "true"]), M.Jump (j, [cStr "false"])))
    end

  fun compileMidUnit ({identity, imports, exports, prog} :
                        {identity : string,
                         imports : (int * Link.key * M.scheme * bool) list,
                         exports : (int * string) list,
                         prog : M.program}) : Link.unitCode =
    let
      fun exportNumber (name : string) : int =
        65536 + valOf (StringCvt.scanString (Int.scan StringCvt.HEX) (String.substring (Pickle.hash name, 0, 6)))
      val impSchemes =
        List.foldl (fn ((st, _, sc, _), m) => IntMap.insert (m, st, sc)) IntMap.empty imports
      val impKeys =
        List.foldl (fn ((st, k, _, _), m) => IntMap.insert (m, st, k)) IntMap.empty imports
      val known =
        List.foldl (fn ((st, _, _, isFun), m) => if isFun then IntMap.insert (m, st, ()) else m)
                   IntMap.empty imports
      val expNames =
        List.foldl (fn ((st, nm), m) => IntMap.insert (m, st, nm)) IntMap.empty exports
      val savedWhole = !Pass.whole
      val savedImp = !MidLint.importedScheme
      val savedKnown = !Lower.knownBefore
      fun restore () =
        (Pass.whole := savedWhole;
         MidLint.importedScheme := savedImp;
         Lower.knownBefore := savedKnown)
    in
      (let
         val () = Pass.whole := false
         val () = MidLint.importedScheme := (fn g => IntMap.find (impSchemes, g))
         val () = Lower.knownBefore := known
         val mid = MidPipeline.midStage NONE (fn m => m) prog
         val low = MidPipeline.lowOfMid MidPipeline.standardPasses mid
         val code = MidPipeline.targetStage low
         val () = MidNative.keep {identity = identity, low = low}
         val sc : Link.sessionCode = {
           code = code,
           globals = IntMap.toList (!Code.globals),
           defines = Link.defines low,
           imports = List.map (fn (s, i) => (i, s)) (IntMap.toList (!Lower.imported)),
           exports = IntMap.toList (!Lower.globalFids)
         }
         val privates : int IntMap.map ref = ref IntMap.empty
         fun keyOf (s : int) : Link.key =
           if s = Link.next then Link.nextKey
           else
             case IntMap.find (impKeys, s) of
               SOME k => k
             | NONE =>
                 case IntMap.find (expNames, s) of
                   SOME nm => {unit = identity, number = exportNumber nm}
                 | NONE =>
                     {unit = identity,
                      number =
                        case IntMap.find (!privates, s) of
                          SOME n => n
                        | NONE =>
                            let val n = IntMap.size (!privates)
                            in privates := IntMap.insert (!privates, s, n); n end}
         fun byPlace (place : 'a -> int) (l : 'a list) : 'a list =
           IntMap.values (List.foldl (fn (x, m) => IntMap.insert (m, place x, x)) IntMap.empty l)
         val u : Link.unitCode = {
           code = #code sc,
           identity = identity,
           provenance = NONE,
           globals = byPlace #2 (List.map (fn (s, ix) => (keyOf s, ix)) (#globals sc)),
           imports = byPlace #1 (List.map (fn (ix, s) => (ix, keyOf s)) (#imports sc)),
           exports = byPlace #1 (List.map (fn (s, ix) => (#number (keyOf s), ix)) (#exports sc))
         }
       in
         restore ();
         u
       end)
      handle e => (restore (); raise e)
    end

  fun buildAbiTestUnit (layer : ScmSupportAbi.layer) : Link.unitCode =
    let
      val st = registerScmTypes ()
      val scmTy = #scmTy st
      val procTy = #procTy st
      val kTy = #kTy st
      val vecScmTy = vectorTy scmTy
      val refScmTy = Ty.refTy scmTy

      fun symKey name =
        case ScmSupportAbi.find (layer, name) of
          SOME s => #key s
        | NONE => raise Fail ("missing support symbol: " ^ name)

      val gInit = fresh ()
      val gErrFlag = fresh ()
      val gErrVal = fresh ()
      val gClearErr = fresh ()
      val gFormat = fresh ()
      val gEqual = fresh ()
      val gLazyId = fresh ()
      val gNumDiv = fresh ()
      val gApplyCps = fresh ()
      val gDynWind = fresh ()
      val gWithExn = fresh ()
      val gRaise = fresh ()
      val gReify = fresh ()
      val gInvoke = fresh ()
      val gInterEnv = fresh ()

      val imports : (int * Link.key * M.scheme * bool) list = [
        (gInit, symKey "ScmSupport.rt_init", ([], Ty.arrow (Ty.unit, Ty.unit)), false),
        (gErrFlag, symKey "ScmSupport.rt_err_flag", ([], Ty.arrow (Ty.unit, Ty.bool)), false),
        (gErrVal, symKey "ScmSupport.rt_err_val", ([], Ty.arrow (Ty.unit, scmTy)), false),
        (gClearErr, symKey "ScmSupport.rt_clear_err", ([], Ty.arrow (Ty.unit, Ty.unit)), false),
        (gFormat, symKey "ScmSupport.rt_format_val", ([], Ty.arrow (scmTy, Ty.string)), false),
        (gEqual, symKey "ScmSupport.rt_equal", ([], Ty.arrow (vecScmTy, Ty.bool)), false),
        (gLazyId, symKey "ScmSupport.rt_lazy_obj_id", ([], Ty.arrow (scmTy, Ty.int)), false),
        (gNumDiv, symKey "ScmSupport.rt_num_div", ([], Ty.arrow (vecScmTy, scmTy)), false),
        (gApplyCps, symKey "ScmSupport.rt_apply_cps", ([], Ty.arrow (vecScmTy, Ty.unit)), false),
        (gDynWind, symKey "ScmSupport.rt_dynamic_wind", ([], Ty.arrow (vecScmTy, Ty.unit)), false),
        (gWithExn, symKey "ScmSupport.rt_with_exn_handler", ([], Ty.arrow (vecScmTy, Ty.unit)), false),
        (gRaise, symKey "ScmSupport.rt_raise", ([], Ty.arrow (vecScmTy, Ty.unit)), false),
        (gReify, symKey "ScmSupport.rt_reify_cont", ([], Ty.arrow (kTy, scmTy)), false),
        (gInvoke, symKey "ScmSupport.rt_invoke_cont", ([], Ty.arrow (vecScmTy, Ty.unit)), false),
        (gInterEnv, symKey "ScmSupport.rt_interaction_environment", ([], Ty.arrow (Ty.unit, scmTy)), false)
      ]

      fun printS (sAtom, body) =
        letU (M.Prim ("print", Ty.arrow (Ty.string, Ty.unit), [sAtom]), body)

      fun printLine (label, strAtom, body) =
        let1 (Ty.string, M.Prim ("string_concat", Ty.arrow (Ty.tuple [Ty.string, Ty.string], Ty.string),
                                 [cStr (label ^ "="), strAtom]), fn s1 =>
          let1 (Ty.string, M.Prim ("string_concat", Ty.arrow (Ty.tuple [Ty.string, Ty.string], Ty.string),
                                   [s1, cStr "\n"]), fn s2 =>
            printS (s2, body)))

      fun mkPair (a, d, k) =
        let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, a), fn ra =>
          let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, d), fn rd =>
            mkConN (tagPair, scmTy, [refScmTy, refScmTy, Ty.bool], [ra, rd, cBool true], k)))

      fun mkVec (elems, k) =
        emitVector (scmTy, M.Con0 (tagVoid, scmTy), elems, k)

      fun mkKProc (fBody : M.atom -> M.exp, cont) =
        let
          val f = fresh ()
          val tup = fresh ()
          val tupTy = Ty.tuple [kTy, scmTy]
        in
          M.Fun ([{name = f, label = SOME "kproc", tyvars = [], params = [(tup, tupTy)],
                   result = Ty.unit,
                   body = let1 (scmTy, M.Select (1, aVar tup), fn av => fBody av)}],
                 let1 (procTy, M.Con (tagProc1, procTy, aVar f), fn pv =>
                   let1 (scmTy, M.Con (tagProc, scmTy, pv), cont)))
        end

      fun mkProc0 (fnBody : M.atom -> M.exp, cont) =
        let
          val f = fresh ()
          val kv = fresh ()
        in
          M.Fun ([{name = f, label = SOME "p0", tyvars = [], params = [(kv, kTy)],
                   result = Ty.unit, body = fnBody (aVar kv)}],
                 let1 (procTy, M.Con (tagProc0, procTy, aVar f), fn pv =>
                   let1 (scmTy, M.Con (tagProc, scmTy, pv), cont)))
        end

      fun mkProc1 (fnBody : M.atom * M.atom -> M.exp, cont) =
        let
          val f = fresh ()
          val tup = fresh ()
          val tupTy = Ty.tuple [kTy, scmTy]
        in
          M.Fun ([{name = f, label = SOME "p1", tyvars = [], params = [(tup, tupTy)],
                   result = Ty.unit,
                   body = let1 (kTy, M.Select (0, aVar tup), fn kv =>
                            let1 (scmTy, M.Select (1, aVar tup), fn av =>
                              fnBody (kv, av)))}],
                 let1 (procTy, M.Con (tagProc1, procTy, aVar f), fn pv =>
                   let1 (scmTy, M.Con (tagProc, scmTy, pv), cont)))
        end

      fun mkProc2Raw (fnBody : M.atom * M.atom * M.atom -> M.exp, cont) =
        let
          val f = fresh ()
          val tup = fresh ()
          val tupTy = Ty.tuple [kTy, scmTy, scmTy]
        in
          M.Fun ([{name = f, label = SOME "p2", tyvars = [], params = [(tup, tupTy)],
                   result = Ty.unit,
                   body = let1 (kTy, M.Select (0, aVar tup), fn kv =>
                            let1 (scmTy, M.Select (1, aVar tup), fn a1 =>
                              let1 (scmTy, M.Select (2, aVar tup), fn a2 =>
                                fnBody (kv, a1, a2))))}],
                 let1 (procTy, M.Con (tagProc2, procTy, aVar f), cont))
        end

      fun mkCaseLam2 (p2Raw, cont) =
        let
          val fBad = fresh ()
          val argV = fresh ()
          val tupTy = Ty.tuple [kTy, vecScmTy]
        in
          M.Fun ([{name = fBad, label = SOME "pn_bad", tyvars = [], params = [(argV, tupTy)],
                   result = Ty.unit, body = M.Return (M.Atom cUnit)}],
                 let1 (procTy, M.Con (tagProcN, procTy, aVar fBad), fn pn =>
                   mkConN (tagCaseLam, procTy,
                           [procTy, procTy, procTy, procTy, procTy, procTy],
                           [pn, pn, p2Raw, pn, pn, pn], fn cl =>
                     let1 (scmTy, M.Con (tagProc, scmTy, cl), cont))))
        end

      val refCont = Ty.refTy scmTy
      val doneCont = M.Return (M.Atom cUnit)

      fun step5 () =
        let1 (scmTy, M.App (aGlob gInterEnv, [cUnit]), fn _ =>
        let1 (Ty.bool, M.App (aGlob gErrFlag, [cUnit]), fn stubErr =>
        letU (M.App (aGlob gClearErr, [cUnit]),
        boolToStrJoin (stubErr, fn stubStr =>
        printLine ("eval_stub", stubStr, doneCont)))))

      fun deconFix (scrut, fallback, k) =
        M.Case (scrut, [(tagFix, let1 (Ty.int, M.Decon (tagFix, scmTy, scrut), k))], SOME fallback)

      fun step4DynWind (contCell) =
        mkProc0 (fn bk =>
          printS (cStr "B:", M.Return (M.App (bk, [M.Con0 (tagVoid, scmTy)]))), fn beforeP =>
        mkProc0 (fn ak =>
          printS (cStr "A:", M.Return (M.App (ak, [M.Con0 (tagVoid, scmTy)]))), fn afterP =>
        mkProc0 (fn tk =>
          let1 (scmTy, M.App (aGlob gReify, [tk]), fn kObj =>
          letU (prim2 ("ref_set", refCont, scmTy, Ty.unit, contCell, kObj),
          let1 (scmTy, M.Con (tagFix, scmTy, cInt 77), fn v77 =>
            M.Return (M.App (tk, [v77]))))), fn thunkP =>
        mkKProc (fn dwRes1 =>
          let1 (Ty.string, M.App (aGlob gFormat, [dwRes1]), fn dwStr1 =>
          printLine ("dw", dwStr1,
          deconFix (dwRes1, step5 (), fn nRes =>
          let1 (Ty.bool, prim2 ("poly_eq", Ty.int, Ty.int, Ty.bool, nRes, cInt 77), fn firstTime =>
          M.If (firstTime,
            let1 (scmTy, prim1 ("ref_get", refCont, scmTy, contCell), fn kObj2 =>
            let1 (scmTy, M.Con (tagFix, scmTy, cInt 88), fn v88 =>
            mkVec ([kObj2, v88], fn invVec =>
              M.Return (M.App (aGlob gInvoke, [invVec]))))),
            step5 ()))))), fn dwKProc =>
        mkVec ([dwKProc, beforeP, thunkP, afterP], fn dwVec =>
          M.Return (M.App (aGlob gDynWind, [dwVec])))))))

      fun step3ErrFlagAndExn (contCell) =
        mkKProc (fn exnRes =>
          let1 (Ty.string, M.App (aGlob gFormat, [exnRes]), fn eStr =>
          printLine ("errflag_caught", eStr,
            step4DynWind contCell)), fn kAfterExn =>
        mkProc0 (fn escK =>
          let1 (scmTy, M.App (aGlob gReify, [escK]), fn escCont =>
          mkProc1 (fn (_, _) =>
            let1 (scmTy, M.Con (tagFix, scmTy, cInt 999), fn recovered =>
            mkVec ([escCont, recovered], fn invVec =>
              M.Return (M.App (aGlob gInvoke, [invVec])))), fn handlerVal =>
          mkProc0 (fn tk =>
            let1 (scmTy, M.Con (tagFix, scmTy, cInt 1), fn oneV =>
            let1 (scmTy, M.Con (tagFix, scmTy, cInt 0), fn zeroV =>
            mkVec ([oneV, zeroV], fn divVec =>
            let1 (scmTy, M.App (aGlob gNumDiv, [divVec]), fn divRes =>
            let1 (Ty.bool, M.App (aGlob gErrFlag, [cUnit]), fn hasErr =>
            M.If (hasErr,
              let1 (scmTy, M.App (aGlob gErrVal, [cUnit]), fn ev =>
              letU (M.App (aGlob gClearErr, [cUnit]),
              mkKProc (fn x => M.Return (M.App (tk, [x])), fn rkWrap =>
              mkVec ([rkWrap, ev], fn rVec =>
                M.Return (M.App (aGlob gRaise, [rVec])))))),
              M.Return (M.App (tk, [divRes])))))))), fn divThunk =>
          mkKProc (fn v => M.Return (M.App (escK, [v])), fn kInner =>
          mkVec ([kInner, handlerVal, divThunk], fn wVec =>
            M.Return (M.App (aGlob gWithExn, [wVec]))))))), fn outerThunk =>
        mkVec ([kAfterExn, outerThunk, M.Con0 (tagNil, scmTy)], fn appVec =>
          M.Return (M.App (aGlob gApplyCps, [appVec])))))

      fun step2CaseLamApply (contCell) =
        mkProc2Raw (fn (k, a, b) =>
          let val bad = M.Return (M.App (k, [M.Con0 (tagVoid, scmTy)])) in
            deconFix (a, bad, fn ai =>
            deconFix (b, bad, fn bi =>
            let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, ai, bi), fn s =>
            let1 (Ty.int, prim2 ("int_mul", Ty.int, Ty.int, Ty.int, s, cInt 2), fn d =>
            let1 (scmTy, M.Con (tagFix, scmTy, d), fn res =>
              M.Return (M.App (k, [res])))))))
          end, fn p2Raw =>
        mkCaseLam2 (p2Raw, fn clVal =>
        let1 (scmTy, M.Con (tagFix, scmTy, cInt 10), fn ten =>
        let1 (scmTy, M.Con (tagFix, scmTy, cInt 11), fn eleven =>
        mkPair (eleven, M.Con0 (tagNil, scmTy), fn tail1 =>
        mkPair (ten, tail1, fn argList =>
        mkKProc (fn resVal =>
          let1 (Ty.string, M.App (aGlob gFormat, [resVal]), fn rStr =>
          printLine ("apply_caselam", rStr,
            step3ErrFlagAndExn contCell)), fn kProc =>
        mkVec ([kProc, clVal, argList], fn aVec =>
          M.Return (M.App (aGlob gApplyCps, [aVec]))))))))))

      val mainBody =
        letU (M.App (aGlob gInit, [cUnit]),
        let1 (refCont, prim1 ("ref_new", scmTy, refCont, M.Con0 (tagUninit, scmTy)), fn contCell =>
        let1 (scmTy, M.Con (tagFix, scmTy, cInt 21), fn vFix =>
        let1 (scmTy, M.Con (tagFlo, scmTy, cReal "2.5"), fn vFlo =>
        mkPair (vFix, vFlo, fn vPair1 =>
        mkPair (vFix, vFlo, fn vPair2 =>
        let1 (Ty.int, M.App (aGlob gLazyId, [vPair1]), fn id1a =>
        let1 (Ty.int, M.App (aGlob gLazyId, [vPair1]), fn id1b =>
        let1 (Ty.int, M.App (aGlob gLazyId, [vPair2]), fn id2 =>
        let1 (Ty.bool, prim2 ("poly_eq", Ty.int, Ty.int, Ty.bool, id1a, id1b), fn sameId =>
        let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, id1a, id2), fn monoId =>
        mkVec ([vPair1, vPair2], fn eqVec =>
        let1 (Ty.bool, M.App (aGlob gEqual, [eqVec]), fn eqRes =>
        let1 (Ty.string, M.App (aGlob gFormat, [vPair1]), fn pStr =>
        printLine ("pair", pStr,
        boolToStrJoin (eqRes, fn eqStr =>
        printLine ("eq", eqStr,
        let val jId = fresh ()
            val bId = fresh ()
        in
          M.Join (jId, [(bId, Ty.bool)],
            boolToStrJoin (aVar bId, fn idStr =>
              printLine ("lazy_id_ok", idStr,
                step2CaseLamApply contCell)),
            M.If (sameId, M.Jump (jId, [monoId]), M.Jump (jId, [cBool false])))
        end)))))))))))))))))

      val prog : M.program = [M.Do ([], mainBody)]
    in
      compileMidUnit {
        identity = "scm_abi_probe",
        imports = imports,
        exports = [],
        prog = prog
      }
    end

  val expectedAbiOutput : string =
    String.concat [
      "pair=(21 . 2.5)\n",
      "eq=true\n",
      "lazy_id_ok=true\n",
      "apply_caselam=42\n",
      "errflag_caught=999\n",
      "B:A:dw=77\n",
      "B:A:dw=88\n",
      "eval_stub=true\n"
    ]

  fun testManifestAndLookup () : unit =
    let
      val required = [
        "ScmSupport.rt_init",
        "ScmSupport.rt_err_flag",
        "ScmSupport.rt_err_flag_ref",
        "ScmSupport.rt_err_val",
        "ScmSupport.rt_set_err",
        "ScmSupport.rt_clear_err",
        "ScmSupport.rt_raise_err",
        "ScmSupport.rt_intern_sym",
        "ScmSupport.rt_format_val",
        "ScmSupport.rt_equal",
        "ScmSupport.rt_lazy_obj_id",
        "ScmSupport.rt_num_div",
        "ScmSupport.rt_reify_cont",
        "ScmSupport.rt_invoke_cont",
        "ScmSupport.rt_dynamic_wind",
        "ScmSupport.rt_with_exn_handler",
        "ScmSupport.rt_raise",
        "ScmSupport.rt_apply_cps",
        "ScmSupport.rt_eval_cps",
        "ScmSupport.rt_interaction_environment"
      ]
      fun checkTarget (tgt : string, dir : string) =
        let
          val layer = ScmSupportAbi.loadDir dir
          val () = Expect.eq (fn s => s) ("layer target " ^ tgt, tgt, fn () => ScmSupportAbi.target layer)
          val () = Expect.that ("layer units non-empty " ^ tgt, not (null (ScmSupportAbi.units layer)))
          val manifest = ScmSupportAbi.formatManifest layer
          val () = Expect.that ("manifest non-empty " ^ tgt, String.size manifest > 0)
        in
          List.app (fn sym =>
            (Expect.that (tgt ^ " find " ^ sym, isSome (ScmSupportAbi.find (layer, sym)));
             Expect.that (tgt ^ " findWithArity(1) " ^ sym,
                          isSome (ScmSupportAbi.findWithArity (layer, sym, 1)))))
            required
        end
    in
      checkTarget ("registers", "bin/rscheme.support.layer/registers");
      checkTarget ("stack", "bin/rscheme.support.layer/stack");
      (* Verify resolveUnitPath/loadDir work when CWD is outside the repo root (`InvalidArc` regression) *)
      let
        val origCwd = OS.FileSys.getDir ()
        val nonRepoDir = mkTempDir "nonrepo_cwd"
        fun restoreCwd () = (OS.FileSys.chDir origCwd) handle _ => ()
      in
        (OS.FileSys.chDir nonRepoDir;
         checkTarget ("registers", origCwd ^ "/bin/rscheme.support.layer/registers");
         checkTarget ("stack", origCwd ^ "/bin/rscheme.support.layer/stack");
         restoreCwd ())
        handle e => (restoreCwd (); raise e)
      end
    end

  fun testCrossUnitExecution () : unit =
    let
      val dir = mkTempDir "scm_support_abi"
      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)
      (* way: a target's bytecode, or native code, an executable *)
      fun compileAndLink (way : string, level : int, path : string) =
        let
          val native = way = "native"
          val tgt = if native then "registers" else way
          val layerDir = "bin/rscheme.support.layer/" ^ tgt
          val layer = ScmSupportAbi.loadDir layerDir
          val () = CompilerSettings.target := tgt
          val () = CompilerSettings.native := native
          val () = Pass.level := level
          val () = Pass.lintGiven := SOME level
          val unit = buildAbiTestUnit layer
          val () = restore ()
        in
          (ScmSupportAbi.linkWithSupport {
             supportUnits = ScmSupportAbi.units layer,
             evalUnits = [],
             schemeUnits = [unit],
             target = tgt,
             out = path
           };
           MidNative.write (path, Fail);
           CompilerSettings.native := false)
          handle e => (CompilerSettings.native := false; raise e)
        end
      val regO2 = dir ^ "/abi_reg_o2.rbc"
      val regO0 = dir ^ "/abi_reg_o0.rbc"
      val stkO2 = dir ^ "/abi_stk_o2.rbc"
      val stkO0 = dir ^ "/abi_stk_o0.rbc"
      val nativeExe = dir ^ "/abi_native"
    in
      (compileAndLink ("registers", 2, regO2) handle e => (restore (); raise e);
       compileAndLink ("registers", 0, regO0) handle e => (restore (); raise e);
       compileAndLink ("stack", 2, stkO2) handle e => (restore (); raise e);
       compileAndLink ("stack", 0, stkO0) handle e => (restore (); raise e);
       Expect.eq (fn s => s) ("registers -O2 jit=off", expectedAbiOutput, fn () =>
         needCmd ("runevm tier0",
           "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=off " ^ shellQuote regO2));
       Expect.eq (fn s => s) ("registers -O2 jit=baseline", expectedAbiOutput, fn () =>
         needCmd ("runevm tier1",
           "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=baseline --jit-calls=1 " ^ shellQuote regO2));
       Expect.eq (fn s => s) ("registers -O2 jit=all", expectedAbiOutput, fn () =>
         needCmd ("runevm tier2",
           "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regO2));
       Expect.eq (fn s => s) ("registers -O0 jit=all", expectedAbiOutput, fn () =>
         needCmd ("runevm -O0",
           "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regO0));
       Expect.eq (fn s => s) ("stack -O2", expectedAbiOutput, fn () =>
         needCmd ("runevm-stack -O2",
           "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkO2));
       Expect.eq (fn s => s) ("stack -O0", expectedAbiOutput, fn () =>
         needCmd ("runevm-stack -O0",
           "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkO0));
       compileAndLink ("native", 2, nativeExe) handle e => (restore (); raise e);
       Expect.eq (fn s => s) ("native code", expectedAbiOutput, fn () =>
         needCmd ("native run", "timeout 60 " ^ shellQuote nativeExe)))
      handle Error.Bug msg => raise Fail ("Error.Bug: " ^ msg)
    end
end

structure ScmSupportAbiTestMain = Main (struct
  val name = "scm-support-abi"
  val tests = Test.describe "scm-support-abi" [
    Test.it "manifest-and-lookup" (fn () =>
      (ScmSupportAbiTest.testManifestAndLookup ();
       ScmSupportAbiTest.cleanupTempDirs ())
      handle e => (ScmSupportAbiTest.cleanupTempDirs (); raise e)),
    Test.it "cross-unit-mid-execution" (fn () =>
      (ScmSupportAbiTest.testCrossUnitExecution ();
       ScmSupportAbiTest.cleanupTempDirs ())
      handle e => (ScmSupportAbiTest.cleanupTempDirs (); raise e))
  ]
end)
val () = ScmSupportAbiTestMain.main ()
