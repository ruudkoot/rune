(* Central Prolog runtime environment and built-in predicate dispatcher
   (pl_builtins_sig.sml).

   Implements: PL_BUILTINS *)
structure PlBuiltins : PL_BUILTINS =
struct
  exception Halted of int

  type runtime_env = {
    term : PlTerm.state,
    io : PlIo.state,
    db : PlDb.state,
    solvers : PlSolvers.state,
    tabling : PlTabling.state,
    ops : PlOp.table ref,
    charConv : PlLexer.char_conv ref,
    doubleQuotes : PlLexer.double_quotes ref,
    backQuotes : PlLexer.back_quotes ref,
    characterEscapes : bool ref,
    charConversion : bool ref,
    unknown : string ref,
    debug : bool ref,
    extensions : string list ref,
    preferRationals : bool ref,
    strictIso : bool ref,
    dictTrail : ((int * PlTerm.term) vector ref * (int * PlTerm.term) vector) list ref,
    haltHook : (int -> unit) option ref,
    replCallback : (string * PlTerm.term list -> WamInterp.builtin_result) option ref,
    statsProvider : (unit -> {inferences : int}) option ref,
    portrayCallback : (PlTerm.term -> string option) option ref,
    protocolWriter : (string -> unit) option ref,
    protocolOut : TextIO.outstream option ref,
    extraFlags : (string * PlTerm.term) list ref,
    startCpu : Timer.cpu_timer,
    startReal : Timer.real_timer,
    lastCpuMs : IntInf.int ref,
    lastWallMs : IntInf.int ref
  }

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1

  val allSwiExtensions : string list = [
    "attvar", "chr", "clpb", "clpfd", "clpq", "clpr",
    "delimited", "rationals", "swi-dicts", "swi-strings", "tabling"
  ]

  fun hasExtension (env : runtime_env, ext : string) : bool =
    List.exists (fn e => e = ext) (!(#extensions env))

  fun enableExtension (env : runtime_env, ext : string) : unit =
    let
      val () =
        if hasExtension (env, ext) then ()
        else #extensions env := !(#extensions env) @ [ext]
      val () = #strictIso env := false
      val ops = !(#ops env)
      val ops' =
        case ext of
          "clpfd" => PlOp.merge (ops, PlOp.clpfdExt)
        | "rationals" => PlOp.merge (ops, PlOp.rationalExt)
        | "swi-dicts" => PlOp.merge (ops, PlOp.dictExt)
        | "chr" => PlOp.merge (ops, PlOp.chrExt)
        | "tabling" => PlOp.merge (ops, PlOp.swiExt)
        | _ => ops
    in
      #ops env := ops'
    end

  fun createEnvWithTerm (st : PlTerm.state, swiMode : bool) : runtime_env =
    let
      val io = PlIo.create ()
      val db = PlDb.create ()
      val solvers = PlSolvers.create ()
      val tabling = PlTabling.create ()
      val () = PlDb.setOnMutation (db, SOME (fn pi => ignore (PlTabling.invalidatePi (tabling, pi))))
      val initOps =
        if swiMode then
          PlOp.merge (PlOp.merge (PlOp.merge (PlOp.merge (PlOp.merge (PlOp.iso, PlOp.swiExt),
            PlOp.clpfdExt), PlOp.rationalExt), PlOp.dictExt), PlOp.chrExt)
        else PlOp.iso
      val env : runtime_env = {
        term = st,
        io = io,
        db = db,
        solvers = solvers,
        tabling = tabling,
        ops = ref initOps,
        charConv = ref PlLexer.emptyCharConv,
        doubleQuotes = ref PlLexer.DQCodes,
        backQuotes = ref PlLexer.BQCodes,
        characterEscapes = ref true,
        charConversion = ref false,
        unknown = ref "error",
        debug = ref false,
        extensions = ref (if swiMode then allSwiExtensions else []),
        preferRationals = ref false,
        strictIso = ref (not swiMode),
        dictTrail = ref [],
        haltHook = ref NONE,
        replCallback = ref NONE,
        statsProvider = ref NONE,
        portrayCallback = ref NONE,
        protocolWriter = ref NONE,
        protocolOut = ref NONE,
        extraFlags = ref [],
        startCpu = Timer.startCPUTimer (),
        startReal = Timer.startRealTimer (),
        lastCpuMs = ref z0,
        lastWallMs = ref z0
      }
    in
      env
    end

  fun createEnv () : runtime_env = createEnvWithTerm (PlTerm.newState (), false)
  fun createSwiEnv () : runtime_env = createEnvWithTerm (PlTerm.newState (), true)

  fun arithConfig (env : runtime_env) : PlArith.config =
    {rationals = hasExtension (env, "rationals"),
     preferRationals = hasExtension (env, "rationals") andalso !(#preferRationals env)}

  fun parserState (env : runtime_env) : PlParser.state =
    let
      val lcfg : PlLexer.config = {
        doubleQuotes = !(#doubleQuotes env),
        backQuotes = !(#backQuotes env),
        characterEscapes = !(#characterEscapes env),
        charConversion = !(#charConversion env),
        charConvTable = !(#charConv env),
        rationals = hasExtension (env, "rationals"),
        swiStrings = hasExtension (env, "swi-strings"),
        swiDicts = hasExtension (env, "swi-dicts"),
        unicodeIdentifiers = not (!(#strictIso env))
      }
    in
      {ops = !(#ops env), lexer = lcfg}
    end

  (* ---- Term & ISO error helpers ---- *)

  fun atomT (st : PlTerm.state, name : string) : PlTerm.term =
    PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, name))

  fun atomStr (st : PlTerm.state, aid : int) : string =
    PlTerm.atomName (PlTerm.atoms st, aid)

  fun str1 (st : PlTerm.state, name : string, a1 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 1)
    in
      PlTerm.Str1 (fid, a1)
    end

  fun str2 (st : PlTerm.state, name : string, a1 : PlTerm.term, a2 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 2)
    in
      PlTerm.Str2 (fid, a1, a2)
    end

  fun str3 (st : PlTerm.state, name : string, a1 : PlTerm.term, a2 : PlTerm.term, a3 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 3)
    in
      PlTerm.Str3 (fid, a1, a2, a3)
    end

  fun strN (st : PlTerm.state, name : string, args : PlTerm.term list) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, List.length args)
    in
      PlTerm.makeStr st (fid, Vector.fromList args)
    end

  fun mkErr (st : PlTerm.state, err : PlTerm.term, ctx : string) : PlTerm.term =
    str2 (st, "error", err, atomT (st, ctx))

  fun errInst (st, ctx) = raise PlArith.IsoError (mkErr (st, atomT (st, "instantiation_error"), ctx))
  fun errUninst (st, culprit, ctx) =
    raise PlArith.IsoError (mkErr (st, str1 (st, "uninstantiation_error", culprit), ctx))
  fun errType (st, expected, culprit, ctx) =
    raise PlArith.IsoError (mkErr (st, str2 (st, "type_error", atomT (st, expected), culprit), ctx))
  fun errDomain (st, dom, culprit, ctx) =
    raise PlArith.IsoError (mkErr (st, str2 (st, "domain_error", atomT (st, dom), culprit), ctx))
  fun errExist (st, objType, culprit, ctx) =
    raise PlArith.IsoError (mkErr (st, str2 (st, "existence_error", atomT (st, objType), culprit), ctx))
  fun errPerm (st, oper, ptype, culprit, ctx) =
    raise PlArith.IsoError (mkErr (st, str3 (st, "permission_error", atomT (st, oper), atomT (st, ptype), culprit), ctx))
  fun errRep (st, flag, ctx) =
    raise PlArith.IsoError (mkErr (st, str1 (st, "representation_error", atomT (st, flag)), ctx))
  fun errSyntax (st, kind, ctx) =
    raise PlArith.IsoError (mkErr (st, str1 (st, "syntax_error", atomT (st, kind)), ctx))
  fun errOccurs st =
    mkErr (st, str1 (st, "representation_error", atomT (st, "term")), "unify/2")

  val okNone = WamInterp.BuiltinOk NONE
  fun okSome t = WamInterp.BuiltinOk (SOME t)
  val failRes = WamInterp.BuiltinFail

  fun unifyRes (st : PlTerm.state, a : PlTerm.term, b : PlTerm.term) : WamInterp.builtin_result =
    case PlTerm.unify st (a, b) of
      PlTerm.UnifyOk => okNone
    | PlTerm.UnifyFail => failRes
    | PlTerm.UnifyOccursError => WamInterp.BuiltinThrow (errOccurs st)

  fun unifyBool (st : PlTerm.state, a : PlTerm.term, b : PlTerm.term) : bool =
    case PlTerm.unify st (a, b) of
      PlTerm.UnifyOk => true
    | PlTerm.UnifyFail => false
    | PlTerm.UnifyOccursError => raise PlArith.IsoError (errOccurs st)

  fun listToSml (st : PlTerm.state, t : PlTerm.term, ctx : string) : PlTerm.term list =
    let
      fun go (cur, acc) =
        case PlTerm.deref cur of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Atom aid =>
            if aid = PlTerm.atomNil then List.rev acc
            else errType (st, "list", t, ctx)
        | PlTerm.List (h, tl) => go (tl, h :: acc)
        | _ => errType (st, "list", t, ctx)
    in
      go (t, [])
    end

  fun expectAtom (st : PlTerm.state, t : PlTerm.term, ctx : string) : int * string =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (st, ctx)
    | PlTerm.Atom aid => (aid, atomStr (st, aid))
    | other => errType (st, "atom", other, ctx)

  fun expectInt (st : PlTerm.state, t : PlTerm.term, ctx : string) : IntInf.int =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (st, ctx)
    | PlTerm.Int z => z
    | other => errType (st, "integer", other, ctx)

  fun expectSmallInt (st : PlTerm.state, t : PlTerm.term, ctx : string) : int =
    let val z = expectInt (st, t, ctx) in
      IntInf.toInt z
      handle Overflow => errRep (st, "max_integer", ctx)
    end

  fun expectString (st : PlTerm.state, t : PlTerm.term, ctx : string) : string =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (st, ctx)
    | PlTerm.String s => s
    | other => errType (st, "string", other, ctx)

  fun expectText (st : PlTerm.state, t : PlTerm.term, ctx : string) : string =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (st, ctx)
    | PlTerm.String s => s
    | PlTerm.Atom aid => atomStr (st, aid)
    | other => errType (st, "text", other, ctx)

  fun compoundParts (st : PlTerm.state, t : PlTerm.term) : (int * string * int * PlTerm.term list) option =
    case PlTerm.deref t of
      PlTerm.List (h, tl) => SOME (PlTerm.atomCons, ".", 2, [h, tl])
    | PlTerm.Str1 (fid, a1) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (aid, atomStr (st, aid), 1, [a1])
        end
    | PlTerm.Str2 (fid, a1, a2) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (aid, atomStr (st, aid), 2, [a1, a2])
        end
    | PlTerm.Str3 (fid, a1, a2, a3) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (aid, atomStr (st, aid), 3, [a1, a2, a3])
        end
    | PlTerm.Str (fid, args) =>
        let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (aid, atomStr (st, aid), ar, Vector.foldr op :: [] args)
        end
    | _ => NONE

  (* ---- REPL, portray, statistics, and protocol hooks ---- *)

  fun stripAnsi (s : string) : string =
    if not (CharVector.exists (fn c => Char.ord c = 27) s) then s
    else
      let
        val n = String.size s
        fun skipCsi i =
          if i >= n then n
          else
            let val c = Char.ord (String.sub (s, i)) in
              if c >= 0x40 andalso c <= 0x7E then i + 1
              else skipCsi (i + 1)
            end
        fun skipOsc i =
          if i >= n then n
          else
            let val c = Char.ord (String.sub (s, i)) in
              if c = 7 then i + 1
              else if c = 27 andalso i + 1 < n andalso String.sub (s, i + 1) = #"\\" then i + 2
              else skipOsc (i + 1)
            end
        fun go (i, acc) =
          if i >= n then String.concat (List.rev acc)
          else
            let val ch = String.sub (s, i) in
              if Char.ord ch = 27 then
                if i + 1 >= n then String.concat (List.rev acc)
                else
                  let val nxt = String.sub (s, i + 1) in
                    if nxt = #"[" then go (skipCsi (i + 2), acc)
                    else if nxt = #"]" then go (skipOsc (i + 2), acc)
                    else go (i + 2, acc)
                  end
              else go (i + 1, String.str ch :: acc)
            end
      in
        go (0, [])
      end

  fun setReplCallback (env : runtime_env, cbOpt : (string * PlTerm.term list -> WamInterp.builtin_result) option) : unit =
    #replCallback env := cbOpt

  fun setStatsProvider (env : runtime_env, provOpt : (unit -> {inferences : int}) option) : unit =
    #statsProvider env := provOpt

  fun setPortrayCallback (env : runtime_env, cbOpt : (PlTerm.term -> string option) option) : unit =
    #portrayCallback env := cbOpt

  fun portrayTerm (env : runtime_env, t : PlTerm.term) : string option =
    case !(#portrayCallback env) of
      SOME f => f t
    | NONE => NONE

  fun setProtocolWriter (env : runtime_env, wOpt : (string -> unit) option) : unit =
    #protocolWriter env := wOpt

  fun isProtocolActive (env : runtime_env) : bool =
    Option.isSome (!(#protocolWriter env)) orelse Option.isSome (!(#protocolOut env))

  fun closeProtocol (env : runtime_env) : unit =
    case !(#protocolOut env) of
      NONE => ()
    | SOME out =>
        (#protocolOut env := NONE;
         (TextIO.flushOut out; TextIO.closeOut out) handle _ => ())

  fun protocolWrite (env : runtime_env, text : string) : unit =
    case !(#protocolWriter env) of
      SOME w => w (stripAnsi text)
    | NONE =>
        (case !(#protocolOut env) of
           SOME out =>
             let val clean = stripAnsi text in
               (TextIO.output (out, clean); TextIO.flushOut out) handle _ => ()
             end
         | NONE => ())

  fun mirrorProtocol (env : runtime_env, sid : PlIo.stream_id, text : string) : unit =
    if (sid = PlIo.userOutputId orelse sid = PlIo.userErrorId) andalso isProtocolActive env then
      protocolWrite (env, text)
    else ()

  (* ---- Flags (ISO 7.11 & 8.17 + SWI/REPL top-level flags) ---- *)

  fun dqToAtom PlLexer.DQCodes = "codes"
    | dqToAtom PlLexer.DQChars = "chars"
    | dqToAtom PlLexer.DQAtom = "atom"
    | dqToAtom PlLexer.DQSwiString = "string"

  fun bqToAtom PlLexer.BQCodes = "codes"
    | bqToAtom PlLexer.BQChars = "chars"
    | bqToAtom PlLexer.BQAtom = "atom"
    | bqToAtom PlLexer.BQString = "string"

  fun ocToAtom PlTerm.OccursFalse = "false"
    | ocToAtom PlTerm.OccursTrue = "true"
    | ocToAtom PlTerm.OccursError = "error"

  fun lookupExtraFlag (env : runtime_env, name : string) : PlTerm.term option =
    case List.find (fn (k, _) => k = name) (!(#extraFlags env)) of
      SOME (_, v) => SOME (PlTerm.copyTerm (#term env) v)
    | NONE => NONE

  fun storeExtraFlag (env : runtime_env, name : string, v : PlTerm.term) : unit =
    let
      val vCopy = PlTerm.copyTerm (#term env) v
      val filtered = List.filter (fn (k, _) => k <> name) (!(#extraFlags env))
    in
      #extraFlags env := (name, vCopy) :: filtered
    end

  fun defaultReplWriteOpts (st : PlTerm.state) : PlTerm.term =
    PlTerm.makeList [
      str1 (st, "quoted", atomT (st, "true")),
      str1 (st, "portray", atomT (st, "true")),
      str1 (st, "max_depth", PlTerm.Int (IntInf.fromInt 10)),
      str1 (st, "spacing", atomT (st, "next_argument"))
    ]

  fun validateWriteOptsList (st : PlTerm.state, optsTerm : PlTerm.term, ctx : string) : unit =
    let
      val items = listToSml (st, optsTerm, ctx)
      fun checkBool (t, item) =
        case #2 (expectAtom (st, t, ctx)) of
          "true" => ()
        | "false" => ()
        | _ => errDomain (st, "flag_value", item, ctx)
      fun checkOne item =
        case compoundParts (st, item) of
          SOME (_, "quoted", 1, [a]) => checkBool (a, item)
        | SOME (_, "ignore_ops", 1, [a]) => checkBool (a, item)
        | SOME (_, "numbervars", 1, [a]) => checkBool (a, item)
        | SOME (_, "portray", 1, [a]) => checkBool (a, item)
        | SOME (_, "max_depth", 1, [a]) =>
            let val d = expectSmallInt (st, a, ctx) in
              if d < 0 then errDomain (st, "flag_value", item, ctx) else ()
            end
        | SOME (_, "spacing", 1, [a]) =>
            (case #2 (expectAtom (st, a, ctx)) of
               "standard" => ()
             | "next_argument" => ()
             | _ => errDomain (st, "flag_value", item, ctx))
        | SOME (_, "variable_names", 1, [a]) =>
            ignore (listToSml (st, a, ctx))
        | _ =>
            (case PlTerm.deref item of
               PlTerm.Var _ => errInst (st, ctx)
             | _ => errDomain (st, "flag_value", item, ctx))
    in
      List.app checkOne items
    end

  fun getFlag (env : runtime_env, name : string) : PlTerm.term option =
    let
      val st = #term env
      fun extraOr defaultFn =
        case lookupExtraFlag (env, name) of
          SOME v => SOME v
        | NONE => SOME (defaultFn ())
    in
      case name of
        "bounded" => SOME (atomT (st, "false"))
      | "max_arity" => SOME (atomT (st, "unbounded"))
      | "integer_rounding_function" => SOME (atomT (st, "toward_zero"))
      | "double_quotes" => SOME (atomT (st, dqToAtom (!(#doubleQuotes env))))
      | "back_quotes" => SOME (atomT (st, bqToAtom (!(#backQuotes env))))
      | "occurs_check" => SOME (atomT (st, ocToAtom (PlTerm.occursCheck st)))
      | "character_escapes" => SOME (atomT (st, if !(#characterEscapes env) then "true" else "false"))
      | "char_conversion" => SOME (atomT (st, if !(#charConversion env) then "on" else "off"))
      | "unknown" => SOME (atomT (st, !(#unknown env)))
      | "debug" => SOME (atomT (st, if !(#debug env) then "on" else "off"))
      | "prefer_rationals" =>
          if hasExtension (env, "rationals") then
            SOME (atomT (st, if !(#preferRationals env) then "true" else "false"))
          else NONE
      | "rational_syntax" =>
          if hasExtension (env, "rationals") then SOME (atomT (st, "natural"))
          else NONE
      | "rprolog_extensions" =>
          SOME (PlTerm.makeList (List.map (fn e => atomT (st, e)) (!(#extensions env))))
      | "answer_write_options" => extraOr (fn () => defaultReplWriteOpts st)
      | "debugger_write_options" => extraOr (fn () => defaultReplWriteOpts st)
      | "toplevel_prompt" => extraOr (fn () => atomT (st, "~m~d~l~! ?- "))
      | "toplevel_print_anon" => extraOr (fn () => atomT (st, "true"))
      | "toplevel_print_factorized" => extraOr (fn () => atomT (st, "false"))
      | "toplevel_list_wfs_residual_program" => extraOr (fn () => atomT (st, "true"))
      | "toplevel_var_size" => extraOr (fn () => PlTerm.Int (IntInf.fromInt 1000))
      | "toplevel_bindings" => extraOr (fn () => atomT (st, "true"))
      | "rprolog_keys" => extraOr (fn () => atomT (st, "emacs"))
      | "color_term" => extraOr (fn () => atomT (st, "true"))
      | _ => NONE
    end

  fun setFlag (env : runtime_env, name : string, valTerm : PlTerm.term) : unit =
    let
      val st = #term env
      val v = PlTerm.deref valTerm
      val () = case v of PlTerm.Var _ => errInst (st, "set_prolog_flag/2") | _ => ()
      fun badVal () =
        errDomain (st, "flag_value", str2 (st, "+", atomT (st, name), v), "set_prolog_flag/2")
      fun atomVal () =
        case v of
          PlTerm.Atom aid => atomStr (st, aid)
        | _ => badVal ()
      fun setBoolExtra () =
        case atomVal () of
          "true" => storeExtraFlag (env, name, atomT (st, "true"))
        | "false" => storeExtraFlag (env, name, atomT (st, "false"))
        | _ => badVal ()
    in
      case name of
        "bounded" => errPerm (st, "modify", "flag", atomT (st, name), "set_prolog_flag/2")
      | "max_arity" => errPerm (st, "modify", "flag", atomT (st, name), "set_prolog_flag/2")
      | "integer_rounding_function" => errPerm (st, "modify", "flag", atomT (st, name), "set_prolog_flag/2")
      | "rprolog_extensions" => errPerm (st, "modify", "flag", atomT (st, name), "set_prolog_flag/2")
      | "rational_syntax" =>
          if hasExtension (env, "rationals") then
            errPerm (st, "modify", "flag", atomT (st, name), "set_prolog_flag/2")
          else errDomain (st, "prolog_flag", atomT (st, name), "set_prolog_flag/2")
      | "double_quotes" =>
          (case atomVal () of
             "codes" => #doubleQuotes env := PlLexer.DQCodes
           | "chars" => #doubleQuotes env := PlLexer.DQChars
           | "atom" => #doubleQuotes env := PlLexer.DQAtom
           | "string" =>
               if hasExtension (env, "swi-strings") then #doubleQuotes env := PlLexer.DQSwiString
               else badVal ()
           | _ => badVal ())
      | "back_quotes" =>
          (case atomVal () of
             "codes" => #backQuotes env := PlLexer.BQCodes
           | "chars" => #backQuotes env := PlLexer.BQChars
           | "atom" => #backQuotes env := PlLexer.BQAtom
           | "string" =>
               if hasExtension (env, "swi-strings") then #backQuotes env := PlLexer.BQString
               else badVal ()
           | _ => badVal ())
      | "occurs_check" =>
          (case atomVal () of
             "false" => PlTerm.setOccursCheck (st, PlTerm.OccursFalse)
           | "true" => PlTerm.setOccursCheck (st, PlTerm.OccursTrue)
           | "error" => PlTerm.setOccursCheck (st, PlTerm.OccursError)
           | _ => badVal ())
      | "character_escapes" =>
          (case atomVal () of
             "true" => #characterEscapes env := true
           | "false" => #characterEscapes env := false
           | _ => badVal ())
      | "char_conversion" =>
          (case atomVal () of
             "on" => #charConversion env := true
           | "off" => #charConversion env := false
           | _ => badVal ())
      | "unknown" =>
          (case atomVal () of
             "error" => #unknown env := "error"
           | "fail" => #unknown env := "fail"
           | "warning" => #unknown env := "warning"
           | _ => badVal ())
      | "debug" =>
          (case atomVal () of
             "on" => #debug env := true
           | "off" => #debug env := false
           | "true" => if not (!(#strictIso env)) then #debug env := true else badVal ()
           | "false" => if not (!(#strictIso env)) then #debug env := false else badVal ()
           | _ => badVal ())
      | "prefer_rationals" =>
          if not (hasExtension (env, "rationals")) then
            errDomain (st, "prolog_flag", atomT (st, name), "set_prolog_flag/2")
          else
            (case atomVal () of
               "true" => #preferRationals env := true
             | "false" => #preferRationals env := false
             | _ => badVal ())
      | "answer_write_options" =>
          (validateWriteOptsList (st, v, "set_prolog_flag/2");
           storeExtraFlag (env, name, v))
      | "debugger_write_options" =>
          (validateWriteOptsList (st, v, "set_prolog_flag/2");
           storeExtraFlag (env, name, v))
      | "toplevel_prompt" =>
          (case v of
             PlTerm.Atom _ => storeExtraFlag (env, name, v)
           | PlTerm.String s => storeExtraFlag (env, name, atomT (st, s))
           | _ => badVal ())
      | "toplevel_print_anon" => setBoolExtra ()
      | "toplevel_print_factorized" => setBoolExtra ()
      | "toplevel_list_wfs_residual_program" => setBoolExtra ()
      | "toplevel_bindings" => setBoolExtra ()
      | "color_term" => setBoolExtra ()
      | "toplevel_var_size" =>
          (case v of
             PlTerm.Int z =>
               if IntInf.>= (z, z0) then storeExtraFlag (env, name, v)
               else badVal ()
           | _ => badVal ())
      | "rprolog_keys" =>
          (case atomVal () of
             "emacs" => storeExtraFlag (env, name, atomT (st, "emacs"))
           | "vi" => storeExtraFlag (env, name, atomT (st, "vi"))
           | _ => badVal ())
      | _ => errDomain (st, "prolog_flag", atomT (st, name), "set_prolog_flag/2")
    end

  fun allFlags (env : runtime_env) : (string * PlTerm.term) list =
    let
      val names = [
        "answer_write_options", "back_quotes", "bounded",
        "char_conversion", "character_escapes", "color_term",
        "debug", "debugger_write_options", "double_quotes",
        "integer_rounding_function", "max_arity", "occurs_check",
        "prefer_rationals", "rational_syntax",
        "rprolog_extensions", "rprolog_keys",
        "toplevel_bindings", "toplevel_list_wfs_residual_program",
        "toplevel_print_anon", "toplevel_print_factorized",
        "toplevel_prompt", "toplevel_var_size", "unknown"
      ]
    in
      List.mapPartial (fn nm =>
        case getFlag (env, nm) of
          SOME v => SOME (nm, v)
        | NONE => NONE) names
    end

  (* ---- Dict mutation trail ---- *)

  fun dictTrailMark (env : runtime_env) : int = List.length (!(#dictTrail env))

  fun dictTrailUndo (env : runtime_env, target : int) : unit =
    let
      fun loop () =
        if List.length (!(#dictTrail env)) <= target then ()
        else
          case !(#dictTrail env) of
            [] => ()
          | (cell, old) :: rest =>
              (#dictTrail env := rest;
               cell := old;
               loop ())
    in
      loop ()
    end

  fun solverTrailHooks (env : runtime_env) : {mark : unit -> int, restore : int -> unit} =
    let
      val snaps : (PlSolvers.mark * int) option array ref = ref (Array.array (32, NONE))
      val count = ref 0
      fun grow needed =
        let
          val old = !snaps
          val n = Array.length old
        in
          if needed < n then ()
          else
            let
              fun nextCap c = if needed < c then c else nextCap (c * 2)
              val sz = nextCap (if n < 32 then 32 else n)
              val next = Array.array (sz, NONE)
              fun cp i =
                if i >= n then ()
                else (Array.update (next, i, Array.sub (old, i)); cp (i + 1))
            in
              cp 0;
              snaps := next
            end
        end
      fun mark () =
        let
          val id = !count
          val () = count := id + 1
          val () = grow id
          val sm = PlSolvers.checkpointAll (#solvers env)
          val dm = dictTrailMark env
        in
          Array.update (!snaps, id, SOME (sm, dm));
          id
        end
      fun restore id =
        let val arr = !snaps in
          if id < 0 orelse id >= !count then ()
          else
            case Array.sub (arr, id) of
              SOME (sm, dm) =>
                (PlSolvers.restoreAll (#solvers env, sm);
                 dictTrailUndo (env, dm);
                 count := id)
            | NONE => ()
        end
    in
      {mark = mark, restore = restore}
    end

  (* ---- Sorting helpers (deterministic merge sort) ---- *)

  fun sortTerms (st : PlTerm.state, xs : PlTerm.term list) : PlTerm.term list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            case PlTerm.termCompare st (x, y) of
              LESS => x :: merge (xs, y :: ys)
            | EQUAL => x :: merge (xs, ys)
            | GREATER => y :: merge (x :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              fun split ([], a, b) = (a, b)
                | split (x :: r, a, b) = split (r, b, x :: a)
              val (l, r) = split (ls, [], [])
            in
              merge (msort l, msort r)
            end
    in
      msort xs
    end

  fun keysortPairs (st : PlTerm.state, pairs : (PlTerm.term * PlTerm.term) list)
                   : (PlTerm.term * PlTerm.term) list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge ((p1 as (k1, _)) :: xs, (p2 as (k2, _)) :: ys) =
            (* Stable: preserve left-to-right order on equal keys *)
            if PlTerm.termCompare st (k1, k2) <> GREATER then p1 :: merge (xs, p2 :: ys)
            else p2 :: merge (p1 :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              val n = List.length ls
              val half = n div 2
              val left = List.take (ls, half)
              val right = List.drop (ls, half)
            in
              merge (msort left, msort right)
            end
    in
      msort pairs
    end

  (* ---- ISO TC2 8.2.4 subsumes_term/2 (cycle-safe, freezes Specific vars) ---- *)

  fun derefLastVar (t : PlTerm.term) : PlTerm.term =
    case t of
      PlTerm.Var cell =>
        (case !cell of
           PlTerm.Bound (v as PlTerm.Var _) => derefLastVar v
         | _ => t)
    | _ => t

  fun checkPartialList (st : PlTerm.state, t : PlTerm.term, ctx : string) : unit =
    let
      val saved : (PlTerm.binding ref * PlTerm.binding) list ref = ref []
      fun restoreAll [] = ()
        | restoreAll ((c, b) :: rest) = (c := b; restoreAll rest)
      fun walk cur =
        case derefLastVar cur of
          PlTerm.Var cell =>
            (case !cell of
               PlTerm.Unbound (_, ~1, _) => false
             | PlTerm.Unbound _ => true
             | old as PlTerm.Bound inner =>
                 (saved := (cell, old) :: !saved;
                  cell := PlTerm.Unbound (~1, ~1, PlTerm.AttrNil);
                  walk inner))
        | PlTerm.Atom aid => aid = PlTerm.atomNil
        | PlTerm.List (_, tl) => walk tl
        | _ => false
      val ok = (walk t) handle ex => (restoreAll (!saved); raise ex)
      val () = restoreAll (!saved)
    in
      if ok then () else errType (st, "list", t, ctx)
    end

  fun subsumesTerm (st : PlTerm.state, general : PlTerm.term, specific : PlTerm.term) : bool =
    let
      (* Freeze all unbound variables of `specific` to unique sentinel blobs
         Blob (~99, idx), keeping variables outside `specific` as fresh vars
         shared consistently across the copy of `(general, specific)`. *)
      val specCells : (PlTerm.binding ref * PlTerm.term) list ref = ref []
      val nextSpecId = ref 0
      val specVars = PlTerm.termVariables specific
      val () =
        List.app (fn vt =>
          case PlTerm.deref vt of
            PlTerm.Var cell =>
              let val id = !nextSpecId in
                nextSpecId := id + 1;
                specCells := (cell, PlTerm.Blob (~99, id)) :: !specCells
              end
          | _ => ()) specVars

      fun lookupCell (cell, ls) =
        case ls of
          [] => NONE
        | (c, t) :: rest => if c = cell then SOME t else lookupCell (cell, rest)

      val genCells : (PlTerm.binding ref * PlTerm.term) list ref = ref []
      val saved : (PlTerm.binding ref * PlTerm.binding) list ref = ref []
      val cycleMap : (int * PlTerm.term) list ref = ref []

      fun restoreAll [] = ()
        | restoreAll ((c, b) :: rest) = (c := b; restoreAll rest)

      fun cloneFrozen (t : PlTerm.term) : PlTerm.term =
        case derefLastVar t of
          PlTerm.Var cell =>
            (case !cell of
               PlTerm.Unbound (idx, ~1, _) =>
                 (case List.find (fn (i, _) => i = idx) (!cycleMap) of
                    SOME (_, placeholder) => placeholder
                  | NONE => PlTerm.freshVar st)
             | PlTerm.Unbound _ =>
                 (case lookupCell (cell, !specCells) of
                    SOME sentinel => sentinel
                  | NONE =>
                      (case lookupCell (cell, !genCells) of
                         SOME fv => fv
                       | NONE =>
                           let val fv = PlTerm.freshVar st in
                             genCells := (cell, fv) :: !genCells;
                             fv
                           end))
             | old as PlTerm.Bound inner =>
                 let
                   val idx = List.length (!saved)
                   val placeholder = PlTerm.freshVar st
                   val () = saved := (cell, old) :: !saved
                   val () = cycleMap := (idx, placeholder) :: !cycleMap
                   val () = cell := PlTerm.Unbound (idx, ~1, PlTerm.AttrNil)
                   val cloned = cloneFrozen inner
                   val () = cell := old
                   val () =
                     case placeholder of
                       PlTerm.Var pc => pc := PlTerm.Bound cloned
                     | _ => ()
                 in
                   cloned
                 end)
        | PlTerm.List (h, tl) => PlTerm.List (cloneFrozen h, cloneFrozen tl)
        | PlTerm.Str1 (fid, a1) => PlTerm.Str1 (fid, cloneFrozen a1)
        | PlTerm.Str2 (fid, a1, a2) => PlTerm.Str2 (fid, cloneFrozen a1, cloneFrozen a2)
        | PlTerm.Str3 (fid, a1, a2, a3) => PlTerm.Str3 (fid, cloneFrozen a1, cloneFrozen a2, cloneFrozen a3)
        | PlTerm.Str (fid, args) => PlTerm.Str (fid, Vector.map cloneFrozen args)
        | PlTerm.Dict (tag, kvsRef) =>
            PlTerm.Dict (cloneFrozen tag, ref (Vector.map (fn (k, v) => (k, cloneFrozen v)) (!kvsRef)))
        | atomic => atomic

      val (gClone, sClone) =
        ((cloneFrozen general, cloneFrozen specific))
        handle ex => (restoreAll (!saved); raise ex)
      val () = restoreAll (!saved)
      val mark = PlTerm.trailMark st
      val _ = PlTerm.bumpCpGen st
      val res = PlTerm.unify st (gClone, sClone)
      val () = PlTerm.trailUndo st mark
      val () = PlTerm.clearWakeups st
    in
      res = PlTerm.UnifyOk
    end

  (* ---- Number <-> String formatting/parsing (ISO 8.16.7-8) ---- *)

  fun fmtIntInf (z : IntInf.int) : string =
    let val s = IntInf.toString z in
      if String.size s > 0 andalso String.sub (s, 0) = #"~" then
        "-" ^ String.extract (s, 1, NONE)
      else s
    end

  fun fmtReal (r : real) : string =
    let
      val raw = Real.toString r
      val norm =
        String.translate (fn #"~" => "-" | #"E" => "e" | c => String.str c) raw
      val hasDotOrExp =
        CharVector.exists (fn c => c = #"." orelse c = #"e") norm
    in
      if hasDotOrExp then norm else norm ^ ".0"
    end

  fun numberToString (env : runtime_env, t : PlTerm.term, ctx : string) : string =
    case PlTerm.deref t of
      PlTerm.Int z => fmtIntInf z
    | PlTerm.Float r => fmtReal r
    | PlTerm.Rat (p, q) =>
        if hasExtension (env, "rationals") then fmtIntInf p ^ "r" ^ fmtIntInf q
        else errType (#term env, "number", t, ctx)
    | other => errType (#term env, "number", other, ctx)

  fun parseNumberString (env : runtime_env, s : string, ctx : string) : PlTerm.term =
    let
      val st = #term env
      val pSt = parserState env
      val ast =
        PlParser.parseTerm (pSt, "<number>", s ^ " .")
        handle PlSource.SyntaxError {kind, ...} => errSyntax (st, kind, ctx)
    in
      case ast of
        PlAst.Int (z, _) => PlTerm.Int z
      | PlAst.Float (r, _) => PlTerm.Float r
      | PlAst.Rat ((p, q), _) =>
          if hasExtension (env, "rationals") then
            let val r = Rational.make (p, q) in
              if Rational.isInt r then PlTerm.Int (Rational.num r)
              else PlTerm.Rat (Rational.num r, Rational.den r)
            end
          else errSyntax (st, "number", ctx)
      | _ => errSyntax (st, "number", ctx)
    end

  (* ---- Unicode code-point helpers for atom/string builtins ---- *)

  fun cpsToString (st : PlTerm.state, cps : int list, ctx : string) : string =
    let
      val encoded =
        List.map (fn cp =>
          if Utf8.isScalar cp then Utf8.encode cp
          else errRep (st, "character_code", ctx)) cps
    in
      String.concat encoded
    end

  fun parseCharList (st : PlTerm.state, t : PlTerm.term, ctx : string) : string =
    let
      val elems = listToSml (st, t, ctx)
      val parts =
        List.map (fn e =>
          case PlTerm.deref e of
            PlTerm.Var _ => errInst (st, ctx)
          | PlTerm.Atom aid =>
              let val s = atomStr (st, aid) in
                case Utf8.decode (s, 0) of
                  SOME (_, w) => if w = String.size s then s else errType (st, "character", e, ctx)
                | NONE => errType (st, "character", e, ctx)
              end
          | other => errType (st, "character", other, ctx)) elems
    in
      String.concat parts
    end

  fun parseCodeList (st : PlTerm.state, t : PlTerm.term, ctx : string) : string =
    let
      val elems = listToSml (st, t, ctx)
      val cps =
        List.map (fn e =>
          case PlTerm.deref e of
            PlTerm.Var _ => errInst (st, ctx)
          | PlTerm.Int z =>
              let val cp = IntInf.toInt z handle Overflow => ~1 in
                if Utf8.isScalar cp then cp
                else errRep (st, "character_code", ctx)
              end
          | other => errType (st, "integer", other, ctx)) elems
    in
      cpsToString (st, cps, ctx)
    end

  fun stringToCharTerms (st : PlTerm.state, s : string) : PlTerm.term =
    PlTerm.makeList (List.map (fn cp => atomT (st, Utf8.encode cp)) (Utf8.explode s))

  fun stringToCodeTerms (s : string) : PlTerm.term =
    PlTerm.makeList (List.map (fn cp => PlTerm.Int (IntInf.fromInt cp)) (Utf8.explode s))

  fun sliceCps (cps : int vector, start : int, len : int) : string =
    let
      fun go (i, acc) =
        if i >= start + len then String.concat (List.rev acc)
        else go (i + 1, Utf8.encode (Vector.sub (cps, i)) :: acc)
    in
      go (start, [])
    end

  (* ---- Stream option parsers ---- *)

  fun parseOpenOpts (st : PlTerm.state, optsTerm : PlTerm.term) : PlIo.open_opts =
    let
      val items = listToSml (st, optsTerm, "open/4")
      fun step (item, acc : PlIo.open_opts) =
        case compoundParts (st, item) of
          SOME (_, "type", 1, [a]) =>
            (case #2 (expectAtom (st, a, "open/4")) of
               "text" => {streamType = PlIo.TypeText, alias = #alias acc, eofAction = #eofAction acc, reposition = #reposition acc}
             | "binary" => {streamType = PlIo.TypeBinary, alias = #alias acc, eofAction = #eofAction acc, reposition = #reposition acc}
             | _ => errDomain (st, "stream_option", item, "open/4"))
        | SOME (_, "alias", 1, [a]) =>
            let val (_, nm) = expectAtom (st, a, "open/4") in
              {streamType = #streamType acc, alias = SOME nm, eofAction = #eofAction acc, reposition = #reposition acc}
            end
        | SOME (_, "eof_action", 1, [a]) =>
            (case #2 (expectAtom (st, a, "open/4")) of
               "error" => {streamType = #streamType acc, alias = #alias acc, eofAction = PlIo.EofError, reposition = #reposition acc}
             | "eof_code" => {streamType = #streamType acc, alias = #alias acc, eofAction = PlIo.EofCode, reposition = #reposition acc}
             | "reset" => {streamType = #streamType acc, alias = #alias acc, eofAction = PlIo.EofReset, reposition = #reposition acc}
             | _ => errDomain (st, "stream_option", item, "open/4"))
        | SOME (_, "reposition", 1, [a]) =>
            (case #2 (expectAtom (st, a, "open/4")) of
               "true" => {streamType = #streamType acc, alias = #alias acc, eofAction = #eofAction acc, reposition = true}
             | "false" => {streamType = #streamType acc, alias = #alias acc, eofAction = #eofAction acc, reposition = false}
             | _ => errDomain (st, "stream_option", item, "open/4"))
        | _ =>
            (case PlTerm.deref item of
               PlTerm.Var _ => errInst (st, "open/4")
             | _ => errDomain (st, "stream_option", item, "open/4"))
    in
      List.foldl step PlIo.defaultOpenOpts items
    end

  fun parseWriteOptsEx (env : runtime_env, optsTerm : PlTerm.term) : PlIo.write_opts * bool =
    let
      val st = #term env
      val items = listToSml (st, optsTerm, "write_term/3")
      val base : PlIo.write_opts * bool = ({
        quoted = false,
        ignoreOps = false,
        numbervars = false,
        maxDepth = NONE,
        variableNames = [],
        opTable = !(#ops env)
      }, false)
      fun parseBool (t, item) =
        case #2 (expectAtom (st, t, "write_term/3")) of
          "true" => true
        | "false" => false
        | _ => errDomain (st, "write_option", item, "write_term/3")
      fun parseVarNames t =
        List.map (fn p =>
          case compoundParts (st, p) of
            SOME (_, "=", 2, [nmT, varT]) => (#2 (expectAtom (st, nmT, "write_term/3")), varT)
          | _ => errDomain (st, "write_option", t, "write_term/3")) (listToSml (st, t, "write_term/3"))
      fun step (item, (acc : PlIo.write_opts, usePortray : bool)) =
        case compoundParts (st, item) of
          SOME (_, "quoted", 1, [a]) =>
            ({quoted = parseBool (a, item), ignoreOps = #ignoreOps acc, numbervars = #numbervars acc,
              maxDepth = #maxDepth acc, variableNames = #variableNames acc, opTable = #opTable acc}, usePortray)
        | SOME (_, "ignore_ops", 1, [a]) =>
            ({quoted = #quoted acc, ignoreOps = parseBool (a, item), numbervars = #numbervars acc,
              maxDepth = #maxDepth acc, variableNames = #variableNames acc, opTable = #opTable acc}, usePortray)
        | SOME (_, "numbervars", 1, [a]) =>
            ({quoted = #quoted acc, ignoreOps = #ignoreOps acc, numbervars = parseBool (a, item),
              maxDepth = #maxDepth acc, variableNames = #variableNames acc, opTable = #opTable acc}, usePortray)
        | SOME (_, "max_depth", 1, [a]) =>
            let val d = expectSmallInt (st, a, "write_term/3") in
              if d < 0 then errDomain (st, "write_option", item, "write_term/3")
              else
                ({quoted = #quoted acc, ignoreOps = #ignoreOps acc, numbervars = #numbervars acc,
                  maxDepth = if d = 0 then NONE else SOME d,
                  variableNames = #variableNames acc, opTable = #opTable acc}, usePortray)
            end
        | SOME (_, "variable_names", 1, [a]) =>
            ({quoted = #quoted acc, ignoreOps = #ignoreOps acc, numbervars = #numbervars acc,
              maxDepth = #maxDepth acc, variableNames = parseVarNames a, opTable = #opTable acc}, usePortray)
        | SOME (_, "portray", 1, [a]) =>
            (acc, parseBool (a, item))
        | SOME (_, "spacing", 1, [a]) =>
            (case #2 (expectAtom (st, a, "write_term/3")) of
               "standard" => (acc, usePortray)
             | "next_argument" => (acc, usePortray)
             | _ => errDomain (st, "write_option", item, "write_term/3"))
        | _ =>
            (case PlTerm.deref item of
               PlTerm.Var _ => errInst (st, "write_term/3")
             | _ => errDomain (st, "write_option", item, "write_term/3"))
    in
      List.foldl step base items
    end

  fun parseWriteOpts (env : runtime_env, optsTerm : PlTerm.term) : PlIo.write_opts =
    #1 (parseWriteOptsEx (env, optsTerm))

  fun streamPropToTerm (st : PlTerm.state, prop : PlIo.stream_prop) : PlTerm.term =
    case prop of
      PlIo.PropFileName f => str1 (st, "file_name", atomT (st, f))
    | PlIo.PropMode PlIo.ModeRead => str1 (st, "mode", atomT (st, "read"))
    | PlIo.PropMode PlIo.ModeWrite => str1 (st, "mode", atomT (st, "write"))
    | PlIo.PropMode PlIo.ModeAppend => str1 (st, "mode", atomT (st, "append"))
    | PlIo.PropInput => atomT (st, "input")
    | PlIo.PropOutput => atomT (st, "output")
    | PlIo.PropAlias a => str1 (st, "alias", atomT (st, a))
    | PlIo.PropPosition pos => str1 (st, "position", PlIo.positionToTerm (st, pos))
    | PlIo.PropEndOfStream PlIo.EofNot => str1 (st, "end_of_stream", atomT (st, "not"))
    | PlIo.PropEndOfStream PlIo.EofAt => str1 (st, "end_of_stream", atomT (st, "at"))
    | PlIo.PropEndOfStream PlIo.EofPast => str1 (st, "end_of_stream", atomT (st, "past"))
    | PlIo.PropEofAction PlIo.EofError => str1 (st, "eof_action", atomT (st, "error"))
    | PlIo.PropEofAction PlIo.EofCode => str1 (st, "eof_action", atomT (st, "eof_code"))
    | PlIo.PropEofAction PlIo.EofReset => str1 (st, "eof_action", atomT (st, "reset"))
    | PlIo.PropReposition b => str1 (st, "reposition", atomT (st, if b then "true" else "false"))
    | PlIo.PropType PlIo.TypeText => str1 (st, "type", atomT (st, "text"))
    | PlIo.PropType PlIo.TypeBinary => str1 (st, "type", atomT (st, "binary"))

  (* ---- Clause and PI parsing helpers for PlDb ---- *)

  fun splitClause (st : PlTerm.state, modName : string, clauseTerm : PlTerm.term, ctx : string)
                  : Wam.pi * PlTerm.term * PlTerm.term =
    let
      fun stripMod (mCur, t) =
        case compoundParts (st, t) of
          SOME (_, ":", 2, [mT, inner]) => stripMod (#2 (expectAtom (st, mT, ctx)), inner)
        | _ => (mCur, t)
      val (m0, innerClause) = stripMod (modName, clauseTerm)
      val (rawHead, body) =
        case compoundParts (st, innerClause) of
          SOME (_, ":-", 2, [h, b]) => (h, b)
        | _ => (innerClause, PlTerm.Atom PlTerm.atomTrue)
      val (m, head) = stripMod (m0, rawHead)
      val (name, arity) =
        case PlTerm.deref head of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Atom aid => (atomStr (st, aid), 0)
        | other =>
            (case compoundParts (st, other) of
               SOME (_, nm, ar, _) => (nm, ar)
             | NONE => errType (st, "callable", other, ctx))
    in
      ({module = m, name = name, arity = arity}, head, body)
    end

  fun parsePi (st : PlTerm.state, defaultMod : string, piTerm : PlTerm.term, ctx : string) : Wam.pi =
    let
      val (m, inner) =
        case compoundParts (st, piTerm) of
          SOME (_, ":", 2, [mT, p]) => (#2 (expectAtom (st, mT, ctx)), p)
        | _ => (defaultMod, piTerm)
    in
      case compoundParts (st, inner) of
        SOME (_, "/", 2, [nT, aT]) =>
          let
            val (_, nm) = expectAtom (st, nT, ctx)
            val ar = expectSmallInt (st, aT, ctx)
          in
            if ar < 0 then errDomain (st, "not_less_than_zero", aT, ctx)
            else {module = m, name = nm, arity = ar}
          end
      | _ =>
          (case PlTerm.deref inner of
             PlTerm.Var _ => errInst (st, ctx)
           | other => errType (st, "predicate_indicator", other, ctx))
    end

  fun piToTerm (st : PlTerm.state, pi : Wam.pi) : PlTerm.term =
    let
      val base = str2 (st, "/", atomT (st, #name pi), PlTerm.Int (IntInf.fromInt (#arity pi)))
    in
      if #module pi = "user" orelse #module pi = "" then base
      else str2 (st, ":", atomT (st, #module pi), base)
    end

  fun propToTerm (st : PlTerm.state, pr : PlDb.pred_prop) : PlTerm.term =
    case pr of
      PlDb.PropDynamic => atomT (st, "dynamic")
    | PlDb.PropStatic => atomT (st, "static")
    | PlDb.PropMultifile => atomT (st, "multifile")
    | PlDb.PropDiscontiguous => atomT (st, "discontiguous")
    | PlDb.PropBuiltIn => atomT (st, "built_in")
    | PlDb.PropIncremental => atomT (st, "incremental")
    | PlDb.PropTabled => atomT (st, "tabled")
    | PlDb.PropExported => atomT (st, "exported")
    | PlDb.PropImportedFrom m => str1 (st, "imported_from", atomT (st, m))
    | PlDb.PropMetaPredicate spec => str1 (st, "meta_predicate", PlTerm.copyTerm st spec)

  fun termToProp (st : PlTerm.state, t : PlTerm.term) : PlDb.pred_prop option =
    case PlTerm.deref t of
      PlTerm.Atom aid =>
        (case PlTerm.atomName (PlTerm.atoms st, aid) of
           "dynamic" => SOME PlDb.PropDynamic
         | "static" => SOME PlDb.PropStatic
         | "multifile" => SOME PlDb.PropMultifile
         | "discontiguous" => SOME PlDb.PropDiscontiguous
         | "built_in" => SOME PlDb.PropBuiltIn
         | "incremental" => SOME PlDb.PropIncremental
         | "tabled" => SOME PlDb.PropTabled
         | "exported" => SOME PlDb.PropExported
         | _ => NONE)
    | PlTerm.Str1 (fid, a1) =>
        let
          val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid)
          val nm = PlTerm.atomName (PlTerm.atoms st, aid)
        in
          if nm = "imported_from" then
            (case PlTerm.deref a1 of
               PlTerm.Atom mId => SOME (PlDb.PropImportedFrom (PlTerm.atomName (PlTerm.atoms st, mId)))
             | _ => NONE)
          else if nm = "meta_predicate" then
            SOME (PlDb.PropMetaPredicate (PlTerm.copyTerm st a1))
          else NONE
        end
    | _ => NONE

  (* ---- SWI-7 Dict helpers ---- *)

  fun sortDictPairs (pairs : (int * PlTerm.term) list) : (int * PlTerm.term) vector =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge ((k1, v1) :: xs, (k2, v2) :: ys) =
            if k1 < k2 then (k1, v1) :: merge (xs, (k2, v2) :: ys)
            else if k1 = k2 then (k2, v2) :: merge (xs, ys) (* later entry wins *)
            else (k2, v2) :: merge ((k1, v1) :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              val n = List.length ls
              val half = n div 2
            in
              merge (msort (List.take (ls, half)), msort (List.drop (ls, half)))
            end
    in
      Vector.fromList (msort pairs)
    end

  fun sortDictPairsByName (st : PlTerm.state, pairs : (int * PlTerm.term) list) : (int * PlTerm.term) list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge ((p1 as (k1, _)) :: xs, (p2 as (k2, _)) :: ys) =
            if String.compare (atomStr (st, k1), atomStr (st, k2)) <> GREATER then
              p1 :: merge (xs, p2 :: ys)
            else
              p2 :: merge (p1 :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              val n = List.length ls
              val half = n div 2
            in
              merge (msort (List.take (ls, half)), msort (List.drop (ls, half)))
            end
    in
      msort pairs
    end

  fun expectDict (st : PlTerm.state, t : PlTerm.term, ctx : string) : PlTerm.term * (int * PlTerm.term) vector =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (st, ctx)
    | PlTerm.Dict (tag, kvsRef) => (tag, !kvsRef)
    | other => errType (st, "dict", other, ctx)

  fun expectDictMut (st : PlTerm.state, t : PlTerm.term, ctx : string)
                    : PlTerm.term * (int * PlTerm.term) vector ref =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (st, ctx)
    | PlTerm.Dict (tag, kvsRef) => (tag, kvsRef)
    | other => errType (st, "dict", other, ctx)

  fun dictLookupKey (kvs : (int * PlTerm.term) vector, keyId : int) : PlTerm.term option =
    let
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (k, v) = Vector.sub (kvs, mid)
          in
            if k = keyId then SOME v
            else if keyId < k then bsearch (lo, mid - 1)
            else bsearch (mid + 1, hi)
          end
    in
      bsearch (0, Vector.length kvs - 1)
    end

  fun dictPutOne (kvs : (int * PlTerm.term) vector, keyId : int, v : PlTerm.term) : (int * PlTerm.term) vector =
    let
      val ls = Vector.foldr op :: [] kvs
      fun ins [] = [(keyId, v)]
        | ins ((k, old) :: rest) =
            if keyId < k then (keyId, v) :: (k, old) :: rest
            else if keyId = k then (keyId, v) :: rest
            else (k, old) :: ins rest
    in
      Vector.fromList (ins ls)
    end

  fun dictDeleteOne (kvs : (int * PlTerm.term) vector, keyId : int) : (PlTerm.term * (int * PlTerm.term) vector) option =
    let
      val ls = Vector.foldr op :: [] kvs
      fun del ([], _) = NONE
        | del ((k, v) :: rest, acc) =
            if k = keyId then SOME (v, Vector.fromList (List.rev acc @ rest))
            else del (rest, (k, v) :: acc)
    in
      del (ls, [])
    end

  fun parseDictData (st : PlTerm.state, dataTerm : PlTerm.term, ctx : string) : (int * PlTerm.term) list =
    case PlTerm.deref dataTerm of
      PlTerm.Dict (_, kvsRef) => Vector.foldr op :: [] (!kvsRef)
    | _ =>
        List.map (fn item =>
          case compoundParts (st, item) of
            SOME (_, ":", 2, [kT, vT]) => (#1 (expectAtom (st, kT, ctx)), vT)
          | SOME (_, "-", 2, [kT, vT]) => (#1 (expectAtom (st, kT, ctx)), vT)
          | SOME (_, "=", 2, [kT, vT]) => (#1 (expectAtom (st, kT, ctx)), vT)
          | _ => errDomain (st, "dict_pair", item, ctx)) (listToSml (st, dataTerm, ctx))

  (* ---- Attributed variable chain conversion ---- *)

  fun attrChainToTerm (st : PlTerm.state, attrs : PlTerm.attr_entry) : PlTerm.term =
    case attrs of
      PlTerm.AttrNil => PlTerm.Atom PlTerm.atomNil
    | PlTerm.AttrEntry (mid, aval, rest) =>
        str3 (st, "att", PlTerm.Atom mid, aval, attrChainToTerm (st, rest))

  fun termToAttrList (st : PlTerm.state, t : PlTerm.term, ctx : string) : (int * PlTerm.term) list =
    case PlTerm.deref t of
      PlTerm.Atom aid =>
        if aid = PlTerm.atomNil then []
        else errType (st, "list", t, ctx)
    | other =>
        (case compoundParts (st, other) of
           SOME (_, "att", 3, [mT, vT, restT]) =>
             let val (mid, _) = expectAtom (st, mT, ctx) in
               (mid, vT) :: termToAttrList (st, restT, ctx)
             end
         | _ => errType (st, "list", other, ctx))

  (* ---- Solver term decoding helpers ---- *)

  fun termToRat (st : PlTerm.state, t : PlTerm.term, ctx : string) : Rational.t =
    case PlTerm.deref t of
      PlTerm.Int z => Rational.fromIntInf z
    | PlTerm.Rat (p, q) =>
        (Rational.make (p, q) handle Rational.DivByZero => errDomain (st, "rational", t, ctx))
    | PlTerm.Float r =>
        (case Rational.fromRealExact r of
           SOME q => q
         | NONE => errDomain (st, "rational", t, ctx))
    | other =>
        (case compoundParts (st, other) of
           SOME (_, "rdiv", 2, [pT, qT]) =>
             Rational.make (expectInt (st, pT, ctx), expectInt (st, qT, ctx))
         | _ => errType (st, "rational", other, ctx))

  fun ratToTerm (q : Rational.t) : PlTerm.term =
    if Rational.isInt q then PlTerm.Int (Rational.num q)
    else PlTerm.Rat (Rational.num q, Rational.den q)

  fun termToReal (st : PlTerm.state, t : PlTerm.term, ctx : string) : real =
    case PlTerm.deref t of
      PlTerm.Float r => r
    | PlTerm.Int z => Rational.toReal (Rational.fromIntInf z)
    | PlTerm.Rat (p, q) => Rational.toReal (Rational.make (p, q))
    | other => errType (st, "number", other, ctx)

  fun parseSimplexRel (st : PlTerm.state, t : PlTerm.term, ctx : string) : RationalSimplex.rel =
    case #2 (expectAtom (st, t, ctx)) of
      "eq" => RationalSimplex.EQ
    | "=" => RationalSimplex.EQ
    | "le" => RationalSimplex.LE
    | "=<" => RationalSimplex.LE
    | "lt" => RationalSimplex.LT
    | "<" => RationalSimplex.LT
    | "ge" => RationalSimplex.GE
    | ">=" => RationalSimplex.GE
    | "gt" => RationalSimplex.GT
    | ">" => RationalSimplex.GT
    | _ => errDomain (st, "relation", t, ctx)

  fun parseFloatSimplexRel (st : PlTerm.state, t : PlTerm.term, ctx : string) : FloatSimplex.rel =
    case #2 (expectAtom (st, t, ctx)) of
      "eq" => FloatSimplex.EQ
    | "=" => FloatSimplex.EQ
    | "le" => FloatSimplex.LE
    | "=<" => FloatSimplex.LE
    | "lt" => FloatSimplex.LT
    | "<" => FloatSimplex.LT
    | "ge" => FloatSimplex.GE
    | ">=" => FloatSimplex.GE
    | "gt" => FloatSimplex.GT
    | ">" => FloatSimplex.GT
    | _ => errDomain (st, "relation", t, ctx)

  fun simplexRelToAtom RationalSimplex.EQ = "="
    | simplexRelToAtom RationalSimplex.LE = "=<"
    | simplexRelToAtom RationalSimplex.LT = "<"
    | simplexRelToAtom RationalSimplex.GE = ">="
    | simplexRelToAtom RationalSimplex.GT = ">"

  fun floatSimplexRelToAtom FloatSimplex.EQ = "="
    | floatSimplexRelToAtom FloatSimplex.LE = "=<"
    | floatSimplexRelToAtom FloatSimplex.LT = "<"
    | floatSimplexRelToAtom FloatSimplex.GE = ">="
    | floatSimplexRelToAtom FloatSimplex.GT = ">"

  fun parseRatLin (st : PlTerm.state, termsT : PlTerm.term, constT : PlTerm.term, ctx : string) : RationalSimplex.lin =
    let
      val pairs =
        List.map (fn p =>
          case compoundParts (st, p) of
            SOME (_, "-", 2, [vT, cT]) => (expectSmallInt (st, vT, ctx), termToRat (st, cT, ctx))
          | SOME (_, "*", 2, [cT, vT]) => (expectSmallInt (st, vT, ctx), termToRat (st, cT, ctx))
          | _ => errDomain (st, "linear_term", p, ctx)) (listToSml (st, termsT, ctx))
    in
      (pairs, termToRat (st, constT, ctx))
    end

  fun parseFloatLin (st : PlTerm.state, termsT : PlTerm.term, constT : PlTerm.term, ctx : string) : FloatSimplex.lin =
    let
      val pairs =
        List.map (fn p =>
          case compoundParts (st, p) of
            SOME (_, "-", 2, [vT, cT]) => (expectSmallInt (st, vT, ctx), termToReal (st, cT, ctx))
          | SOME (_, "*", 2, [cT, vT]) => (expectSmallInt (st, vT, ctx), termToReal (st, cT, ctx))
          | _ => errDomain (st, "linear_term", p, ctx)) (listToSml (st, termsT, ctx))
    in
      (pairs, termToReal (st, constT, ctx))
    end

  fun parseFdBound (st : PlTerm.state, t : PlTerm.term, ctx : string) : FdDomain.bound =
    case PlTerm.deref t of
      PlTerm.Int z => FdDomain.Finite z
    | PlTerm.Atom aid =>
        (case atomStr (st, aid) of
           "inf" => FdDomain.NegInf
         | "sup" => FdDomain.PosInf
         | _ => errDomain (st, "fd_bound", t, ctx))
    | other => errDomain (st, "fd_bound", other, ctx)

  fun fdBoundToTerm (st : PlTerm.state, b : FdDomain.bound) : PlTerm.term =
    case b of
      FdDomain.NegInf => atomT (st, "inf")
    | FdDomain.Finite z => PlTerm.Int z
    | FdDomain.PosInf => atomT (st, "sup")

  fun parseFdDomain (st : PlTerm.state, t : PlTerm.term, ctx : string) : FdDomain.t =
    case PlTerm.deref t of
      PlTerm.Int z => FdDomain.singleton z
    | PlTerm.Atom aid =>
        (case atomStr (st, aid) of
           "[]" => FdDomain.empty
         | "universal" => FdDomain.universal
         | _ => errDomain (st, "fd_domain", t, ctx))
    | PlTerm.List _ =>
        let
          val elems = listToSml (st, t, ctx)
          val ivs =
            List.map (fn e =>
              case compoundParts (st, e) of
                SOME (_, "..", 2, [lo, hi]) => (parseFdBound (st, lo, ctx), parseFdBound (st, hi, ctx))
              | SOME (_, "-", 2, [lo, hi]) => (parseFdBound (st, lo, ctx), parseFdBound (st, hi, ctx))
              | _ =>
                  let val z = expectInt (st, e, ctx) in (FdDomain.Finite z, FdDomain.Finite z) end) elems
        in
          FdDomain.fromIntervals ivs
        end
    | other =>
        (case compoundParts (st, other) of
           SOME (_, "..", 2, [lo, hi]) => FdDomain.interval (parseFdBound (st, lo, ctx), parseFdBound (st, hi, ctx))
         | SOME (_, "\\/", 2, [a, b]) => FdDomain.union (parseFdDomain (st, a, ctx), parseFdDomain (st, b, ctx))
         | _ => errDomain (st, "fd_domain", other, ctx))

  fun fdDomainToTerm (st : PlTerm.state, d : FdDomain.t) : PlTerm.term =
    PlTerm.makeList (List.map (fn (lo, hi) =>
      str2 (st, "..", fdBoundToTerm (st, lo), fdBoundToTerm (st, hi))) (FdDomain.intervals d))

  fun parseFdRel (st : PlTerm.state, t : PlTerm.term, ctx : string) : FdSolver.rel =
    case #2 (expectAtom (st, t, ctx)) of
      "eq" => FdSolver.Eq | "#=" => FdSolver.Eq | "=" => FdSolver.Eq
    | "neq" => FdSolver.Neq | "#\\=" => FdSolver.Neq
    | "lt" => FdSolver.Lt | "#<" => FdSolver.Lt | "<" => FdSolver.Lt
    | "le" => FdSolver.Le | "#=<" => FdSolver.Le | "=<" => FdSolver.Le
    | "gt" => FdSolver.Gt | "#>" => FdSolver.Gt | ">" => FdSolver.Gt
    | "ge" => FdSolver.Ge | "#>=" => FdSolver.Ge | ">=" => FdSolver.Ge
    | _ => errDomain (st, "fd_relation", t, ctx)

  fun parseFdLinearTerms (st : PlTerm.state, t : PlTerm.term, ctx : string) : (IntInf.int * FdSolver.var) list =
    List.map (fn p =>
      case compoundParts (st, p) of
        SOME (_, "*", 2, [cT, vT]) => (expectInt (st, cT, ctx), expectSmallInt (st, vT, ctx))
      | SOME (_, "-", 2, [cT, vT]) => (expectInt (st, cT, ctx), expectSmallInt (st, vT, ctx))
      | _ => errDomain (st, "fd_linear_term", p, ctx)) (listToSml (st, t, ctx))

  (* ---- Tabling encoding helpers ---- *)

  fun parseDelayList (st : PlTerm.state, t : PlTerm.term, ctx : string) : PlTabling.delay_lit list =
    List.map (fn d =>
      case compoundParts (st, d) of
        SOME (_, "pos", 2, [eT, aT]) => PlTabling.PosDelay (expectSmallInt (st, eT, ctx), expectSmallInt (st, aT, ctx))
      | SOME (_, "neg", 1, [eT]) => PlTabling.NegDelay (expectSmallInt (st, eT, ctx))
      | _ => errDomain (st, "delay_literal", d, ctx)) (listToSml (st, t, ctx))

  fun delayLitToTerm (st : PlTerm.state, lit : PlTabling.delay_lit) : PlTerm.term =
    case lit of
      PlTabling.PosDelay (e, a) =>
        str2 (st, "pos", PlTerm.Int (IntInf.fromInt e), PlTerm.Int (IntInf.fromInt a))
    | PlTabling.NegDelay e =>
        str1 (st, "neg", PlTerm.Int (IntInf.fromInt e))

  fun delayListsToTerm (st : PlTerm.state, dls : PlTabling.delay_lit list list) : PlTerm.term =
    PlTerm.makeList (List.map (fn dl =>
      PlTerm.makeList (List.map (fn l => delayLitToTerm (st, l)) dl)) dls)

  fun parseSubsumption (st : PlTerm.state, t : PlTerm.term, ctx : string) : PlTabling.subsumption =
    case PlTerm.deref t of
      PlTerm.Atom aid =>
        (case atomStr (st, aid) of
           "variant" => PlTabling.SubVariant
         | "min" => PlTabling.SubMin
         | "max" => PlTabling.SubMax
         | "sum" => PlTabling.SubSum
         | "first" => PlTabling.SubFirst
         | "last" => PlTabling.SubLast
         | _ => errDomain (st, "table_mode", t, ctx))
    | other =>
        (case compoundParts (st, other) of
           SOME (_, "lattice", 1, [pT]) => PlTabling.SubLattice (parsePi (st, "user", pT, ctx))
         | SOME (_, "po", 1, [pT]) => PlTabling.SubPo (parsePi (st, "user", pT, ctx))
         | _ => errDomain (st, "table_mode", other, ctx))

  fun tblStatusToAtom PlTabling.Fresh = "fresh"
    | tblStatusToAtom PlTabling.Active = "active"
    | tblStatusToAtom PlTabling.Complete = "complete"
    | tblStatusToAtom PlTabling.Invalid = "invalid"

  fun residualToTerm (st : PlTerm.state, r : PlTabling.residual_clause) : PlTerm.term =
    strN (st, "residual", [
      PlTerm.Int (IntInf.fromInt (#entryId r)),
      piToTerm (st, #pi r),
      PlTerm.makeList (Vector.foldr op :: [] (#callSkel r)),
      PlTerm.Int (IntInf.fromInt (#ansIdx r)),
      PlTerm.makeList (Vector.foldr op :: [] (#answerSkel r)),
      delayListsToTerm (st, #delayLists r)
    ])

  (* ---- Format/2,3 & Statistics/0,2 helpers ---- *)

  fun repeatStr (s : string, n : int) : string =
    if n <= 0 then ""
    else if n = 1 then s
    else String.concat (List.tabulate (n, fn _ => s))

  fun addThousandsCommas (digits : string) : string =
    let
      val n = String.size digits
      fun loop (i, acc) =
        if i <= 0 then String.concat acc
        else
          let
            val start = if i >= 3 then i - 3 else 0
            val chunk = String.substring (digits, start, i - start)
            val acc' = if start > 0 then "," :: chunk :: acc else chunk :: acc
          in
            loop (start, acc')
          end
    in
      loop (n, [])
    end

  fun formatDecimal (z : IntInf.int, nOpt : int option, grouped : bool) : string =
    let
      val neg = IntInf.< (z, z0)
      val digits = IntInf.toString (IntInf.abs z)
      val body =
        case nOpt of
          NONE => if grouped then addThousandsCommas digits else digits
        | SOME 0 => if grouped then addThousandsCommas digits else digits
        | SOME d =>
            let
              val len = String.size digits
              val padded = if len <= d then repeatStr ("0", d + 1 - len) ^ digits else digits
              val splitAt = String.size padded - d
              val intPart = String.substring (padded, 0, splitAt)
              val fracPart = String.extract (padded, splitAt, NONE)
              val intFmt = if grouped then addThousandsCommas intPart else intPart
            in
              intFmt ^ "." ^ fracPart
            end
    in
      if neg then "-" ^ body else body
    end

  fun formatRadix (st : PlTerm.state, z : IntInf.int, radix : int, upper : bool, ctx : string) : string =
    if radix < 2 orelse radix > 36 then
      errDomain (st, "radix", PlTerm.Int (IntInf.fromInt radix), ctx)
    else
      let
        val alphabet =
          if upper then "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
          else "0123456789abcdefghijklmnopqrstuvwxyz"
        val neg = IntInf.< (z, z0)
        val b = IntInf.fromInt radix
        fun loop (cur, acc) =
          if cur = z0 then
            (case acc of [] => "0" | _ => String.implode acc)
          else
            let
              val (q, r) = IntInf.quotRem (cur, b)
              val ch = String.sub (alphabet, IntInf.toInt r)
            in
              loop (q, ch :: acc)
            end
        val body = loop (IntInf.abs z, [])
      in
        if neg then "-" ^ body else body
      end

  fun formatFloatNorm (fmt : StringCvt.realfmt, r : real, lowerE : bool) : string =
    let
      val raw = Real.fmt fmt r
      val n = String.size raw
      fun findE i =
        if i >= n then NONE
        else if String.sub (raw, i) = #"E" orelse String.sub (raw, i) = #"e" then SOME i
        else findE (i + 1)
      fun normSign s = String.translate (fn #"~" => "-" | c => String.str c) s
    in
      case findE 0 of
        NONE => normSign raw
      | SOME idx =>
          let
            val mant = normSign (String.substring (raw, 0, idx))
            val expPart = String.extract (raw, idx + 1, NONE)
            val (sgn, digs) =
              if String.size expPart > 0 andalso (String.sub (expPart, 0) = #"~" orelse String.sub (expPart, 0) = #"-") then
                ("-", String.extract (expPart, 1, NONE))
              else if String.size expPart > 0 andalso String.sub (expPart, 0) = #"+" then
                ("+", String.extract (expPart, 1, NONE))
              else ("+", expPart)
            val padDigs = if String.size digs = 1 then "0" ^ digs else digs
            val eChar = if lowerE then "e" else "E"
          in
            mant ^ eChar ^ sgn ^ padDigs
          end
    end

  fun parseFormatText (st : PlTerm.state, t : PlTerm.term, ctx : string) : string =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (st, ctx)
    | PlTerm.Atom aid => if aid = PlTerm.atomNil then "" else atomStr (st, aid)
    | PlTerm.String s => s
    | PlTerm.List (h, _) =>
        (case PlTerm.deref h of
           PlTerm.Int _ => parseCodeList (st, t, ctx)
         | _ => parseCharList (st, t, ctx))
    | other => errType (st, "text", other, ctx)

  fun runFormat (env : runtime_env, fmtT : PlTerm.term, argsT : PlTerm.term,
                 initCol : int, ctx : string) : string =
    let
      val st = #term env
      val acfg = arithConfig env
      val fmtStr = parseFormatText (st, fmtT, ctx)
      val argList =
        case PlTerm.deref argsT of
          PlTerm.Var _ => errInst (st, ctx)
        | PlTerm.Atom aid => if aid = PlTerm.atomNil then [] else [argsT]
        | PlTerm.List _ => listToSml (st, argsT, ctx)
        | other => [other]

      val remArgs : PlTerm.term list ref = ref argList
      fun nextArg () : PlTerm.term =
        case !remArgs of
          [] => errDomain (st, "format_argument", atomT (st, "missing_argument"), ctx)
        | a :: rest => (remArgs := rest; a)

      fun evalIntArg (a : PlTerm.term) : IntInf.int =
        case PlArith.eval (st, acfg, a) of
          PlArith.AInt z => z
        | PlArith.ARat q =>
            if Rational.isInt q then Rational.num q
            else errType (st, "integer", ratToTerm q, ctx)
        | PlArith.AFloat r => errType (st, "integer", PlTerm.Float r, ctx)

      fun evalRealArg (a : PlTerm.term) : real =
        case PlArith.eval (st, acfg, a) of
          PlArith.AInt z => Rational.toReal (Rational.fromIntInf z)
        | PlArith.AFloat r => r
        | PlArith.ARat q => Rational.toReal q

      val outRev : string list ref = ref []
      val curText : string list ref = ref []
      val segsRev : (string * string) list ref = ref []
      val col : int ref = ref initCol
      val tabStart : int ref = ref initCol

      fun flushTab (targetOpt : int option) : unit =
        let
          val tail = String.concat (List.rev (!curText))
          val segs = List.rev (!segsRev)
          val pad =
            case targetOpt of
              NONE => 0
            | SOME tgt => Int.max (0, tgt - !col)
        in
          curText := [];
          segsRev := [];
          case segs of
            [] =>
              (if String.size tail > 0 then outRev := tail :: !outRev else ();
               if pad > 0 then
                 (outRev := repeatStr (" ", pad) :: !outRev;
                  col := !col + pad)
               else ())
          | _ =>
              let
                val k = List.length segs
                val base = pad div k
                val extra = pad mod k
                fun emitSegs ([], _) = ()
                  | emitSegs ((txt, fill) :: more, idx) =
                      let val w = base + (if idx < extra then 1 else 0) in
                        if String.size txt > 0 then outRev := txt :: !outRev else ();
                        if w > 0 then outRev := repeatStr (fill, w) :: !outRev else ();
                        emitSegs (more, idx + 1)
                      end
              in
                emitSegs (segs, 0);
                if String.size tail > 0 then outRev := tail :: !outRev else ();
                col := !col + pad
              end;
          case targetOpt of
            SOME _ => tabStart := !col
          | NONE => ()
        end

      fun emitNewline () : unit =
        (flushTab NONE;
         outRev := "\n" :: !outRev;
         col := 0;
         tabStart := 0)

      fun emitStr (s : string) : unit =
        if String.size s = 0 then ()
        else
          let
            val n = String.size s
            fun findNl i =
              if i >= n then NONE
              else if String.sub (s, i) = #"\n" then SOME i
              else findNl (i + 1)
          in
            case findNl 0 of
              NONE =>
                (curText := s :: !curText;
                 col := !col + Utf8.size s)
            | SOME idx =>
                let
                  val beforeNl = String.substring (s, 0, idx)
                  val afterNl = String.extract (s, idx + 1, NONE)
                in
                  if String.size beforeNl > 0 then
                    (curText := beforeNl :: !curText;
                     col := !col + Utf8.size beforeNl)
                  else ();
                  emitNewline ();
                  emitStr afterNl
                end
          end

      val len = String.size fmtStr

      fun readDigits (i : int, acc : int) : int * int =
        if i >= len then (i, acc)
        else
          let val c = String.sub (fmtStr, i) in
            if Char.isDigit c then
              readDigits (i + 1, acc * 10 + (Char.ord c - Char.ord #"0"))
            else (i, acc)
          end

      fun scan (i : int) : unit =
        if i >= len then flushTab NONE
        else
          let val ch = String.sub (fmtStr, i) in
            if ch <> #"~" then
              let
                fun takePlain j =
                  if j >= len orelse String.sub (fmtStr, j) = #"~" then j
                  else takePlain (j + 1)
                val j = takePlain (i + 1)
              in
                emitStr (String.substring (fmtStr, i, j - i));
                scan j
              end
            else if i + 1 >= len then
              errDomain (st, "format_control_sequence", atomT (st, "~"), ctx)
            else
              let
                val (j, nOpt, fillOpt) =
                  let val c1 = String.sub (fmtStr, i + 1) in
                    if Char.isDigit c1 then
                      let val (k, num) = readDigits (i + 1, 0) in (k, SOME num, NONE) end
                    else if c1 = #"*" then
                      let
                        val v = evalIntArg (nextArg ())
                        val num = IntInf.toInt v handle Overflow => errRep (st, "max_integer", ctx)
                      in
                        if num < 0 then errDomain (st, "not_less_than_zero", PlTerm.Int v, ctx)
                        else (i + 2, SOME num, NONE)
                      end
                    else if c1 = #"`" andalso i + 2 < len then
                      (case Utf8.decode (fmtStr, i + 2) of
                         SOME (cp, w) => (i + 2 + w, NONE, SOME (Utf8.encode cp))
                       | NONE => (i + 3, NONE, SOME (String.str (String.sub (fmtStr, i + 2)))))
                    else (i + 1, NONE, NONE)
                  end
              in
                if j >= len then
                  errDomain (st, "format_control_sequence", atomT (st, "~"), ctx)
                else
                  let
                    val spec = String.sub (fmtStr, j)
                    val writeOptsPlain : PlIo.write_opts = {
                      quoted = false, ignoreOps = false, numbervars = true,
                      maxDepth = NONE, variableNames = [], opTable = !(#ops env)
                    }
                    val writeOptsQuoted : PlIo.write_opts = {
                      quoted = true, ignoreOps = false, numbervars = true,
                      maxDepth = NONE, variableNames = [], opTable = !(#ops env)
                    }
                    val writeOptsCanon : PlIo.write_opts = {
                      quoted = true, ignoreOps = true, numbervars = false,
                      maxDepth = NONE, variableNames = [], opTable = !(#ops env)
                    }
                  in
                    case spec of
                      #"~" =>
                        (emitStr (repeatStr ("~", getOpt (nOpt, 1)));
                         scan (j + 1))
                    | #"n" =>
                        let
                          val cnt = getOpt (nOpt, 1)
                          fun nlLoop k = if k <= 0 then () else (emitNewline (); nlLoop (k - 1))
                        in
                          nlLoop cnt;
                          scan (j + 1)
                        end
                    | #"N" =>
                        (if !col > 0 then emitNewline () else ();
                         scan (j + 1))
                    | #"w" =>
                        (emitStr (PlIo.formatTerm (st, nextArg (), writeOptsPlain));
                         scan (j + 1))
                    | #"q" =>
                        (emitStr (PlIo.formatTerm (st, nextArg (), writeOptsQuoted));
                         scan (j + 1))
                    | #"k" =>
                        (emitStr (PlIo.formatTerm (st, nextArg (), writeOptsCanon));
                         scan (j + 1))
                    | #"p" =>
                        let val arg = nextArg () in
                          (case portrayTerm (env, arg) of
                             SOME s => emitStr s
                           | NONE => emitStr (PlIo.formatTerm (st, arg, writeOptsPlain)));
                          scan (j + 1)
                        end
                    | #"a" =>
                        let val (_, nm) = expectAtom (st, nextArg (), ctx) in
                          emitStr nm;
                          scan (j + 1)
                        end
                    | #"s" =>
                        let
                          val raw = parseFormatText (st, nextArg (), ctx)
                          val txt =
                            case nOpt of
                              NONE => raw
                            | SOME maxN =>
                                let
                                  val cps = Utf8.explode raw
                                  val taken = if List.length cps <= maxN then cps else List.take (cps, maxN)
                                in
                                  String.concat (List.map Utf8.encode taken)
                                end
                        in
                          emitStr txt;
                          scan (j + 1)
                        end
                    | #"c" =>
                        let
                          val cp = expectSmallInt (st, nextArg (), ctx)
                          val chStr =
                            if Utf8.isScalar cp then Utf8.encode cp
                            else errRep (st, "character_code", ctx)
                        in
                          emitStr (repeatStr (chStr, getOpt (nOpt, 1)));
                          scan (j + 1)
                        end
                    | #"d" =>
                        let val z = evalIntArg (nextArg ()) in
                          emitStr (formatDecimal (z, nOpt, false));
                          scan (j + 1)
                        end
                    | #"D" =>
                        let val z = evalIntArg (nextArg ()) in
                          emitStr (formatDecimal (z, nOpt, true));
                          scan (j + 1)
                        end
                    | #"f" =>
                        let val r = evalRealArg (nextArg ()) in
                          emitStr (formatFloatNorm (StringCvt.FIX (SOME (getOpt (nOpt, 6))), r, true));
                          scan (j + 1)
                        end
                    | #"e" =>
                        let val r = evalRealArg (nextArg ()) in
                          emitStr (formatFloatNorm (StringCvt.SCI (SOME (getOpt (nOpt, 6))), r, true));
                          scan (j + 1)
                        end
                    | #"E" =>
                        let val r = evalRealArg (nextArg ()) in
                          emitStr (formatFloatNorm (StringCvt.SCI (SOME (getOpt (nOpt, 6))), r, false));
                          scan (j + 1)
                        end
                    | #"g" =>
                        let val r = evalRealArg (nextArg ()) in
                          emitStr (formatFloatNorm (StringCvt.GEN (SOME (getOpt (nOpt, 6))), r, true));
                          scan (j + 1)
                        end
                    | #"G" =>
                        let val r = evalRealArg (nextArg ()) in
                          emitStr (formatFloatNorm (StringCvt.GEN (SOME (getOpt (nOpt, 6))), r, false));
                          scan (j + 1)
                        end
                    | #"r" =>
                        let val z = evalIntArg (nextArg ()) in
                          emitStr (formatRadix (st, z, getOpt (nOpt, 8), false, ctx));
                          scan (j + 1)
                        end
                    | #"R" =>
                        let val z = evalIntArg (nextArg ()) in
                          emitStr (formatRadix (st, z, getOpt (nOpt, 8), true, ctx));
                          scan (j + 1)
                        end
                    | #"i" =>
                        (ignore (nextArg ());
                         scan (j + 1))
                    | #"t" =>
                        let
                          val fillStr =
                            case fillOpt of
                              SOME fs => fs
                            | NONE =>
                                (case nOpt of
                                   SOME cp =>
                                     if Utf8.isScalar cp then Utf8.encode cp else " "
                                 | NONE => " ")
                          val segTxt = String.concat (List.rev (!curText))
                        in
                          curText := [];
                          segsRev := (segTxt, fillStr) :: !segsRev;
                          scan (j + 1)
                        end
                    | #"|" =>
                        let val tgt = case nOpt of SOME n => n | NONE => !col in
                          flushTab (SOME tgt);
                          scan (j + 1)
                        end
                    | #"+" =>
                        let val tgt = !tabStart + getOpt (nOpt, 8) in
                          flushTab (SOME tgt);
                          scan (j + 1)
                        end
                    | _ =>
                        errDomain (st, "format_control_sequence", atomT (st, "~" ^ String.str spec), ctx)
                  end
              end
          end
    in
      scan 0;
      String.concat (List.rev (!outRev))
    end

  fun statValue (env : runtime_env, key : string) : PlTerm.term option =
    let val st = #term env in
      case key of
        "inferences" =>
          let val n = case !(#statsProvider env) of SOME f => #inferences (f ()) | NONE => 0 in
            SOME (PlTerm.Int (IntInf.fromInt n))
          end
      | "cputime" =>
          let val {usr, sys} = Timer.checkCPUTimer (#startCpu env) in
            SOME (PlTerm.Float (Time.toReal (Time.+ (usr, sys))))
          end
      | "walltime" =>
          let
            val totalMs = Time.toMilliseconds (Timer.checkRealTimer (#startReal env))
            val prev = !(#lastWallMs env)
            val delta = IntInf.- (totalMs, prev)
            val () = #lastWallMs env := totalMs
          in
            SOME (PlTerm.makeList [PlTerm.Int totalMs, PlTerm.Int delta])
          end
      | "runtime" =>
          let
            val {usr, sys} = Timer.checkCPUTimer (#startCpu env)
            val totalMs = Time.toMilliseconds (Time.+ (usr, sys))
            val prev = !(#lastCpuMs env)
            val delta = IntInf.- (totalMs, prev)
            val () = #lastCpuMs env := totalMs
          in
            SOME (PlTerm.makeList [PlTerm.Int totalMs, PlTerm.Int delta])
          end
      | "heapused" =>
          SOME (PlTerm.Int (IntInf.fromInt (#live (Runtime.stats ()))))
      | "globalused" =>
          SOME (PlTerm.Int (IntInf.fromInt (#bytes (Runtime.stats ()))))
      | "trailused" =>
          SOME (PlTerm.Int (IntInf.fromInt (PlTerm.trailMark st)))
      | "clauses" =>
          let
            val db = #db env
            val total =
              List.foldl (fn (pi, acc) =>
                acc + List.length (#clauses (PlDb.snapshot (db, pi, NONE))))
                0 (PlDb.currentPredicates db)
          in
            SOME (PlTerm.Int (IntInf.fromInt total))
          end
      | "atoms" =>
          SOME (PlTerm.Int (IntInf.fromInt (PlTerm.atomCount (PlTerm.atoms st))))
      | "functors" =>
          SOME (PlTerm.Int (IntInf.fromInt (PlTerm.functorCount (PlTerm.functors st))))
      | "tables" =>
          SOME (PlTerm.Int (IntInf.fromInt (List.length (PlTabling.allEntries (#tabling env)))))
      | "gc" =>
          let
            val rs = Runtime.stats ()
            val cnt = IntInf.fromInt (#collections rs)
            val reclaimed = IntInf.fromInt (Int.max (0, #bytes rs - #live rs))
            val gcMs = Time.toMilliseconds (Timer.checkGCTime (#startCpu env))
          in
            SOME (PlTerm.makeList [PlTerm.Int cnt, PlTerm.Int reclaimed, PlTerm.Int gcMs])
          end
      | "gctime" =>
          SOME (PlTerm.Float (Time.toReal (Timer.checkGCTime (#startCpu env))))
      | "heap_size" =>
          SOME (PlTerm.Int (IntInf.fromInt (#heapSize (Runtime.stats ()))))
      | "epoch" =>
          SOME (PlTerm.Float (Time.toReal (Time.now ())))
      | _ => NONE
    end

  fun formatStatisticsSummary (env : runtime_env) : string =
    let
      val st = #term env
      val rs = Runtime.stats ()
      val {usr, sys} = Timer.checkCPUTimer (#startCpu env)
      val cpuSecs = Time.toReal (Time.+ (usr, sys))
      val wallSecs = Time.toReal (Timer.checkRealTimer (#startReal env))
      val gcSecs = Time.toReal (Timer.checkGCTime (#startCpu env))
      val infs = case !(#statsProvider env) of SOME f => #inferences (f ()) | NONE => 0
      val db = #db env
      val nClauses =
        List.foldl (fn (pi, acc) =>
          acc + List.length (#clauses (PlDb.snapshot (db, pi, NONE))))
          0 (PlDb.currentPredicates db)
      val nAtoms = PlTerm.atomCount (PlTerm.atoms st)
      val nFunctors = PlTerm.functorCount (PlTerm.functors st)
      val nTables = List.length (PlTabling.allEntries (#tabling env))
      val trailN = PlTerm.trailMark st
      fun f3 r = formatFloatNorm (StringCvt.FIX (SOME 3), r, true)
    in
      String.concat [
        f3 cpuSecs, " seconds cpu time for ", Int.toString infs, " inferences\n",
        f3 wallSecs, " seconds wall time\n",
        Int.toString nAtoms, " atoms, ", Int.toString nFunctors, " functors, ",
        Int.toString nClauses, " dynamic clauses, ", Int.toString nTables, " tables\n",
        Int.toString (#live rs), " bytes live heap (", Int.toString (#heapSize rs), " bytes capacity), ",
        Int.toString trailN, " trail entries\n",
        Int.toString (#collections rs), " garbage collections (", f3 gcSecs, " seconds)\n"
      ]
    end

  fun expandHomePath (path : string) : string =
    if path = "~" then
      getOpt (OS.Process.getEnv "HOME", path)
    else if String.isPrefix "~/" path then
      case OS.Process.getEnv "HOME" of
        SOME h => h ^ String.extract (path, 1, NONE)
      | NONE => path
    else path

  (* ---- Main built-in dispatcher ---- *)

  fun dispatchCore (env : runtime_env, name : string, args : PlTerm.term list) : WamInterp.builtin_result =
    let
      val st = #term env
      val io = #io env
      val db = #db env
      val sv = #solvers env
      val tb = #tabling env
      val acfg = arithConfig env
      val tTrue = PlTerm.Atom PlTerm.atomTrue

      fun doReadTerm (sid : PlIo.stream_id, termArg : PlTerm.term, optsArg : PlTerm.term) =
        let
          val optsList = listToSml (st, optsArg, "read_term/3")
          val rr = PlIo.readTerm (st, io, sid, parserState env)
          fun applyOpt opt =
            case compoundParts (st, opt) of
              SOME (_, "variables", 1, [vOut]) =>
                unifyBool (st, vOut, PlTerm.makeList (#variables rr))
            | SOME (_, "variable_names", 1, [vnOut]) =>
                let
                  val pairs = List.map (fn (nm, vt) => str2 (st, "=", atomT (st, nm), vt)) (#variableNames rr)
                in
                  unifyBool (st, vnOut, PlTerm.makeList pairs)
                end
            | SOME (_, "singletons", 1, [sOut]) =>
                let
                  val pairs = List.map (fn (nm, vt) => str2 (st, "=", atomT (st, nm), vt)) (#singletons rr)
                in
                  unifyBool (st, sOut, PlTerm.makeList pairs)
                end
            | _ => errDomain (st, "read_option", opt, "read_term/3")
        in
          if unifyBool (st, termArg, #term rr) andalso List.all applyOpt optsList then okNone
          else failRes
        end

      fun doWriteWithPortray (sid : PlIo.stream_id, t : PlTerm.term, wopts : PlIo.write_opts, usePortray : bool) =
        let
          val text =
            if usePortray then
              (case portrayTerm (env, t) of
                 SOME s => s
               | NONE => PlIo.formatTerm (st, t, wopts))
            else PlIo.formatTerm (st, t, wopts)
        in
          PlIo.putString (st, io, sid, text);
          mirrorProtocol (env, sid, text);
          okNone
        end

      fun doWriteWith (sid : PlIo.stream_id, t : PlTerm.term, wopts : PlIo.write_opts) =
        doWriteWithPortray (sid, t, wopts, false)

      fun binIntOp (a, b, f) =
        let
          val x = expectInt (st, a, name)
          val y = expectInt (st, b, name)
        in
          okSome (PlTerm.Int (f (x, y)))
        end

      fun binIntDivOp (a, b, f) =
        let
          val x = expectInt (st, a, name)
          val y = expectInt (st, b, name)
        in
          if y = z0 then
            WamInterp.BuiltinThrow (mkErr (st, str1 (st, "evaluation_error", atomT (st, "zero_divisor")), name))
          else okSome (PlTerm.Int (f (x, y)))
        end

      fun cmpIntOp (a, b, pred) =
        let
          val x = expectInt (st, a, name)
          val y = expectInt (st, b, name)
        in
          if pred (x, y) then okSome tTrue else failRes
        end
    in
      case (name, args) of
        (* ---- Unification & type tests (ISO 8.2 - 8.3) ---- *)
        ("unify", [a, b]) => unifyRes (st, a, b)
      | ("=", [a, b]) => unifyRes (st, a, b)
      | ("unify_with_occurs_check", [a, b]) =>
          (case PlTerm.unifyWithOccursCheck st (a, b) of
             PlTerm.UnifyOk => okNone
           | PlTerm.UnifyFail => failRes
           | PlTerm.UnifyOccursError => WamInterp.BuiltinThrow (errOccurs st))
      | ("not_unify", [a, b]) =>
          let
            val m = PlTerm.trailMark st
            val _ = PlTerm.bumpCpGen st
            val res = PlTerm.unify st (a, b)
            val () = PlTerm.trailUndo st m
            val () = PlTerm.clearWakeups st
          in
            case res of
              PlTerm.UnifyFail => okNone
            | PlTerm.UnifyOk => failRes
            | PlTerm.UnifyOccursError => WamInterp.BuiltinThrow (errOccurs st)
          end
      | ("\\=", [a, b]) => dispatchCore (env, "not_unify", [a, b])
      | ("var", [a]) => (case PlTerm.deref a of PlTerm.Var _ => okSome tTrue | _ => failRes)
      | ("nonvar", [a]) => (case PlTerm.deref a of PlTerm.Var _ => failRes | _ => okSome tTrue)
      | ("atom", [a]) => (case PlTerm.deref a of PlTerm.Atom _ => okSome tTrue | _ => failRes)
      | ("integer", [a]) => (case PlTerm.deref a of PlTerm.Int _ => okSome tTrue | _ => failRes)
      | ("float", [a]) => (case PlTerm.deref a of PlTerm.Float _ => okSome tTrue | _ => failRes)
      | ("rational", [a]) =>
          (case PlTerm.deref a of
             PlTerm.Int _ => okSome tTrue
           | PlTerm.Rat _ => okSome tTrue
           | _ => failRes)
      | ("rational", [rT, numOut, denOut]) =>
          (case PlTerm.deref rT of
             PlTerm.Int z =>
               if unifyBool (st, numOut, PlTerm.Int z) andalso unifyBool (st, denOut, PlTerm.Int z1) then okNone
               else failRes
           | PlTerm.Rat (p, q) =>
               if unifyBool (st, numOut, PlTerm.Int p) andalso unifyBool (st, denOut, PlTerm.Int q) then okNone
               else failRes
           | _ => failRes)
      | ("number", [a]) =>
          (case PlTerm.deref a of
             PlTerm.Int _ => okSome tTrue
           | PlTerm.Float _ => okSome tTrue
           | PlTerm.Rat _ => okSome tTrue
           | _ => failRes)
      | ("atomic", [a]) =>
          (case PlTerm.deref a of
             PlTerm.Atom _ => okSome tTrue
           | PlTerm.Int _ => okSome tTrue
           | PlTerm.Float _ => okSome tTrue
           | PlTerm.Rat _ => okSome tTrue
           | PlTerm.String _ => okSome tTrue
           | PlTerm.Blob _ => okSome tTrue
           | _ => failRes)
      | ("compound", [a]) =>
          (case PlTerm.deref a of
             PlTerm.List _ => okSome tTrue
           | PlTerm.Str _ => okSome tTrue
           | PlTerm.Str1 _ => okSome tTrue
           | PlTerm.Str2 _ => okSome tTrue
           | PlTerm.Str3 _ => okSome tTrue
           | _ => failRes)
      | ("callable", [a]) =>
          (case PlTerm.deref a of
             PlTerm.Atom _ => okSome tTrue
           | PlTerm.List _ => okSome tTrue
           | PlTerm.Str _ => okSome tTrue
           | PlTerm.Str1 _ => okSome tTrue
           | PlTerm.Str2 _ => okSome tTrue
           | PlTerm.Str3 _ => okSome tTrue
           | _ => failRes)
      | ("ground", [a]) => if PlTerm.ground a then okSome tTrue else failRes
      | ("acyclic_term", [a]) => if PlTerm.acyclicTerm a then okSome tTrue else failRes

      (* ---- Term comparison, variant, sorting (ISO 8.4) ---- *)
      | ("term_eq", [a, b]) => if PlTerm.termEq (a, b) then okSome tTrue else failRes
      | ("==", [a, b]) => if PlTerm.termEq (a, b) then okSome tTrue else failRes
      | ("term_neq", [a, b]) => if PlTerm.termEq (a, b) then failRes else okSome tTrue
      | ("\\==", [a, b]) => if PlTerm.termEq (a, b) then failRes else okSome tTrue
      | ("term_lt", [a, b]) => if PlTerm.termCompare st (a, b) = LESS then okSome tTrue else failRes
      | ("@<", [a, b]) => if PlTerm.termCompare st (a, b) = LESS then okSome tTrue else failRes
      | ("term_le", [a, b]) => if PlTerm.termCompare st (a, b) <> GREATER then okSome tTrue else failRes
      | ("@=<", [a, b]) => if PlTerm.termCompare st (a, b) <> GREATER then okSome tTrue else failRes
      | ("term_gt", [a, b]) => if PlTerm.termCompare st (a, b) = GREATER then okSome tTrue else failRes
      | ("@>", [a, b]) => if PlTerm.termCompare st (a, b) = GREATER then okSome tTrue else failRes
      | ("term_ge", [a, b]) => if PlTerm.termCompare st (a, b) <> LESS then okSome tTrue else failRes
      | ("@>=", [a, b]) => if PlTerm.termCompare st (a, b) <> LESS then okSome tTrue else failRes
      | ("variant", [a, b]) => if PlTabling.isVariant (st, a, b) then okSome tTrue else failRes
      | ("=@=", [a, b]) => if PlTabling.isVariant (st, a, b) then okSome tTrue else failRes
      | ("not_variant", [a, b]) => if PlTabling.isVariant (st, a, b) then failRes else okSome tTrue
      | ("\\=@=", [a, b]) => if PlTabling.isVariant (st, a, b) then failRes else okSome tTrue
      | ("compare", [ordT, a, b]) =>
          let
            val () =
              case PlTerm.deref ordT of
                PlTerm.Var _ => ()
              | PlTerm.Atom aid =>
                  let val s = atomStr (st, aid) in
                    if s = "<" orelse s = "=" orelse s = ">" then ()
                    else errDomain (st, "order", ordT, "compare/3")
                  end
              | other => errType (st, "atom", other, "compare/3")
            val resAtom =
              case PlTerm.termCompare st (a, b) of
                LESS => atomT (st, "<")
              | EQUAL => atomT (st, "=")
              | GREATER => atomT (st, ">")
          in
            unifyRes (st, ordT, resAtom)
          end
      | ("sort", [inList, outList]) =>
          let
            val elems = listToSml (st, inList, "sort/2")
            val () = checkPartialList (st, outList, "sort/2")
            val sorted = PlTerm.makeList (sortTerms (st, elems))
          in
            unifyRes (st, outList, sorted)
          end
      | ("keysort", [inList, outList]) =>
          let
            val elems = listToSml (st, inList, "keysort/2")
            val pairs =
              List.map (fn p =>
                case compoundParts (st, p) of
                  SOME (_, "-", 2, [k, v]) => (k, v)
                | _ =>
                    (case PlTerm.deref p of
                       PlTerm.Var _ => errInst (st, "keysort/2")
                     | other => errType (st, "pair", other, "keysort/2"))) elems
            val () = checkPartialList (st, outList, "keysort/2")
            val sorted =
              PlTerm.makeList (List.map (fn (k, v) => str2 (st, "-", k, v)) (keysortPairs (st, pairs)))
          in
            unifyRes (st, outList, sorted)
          end

      (* ---- Term creation & decomposition (ISO 8.5) ---- *)
      | ("functor", [t, nm, ar]) =>
          (case PlTerm.deref t of
             PlTerm.Var _ =>
               let
                 val n = expectInt (st, ar, "functor/3")
                 val () =
                   if IntInf.< (n, z0) then errDomain (st, "not_less_than_zero", PlTerm.Int n, "functor/3")
                   else ()
                 val arInt = IntInf.toInt n handle Overflow => errRep (st, "max_arity", "functor/3")
                 val nmD = PlTerm.deref nm
               in
                 if arInt = 0 then
                   case nmD of
                     PlTerm.Var _ => errInst (st, "functor/3")
                   | PlTerm.Atom _ => unifyRes (st, t, nmD)
                   | PlTerm.Int _ => unifyRes (st, t, nmD)
                   | PlTerm.Float _ => unifyRes (st, t, nmD)
                   | PlTerm.Rat _ => unifyRes (st, t, nmD)
                   | PlTerm.String _ => unifyRes (st, t, nmD)
                   | PlTerm.Blob _ => unifyRes (st, t, nmD)
                   | other => errType (st, "atomic", other, "functor/3")
                 else
                   let
                     val (aid, _) = expectAtom (st, nmD, "functor/3")
                     val fid = PlTerm.internFunctor (PlTerm.functors st, aid, arInt)
                     val freshArgs = Vector.tabulate (arInt, fn _ => PlTerm.freshVar st)
                     val built = PlTerm.makeStr st (fid, freshArgs)
                   in
                     unifyRes (st, t, built)
                   end
               end
           | d =>
               (case compoundParts (st, d) of
                  SOME (aid, _, far, _) =>
                    if unifyBool (st, nm, PlTerm.Atom aid)
                       andalso unifyBool (st, ar, PlTerm.Int (IntInf.fromInt far)) then okNone
                    else failRes
                | NONE =>
                    if unifyBool (st, nm, d) andalso unifyBool (st, ar, PlTerm.Int z0) then okNone
                    else failRes))
      | ("arg", [nT, termT, argT]) =>
          let
            val n = expectInt (st, nT, "arg/3")
            val () =
              if IntInf.< (n, z0) then errDomain (st, "not_less_than_zero", PlTerm.Int n, "arg/3")
              else ()
          in
            case PlTerm.deref termT of
              PlTerm.Var _ => errInst (st, "arg/3")
            | d =>
                (case compoundParts (st, d) of
                   NONE => errType (st, "compound", d, "arg/3")
                 | SOME (_, _, ar, argList) =>
                     let val idx = IntInf.toInt n handle Overflow => ar + 1 in
                       if idx <= 0 orelse idx > ar then failRes
                       else unifyRes (st, argT, List.nth (argList, idx - 1))
                     end)
          end
      | ("univ", [t, ls]) =>
          (case PlTerm.deref t of
             PlTerm.Var _ =>
               let
                 val elems = listToSml (st, ls, "=../2")
               in
                 case elems of
                   [] => errDomain (st, "non_empty_list", ls, "=../2")
                 | [head] =>
                     (case PlTerm.deref head of
                        PlTerm.Var _ => errInst (st, "=../2")
                      | PlTerm.Atom _ => unifyRes (st, t, head)
                      | PlTerm.Int _ => unifyRes (st, t, head)
                      | PlTerm.Float _ => unifyRes (st, t, head)
                      | PlTerm.Rat _ => unifyRes (st, t, head)
                      | PlTerm.String _ => unifyRes (st, t, head)
                      | PlTerm.Blob _ => unifyRes (st, t, head)
                      | other => errType (st, "atomic", other, "=../2"))
                 | head :: tailArgs =>
                     let
                       val (aid, _) = expectAtom (st, head, "=../2")
                       val fid = PlTerm.internFunctor (PlTerm.functors st, aid, List.length tailArgs)
                       val built = PlTerm.makeStr st (fid, Vector.fromList tailArgs)
                     in
                       unifyRes (st, t, built)
                     end
               end
           | d =>
               (case compoundParts (st, d) of
                  SOME (aid, _, _, argList) =>
                    unifyRes (st, ls, PlTerm.makeList (PlTerm.Atom aid :: argList))
                | NONE => unifyRes (st, ls, PlTerm.makeList [d])))
      | ("=..", [t, ls]) => dispatchCore (env, "univ", [t, ls])
      | ("copy_term", [a]) => okSome (PlTerm.copyTerm st a)
      | ("copy_term", [a, b]) => unifyRes (st, b, PlTerm.copyTerm st a)
      | ("copy_term_3", [a, b, goalsOut]) =>
          let
            val (copied, attrs) = PlTerm.copyTerm3 st a
            val goalTerms =
              List.map (fn (v, mid, aval) =>
                str3 (st, "put_attr", v, PlTerm.Atom mid, aval)) attrs
          in
            if unifyBool (st, b, copied) andalso unifyBool (st, goalsOut, PlTerm.makeList goalTerms) then
              okNone
            else failRes
          end
      | ("copy_term", [a, b, goalsOut]) => dispatchCore (env, "copy_term_3", [a, b, goalsOut])
      | ("subsumes_term", [g, s]) =>
          if subsumesTerm (st, g, s) then okSome tTrue else failRes
      | ("term_variables", [t, varsOut]) =>
          unifyRes (st, varsOut, PlTerm.makeList (PlTerm.termVariables t))

      (* ---- Arithmetic (ISO 8.6 - 8.7) ---- *)
      | ("is", [lhs, rhs]) =>
          let val v = PlArith.evalToTerm (st, acfg, rhs) in
            unifyRes (st, lhs, v)
          end
      | ("arith_eq", [a, b]) => if PlArith.eq (st, acfg, a, b) then okSome tTrue else failRes
      | ("=:=", [a, b]) => if PlArith.eq (st, acfg, a, b) then okSome tTrue else failRes
      | ("arith_neq", [a, b]) => if PlArith.neq (st, acfg, a, b) then okSome tTrue else failRes
      | ("=\\=", [a, b]) => if PlArith.neq (st, acfg, a, b) then okSome tTrue else failRes
      | ("arith_lt", [a, b]) => if PlArith.lt (st, acfg, a, b) then okSome tTrue else failRes
      | ("<", [a, b]) => if PlArith.lt (st, acfg, a, b) then okSome tTrue else failRes
      | ("arith_le", [a, b]) => if PlArith.le (st, acfg, a, b) then okSome tTrue else failRes
      | ("=<", [a, b]) => if PlArith.le (st, acfg, a, b) then okSome tTrue else failRes
      | ("arith_gt", [a, b]) => if PlArith.gt (st, acfg, a, b) then okSome tTrue else failRes
      | (">", [a, b]) => if PlArith.gt (st, acfg, a, b) then okSome tTrue else failRes
      | ("arith_ge", [a, b]) => if PlArith.ge (st, acfg, a, b) then okSome tTrue else failRes
      | (">=", [a, b]) => if PlArith.ge (st, acfg, a, b) then okSome tTrue else failRes
      | ("int_add", [a, b]) => binIntOp (a, b, IntInf.+)
      | ("int_sub", [a, b]) => binIntOp (a, b, IntInf.-)
      | ("int_mul", [a, b]) => binIntOp (a, b, IntInf.*)
      | ("int_div", [a, b]) => binIntDivOp (a, b, IntInf.div)
      | ("int_mod", [a, b]) => binIntDivOp (a, b, IntInf.mod)
      | ("int_quot", [a, b]) => binIntDivOp (a, b, IntInf.quot)
      | ("int_rem", [a, b]) => binIntDivOp (a, b, IntInf.rem)
      | ("int_neg", [a]) => okSome (PlTerm.Int (IntInf.~ (expectInt (st, a, name))))
      | ("int_abs", [a]) => okSome (PlTerm.Int (IntInf.abs (expectInt (st, a, name))))
      | ("int_eq", [a, b]) => cmpIntOp (a, b, fn (x, y) => x = y)
      | ("int_neq", [a, b]) => cmpIntOp (a, b, fn (x, y) => x <> y)
      | ("int_lt", [a, b]) => cmpIntOp (a, b, IntInf.<)
      | ("int_le", [a, b]) => cmpIntOp (a, b, IntInf.<=)
      | ("int_gt", [a, b]) => cmpIntOp (a, b, IntInf.>)
      | ("int_ge", [a, b]) => cmpIntOp (a, b, IntInf.>=)

      (* ---- Atom, Char & Number Conversion (ISO 8.16) ---- *)
      | ("atom_length", [aT, lenT]) =>
          let
            val (_, s) = expectAtom (st, aT, "atom_length/2")
            val len = IntInf.fromInt (Utf8.size s)
            val () =
              case PlTerm.deref lenT of
                PlTerm.Var _ => ()
              | PlTerm.Int z =>
                  if IntInf.< (z, z0) then errDomain (st, "not_less_than_zero", lenT, "atom_length/2") else ()
              | other => errType (st, "integer", other, "atom_length/2")
          in
            unifyRes (st, lenT, PlTerm.Int len)
          end
      | ("atom_concat", [a1T, a2T, a3T]) =>
          (case (PlTerm.deref a1T, PlTerm.deref a2T, PlTerm.deref a3T) of
             (PlTerm.Atom i1, PlTerm.Atom i2, _) =>
               unifyRes (st, a3T, atomT (st, atomStr (st, i1) ^ atomStr (st, i2)))
           | (PlTerm.Atom i1, PlTerm.Var _, PlTerm.Atom i3) =>
               let
                 val s1 = atomStr (st, i1)
                 val s3 = atomStr (st, i3)
               in
                 if String.isPrefix s1 s3 then
                   unifyRes (st, a2T, atomT (st, String.extract (s3, String.size s1, NONE)))
                 else failRes
               end
           | (PlTerm.Var _, PlTerm.Atom i2, PlTerm.Atom i3) =>
               let
                 val s2 = atomStr (st, i2)
                 val s3 = atomStr (st, i3)
               in
                 if String.isSuffix s2 s3 then
                   unifyRes (st, a1T, atomT (st, String.substring (s3, 0, String.size s3 - String.size s2)))
                 else failRes
               end
           | (PlTerm.Var _, PlTerm.Var _, PlTerm.Var _) => errInst (st, "atom_concat/3")
           | (PlTerm.Var _, PlTerm.Var _, PlTerm.Atom _) =>
               errInst (st, "atom_concat/3") (* backtracking mode uses $atom_concat_all *)
           | (other, _, _) =>
               (case other of
                  PlTerm.Atom _ =>
                    (case PlTerm.deref a2T of
                       PlTerm.Atom _ => errType (st, "atom", a3T, "atom_concat/3")
                     | PlTerm.Var _ => errType (st, "atom", a3T, "atom_concat/3")
                     | bad2 => errType (st, "atom", bad2, "atom_concat/3"))
                | PlTerm.Var _ =>
                    (case PlTerm.deref a2T of
                       PlTerm.Atom _ => errType (st, "atom", a3T, "atom_concat/3")
                     | bad2 => errType (st, "atom", bad2, "atom_concat/3"))
                | _ => errType (st, "atom", other, "atom_concat/3")))
      | ("$atom_concat_all", [a3T, pairsOut]) =>
          let
            val (_, s3) = expectAtom (st, a3T, "atom_concat/3")
            val cps = Vector.fromList (Utf8.explode s3)
            val n = Vector.length cps
            val pairs =
              List.tabulate (n + 1, fn i =>
                str2 (st, "-", atomT (st, sliceCps (cps, 0, i)), atomT (st, sliceCps (cps, i, n - i))))
          in
            unifyRes (st, pairsOut, PlTerm.makeList pairs)
          end
      | ("sub_atom", [aT, bT, lT, aftT, subT]) =>
          let
            val (_, s) = expectAtom (st, aT, "sub_atom/5")
            val cps = Vector.fromList (Utf8.explode s)
            val n = Vector.length cps
            fun optNonNeg t =
              case PlTerm.deref t of
                PlTerm.Var _ => NONE
              | PlTerm.Int z =>
                  if IntInf.< (z, z0) then errDomain (st, "not_less_than_zero", t, "sub_atom/5")
                  else SOME (IntInf.toInt z handle Overflow => n + 1)
              | other => errType (st, "integer", other, "sub_atom/5")
            val bOpt = optNonNeg bT
            val lOpt = optNonNeg lT
            val aOpt = optNonNeg aftT
            val subOpt =
              case PlTerm.deref subT of
                PlTerm.Var _ => NONE
              | PlTerm.Atom aid => SOME (atomStr (st, aid))
              | other => errType (st, "atom", other, "sub_atom/5")
            val (b, l, aft) =
              case (bOpt, lOpt, aOpt) of
                (SOME bv, SOME lv, SOME av) => (bv, lv, av)
              | (SOME bv, SOME lv, NONE) => (bv, lv, n - bv - lv)
              | (SOME bv, NONE, SOME av) => (bv, n - bv - av, av)
              | (NONE, SOME lv, SOME av) => (n - lv - av, lv, av)
              | (SOME bv, NONE, NONE) =>
                  (case subOpt of
                     SOME ss => let val lv = Utf8.size ss in (bv, lv, n - bv - lv) end
                   | NONE => (bv, 0, n - bv))
              | _ =>
                  (case subOpt of
                     SOME ss =>
                       let
                         val subCps = Utf8.explode ss
                         val lv = List.length subCps
                         fun findFrom i =
                           if i + lv > n then (~1, lv, ~1)
                           else if sliceCps (cps, i, lv) = ss then (i, lv, n - i - lv)
                           else findFrom (i + 1)
                       in
                         findFrom 0
                       end
                   | NONE => (0, 0, n))
          in
            if b < 0 orelse l < 0 orelse aft < 0 orelse b + l + aft <> n then failRes
            else
              let val subStr = sliceCps (cps, b, l) in
                if unifyBool (st, bT, PlTerm.Int (IntInf.fromInt b))
                   andalso unifyBool (st, lT, PlTerm.Int (IntInf.fromInt l))
                   andalso unifyBool (st, aftT, PlTerm.Int (IntInf.fromInt aft))
                   andalso unifyBool (st, subT, atomT (st, subStr)) then okNone
                else failRes
              end
          end
      | ("$sub_atom_all", [aT, outList]) =>
          let
            val (_, s) = expectAtom (st, aT, "sub_atom/5")
            val cps = Vector.fromList (Utf8.explode s)
            val n = Vector.length cps
            fun genB (b, acc) =
              if b > n then List.rev acc
              else
                let
                  fun genL (l, acc2) =
                    if b + l > n then acc2
                    else
                      let
                        val aft = n - b - l
                        val sub = sliceCps (cps, b, l)
                        val item = strN (st, "sub", [
                          PlTerm.Int (IntInf.fromInt b),
                          PlTerm.Int (IntInf.fromInt l),
                          PlTerm.Int (IntInf.fromInt aft),
                          atomT (st, sub)
                        ])
                      in
                        genL (l + 1, item :: acc2)
                      end
                in
                  genB (b + 1, genL (0, acc))
                end
          in
            unifyRes (st, outList, PlTerm.makeList (genB (0, [])))
          end
      | ("atom_chars", [aT, csT]) =>
          (case PlTerm.deref aT of
             PlTerm.Atom aid => unifyRes (st, csT, stringToCharTerms (st, atomStr (st, aid)))
           | PlTerm.Var _ =>
               let val s = parseCharList (st, csT, "atom_chars/2") in
                 unifyRes (st, aT, atomT (st, s))
               end
           | other => errType (st, "atom", other, "atom_chars/2"))
      | ("$atom_chars", [aT, csT]) => dispatchCore (env, "atom_chars", [aT, csT])
      | ("atom_codes", [aT, csT]) =>
          (case PlTerm.deref aT of
             PlTerm.Atom aid => unifyRes (st, csT, stringToCodeTerms (atomStr (st, aid)))
           | PlTerm.Var _ =>
               let val s = parseCodeList (st, csT, "atom_codes/2") in
                 unifyRes (st, aT, atomT (st, s))
               end
           | other => errType (st, "atom", other, "atom_codes/2"))
      | ("$atom_codes", [aT, csT]) => dispatchCore (env, "atom_codes", [aT, csT])
      | ("char_code", [chT, codeT]) =>
          (case (PlTerm.deref chT, PlTerm.deref codeT) of
             (PlTerm.Var _, PlTerm.Var _) => errInst (st, "char_code/2")
           | (PlTerm.Atom aid, _) =>
               let val s = atomStr (st, aid) in
                 case Utf8.decode (s, 0) of
                   SOME (cp, w) =>
                     if w = String.size s then unifyRes (st, codeT, PlTerm.Int (IntInf.fromInt cp))
                     else errType (st, "character", chT, "char_code/2")
                 | NONE => errType (st, "character", chT, "char_code/2")
               end
           | (PlTerm.Var _, PlTerm.Int z) =>
               let val cp = IntInf.toInt z handle Overflow => ~1 in
                 if Utf8.isScalar cp then unifyRes (st, chT, atomT (st, Utf8.encode cp))
                 else errRep (st, "character_code", "char_code/2")
               end
           | (PlTerm.Var _, other) => errType (st, "integer", other, "char_code/2")
           | (other, _) => errType (st, "character", other, "char_code/2"))
      | ("number_chars", [nT, csT]) =>
          (case PlTerm.deref nT of
             PlTerm.Var _ =>
               let
                 val s = parseCharList (st, csT, "number_chars/2")
                 val parsed = parseNumberString (env, s, "number_chars/2")
               in
                 unifyRes (st, nT, parsed)
               end
           | _ =>
               let val s = numberToString (env, nT, "number_chars/2") in
                 unifyRes (st, csT, stringToCharTerms (st, s))
               end)
      | ("$number_chars", [nT, csT]) => dispatchCore (env, "number_chars", [nT, csT])
      | ("number_codes", [nT, csT]) =>
          (case PlTerm.deref nT of
             PlTerm.Var _ =>
               let
                 val s = parseCodeList (st, csT, "number_codes/2")
                 val parsed = parseNumberString (env, s, "number_codes/2")
               in
                 unifyRes (st, nT, parsed)
               end
           | _ =>
               let val s = numberToString (env, nT, "number_codes/2") in
                 unifyRes (st, csT, stringToCodeTerms s)
               end)
      | ("$number_codes", [nT, csT]) => dispatchCore (env, "number_codes", [nT, csT])

      (* ---- Flags, operators, char_conversion, halt (ISO 8.14, 8.17) ---- *)
      | ("set_prolog_flag", [fT, vT]) =>
          let val (_, fnm) = expectAtom (st, fT, "set_prolog_flag/2") in
            setFlag (env, fnm, vT);
            okNone
          end
      | ("current_prolog_flag", [fT, vT]) =>
          let val (_, fnm) = expectAtom (st, fT, "current_prolog_flag/2") in
            case getFlag (env, fnm) of
              SOME fv => unifyRes (st, vT, fv)
            | NONE =>
                if fnm = "max_integer" orelse fnm = "min_integer" then failRes
                else errDomain (st, "prolog_flag", fT, "current_prolog_flag/2")
          end
      | ("$current_prolog_flags", [outList]) =>
          let
            val items = List.map (fn (nm, v) => str2 (st, "-", atomT (st, nm), v)) (allFlags env)
          in
            unifyRes (st, outList, PlTerm.makeList items)
          end
      | ("op", [pT, fT, nT]) =>
          let
            val prio = expectSmallInt (st, pT, "op/3")
            val () =
              if prio < 0 orelse prio > 1200 then errDomain (st, "operator_priority", pT, "op/3")
              else ()
            val (_, fixStr) = expectAtom (st, fT, "op/3")
            val fix =
              case PlOp.fixityFromString fixStr of
                SOME f => f
              | NONE => errDomain (st, "operator_specifier", fT, "op/3")
            val opNames =
              case PlTerm.deref nT of
                PlTerm.Atom aid => [atomStr (st, aid)]
              | PlTerm.List _ =>
                  List.map (fn x => #2 (expectAtom (st, x, "op/3"))) (listToSml (st, nT, "op/3"))
              | PlTerm.Var _ => errInst (st, "op/3")
              | other => errType (st, "list", other, "op/3")
            fun defineOne (nm, tbl) =
              PlOp.define (tbl, prio, fix, nm)
              handle PlOp.OpError {kind, ...} =>
                if kind = "permission_error" then
                  let val permOp = if nm = "," orelse nm = "|" then "modify" else "create" in
                    errPerm (st, permOp, "operator", atomT (st, nm), "op/3")
                  end
                else errDomain (st, "operator_specifier", atomT (st, nm), "op/3")
          in
            #ops env := List.foldl defineOne (!(#ops env)) opNames;
            okNone
          end
      | ("current_op", [pT, fT, nT]) =>
          let
            val pOpt =
              case PlTerm.deref pT of
                PlTerm.Var _ => NONE
              | PlTerm.Int z => SOME (IntInf.toInt z)
              | other => errType (st, "integer", other, "current_op/3")
            val fOpt =
              case PlTerm.deref fT of
                PlTerm.Var _ => NONE
              | PlTerm.Atom aid =>
                  (case PlOp.fixityFromString (atomStr (st, aid)) of
                     SOME fx => SOME fx
                   | NONE => errDomain (st, "operator_specifier", fT, "current_op/3"))
              | other => errType (st, "atom", other, "current_op/3")
            val nOpt =
              case PlTerm.deref nT of
                PlTerm.Var _ => NONE
              | PlTerm.Atom aid => SOME (atomStr (st, aid))
              | other => errType (st, "atom", other, "current_op/3")
          in
            case PlOp.matching (!(#ops env), pOpt, fOpt, nOpt) of
              [] => failRes
            | entry :: _ =>
                if unifyBool (st, pT, PlTerm.Int (IntInf.fromInt (#priority entry)))
                   andalso unifyBool (st, fT, atomT (st, PlOp.fixityToString (#fixity entry)))
                   andalso unifyBool (st, nT, atomT (st, #name entry)) then okNone
                else failRes
          end
      | ("$current_ops", [outList]) =>
          let
            val items =
              List.map (fn e =>
                str3 (st, "op", PlTerm.Int (IntInf.fromInt (#priority e)),
                      atomT (st, PlOp.fixityToString (#fixity e)), atomT (st, #name e)))
                (PlOp.all (!(#ops env)))
          in
            unifyRes (st, outList, PlTerm.makeList items)
          end
      | ("char_conversion", [c1T, c2T]) =>
          let
            fun expectCharCp t =
              let val (_, s) = expectAtom (st, t, "char_conversion/2") in
                case Utf8.decode (s, 0) of
                  SOME (cp, w) => if w = String.size s then cp else errType (st, "character", t, "char_conversion/2")
                | NONE => errType (st, "character", t, "char_conversion/2")
              end
            val cp1 = expectCharCp c1T
            val cp2 = expectCharCp c2T
          in
            #charConv env := PlLexer.setCharConv (!(#charConv env), cp1, cp2);
            okNone
          end
      | ("current_char_conversion", [c1T, c2T]) =>
          let
            val (_, s1) = expectAtom (st, c1T, "current_char_conversion/2")
            val cp1 =
              case Utf8.decode (s1, 0) of
                SOME (cp, w) => if w = String.size s1 then cp else errType (st, "character", c1T, "current_char_conversion/2")
              | NONE => errType (st, "character", c1T, "current_char_conversion/2")
            val cp2 = PlLexer.lookupCharConv (!(#charConv env), cp1)
          in
            unifyRes (st, c2T, atomT (st, Utf8.encode cp2))
          end
      | ("$current_char_conversions", [outList]) =>
          let
            val items =
              List.map (fn (c1, c2) =>
                str2 (st, "-", atomT (st, Utf8.encode c1), atomT (st, Utf8.encode c2)))
                (PlLexer.allCharConv (!(#charConv env)))
          in
            unifyRes (st, outList, PlTerm.makeList items)
          end
      | ("halt", []) =>
          (PlIo.flushAll io;
           case !(#haltHook env) of
             SOME h => (h 0; okNone)
           | NONE => OS.Process.exit OS.Process.success)
      | ("halt", [codeT]) =>
          let val code = expectSmallInt (st, codeT, "halt/1") in
            PlIo.flushAll io;
            case !(#haltHook env) of
              SOME h => (h code; okNone)
            | NONE =>
                if code = 0 then OS.Process.exit OS.Process.success
                else Posix.Process.exit (Word8.fromInt (code mod 256))
          end

      (* ---- Streams & I/O (ISO 8.11 - 8.14) ---- *)
      | ("current_input", [sT]) =>
          (case PlTerm.deref sT of
             PlTerm.Var _ => unifyRes (st, sT, PlIo.streamTerm (PlIo.currentInput io))
           | PlTerm.Blob (k, _) =>
               if k = PlTerm.blobStream then unifyRes (st, sT, PlIo.streamTerm (PlIo.currentInput io))
               else errDomain (st, "stream", sT, "current_input/1")
           | other => errDomain (st, "stream", other, "current_input/1"))
      | ("current_output", [sT]) =>
          (case PlTerm.deref sT of
             PlTerm.Var _ => unifyRes (st, sT, PlIo.streamTerm (PlIo.currentOutput io))
           | PlTerm.Blob (k, _) =>
               if k = PlTerm.blobStream then unifyRes (st, sT, PlIo.streamTerm (PlIo.currentOutput io))
               else errDomain (st, "stream", sT, "current_output/1")
           | other => errDomain (st, "stream", other, "current_output/1"))
      | ("set_input", [sT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "set_input/1") in
            PlIo.setCurrentInput (st, io, sid); okNone
          end
      | ("set_output", [sT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "set_output/1") in
            PlIo.setCurrentOutput (st, io, sid); okNone
          end
      | ("open", [pathT, modeT, streamOut]) =>
          dispatchCore (env, "open", [pathT, modeT, streamOut, PlTerm.Atom PlTerm.atomNil])
      | ("open", [pathT, modeT, streamOut, optsT]) =>
          let
            val (_, path) = expectAtom (st, pathT, "open/4")
            val (_, mStr) = expectAtom (st, modeT, "open/4")
            val mode =
              case mStr of
                "read" => PlIo.ModeRead
              | "write" => PlIo.ModeWrite
              | "append" => PlIo.ModeAppend
              | _ => errDomain (st, "io_mode", modeT, "open/4")
            val opts = parseOpenOpts (st, optsT)
            val () =
              case PlTerm.deref streamOut of
                PlTerm.Var _ => ()
              | other => errUninst (st, other, "open/4")
            val sid = PlIo.openFile (st, io, path, mode, opts)
          in
            unifyRes (st, streamOut, PlIo.streamTerm sid)
          end
      | ("close", [sT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "close/1") in
            PlIo.close (st, io, sid, false); okNone
          end
      | ("close", [sT, optsT]) =>
          let
            val sid = PlIo.resolveStream (st, io, sT, "close/2")
            val items = listToSml (st, optsT, "close/2")
            val force =
              List.foldl (fn (it, acc) =>
                case compoundParts (st, it) of
                  SOME (_, "force", 1, [a]) =>
                    (case #2 (expectAtom (st, a, "close/2")) of
                       "true" => true
                     | "false" => false
                     | _ => errDomain (st, "close_option", it, "close/2"))
                | _ => errDomain (st, "close_option", it, "close/2")) false items
          in
            PlIo.close (st, io, sid, force); okNone
          end
      | ("flush_output", []) => (PlIo.flushOutput (st, io, PlIo.currentOutput io); okNone)
      | ("flush_output", [sT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "flush_output/1") in
            PlIo.flushOutput (st, io, sid); okNone
          end
      | ("at_end_of_stream", []) =>
          (case PlIo.atEndOfStream (st, io, PlIo.currentInput io) of
             PlIo.EofNot => failRes
           | _ => okSome tTrue)
      | ("at_end_of_stream", [sT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "at_end_of_stream/1") in
            case PlIo.atEndOfStream (st, io, sid) of
              PlIo.EofNot => failRes
            | _ => okSome tTrue
          end
      | ("set_stream_position", [sT, posT]) =>
          let
            val sid = PlIo.resolveStream (st, io, sT, "set_stream_position/2")
            val pos = PlIo.termToPosition (st, posT, "set_stream_position/2")
          in
            PlIo.setPosition (st, io, sid, pos); okNone
          end
      | ("stream_property", [sT, pT]) =>
          let
            val sid = PlIo.resolveStream (st, io, sT, "stream_property/2")
            val props = PlIo.streamProperties (st, io, sid)
            fun findMatch [] = failRes
              | findMatch (pr :: rest) =
                  let
                    val pt = streamPropToTerm (st, pr)
                    val mark = PlTerm.trailMark st
                    val _ = PlTerm.bumpCpGen st
                  in
                    if unifyBool (st, pT, pt) then okNone
                    else (PlTerm.trailUndo st mark; findMatch rest)
                  end
          in
            findMatch props
          end
      | ("$stream_properties", [outList]) =>
          let
            val pairs =
              List.concat (List.map (fn sid =>
                List.map (fn pr =>
                  str2 (st, "-", PlIo.streamTerm sid, streamPropToTerm (st, pr)))
                  (PlIo.streamProperties (st, io, sid))) (PlIo.allStreams io))
          in
            unifyRes (st, outList, PlTerm.makeList pairs)
          end
      | ("$stream_properties", [streamT, outList]) =>
          let
            val sids =
              case PlTerm.deref streamT of
                PlTerm.Var _ => PlIo.allStreams io
              | PlTerm.Blob (k, sid) =>
                  if k = PlTerm.blobStream then
                    if List.exists (fn id => id = sid) (PlIo.allStreams io) then [sid] else []
                  else errDomain (st, "stream", PlTerm.Blob (k, sid), "stream_property/2")
              | other => errDomain (st, "stream", other, "stream_property/2")
            val pairs =
              List.concat (List.map (fn sid =>
                List.map (fn pr =>
                  str2 (st, "-", PlIo.streamTerm sid, streamPropToTerm (st, pr)))
                  (PlIo.streamProperties (st, io, sid))) sids)
          in
            unifyRes (st, outList, PlTerm.makeList pairs)
          end
      | ("get_char", [cT]) => unifyRes (st, cT, atomT (st, PlIo.getChar (st, io, PlIo.currentInput io)))
      | ("get_char", [sT, cT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "get_char/2") in
            unifyRes (st, cT, atomT (st, PlIo.getChar (st, io, sid)))
          end
      | ("get_code", [cT]) =>
          unifyRes (st, cT, PlTerm.Int (IntInf.fromInt (PlIo.getCode (st, io, PlIo.currentInput io))))
      | ("get_code", [sT, cT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "get_code/2") in
            unifyRes (st, cT, PlTerm.Int (IntInf.fromInt (PlIo.getCode (st, io, sid))))
          end
      | ("peek_char", [cT]) => unifyRes (st, cT, atomT (st, PlIo.peekChar (st, io, PlIo.currentInput io)))
      | ("peek_char", [sT, cT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "peek_char/2") in
            unifyRes (st, cT, atomT (st, PlIo.peekChar (st, io, sid)))
          end
      | ("peek_code", [cT]) =>
          unifyRes (st, cT, PlTerm.Int (IntInf.fromInt (PlIo.peekCode (st, io, PlIo.currentInput io))))
      | ("peek_code", [sT, cT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "peek_code/2") in
            unifyRes (st, cT, PlTerm.Int (IntInf.fromInt (PlIo.peekCode (st, io, sid))))
          end
      | ("put_char", [cT]) =>
          let
            val (_, ch) = expectAtom (st, cT, "put_char/1")
            val sid = PlIo.currentOutput io
          in
            PlIo.putChar (st, io, sid, ch);
            mirrorProtocol (env, sid, ch);
            okNone
          end
      | ("put_char", [sT, cT]) =>
          let
            val sid = PlIo.resolveStream (st, io, sT, "put_char/2")
            val (_, ch) = expectAtom (st, cT, "put_char/2")
          in
            PlIo.putChar (st, io, sid, ch);
            mirrorProtocol (env, sid, ch);
            okNone
          end
      | ("put_code", [cT]) =>
          let
            val cp = expectSmallInt (st, cT, "put_code/1")
            val sid = PlIo.currentOutput io
          in
            PlIo.putCode (st, io, sid, cp);
            if Utf8.isScalar cp then mirrorProtocol (env, sid, Utf8.encode cp) else ();
            okNone
          end
      | ("put_code", [sT, cT]) =>
          let
            val sid = PlIo.resolveStream (st, io, sT, "put_code/2")
            val cp = expectSmallInt (st, cT, "put_code/2")
          in
            PlIo.putCode (st, io, sid, cp);
            if Utf8.isScalar cp then mirrorProtocol (env, sid, Utf8.encode cp) else ();
            okNone
          end
      | ("nl", []) =>
          let val sid = PlIo.currentOutput io in
            PlIo.putCode (st, io, sid, 10);
            mirrorProtocol (env, sid, "\n");
            okNone
          end
      | ("nl", [sT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "nl/1") in
            PlIo.putCode (st, io, sid, 10);
            mirrorProtocol (env, sid, "\n");
            okNone
          end
      | ("get_byte", [bT]) =>
          unifyRes (st, bT, PlTerm.Int (IntInf.fromInt (PlIo.getByte (st, io, PlIo.currentInput io))))
      | ("get_byte", [sT, bT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "get_byte/2") in
            unifyRes (st, bT, PlTerm.Int (IntInf.fromInt (PlIo.getByte (st, io, sid))))
          end
      | ("peek_byte", [bT]) =>
          unifyRes (st, bT, PlTerm.Int (IntInf.fromInt (PlIo.peekByte (st, io, PlIo.currentInput io))))
      | ("peek_byte", [sT, bT]) =>
          let val sid = PlIo.resolveStream (st, io, sT, "peek_byte/2") in
            unifyRes (st, bT, PlTerm.Int (IntInf.fromInt (PlIo.peekByte (st, io, sid))))
          end
      | ("put_byte", [bT]) =>
          let val b = expectSmallInt (st, bT, "put_byte/1") in
            PlIo.putByte (st, io, PlIo.currentOutput io, b); okNone
          end
      | ("put_byte", [sT, bT]) =>
          let
            val sid = PlIo.resolveStream (st, io, sT, "put_byte/2")
            val b = expectSmallInt (st, bT, "put_byte/2")
          in
            PlIo.putByte (st, io, sid, b); okNone
          end
      | ("read", [tOut]) => doReadTerm (PlIo.currentInput io, tOut, PlTerm.Atom PlTerm.atomNil)
      | ("read", [sT, tOut]) =>
          doReadTerm (PlIo.resolveStream (st, io, sT, "read/2"), tOut, PlTerm.Atom PlTerm.atomNil)
      | ("read_term", [tOut, optsT]) => doReadTerm (PlIo.currentInput io, tOut, optsT)
      | ("read_term", [sT, tOut, optsT]) =>
          doReadTerm (PlIo.resolveStream (st, io, sT, "read_term/3"), tOut, optsT)
      | ("write", [t]) =>
          doWriteWith (PlIo.currentOutput io, t,
            {quoted = false, ignoreOps = false, numbervars = true, maxDepth = NONE,
             variableNames = [], opTable = !(#ops env)})
      | ("write", [sT, t]) =>
          doWriteWith (PlIo.resolveStream (st, io, sT, "write/2"), t,
            {quoted = false, ignoreOps = false, numbervars = true, maxDepth = NONE,
             variableNames = [], opTable = !(#ops env)})
      | ("writeq", [t]) =>
          doWriteWith (PlIo.currentOutput io, t,
            {quoted = true, ignoreOps = false, numbervars = true, maxDepth = NONE,
             variableNames = [], opTable = !(#ops env)})
      | ("writeq", [sT, t]) =>
          doWriteWith (PlIo.resolveStream (st, io, sT, "writeq/2"), t,
            {quoted = true, ignoreOps = false, numbervars = true, maxDepth = NONE,
             variableNames = [], opTable = !(#ops env)})
      | ("write_canonical", [t]) =>
          doWriteWith (PlIo.currentOutput io, t,
            {quoted = true, ignoreOps = true, numbervars = false, maxDepth = NONE,
             variableNames = [], opTable = !(#ops env)})
      | ("write_canonical", [sT, t]) =>
          doWriteWith (PlIo.resolveStream (st, io, sT, "write_canonical/2"), t,
            {quoted = true, ignoreOps = true, numbervars = false, maxDepth = NONE,
             variableNames = [], opTable = !(#ops env)})
      | ("write_term", [t, optsT]) =>
          let val (wopts, usePortray) = parseWriteOptsEx (env, optsT) in
            doWriteWithPortray (PlIo.currentOutput io, t, wopts, usePortray)
          end
      | ("write_term", [sT, t, optsT]) =>
          let
            val sid = PlIo.resolveStream (st, io, sT, "write_term/3")
            val (wopts, usePortray) = parseWriteOptsEx (env, optsT)
          in
            doWriteWithPortray (sid, t, wopts, usePortray)
          end

      (* ---- Dynamic database (ISO 8.8 - 8.9) ---- *)
      | ("asserta", [clauseT]) =>
          let val (pi, h, b) = splitClause (st, "user", clauseT, "asserta/1") in
            ignore (PlDb.asserta (db, st, pi, h, b)); okNone
          end
      | ("asserta", [modT, clauseT]) =>
          let
            val (_, m) = expectAtom (st, modT, "asserta/2")
            val (pi, h, b) = splitClause (st, m, clauseT, "asserta/2")
          in
            ignore (PlDb.asserta (db, st, pi, h, b)); okNone
          end
      | ("assertz", [clauseT]) =>
          let val (pi, h, b) = splitClause (st, "user", clauseT, "assertz/1") in
            ignore (PlDb.assertz (db, st, pi, h, b)); okNone
          end
      | ("assertz", [modT, clauseT]) =>
          let
            val (_, m) = expectAtom (st, modT, "assertz/2")
            val (pi, h, b) = splitClause (st, m, clauseT, "assertz/2")
          in
            ignore (PlDb.assertz (db, st, pi, h, b)); okNone
          end
      | ("retract", [clauseT]) =>
          let val (pi, h, b) = splitClause (st, "user", clauseT, "retract/1") in
            if PlDb.retractFirst (db, st, pi, h, b) then okNone else failRes
          end
      | ("retractall", [headT]) =>
          let val (pi, h, _) = splitClause (st, "user", headT, "retractall/1") in
            ignore (PlDb.retractAll (db, st, pi, h)); okNone
          end
      | ("abolish", [piT]) =>
          let val pi = parsePi (st, "user", piT, "abolish/1") in
            PlDb.abolish (db, st, pi); okNone
          end
      | ("$db_abolish", [piT]) => dispatchCore (env, "abolish", [piT])
      | ("$db_snapshot", [piT, arg1T, outList]) =>
          let
            val pi = parsePi (st, "user", piT, "$db_snapshot/3")
            val () =
              if PlDb.hasProp (db, pi, PlDb.PropIncremental) then
                let
                  val tabSnap =
                    PlDb.snapshot (db, {module = "tabling", name = "$tbl_active_entry", arity = 1}, NONE)
                  val clauses =
                    case #clauses tabSnap of
                      [] => #clauses (PlDb.snapshot (db, {module = "user", name = "$tbl_active_entry", arity = 1}, NONE))
                    | cs => cs
                in
                  case clauses of
                    c :: _ =>
                      (case PlTerm.strArg (#head c, 0) of
                         SOME arg =>
                           (case PlTerm.deref arg of
                              PlTerm.Int activeId =>
                                PlTabling.recordDepPi (tb, IntInf.toInt activeId, pi)
                            | _ => ())
                       | NONE => ())
                  | [] => ()
                end
              else ()
            val snap = PlDb.snapshot (db, pi, SOME arg1T)
            val items =
              List.map (fn c =>
                let val (hc, bc) = PlDb.copyClause (st, c) in
                  str3 (st, "clause", PlTerm.Int (IntInf.fromInt (#id c)), hc, bc)
                end) (#clauses snap)
          in
            unifyRes (st, outList, PlTerm.makeList items)
          end
      | ("$db_retract_id", [piT, idT]) =>
          let
            val pi = parsePi (st, "user", piT, "$db_retract_id/2")
            val cid = expectSmallInt (st, idT, "$db_retract_id/2")
          in
            if PlDb.retractById (db, pi, cid) then okNone else failRes
          end
      | ("$db_declare_prop", [piT, propT]) =>
          let
            val pi = parsePi (st, "user", piT, "$db_declare_prop/2")
          in
            case termToProp (st, propT) of
              SOME pr => (PlDb.declareProp (db, pi, pr); okNone)
            | NONE => errDomain (st, "predicate_property", propT, "$db_declare_prop/2")
          end
      | ("$db_current_predicates", [outList]) =>
          let val pis = List.map (fn p => piToTerm (st, p)) (PlDb.currentPredicates db) in
            unifyRes (st, outList, PlTerm.makeList pis)
          end
      | ("$db_predicate_properties", [piT, outList]) =>
          let
            val pi = parsePi (st, "user", piT, "$db_predicate_properties/2")
            val ps = List.map (fn pr => propToTerm (st, pr)) (PlDb.predProps (db, pi))
          in
            unifyRes (st, outList, PlTerm.makeList ps)
          end

      (* ---- SWI-7 Strings ---- *)
      | ("string", [a]) => (case PlTerm.deref a of PlTerm.String _ => okSome tTrue | _ => failRes)
      | ("string_length", [sT, lenT]) =>
          let val s = expectText (st, sT, "string_length/2") in
            unifyRes (st, lenT, PlTerm.Int (IntInf.fromInt (Utf8.size s)))
          end
      | ("string_codes", [sT, csT]) =>
          (case PlTerm.deref sT of
             PlTerm.Var _ => unifyRes (st, sT, PlTerm.String (parseCodeList (st, csT, "string_codes/2")))
           | _ => unifyRes (st, csT, stringToCodeTerms (expectText (st, sT, "string_codes/2"))))
      | ("string_chars", [sT, csT]) =>
          (case PlTerm.deref sT of
             PlTerm.Var _ => unifyRes (st, sT, PlTerm.String (parseCharList (st, csT, "string_chars/2")))
           | _ => unifyRes (st, csT, stringToCharTerms (st, expectText (st, sT, "string_chars/2"))))
      | ("string_concat", [s1T, s2T, s3T]) =>
          (case (PlTerm.deref s1T, PlTerm.deref s2T, PlTerm.deref s3T) of
             (PlTerm.Var _, PlTerm.Var _, _) => errInst (st, "string_concat/3")
           | (PlTerm.Var _, _, _) =>
               let
                 val s2 = expectText (st, s2T, "string_concat/3")
                 val s3 = expectText (st, s3T, "string_concat/3")
               in
                 if String.isSuffix s2 s3 then
                   unifyRes (st, s1T, PlTerm.String (String.substring (s3, 0, String.size s3 - String.size s2)))
                 else failRes
               end
           | (_, PlTerm.Var _, _) =>
               let
                 val s1 = expectText (st, s1T, "string_concat/3")
                 val s3 = expectText (st, s3T, "string_concat/3")
               in
                 if String.isPrefix s1 s3 then
                   unifyRes (st, s2T, PlTerm.String (String.extract (s3, String.size s1, NONE)))
                 else failRes
               end
           | _ =>
               let
                 val s1 = expectText (st, s1T, "string_concat/3")
                 val s2 = expectText (st, s2T, "string_concat/3")
               in
                 unifyRes (st, s3T, PlTerm.String (s1 ^ s2))
               end)
      | ("sub_string", [sT, bT, lT, aftT, subT]) =>
          let
            val s = expectText (st, sT, "sub_string/5")
            val cps = Vector.fromList (Utf8.explode s)
            val n = Vector.length cps
            fun optNonNeg t =
              case PlTerm.deref t of
                PlTerm.Var _ => NONE
              | PlTerm.Int z =>
                  if IntInf.< (z, z0) then errDomain (st, "not_less_than_zero", t, "sub_string/5")
                  else SOME (IntInf.toInt z handle Overflow => n + 1)
              | other => errType (st, "integer", other, "sub_string/5")
            val bOpt = optNonNeg bT
            val lOpt = optNonNeg lT
            val aOpt = optNonNeg aftT
            val subOpt =
              case PlTerm.deref subT of
                PlTerm.Var _ => NONE
              | _ => SOME (expectText (st, subT, "sub_string/5"))
            val (b, l, aft) =
              case (bOpt, lOpt, aOpt) of
                (SOME bv, SOME lv, SOME av) => (bv, lv, av)
              | (SOME bv, SOME lv, NONE) => (bv, lv, n - bv - lv)
              | (SOME bv, NONE, SOME av) => (bv, n - bv - av, av)
              | (NONE, SOME lv, SOME av) => (n - lv - av, lv, av)
              | (SOME bv, NONE, NONE) =>
                  (case subOpt of
                     SOME ss => let val lv = Utf8.size ss in (bv, lv, n - bv - lv) end
                   | NONE => (bv, 0, n - bv))
              | _ =>
                  (case subOpt of
                     SOME ss =>
                       let
                         val lv = Utf8.size ss
                         fun findFrom i =
                           if i + lv > n then (~1, lv, ~1)
                           else if sliceCps (cps, i, lv) = ss then (i, lv, n - i - lv)
                           else findFrom (i + 1)
                       in
                         findFrom 0
                       end
                   | NONE => (0, 0, n))
          in
            if b < 0 orelse l < 0 orelse aft < 0 orelse b + l + aft <> n then failRes
            else
              let val subStr = sliceCps (cps, b, l) in
                if unifyBool (st, bT, PlTerm.Int (IntInf.fromInt b))
                   andalso unifyBool (st, lT, PlTerm.Int (IntInf.fromInt l))
                   andalso unifyBool (st, aftT, PlTerm.Int (IntInf.fromInt aft))
                   andalso unifyBool (st, subT, PlTerm.String subStr) then okNone
                else failRes
              end
          end
      | ("split_string", [sT, sepT, padT, outList]) =>
          let
            val s = expectText (st, sT, "split_string/4")
            val sepCps = Utf8.explode (expectText (st, sepT, "split_string/4"))
            val padCps = Utf8.explode (expectText (st, padT, "split_string/4"))
            fun inList (cp, xs) = List.exists (fn x => x = cp) xs
            fun isSep cp = inList (cp, sepCps)
            fun isPad cp = inList (cp, padCps)
            fun dropLeading [] = []
              | dropLeading (c :: cs) = if isPad c then dropLeading cs else c :: cs
            fun trimPad cs = List.rev (dropLeading (List.rev (dropLeading cs)))
            fun splitLoop ([], cur, acc) =
                  let val piece = trimPad (List.rev cur) in
                    List.rev (Utf8.implode piece :: acc)
                  end
              | splitLoop (c :: cs, cur, acc) =
                  if isSep c then
                    let
                      val piece = trimPad (List.rev cur)
                      val rest = if isPad c then dropLeading cs else cs
                    in
                      if List.null piece andalso isPad c then splitLoop (rest, [], acc)
                      else splitLoop (rest, [], Utf8.implode piece :: acc)
                    end
                  else splitLoop (cs, c :: cur, acc)
            val initCps = dropLeading (Utf8.explode s)
            val pieces =
              if List.null initCps andalso not (List.null padCps) then []
              else splitLoop (initCps, [], [])
          in
            unifyRes (st, outList, PlTerm.makeList (List.map PlTerm.String pieces))
          end
      | ("atom_string", [aT, sT]) =>
          (case (PlTerm.deref aT, PlTerm.deref sT) of
             (PlTerm.Var _, PlTerm.Var _) => errInst (st, "atom_string/2")
           | (PlTerm.Atom aid, _) => unifyRes (st, sT, PlTerm.String (atomStr (st, aid)))
           | (PlTerm.String s, _) => unifyRes (st, sT, PlTerm.String s)
           | (PlTerm.Var _, _) => unifyRes (st, aT, atomT (st, expectText (st, sT, "atom_string/2")))
           | (other, _) => errType (st, "atom", other, "atom_string/2"))
      | ("number_string", [nT, sT]) =>
          (case PlTerm.deref nT of
             PlTerm.Var _ =>
               let
                 val s = expectText (st, sT, "number_string/2")
                 val parsed = parseNumberString (env, s, "number_string/2")
               in
                 unifyRes (st, nT, parsed)
               end
           | _ => unifyRes (st, sT, PlTerm.String (numberToString (env, nT, "number_string/2"))))
      | ("term_string", [t, sT]) =>
          dispatchCore (env, "term_string", [t, sT, PlTerm.Atom PlTerm.atomNil])
      | ("term_string", [t, sT, optsT]) =>
          (case PlTerm.deref sT of
             PlTerm.Var _ =>
               let
                 val wopts = parseWriteOpts (env, optsT)
                 val formatted = PlIo.formatTerm (st, t, wopts)
               in
                 unifyRes (st, sT, PlTerm.String formatted)
               end
           | _ =>
               let
                 val s = expectText (st, sT, "term_string/3")
                 val ast =
                   PlParser.parseTerm (parserState env, "<string>", s ^ " .")
                   handle PlSource.SyntaxError {kind, ...} => errSyntax (st, kind, "term_string/3")
                 val rr = PlIo.astToTerm (st, ast)
               in
                 unifyRes (st, t, #term rr)
               end)
      | ("string_lower", [inT, outT]) =>
          let
            val s = expectText (st, inT, "string_lower/2")
            val lowered = Utf8.implode (List.map CodePoint.toLower (Utf8.explode s))
          in
            unifyRes (st, outT, PlTerm.String lowered)
          end
      | ("string_upper", [inT, outT]) =>
          let
            val s = expectText (st, inT, "string_upper/2")
            val uppered = Utf8.implode (List.map CodePoint.toUpper (Utf8.explode s))
          in
            unifyRes (st, outT, PlTerm.String uppered)
          end

      (* ---- SWI-7 Dicts ---- *)
      | ("is_dict", [dT]) =>
          (case PlTerm.deref dT of PlTerm.Dict _ => okSome tTrue | _ => failRes)
      | ("is_dict", [dT, tagT]) =>
          (case PlTerm.deref dT of
             PlTerm.Dict (tag, _) => unifyRes (st, tagT, tag)
           | _ => failRes)
      | ("dict_create", [dOut, tagT, dataT]) =>
          let
            val pairs = parseDictData (st, dataT, "dict_create/3")
            val dict = PlTerm.Dict (tagT, ref (sortDictPairs pairs))
          in
            unifyRes (st, dOut, dict)
          end
      | ("dict_pairs", [dT, tagT, pairsT]) =>
          (case PlTerm.deref dT of
             PlTerm.Dict (tag, kvsRef) =>
               let
                 val rawPairs = Vector.foldr op :: [] (!kvsRef)
                 val sortedByName = sortDictPairsByName (st, rawPairs)
                 val pList =
                   PlTerm.makeList (List.map (fn (k, v) =>
                     str2 (st, "-", PlTerm.Atom k, v)) sortedByName)
               in
                 if unifyBool (st, tagT, tag) andalso unifyBool (st, pairsT, pList) then okNone
                 else failRes
               end
           | PlTerm.Var _ =>
               let
                 val pairs = parseDictData (st, pairsT, "dict_pairs/3")
                 val dict = PlTerm.Dict (tagT, ref (sortDictPairs pairs))
               in
                 unifyRes (st, dT, dict)
               end
           | other => errType (st, "dict", other, "dict_pairs/3"))
      | ("get_dict", [kT, dT, vOut]) =>
          let
            val (kid, _) = expectAtom (st, kT, "get_dict/3")
            val (_, kvs) = expectDict (st, dT, "get_dict/3")
          in
            case dictLookupKey (kvs, kid) of
              SOME v => unifyRes (st, vOut, v)
            | NONE => failRes
          end
      | ("get_dict", [kT, dIn, vOut, dOut, newV]) =>
          let
            val (kid, _) = expectAtom (st, kT, "get_dict/5")
            val (tag, kvs) = expectDict (st, dIn, "get_dict/5")
          in
            case dictLookupKey (kvs, kid) of
              NONE => failRes
            | SOME oldV =>
                let val d' = PlTerm.Dict (tag, ref (dictPutOne (kvs, kid, newV))) in
                  if unifyBool (st, vOut, oldV) andalso unifyBool (st, dOut, d') then okNone
                  else failRes
                end
          end
      | ("put_dict", [newT, dIn, dOut]) =>
          let
            val (tag, kvs) = expectDict (st, dIn, "put_dict/3")
            val updates = parseDictData (st, newT, "put_dict/3")
            val kvs' = List.foldl (fn ((k, v), acc) => dictPutOne (acc, k, v)) kvs updates
          in
            unifyRes (st, dOut, PlTerm.Dict (tag, ref kvs'))
          end
      | ("put_dict", [kT, dIn, vT, dOut]) =>
          let
            val (kid, _) = expectAtom (st, kT, "put_dict/4")
            val (tag, kvs) = expectDict (st, dIn, "put_dict/4")
          in
            unifyRes (st, dOut, PlTerm.Dict (tag, ref (dictPutOne (kvs, kid, vT))))
          end
      | ("del_dict", [kT, dIn, vOut, dOut]) =>
          let
            val (kid, _) = expectAtom (st, kT, "del_dict/4")
            val (tag, kvs) = expectDict (st, dIn, "del_dict/4")
          in
            case dictDeleteOne (kvs, kid) of
              NONE => failRes
            | SOME (v, kvs') =>
                if unifyBool (st, vOut, v) andalso unifyBool (st, dOut, PlTerm.Dict (tag, ref kvs')) then okNone
                else failRes
          end
      | ("select_dict", [subT, bigT, restOut]) =>
          let
            val (subTag, subKvs) = expectDict (st, subT, "select_dict/3")
            val (bigTag, bigKvs) = expectDict (st, bigT, "select_dict/3")
            val mark = PlTerm.trailMark st
            val _ = PlTerm.bumpCpGen st
            fun matchAll (i, remKvs) =
              if i >= Vector.length subKvs then SOME remKvs
              else
                let val (k, sv) = Vector.sub (subKvs, i) in
                  case dictDeleteOne (remKvs, k) of
                    NONE => NONE
                  | SOME (bv, rem') =>
                      if unifyBool (st, sv, bv) then matchAll (i + 1, rem')
                      else NONE
                end
          in
            if not (unifyBool (st, subTag, bigTag)) then
              (PlTerm.trailUndo st mark; failRes)
            else
              case matchAll (0, bigKvs) of
                NONE => (PlTerm.trailUndo st mark; failRes)
              | SOME remKvs =>
                  if unifyBool (st, restOut, PlTerm.Dict (PlTerm.freshVar st, ref remKvs)) then okNone
                  else (PlTerm.trailUndo st mark; failRes)
          end
      | ("dict_unify_partial", [d1T, d2T]) =>
          let
            val (_, kvs1) = expectDict (st, d1T, ">:</2")
            val (_, kvs2) = expectDict (st, d2T, ">:</2")
            val mark = PlTerm.trailMark st
            val _ = PlTerm.bumpCpGen st
            fun go i =
              if i >= Vector.length kvs1 then true
              else
                let val (k, v1) = Vector.sub (kvs1, i) in
                  case dictLookupKey (kvs2, k) of
                    NONE => go (i + 1)
                  | SOME v2 => if unifyBool (st, v1, v2) then go (i + 1) else false
                end
          in
            if go 0 then okNone else (PlTerm.trailUndo st mark; failRes)
          end
      | (">:<", [d1T, d2T]) => dispatchCore (env, "dict_unify_partial", [d1T, d2T])
      | ("dict_subsumes", [d1T, d2T]) =>
          let
            val (tag1, kvs1) = expectDict (st, d1T, ":</2")
            val (tag2, kvs2) = expectDict (st, d2T, ":</2")
            val mark = PlTerm.trailMark st
            val _ = PlTerm.bumpCpGen st
            fun go i =
              if i >= Vector.length kvs1 then true
              else
                let val (k, v1) = Vector.sub (kvs1, i) in
                  case dictLookupKey (kvs2, k) of
                    NONE => false
                  | SOME v2 => if unifyBool (st, v1, v2) then go (i + 1) else false
                end
          in
            if unifyBool (st, tag1, tag2) andalso go 0 then okNone
            else (PlTerm.trailUndo st mark; failRes)
          end
      | (":<", [d1T, d2T]) => dispatchCore (env, "dict_subsumes", [d1T, d2T])
      | ("b_set_dict", [kT, dTerm, vT]) =>
          let
            val (kid, _) = expectAtom (st, kT, "b_set_dict/3")
            val (_, kvsRef) = expectDictMut (st, dTerm, "b_set_dict/3")
            val oldKvs = !kvsRef
          in
            case dictLookupKey (oldKvs, kid) of
              NONE => errDomain (st, "dict_key", kT, "b_set_dict/3")
            | SOME _ =>
                (#dictTrail env := (kvsRef, oldKvs) :: !(#dictTrail env);
                 kvsRef := dictPutOne (oldKvs, kid, vT);
                 okNone)
          end
      | ("nb_set_dict", [kT, dTerm, vT]) =>
          let
            val (kid, _) = expectAtom (st, kT, "nb_set_dict/3")
            val (_, kvsRef) = expectDictMut (st, dTerm, "nb_set_dict/3")
            val oldKvs = !kvsRef
          in
            case dictLookupKey (oldKvs, kid) of
              NONE => errDomain (st, "dict_key", kT, "nb_set_dict/3")
            | SOME _ =>
                (kvsRef := dictPutOne (oldKvs, kid, PlTerm.copyTerm st vT);
                 okNone)
          end
      | ("nb_link_dict", [kT, dTerm, vT]) =>
          let
            val (kid, _) = expectAtom (st, kT, "nb_link_dict/3")
            val (_, kvsRef) = expectDictMut (st, dTerm, "nb_link_dict/3")
            val oldKvs = !kvsRef
          in
            case dictLookupKey (oldKvs, kid) of
              NONE => errDomain (st, "dict_key", kT, "nb_link_dict/3")
            | SOME _ =>
                (kvsRef := dictPutOne (oldKvs, kid, vT);
                 okNone)
          end

      (* ---- Attributed Variables (M19) ---- *)
      | ("attvar", [vT]) =>
          (case PlTerm.deref vT of
             PlTerm.Var (ref (PlTerm.Unbound (_, _, PlTerm.AttrEntry _))) => okSome tTrue
           | _ => failRes)
      | ("put_attr", [vT, mT, valT]) =>
          let val (mid, _) = expectAtom (st, mT, "put_attr/3") in
            if PlTerm.putAttr st (vT, mid, valT) then okNone
            else errType (st, "variable", vT, "put_attr/3")
          end
      | ("get_attr", [vT, mT]) =>
          let val (mid, _) = expectAtom (st, mT, "get_attr/2") in
            case PlTerm.getAttr (vT, mid) of
              SOME aval => okSome aval
            | NONE => failRes
          end
      | ("get_attr", [vT, mT, valOut]) =>
          let val (mid, _) = expectAtom (st, mT, "get_attr/3") in
            case PlTerm.getAttr (vT, mid) of
              SOME aval => unifyRes (st, valOut, aval)
            | NONE => failRes
          end
      | ("del_attr", [vT, mT]) =>
          let val (mid, _) = expectAtom (st, mT, "del_attr/2") in
            PlTerm.delAttr st (vT, mid); okNone
          end
      | ("get_attrs", [vT, attrsOut]) =>
          (case PlTerm.deref vT of
             PlTerm.Var (ref (PlTerm.Unbound (_, _, attrs as PlTerm.AttrEntry _))) =>
               unifyRes (st, attrsOut, attrChainToTerm (st, attrs))
           | _ => failRes)
      | ("put_attrs", [vT, attrsT]) =>
          (case PlTerm.deref vT of
             PlTerm.Var (ref (PlTerm.Unbound (_, _, curAttrs))) =>
               let
                 fun clearAll PlTerm.AttrNil = ()
                   | clearAll (PlTerm.AttrEntry (m, _, r)) = (PlTerm.delAttr st (vT, m); clearAll r)
                 val newPairs = termToAttrList (st, attrsT, "put_attrs/2")
               in
                 clearAll curAttrs;
                 List.app (fn (m, v) => ignore (PlTerm.putAttr st (vT, m, v))) newPairs;
                 okNone
               end
           | other => errType (st, "variable", other, "put_attrs/2"))
      | ("del_attrs", [vT]) =>
          (case PlTerm.deref vT of
             PlTerm.Var (ref (PlTerm.Unbound (_, _, curAttrs))) =>
               let
                 fun clearAll PlTerm.AttrNil = ()
                   | clearAll (PlTerm.AttrEntry (m, _, r)) = (PlTerm.delAttr st (vT, m); clearAll r)
               in
                 clearAll curAttrs;
                 okNone
               end
           | _ => okNone)

      (* ---- CLP(B) Primitives ---- *)
      | ("$clpb_sat", [formulaT, unitsOut]) =>
          (case PlSolvers.clpbSat (sv, st, formulaT) of
             NONE => failRes
           | SOME units =>
               let
                 val uTerms =
                   List.map (fn (v, b) =>
                     let
                       val vt = case PlSolvers.clpbVarTerm (sv, v) of SOME t => t | NONE => PlTerm.Int (IntInf.fromInt v)
                     in
                       str2 (st, "=", vt, PlTerm.Int (if b then z1 else z0))
                     end) units
               in
                 unifyRes (st, unitsOut, PlTerm.makeList uTerms)
               end)
      | ("$clpb_taut", [formulaT, tOut]) =>
          (case PlSolvers.clpbTaut (sv, st, formulaT) of
             NONE => failRes
           | SOME b => unifyRes (st, tOut, PlTerm.Int (if b then z1 else z0)))
      | ("$clpb_sat_count", [varsT, formulaT, countOut]) =>
          let
            val vs = List.map (fn vt => PlSolvers.clpbVarId (sv, st, vt)) (listToSml (st, varsT, "$clpb_sat_count/3"))
            val fOpt = case PlTerm.deref formulaT of PlTerm.Int z => if z = z1 then NONE else SOME formulaT | _ => SOME formulaT
            val cnt = PlSolvers.clpbSatCount (sv, st, vs, fOpt)
          in
            unifyRes (st, countOut, PlTerm.Int cnt)
          end
      | ("$clpb_weighted_max", [weightsT, varsT, maxOut]) =>
          let
            val ws = List.map (fn w => expectInt (st, w, "$clpb_weighted_max/3")) (listToSml (st, weightsT, "$clpb_weighted_max/3"))
            val vTerms = listToSml (st, varsT, "$clpb_weighted_max/3")
            val bvars = List.map (fn vt => PlSolvers.clpbVarId (sv, st, vt)) vTerms
            val pairs = ListPair.zip (bvars, ws)
          in
            case PlSolvers.clpbWeightedMax (sv, st, pairs, NONE) of
              NONE => failRes
            | SOME (bestW, assign) =>
                let
                  fun applyAssign [] = true
                    | applyAssign ((bv, b) :: rest) =
                        (case PlSolvers.clpbVarTerm (sv, bv) of
                           SOME vt => unifyBool (st, vt, PlTerm.Int (if b then z1 else z0)) andalso applyAssign rest
                         | NONE => applyAssign rest)
                in
                  if unifyBool (st, maxOut, PlTerm.Int bestW) andalso applyAssign assign then okNone
                  else failRes
                end
          end
      | ("$clpb_label_one", [assignOut]) =>
          (case PlSolvers.clpbLabelOne (sv, st, NONE) of
             NONE => failRes
           | SOME assign =>
               let
                 val terms =
                   List.map (fn (bv, b) =>
                     let val vt = case PlSolvers.clpbVarTerm (sv, bv) of SOME t => t | NONE => PlTerm.Int (IntInf.fromInt bv) in
                       str2 (st, "=", vt, PlTerm.Int (if b then z1 else z0))
                     end) assign
               in
                 unifyRes (st, assignOut, PlTerm.makeList terms)
               end)
      | ("$clpb_models", [varsT, modelsOut]) =>
          let
            val bvars = List.map (fn vt => PlSolvers.clpbVarId (sv, st, vt)) (listToSml (st, varsT, "$clpb_models/2"))
            val ms = PlSolvers.clpbModels (sv, st, bvars, NONE, NONE)
            val mTerms =
              List.map (fn m =>
                PlTerm.makeList (List.map (fn (_, b) => PlTerm.Int (if b then z1 else z0)) m)) ms
          in
            unifyRes (st, modelsOut, PlTerm.makeList mTerms)
          end
      | ("$clpb_implied_units", [unitsOut]) =>
          let
            val uTerms =
              List.map (fn (bv, b) =>
                let val vt = case PlSolvers.clpbVarTerm (sv, bv) of SOME t => t | NONE => PlTerm.Int (IntInf.fromInt bv) in
                  str2 (st, "=", vt, PlTerm.Int (if b then z1 else z0))
                end) (PlSolvers.clpbImpliedUnits sv)
          in
            unifyRes (st, unitsOut, PlTerm.makeList uTerms)
          end

      (* ---- CLP(Q) Primitives ---- *)
      | ("$clpq_var", [vOut]) => unifyRes (st, vOut, PlTerm.Int (IntInf.fromInt (PlSolvers.clpqFreshVar sv)))
      | ("$clpq_add", [termsT, constT, relT]) =>
          let
            val lin = parseRatLin (st, termsT, constT, "$clpq_add/3")
            val rel = parseSimplexRel (st, relT, "$clpq_add/3")
          in
            if PlSolvers.clpqAdd (sv, lin, rel) then okNone else failRes
          end
      | ("$clpq_entailed", [termsT, constT, relT]) =>
          let
            val lin = parseRatLin (st, termsT, constT, "$clpq_entailed/3")
            val rel = parseSimplexRel (st, relT, "$clpq_entailed/3")
          in
            if PlSolvers.clpqEntailed (sv, lin, rel) then okSome tTrue else failRes
          end
      | ("$clpq_inf", [termsT, constT, resOut]) =>
          let val lin = parseRatLin (st, termsT, constT, "$clpq_inf/3") in
            case PlSolvers.clpqInf (sv, lin) of
              RationalSimplex.Infeasible => failRes
            | RationalSimplex.Unbounded => unifyRes (st, resOut, atomT (st, "unbounded"))
            | RationalSimplex.Optimal (v, strict) =>
                unifyRes (st, resOut, str2 (st, "optimal", ratToTerm v, atomT (st, if strict then "true" else "false")))
          end
      | ("$clpq_sup", [termsT, constT, resOut]) =>
          let val lin = parseRatLin (st, termsT, constT, "$clpq_sup/3") in
            case PlSolvers.clpqSup (sv, lin) of
              RationalSimplex.Infeasible => failRes
            | RationalSimplex.Unbounded => unifyRes (st, resOut, atomT (st, "unbounded"))
            | RationalSimplex.Optimal (v, strict) =>
                unifyRes (st, resOut, str2 (st, "optimal", ratToTerm v, atomT (st, if strict then "true" else "false")))
          end
      | ("$clpq_minimize", [termsT, constT]) =>
          if PlSolvers.clpqMinimize (sv, parseRatLin (st, termsT, constT, "$clpq_minimize/2")) then okNone else failRes
      | ("$clpq_maximize", [termsT, constT]) =>
          if PlSolvers.clpqMaximize (sv, parseRatLin (st, termsT, constT, "$clpq_maximize/2")) then okNone else failRes
      | ("$clpq_bb_inf", [intsT, termsT, constT, epsT, bestOut, assignOut]) =>
          let
            val ivs = List.map (fn x => expectSmallInt (st, x, "$clpq_bb_inf/6")) (listToSml (st, intsT, "$clpq_bb_inf/6"))
            val lin = parseRatLin (st, termsT, constT, "$clpq_bb_inf/6")
            val eps = termToRat (st, epsT, "$clpq_bb_inf/6")
          in
            case PlSolvers.clpqBbInf (sv, ivs, lin, eps) of
              NONE => failRes
            | SOME (best, assign) =>
                let
                  val aList = PlTerm.makeList (List.map (fn (v, q) =>
                    str2 (st, "-", PlTerm.Int (IntInf.fromInt v), ratToTerm q)) assign)
                in
                  if unifyBool (st, bestOut, ratToTerm best) andalso unifyBool (st, assignOut, aList) then okNone
                  else failRes
                end
          end
      | ("$clpq_project", [keepT, outList]) =>
          let
            val ks = List.map (fn x => expectSmallInt (st, x, "$clpq_project/2")) (listToSml (st, keepT, "$clpq_project/2"))
            val proj = PlSolvers.clpqProject (sv, ks)
            val terms =
              List.map (fn ((ts, c), rel) =>
                str3 (st, "lin",
                  PlTerm.makeList (List.map (fn (v, q) => str2 (st, "-", PlTerm.Int (IntInf.fromInt v), ratToTerm q)) ts),
                  ratToTerm c,
                  atomT (st, simplexRelToAtom rel))) proj
          in
            unifyRes (st, outList, PlTerm.makeList terms)
          end
      | ("$clpq_fixed", [vT, valOut]) =>
          (case PlSolvers.clpqFixed (sv, expectSmallInt (st, vT, "$clpq_fixed/2")) of
             NONE => failRes
           | SOME q => unifyRes (st, valOut, ratToTerm q))

      (* ---- CLP(R) Primitives ---- *)
      | ("$clpr_var", [vOut]) => unifyRes (st, vOut, PlTerm.Int (IntInf.fromInt (PlSolvers.clprFreshVar sv)))
      | ("$clpr_add", [termsT, constT, relT]) =>
          let
            val lin = parseFloatLin (st, termsT, constT, "$clpr_add/3")
            val rel = parseFloatSimplexRel (st, relT, "$clpr_add/3")
          in
            if PlSolvers.clprAdd (sv, lin, rel) then okNone else failRes
          end
      | ("$clpr_entailed", [termsT, constT, relT]) =>
          let
            val lin = parseFloatLin (st, termsT, constT, "$clpr_entailed/3")
            val rel = parseFloatSimplexRel (st, relT, "$clpr_entailed/3")
          in
            if PlSolvers.clprEntailed (sv, lin, rel) then okSome tTrue else failRes
          end
      | ("$clpr_inf", [termsT, constT, resOut]) =>
          let val lin = parseFloatLin (st, termsT, constT, "$clpr_inf/3") in
            case PlSolvers.clprInf (sv, lin) of
              FloatSimplex.Infeasible => failRes
            | FloatSimplex.Unbounded => unifyRes (st, resOut, atomT (st, "unbounded"))
            | FloatSimplex.Optimal (v, strict) =>
                unifyRes (st, resOut, str2 (st, "optimal", PlTerm.Float v, atomT (st, if strict then "true" else "false")))
          end
      | ("$clpr_sup", [termsT, constT, resOut]) =>
          let val lin = parseFloatLin (st, termsT, constT, "$clpr_sup/3") in
            case PlSolvers.clprSup (sv, lin) of
              FloatSimplex.Infeasible => failRes
            | FloatSimplex.Unbounded => unifyRes (st, resOut, atomT (st, "unbounded"))
            | FloatSimplex.Optimal (v, strict) =>
                unifyRes (st, resOut, str2 (st, "optimal", PlTerm.Float v, atomT (st, if strict then "true" else "false")))
          end
      | ("$clpr_minimize", [termsT, constT]) =>
          if PlSolvers.clprMinimize (sv, parseFloatLin (st, termsT, constT, "$clpr_minimize/2")) then okNone else failRes
      | ("$clpr_maximize", [termsT, constT]) =>
          if PlSolvers.clprMaximize (sv, parseFloatLin (st, termsT, constT, "$clpr_maximize/2")) then okNone else failRes
      | ("$clpr_bb_inf", [intsT, termsT, constT, epsT, bestOut, assignOut]) =>
          let
            val ivs = List.map (fn x => expectSmallInt (st, x, "$clpr_bb_inf/6")) (listToSml (st, intsT, "$clpr_bb_inf/6"))
            val lin = parseFloatLin (st, termsT, constT, "$clpr_bb_inf/6")
            val eps = termToReal (st, epsT, "$clpr_bb_inf/6")
          in
            case PlSolvers.clprBbInf (sv, ivs, lin, eps) of
              NONE => failRes
            | SOME (best, assign) =>
                let
                  val aList = PlTerm.makeList (List.map (fn (v, r) =>
                    str2 (st, "-", PlTerm.Int (IntInf.fromInt v), PlTerm.Float r)) assign)
                in
                  if unifyBool (st, bestOut, PlTerm.Float best) andalso unifyBool (st, assignOut, aList) then okNone
                  else failRes
                end
          end
      | ("$clpr_project", [keepT, outList]) =>
          let
            val ks = List.map (fn x => expectSmallInt (st, x, "$clpr_project/2")) (listToSml (st, keepT, "$clpr_project/2"))
            val proj = PlSolvers.clprProject (sv, ks)
            val terms =
              List.map (fn ((ts, c), rel) =>
                str3 (st, "lin",
                  PlTerm.makeList (List.map (fn (v, r) => str2 (st, "-", PlTerm.Int (IntInf.fromInt v), PlTerm.Float r)) ts),
                  PlTerm.Float c,
                  atomT (st, floatSimplexRelToAtom rel))) proj
          in
            unifyRes (st, outList, PlTerm.makeList terms)
          end
      | ("$clpr_fixed", [vT, valOut]) =>
          (case PlSolvers.clprFixed (sv, expectSmallInt (st, vT, "$clpr_fixed/2")) of
             NONE => failRes
           | SOME r => unifyRes (st, valOut, PlTerm.Float r))

      (* ---- CLP(FD) Primitives ---- *)
      | ("$clpfd_new_var", [domT, vOut]) =>
          let
            val d = parseFdDomain (st, domT, "$clpfd_new_var/2")
            val v = PlSolvers.clpfdNewVar (sv, d)
          in
            unifyRes (st, vOut, PlTerm.Int (IntInf.fromInt v))
          end
      | ("$clpfd_domain", [vT, domOut]) =>
          let val d = PlSolvers.clpfdDomain (sv, expectSmallInt (st, vT, "$clpfd_domain/2")) in
            unifyRes (st, domOut, fdDomainToTerm (st, d))
          end
      | ("$clpfd_in", [vT, domT]) =>
          if PlSolvers.clpfdIn (sv, expectSmallInt (st, vT, "$clpfd_in/2"), parseFdDomain (st, domT, "$clpfd_in/2")) then
            okNone
          else failRes
      | ("$clpfd_linear", [termsT, relT, rhsT]) =>
          if PlSolvers.clpfdLinear (sv, parseFdLinearTerms (st, termsT, "$clpfd_linear/3"),
                                    parseFdRel (st, relT, "$clpfd_linear/3"),
                                    expectInt (st, rhsT, "$clpfd_linear/3")) then okNone
          else failRes
      | ("$clpfd_mul", [xT, yT, zT]) =>
          if PlSolvers.clpfdMul (sv, expectSmallInt (st, xT, "$clpfd_mul/3"),
                                 expectSmallInt (st, yT, "$clpfd_mul/3"),
                                 expectSmallInt (st, zT, "$clpfd_mul/3")) then okNone
          else failRes
      | ("$clpfd_div_mod", [xT, yT, qT, rT]) =>
          if PlSolvers.clpfdDivMod (sv, expectSmallInt (st, xT, "$clpfd_div_mod/4"),
                                    expectSmallInt (st, yT, "$clpfd_div_mod/4"),
                                    expectSmallInt (st, qT, "$clpfd_div_mod/4"),
                                    expectSmallInt (st, rT, "$clpfd_div_mod/4")) then okNone
          else failRes
      | ("$clpfd_quot_rem", [xT, yT, qT, rT]) =>
          if PlSolvers.clpfdQuotRem (sv, expectSmallInt (st, xT, "$clpfd_quot_rem/4"),
                                     expectSmallInt (st, yT, "$clpfd_quot_rem/4"),
                                     expectSmallInt (st, qT, "$clpfd_quot_rem/4"),
                                     expectSmallInt (st, rT, "$clpfd_quot_rem/4")) then okNone
          else failRes
      | ("$clpfd_abs", [xT, yT]) =>
          if PlSolvers.clpfdAbs (sv, expectSmallInt (st, xT, "$clpfd_abs/2"),
                                 expectSmallInt (st, yT, "$clpfd_abs/2")) then okNone
          else failRes
      | ("$clpfd_reify_linear", [bT, termsT, relT, rhsT]) =>
          if PlSolvers.clpfdReifyLinear (sv, expectSmallInt (st, bT, "$clpfd_reify_linear/4"),
                                         parseFdLinearTerms (st, termsT, "$clpfd_reify_linear/4"),
                                         parseFdRel (st, relT, "$clpfd_reify_linear/4"),
                                         expectInt (st, rhsT, "$clpfd_reify_linear/4")) then okNone
          else failRes
      | ("$clpfd_reify_domain", [bT, xT, domT]) =>
          if PlSolvers.clpfdReifyDomain (sv, expectSmallInt (st, bT, "$clpfd_reify_domain/3"),
                                         expectSmallInt (st, xT, "$clpfd_reify_domain/3"),
                                         parseFdDomain (st, domT, "$clpfd_reify_domain/3")) then okNone
          else failRes
      | ("$clpfd_bool", [opT, varsT]) =>
          let
            val opK =
              case #2 (expectAtom (st, opT, "$clpfd_bool/2")) of
                "not" => PlSolvers.FdNot
              | "and" => PlSolvers.FdAnd
              | "or" => PlSolvers.FdOr
              | "xor" => PlSolvers.FdXor
              | "imp" => PlSolvers.FdImp
              | "equiv" => PlSolvers.FdEquiv
              | _ => errDomain (st, "fd_bool_op", opT, "$clpfd_bool/2")
            val vs = List.map (fn x => expectSmallInt (st, x, "$clpfd_bool/2")) (listToSml (st, varsT, "$clpfd_bool/2"))
          in
            if PlSolvers.clpfdBool (sv, opK, vs) then okNone else failRes
          end
      | ("$clpfd_all_different", [varsT]) =>
          let val vs = List.map (fn x => expectSmallInt (st, x, "$clpfd_all_different/1")) (listToSml (st, varsT, "$clpfd_all_different/1")) in
            if PlSolvers.clpfdAllDifferent (sv, vs) then okNone else failRes
          end
      | ("$clpfd_all_distinct", [varsT]) =>
          let val vs = List.map (fn x => expectSmallInt (st, x, "$clpfd_all_distinct/1")) (listToSml (st, varsT, "$clpfd_all_distinct/1")) in
            if PlSolvers.clpfdAllDistinct (sv, vs) then okNone else failRes
          end
      | ("$clpfd_gcc", [varsT, countsT, closedT]) =>
          let
            val vs = List.map (fn x => expectSmallInt (st, x, "$clpfd_gcc/3")) (listToSml (st, varsT, "$clpfd_gcc/3"))
            val counts =
              List.map (fn p =>
                case compoundParts (st, p) of
                  SOME (_, "-", 2, [kT, cT]) => (expectInt (st, kT, "$clpfd_gcc/3"), expectSmallInt (st, cT, "$clpfd_gcc/3"))
                | _ => errDomain (st, "gcc_pair", p, "$clpfd_gcc/3")) (listToSml (st, countsT, "$clpfd_gcc/3"))
            val closed = #2 (expectAtom (st, closedT, "$clpfd_gcc/3")) = "true"
          in
            if PlSolvers.clpfdGcc (sv, vs, counts, closed) then okNone else failRes
          end
      | ("$clpfd_element", [idxT, arrT, valT]) =>
          let
            val arr = Vector.fromList (List.map (fn x => expectSmallInt (st, x, "$clpfd_element/3")) (listToSml (st, arrT, "$clpfd_element/3")))
          in
            if PlSolvers.clpfdElement (sv, expectSmallInt (st, idxT, "$clpfd_element/3"), arr,
                                       expectSmallInt (st, valT, "$clpfd_element/3")) then okNone
            else failRes
          end
      | ("$clpfd_tuples_in", [rowsT, tupsT]) =>
          let
            val rows =
              List.map (fn r => List.map (fn x => expectSmallInt (st, x, "$clpfd_tuples_in/2")) (listToSml (st, r, "$clpfd_tuples_in/2")))
                (listToSml (st, rowsT, "$clpfd_tuples_in/2"))
            val tups =
              List.map (fn r => List.map (fn x => expectInt (st, x, "$clpfd_tuples_in/2")) (listToSml (st, r, "$clpfd_tuples_in/2")))
                (listToSml (st, tupsT, "$clpfd_tuples_in/2"))
          in
            if PlSolvers.clpfdTuplesIn (sv, rows, tups) then okNone else failRes
          end
      | ("$clpfd_cumulative", [tasksT, limT]) =>
          let
            val tasks =
              List.map (fn tk =>
                case compoundParts (st, tk) of
                  SOME (_, "task", 4, [s, d, e, h]) =>
                    {start = expectSmallInt (st, s, "$clpfd_cumulative/2"),
                     dur = expectSmallInt (st, d, "$clpfd_cumulative/2"),
                     end_ = expectSmallInt (st, e, "$clpfd_cumulative/2"),
                     height = expectSmallInt (st, h, "$clpfd_cumulative/2")}
                | _ => errDomain (st, "cumulative_task", tk, "$clpfd_cumulative/2")) (listToSml (st, tasksT, "$clpfd_cumulative/2"))
          in
            if PlSolvers.clpfdCumulative (sv, tasks, expectSmallInt (st, limT, "$clpfd_cumulative/2")) then okNone
            else failRes
          end
      | ("$clpfd_circuit", [succsT]) =>
          let
            val succs = Vector.fromList (List.map (fn x => expectSmallInt (st, x, "$clpfd_circuit/1")) (listToSml (st, succsT, "$clpfd_circuit/1")))
          in
            if PlSolvers.clpfdCircuit (sv, succs) then okNone else failRes
          end
      | ("$clpfd_automaton", [varsT, s0T, accT, transT]) =>
          let
            val vs = List.map (fn x => expectSmallInt (st, x, "$clpfd_automaton/4")) (listToSml (st, varsT, "$clpfd_automaton/4"))
            val s0 = expectSmallInt (st, s0T, "$clpfd_automaton/4")
            val accs = List.map (fn x => expectSmallInt (st, x, "$clpfd_automaton/4")) (listToSml (st, accT, "$clpfd_automaton/4"))
            val trans =
              List.map (fn tr =>
                case compoundParts (st, tr) of
                  SOME (_, "arc", 3, [f, sym, t]) =>
                    (expectSmallInt (st, f, "$clpfd_automaton/4"),
                     expectInt (st, sym, "$clpfd_automaton/4"),
                     expectSmallInt (st, t, "$clpfd_automaton/4"))
                | _ => errDomain (st, "automaton_arc", tr, "$clpfd_automaton/4")) (listToSml (st, transT, "$clpfd_automaton/4"))
          in
            if PlSolvers.clpfdAutomaton (sv, vs, s0, accs, trans) then okNone else failRes
          end
      | ("$clpfd_lex_chain", [rowsT]) =>
          let
            val rows =
              List.map (fn r => List.map (fn x => expectSmallInt (st, x, "$clpfd_lex_chain/1")) (listToSml (st, r, "$clpfd_lex_chain/1")))
                (listToSml (st, rowsT, "$clpfd_lex_chain/1"))
          in
            if PlSolvers.clpfdLexChain (sv, rows) then okNone else failRes
          end
      | ("$clpfd_label", [varsT, optsT, solsOut]) =>
          let
            val vs = List.map (fn x => expectSmallInt (st, x, "$clpfd_label/3")) (listToSml (st, varsT, "$clpfd_label/3"))
            val optList = listToSml (st, optsT, "$clpfd_label/3")
            val selRef = ref FdSolver.Leftmost
            val ordRef = ref FdSolver.Up
            val objRef = ref FdSolver.NoObj
            val limRef : int option ref = ref NONE
            val () =
              List.app (fn oT =>
                case PlTerm.deref oT of
                  PlTerm.Atom aid =>
                    (case atomStr (st, aid) of
                       "leftmost" => selRef := FdSolver.Leftmost
                     | "ff" => selRef := FdSolver.FirstFail
                     | "ffc" => selRef := FdSolver.FirstFailConstrained
                     | "min" => selRef := FdSolver.MinBound
                     | "max" => selRef := FdSolver.MaxBound
                     | "up" => ordRef := FdSolver.Up
                     | "down" => ordRef := FdSolver.Down
                     | "bisect" => ordRef := FdSolver.Bisect
                     | "enum" => ordRef := FdSolver.Up
                     | _ => errDomain (st, "labeling_option", oT, "$clpfd_label/3"))
                | _ =>
                    (case compoundParts (st, oT) of
                       SOME (_, "min", 1, [vT]) => objRef := FdSolver.Minimize (expectSmallInt (st, vT, "$clpfd_label/3"))
                     | SOME (_, "max", 1, [vT]) => objRef := FdSolver.Maximize (expectSmallInt (st, vT, "$clpfd_label/3"))
                     | SOME (_, "limit", 1, [nT]) => limRef := SOME (expectSmallInt (st, nT, "$clpfd_label/3"))
                     | _ => errDomain (st, "labeling_option", oT, "$clpfd_label/3"))) optList
            val sols =
              PlSolvers.clpfdLabelAll (sv, {vars = vs, sel = !selRef, ord = !ordRef, obj = !objRef}, !limRef)
            val solTerms =
              List.map (fn s => PlTerm.makeList (List.map (fn (_, z) => PlTerm.Int z) s)) sols
          in
            unifyRes (st, solsOut, PlTerm.makeList solTerms)
          end
      | ("$clpfd_fdset_op", [opT, aT, bT, resOut]) =>
          let
            val resDom =
              case #2 (expectAtom (st, opT, "$clpfd_fdset_op/4")) of
                "union" => PlSolvers.clpfdFdSetOp (PlSolvers.FdSetUnion (parseFdDomain (st, aT, "$clpfd_fdset_op/4"), parseFdDomain (st, bT, "$clpfd_fdset_op/4")))
              | "inter" => PlSolvers.clpfdFdSetOp (PlSolvers.FdSetInter (parseFdDomain (st, aT, "$clpfd_fdset_op/4"), parseFdDomain (st, bT, "$clpfd_fdset_op/4")))
              | "diff" => PlSolvers.clpfdFdSetOp (PlSolvers.FdSetDiff (parseFdDomain (st, aT, "$clpfd_fdset_op/4"), parseFdDomain (st, bT, "$clpfd_fdset_op/4")))
              | "complement" => PlSolvers.clpfdFdSetOp (PlSolvers.FdSetComplement (parseFdDomain (st, aT, "$clpfd_fdset_op/4")))
              | "add_element" => PlSolvers.clpfdFdSetOp (PlSolvers.FdSetAddElem (parseFdDomain (st, aT, "$clpfd_fdset_op/4"), expectInt (st, bT, "$clpfd_fdset_op/4")))
              | "del_element" => PlSolvers.clpfdFdSetOp (PlSolvers.FdSetDelElem (parseFdDomain (st, aT, "$clpfd_fdset_op/4"), expectInt (st, bT, "$clpfd_fdset_op/4")))
              | _ => errDomain (st, "fdset_op", opT, "$clpfd_fdset_op/4")
          in
            unifyRes (st, resOut, fdDomainToTerm (st, resDom))
          end
      | ("$clpfd_info", [vT, infoOut]) =>
          let
            val info = PlSolvers.clpfdInfo (sv, expectSmallInt (st, vT, "$clpfd_info/2"))
            val szTerm =
              case #size info of
                SOME n => PlTerm.Int n
              | NONE => atomT (st, "sup")
            val t = strN (st, "fd_info", [
              fdDomainToTerm (st, #domain info),
              fdBoundToTerm (st, #min info),
              fdBoundToTerm (st, #max info),
              szTerm,
              PlTerm.Int (IntInf.fromInt (#degree info))
            ])
          in
            unifyRes (st, infoOut, t)
          end

      (* ---- CHR Primitives ---- *)
      | ("$chr_add", [fidT, argsT, idOut]) =>
          let
            val fid = expectSmallInt (st, fidT, "$chr_add/3")
            val argVec = Vector.fromList (listToSml (st, argsT, "$chr_add/3"))
            val id = PlSolvers.chrStoreAdd (sv, fid, argVec)
          in
            unifyRes (st, idOut, PlTerm.Int (IntInf.fromInt id))
          end
      | ("$chr_kill", [idT]) =>
          if PlSolvers.chrStoreKill (sv, expectSmallInt (st, idT, "$chr_kill/1")) then okNone else failRes
      | ("$chr_alive", [idT]) =>
          if PlSolvers.chrStoreAlive (sv, expectSmallInt (st, idT, "$chr_alive/1")) then okSome tTrue else failRes
      | ("$chr_lookup", [fidT, outList]) =>
          let
            val entries = PlSolvers.chrStoreLookup (sv, expectSmallInt (st, fidT, "$chr_lookup/2"))
            val terms =
              List.map (fn (id, aVec) =>
                str2 (st, "chr", PlTerm.Int (IntInf.fromInt id), PlTerm.makeList (Vector.foldr op :: [] aVec))) entries
          in
            unifyRes (st, outList, PlTerm.makeList terms)
          end
      | ("$chr_all", [outList]) =>
          let
            val entries = PlSolvers.chrStoreAll sv
            val terms =
              List.map (fn (id, fid, aVec) =>
                str3 (st, "chr", PlTerm.Int (IntInf.fromInt id), PlTerm.Int (IntInf.fromInt fid),
                      PlTerm.makeList (Vector.foldr op :: [] aVec))) entries
          in
            unifyRes (st, outList, PlTerm.makeList terms)
          end
      | ("$chr_get", [idT, keyOut, termOut]) =>
          (case PlSolvers.chrStoreGet (sv, expectSmallInt (st, idT, "$chr_get/3")) of
             NONE => failRes
           | SOME (fid, aVec) =>
               let val n = Vector.length aVec in
                 if n >= 2 then
                   if unifyBool (st, keyOut, Vector.sub (aVec, 0))
                      andalso unifyBool (st, termOut, Vector.sub (aVec, 1)) then okNone
                   else failRes
                 else if n = 1 then
                   if unifyBool (st, keyOut, PlTerm.Int (IntInf.fromInt fid))
                      andalso unifyBool (st, termOut, Vector.sub (aVec, 0)) then okNone
                   else failRes
                 else failRes
               end)
      | ("$chr_get", [idT, argsOut]) =>
          (case PlSolvers.chrStoreGet (sv, expectSmallInt (st, idT, "$chr_get/2")) of
             NONE => failRes
           | SOME (_, aVec) => unifyRes (st, argsOut, PlTerm.makeList (Vector.foldr op :: [] aVec)))
      | ("$chr_history_check_add", [ruleT, idsT]) =>
          let
            val ruleKey =
              case PlTerm.deref ruleT of
                PlTerm.Atom aid => atomStr (st, aid)
              | PlTerm.Int z => "r_" ^ fmtIntInf z
              | PlTerm.String s => s
              | other =>
                  (case compoundParts (st, other) of
                     SOME (_, "$chr_rule", 2, [nT, iT]) =>
                       (case (PlTerm.deref nT, PlTerm.deref iT) of
                          (PlTerm.Atom aid, PlTerm.Int z) => atomStr (st, aid) ^ "_" ^ fmtIntInf z
                        | _ => PlTerm.toString st other)
                   | _ => PlTerm.toString st other)
            val ids = List.map (fn x => expectSmallInt (st, x, "$chr_history_check_add/2")) (listToSml (st, idsT, "$chr_history_check_add/2"))
          in
            if PlSolvers.chrHistoryCheckAdd (sv, ruleKey, ids) then okNone else failRes
          end
      | ("$chr_hist_check_add", [ruleT, idsT]) =>
          dispatchCore (env, "$chr_history_check_add", [ruleT, idsT])

      (* ---- SLG Tabling Primitives ---- *)
      | ("$tbl_lookup", [piT, argsT, specT, incrT, idOut, varsOut, statusOut]) =>
          let
            val pi = parsePi (st, "user", piT, "$tbl_lookup/7")
            val argVec = Vector.fromList (listToSml (st, argsT, "$tbl_lookup/7"))
            val spec = parseSubsumption (st, specT, "$tbl_lookup/7")
            val incr = #2 (expectAtom (st, incrT, "$tbl_lookup/7")) = "true"
            val (eid, cvars, stVal) = PlTabling.lookupOrCreate (tb, st, pi, argVec, spec, incr)
          in
            if unifyBool (st, idOut, PlTerm.Int (IntInf.fromInt eid))
               andalso unifyBool (st, varsOut, PlTerm.makeList (Vector.foldr op :: [] cvars))
               andalso unifyBool (st, statusOut, atomT (st, tblStatusToAtom stVal)) then okNone
            else failRes
          end
      | ("$tbl_status", [idT, statusOut]) =>
          let val stVal = PlTabling.status (tb, expectSmallInt (st, idT, "$tbl_status/2")) in
            unifyRes (st, statusOut, atomT (st, tblStatusToAtom stVal))
          end
      | ("$tbl_set_status", [idT, stT]) =>
          let
            val eid = expectSmallInt (st, idT, "$tbl_set_status/2")
            val stVal =
              case #2 (expectAtom (st, stT, "$tbl_set_status/2")) of
                "fresh" => PlTabling.Fresh
              | "active" => PlTabling.Active
              | "complete" => PlTabling.Complete
              | "invalid" => PlTabling.Invalid
              | _ => errDomain (st, "table_status", stT, "$tbl_set_status/2")
          in
            PlTabling.setStatus (tb, eid, stVal); okNone
          end
      | ("$tbl_add_answer", [idT, skelT, delayT, resOut]) =>
          let
            val eid = expectSmallInt (st, idT, "$tbl_add_answer/4")
            val skelVec = Vector.fromList (listToSml (st, skelT, "$tbl_add_answer/4"))
            val dl = parseDelayList (st, delayT, "$tbl_add_answer/4")
            val resTerm =
              case PlTabling.addAnswer (tb, st, eid, skelVec, dl) of
                PlTabling.AnswerNew i => str1 (st, "new", PlTerm.Int (IntInf.fromInt i))
              | PlTabling.AnswerDup i => str1 (st, "dup", PlTerm.Int (IntInf.fromInt i))
              | PlTabling.AnswerUpgraded i => str1 (st, "upgraded", PlTerm.Int (IntInf.fromInt i))
              | PlTabling.AnswerUpdated i => str1 (st, "updated", PlTerm.Int (IntInf.fromInt i))
              | PlTabling.AnswerFalsified => atomT (st, "falsified")
              | PlTabling.AnswerNeedsJoin (i, oldV, newV, jpi) =>
                  strN (st, "needs_join", [PlTerm.Int (IntInf.fromInt i), oldV, newV, piToTerm (st, jpi)])
          in
            unifyRes (st, resOut, resTerm)
          end
      | ("$tbl_update_answer", [idT, ansIdxT, newSkelT, delayT, resOut]) =>
          let
            val eid = expectSmallInt (st, idT, "$tbl_update_answer/5")
            val ansIdx = expectSmallInt (st, ansIdxT, "$tbl_update_answer/5")
            val skelVec = Vector.fromList (listToSml (st, newSkelT, "$tbl_update_answer/5"))
            val dl = parseDelayList (st, delayT, "$tbl_update_answer/5")
            val resTerm =
              case PlTabling.updateAnswer (tb, st, eid, ansIdx, skelVec, dl) of
                PlTabling.AnswerUpdated i => str1 (st, "updated", PlTerm.Int (IntInf.fromInt i))
              | PlTabling.AnswerUpgraded i => str1 (st, "upgraded", PlTerm.Int (IntInf.fromInt i))
              | PlTabling.AnswerNew i => str1 (st, "new", PlTerm.Int (IntInf.fromInt i))
              | PlTabling.AnswerDup i => str1 (st, "dup", PlTerm.Int (IntInf.fromInt i))
              | PlTabling.AnswerFalsified => atomT (st, "falsified")
              | PlTabling.AnswerNeedsJoin (i, _, _, _) => str1 (st, "dup", PlTerm.Int (IntInf.fromInt i))
          in
            unifyRes (st, resOut, resTerm)
          end
      | ("$tbl_answers", [idT, outList]) =>
          let
            val eid = expectSmallInt (st, idT, "$tbl_answers/2")
            val ans = PlTabling.answers (tb, eid)
            val terms =
              List.map (fn a =>
                let
                  val skelCopy = PlTerm.copyTerms st (Vector.foldr op :: [] (#skel a))
                in
                  str3 (st, "ans", PlTerm.Int (IntInf.fromInt (#idx a)),
                        PlTerm.makeList skelCopy, delayListsToTerm (st, !(#delayLists a)))
                end) ans
          in
            unifyRes (st, outList, PlTerm.makeList terms)
          end
      | ("$tbl_add_consumer", [idT, contT, varsT, delayT]) =>
          let
            val eid = expectSmallInt (st, idT, "$tbl_add_consumer/4")
            val vVec = Vector.fromList (List.map PlTerm.deref (listToSml (st, varsT, "$tbl_add_consumer/4")))
            val dl = parseDelayList (st, delayT, "$tbl_add_consumer/4")
            val noneT = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, "none"))
          in
            PlTabling.addConsumer (tb, eid, {
              contBlob = PlTerm.deref contT, targetVars = vVec, delayCtx = dl,
              nextAnsIdx = ref 0, ownerMeta = noneT
            });
            okNone
          end
      | ("$tbl_add_consumer", [idT, contT, varsT, delayT, ownerT]) =>
          let
            val eid = expectSmallInt (st, idT, "$tbl_add_consumer/5")
            val vVec = Vector.fromList (List.map PlTerm.deref (listToSml (st, varsT, "$tbl_add_consumer/5")))
            val dl = parseDelayList (st, delayT, "$tbl_add_consumer/5")
            val ownerClean =
              case PlTerm.deref ownerT of
                PlTerm.Str3 (fid, a1, a2, a3) =>
                  let
                    val skelElems = List.map PlTerm.deref (listToSml (st, a2, "$tbl_add_consumer/5"))
                  in
                    PlTerm.Str3 (fid, PlTerm.deref a1, PlTerm.makeList skelElems, PlTerm.deref a3)
                  end
              | other => other
          in
            PlTabling.addConsumer (tb, eid, {
              contBlob = PlTerm.deref contT, targetVars = vVec, delayCtx = dl,
              nextAnsIdx = ref 0, ownerMeta = ownerClean
            });
            okNone
          end
      | ("$tbl_consumers", [idT, outList]) =>
          let
            val eid = expectSmallInt (st, idT, "$tbl_consumers/2")
            val cs =
              List.map (fn c =>
                strN (st, "consumer", [
                  #contBlob c,
                  PlTerm.makeList (Vector.foldr op :: [] (#targetVars c)),
                  PlTerm.makeList (List.map (fn l => delayLitToTerm (st, l)) (#delayCtx c)),
                  PlTerm.Int (IntInf.fromInt (!(#nextAnsIdx c))),
                  #ownerMeta c
                ])) (PlTabling.consumers (tb, eid))
          in
            unifyRes (st, outList, PlTerm.makeList cs)
          end
      | ("$tbl_complete_scc", [idsT]) =>
          let val ids = List.map (fn x => expectSmallInt (st, x, "$tbl_complete_scc/1")) (listToSml (st, idsT, "$tbl_complete_scc/1")) in
            PlTabling.completeScc (tb, ids); okNone
          end
      | ("$tbl_record_dep_pi", [idT, piT]) =>
          (PlTabling.recordDepPi (tb, expectSmallInt (st, idT, "$tbl_record_dep_pi/2"),
                                  parsePi (st, "user", piT, "$tbl_record_dep_pi/2")); okNone)
      | ("$tbl_record_dep_entry", [cT, pT]) =>
          (PlTabling.recordDepEntry (tb, expectSmallInt (st, cT, "$tbl_record_dep_entry/2"),
                                     expectSmallInt (st, pT, "$tbl_record_dep_entry/2")); okNone)
      | ("$tbl_invalidate_pi", [piT, outList]) =>
          let val ids = PlTabling.invalidatePi (tb, parsePi (st, "user", piT, "$tbl_invalidate_pi/2")) in
            unifyRes (st, outList, PlTerm.makeList (List.map (fn i => PlTerm.Int (IntInf.fromInt i)) ids))
          end
      | ("$tbl_invalidate_call", [idT, outList]) =>
          let val ids = PlTabling.invalidateCall (tb, expectSmallInt (st, idT, "$tbl_invalidate_call/2")) in
            unifyRes (st, outList, PlTerm.makeList (List.map (fn i => PlTerm.Int (IntInf.fromInt i)) ids))
          end
      | ("$tbl_is_invalid", [idT]) =>
          if PlTabling.isInvalid (tb, expectSmallInt (st, idT, "$tbl_is_invalid/1")) then okSome tTrue else failRes
      | ("$tbl_invalid_subgoals", [outList]) =>
          let val ids = PlTabling.invalidSubgoals tb in
            unifyRes (st, outList, PlTerm.makeList (List.map (fn i => PlTerm.Int (IntInf.fromInt i)) ids))
          end
      | ("$tbl_directly_depends", [idT, pisOut, entriesOut]) =>
          let val {pis, entries} = PlTabling.directlyDepends (tb, expectSmallInt (st, idT, "$tbl_directly_depends/3")) in
            if unifyBool (st, pisOut, PlTerm.makeList (List.map (fn p => piToTerm (st, p)) pis))
               andalso unifyBool (st, entriesOut, PlTerm.makeList (List.map (fn i => PlTerm.Int (IntInf.fromInt i)) entries)) then
              okNone
            else failRes
          end
      | ("$tbl_trans_depends", [idT, pisOut, entriesOut]) =>
          let val {pis, entries} = PlTabling.transDepends (tb, expectSmallInt (st, idT, "$tbl_trans_depends/3")) in
            if unifyBool (st, pisOut, PlTerm.makeList (List.map (fn p => piToTerm (st, p)) pis))
               andalso unifyBool (st, entriesOut, PlTerm.makeList (List.map (fn i => PlTerm.Int (IntInf.fromInt i)) entries)) then
              okNone
            else failRes
          end
      | ("$tbl_abolish_all", []) => (PlTabling.abolishAll tb; okNone)
      | ("$tbl_abolish_module", [mT]) =>
          (PlTabling.abolishModule (tb, #2 (expectAtom (st, mT, "$tbl_abolish_module/1"))); okNone)
      | ("$tbl_abolish_subgoals", [piT, argsT, cntOut]) =>
          let
            val pi = parsePi (st, "user", piT, "$tbl_abolish_subgoals/3")
            val argVec = Vector.fromList (listToSml (st, argsT, "$tbl_abolish_subgoals/3"))
            val cnt = PlTabling.abolishSubgoals (tb, st, pi, argVec)
          in
            unifyRes (st, cntOut, PlTerm.Int (IntInf.fromInt cnt))
          end
      | ("$tbl_get_residual", [idT, outList]) =>
          let val rs = PlTabling.getResidual (tb, expectSmallInt (st, idT, "$tbl_get_residual/2")) in
            unifyRes (st, outList, PlTerm.makeList (List.map (fn r => residualToTerm (st, r)) rs))
          end
      | ("$tbl_call_residual_program", [idT, outList]) =>
          let val rs = PlTabling.callResidualProgram (tb, expectSmallInt (st, idT, "$tbl_call_residual_program/2")) in
            unifyRes (st, outList, PlTerm.makeList (List.map (fn r => residualToTerm (st, r)) rs))
          end
      | ("$tbl_begin_reeval", [idT]) =>
          (PlTabling.beginReeval (tb, expectSmallInt (st, idT, "$tbl_begin_reeval/1")); okNone)
      | ("$tbl_finish_reeval", [idT, changedOut]) =>
          let val ch = PlTabling.finishReeval (tb, expectSmallInt (st, idT, "$tbl_finish_reeval/2")) in
            unifyRes (st, changedOut, atomT (st, if ch then "true" else "false"))
          end

      (* ---- Interactive / SWI utilities (format, statistics, cwd, protocol, $repl_call) ---- *)
      | ("format", [fmtT, argsT]) =>
          let
            val sid = PlIo.currentOutput io
            val initCol = #linePos (PlIo.getPosition (st, io, sid)) handle _ => 0
            val text = runFormat (env, fmtT, argsT, initCol, "format/2")
          in
            PlIo.putString (st, io, sid, text);
            mirrorProtocol (env, sid, text);
            okNone
          end
      | ("$format", [fmtT, argsT]) => dispatchCore (env, "format", [fmtT, argsT])
      | ("format", [outT, fmtT, argsT]) =>
          (case compoundParts (st, outT) of
             SOME (_, "atom", 1, [aOut]) =>
               unifyRes (st, aOut, atomT (st, runFormat (env, fmtT, argsT, 0, "format/3")))
           | SOME (_, "string", 1, [sOut]) =>
               unifyRes (st, sOut, PlTerm.String (runFormat (env, fmtT, argsT, 0, "format/3")))
           | SOME (_, "codes", 1, [cOut]) =>
               unifyRes (st, cOut, stringToCodeTerms (runFormat (env, fmtT, argsT, 0, "format/3")))
           | SOME (_, "chars", 1, [cOut]) =>
               unifyRes (st, cOut, stringToCharTerms (st, runFormat (env, fmtT, argsT, 0, "format/3")))
           | _ =>
               let
                 val sid = PlIo.resolveStream (st, io, outT, "format/3")
                 val initCol = #linePos (PlIo.getPosition (st, io, sid)) handle _ => 0
                 val text = runFormat (env, fmtT, argsT, initCol, "format/3")
               in
                 PlIo.putString (st, io, sid, text);
                 mirrorProtocol (env, sid, text);
                 okNone
               end)
      | ("$format", [outT, fmtT, argsT]) => dispatchCore (env, "format", [outT, fmtT, argsT])
      | ("statistics", []) =>
          let
            val sid = PlIo.currentOutput io
            val summary = formatStatisticsSummary env
          in
            PlIo.putString (st, io, sid, summary);
            mirrorProtocol (env, sid, summary);
            okNone
          end
      | ("$statistics", []) => dispatchCore (env, "statistics", [])
      | ("statistics", [keyT, valT]) =>
          let val (_, key) = expectAtom (st, keyT, "statistics/2") in
            case statValue (env, key) of
              SOME v => unifyRes (st, valT, v)
            | NONE => failRes
          end
      | ("$statistics", [keyT, valT]) => dispatchCore (env, "statistics", [keyT, valT])
      | ("working_directory", [oldT, newT]) =>
          let
            val cur = OS.FileSys.getDir ()
            val () =
              case PlTerm.deref oldT of
                PlTerm.Var _ => ()
              | PlTerm.Atom _ => ()
              | other => errType (st, "atom", other, "working_directory/2")
          in
            if not (unifyBool (st, oldT, atomT (st, cur))) then failRes
            else
              let val (_, nextDir) = expectAtom (st, newT, "working_directory/2") in
                if nextDir = cur then okNone
                else
                  ((OS.FileSys.chDir (expandHomePath nextDir); okNone)
                   handle OS.SysErr _ => errExist (st, "directory", newT, "working_directory/2"))
              end
          end
      | ("$working_directory", [oldT, newT]) => dispatchCore (env, "working_directory", [oldT, newT])
      | ("pwd", []) =>
          let
            val dir = OS.FileSys.getDir ()
            val line =
              if String.isSuffix "/" dir then "% " ^ dir ^ "\n"
              else "% " ^ dir ^ "/\n"
            val sid = PlIo.currentOutput io
          in
            PlIo.putString (st, io, sid, line);
            mirrorProtocol (env, sid, line);
            okNone
          end
      | ("$pwd", []) => dispatchCore (env, "pwd", [])
      | ("cd", []) =>
          (case OS.Process.getEnv "HOME" of
             SOME home =>
               ((OS.FileSys.chDir home; okNone)
                handle OS.SysErr _ => errExist (st, "directory", atomT (st, home), "cd/0"))
           | NONE => errExist (st, "directory", atomT (st, "~"), "cd/0"))
      | ("$cd", []) => dispatchCore (env, "cd", [])
      | ("cd", [dirT]) =>
          let val raw = expectText (st, dirT, "cd/1") in
            ((OS.FileSys.chDir (expandHomePath raw); okNone)
             handle OS.SysErr _ => errExist (st, "directory", dirT, "cd/1"))
          end
      | ("$cd", [dirT]) => dispatchCore (env, "cd", [dirT])
      | ("protocol", [fileT]) =>
          let val path = expectText (st, fileT, "protocol/1") in
            closeProtocol env;
            let
              val out =
                TextIO.openOut path
                handle IO.Io _ => errPerm (st, "open", "source_sink", fileT, "protocol/1")
            in
              #protocolOut env := SOME out;
              okNone
            end
          end
      | ("$protocol", [fileT]) => dispatchCore (env, "protocol", [fileT])
      | ("noprotocol", []) => (closeProtocol env; okNone)
      | ("$noprotocol", []) => dispatchCore (env, "noprotocol", [])
      | ("$repl_call", [opT, argsT]) =>
          let
            val (_, opName) = expectAtom (st, opT, "$repl_call/2")
            val argList = listToSml (st, argsT, "$repl_call/2")
          in
            case !(#replCallback env) of
              SOME cb => cb (opName, argList)
            | NONE =>
                errExist (st, "procedure",
                  str2 (st, "/", atomT (st, "$repl_call"), PlTerm.Int (IntInf.fromInt 2)),
                  "$repl_call/2")
          end

      | _ =>
          let
            val pi = str2 (st, "/", atomT (st, name), PlTerm.Int (IntInf.fromInt (List.length args)))
          in
            WamInterp.BuiltinThrow (mkErr (st, str2 (st, "existence_error", atomT (st, "procedure"), pi), "builtin"))
          end
    end

  fun dispatch (env : runtime_env, name : string, args : PlTerm.term list) : WamInterp.builtin_result =
    dispatchCore (env, name, args)
    handle PlArith.IsoError ball => WamInterp.BuiltinThrow ball
         | PlIo.IoError ball => WamInterp.BuiltinThrow ball
         | PlDb.DbError ball => WamInterp.BuiltinThrow ball
         | PlSolvers.SolverError ball => WamInterp.BuiltinThrow ball

  val allBuiltinNames : string list = [
    "unify", "=", "unify_with_occurs_check", "not_unify", "\\=",
    "var", "nonvar", "atom", "integer", "float", "rational", "number",
    "atomic", "compound", "callable", "ground", "acyclic_term",
    "term_eq", "==", "term_neq", "\\==", "term_lt", "@<", "term_le", "@=<",
    "term_gt", "@>", "term_ge", "@>=", "variant", "=@=", "not_variant", "\\=@=",
    "compare", "sort", "keysort",
    "functor", "arg", "univ", "=..", "copy_term", "copy_term_3",
    "subsumes_term", "term_variables",
    "is", "arith_eq", "=:=", "arith_neq", "=\\=", "arith_lt", "<",
    "arith_le", "=<", "arith_gt", ">", "arith_ge", ">=",
    "int_add", "int_sub", "int_mul", "int_div", "int_mod", "int_quot", "int_rem",
    "int_neg", "int_abs", "int_eq", "int_neq", "int_lt", "int_le", "int_gt", "int_ge",
    "atom_length", "atom_concat", "$atom_concat_all", "sub_atom", "$sub_atom_all",
    "atom_chars", "$atom_chars", "atom_codes", "$atom_codes", "char_code",
    "number_chars", "$number_chars", "number_codes", "$number_codes",
    "set_prolog_flag", "current_prolog_flag", "$current_prolog_flags",
    "op", "current_op", "$current_ops",
    "char_conversion", "current_char_conversion", "$current_char_conversions",
    "halt",
    "current_input", "current_output", "set_input", "set_output",
    "open", "close", "flush_output", "at_end_of_stream",
    "set_stream_position", "stream_property", "$stream_properties",
    "get_char", "get_code", "peek_char", "peek_code",
    "put_char", "put_code", "nl",
    "get_byte", "peek_byte", "put_byte",
    "read", "read_term", "write", "writeq", "write_canonical", "write_term",
    "asserta", "assertz", "retract", "retractall", "abolish", "$db_abolish",
    "$db_snapshot", "$db_retract_id", "$db_declare_prop",
    "$db_current_predicates", "$db_predicate_properties",
    "string", "string_length", "string_codes", "string_chars",
    "string_concat", "sub_string", "split_string",
    "atom_string", "number_string", "term_string", "string_lower", "string_upper",
    "is_dict", "dict_create", "dict_pairs", "get_dict", "put_dict",
    "del_dict", "select_dict", "dict_unify_partial", ">:<", "dict_subsumes", ":<",
    "b_set_dict", "nb_set_dict", "nb_link_dict",
    "attvar", "put_attr", "get_attr", "del_attr", "get_attrs", "put_attrs", "del_attrs",
    "$clpb_sat", "$clpb_taut", "$clpb_sat_count", "$clpb_weighted_max",
    "$clpb_label_one", "$clpb_models", "$clpb_implied_units",
    "$clpq_var", "$clpq_add", "$clpq_entailed", "$clpq_inf", "$clpq_sup",
    "$clpq_minimize", "$clpq_maximize", "$clpq_bb_inf", "$clpq_project", "$clpq_fixed",
    "$clpr_var", "$clpr_add", "$clpr_entailed", "$clpr_inf", "$clpr_sup",
    "$clpr_minimize", "$clpr_maximize", "$clpr_bb_inf", "$clpr_project", "$clpr_fixed",
    "$clpfd_new_var", "$clpfd_domain", "$clpfd_in", "$clpfd_linear",
    "$clpfd_mul", "$clpfd_div_mod", "$clpfd_quot_rem", "$clpfd_abs",
    "$clpfd_reify_linear", "$clpfd_reify_domain", "$clpfd_bool",
    "$clpfd_all_different", "$clpfd_all_distinct", "$clpfd_gcc",
    "$clpfd_element", "$clpfd_tuples_in", "$clpfd_cumulative",
    "$clpfd_circuit", "$clpfd_automaton", "$clpfd_lex_chain",
    "$clpfd_label", "$clpfd_fdset_op", "$clpfd_info",
    "$chr_add", "$chr_kill", "$chr_alive", "$chr_get", "$chr_lookup", "$chr_all",
    "$chr_history_check_add", "$chr_hist_check_add",
    "$tbl_lookup", "$tbl_status", "$tbl_set_status", "$tbl_add_answer", "$tbl_update_answer", "$tbl_answers",
    "$tbl_add_consumer", "$tbl_consumers", "$tbl_complete_scc",
    "$tbl_record_dep_pi", "$tbl_record_dep_entry",
    "$tbl_invalidate_pi", "$tbl_invalidate_call", "$tbl_is_invalid",
    "$tbl_invalid_subgoals", "$tbl_directly_depends", "$tbl_trans_depends",
    "$tbl_abolish_all", "$tbl_abolish_module", "$tbl_abolish_subgoals",
    "$tbl_get_residual", "$tbl_call_residual_program",
    "$tbl_begin_reeval", "$tbl_finish_reeval",
    "format", "$format", "statistics", "$statistics",
    "working_directory", "$working_directory", "pwd", "$pwd", "cd", "$cd",
    "protocol", "$protocol", "noprotocol", "$noprotocol",
    "$repl_call"
  ]

  fun asWamBuiltins (env : runtime_env) : (string * WamInterp.builtin_fn) list =
    List.map (fn nm => (nm, fn (_, args) => dispatch (env, nm, args))) allBuiltinNames
end
