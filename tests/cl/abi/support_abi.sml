(* End-to-end ABI, Mid lowering, and frozen SML support-layer tests for
   `ClVal` (`D20`), `ClControl` (`D19`/`D21`), `ClSpecial` (`D22`), and
   `ClSupportAbi` (docs/plans/language/lisp.md, D19-D22, M7). *)
structure ClSupportAbiTest =
struct
  structure M = Mid
  structure A = ClSupportAbi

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
      val outPath = OS.FileSys.tmpName ()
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
      val us = LargeInt.toString (Time.toMicroseconds (Time.now ()))
      fun tryMk n =
        let
          val tok = OS.FileSys.tmpName ()
          val () = (OS.FileSys.remove tok) handle _ => ()
          val dir = tok ^ "_cl_abi_" ^ tag ^ "_" ^ us ^ "_" ^ Int.toString idx ^ "_" ^ Int.toString n
        in
          if OS.FileSys.access (dir, []) then tryMk (n + 1)
          else
            (OS.FileSys.mkDir dir; dir)
            handle e as OS.SysErr _ =>
              if n < 100 then tryMk (n + 1) else raise e
        end
      val dir = tryMk 0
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

  (* ---- Small Mid builder helpers ---- *)

  val realTy : Ty.ty = Ty.con (#stamp Types.realTycon, #name Types.realTycon, [])
  fun arrayTy t = Ty.con (#stamp Types.arrayTycon, #name Types.arrayTycon, [t])
  fun vectorTy t = Ty.con (#stamp Types.vectorTycon, #name Types.vectorTycon, [t])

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
         val sc : Link.sessionCode = {
           code = code,
           globals = IntMap.listItemsi (!Code.globals),
           defines = Link.defines low,
           imports = List.map (fn (s, i) => (i, s)) (IntMap.listItemsi (!Lower.imported)),
           exports = IntMap.listItemsi (!Lower.globalFids)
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
                            let val n = IntMap.numItems (!privates)
                            in privates := IntMap.insert (!privates, s, n); n end}
         fun byPlace (place : 'a -> int) (l : 'a list) : 'a list =
           IntMap.listItems (List.foldl (fn (x, m) => IntMap.insert (m, place x, x)) IntMap.empty l)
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

  (* ---- In-process pinning of every constructor tag ---- *)

  fun testInProcessTags () : unit =
    let
      val () = ClSupport.rt_init ()
      val dummySym = ClSym.tSym
      val dummyArr = ClArray.makeVector [ClVal.Fixnum 1]
      val dummyHt = ClHashtab.makeHashTable {test = ClVal.HtEql, size = 4, rehashSize = 1.5, rehashSizeVal = NONE, rehashThreshold = 0.75}
      val dummyRat = Rational.make (IntInf.fromInt 3, IntInf.fromInt 4)
      val dummyPkg = ClPackage.clPackage ClVal.pkgRegistry
      val dummyPath = ClPathname.parseNamestring "foo.lisp"
      val dummyRand = ref (Random.fromSeed 0w42)
      val dummyRt = ClVal.ClReadtable {id = ClVal.freshObjId (), caseMode = ref 0, payload = ref NONE}
      val dummyRestart = ClVal.ClRestart {
        id = ClVal.freshObjId (),
        name = dummySym,
        function = ClVal.Fun0 (fn () => ClVal.Nil),
        interactive = NONE,
        report = NONE,
        test = NONE,
        conditions = ref []
      }
      val dummyStream = ClStream.currentStandardOutput ()
      val dummyDesc = ClVal.ClStructDesc {
        id = ClVal.freshObjId (),
        name = dummySym,
        parent = NONE,
        slotNames = Vector.fromList [],
        printFn = NONE
      }
      val dummyStruct = ClVal.ClStruct {
        id = ClVal.freshObjId (),
        desc = dummyDesc,
        slots = Array.fromList []
      }
      val dummyClass = ClVal.ClassWrapper {
        id = ClVal.freshObjId (),
        classObj = ref ClVal.Nil,
        className = dummySym,
        slotNames = Vector.fromList [],
        obsolete = ref false,
        updateFn = ref NONE
      }
      val dummyClos = ClVal.ClClosInstance {
        id = ClVal.freshObjId (),
        wrapper = ref dummyClass,
        slots = ref (Array.fromList []),
        funcallable = ref NONE
      }
      val dummySymVal = ClVal.symToVal ClSym.tSym
      val f0 = ClVal.Fun0 (fn () => ClVal.Nil)
      val f1 = ClVal.Fun1 (fn x => x)
      val f2 = ClVal.Fun2 (fn (a, _) => a)
      val f3 = ClVal.Fun3 (fn (a, _, _) => a)
      val f4 = ClVal.Fun4 (fn (a, _, _, _) => a)
      val fN = ClVal.FunN (fn _ => ClVal.Nil)
      val fNamed = ClVal.FunNamed ("ID", f1)

      val valCases : (string * ClVal.cl_val * int) list = [
        ("Arr", ClVal.Arr dummyArr, A.tagValArr),
        ("Bignum", ClVal.Bignum (IntInf.fromInt 999), A.tagValBignum),
        ("Char", ClVal.Char 65, A.tagValChar),
        ("Clos", ClVal.Clos dummyClos, A.tagValClos),
        ("Complex", ClVal.Complex (ClVal.Fix 1, ClVal.Fix 2), A.tagValComplex),
        ("Cons", ClVal.Cons (ref ClVal.Nil, ref ClVal.Nil), A.tagValCons),
        ("DFloat", ClVal.DFloat 2.5, A.tagValDFloat),
        ("Fixnum", ClVal.Fixnum 42, A.tagValFixnum),
        ("Fun", ClVal.Fun f1, A.tagValFun),
        ("HashTab", ClVal.HashTab dummyHt, A.tagValHashTab),
        ("Nil", ClVal.Nil, A.tagValNil),
        ("Pathname", ClVal.Pathname dummyPath, A.tagValPathname),
        ("Pkg", ClVal.Pkg dummyPkg, A.tagValPkg),
        ("RandomState", ClVal.RandomState dummyRand, A.tagValRandomState),
        ("Rat", ClVal.Rat dummyRat, A.tagValRat),
        ("Readtable", ClVal.Readtable dummyRt, A.tagValReadtable),
        ("Restart", ClVal.Restart dummyRestart, A.tagValRestart),
        ("SFloat", ClVal.SFloat 1.5, A.tagValSFloat),
        ("Stream", ClVal.Stream dummyStream, A.tagValStream),
        ("Struct", ClVal.Struct dummyStruct, A.tagValStruct),
        ("Sym", dummySymVal, A.tagValSym),
        ("Unbound", ClVal.Unbound, A.tagValUnbound)
      ]
      val realCases : (string * ClVal.cl_real * int) list = [
        ("Big", ClVal.Big (IntInf.fromInt 123), A.tagRealBig),
        ("DoubleFloat", ClVal.DoubleFloat 2.5, A.tagRealDoubleFloat),
        ("Fix", ClVal.Fix 7, A.tagRealFix),
        ("Ratio", ClVal.Ratio dummyRat, A.tagRealRatio),
        ("SingleFloat", ClVal.SingleFloat 1.5, A.tagRealSingleFloat)
      ]
      val funCases : (string * ClVal.cl_fun * int) list = [
        ("Fun0", f0, A.tagFun0),
        ("Fun1", f1, A.tagFun1),
        ("Fun2", f2, A.tagFun2),
        ("Fun3", f3, A.tagFun3),
        ("Fun4", f4, A.tagFun4),
        ("FunN", fN, A.tagFunN),
        ("FunNamed", fNamed, A.tagFunNamed)
      ]
    in
      List.app (fn (nm, v, tag) => (
        Expect.eq Int.toString ("valTag " ^ nm, tag, fn () => ClVal.valTag v);
        Expect.eq Int.toString ("rt_val_tag " ^ nm, tag, fn () => ClSupport.rt_val_tag v)
      )) valCases;
      List.app (fn (nm, r, tag) => (
        Expect.eq Int.toString ("realTag " ^ nm, tag, fn () => ClVal.realTag r);
        Expect.eq Int.toString ("rt_real_tag " ^ nm, tag, fn () => ClSupport.rt_real_tag r)
      )) realCases;
      List.app (fn (nm, f, tag) =>
        Expect.eq Int.toString ("funTag " ^ nm, tag, fn () => ClVal.funTag f)
      ) funCases
    end

  (* ---- Cross-unit Mid ABI probe compiled against ClSupportAbi ---- *)

  fun buildAbiTestUnit (layer : A.layer) : Link.unitCode =
    let
      val ct = A.registerClTypes ()
      val opqTy = #clOpaqueTy ct
      val rnTy = #clRealTy ct
      val fnTy = #clFunTy ct
      val clTy = #clTy ct
      val vecClTy = vectorTy clTy
      val refClTy = Ty.refTy clTy

      fun symKey name =
        case A.find (layer, name) of
          SOME s => #key s
        | NONE => raise Fail ("missing support symbol: " ^ name)

      val gInit = fresh ()
      val gValTag = fresh ()
      val gRealTag = fresh ()
      val gMvCountRef = fresh ()
      val gMvBuf = fresh ()
      val gValuesVec = fresh ()
      val gMvCapture = fresh ()
      val gInternCl = fresh ()
      val gSymValRef = fresh ()
      val gSymVal = fresh ()
      val gSpecMark = fresh ()
      val gSpecPush = fresh ()
      val gSpecUnwind = fresh ()
      val gFreshTok = fresh ()
      val gMkExit = fresh ()
      val gIsExit = fresh ()
      val gExitVal = fresh ()
      val gHandlerBind = fresh ()
      val gFuncall = fresh ()
      val gPrimCall = fresh ()
      val gMkBignum = fresh ()
      val gMkRat = fresh ()
      val gMkComplex = fresh ()
      val gMkStr = fresh ()
      val gEqual = fresh ()
      val gObjId = fresh ()
      val gNumDiv = fresh ()
      val gFormat = fresh ()
      val gEval = fresh ()

      val imports : (int * Link.key * M.scheme * bool) list = [
        (gInit, symKey "ClSupport.rt_init", ([], Ty.arrow (Ty.unit, Ty.unit)), false),
        (gValTag, symKey "ClSupport.rt_val_tag", ([], Ty.arrow (clTy, Ty.int)), false),
        (gRealTag, symKey "ClSupport.rt_real_tag", ([], Ty.arrow (rnTy, Ty.int)), false),
        (gMvCountRef, symKey "ClSupport.rt_mv_count_ref", ([], Ty.arrow (Ty.unit, Ty.refTy Ty.int)), false),
        (gMvBuf, symKey "ClSupport.rt_mv_buf", ([], Ty.arrow (Ty.unit, arrayTy clTy)), false),
        (gValuesVec, symKey "ClSupport.rt_values_vec", ([], Ty.arrow (vecClTy, clTy)), false),
        (gMvCapture, symKey "ClSupport.rt_mv_capture", ([], Ty.arrow (clTy, clTy)), false),
        (gInternCl, symKey "ClSupport.rt_intern_cl", ([], Ty.arrow (Ty.string, clTy)), false),
        (gSymValRef, symKey "ClSupport.rt_sym_val_ref", ([], Ty.arrow (clTy, refClTy)), false),
        (gSymVal, symKey "ClSupport.rt_sym_val", ([], Ty.arrow (clTy, clTy)), false),
        (gSpecMark, symKey "ClSupport.rt_spec_mark", ([], Ty.arrow (Ty.unit, Ty.int)), false),
        (gSpecPush, symKey "ClSupport.rt_spec_push", ([], Ty.arrow (vecClTy, clTy)), false),
        (gSpecUnwind, symKey "ClSupport.rt_spec_unwind", ([], Ty.arrow (Ty.int, Ty.unit)), false),
        (gFreshTok, symKey "ClSupport.rt_fresh_token", ([], Ty.arrow (Ty.unit, Ty.int)), false),
        (gMkExit, symKey "ClSupport.rt_make_exit_exn", ([], Ty.arrow (vecClTy, Ty.exn)), false),
        (gIsExit, symKey "ClSupport.rt_exn_is_exit", ([], Ty.arrow (Ty.exn, Ty.int)), false),
        (gExitVal, symKey "ClSupport.rt_exn_exit_val", ([], Ty.arrow (Ty.exn, clTy)), false),
        (gHandlerBind, symKey "ClSupport.rt_handler_bind", ([], Ty.arrow (vecClTy, clTy)), false),
        (gFuncall, symKey "ClSupport.rt_funcall", ([], Ty.arrow (vecClTy, clTy)), false),
        (gPrimCall, symKey "ClSupport.rt_prim_call", ([], Ty.arrow (vecClTy, clTy)), false),
        (gMkBignum, symKey "ClSupport.rt_make_bignum", ([], Ty.arrow (Ty.string, clTy)), false),
        (gMkRat, symKey "ClSupport.rt_make_rat", ([], Ty.arrow (vecClTy, clTy)), false),
        (gMkComplex, symKey "ClSupport.rt_make_complex", ([], Ty.arrow (vecClTy, clTy)), false),
        (gMkStr, symKey "ClSupport.rt_make_string", ([], Ty.arrow (Ty.string, clTy)), false),
        (gEqual, symKey "ClSupport.rt_equal", ([], Ty.arrow (vecClTy, Ty.bool)), false),
        (gObjId, symKey "ClSupport.rt_obj_id", ([], Ty.arrow (clTy, Ty.int)), false),
        (gNumDiv, symKey "ClSupport.rt_num_div", ([], Ty.arrow (vecClTy, clTy)), false),
        (gFormat, symKey "ClSupport.rt_format_val", ([], Ty.arrow (clTy, Ty.string)), false),
        (gEval, symKey "ClSupport.rt_eval", ([], Ty.arrow (clTy, clTy)), false)
      ]

      fun printS (sAtom, body) =
        letU (prim1 ("print", Ty.string, Ty.unit, sAtom), body)

      fun printLine (label : string, valStrAtom : M.atom, rest : M.exp) : M.exp =
        printS (cStr (label ^ "="), printS (valStrAtom, printS (cStr "\n", rest)))

      fun mkVec (elems, k) = emitVector (clTy, M.Con0 (A.tagValNil, clTy), elems, k)

      fun mkCons (a, d, k) =
        let1 (refClTy, prim1 ("ref_new", clTy, refClTy, a), fn ra =>
        let1 (refClTy, prim1 ("ref_new", clTy, refClTy, d), fn rd =>
        let1 (Ty.tuple [refClTy, refClTy], M.Tuple [ra, rd], fn tup =>
        let1 (clTy, M.Con (A.tagValCons, clTy, tup), k))))

      fun mkFun1 (bodyFn : M.atom -> M.exp, k : M.atom -> M.exp) : M.exp =
        let
          val fVar = fresh ()
          val xVar = fresh ()
          val fd : M.fundef = {
            name = fVar,
            label = SOME "abi_fn1",
            tyvars = [],
            params = [(xVar, clTy)],
            result = clTy,
            body = bodyFn (aVar xVar)
          }
        in
          M.Fun ([fd],
            let1 (fnTy, M.Con (A.tagFun1, fnTy, aVar fVar), fn fnVal =>
            let1 (clTy, M.Con (A.tagValFun, clTy, fnVal), k)))
        end

      fun mkFun2 (bodyFn : M.atom * M.atom -> M.exp, k : M.atom -> M.exp) : M.exp =
        let
          val fVar = fresh ()
          val pVar = fresh ()
          val aVar0 = fresh ()
          val bVar0 = fresh ()
          val fd : M.fundef = {
            name = fVar,
            label = SOME "abi_fn2",
            tyvars = [],
            params = [(pVar, Ty.tuple [clTy, clTy])],
            result = clTy,
            body =
              let1 (clTy, M.Select (0, aVar pVar), fn va =>
              let1 (clTy, M.Select (1, aVar pVar), fn vb =>
                bodyFn (va, vb)))
          }
          val _ = (aVar0, bVar0)
        in
          M.Fun ([fd],
            let1 (fnTy, M.Con (A.tagFun2, fnTy, aVar fVar), fn fnVal =>
            let1 (clTy, M.Con (A.tagValFun, clTy, fnVal), k)))
        end

      (* Exhaustive Mid.Case over all 22 cl_val constructors, verifying Mid tag matches rt_val_tag *)
      val allValTags = [
        A.tagValArr, A.tagValBignum, A.tagValChar, A.tagValClos, A.tagValComplex,
        A.tagValCons, A.tagValDFloat, A.tagValFixnum, A.tagValFun, A.tagValHashTab,
        A.tagValNil, A.tagValPathname, A.tagValPkg, A.tagValRandomState, A.tagValRat,
        A.tagValReadtable, A.tagValRestart, A.tagValSFloat, A.tagValStream,
        A.tagValStruct, A.tagValSym, A.tagValUnbound
      ]
      val allRealTags = [
        A.tagRealBig, A.tagRealDoubleFloat, A.tagRealFix, A.tagRealRatio, A.tagRealSingleFloat
      ]
      val allFunTags = [
        A.tagFun0, A.tagFun1, A.tagFun2, A.tagFun3, A.tagFun4, A.tagFunN, A.tagFunNamed
      ]

      fun withTagCheckers (k : M.atom * M.atom * M.atom -> M.exp) : M.exp =
        let
          val fCheckVal = fresh ()
          val vArg = fresh ()
          val fCheckReal = fresh ()
          val rArg = fresh ()
          val fCheckFun = fresh ()
          val fnArg = fresh ()

          val valBody =
            let1 (Ty.int, M.App (aGlob gValTag, [aVar vArg]), fn rtTag =>
            M.Case (aVar vArg,
              List.map (fn t =>
                (t, M.Return (prim2 ("poly_eq", Ty.int, Ty.int, Ty.bool, cInt t, rtTag))))
                allValTags,
              NONE))

          val realBody =
            let1 (Ty.int, M.App (aGlob gRealTag, [aVar rArg]), fn rtTag =>
            M.Case (aVar rArg,
              List.map (fn t =>
                (t, M.Return (prim2 ("poly_eq", Ty.int, Ty.int, Ty.bool, cInt t, rtTag))))
                allRealTags,
              NONE))

          val funBody =
            M.Case (aVar fnArg,
              List.map (fn t => (t, M.Return (M.Atom (cInt t)))) allFunTags,
              NONE)

          val fdVal : M.fundef = {
            name = fCheckVal, label = SOME "check_val_tag", tyvars = [],
            params = [(vArg, clTy)], result = Ty.bool, body = valBody
          }
          val fdReal : M.fundef = {
            name = fCheckReal, label = SOME "check_real_tag", tyvars = [],
            params = [(rArg, rnTy)], result = Ty.bool, body = realBody
          }
          val fdFun : M.fundef = {
            name = fCheckFun, label = SOME "mid_fun_tag", tyvars = [],
            params = [(fnArg, fnTy)], result = Ty.int, body = funBody
          }
        in
          M.Fun ([fdVal, fdReal, fdFun], k (aVar fCheckVal, aVar fCheckReal, aVar fCheckFun))
        end

      fun boolAnd (a : M.atom, b : M.atom, k : M.atom -> M.exp) : M.exp =
        let val j = fresh () val r = fresh () in
          M.Join (j, [(r, Ty.bool)], k (aVar r),
            M.If (a, M.Jump (j, [b]), M.Jump (j, [cBool false])))
        end

      fun deconFix (vAtom, badExp, k) =
        M.Case (vAtom, [(A.tagValFixnum, let1 (Ty.int, M.Decon (A.tagValFixnum, clTy, vAtom), k))], SOME badExp)

      fun deconComplex (vAtom, badExp, k) =
        M.Case (vAtom, [(A.tagValComplex,
          let1 (Ty.tuple [rnTy, rnTy], M.Decon (A.tagValComplex, clTy, vAtom), fn tup =>
          let1 (rnTy, M.Select (0, tup), fn r0 =>
          let1 (rnTy, M.Select (1, tup), fn r1 => k (r0, r1)))))], SOME badExp)

      fun deconFun (vAtom, badExp, k) =
        M.Case (vAtom, [(A.tagValFun, let1 (fnTy, M.Decon (A.tagValFun, clTy, vAtom), k))], SOME badExp)

      fun checkAllTags (chkVal, chkReal, chkFun, cont : M.exp) : M.exp =
        let
          val vNil = M.Con0 (A.tagValNil, clTy)
          val vUnbound = M.Con0 (A.tagValUnbound, clTy)
          fun foldChecks (_, [], acc, k) = k acc
            | foldChecks (f, x :: xs, acc, k) =
                let1 (Ty.bool, M.App (f, [x]), fn b =>
                boolAnd (acc, b, fn acc2 => foldChecks (f, xs, acc2, k)))
        in
          let1 (opqTy, M.Con (0, opqTy, cInt 0), fn dummyOpq =>
          let1 (clTy, M.App (aGlob gMkStr, [cStr "hi"]), fn vArr =>
          let1 (clTy, M.App (aGlob gMkBignum, [cStr "999999999999999999999999999999"]), fn vBig =>
          let1 (clTy, M.Con (A.tagValChar, clTy, cInt 65), fn vChar =>
          let1 (clTy, M.Con (A.tagValClos, clTy, dummyOpq), fn vClos =>
          let1 (rnTy, M.Con (A.tagRealFix, rnTy, cInt 3), fn rFix1 =>
          let1 (rnTy, M.Con (A.tagRealFix, rnTy, cInt 4), fn rFix2 =>
          let1 (Ty.tuple [rnTy, rnTy], M.Tuple [rFix1, rFix2], fn cTup =>
          let1 (clTy, M.Con (A.tagValComplex, clTy, cTup), fn vComplexFix =>
          let1 (clTy, M.Con (A.tagValDFloat, clTy, cReal "2.5"), fn vDFlo =>
          let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 21), fn vFix =>
          let1 (clTy, M.Con (A.tagValSFloat, clTy, cReal "1.5"), fn vSFlo =>
          mkCons (vFix, vDFlo, fn vCons =>
          mkFun2 (fn (a, b) =>
            let val bad = M.Return (M.Atom (M.Con0 (A.tagValNil, clTy))) in
              deconFix (a, bad, fn ai =>
              deconFix (b, bad, fn bi =>
              let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, ai, bi), fn s =>
              let1 (clTy, M.Con (A.tagValFixnum, clTy, s), fn r =>
                M.Return (M.Atom r)))))
            end, fn vFun =>
          let1 (clTy, M.App (aGlob gMkStr, [cStr "make-hash-table"]), fn sMakeHt =>
          mkVec ([sMakeHt], fn htVec =>
          let1 (clTy, M.App (aGlob gPrimCall, [htVec]), fn vHt =>
          let1 (clTy, M.Con (A.tagValPathname, clTy, dummyOpq), fn vPath =>
          let1 (clTy, M.App (aGlob gInternCl, [cStr "T"]), fn vSym =>
          let1 (clTy, M.App (aGlob gMkStr, [cStr "symbol-package"]), fn sSymPkg =>
          mkVec ([sSymPkg, vSym], fn pkgVec =>
          let1 (clTy, M.App (aGlob gPrimCall, [pkgVec]), fn vPkg =>
          let1 (clTy, M.Con (A.tagValRandomState, clTy, dummyOpq), fn vRand =>
          let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 3), fn v3 =>
          let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 4), fn v4 =>
          mkVec ([v3, v4], fn ratVec =>
          let1 (clTy, M.App (aGlob gMkRat, [ratVec]), fn vRat =>
          let1 (clTy, M.Con (A.tagValReadtable, clTy, dummyOpq), fn vRt =>
          let1 (clTy, M.Con (A.tagValRestart, clTy, dummyOpq), fn vRestart =>
          let1 (clTy, M.App (aGlob gInternCl, [cStr "*STANDARD-OUTPUT*"]), fn vStdOutSym =>
          let1 (clTy, M.App (aGlob gSymVal, [vStdOutSym]), fn vStream =>
          let1 (clTy, M.Con (A.tagValStruct, clTy, dummyOpq), fn vStruct =>
          mkVec ([vBig, vDFlo], fn cmpBD =>
          let1 (clTy, M.App (aGlob gMkComplex, [cmpBD]), fn vC1 =>
          mkVec ([vRat, vSFlo], fn cmpRS =>
          let1 (clTy, M.App (aGlob gMkComplex, [cmpRS]), fn vC2 =>
          deconComplex (vC1, printLine ("tags_ok", cStr "false", M.Return (M.Atom cUnit)), fn (rBig, rDFlo) =>
          deconComplex (vC2, printLine ("tags_ok", cStr "false", M.Return (M.Atom cUnit)), fn (rRat, rSFlo) =>
          deconFun (vFun, printLine ("tags_ok", cStr "false", M.Return (M.Atom cUnit)), fn fUnwrapped =>
          let1 (Ty.int, M.App (chkFun, [fUnwrapped]), fn fTag =>
          let1 (Ty.bool, prim2 ("poly_eq", Ty.int, Ty.int, Ty.bool, fTag, cInt A.tagFun2), fn fTagOk =>
          let val vals22 = [
            vArr, vBig, vChar, vClos, vComplexFix, vCons, vDFlo, vFix, vFun, vHt,
            vNil, vPath, vPkg, vRand, vRat, vRt, vRestart, vSFlo, vStream, vStruct,
            vSym, vUnbound
          ] in
            foldChecks (chkVal, vals22, fTagOk, fn vOk =>
            foldChecks (chkReal, [rBig, rDFlo, rFix1, rRat, rSFlo], vOk, fn allOk =>
            boolToStrJoin (allOk, fn okStr =>
              printLine ("tags_ok", okStr, cont))))
          end)))))))))))))))))))))))))))))))))))))))))
        end

      fun stepAfterTags () =
        (* Test 2: obj_id monotonicity, Cons Decon + format, and equal *)
        let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 21), fn v21 =>
        let1 (clTy, M.Con (A.tagValDFloat, clTy, cReal "2.5"), fn v25 =>
        mkCons (v21, v25, fn p1 =>
        mkCons (v21, v25, fn p2 =>
        let1 (Ty.int, M.App (aGlob gObjId, [p1]), fn id1a =>
        let1 (Ty.int, M.App (aGlob gObjId, [p1]), fn id1b =>
        let1 (Ty.int, M.App (aGlob gObjId, [p2]), fn id2 =>
        let1 (Ty.bool, prim2 ("poly_eq", Ty.int, Ty.int, Ty.bool, id1a, id1b), fn sameId =>
        let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, id1a, id2), fn monoId =>
        boolAnd (sameId, monoId, fn idOk =>
        mkVec ([p1, p2], fn eqVec =>
        let1 (Ty.bool, M.App (aGlob gEqual, [eqVec]), fn eqOk =>
        let1 (Ty.string, M.App (aGlob gFormat, [p1]), fn pStr =>
        printLine ("cons", pStr,
        boolToStrJoin (eqOk, fn eqStr =>
        printLine ("equal", eqStr,
        boolToStrJoin (idOk, fn idStr =>
        printLine ("obj_id_ok", idStr,
          (* Test 3: Direct Funcall on Mid-constructed Fun2 *)
          mkFun2 (fn (a, b) =>
            let val bad = M.Return (M.Atom (M.Con0 (A.tagValNil, clTy))) in
              deconFix (a, bad, fn ai =>
              deconFix (b, bad, fn bi =>
              let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, ai, bi), fn s =>
              let1 (Ty.int, prim2 ("int_mul", Ty.int, Ty.int, Ty.int, s, cInt 2), fn d =>
              let1 (clTy, M.Con (A.tagValFixnum, clTy, d), fn res =>
                M.Return (M.Atom res))))))
            end, fn f2 =>
          let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 10), fn v10 =>
          let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 11), fn v11 =>
          mkVec ([f2, v10, v11], fn fcVec =>
          let1 (clTy, M.App (aGlob gFuncall, [fcVec]), fn fcRes =>
          let1 (Ty.string, M.App (aGlob gFormat, [fcRes]), fn fcStr =>
          printLine ("funcall", fcStr,
            (* Test 4: D21 MV protocol via mv_count_ref / mv_buf / mv_capture *)
            let1 (Ty.refTy Ty.int, M.App (aGlob gMvCountRef, [cUnit]), fn mvCnt =>
            let1 (arrayTy clTy, M.App (aGlob gMvBuf, [cUnit]), fn mvBuf =>
            let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 100), fn v100 =>
            let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 200), fn v200 =>
            let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 300), fn v300 =>
            letU (prim3 ("array_update", arrayTy clTy, Ty.int, clTy, Ty.unit, mvBuf, cInt 1, v200),
            letU (prim3 ("array_update", arrayTy clTy, Ty.int, clTy, Ty.unit, mvBuf, cInt 2, v300),
            letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, mvCnt, cInt 3),
            let1 (clTy, M.App (aGlob gMvCapture, [v100]), fn mvList =>
            let1 (Ty.string, M.App (aGlob gFormat, [mvList]), fn mvStr =>
            printLine ("mv", mvStr,
              (* Test 5: D22 Shallow SPECIAL binding + unwind *)
              let1 (clTy, M.App (aGlob gInternCl, [cStr "*ABI-TEST-SPEC*"]), fn spSym =>
              let1 (refClTy, M.App (aGlob gSymValRef, [spSym]), fn spRef =>
              let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 11), fn v11 =>
              let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 22), fn v22 =>
              letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, spRef, v11),
              let1 (Ty.int, M.App (aGlob gSpecMark, [cUnit]), fn mark =>
              mkVec ([spSym, v22], fn spVec =>
              let1 (clTy, M.App (aGlob gSpecPush, [spVec]), fn _ =>
              let1 (clTy, prim1 ("ref_get", refClTy, clTy, spRef), fn innerVal =>
              letU (M.App (aGlob gSpecUnwind, [mark]),
              let1 (clTy, prim1 ("ref_get", refClTy, clTy, spRef), fn outerVal =>
              let1 (Ty.string, M.App (aGlob gFormat, [innerVal]), fn inStr =>
              let1 (Ty.string, M.App (aGlob gFormat, [outerVal]), fn outStr =>
              printLine ("spec_in", inStr,
              printLine ("spec_out", outStr,
                (* Test 6: D19 Direct-style Mid.Handle + Mid.Raise exit token *)
                let1 (Ty.int, M.App (aGlob gFreshTok, [cUnit]), fn tok =>
                let
                  val exVar = fresh ()
                  val jExit = fresh ()
                  val exitResVar = fresh ()
                  val exitRes = aVar exitResVar
                in
                  M.Join (jExit, [(exitResVar, clTy)],
                    let1 (Ty.string, M.App (aGlob gFormat, [exitRes]), fn exStr =>
                    printLine ("exit_val", exStr,
                      (* Test 7: rt_handler_bind catching CONTROL-ERROR from rt_eval stub *)
                      let1 (clTy, M.App (aGlob gInternCl, [cStr "CONTROL-ERROR"]), fn ctrlSym =>
                      let1 (Ty.int, M.App (aGlob gFreshTok, [cUnit]), fn hTok =>
                      let
                        val hExVar = fresh ()
                        val jCatch = fresh ()
                        val caughtVar = fresh ()
                        val f0Var = fresh ()
                        val fd0 : M.fundef = {
                          name = f0Var, label = SOME "eval_thunk", tyvars = [],
                          params = [(fresh (), Ty.unit)], result = clTy,
                          body =
                            let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 1), fn v1 =>
                              M.Return (M.App (aGlob gEval, [v1])))
                        }
                      in
                        M.Join (jCatch, [(caughtVar, clTy)],
                          let1 (Ty.string, M.App (aGlob gFormat, [aVar caughtVar]), fn cStr2 =>
                            printLine ("eval_stub_caught", cStr2,
                              M.Return (M.Atom cUnit))),
                          M.Handle (
                            mkFun1 (fn _ =>
                              let1 (clTy, M.Con (A.tagValFixnum, clTy, hTok), fn vhTok =>
                              let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 555), fn v555 =>
                              mkVec ([vhTok, v555], fn hv =>
                              let1 (Ty.exn, M.App (aGlob gMkExit, [hv]), fn hex =>
                                M.Raise hex)))), fn hFn =>
                            mkCons (hFn, M.Con0 (A.tagValNil, clTy), fn hTail =>
                            mkCons (ctrlSym, hTail, fn hPair =>
                            mkCons (hPair, M.Con0 (A.tagValNil, clTy), fn hPairs =>
                            M.Fun ([fd0],
                              let1 (fnTy, M.Con (A.tagFun0, fnTy, aVar f0Var), fn f0 =>
                              let1 (clTy, M.Con (A.tagValFun, clTy, f0), fn vThunk =>
                              mkVec ([hPairs, vThunk], fn hbVec =>
                              let1 (clTy, M.App (aGlob gHandlerBind, [hbVec]), fn res0 =>
                                M.Jump (jCatch, [res0])))))))))),
                            hExVar,
                            let1 (Ty.int, M.App (aGlob gIsExit, [aVar hExVar]), fn gt =>
                            let1 (Ty.bool, prim2 ("poly_eq", Ty.int, Ty.int, Ty.bool, gt, hTok), fn tm =>
                              M.If (tm,
                                let1 (clTy, M.App (aGlob gExitVal, [aVar hExVar]), fn ev =>
                                  M.Jump (jCatch, [ev])),
                                M.Raise (aVar hExVar))))))
                      end)))),
                    M.Handle (
                      let1 (clTy, M.Con (A.tagValFixnum, clTy, tok), fn vTok =>
                      let1 (clTy, M.Con (A.tagValFixnum, clTy, cInt 777), fn v777 =>
                      mkVec ([vTok, v777], fn exVec =>
                      let1 (Ty.exn, M.App (aGlob gMkExit, [exVec]), fn exObj =>
                        M.Raise exObj)))),
                      exVar,
                      let1 (Ty.int, M.App (aGlob gIsExit, [aVar exVar]), fn gotTok =>
                      let1 (Ty.bool, prim2 ("poly_eq", Ty.int, Ty.int, Ty.bool, gotTok, tok), fn tokMatch =>
                        M.If (tokMatch,
                          let1 (clTy, M.App (aGlob gExitVal, [aVar exVar]), fn ev =>
                            M.Jump (jExit, [ev])),
                          M.Raise (aVar exVar))))))
                end))))))))))))))))))))))))))))))))))))))))))))))))))))

      val mainBody =
        letU (M.App (aGlob gInit, [cUnit]),
        withTagCheckers (fn (chkVal, chkReal, chkFun) =>
          checkAllTags (chkVal, chkReal, chkFun, stepAfterTags ())))

      val prog : M.program = [M.Do ([], mainBody)]
    in
      compileMidUnit {
        identity = "cl_abi_probe",
        imports = imports,
        exports = [],
        prog = prog
      }
    end

  val expectedAbiOutput : string =
    String.concat [
      "tags_ok=true\n",
      "cons=(21 . 2.5d0)\n",
      "equal=true\n",
      "obj_id_ok=true\n",
      "funcall=42\n",
      "mv=(100 200 300)\n",
      "spec_in=22\n",
      "spec_out=11\n",
      "exit_val=777\n",
      "eval_stub_caught=555\n"
    ]

  fun testManifestAndLookup () : unit =
    let
      val required = [
        "ClSupport.rt_init",
        "ClSupport.rt_val_tag",
        "ClSupport.rt_real_tag",
        "ClSupport.rt_mv_count_ref",
        "ClSupport.rt_mv_buf",
        "ClSupport.rt_values_list",
        "ClSupport.rt_values_vec",
        "ClSupport.rt_mv_capture",
        "ClSupport.rt_mv_save",
        "ClSupport.rt_mv_restore",
        "ClSupport.rt_intern_cl",
        "ClSupport.rt_intern_kw",
        "ClSupport.rt_intern_in",
        "ClSupport.rt_make_uninterned",
        "ClSupport.rt_sym_val_ref",
        "ClSupport.rt_sym_val",
        "ClSupport.rt_set_sym_val",
        "ClSupport.rt_sym_fun",
        "ClSupport.rt_set_sym_fun",
        "ClSupport.rt_sym_setf_fun",
        "ClSupport.rt_set_sym_setf_fun",
        "ClSupport.rt_spec_mark",
        "ClSupport.rt_spec_push",
        "ClSupport.rt_spec_unwind",
        "ClSupport.rt_progv",
        "ClSupport.rt_fresh_token",
        "ClSupport.rt_make_exit_exn",
        "ClSupport.rt_exn_is_exit",
        "ClSupport.rt_exn_exit_val",
        "ClSupport.rt_raise_expired_exit",
        "ClSupport.rt_catch_push",
        "ClSupport.rt_catch_pop",
        "ClSupport.rt_make_throw_exn",
        "ClSupport.rt_exn_is_throw",
        "ClSupport.rt_exn_throw_val",
        "ClSupport.rt_handler_bind",
        "ClSupport.rt_restart_bind",
        "ClSupport.rt_signal",
        "ClSupport.rt_error",
        "ClSupport.rt_invoke_restart",
        "ClSupport.rt_funcall",
        "ClSupport.rt_apply",
        "ClSupport.rt_prim_call",
        "ClSupport.rt_make_bignum",
        "ClSupport.rt_make_rat",
        "ClSupport.rt_make_complex",
        "ClSupport.rt_make_string",
        "ClSupport.rt_make_bitvec",
        "ClSupport.rt_eq",
        "ClSupport.rt_eql",
        "ClSupport.rt_equal",
        "ClSupport.rt_equalp",
        "ClSupport.rt_obj_id",
        "ClSupport.rt_sxhash",
        "ClSupport.rt_num_add",
        "ClSupport.rt_num_sub",
        "ClSupport.rt_num_mul",
        "ClSupport.rt_num_div",
        "ClSupport.rt_num_eq",
        "ClSupport.rt_num_lt",
        "ClSupport.rt_num_gt",
        "ClSupport.rt_num_le",
        "ClSupport.rt_num_ge",
        "ClSupport.rt_typep",
        "ClSupport.rt_subtypep",
        "ClSupport.rt_type_of",
        "ClSupport.rt_coerce",
        "ClSupport.rt_format_val",
        "ClSupport.rt_print_val",
        "ClSupport.rt_flush_streams",
        "ClSupport.rt_exit",
        "ClSupport.rt_eval",
        "ClSupport.rt_load",
        "ClSupport.rt_compile",
        "ClSupport.rt_compile_file",
        "ClSupport.rt_macroexpand",
        "ClSupport.rt_read_eval"
      ]
      fun checkTarget (tgt : string, dir : string) =
        let
          val layer = A.loadDir dir
          val () = Expect.eq (fn s => s) ("layer target " ^ tgt, tgt, fn () => A.target layer)
          val () = Expect.that ("layer units non-empty " ^ tgt, not (null (A.units layer)))
          val manifest = A.formatManifest layer
          val () = Expect.that ("manifest non-empty " ^ tgt, String.size manifest > 0)
        in
          List.app (fn sym =>
            (Expect.that (tgt ^ " find " ^ sym, isSome (A.find (layer, sym)));
             Expect.that (tgt ^ " findWithArity(1) " ^ sym,
                          isSome (A.findWithArity (layer, sym, 1)))))
            required
        end
    in
      checkTarget ("registers", "bin/rlisp.support.layer/registers");
      checkTarget ("stack", "bin/rlisp.support.layer/stack");
      let
        val origCwd = OS.FileSys.getDir ()
        val nonRepoDir = mkTempDir "nonrepo_cwd"
        fun restoreCwd () = (OS.FileSys.chDir origCwd) handle _ => ()
      in
        (OS.FileSys.chDir nonRepoDir;
         checkTarget ("registers", origCwd ^ "/bin/rlisp.support.layer/registers");
         checkTarget ("stack", origCwd ^ "/bin/rlisp.support.layer/stack");
         restoreCwd ())
        handle e => (restoreCwd (); raise e)
      end
    end

  fun testCrossUnitExecution () : unit =
    let
      val dir = mkTempDir "cl_support_abi"
      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)
      fun compileAndLink (tgt : string, level : int, rbcPath : string) =
        let
          val layerDir = "bin/rlisp.support.layer/" ^ tgt
          val layer = A.loadDir layerDir
          val () = CompilerSettings.target := tgt
          val () = Pass.level := level
          val () = Pass.lintGiven := SOME level
          val unit = buildAbiTestUnit layer
          val () = restore ()
        in
          A.linkWithSupport {
            supportUnits = A.units layer,
            evalUnits = [],
            stdlibUnits = [],
            lispUnits = [unit],
            target = tgt,
            out = rbcPath
          }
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
       ignore (needCmd ("runeopt",
         "timeout 60 bin/runeopt " ^ shellQuote stkO2 ^ " -o " ^ shellQuote nativeExe));
       Expect.eq (fn s => s) ("native runeopt", expectedAbiOutput, fn () =>
         needCmd ("native run", "timeout 60 " ^ shellQuote nativeExe)))
      handle Error.Bug msg => raise Fail ("Error.Bug: " ^ msg)
    end
end

structure ClSupportAbiTestMain = Main (struct
  val name = "cl-support-abi"
  val tests = Test.describe "cl-support-abi" [
    Test.it "in-process-tag-pin" (fn () => ClSupportAbiTest.testInProcessTags ()),
    Test.it "manifest-and-lookup" (fn () =>
      (ClSupportAbiTest.testManifestAndLookup ();
       ClSupportAbiTest.cleanupTempDirs ())
      handle ClSupportAbi.SupportError msg => (ClSupportAbiTest.cleanupTempDirs (); raise Fail ("SupportError: " ^ msg))
           | e => (ClSupportAbiTest.cleanupTempDirs (); raise e)),
    Test.it "cross-unit-mid-execution" (fn () =>
      (ClSupportAbiTest.testCrossUnitExecution ();
       ClSupportAbiTest.cleanupTempDirs ())
      handle ClSupportAbi.SupportError msg => (ClSupportAbiTest.cleanupTempDirs (); raise Fail ("SupportError: " ^ msg))
           | e => (ClSupportAbiTest.cleanupTempDirs (); raise e))
  ]
end)
val () = ClSupportAbiTestMain.main ()
