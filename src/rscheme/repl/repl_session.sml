(* Live interactive Scheme REPL session state
   (docs/plans/language/scheme.md, D13, D14, M26).

   Owns the live `ScmInterp.vm`, persistent `ScmExpand.env` and top-level global
   slots shared with `interaction-environment`, loaded library registry,
   `$1`/`$2`/.. result history, dynamic `--language` / `--ext` / `--phasing`
   switching, cross-prompt `call/cc` unwinding, and M27 debugger state hooks. *)
structure ReplSession =
struct
  structure O = ScmOptions
  structure U = ScmUnits
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure L = ScmLexer
  structure R = ScmReader
  structure P = ScmPrint
  structure Sc = ScmScopes
  structure Stx = ScmSyntaxObj
  structure Ex = ScmExpand
  structure EL = ScmExpandLint
  structure Lib = ScmLibrary
  structure R6 = ScmR6rsLib
  structure C = ScmCore
  structure CL = ScmCoreLint
  structure CT = ScmCoreText
  structure I = ScmInterp

  exception ReplError of string
  exception CrossPromptUnwind of I.outcome

  val replDynLib : C.lib_ref = U.interpEvalDynLib

  type session = {
    opts : O.options ref,
    progName : string,
    shareDir : string,
    expEnv : Ex.env ref,
    vm : I.vm,
    hooks : I.runtime_hooks,
    interpSess : U.interp_session ref,
    topSlots : int StringMap.map ref,
    nextSlot : int ref,
    activePromptId : int ref,
    outerKStack : (I.value -> I.outcome) list ref,
    loadedLibs : Lib.compiled_unit StringMap.map ref,
    inlineLibs : Lib.library_def list ref,
    loadedFiles : string list ref,
    userBoundNames : string list ref,
    resultHistory : (int * I.value) list ref,
    nextResultId : int ref,
    (* M27 interactive Scheme debugger state *)
    tracedProcs : string list ref,
    breakProcs : string list ref,
    debugActive : bool ref,
    breakLevel : int ref,
    debugOnException : bool ref,
    stampNames : string IntMap.map ref,
    quiet : bool ref,
    basic : bool ref
  }

  fun currentOpts (sess : session) : O.options = !(#opts sess)
  fun dialectConfig (sess : session) : D.config = O.dialectConfig (!(#opts sess))
  fun currentStd (sess : session) : D.std = #std (!(#opts sess))
  fun currentVm (sess : session) : I.vm = #vm sess

  fun addBoundName (sess : session, nm : string) : unit =
    if nm = "" orelse List.exists (fn x => x = nm) (!(#userBoundNames sess)) then ()
    else #userBoundNames sess := nm :: !(#userBoundNames sess)

  fun makeLibOpts (sess : session) : Lib.options =
    U.makeLibraryOptions (!(#opts sess), #progName sess)

  fun allocTopSlot (sess : session, nm : string, scs : Sc.t) : int =
    let val key = nm ^ "\000" ^ Sc.encode scs in
      case StringMap.find (!(#topSlots sess), key) of
        SOME s => s
      | NONE =>
          let val s = !(#nextSlot sess) in
            #nextSlot sess := s + 1;
            #topSlots sess := StringMap.insert (!(#topSlots sess), key, s);
            s
          end
    end

  fun bindTopValue (sess : session, nm : string, v : I.value) : unit =
    let
      val scs = Sc.empty
      val slot = allocTopSlot (sess, nm, scs)
    in
      #expEnv sess := Ex.bindGlobal (!(#expEnv sess), nm, 0, scs, replDynLib, slot);
      I.setGlobal (#vm sess, replDynLib, slot, v);
      addBoundName (sess, nm)
    end

  fun recordResult (sess : session, v : I.value) : int =
    let
      val id = !(#nextResultId sess)
      val () = #nextResultId sess := id + 1
      val name = "$" ^ Int.toString id
    in
      #resultHistory sess := (id, v) :: !(#resultHistory sess);
      bindTopValue (sess, name, v);
      id
    end

  fun rebindResults (sess : session) : unit =
    List.app (fn (id, v) =>
      bindTopValue (sess, "$" ^ Int.toString id, v)) (List.rev (!(#resultHistory sess)))

  fun installProgGlobals (sess : session, prog : C.program) : unit =
    U.installBootGlobalsInSession (!(#interpSess sess), prog)

  fun runCompiledUnit (sess : session, u : Lib.compiled_unit) : unit =
    let
      val key = Lib.libNameKey (#name (#iface u))
    in
      if StringMap.member (!(#loadedLibs sess), key) then ()
      else
        let
          val conv = ScmAssignConv.convertProgram (ScmLetrec.fixProgram (#program u))
          val () = installProgGlobals (sess, conv)
        in
          case I.loadProgram (#vm sess, conv) of
            I.Done _ =>
              #loadedLibs sess := StringMap.insert (!(#loadedLibs sess), key, u)
          | I.Uncaught ex =>
              raise ReplError ("uncaught exception while loading library "
                               ^ Lib.libNameToString (#name (#iface u)) ^ ": "
                               ^ U.formatInterpValue (currentStd sess, P.Write, ex))
          | I.StepLimit =>
              raise ReplError ("step limit exceeded while loading library "
                               ^ Lib.libNameToString (#name (#iface u)))
        end
    end

  fun importSets (sess : session, impSets : Lib.import_set list) : unit =
    if null impSets then ()
    else
      let
        val cfg = dialectConfig sess
        val libOpts = makeLibOpts sess
        val units = Lib.compileLibraryGraph (libOpts, !(#inlineLibs sess), impSets)
        val () = List.app (fn u => runCompiledUnit (sess, u)) units

        val builtinList = #builtinLibs libOpts
        fun findIface (depName : Lib.lib_name) : Lib.lib_iface option =
          let val k = Lib.libNameKey depName in
            case StringMap.find (!(#loadedLibs sess), k) of
              SOME u => SOME (#iface u)
            | NONE =>
                case List.find (fn (u : Lib.compiled_unit) => Lib.libNameEq (#name (#iface u), depName)) units of
                  SOME u => SOME (#iface u)
                | NONE =>
                    case List.find (fn (b : Lib.builtin_lib) => Lib.libNameEq (#name b, depName)) builtinList of
                      SOME b =>
                        SOME {
                          name = #name b,
                          version = #version b,
                          std = #std cfg,
                          phasing = #phasing cfg,
                          deps = [],
                          exports = #exports b,
                          hiddenExports = [],
                          globals = [],
                          isR6rs = (#std cfg = D.R6rs)
                        }
                    | NONE => NONE
          end

        val pubBindingsRev : (Ex.exported_binding * int) list ref = ref []
        val hiddenRev : (Ex.exported_binding * int) list ref = ref []
        val expandDepsRef : StringSet.set ref = ref StringSet.empty

        val () =
          List.app (fn imp =>
            let
              val (depName, verRef, impSp) = Lib.importSetTarget imp
              val depKey = Lib.libNameKey depName
            in
              case findIface depName of
                NONE => raise Lib.LibraryError (impSp, "library not found: " ^ Lib.libNameToString depName)
              | SOME iface =>
                  let
                    val () =
                      if Lib.versionMatches (#version iface, verRef) then ()
                      else raise Lib.LibraryError (impSp, "library " ^ Lib.libNameToString depName
                                                          ^ " does not match required version")
                    val shifted = Lib.applyImportSet (imp, #exports iface)
                    val phasesSeen : int list ref = ref []
                    val () =
                      List.app (fn (b, sh) =>
                        let
                          val effPhase = #phase b + sh
                        in
                          if sh > 0 orelse (effPhase > 0 andalso (case #target b of Ex.ExpGlobal _ => true | _ => false)) then
                            expandDepsRef := StringSet.add (!expandDepsRef, depKey)
                          else ();
                          if List.exists (fn s => s = sh) (!phasesSeen) then ()
                          else phasesSeen := sh :: !phasesSeen;
                          pubBindingsRev := (b, sh) :: !pubBindingsRev
                        end) shifted
                  in
                    List.app (fn sh =>
                      List.app (fn hb => hiddenRev := (hb, sh) :: !hiddenRev) (#hiddenExports iface))
                      (!phasesSeen)
                  end
            end) impSets

        val pubBindings = List.rev (!pubBindingsRev)
        val depHidden =
          List.map (fn (hb, sh) =>
            {name = #name hb, phase = #phase hb + sh, scopes = #scopes hb, target = #target hb})
            (List.rev (!hiddenRev))

        (* Initialize any phase-shifted unit dependencies inside expandEnv's VM *)
        val () =
          let
            val neededRef = ref (!expandDepsRef)
            fun addLibPath (lib : C.lib_ref) =
              let val p = #libPath lib in
                if not (null p) andalso p <> ["$expand"] then
                  neededRef := StringSet.add (!neededRef, Lib.libNameKey p)
                else ()
              end
            fun addMacroGlobals (Ex.ExpMacro {transformer, ...}) =
                  List.app (fn (lib, _, _) => addLibPath lib) (#globals transformer)
              | addMacroGlobals _ = ()
            val () = List.app (fn (b, _) => addMacroGlobals (#target b)) pubBindings
            val () = List.app (fn b => addMacroGlobals (#target b)) depHidden
            val allLoaded = StringMap.values (!(#loadedLibs sess))
            val () =
              List.app (fn (u : Lib.compiled_unit) =>
                let val uk = Lib.libNameKey (#name (#iface u)) in
                  if StringSet.member (!neededRef, uk) then
                    List.app (fn (depNm, _) =>
                      neededRef := StringSet.add (!neededRef, Lib.libNameKey depNm)) (#deps (#iface u))
                  else ()
                end) (List.rev allLoaded)
            val needed = !neededRef
          in
            if StringSet.isEmpty needed then ()
            else
              List.app (fn (u : Lib.compiled_unit) =>
                if StringSet.member (needed, Lib.libNameKey (#name (#iface u))) then
                  #expEnv sess := R6.initUnitInExpandEnv (#program u, !(#expEnv sess))
                else ()) units
          end

        val e1 =
          List.foldl (fn ((b, sh), e) =>
            (if #phase b + sh = 0 then addBoundName (sess, #name b) else ();
             Ex.importBindings (e, [b], sh)))
            (!(#expEnv sess)) pubBindings
        val e2 = Ex.importBindings (e1, depHidden, 0)
      in
        #expEnv sess := e2
      end

  fun recordProgramStampNames (sess : session, stxs : Stx.stx list, prog : C.program) : unit =
    let
      fun spKey (sp : C.span) : string =
        #file sp ^ ":" ^ Int.toString (#line sp) ^ ":" ^ Int.toString (#col sp)

      fun stxSpKey (s : Stx.stx) : string =
        let val p = #start (Stx.syntaxSourceSpan s) in
          #file p ^ ":" ^ Int.toString (#line p) ^ ":" ^ Int.toString (#col p)
        end

      fun formalsNames (formals : Stx.stx) : string list =
        let
          val (req, tail) = Stx.syntaxImproperList formals
          val allIds = if Stx.isNull tail then req else req @ [tail]
        in
          List.mapPartial Stx.identName allIds
        end

      fun bindingNames (bindsS : Stx.stx) : string list =
        case Stx.syntaxList bindsS of
          SOME bs =>
            List.mapPartial (fn b =>
              case Stx.syntaxPair b of
                SOME (id, _) => Stx.identName id
              | NONE => NONE) bs
        | NONE => []

      val lamMap : string list list StringMap.map ref = ref StringMap.empty
      val letQueue : string list list ref = ref []

      fun addLam (k : string, cls : string list list) =
        lamMap := StringMap.insert (!lamMap, k, cls)

      fun walkStx (s : Stx.stx) : unit =
        case Stx.syntaxPair s of
          NONE => ()
        | SOME (opS, argsS) =>
            let
              val () =
                case Stx.identName opS of
                  SOME kw =>
                    if kw = "lambda" orelse kw = "\206\187" then
                      (case Stx.syntaxPair argsS of
                         SOME (formals, _) => addLam (stxSpKey s, [formalsNames formals])
                       | NONE => ())
                    else if kw = "case-lambda" then
                      (case Stx.syntaxList argsS of
                         SOME cls =>
                           let
                             val clsNames =
                               List.mapPartial (fn c =>
                                 case Stx.syntaxPair c of
                                   SOME (formals, _) => SOME (formalsNames formals)
                                 | NONE => NONE) cls
                           in
                             addLam (stxSpKey s, clsNames)
                           end
                       | NONE => ())
                    else if kw = "define" then
                      (case Stx.syntaxPair argsS of
                         SOME (sigS, _) =>
                           (case Stx.syntaxPair sigS of
                              SOME (fnId, formals) =>
                                if Stx.isIdentifier fnId then
                                  addLam (stxSpKey s, [formalsNames formals])
                                else ()
                            | NONE => ())
                       | NONE => ())
                    else if kw = "let" then
                      (case Stx.syntaxList argsS of
                         SOME (a :: b :: _) =>
                           if Stx.isIdentifier a then
                             let
                               val loopNm = Option.getOpt (Stx.identName a, "loop")
                               val bns = bindingNames b
                             in
                               addLam (stxSpKey s, [bns]);
                               letQueue := !letQueue @ [loopNm :: bns, bns]
                             end
                           else
                             let val bns = bindingNames a in
                               addLam (stxSpKey s, [bns]);
                               letQueue := !letQueue @ [bns]
                             end
                       | _ => ())
                    else if kw = "letrec" orelse kw = "letrec*" then
                      (case Stx.syntaxPair argsS of
                         SOME (bindsS, _) =>
                           let val bns = bindingNames bindsS in
                             addLam (stxSpKey s, [bns]);
                             letQueue := !letQueue @ [bns]
                           end
                       | NONE => ())
                    else if kw = "let*" then
                      (case Stx.syntaxPair argsS of
                         SOME (bindsS, _) =>
                           let val bns = bindingNames bindsS in
                             List.app (fn nm => letQueue := !letQueue @ [[nm]]) bns
                           end
                       | NONE => ())
                    else ()
                | NONE => ()
            in
              walkStx opS;
              walkList argsS
            end

      and walkList (s : Stx.stx) : unit =
        case Stx.syntaxPair s of
          SOME (hd, tl) => (walkStx hd; walkList tl)
        | NONE => ()

      val () = List.app walkStx stxs

      fun bindPair (stamp : int, nm : string) =
        #stampNames sess := IntMap.insert (!(#stampNames sess), stamp, nm)

      fun consumeLetNames (binds : (int * C.core_exp) list) : unit =
        let val n = List.length binds in
          if n = 0 then ()
          else
            case !letQueue of
              [] => ()
            | ns :: rest =>
                if List.length ns = n then
                  (letQueue := rest;
                   ListPair.app (fn ((st, _), nm) => bindPair (st, nm)) (binds, ns))
                else
                  let
                    fun findMatch ([], _) = ()
                      | findMatch (cand :: tl, skipped) =
                          if List.length cand = n then
                            (letQueue := List.revAppend (skipped, tl);
                             ListPair.app (fn ((st, _), nm) => bindPair (st, nm)) (binds, cand))
                          else if List.length skipped < 4 then
                            findMatch (tl, cand :: skipped)
                          else ()
                  in
                    findMatch (!letQueue, [])
                  end
        end

      fun walkCore (exp : C.core_exp) : unit =
        case exp of
          C.Lit _ => ()
        | C.Var _ => ()
        | C.Global _ => ()
        | C.SetVar (_, e) => walkCore e
        | C.SetGlobal (_, _, e) => walkCore e
        | C.Lam {clauses, span, ...} =>
            (case StringMap.find (!lamMap, spKey span) of
               SOME clsNames =>
                 let
                   fun matchCls ([], []) = ()
                     | matchCls ((_, ps, _) :: crest, nms :: nrest) =
                         (if List.length ps = List.length nms then
                            ListPair.app bindPair (ps, nms)
                          else ();
                          matchCls (crest, nrest))
                     | matchCls _ = ()
                 in
                   matchCls (clauses, clsNames);
                   List.app (fn (_, _, body) => walkCore body) clauses
                 end
             | NONE => List.app (fn (_, _, body) => walkCore body) clauses)
        | C.App (f, args, _) => (walkCore f; List.app walkCore args)
        | C.If (c, t, e) => (walkCore c; walkCore t; walkCore e)
        | C.Begin es => List.app walkCore es
        | C.Let (bs, body) =>
            (consumeLetNames bs;
             List.app (fn (_, rhs) => walkCore rhs) bs;
             walkCore body)
        | C.LetrecStar (bs, body) =>
            (consumeLetNames bs;
             List.app (fn (_, rhs) => walkCore rhs) bs;
             walkCore body)
        | C.PrimOp (_, args, _) => List.app walkCore args
        | C.CallCC (e, _) => walkCore e
        | C.Values es => List.app walkCore es
        | C.CallWithValues (p, c, _) => (walkCore p; walkCore c)
        | C.DynamicWind (b, t, a, _) => (walkCore b; walkCore t; walkCore a)
        | C.WithExnHandler (h, t, _) => (walkCore h; walkCore t)
        | C.Raise (e, _) => walkCore e
        | C.RaiseContinuable (e, _) => walkCore e
    in
      walkCore (#init prog)
    end

  fun stampName (sess : session, stamp : int) : string option =
    IntMap.find (!(#stampNames sess), stamp)

  fun compileStepAndRecord (sess : session, srcStx : Stx.stx, prog : C.program) : C.program =
    let
      val conv = ScmAssignConv.convertProgram (ScmLetrec.fixProgram prog)
    in
      recordProgramStampNames (sess, [srcStx], conv);
      conv
    end

  fun initStandardEnv (sess : session) : unit =
    let
      val opts = !(#opts sess)
      val cfg = O.dialectConfig opts
      val std = #std cfg
      val () = #loadedLibs sess := StringMap.empty
      val () = #inlineLibs sess := []
      val () = #topSlots sess := StringMap.empty
      val () = #nextSlot sess := 1
      val () = #userBoundNames sess := []
      val () = #expEnv sess := U.extendExpandEnv (cfg, Ex.initialEnv cfg)
      val () =
        #interpSess sess := {
          vm = #vm sess,
          opts = opts,
          progName = #progName sess,
          hooks = #hooks sess,
          extraPrims = U.bootExtraPrims (opts, #progName sess),
          applyOpaque = U.makeInterpApplyOpaque,
          interactionRef = ref (SOME (U.InterpEvalEnv {
            cfg = cfg,
            expEnv = #expEnv sess,
            vm = #vm sess,
            topSlots = #topSlots sess,
            nextSlot = #nextSlot sess
          })),
          outerKStack = #outerKStack sess
        }

      (* Install boot globals in VM *)
      val () =
        List.app (fn {slot, name, impl} : U.boot_entry =>
          case impl of
            U.BootPrim _ => I.setGlobal (#vm sess, U.bootLib, slot, I.VProc (I.PPrim (slot, name)))
          | U.BootCore mkFn =>
              (case I.evalExp (#vm sess, mkFn ()) of
                 I.Done v => I.setGlobal (#vm sess, U.bootLib, slot, v)
               | _ => ())) (U.bootEntriesFor std)
    in
      if std = D.Ieee1178 orelse std = D.R4rs orelse std = D.R5rs then
        let
          val chunks = U.readManifestChunksFor (cfg, #shareDir sess, [])
          val spanned =
            List.concat (List.map (fn {file, text} => R.readSpanned (cfg, file, text)) chunks)
          val stxs = List.map Stx.fromSpanned spanned
        in
          if null stxs then ()
          else
            case evalStxsInternal (sess, stxs) of
              I.Done _ => ()
            | I.Uncaught ex =>
                raise ReplError ("failed to initialize " ^ D.stdName std ^ " environment: "
                                 ^ U.formatInterpValue (std, P.Write, ex))
            | I.StepLimit =>
                raise ReplError ("step limit exceeded initializing " ^ D.stdName std ^ " environment")
        end
      else if std = D.R7rsSmall then
        let val libOpts = makeLibOpts sess in
          case Lib.findLibraryFile (libOpts, ["scheme", "base"]) of
            SOME _ =>
              importSets (sess, [Lib.ImpLib {name = ["scheme", "base"], verRef = Lib.VerAny, span = S.noSpan}])
          | NONE => ()
        end
      else if std = D.R6rs then
        let val libOpts = makeLibOpts sess in
          case Lib.findLibraryFile (libOpts, ["rnrs", "base"]) of
            SOME _ =>
              importSets (sess, [Lib.ImpLib {name = ["rnrs", "base"], verRef = Lib.VerExact [6], span = S.noSpan}])
          | NONE => ()
        end
      else ();
      rebindResults sess
    end

  and evalStxsInternal (sess : session, stxs : Stx.stx list) : I.outcome =
    let
      val cfg = dialectConfig sess
      val std = #std cfg
      val myPromptId =
        let val id = !(#activePromptId sess) + 1 in
          #activePromptId sess := id;
          id
        end

      datatype step =
          StepDef of int * string * Stx.stx
        | StepMultiDef of C.arity * (Stx.stx * int) list * Stx.stx
        | StepSyntax of Stx.stx
        | StepForm of Stx.stx

      fun expandOutermost cur =
        let val (next, did) = Ex.expand1 (!(#expEnv sess), cur) in
          if did then expandOutermost next else cur
        end

      fun isCoreKw (opS, kw) =
        Ex.freeIdentifierEq (!(#expEnv sess), 0, opS, Stx.makeIdent (kw, Sc.empty, S.noSpan))

      fun parseTopDef (args, dSp) =
        case args of
          [id, rhs] =>
            if Stx.isIdentifier id then (id, rhs)
            else
              (case Stx.syntaxPair id of
                 SOME (fnId, formals) =>
                   if Stx.isIdentifier fnId then
                     (fnId, Stx.makeList ([Stx.makeIdent ("lambda", Sc.empty, dSp), formals, rhs], dSp))
                   else raise Ex.ExpandError (Stx.syntaxSourceSpan fnId, "define: expected identifier")
               | NONE => raise Ex.ExpandError (Stx.syntaxSourceSpan id, "define: expected identifier"))
        | (sigS :: rhs1 :: rest) =>
            (case Stx.syntaxPair sigS of
               SOME (fnId, formals) =>
                 if Stx.isIdentifier fnId then
                   (fnId, Stx.makeList (Stx.makeIdent ("lambda", Sc.empty, dSp) :: formals :: rhs1 :: rest, dSp))
                 else raise Ex.ExpandError (Stx.syntaxSourceSpan fnId, "define: expected identifier")
             | NONE => raise Ex.ExpandError (dSp, "define: expected 2 arguments"))
        | [id] =>
            if Stx.isIdentifier id andalso std = D.R6rs then
              (id, Stx.makeList ([Stx.makeIdent ("void", Sc.empty, dSp)], dSp))
            else raise Ex.ExpandError (dSp, "define: expected initializer expression")
        | [] => raise Ex.ExpandError (dSp, "define: malformed syntax")

      fun collectSteps ([], acc) = List.rev acc
        | collectSteps (f :: rest, acc) =
            let
              val f' = expandOutermost f
              val fsp = Stx.syntaxSourceSpan f'
            in
              case Stx.syntaxPair f' of
                SOME (opS, argsS) =>
                  if Stx.isIdentifier opS andalso isCoreKw (opS, "begin") then
                    (case Stx.syntaxList argsS of
                       SOME subs => collectSteps (subs @ rest, acc)
                     | NONE => raise Ex.ExpandError (fsp, "begin: malformed syntax"))
                  else if (std = D.R7rsSmall orelse std = D.R6rs)
                          andalso Stx.isIdentifier opS andalso isCoreKw (opS, "import") then
                    (case Stx.syntaxList argsS of
                       SOME specStxs =>
                         let val imps = List.map (fn s => Lib.parseImportSet (cfg, s)) specStxs in
                           importSets (sess, imps);
                           collectSteps (rest, acc)
                         end
                     | NONE => raise Lib.LibraryError (fsp, "import: malformed import declaration"))
                  else if std = D.R7rsSmall andalso Stx.isIdentifier opS andalso isCoreKw (opS, "define-library") then
                    let
                      val baseDir =
                        let val fnm = #file (#start fsp) in
                          if fnm = "" orelse fnm = "<repl>" orelse fnm = "<stdin>" then "."
                          else OS.Path.dir fnm
                        end
                      val libDef = Lib.parseDefineLibrary (makeLibOpts sess, baseDir, f')
                    in
                      #inlineLibs sess := libDef :: List.filter (fn l => not (Lib.libNameEq (#name l, #name libDef))) (!(#inlineLibs sess));
                      collectSteps (rest, acc)
                    end
                  else if std = D.R6rs andalso Stx.isIdentifier opS andalso isCoreKw (opS, "library") then
                    let
                      val libDef = Lib.parseR6rsLibrary (makeLibOpts sess, #file (#start fsp), f')
                    in
                      #inlineLibs sess := libDef :: List.filter (fn l => not (Lib.libNameEq (#name l, #name libDef))) (!(#inlineLibs sess));
                      collectSteps (rest, acc)
                    end
                  else if Stx.isIdentifier opS andalso isCoreKw (opS, "define") then
                    (case Stx.syntaxList argsS of
                       SOME args =>
                         let
                           val (lhs, rhs) = parseTopDef (args, fsp)
                           val nm = Option.valOf (Stx.identName lhs)
                           val scs = Option.valOf (Stx.identScopes lhs)
                           val slot = allocTopSlot (sess, nm, scs)
                         in
                           #expEnv sess := Ex.bindGlobal (!(#expEnv sess), nm, 0, scs, replDynLib, slot);
                           addBoundName (sess, nm);
                           collectSteps (rest, StepDef (slot, nm, rhs) :: acc)
                         end
                     | NONE => raise Ex.ExpandError (fsp, "define: malformed syntax"))
                  else if Stx.isIdentifier opS andalso isCoreKw (opS, "define-values") then
                    (case Stx.syntaxList argsS of
                       SOME [formals, rhs] =>
                         let
                           val (req, tail) = Stx.syntaxImproperList formals
                           val allIds =
                             if Stx.isNull tail then req
                             else if Stx.isIdentifier tail then req @ [tail]
                             else raise Ex.ExpandError (Stx.syntaxSourceSpan tail, "define-values: invalid rest parameter")
                           val idSlots =
                             List.map (fn id =>
                               if Stx.isIdentifier id then
                                 let
                                   val nm = Option.valOf (Stx.identName id)
                                   val scs = Option.valOf (Stx.identScopes id)
                                   val slot = allocTopSlot (sess, nm, scs)
                                 in
                                   #expEnv sess := Ex.bindGlobal (!(#expEnv sess), nm, 0, scs, replDynLib, slot);
                                   addBoundName (sess, nm);
                                   (id, slot)
                                 end
                               else raise Ex.ExpandError (Stx.syntaxSourceSpan id, "define-values: expected identifier"))
                               allIds
                           val ar = if Stx.isNull tail then C.Fixed (List.length req) else C.AtLeast (List.length req)
                         in
                           collectSteps (rest, StepMultiDef (ar, idSlots, rhs) :: acc)
                         end
                     | _ => raise Ex.ExpandError (fsp, "define-values: expected formals and expression"))
                  else if Stx.isIdentifier opS andalso isCoreKw (opS, "define-syntax") then
                    (case Stx.syntaxList argsS of
                       SOME (id :: _) =>
                         (case Stx.identName id of
                            SOME nm => (addBoundName (sess, nm); collectSteps (rest, StepSyntax f' :: acc))
                          | NONE => collectSteps (rest, StepSyntax f' :: acc))
                     | _ => collectSteps (rest, StepSyntax f' :: acc))
                  else collectSteps (rest, StepForm f' :: acc)
              | NONE => collectSteps (rest, StepForm f' :: acc)
            end

      val stampCounter = ref 800000
      fun nextStamp () = let val s = !stampCounter in stampCounter := s + 1; s end

      fun nameTopLambda (nm : string, exp : C.core_exp) : C.core_exp =
        case exp of
          C.Lam {id, name = NONE, clauses, span} =>
            C.Lam {id = id, name = SOME nm, clauses = clauses, span = span}
        | C.Let (bs, body) => C.Let (bs, nameTopLambda (nm, body))
        | C.LetrecStar (bs, body) => C.LetrecStar (bs, nameTopLambda (nm, body))
        | C.Begin es =>
            (case List.rev es of
               last :: restRev => C.Begin (List.rev (nameTopLambda (nm, last) :: restRev))
             | [] => exp)
        | _ => exp

      fun nameBoundLambdas (exp : C.core_exp) : C.core_exp =
        case exp of
          C.Lit _ => exp
        | C.Var _ => exp
        | C.Global _ => exp
        | C.SetVar (v, e) => C.SetVar (v, nameBoundLambdas e)
        | C.SetGlobal (l, s, e) => C.SetGlobal (l, s, nameBoundLambdas e)
        | C.Lam {id, name, clauses, span} =>
            C.Lam {
              id = id,
              name = name,
              span = span,
              clauses = List.map (fn (ar, ps, b) => (ar, ps, nameBoundLambdas b)) clauses
            }
        | C.App (f, args, sp) => C.App (nameBoundLambdas f, List.map nameBoundLambdas args, sp)
        | C.If (c, t, e) => C.If (nameBoundLambdas c, nameBoundLambdas t, nameBoundLambdas e)
        | C.Begin es => C.Begin (List.map nameBoundLambdas es)
        | C.Let (bs, body) =>
            C.Let (List.map (fn (st, rhs) =>
              let val rhs' = nameBoundLambdas rhs in
                case stampName (sess, st) of
                  SOME nm => (st, nameTopLambda (nm, rhs'))
                | NONE => (st, rhs')
              end) bs, nameBoundLambdas body)
        | C.LetrecStar (bs, body) =>
            C.LetrecStar (List.map (fn (st, rhs) =>
              let val rhs' = nameBoundLambdas rhs in
                case stampName (sess, st) of
                  SOME nm => (st, nameTopLambda (nm, rhs'))
                | NONE => (st, rhs')
              end) bs, nameBoundLambdas body)
        | C.PrimOp (opNm, args, sp) => C.PrimOp (opNm, List.map nameBoundLambdas args, sp)
        | C.CallCC (e, sp) => C.CallCC (nameBoundLambdas e, sp)
        | C.Values es => C.Values (List.map nameBoundLambdas es)
        | C.CallWithValues (p, c, sp) => C.CallWithValues (nameBoundLambdas p, nameBoundLambdas c, sp)
        | C.DynamicWind (b, t, a, sp) => C.DynamicWind (nameBoundLambdas b, nameBoundLambdas t, nameBoundLambdas a, sp)
        | C.WithExnHandler (h, t, sp) => C.WithExnHandler (nameBoundLambdas h, nameBoundLambdas t, sp)
        | C.Raise (e, sp) => C.Raise (nameBoundLambdas e, sp)
        | C.RaiseContinuable (e, sp) => C.RaiseContinuable (nameBoundLambdas e, sp)

      fun compileStep (StepDef (slot, nm, rhsStx)) =
            let
              val res = Ex.expand (!(#expEnv sess), [rhsStx])
              val () = #expEnv sess := #env res
              val p0 = #program res
              val namedInit = nameTopLambda (nm, #init p0)
              val prog1 : C.program = {
                globals = (replDynLib, slot, "top") :: #globals p0,
                init = C.SetGlobal (replDynLib, slot, namedInit)
              }
              val conv = compileStepAndRecord (sess, rhsStx, prog1)
            in
              SOME {globals = #globals conv, init = nameBoundLambdas (#init conv)}
            end
        | compileStep (StepMultiDef (ar, idSlots, rhsStx)) =
            let
              val res = Ex.expand (!(#expEnv sess), [rhsStx])
              val () = #expEnv sess := #env res
              val p0 = #program res
              val tmpParams = List.map (fn _ => nextStamp ()) idSlots
              val sets = ListPair.map (fn ((_, slot), p) => C.SetGlobal (replDynLib, slot, C.Var p)) (idSlots, tmpParams)
              val globs = List.map (fn (_, slot) => (replDynLib, slot, "top")) idSlots @ #globals p0
              val cwv =
                C.CallWithValues (
                  C.Lam {id = nextStamp (), name = NONE, span = C.noSpan, clauses = [(C.Fixed 0, [], #init p0)]},
                  C.Lam {id = nextStamp (), name = NONE, span = C.noSpan, clauses = [(ar, tmpParams, C.Begin (sets @ [C.Lit C.CVoid]))]},
                  C.noSpan)
              val prog1 : C.program = {globals = globs, init = cwv}
            in
              SOME (compileStepAndRecord (sess, rhsStx, prog1))
            end
        | compileStep (StepSyntax synStx) =
            let
              val res = Ex.expand (!(#expEnv sess), [synStx])
              val () = #expEnv sess := #env res
            in
              NONE
            end
        | compileStep (StepForm formStx) =
            let
              val res = Ex.expand (!(#expEnv sess), [formStx])
              val () = #expEnv sess := #env res
            in
              SOME (compileStepAndRecord (sess, formStx, #program res))
            end

      fun runSteps ([], lastV) = I.Done lastV
        | runSteps (st :: rest, lastV) =
            case compileStep st of
              NONE => runSteps (rest, lastV)
            | SOME conv =>
                let
                  val () = installProgGlobals (sess, conv)
                  fun nextK v = runSteps (rest, v)
                  val okStack = #outerKStack sess
                  val saved = !okStack
                  val () = okStack := nextK :: saved
                  val out =
                    (I.loadProgram (#vm sess, conv))
                    handle CrossPromptUnwind r => (okStack := saved; raise CrossPromptUnwind r)
                         | U.InterpBridgeUnwind r => (okStack := saved; raise U.InterpBridgeUnwind r)
                         | e => (okStack := saved; raise e)
                  val () = okStack := saved
                in
                  case out of
                    I.Done v => nextK v
                  | other => other
                end

      val steps = collectSteps (stxs, [])
    in
      if null steps then I.Done I.VVoid
      else
        (runSteps (steps, I.VVoid)
         handle CrossPromptUnwind r => r
              | U.InterpBridgeUnwind r => r)
    end

  fun evalStxs (sess : session, stxs : Stx.stx list) : I.outcome =
    evalStxsInternal (sess, stxs)

  fun evalText (sess : session, file : string, text : string) : I.outcome =
    let
      val cfg = dialectConfig sess
      val spanned = R.readSpanned (cfg, file, text)
      val stxs = List.map Stx.fromSpanned spanned
    in
      evalStxs (sess, stxs)
    end

  fun evalInScope (sess : session, locals : (string * I.value) list, text : string) : I.outcome =
    let
      val cfg = dialectConfig sess
      val spanned = R.readSpanned (cfg, "<debug>", text)
      val stxs = List.map Stx.fromSpanned spanned
      val debugLib : C.lib_ref = {libPath = ["$repl-debug"], name = "scope"}
      val slotCounter = ref 0
      val (localEnv, _) =
        List.foldl (fn ((nm, v), (envAcc, seen)) =>
          if nm = "" orelse StringSet.member (seen, nm) then (envAcc, seen)
          else
            let
              val s = !slotCounter
              val () = slotCounter := s + 1
              val env' = Ex.bindGlobal (envAcc, nm, 0, Sc.empty, debugLib, s)
              val () = I.setGlobal (#vm sess, debugLib, s, v)
            in
              (env', StringSet.add (seen, nm))
            end)
          (!(#expEnv sess), StringSet.empty) locals

      fun runList ([], _, lastV) = I.Done lastV
        | runList (s :: rest, curEnv, _) =
            let
              val res = Ex.expand (curEnv, [s])
              val conv = ScmAssignConv.convertProgram (ScmLetrec.fixProgram (#program res))
            in
              case I.loadProgram (#vm sess, conv) of
                I.Done v => runList (rest, #env res, v)
              | other => other
            end
    in
      if null stxs then I.Done I.VVoid
      else runList (stxs, localEnv, I.VVoid)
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

  fun setLanguage (sess : session, newStd : D.std) : unit =
    let
      val opts = !(#opts sess)
      val nextOpts : O.options = {
        files = #files opts,
        evalExprs = #evalExprs opts,
        readCore = #readCore opts,
        programArgs = #programArgs opts,
        output = #output opts,
        std = newStd,
        phasing = #phasing opts,
        exts = #exts opts,
        libDirs = #libDirs opts,
        checkOnly = #checkOnly opts,
        parseOnly = #parseOnly opts,
        expandOnly = #expandOnly opts,
        printSrc = #printSrc opts,
        dumpTokens = #dumpTokens opts,
        dumpAst = #dumpAst opts,
        dumpExpanded = #dumpExpanded opts,
        dumpCore = #dumpCore opts,
        steps = #steps opts,
        shareDir = #shareDir opts,
        supportDir = #supportDir opts,
        evalSupportDir = #evalSupportDir opts,
        stdlibDir = #stdlibDir opts,
        noStdlib = #noStdlib opts,
        emitStdlib = #emitStdlib opts,
        store = #store opts,
        noStore = #noStore opts,
        layers = #layers opts,
        snapshot = #snapshot opts,
        whole = #whole opts,
        verifyStore = #verifyStore opts,
        showUnits = #showUnits opts,
        pruneStore = #pruneStore opts,
        identity = #identity opts,
        version = #version opts,
        help = #help opts,
        repl = #repl opts,
        quiet = #quiet opts,
        basic = #basic opts,
        color = #color opts,
        noInit = #noInit opts,
        historyFile = #historyFile opts,
        noHistory = #noHistory opts,
        keys = #keys opts
      }
    in
      #opts sess := nextOpts;
      initStandardEnv sess
    end

  fun setExtensions (sess : session, newExts : D.ext_flags) : unit =
    let
      val opts = !(#opts sess)
      val nextOpts : O.options = {
        files = #files opts,
        evalExprs = #evalExprs opts,
        readCore = #readCore opts,
        programArgs = #programArgs opts,
        output = #output opts,
        std = #std opts,
        phasing = #phasing opts,
        exts = newExts,
        libDirs = #libDirs opts,
        checkOnly = #checkOnly opts,
        parseOnly = #parseOnly opts,
        expandOnly = #expandOnly opts,
        printSrc = #printSrc opts,
        dumpTokens = #dumpTokens opts,
        dumpAst = #dumpAst opts,
        dumpExpanded = #dumpExpanded opts,
        dumpCore = #dumpCore opts,
        steps = #steps opts,
        shareDir = #shareDir opts,
        supportDir = #supportDir opts,
        evalSupportDir = #evalSupportDir opts,
        stdlibDir = #stdlibDir opts,
        noStdlib = #noStdlib opts,
        emitStdlib = #emitStdlib opts,
        store = #store opts,
        noStore = #noStore opts,
        layers = #layers opts,
        snapshot = #snapshot opts,
        whole = #whole opts,
        verifyStore = #verifyStore opts,
        showUnits = #showUnits opts,
        pruneStore = #pruneStore opts,
        identity = #identity opts,
        version = #version opts,
        help = #help opts,
        repl = #repl opts,
        quiet = #quiet opts,
        basic = #basic opts,
        color = #color opts,
        noInit = #noInit opts,
        historyFile = #historyFile opts,
        noHistory = #noHistory opts,
        keys = #keys opts
      }
    in
      #opts sess := nextOpts;
      initStandardEnv sess
    end

  fun create (opts : O.options, progName : string) : session =
    let
      val shareDir = U.findShareDir (opts, progName)
      val cfg = O.dialectConfig opts
      val baseHooks = I.defaultRuntimeHooks ()
      val activePromptId = ref 0
      val outerKStack : (I.value -> I.outcome) list ref = ref []

      fun peekOuterK () =
        case !outerKStack of
          k :: _ => k
        | [] => (fn v => I.Done v)

      val hooks : I.runtime_hooks = {
        getWinders = #getWinders baseHooks,
        setWinders = #setWinders baseHooks,
        getHandlers = #getHandlers baseHooks,
        setHandlers = #setHandlers baseHooks,
        getParams = #getParams baseHooks,
        setParams = #setParams baseHooks,
        reifyCont = fn {k = kInterp, winders, handlers, params} =>
          let
            val capturedPromptId = !activePromptId
            val capturedOuterK = peekOuterK ()
            val capturedDepth = List.length (!outerKStack)
            fun kWrapped arg =
              let
                val curPromptId = !activePromptId
                val curDepth = List.length (!outerKStack)
              in
                if curPromptId = capturedPromptId andalso curDepth = capturedDepth then
                  kInterp arg
                else
                  let
                    val savedStack = !outerKStack
                    val () =
                      outerKStack :=
                        (if curPromptId = capturedPromptId andalso capturedDepth > 0 andalso curDepth >= capturedDepth then
                           List.drop (savedStack, curDepth - capturedDepth) handle Subscript => []
                         else [])
                    val out = (kInterp arg) handle e => (outerKStack := savedStack; raise e)
                    val res =
                      (case out of
                         I.Done v =>
                           if capturedDepth = 0 orelse curPromptId <> capturedPromptId then I.Done v
                           else capturedOuterK v
                       | other => other)
                      handle e => (outerKStack := savedStack; raise e)
                    val () = outerKStack := savedStack
                  in
                    raise CrossPromptUnwind res
                  end
              end
          in
            #reifyCont baseHooks {
              k = kWrapped,
              winders = winders,
              handlers = handlers,
              params = params
            }
          end,
        invokeCont = #invokeCont baseHooks,
        liftCont = #liftCont baseHooks
      }

      val extraPrims = U.bootExtraPrims (opts, progName)
      val vmCfg : I.config = {
        steps = #steps opts,
        debug = I.defaultDebugHooks,
        extraPrims = extraPrims,
        applyOpaque = SOME U.makeInterpApplyOpaque
      }
      val initProg : C.program = {globals = [], init = C.Lit C.CVoid}
      val vm = I.createWithHooks (initProg, vmCfg, hooks)

      val optsRef = ref opts
      val expEnvRef = ref (U.extendExpandEnv (cfg, Ex.initialEnv cfg))
      val topSlotsRef = ref StringMap.empty
      val nextSlotRef = ref 1
      val interpSessRef : U.interp_session ref = ref {
        vm = vm,
        opts = opts,
        progName = progName,
        hooks = hooks,
        extraPrims = extraPrims,
        applyOpaque = U.makeInterpApplyOpaque,
        interactionRef = ref (SOME (U.InterpEvalEnv {
          cfg = cfg,
          expEnv = expEnvRef,
          vm = vm,
          topSlots = topSlotsRef,
          nextSlot = nextSlotRef
        })),
        outerKStack = outerKStack
      }

      val sess : session = {
        opts = optsRef,
        progName = progName,
        shareDir = shareDir,
        expEnv = expEnvRef,
        vm = vm,
        hooks = hooks,
        interpSess = interpSessRef,
        topSlots = topSlotsRef,
        nextSlot = nextSlotRef,
        activePromptId = activePromptId,
        outerKStack = outerKStack,
        loadedLibs = ref StringMap.empty,
        inlineLibs = ref [],
        loadedFiles = ref [],
        userBoundNames = ref [],
        resultHistory = ref [],
        nextResultId = ref 1,
        tracedProcs = ref [],
        breakProcs = ref [],
        debugActive = ref false,
        breakLevel = ref 0,
        debugOnException = ref true,
        stampNames = ref IntMap.empty,
        quiet = ref (#quiet opts),
        basic = ref (#basic opts)
      }
    in
      initStandardEnv sess;
      sess
    end
end
