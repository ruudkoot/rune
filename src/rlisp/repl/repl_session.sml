(* Live interactive ANSI Common Lisp REPL session state
   (docs/plans/language/lisp.md, D13, D15, M29, and M30).

   Owns the live `ClInterp.vm`, synchronized `ClReader.config` and
   `ClExpand.env`, `ClPackage.registry`, loaded ANSI stdlib and enabled
   `--ext=` modules, all 10 standard CL REPL history variables (`-`, `+`,
   `++`, `+++`, `*`, `**`, `***`, `/`, `//`, `///`), lexical stamp-to-name
   tables for frame inspection and eval-in-frame, and debugger callback
   slots. *)
structure ReplSession =
struct
  structure O = ClOptions
  structure U = ClUnits
  structure Lib = ClLibrary
  structure S = ClSource
  structure P = ClPackage
  structure R = ClReader
  structure Ex = ClExpand
  structure EL = ClExpandLint
  structure C = ClCore
  structure CL = ClCoreLint
  structure I = ClInterp

  exception ReplError of string

  type session = {
    opts : O.options ref,
    progName : string,
    shareDir : string,
    readerCfg : R.config,
    pkgReg : P.registry,
    expEnv : Ex.env ref,
    vm : I.vm,
    loadedFiles : string list ref,
    userBoundNames : string list ref,
    stampNames : string IntMap.map ref,
    breakLevel : int ref,
    debugOnCondition : bool ref,
    debuggerCb : (I.value * I.value list -> I.value option) ref,
    breakCb : (string -> unit) ref,
    quiet : bool ref,
    basic : bool ref
  }

  fun clSym (name : string) : C.sym_ref =
    {pkg = SOME "COMMON-LISP", name = name}

  fun currentOpts (sess : session) : O.options = !(#opts sess)
  fun libraryConfig (sess : session) : Lib.config = O.libraryConfig (!(#opts sess))
  fun currentVm (sess : session) : I.vm = #vm sess
  fun readerConfig (sess : session) : R.config = #readerCfg sess
  fun pkgRegistry (sess : session) : P.registry = #pkgReg sess

  fun currentPackage (sess : session) : P.package =
    !(#package (#readerCfg sess))

  fun packagePromptName (sess : session) : string =
    let
      val pkg = currentPackage sess
      val nms =
        (case P.packageName pkg of SOME nm => [nm] | NONE => [])
        @ P.packageNicknames pkg
      fun pickBest ([], best) = best
        | pickBest (x :: xs, "") = pickBest (xs, x)
        | pickBest (x :: xs, best) =
            if String.size x < String.size best then pickBest (xs, x)
            else pickBest (xs, best)
    in
      case pickBest (nms, "") of
        "" => "CL-USER"
      | s => s
    end

  fun setPackage (sess : session, rawName : string) : bool =
    let
      val reg = #pkgReg sess
      val cur = currentPackage sess
      val upName = String.map Char.toUpper rawName
      val found =
        case P.findPackageIn (reg, cur, rawName) of
          SOME p => SOME p
        | NONE => P.findPackageIn (reg, cur, upName)
    in
      case found of
        NONE => false
      | SOME pkg =>
          (#package (#readerCfg sess) := pkg;
           #expEnv sess := Ex.setCurrentPackage (!(#expEnv sess), pkg);
           true)
    end

  fun syncReaderAndExpander (sess : session) : unit =
    let val pkg = !(#package (#readerCfg sess)) in
      #expEnv sess := Ex.setCurrentPackage (!(#expEnv sess), pkg)
    end

  fun addBoundName (sess : session, nm : string) : unit =
    if nm = "" orelse List.exists (fn x => x = nm) (!(#userBoundNames sess)) then ()
    else #userBoundNames sess := nm :: !(#userBoundNames sess)

  fun stampName (sess : session, stamp : int) : string option =
    IntMap.find (!(#stampNames sess), stamp)

  (* Negative decreasing IDs avoid colliding with positive ClInterp.allocUid () IDs (B11). *)
  val nextReplConsId : int ref = ref ~1
  fun allocReplConsId () : int =
    let val k = !nextReplConsId in
      nextReplConsId := k - 1;
      k
    end

  fun listToInterpVal (xs : I.value list) : I.value =
    let
      fun go [] = I.VNil
        | go (v :: rest) =
            I.VCons {id = allocReplConsId (), car = ref v, cdr = ref (go rest), host = ref NONE}
    in
      go xs
    end

  fun interpListToSml (v : I.value) : I.value list =
    case v of
      I.VNil => []
    | I.VCons {car, cdr, ...} => !car :: interpListToSml (!cdr)
    | _ => []

  fun spannedToConstDatum (reg : P.registry, sp0 : R.spanned) : C.const_datum option =
    let
      fun pkgNameOfSym s =
        case ClSym.homePkgId s of
          NONE => NONE
        | SOME pid =>
            if pid = ClSym.clPkgId then SOME "COMMON-LISP"
            else if pid = ClSym.clUserPkgId then SOME "COMMON-LISP-USER"
            else if pid = ClSym.keywordPkgId then SOME "KEYWORD"
            else
              case List.find (fn p => P.packageId p = pid) (P.listAllPackages reg) of
                SOME p => P.packageName p
              | NONE => NONE
      fun symRef s =
        if ClSym.isNil s then clSym "NIL"
        else if ClSym.isT s then clSym "T"
        else {pkg = pkgNameOfSym s, name = ClSym.name s}
      fun numLitToConst n =
        case n of
          R.NumInt z => C.CFix z
        | R.NumRat (a, b) => C.CRat (a, b)
        | R.NumSFloat r => C.CSFloat r
        | R.NumDFloat r => C.CDFloat r
        | R.NumComp (re, im) => C.CComp (numLitToConst re, numLitToConst im)
      fun go (sp : R.spanned) : C.const_datum option =
        case R.nodeOf sp of
          R.SAtom R.ANil => SOME C.CNil
        | R.SAtom R.AT => SOME C.CT
        | R.SAtom (R.ASym s) => SOME (C.CSym (symRef s))
        | R.SAtom (R.AChar cp) => SOME (C.CChar cp)
        | R.SAtom (R.ANum nl) => SOME (numLitToConst nl)
        | R.SStr s => SOME (C.CStr s)
        | R.SPath s => SOME (C.CPath s)
        | R.SCons (a, d) =>
            (case (go a, go d) of
               (SOME ca, SOME cd) => SOME (C.CCons (ca, cd))
             | _ => NONE)
        | R.SVec v =>
            let
              val xs = Vector.foldr (fn (e, acc) =>
                case (go e, acc) of
                  (SOME ce, SOME rest) => SOME (ce :: rest)
                | _ => NONE) (SOME []) v
            in
              Option.map (C.CVec o Vector.fromList) xs
            end
        | R.SBitVec bv => SOME (C.CBitVec bv)
        | R.SLabelDef (_, b) => go b
        | _ => NONE
    in
      go sp0
    end

  fun spannedToValue (sess : session, sp : R.spanned) : I.value =
    case spannedToConstDatum (#pkgReg sess, sp) of
      SOME cd => I.constToValue (#vm sess, cd)
    | NONE => I.VNil

  val replVarNames : string list = [
    "-", "+", "++", "+++", "*", "**", "***", "/", "//", "///"
  ]

  fun initReplVars (sess : session) : unit =
    let
      val reg = #pkgReg sess
      val clPkg = P.clPackage reg
      val vm = #vm sess
    in
      List.app (fn nm =>
        let val (sym, _) = P.intern (reg, nm, clPkg) in
          ClSym.setSpecial (sym, true);
          I.setSpecial (vm, clSym nm, I.VNil)
        end) replVarNames
    end

  fun getReplVar (sess : session, nm : string) : I.value =
    Option.getOpt (I.getSpecial (#vm sess, clSym nm), I.VNil)

  fun setReplVar (sess : session, nm : string, v : I.value) : unit =
    I.setSpecial (#vm sess, clSym nm, v)

  fun beginEvalForm (sess : session, formVal : I.value) : unit =
    setReplVar (sess, "-", formVal)

  fun finishEvalForm (sess : session, formVal : I.value, vs : I.value list) : unit =
    let
      val prevPlus = getReplVar (sess, "+")
      val prevPlus2 = getReplVar (sess, "++")
      val prevStar = getReplVar (sess, "*")
      val prevStar2 = getReplVar (sess, "**")
      val prevSlash = getReplVar (sess, "/")
      val prevSlash2 = getReplVar (sess, "//")
      val primary = case vs of v :: _ => v | [] => I.VNil
    in
      setReplVar (sess, "+++", prevPlus2);
      setReplVar (sess, "++", prevPlus);
      setReplVar (sess, "+", formVal);
      setReplVar (sess, "///", prevSlash2);
      setReplVar (sess, "//", prevSlash);
      setReplVar (sess, "/", listToInterpVal vs);
      setReplVar (sess, "***", prevStar2);
      setReplVar (sess, "**", prevStar);
      setReplVar (sess, "*", primary)
    end

  (* ---- Lexical stamp name recording for frame locals ---- *)

  fun recordProgramStampNames (sess : session, forms : R.spanned list, prog : C.program) : unit =
    let
      fun spKey (sp : C.span) : string =
        #file sp ^ ":" ^ Int.toString (#line sp) ^ ":" ^ Int.toString (#col sp)

      fun spannedKey (spn : R.spanned) : string =
        let val sp = R.spanOf spn in
          #file sp ^ ":" ^ Int.toString (#line sp) ^ ":" ^ Int.toString (#col sp)
        end

      fun symNameOfNode (spn : R.spanned) : string option =
        case R.nodeOf spn of
          R.SAtom (R.ASym s) => SOME (ClSym.name s)
        | R.SAtom R.ANil => SOME "NIL"
        | R.SAtom R.AT => SOME "T"
        | _ => NONE

      fun listElems (spn : R.spanned) : R.spanned list =
        case R.nodeOf spn of
          R.SCons (a, d) => a :: listElems d
        | _ => []

      fun lambdaListNames (llSp : R.spanned) : string list =
        let
          val elems = listElems llSp
          fun isMarker nm =
            nm = "&OPTIONAL" orelse nm = "&REST" orelse nm = "&BODY"
            orelse nm = "&KEY" orelse nm = "&ALLOW-OTHER-KEYS" orelse nm = "&AUX"
          fun extract ([], _, acc) = List.rev acc
            | extract (el :: rest, mode, acc) =
                case symNameOfNode el of
                  SOME nm =>
                    if isMarker nm then extract (rest, nm, acc)
                    else extract (rest, mode, nm :: acc)
                | NONE =>
                    (case listElems el of
                       [] => extract (rest, mode, acc)
                     | p :: ps =>
                         let
                           val vNmOpt =
                             case mode of
                               "&KEY" =>
                                 (case R.nodeOf p of
                                    R.SCons (kwPart, vPart) =>
                                      (case listElems vPart of
                                         v :: _ => symNameOfNode v
                                       | [] => symNameOfNode kwPart)
                                  | _ => symNameOfNode p)
                             | _ => symNameOfNode p
                           val spNmOpt =
                             case ps of
                               _ :: spNode :: _ => symNameOfNode spNode
                             | _ => NONE
                           val acc1 =
                             case vNmOpt of SOME nm => nm :: acc | NONE => acc
                           val acc2 =
                             case spNmOpt of SOME sp => sp :: acc1 | NONE => acc1
                         in
                           extract (rest, mode, acc2)
                         end)
        in
          extract (elems, "", [])
        end

      fun letBindingsNames (bindsSp : R.spanned) : string list =
        List.mapPartial (fn b =>
          case symNameOfNode b of
            SOME nm => SOME nm
          | NONE =>
              case listElems b of
                v :: _ => symNameOfNode v
              | [] => NONE) (listElems bindsSp)

      val lamMap : string list StringMap.map ref = ref StringMap.empty
      val letQueue : string list list ref = ref []

      fun addLam (k : string, nms : string list) =
        lamMap := StringMap.insert (!lamMap, k, nms)

      fun walkSpanned (spn : R.spanned) : unit =
        case R.nodeOf spn of
          R.SCons (opNode, argsNode) =>
            let
              val () =
                case symNameOfNode opNode of
                  SOME "LAMBDA" =>
                    (case listElems argsNode of
                       ll :: _ => addLam (spannedKey spn, lambdaListNames ll)
                     | [] => ())
                | SOME "DEFUN" =>
                    (case listElems argsNode of
                       fnSym :: ll :: _ =>
                         (case symNameOfNode fnSym of
                            SOME fnm => addBoundName (sess, fnm)
                          | NONE => ();
                          addLam (spannedKey spn, lambdaListNames ll))
                     | _ => ())
                | SOME "DEFMACRO" =>
                    (case listElems argsNode of
                       mSym :: _ =>
                         (case symNameOfNode mSym of
                            SOME nm => addBoundName (sess, nm)
                          | NONE => ())
                     | [] => ())
                | SOME "DEFVAR" =>
                    (case listElems argsNode of
                       vSym :: _ =>
                         (case symNameOfNode vSym of
                            SOME nm => addBoundName (sess, nm)
                          | NONE => ())
                     | [] => ())
                | SOME "DEFPARAMETER" =>
                    (case listElems argsNode of
                       vSym :: _ =>
                         (case symNameOfNode vSym of
                            SOME nm => addBoundName (sess, nm)
                          | NONE => ())
                     | [] => ())
                | SOME "DEFCONSTANT" =>
                    (case listElems argsNode of
                       vSym :: _ =>
                         (case symNameOfNode vSym of
                            SOME nm => addBoundName (sess, nm)
                          | NONE => ())
                     | [] => ())
                | SOME "LET" =>
                    (case listElems argsNode of
                       binds :: _ => letQueue := !letQueue @ [letBindingsNames binds]
                     | [] => ())
                | SOME "LET*" =>
                    (case listElems argsNode of
                       binds :: _ =>
                         List.app (fn nm => letQueue := !letQueue @ [[nm]]) (letBindingsNames binds)
                     | [] => ())
                | SOME "FLET" =>
                    (case listElems argsNode of
                       fdefs :: _ =>
                         List.app (fn fd =>
                           case listElems fd of
                             _ :: ll :: _ => addLam (spannedKey fd, lambdaListNames ll)
                           | _ => ()) (listElems fdefs)
                     | [] => ())
                | SOME "LABELS" =>
                    (case listElems argsNode of
                       fdefs :: _ =>
                         List.app (fn fd =>
                           case listElems fd of
                             _ :: ll :: _ => addLam (spannedKey fd, lambdaListNames ll)
                           | _ => ()) (listElems fdefs)
                     | [] => ())
                | _ => ()
            in
              walkSpanned opNode;
              List.app walkSpanned (listElems argsNode)
            end
        | R.SVec v => Vector.app walkSpanned v
        | _ => ()

      val () = List.app walkSpanned forms

      fun bindPair (stamp : int, nm : string) =
        #stampNames sess := IntMap.insert (!(#stampNames sess), stamp, nm)

      fun specStamps (spec : C.lambda_spec) : int list =
        #req spec
        @ List.concat (List.map (fn oP =>
            case #suppliedP oP of SOME sp => [#var oP, sp] | NONE => [#var oP]) (#opt spec))
        @ (case #rest spec of SOME r => [r] | NONE => [])
        @ List.concat (List.map (fn kP =>
            case #suppliedP kP of SOME sp => [#var kP, sp] | NONE => [#var kP]) (#key spec))
        @ List.map #var (#aux spec)

      fun consumeLetNames (binds : (int * C.cl_exp) list) : unit =
        let val n = List.length binds in
          if n = 0 then ()
          else
            case !letQueue of
              [] => ()
            | ns :: rest =>
                if List.length ns = n then
                  (letQueue := rest;
                   ListPair.app (fn ((st, _), nm) => bindPair (st, nm)) (binds, ns))
                else ()
        end

      fun walkCore (exp : C.cl_exp) : unit =
        case exp of
          C.Lam {spec, body, span, ...} =>
            (case StringMap.find (!lamMap, spKey span) of
               SOME nms =>
                 let val sts = specStamps spec in
                   if List.length sts = List.length nms then
                     ListPair.app bindPair (sts, nms)
                   else ()
                 end
             | NONE => ();
             walkCore body)
        | C.Labels (defs, body) =>
            (List.app (fn (_, {spec, body = lBody, span, ...}) =>
               (case StringMap.find (!lamMap, spKey span) of
                  SOME nms =>
                    let val sts = specStamps spec in
                      if List.length sts = List.length nms then
                        ListPair.app bindPair (sts, nms)
                      else ()
                    end
                | NONE => ();
                walkCore lBody)) defs;
             walkCore body)
        | C.Let (bs, body) =>
            (consumeLetNames bs;
             List.app (fn (_, rhs) => walkCore rhs) bs;
             walkCore body)
        | C.LexSet (_, rhs) => walkCore rhs
        | C.SpecSet (_, rhs) => walkCore rhs
        | C.SpecBind (bs, body) =>
            (List.app (fn (_, rhs) => walkCore rhs) bs;
             walkCore body)
        | C.Progv (a, b, c) => (walkCore a; walkCore b; walkCore c)
        | C.App (f, args, _) => (walkCore f; List.app walkCore args)
        | C.MVCall (f, args, _) => (walkCore f; List.app walkCore args)
        | C.MVProg1 (a, bs) => (walkCore a; List.app walkCore bs)
        | C.Values es => List.app walkCore es
        | C.If (c, t, e) => (walkCore c; walkCore t; walkCore e)
        | C.Progn es => List.app walkCore es
        | C.Block {body, ...} => walkCore body
        | C.ReturnFrom {value, ...} => walkCore value
        | C.Tagbody {entry, segments, ...} =>
            (walkCore entry; List.app (fn (_, _, e) => walkCore e) segments)
        | C.Catch (a, b, _) => (walkCore a; walkCore b)
        | C.Throw (a, b, _) => (walkCore a; walkCore b)
        | C.UnwindProtect (a, b, _) => (walkCore a; walkCore b)
        | C.LoadTimeValue {form, ...} => walkCore form
        | C.PrimOp (_, args, _) => List.app walkCore args
        | _ => ()
    in
      walkCore (#init prog)
    end

  (* ---- Evaluation & file loading ---- *)

  fun evalSpannedForm (sess : session, form : R.spanned) : I.outcome =
    let
      val () = syncReaderAndExpander sess
      val res = Ex.expandTopLevel (!(#expEnv sess), Ex.CompileFileNCT, [form])
      val () =
        if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, res)
        else ()
      val prog = #program res
      val () = recordProgramStampNames (sess, [form], prog)
      val () = #expEnv sess := #env res
      val () = #package (#readerCfg sess) := Ex.currentPackage (!(#expEnv sess))
    in
      I.loadProgram (#vm sess, prog)
    end

  fun evalReplText (sess : session, file : string, text : string) : (I.value list * I.outcome) =
    let
      val strm = R.openString (#readerCfg sess, file, text)
      fun loop (lastVals : I.value list) : I.value list * I.outcome =
        case R.read strm of
          NONE => (lastVals, I.Done lastVals)
        | SOME form =>
            let
              val formVal = spannedToValue (sess, form)
              val () = beginEvalForm (sess, formVal)
            in
              case evalSpannedForm (sess, form) of
                I.Done vs =>
                  (finishEvalForm (sess, formVal, vs);
                   loop vs)
              | other => (lastVals, other)
            end
    in
      loop []
    end

  fun evalText (sess : session, file : string, text : string) : I.outcome =
    let
      val strm = R.openString (#readerCfg sess, file, text)
      fun loop (lastVals : I.value list) : I.outcome =
        case R.read strm of
          NONE => I.Done lastVals
        | SOME form =>
            case evalSpannedForm (sess, form) of
              I.Done vs => loop vs
            | other => other
    in
      loop []
    end

  fun loadFile (sess : session, path : string) : I.outcome =
    let
      val text = U.readFile path
      val out = evalText (sess, path, text)
      val () =
        if List.exists (fn p => p = path) (!(#loadedFiles sess)) then ()
        else #loadedFiles sess := path :: !(#loadedFiles sess)
    in
      out
    end

  fun rewriteFrameLocals (expEnv : Ex.env, localByName : int StringMap.map, exp0 : C.cl_exp) : C.cl_exp =
    let
      val reg = Ex.pkgRegistry expEnv
      val curPkg = Ex.currentPackage expEnv
      fun isSpecialSymRef ({pkg, name} : C.sym_ref) : bool =
        let
          val pkgOpt =
            case pkg of
              SOME pn => P.findPackage (reg, pn)
            | NONE => SOME curPkg
        in
          case pkgOpt of
            SOME p =>
              (case P.findSymbol (name, p) of
                 SOME (sym, _) => Ex.isSpecialVar (expEnv, sym)
               | NONE => false)
          | NONE => false
        end
      fun rw (e : C.cl_exp) : C.cl_exp =
        case e of
          C.SpecRef sr =>
            if isSpecialSymRef sr then e
            else
              (case StringMap.find (localByName, #name sr) of
                 SOME st => C.LexRef st
               | NONE => e)
        | C.SpecSet (sr, rhs) =>
            let val rhs' = rw rhs in
              if isSpecialSymRef sr then C.SpecSet (sr, rhs')
              else
                case StringMap.find (localByName, #name sr) of
                  SOME st => C.LexSet (st, rhs')
                | NONE => C.SpecSet (sr, rhs')
            end
        | _ => C.mapChildren rw e
    in
      rw exp0
    end

  fun evalInFrame (sess : session, frameOpt : I.frame_info option, text : string) : I.outcome =
    case frameOpt of
      NONE => evalText (sess, "<debug>", text)
    | SOME frame =>
        let
          val forms = R.readAll (#readerCfg sess, "<debug>", text)
          val locals = I.frameLocals frame
          val localByName =
            List.foldl (fn ((st, _), m) =>
              case stampName (sess, st) of
                SOME nm => StringMap.insert (m, String.map Char.toUpper nm, st)
              | NONE => m) StringMap.empty locals
          fun runList ([], lastVals) = I.Done lastVals
            | runList (f :: rest, _) =
                let
                  val () = syncReaderAndExpander sess
                  val (coreExp, nextEnv) = Ex.expandOne (!(#expEnv sess), f)
                  val () = #expEnv sess := nextEnv
                  val rewritten = rewriteFrameLocals (nextEnv, localByName, coreExp)
                in
                  case I.evalInFrame (#vm sess, frame, rewritten) of
                    I.Done vs => runList (rest, vs)
                  | other => other
                end
        in
          if null forms then I.Done []
          else runList (forms, [])
        end

  (* ---- Session creation & ANSI stdlib bootstrap ---- *)

  fun create (opts : O.options, progName : string) : session =
    let
      val shareDir = U.findShareDir (opts, progName)
      val rCfg = U.makeReaderConfig opts
      val pkgReg = #pkgReg rCfg
      val env0 = Ex.initialEnvWithReader rCfg
      val expEnvRef = ref env0
      val vmRef : I.vm option ref = ref NONE
      val debuggerCb : (I.value * I.value list -> I.value option) ref = ref (fn _ => NONE)
      val breakCb : (string -> unit) ref = ref (fn _ => ())

      val basePrims = U.makeExtraPrimsWithEval (vmRef, expEnvRef)
      val replPrims : (string * (I.value list -> I.prim_result)) list = [
        ("break", fn args =>
           let
             val msg =
               case args of
                 [] => "Break"
               | v :: _ => U.formatInterpPrinc v
           in
             (!breakCb) msg;
             I.PrimMV [I.VNil]
           end),
        ("$repl-debugger", fn [condVal, restartsListVal] =>
           (case (!debuggerCb) (condVal, interpListToSml restartsListVal) of
              SOME rVal => I.PrimMV [rVal]
            | NONE => I.PrimMV [I.VNil])
         | _ => I.PrimMV [I.VNil])
      ]

      val initProg : C.program = {
        package = SOME "COMMON-LISP-USER",
        decls = [],
        init = C.Progn []
      }
      val cfg : I.config = {
        steps = #steps opts,
        debug = I.defaultDebugHooks,
        extraPrims = basePrims @ replPrims,
        applyOpaque = NONE
      }
      val vm = I.create (initProg, cfg)
      val () = vmRef := SOME vm

      val evalFn = C.FunSym (clSym "EVAL")
      val () =
        case I.getFun (vm, evalFn) of
          SOME _ => ()
        | NONE => I.setFun (vm, evalFn, I.VFun (I.FPrim "eval"))
      val () = I.setFun (vm, C.FunSym (clSym "%REPL-DEBUGGER"), I.VFun (I.FPrim "$repl-debugger"))

      val sess : session = {
        opts = ref opts,
        progName = progName,
        shareDir = shareDir,
        readerCfg = rCfg,
        pkgReg = pkgReg,
        expEnv = expEnvRef,
        vm = vm,
        loadedFiles = ref [],
        userBoundNames = ref [],
        stampNames = ref IntMap.empty,
        breakLevel = ref 0,
        debugOnCondition = ref true,
        debuggerCb = debuggerCb,
        breakCb = breakCb,
        quiet = ref (#quiet opts),
        basic = ref (#basic opts)
      }

      val bootChunks = U.readManifestChunks (opts, progName)
      val () =
        List.app (fn {file, text} =>
          let
            val res = Ex.expandStdlibSource (!expEnvRef, file, text)
            val prog = #program res
          in
            recordProgramStampNames (sess, [], prog);
            case I.loadProgram (vm, prog) of
              I.Done _ =>
                (expEnvRef := #env res;
                 #package rCfg := Ex.currentPackage (!expEnvRef))
            | I.Uncaught cond =>
                raise ReplError ("uncaught condition loading " ^ file ^ ": "
                                 ^ U.formatInterpSimple cond)
            | I.StepLimit =>
                raise ReplError ("step limit exceeded loading " ^ file)
          end) bootChunks

      val () = initReplVars sess
      val _ = setPackage (sess, "COMMON-LISP-USER")
      val () = syncReaderAndExpander sess
    in
      sess
    end
end
