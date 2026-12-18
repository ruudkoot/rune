(* libraries: test/unit collections unicode *)
(* Unit tests for Milestone M3: ClSym & ClPackage
   (docs/plans/language/lisp.md). *)
structure ClPkgTest =
struct
  structure S = ClSym
  structure P = ClPackage

  val check = Expect.that
  fun isNone NONE = true
    | isNone (SOME _) = false

  datatype test_val =
      VUnbound
    | VNil
    | VSym of S.sym
    | VInt of int

  fun makeValReg () =
    S.newRegistry {
      unbound = VUnbound,
      nilVal = VNil,
      tVal = VSym S.tSym,
      wrapSym = VSym
    }

  fun isPkgErr (P.PackageError _) = true
    | isPkgErr _ = false

  fun isConstErr (S.ConstantSymbol _) = true
    | isConstErr _ = false

  fun isUnboundErr (S.UnboundVariable _) = true
    | isUnboundErr _ = false

  fun isUndefFunErr (S.UndefinedFunction _) = true
    | isUndefFunErr _ = false

  fun emptyDefPkg name : P.defpackage_spec = {
    name = name,
    nicknames = [],
    documentation = NONE,
    size = NONE,
    shadows = [],
    shadowingImportFrom = [],
    use = SOME [],
    importFrom = [],
    interns = [],
    exports = [],
    localNicknames = []
  }

  (* ---- 1. Canonical CL:NIL / CL:T duality and Lisp-2 symbol slots ---- *)

  fun testNilDualityAndSlots () =
    let
      val reg = P.newRegistry ()
      val cl = P.clPackage reg
      val clu = P.clUserPackage reg
      val kw = P.keywordPackage reg
      val vreg = makeValReg ()

      val () = check ("nilSym id = 0", S.id S.nilSym = 0)
      val () = check ("tSym id = 1", S.id S.tSym = 1)
      val () = check ("nilSym name", S.name S.nilSym = "NIL")
      val () = check ("tSym name", S.name S.tSym = "T")
      val () = check ("nilSym home is CL", S.homePkgId S.nilSym = SOME S.clPkgId)
      val () = check ("tSym home is CL", S.homePkgId S.tSym = SOME S.clPkgId)
      val () = check ("nilSym predicates",
        S.isNil S.nilSym andalso not (S.isT S.nilSym) andalso not (S.isKeyword S.nilSym)
        andalso S.isConstant S.nilSym andalso S.isSelfEvaluating S.nilSym)
      val () = check ("tSym predicates",
        S.isT S.tSym andalso not (S.isNil S.tSym) andalso not (S.isKeyword S.tSym)
        andalso S.isConstant S.tSym andalso S.isSelfEvaluating S.tSym)

      val () = check ("CL:NIL is external in CL",
        case P.findSymbol ("NIL", cl) of
          SOME (s, P.External) => S.equal (s, S.nilSym)
        | _ => false)
      val () = check ("NIL is inherited in CL-USER",
        case P.findSymbol ("NIL", clu) of
          SOME (s, P.Inherited) => S.equal (s, S.nilSym)
        | _ => false)
      val () = check ("intern NIL in CL-USER returns nilSym",
        let
          val (s, st) = P.intern (reg, "NIL", clu)
        in
          S.equal (s, S.nilSym) andalso st = SOME P.Inherited
        end)

      val () = check ("NIL boundp and self-value",
        S.boundp (vreg, S.nilSym) andalso
        (case S.symbolValue (vreg, S.nilSym) of VNil => true | _ => false))
      val () = check ("T boundp and self-value",
        S.boundp (vreg, S.tSym) andalso
        (case S.symbolValue (vreg, S.tSym) of VSym s => S.equal (s, S.tSym) | _ => false))

      val () = Expect.raises ("setSymbolValue NIL raises ConstantSymbol",
        isConstErr, fn () => S.setSymbolValue (vreg, S.nilSym, VInt 1))
      val () = Expect.raises ("makunbound NIL raises ConstantSymbol",
        isConstErr, fn () => ignore (S.makunbound (vreg, S.nilSym)))
      val () = Expect.raises ("setSymbolValue T raises ConstantSymbol",
        isConstErr, fn () => S.setSymbolValue (vreg, S.tSym, VInt 1))

      (* Keyword self-evaluating constant *)
      val (kFoo, kSt) = P.intern (reg, "FOO", kw)
      val () = check ("new keyword status NONE", kSt = NONE)
      val () = check ("keyword flags",
        S.isKeyword kFoo andalso S.isConstant kFoo andalso S.isSelfEvaluating kFoo
        andalso S.homePkgId kFoo = SOME S.keywordPkgId)
      val () = check ("keyword self-value",
        S.boundp (vreg, kFoo) andalso
        (case S.symbolValue (vreg, kFoo) of VSym s => S.equal (s, kFoo) | _ => false))
      val () = Expect.raises ("setSymbolValue keyword raises ConstantSymbol",
        isConstErr, fn () => S.setSymbolValue (vreg, kFoo, VInt 99))

      (* Lisp-2 slots on regular symbol *)
      val (sym, _) = P.intern (reg, "MY-SYM", clu)
      val (indA, _) = P.intern (reg, "PROP-A", kw)
      val (indB, _) = P.intern (reg, "PROP-B", kw)
      val () = check ("unbound initially", not (S.boundp (vreg, sym)) andalso not (S.fboundp (vreg, sym)))
      val () = Expect.raises ("symbolValue when unbound",
        isUnboundErr, fn () => ignore (S.symbolValue (vreg, sym)))
      val () = Expect.raises ("symbolFunction when unbound",
        isUndefFunErr, fn () => ignore (S.symbolFunction (vreg, sym)))
      val () = Expect.raises ("symbolSetfFunction when unbound",
        isUndefFunErr, fn () => ignore (S.symbolSetfFunction (vreg, sym)))

      val () = S.setSymbolValue (vreg, sym, VInt 10)
      val () = S.setSymbolFunction (vreg, sym, VInt 20)
      val () = S.setSymbolSetfFunction (vreg, sym, VInt 30)
      val _ = S.putProp (vreg, sym, indA, VInt 40)
      val _ = S.putProp (vreg, sym, indB, VInt 50)
      val () = check ("Lisp-2 slots independent",
        S.boundp (vreg, sym) andalso S.fboundp (vreg, sym) andalso S.setfBoundp (vreg, sym) andalso
        (case (S.symbolValue (vreg, sym), S.symbolFunction (vreg, sym), S.symbolSetfFunction (vreg, sym)) of
           (VInt 10, VInt 20, VInt 30) => true
         | _ => false))
      val () = check ("cellValRef direct read/write",
        let
          val c = S.cellOf (vreg, sym)
          val vr = S.cellValRef c
        in
          (case !vr of VInt 10 => true | _ => false)
        end)
      val () = check ("plist getProp/remProp",
        (case S.getProp (vreg, sym, indA) of SOME (VInt 40) => true | _ => false) andalso
        S.remProp (vreg, sym, indA) andalso
        not (S.remProp (vreg, sym, indA)) andalso
        isNone (S.getProp (vreg, sym, indA)) andalso
        (case S.getProp (vreg, sym, indB) of SOME (VInt 50) => true | _ => false))

      (* copy-symbol *)
      val cFalse = S.copySymbolCell (vreg, sym, false)
      val cTrue = S.copySymbolCell (vreg, sym, true)
      val () = check ("copySymbolCell copyProps=false",
        S.name cFalse = "MY-SYM" andalso isNone (S.homePkgId cFalse) andalso
        not (S.boundp (vreg, cFalse)) andalso not (S.fboundp (vreg, cFalse)) andalso
        List.null (S.symbolPlist (vreg, cFalse)))
      val () = check ("copySymbolCell copyProps=true",
        S.name cTrue = "MY-SYM" andalso isNone (S.homePkgId cTrue) andalso
        S.boundp (vreg, cTrue) andalso S.fboundp (vreg, cTrue) andalso S.setfBoundp (vreg, cTrue) andalso
        (case (S.symbolValue (vreg, cTrue), S.getProp (vreg, cTrue, indB)) of
           (VInt 10, SOME (VInt 50)) => true
         | _ => false))
      val _ = S.putProp (vreg, cTrue, indA, VInt 999)
      val () = check ("copy-symbol plist mutation isolated",
        isNone (S.getProp (vreg, sym, indA)))
      val cKw = S.copySymbolCell (vreg, kFoo, true)
      val () = check ("copy-symbol of keyword is uninterned non-constant with copied value",
        isNone (S.homePkgId cKw) andalso not (S.isConstant cKw) andalso
        not (S.isKeyword cKw) andalso
        (case S.symbolValue (vreg, cKw) of VSym s => S.equal (s, kFoo) | _ => false))

      (* makunbound / fmakunbound *)
      val _ = S.makunbound (vreg, sym)
      val _ = S.fmakunbound (vreg, sym)
      val _ = S.fmakunboundSetf (vreg, sym)
      val () = check ("unbound after makunbound/fmakunbound",
        not (S.boundp (vreg, sym)) andalso not (S.fboundp (vreg, sym)) andalso
        not (S.setfBoundp (vreg, sym)))

      (* makeSymbol, gensym, gentemp *)
      val u1 = S.makeSymbol "TEMP"
      val u2 = S.makeSymbol "TEMP"
      val () = check ("makeSymbol distinct and uninterned",
        not (S.equal (u1, u2)) andalso isNone (S.homePkgId u1) andalso S.name u1 = "TEMP")

      val gs = S.newGensymState ()
      val g0 = S.gensym (gs, S.GensymDefault)
      val g1 = S.gensym (gs, S.GensymPrefix "TMP-")
      val g42 = S.gensym (gs, S.GensymCounter (IntInf.fromInt 42))
      val g2 = S.gensym (gs, S.GensymDefault)
      val () = check ("gensym names and counter progression",
        S.name g0 = "G0" andalso S.name g1 = "TMP-1" andalso
        S.name g42 = "G42" andalso S.name g2 = "G2" andalso
        S.gensymCounter gs = IntInf.fromInt 3 andalso
        isNone (S.homePkgId g0))
      val () = Expect.raises ("gensym negative counter raises Domain",
        fn Domain => true | _ => false,
        fn () => ignore (S.gensym (gs, S.GensymCounter (IntInf.fromInt ~1))))

      val _ = P.intern (reg, "T1", clu)
      val gt1 = P.gentemp (reg, "T", clu)
      val gt2 = P.gentemp (reg, "T", clu)
      val () = check ("gentemp skips existing T1 and interns T2, T3",
        S.name gt1 = "T2" andalso S.name gt2 = "T3" andalso
        S.homePkgId gt1 = SOME (P.packageId clu))

      (* Re-entrant wrapSym calling cellOf on keyword must not recurse infinitely *)
      val recRegRef : test_val S.registry option ref = ref NONE
      val recCalls = ref 0
      val recReg = S.newRegistry {
        unbound = VUnbound,
        nilVal = VNil,
        tVal = VSym S.tSym,
        wrapSym = fn s =>
          let
            val () = recCalls := !recCalls + 1
            val () =
              case !recRegRef of
                SOME r => ignore (S.cellOf (r, s))
              | NONE => ()
          in
            VSym s
          end
      }
      val () = recRegRef := SOME recReg
      val (kRec, _) = P.intern (reg, "REENTRANT-KW", kw)
      val recVal = S.symbolValue (recReg, kRec)
      val () = check ("re-entrant wrapSym calling cellOf terminates and initializes self-value",
        !recCalls = 1 andalso S.boundp (recReg, kRec) andalso
        (case recVal of VSym s => S.equal (s, kRec) | _ => false))
    in
      ()
    end

  (* ---- 2. All 978 CL exports and standard packages ---- *)

  fun testAll978ClExports () =
    let
      val reg = P.newRegistry ()
      val cl = P.clPackage reg
      val clu = P.clUserPackage reg
      val kw = P.keywordPackage reg

      val exts = P.externalSymbols cl
      val pres = P.presentSymbols cl
      val () = check ("allClSymbolNames count = 978", List.length P.allClSymbolNames = 978)
      val () = check ("CL externalSymbols count = 978", List.length exts = 978)
      val () = check ("CL presentSymbols count = 978 and all External",
        List.length pres = 978 andalso List.all (fn (_, st) => st = P.External) pres)
      val () = check ("Every CL name found External in CL and Inherited in CL-USER",
        List.all
          (fn sname =>
            (case P.findSymbol (sname, cl) of
               SOME (s, P.External) => S.name s = sname andalso S.homePkgId s = SOME (P.packageId cl)
             | _ => false) andalso
            (case P.findSymbol (sname, clu) of
               SOME (_, P.Inherited) => true
             | _ => false))
          P.allClSymbolNames)
      val () = check ("25 special operators flagged",
        List.length P.specialOperatorNames = 25 andalso
        List.all
          (fn sname =>
            case P.findSymbol (sname, cl) of
              SOME (s, P.External) => S.isSpecialOp s
            | _ => false)
          P.specialOperatorNames)
      val () = check ("non-special-ops not flagged",
        case (P.findSymbol ("CAR", cl), P.findSymbol ("DEFUN", cl), P.findSymbol ("NIL", cl)) of
          (SOME (s1, _), SOME (s2, _), SOME (s3, _)) =>
            not (S.isSpecialOp s1) andalso not (S.isSpecialOp s2) andalso not (S.isSpecialOp s3)
        | _ => false)
      val () = check ("standard package nicknames and use lists",
        P.packageName cl = SOME "COMMON-LISP" andalso
        P.packageNicknames cl = ["CL"] andalso
        P.packageName clu = SOME "COMMON-LISP-USER" andalso
        P.packageNicknames clu = ["CL-USER"] andalso
        P.packageName kw = SOME "KEYWORD" andalso
        P.packageNicknames kw = [] andalso
        List.exists (fn p => P.packageEqual (p, cl)) (P.packageUseList clu) andalso
        List.exists (fn p => P.packageEqual (p, clu)) (P.packageUsedByList cl) andalso
        Option.isSome (P.findPackage (reg, "CL")) andalso
        Option.isSome (P.findPackage (reg, "CL-USER")) andalso
        Option.isSome (P.findPackage (reg, "KEYWORD")))
    in
      ()
    end

  (* ---- 3. Keyword self-interning & unintern home-package clearing ---- *)

  fun testKeywordAndUnintern () =
    let
      val reg = P.newRegistry ()
      val kw = P.keywordPackage reg
      val p1 = P.makePackage (reg, {name = "K1", nicknames = [], use = []})
      val p2 = P.makePackage (reg, {name = "K2", nicknames = [], use = []})

      val (k, st1) = P.intern (reg, "ALPHA", kw)
      val (k', st2) = P.intern (reg, "ALPHA", kw)
      val () = check ("keyword intern returns External on 2nd call",
        st1 = NONE andalso st2 = SOME P.External andalso S.equal (k, k'))
      val () = check ("keyword accessible as External",
        case P.findSymbol ("ALPHA", kw) of
          SOME (s, P.External) => S.equal (s, k) andalso S.isKeyword s andalso S.isConstant s
        | _ => false)
      val () = Expect.raises ("unexport in KEYWORD raises PackageError",
        isPkgErr, fn () => P.unexport ([k], kw))

      val () = check ("unintern keyword clears homePkg and isKeyword",
        P.unintern (reg, k, kw) andalso
        isNone (S.homePkgId k) andalso
        not (S.isKeyword k) andalso
        isNone (P.findSymbol ("ALPHA", kw)) andalso
        not (P.unintern (reg, k, kw)))

      (* Uninterning imported symbol from non-home package preserves homePkg *)
      val (x, _) = P.intern (reg, "X", p1)
      val () = P.import (reg, [x], p2)
      val () = check ("unintern from p2 leaves homePkg = p1",
        P.unintern (reg, x, p2) andalso
        S.homePkgId x = SOME (P.packageId p1) andalso
        isNone (P.findSymbol ("X", p2)))
      val () = check ("unintern from home p1 clears homePkg",
        P.unintern (reg, x, p1) andalso
        isNone (S.homePkgId x))

      (* Uninterning inherited symbol returns false and leaves source untouched *)
      val (y, _) = P.intern (reg, "Y", p1)
      val () = P.export (reg, [y], p1)
      val () = P.usePackage (reg, [p1], p2)
      val () = check ("unintern inherited returns false",
        not (P.unintern (reg, y, p2)) andalso
        Option.isSome (P.findSymbol ("Y", p2)) andalso
        S.homePkgId y = SOME (P.packageId p1))

      (* Cannot unintern CL:NIL or CL:T from CL *)
      val () = Expect.raises ("unintern CL:NIL from CL fails",
        isPkgErr, fn () => ignore (P.unintern (reg, S.nilSym, P.clPackage reg)))
      val () = Expect.raises ("unintern CL:T from CL fails",
        isPkgErr, fn () => ignore (P.unintern (reg, S.tSym, P.clPackage reg)))
    in
      ()
    end

  (* ---- 4. Name conflicts and restarts (use-package, export, import, unintern) ---- *)

  fun testConflictsAndResolution () =
    let
      val reg = P.newRegistry ()
      val a = P.makePackage (reg, {name = "A", nicknames = [], use = []})
      val b = P.makePackage (reg, {name = "B", nicknames = [], use = []})
      val c = P.makePackage (reg, {name = "C", nicknames = [], use = []})

      val (ax, _) = P.intern (reg, "X", a)
      val (bx, _) = P.intern (reg, "X", b)
      val (cx, _) = P.intern (reg, "X", c)
      val () = P.export (reg, [ax], a)
      val () = P.export (reg, [bx], b)

      (* A) usePackage conflict: strict fails atomically *)
      val () = Expect.raises ("strict usePackage conflict raises PackageError",
        isPkgErr, fn () => P.usePackage (reg, [a, b], c))
      val () = check ("usePackage failure left c.useList and a.usedByList clean",
        List.null (P.packageUseList c) andalso
        List.null (P.packageUsedByList a) andalso
        List.null (P.packageUsedByList b))

      (* Resolve usePackage conflict by keeping existing C::X (shadows both A:X and B:X) *)
      val seenUseConf = ref false
      val () = P.usePackageWith (reg,
        fn conf => (
          seenUseConf := (#kind conf = P.UsePackageConflict andalso #symName conf = "X");
          P.KeepExisting
        ),
        [a, b], c)
      val () = check ("usePackageWith KeepExisting resolved conflict",
        !seenUseConf andalso
        (case P.findSymbol ("X", c) of SOME (s, P.Internal) => S.equal (s, cx) | _ => false) andalso
        List.exists (fn s => S.equal (s, cx)) (P.packageShadowingSymbols c))

      (* B) Unintern conflict: uninterning C::X exposes A:X vs B:X *)
      val () = Expect.raises ("strict unintern of shadowing symbol raises UninternConflict",
        isPkgErr, fn () => ignore (P.unintern (reg, cx, c)))
      val () = check ("C::X still present after aborted unintern",
        case P.findSymbol ("X", c) of SOME (s, P.Internal) => S.equal (s, cx) | _ => false)
      val () = check ("uninternWith resolves by shadowing-importing B:X",
        P.uninternWith (reg,
          fn conf =>
            if #kind conf = P.UninternConflict andalso #symName conf = "X" then
              P.ShadowSymbol bx
            else P.AbortConflict,
          cx, c) andalso
        isNone (S.homePkgId cx) andalso
        (case P.findSymbol ("X", c) of SOME (s, P.Internal) => S.equal (s, bx) | _ => false) andalso
        List.exists (fn s => S.equal (s, bx)) (P.packageShadowingSymbols c))

      (* C) Export conflict in using package *)
      val p1 = P.makePackage (reg, {name = "EXP1", nicknames = [], use = []})
      val p2 = P.makePackage (reg, {name = "EXP2", nicknames = [], use = [p1]})
      val (p1z, _) = P.intern (reg, "Z", p1)
      val (p2z, _) = P.intern (reg, "Z", p2)

      val () = Expect.raises ("strict export conflict in using pkg raises PackageError",
        isPkgErr, fn () => P.export (reg, [p1z], p1))
      val () = check ("p1z remained Internal after aborted export",
        case P.findSymbol ("Z", p1) of SOME (_, P.Internal) => true | _ => false)

      val () = P.exportWith (reg,
        fn conf =>
          if #kind conf = P.ExportConflict andalso #symName conf = "Z" then P.UseIncoming p1z
          else P.AbortConflict,
        [p1z], p1)
      val () = check ("exportWith UseIncoming uninterned p2z and exposed inherited p1z",
        isNone (S.homePkgId p2z) andalso
        (case P.findSymbol ("Z", p1) of SOME (s, P.External) => S.equal (s, p1z) | _ => false) andalso
        (case P.findSymbol ("Z", p2) of SOME (s, P.Inherited) => S.equal (s, p1z) | _ => false))

      (* Export inaccessible symbol: strict fails, ContinueAction imports then exports *)
      val orphan = S.makeSymbol "ORPHAN"
      val () = Expect.raises ("export inaccessible strict fails",
        isPkgErr, fn () => P.export (reg, [orphan], p1))
      val () = P.exportWith (reg,
        fn conf =>
          if #kind conf = P.ExportInaccessible then P.ContinueAction else P.AbortConflict,
        [orphan], p1)
      val () = check ("exportWith ContinueAction imported and exported orphan",
        S.homePkgId orphan = SOME (P.packageId p1) andalso
        (case P.findSymbol ("ORPHAN", p1) of SOME (s, P.External) => S.equal (s, orphan) | _ => false))

      (* D) Import conflict *)
      val impPkg = P.makePackage (reg, {name = "IMP", nicknames = [], use = [p1]})
      val foreign = S.makeSymbol "Z"
      val () = Expect.raises ("strict import against inherited symbol fails",
        isPkgErr, fn () => P.import (reg, [foreign], impPkg))
      val () = P.importWith (reg,
        fn conf =>
          if #kind conf = P.ImportConflict andalso #symName conf = "Z" then P.UseIncoming foreign
          else P.AbortConflict,
        [foreign], impPkg)
      val () = check ("importWith UseIncoming against inherited shadows and sets homePkg",
        S.homePkgId foreign = SOME (P.packageId impPkg) andalso
        (case P.findSymbol ("Z", impPkg) of SOME (s, P.Internal) => S.equal (s, foreign) | _ => false) andalso
        List.exists (fn s => S.equal (s, foreign)) (P.packageShadowingSymbols impPkg))

      (* Duplicate name in same import call *)
      val d1 = S.makeSymbol "DUP"
      val d2 = S.makeSymbol "DUP"
      val () = Expect.raises ("importing two distinct symbols with same name raises ImportConflict",
        isPkgErr, fn () => P.import (reg, [d1, d2], impPkg))
      val () = check ("aborted multi-import is atomic (d1 not left imported)",
        isNone (P.findSymbol ("DUP", impPkg)) andalso isNone (S.homePkgId d1))

      (* Importing and exporting/unexporting an inherited symbol *)
      val inhPkg1 = P.makePackage (reg, {name = "INH1", nicknames = [], use = []})
      val inhPkg2 = P.makePackage (reg, {name = "INH2", nicknames = [], use = [inhPkg1]})
      val (inhSym, _) = P.intern (reg, "INH", inhPkg1)
      val () = P.export (reg, [inhSym], inhPkg1)
      val () = P.unexport ([inhSym], inhPkg2) (* no-op on inherited *)
      val () = check ("unexport on inherited leaves Inherited",
        case P.findSymbol ("INH", inhPkg2) of SOME (_, P.Inherited) => true | _ => false)
      val () = P.export (reg, [inhSym], inhPkg2)
      val () = check ("export inherited makes External while preserving homePkg",
        S.homePkgId inhSym = SOME (P.packageId inhPkg1) andalso
        (case P.findSymbol ("INH", inhPkg2) of SOME (_, P.External) => true | _ => false))
      val () = P.unexport ([inhSym], inhPkg2)
      val () = check ("unexport after export demotes to Internal",
        case P.findSymbol ("INH", inhPkg2) of SOME (_, P.Internal) => true | _ => false)
      val (inhSym2, _) = P.intern (reg, "INH2", inhPkg1)
      val () = P.export (reg, [inhSym2], inhPkg1)
      val () = P.import (reg, [inhSym2], inhPkg2)
      val () = P.unusePackage ([inhPkg1], inhPkg2)
      val () = check ("import of inherited symbol makes it Internal and survives unuse",
        S.homePkgId inhSym2 = SOME (P.packageId inhPkg1) andalso
        (case P.findSymbol ("INH2", inhPkg2) of SOME (s, P.Internal) => S.equal (s, inhSym2) | _ => false))
    in
      ()
    end

  (* ---- 5. Shadow & shadowing-import ---- *)

  fun testShadowAndShadowingImport () =
    let
      val reg = P.newRegistry ()
      val src = P.makePackage (reg, {name = "SRC", nicknames = [], use = []})
      val dst = P.makePackage (reg, {name = "DST", nicknames = [], use = [src]})

      val (sExp, _) = P.intern (reg, "LIST", src)
      val () = P.export (reg, [sExp], src)

      (* shadow existing inherited symbol -> creates new internal shadowing symbol *)
      val () = P.shadow (reg, ["LIST"], dst)
      val dstList =
        case P.findSymbol ("LIST", dst) of
          SOME (s, P.Internal) => s
        | _ => Expect.fail "expected internal shadowed LIST"
      val () = check ("shadow creates new distinct internal symbol",
        not (S.equal (dstList, sExp)) andalso
        S.homePkgId dstList = SOME (P.packageId dst) andalso
        List.exists (fn s => S.equal (s, dstList)) (P.packageShadowingSymbols dst))

      (* shadow on already present symbol reuses it *)
      val (localSym, _) = P.intern (reg, "LOCAL", dst)
      val () = P.shadow (reg, ["LOCAL"], dst)
      val () = check ("shadow on present symbol keeps same symbol",
        (case P.findSymbol ("LOCAL", dst) of SOME (s, P.Internal) => S.equal (s, localSym) | _ => false) andalso
        List.exists (fn s => S.equal (s, localSym)) (P.packageShadowingSymbols dst))

      (* shadowingImport replaces present symbol and uninterns replaced home *)
      val extSym = S.makeSymbol "LOCAL"
      val () = P.shadowingImport (reg, [extSym], dst)
      val () = check ("shadowingImport replaced localSym and cleared its homePkg",
        isNone (S.homePkgId localSym) andalso
        S.homePkgId extSym = SOME (P.packageId dst) andalso
        (case P.findSymbol ("LOCAL", dst) of SOME (s, P.Internal) => S.equal (s, extSym) | _ => false) andalso
        not (List.exists (fn s => S.equal (s, localSym)) (P.packageShadowingSymbols dst)) andalso
        List.exists (fn s => S.equal (s, extSym)) (P.packageShadowingSymbols dst))
    in
      ()
    end

  (* ---- 6. delete-package & rename-package ---- *)

  fun testDeleteAndRenamePackage () =
    let
      val reg = P.newRegistry ()
      val p1 = P.makePackage (reg, {name = "OLD-NAME", nicknames = ["ON1", "ON2"], use = []})
      val p2 = P.makePackage (reg, {name = "USER-P", nicknames = [], use = [p1]})
      val (s1, _) = P.intern (reg, "S1", p1)
      val (s2, _) = P.intern (reg, "S2", p1)
      val () = P.export (reg, [s1], p1)
      val () = P.import (reg, [s1], p2)

      (* renamePackage *)
      val _ = P.renamePackage (reg, p1, "ON1", ["NEW-NICK", "ON1"])
      val () = check ("renamePackage updated name and nicknames",
        P.packageName p1 = SOME "ON1" andalso
        P.packageNicknames p1 = ["NEW-NICK"] andalso
        isNone (P.findPackage (reg, "OLD-NAME")) andalso
        isNone (P.findPackage (reg, "ON2")) andalso
        Option.isSome (P.findPackage (reg, "ON1")) andalso
        Option.isSome (P.findPackage (reg, "NEW-NICK")))
      val () = Expect.raises ("renamePackage onto existing package name fails",
        isPkgErr, fn () => ignore (P.renamePackage (reg, p1, "USER-P", [])))

      (* deletePackage on used package *)
      val () = Expect.raises ("strict deletePackage on used package raises DeleteUsedConflict",
        isPkgErr, fn () => ignore (P.deletePackage (reg, p1)))
      val () = check ("p1 still alive after aborted deletePackage", not (P.isDeleted p1))

      val del1 = P.deletePackageWith (reg,
        fn conf => if #kind conf = P.DeleteUsedConflict then P.ContinueAction else P.AbortConflict,
        p1)
      val del2 = P.deletePackage (reg, p1)
      val () = check ("deletePackageWith ContinueAction succeeds, 2nd returns false",
        del1 andalso not del2 andalso P.isDeleted p1 andalso
        isNone (P.packageName p1) andalso
        List.null (P.packageNicknames p1) andalso
        isNone (P.findPackage (reg, "ON1")) andalso
        isNone (S.homePkgId s1) andalso
        isNone (S.homePkgId s2) andalso
        List.null (P.packageUseList p2) andalso
        (case P.findSymbol ("S1", p2) of SOME (s, P.Internal) => S.equal (s, s1) | _ => false))

      val () = Expect.raises ("intern on deleted package raises PackageError",
        isPkgErr, fn () => ignore (P.intern (reg, "X", p1)))
      val () = Expect.raises ("deletePackage on COMMON-LISP raises PackageError",
        isPkgErr, fn () => ignore (P.deletePackage (reg, P.clPackage reg)))
      val () = Expect.raises ("deletePackage on KEYWORD raises PackageError",
        isPkgErr, fn () => ignore (P.deletePackage (reg, P.keywordPackage reg)))
    in
      ()
    end

  (* ---- 7. DEFPACKAGE ordering, iterators, find-all-symbols, and PLN ---- *)

  fun testDefpackageIteratorsAndPln () =
    let
      val reg = P.newRegistry ()
      val base = P.defpackage (reg, {
        name = "BASE-PKG",
        nicknames = ["BP"],
        documentation = SOME "Base package",
        size = SOME 16,
        shadows = [],
        shadowingImportFrom = [],
        use = SOME [],
        importFrom = [],
        interns = ["HIDDEN"],
        exports = ["CAR", "ALPHA", "SHARED"],
        localNicknames = []
      })
      val mid = P.defpackage (reg, {
        name = "MID-PKG",
        nicknames = [],
        documentation = NONE,
        size = NONE,
        shadows = ["CAR"],
        shadowingImportFrom = [("COMMON-LISP", ["CDR"])],
        use = SOME ["COMMON-LISP", "BASE-PKG"],
        importFrom = [("BASE-PKG", ["HIDDEN"])],
        interns = ["LOCAL-ONLY"],
        exports = ["CAR", "CDR", "EXPORTED-NEW", "SHARED"],
        localNicknames = []
      })

      val () = check ("defpackage documentation and nicknames",
        P.packageDocumentation base = SOME "Base package" andalso
        P.packageNicknames base = ["BP"])
      val () = check ("defpackage :shadow ran before :use (MID:CAR /= CL:CAR)",
        case (P.findSymbol ("CAR", mid), P.findSymbol ("CAR", P.clPackage reg)) of
          (SOME (mc, P.External), SOME (clc, P.External)) =>
            not (S.equal (mc, clc)) andalso
            List.exists (fn s => S.equal (s, mc)) (P.packageShadowingSymbols mid)
        | _ => false)
      val () = check ("defpackage :shadowing-import-from CL:CDR exported",
        case (P.findSymbol ("CDR", mid), P.findSymbol ("CDR", P.clPackage reg)) of
          (SOME (mc, P.External), SOME (clc, P.External)) =>
            S.equal (mc, clc) andalso
            List.exists (fn s => S.equal (s, mc)) (P.packageShadowingSymbols mid)
        | _ => false)
      val () = check ("defpackage :import-from imported BASE-PKG::HIDDEN",
        case (P.findSymbol ("HIDDEN", mid), P.findSymbol ("HIDDEN", base)) of
          (SOME (mh, P.Internal), SOME (bh, P.Internal)) => S.equal (mh, bh)
        | _ => false)
      val () = check ("defpackage :export auto-interned EXPORTED-NEW",
        case P.findSymbol ("EXPORTED-NEW", mid) of
          SOME (_, P.External) => true
        | _ => false)
      val () = check ("findAllSymbols finds BASE-PKG::HIDDEN once across base and mid",
        List.length (P.findAllSymbols (reg, "HIDDEN")) = 1)

      (* DEFPACKAGE conflict rollback on newly created package *)
      val () = Expect.raises ("defpackage missing :import-from symbol rolls back fresh package",
        isPkgErr, fn () =>
          ignore (P.defpackage (reg, {
            name = "FAIL-PKG",
            nicknames = [],
            documentation = NONE,
            size = NONE,
            shadows = [],
            shadowingImportFrom = [],
            use = SOME [],
            importFrom = [("BASE-PKG", ["NONEXISTENT-SYM"])],
            interns = [],
            exports = [],
            localNicknames = []
          })))
      val () = check ("FAIL-PKG rolled back cleanly",
        isNone (P.findPackage (reg, "FAIL-PKG")))

      (* with-package-iterator *)
      val iter = P.packageIterator ([mid], [P.IterExternal, P.IterInternal, P.IterInherited])
      fun drain (acc, f) =
        case f () of
          NONE => List.rev acc
        | SOME x => drain (x :: acc, f)
      val items = drain ([], iter)
      val countCar =
        List.length (List.filter (fn (s, _, _) => S.name s = "CAR") items)
      val countCons =
        List.length (List.filter (fn (s, st, _) => S.name s = "CONS" andalso st = P.Inherited) items)
      val () = check ("iterator yields shadowed CAR once and inherited CONS once",
        countCar = 1 andalso countCons = 1)

      (* PLN gating: disabled by default in strict ANSI mode *)
      val () = check ("PLN disabled by default", not (P.plnEnabled reg))
      val () = Expect.raises ("addPackageLocalNickname rejected in strict mode",
        isPkgErr, fn () => P.addPackageLocalNickname (reg, "B", base, mid))
      val () = Expect.raises ("defpackage :localNicknames rejected in strict mode",
        isPkgErr, fn () =>
          ignore (P.defpackage (reg, {
            name = "PLN-TEST",
            nicknames = [],
            documentation = NONE,
            size = NONE,
            shadows = [],
            shadowingImportFrom = [],
            use = SOME [],
            importFrom = [],
            interns = [],
            exports = [],
            localNicknames = [("B", "BASE-PKG")]
          })))

      (* PLN enabled *)
      val () = P.setPlnEnabled (reg, true)
      val () = P.addPackageLocalNickname (reg, "B", base, mid)
      val () = check ("findPackageIn resolves PLN when enabled",
        case P.findPackageIn (reg, mid, "B") of
          SOME p => P.packageEqual (p, base)
        | NONE => false)
      val () = check ("findPackageIn falls back to global name",
        case P.findPackageIn (reg, mid, "CL") of
          SOME p => P.packageEqual (p, P.clPackage reg)
        | NONE => false)
      val () = check ("packageLocalNicknames and packageLocallyNicknamedByList",
        List.length (P.packageLocalNicknames (reg, mid)) = 1 andalso
        List.exists (fn p => P.packageEqual (p, mid)) (P.packageLocallyNicknamedByList (reg, base)))
      val () = Expect.raises ("reserved PLN name CL rejected",
        isPkgErr, fn () => P.addPackageLocalNickname (reg, "CL", base, mid))
      val () = check ("removePackageLocalNickname removes B",
        P.removePackageLocalNickname (reg, "B", mid) andalso
        not (P.removePackageLocalNickname (reg, "B", mid)) andalso
        isNone (P.findPackageIn (reg, mid, "B")))
    in
      ()
    end

  val tests =
    Test.describe "cl/unit/pkg"
      [Test.it "nil-duality-and-lisp2-slots" testNilDualityAndSlots,
       Test.it "all-978-cl-exports" testAll978ClExports,
       Test.it "keyword-and-unintern" testKeywordAndUnintern,
       Test.it "conflicts-and-resolution" testConflictsAndResolution,
       Test.it "shadow-and-shadowing-import" testShadowAndShadowingImport,
       Test.it "delete-and-rename-package" testDeleteAndRenamePackage,
       Test.it "defpackage-iterators-and-pln" testDefpackageIteratorsAndPln]
end

structure ClPkgMain = Main (struct val name = "cl/unit/pkg" val tests = ClPkgTest.tests end)
val () = ClPkgMain.main ()
