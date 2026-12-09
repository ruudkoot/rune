(* Implements: PL_MODULE *)
structure PlModule :> PL_MODULE =
struct
  structure S = PlSource
  structure A = PlAst
  structure O = PlOp
  structure L = PlLexer
  structure P = PlParser

  datatype module_mode =
      Iso13211_2
    | Quintus

  type pi = {name : string, arity : int}
  type qual_pi = {module : string, name : string, arity : int}

  datatype meta_arg =
      MetaGoal of int
    | MetaColon
    | MetaDcg
    | MetaExistential
    | MetaNormal

  type meta_spec = {
    name : string,
    arity : int,
    args : meta_arg list,
    span : S.span
  }

  type export_pred_info = {
    name : string,
    arity : int,
    isDcg : bool,
    span : S.span
  }

  type export_op_info = {
    priority : int,
    fixity : O.fixity,
    name : string,
    span : S.span
  }

  datatype export_spec =
      ExportPred of export_pred_info
    | ExportOp of export_op_info

  type import_pred_info = {
    fromModule : string,
    origName : string,
    localName : string,
    arity : int,
    origin : qual_pi,
    span : S.span
  }

  type import_op_info = {
    fromModule : string,
    priority : int,
    fixity : O.fixity,
    name : string,
    span : S.span
  }

  datatype import_spec =
      ImportPred of import_pred_info
    | ImportOp of import_op_info

  type dir_op_info = {
    priority : int,
    fixity : O.fixity,
    name : string,
    exported : bool,
    span : S.span
  }

  datatype mod_directive =
      DirInit of A.term * S.span
    | DirDynamic of pi * A.term option * S.span
    | DirMultifile of pi * S.span
    | DirDiscontiguous of pi * S.span
    | DirTable of A.term * S.span
    | DirChrConstraint of A.term * S.span
    | DirChrType of A.term * S.span
    | DirChrOption of A.term * A.term * S.span
    | DirOp of dir_op_info
    | DirTransparent of pi * S.span
    | DirFlag of string * A.term * S.span
    | DirOther of A.term * S.span

  type pred_def = {
    pi : pi,
    qualified : qual_pi,
    exported : bool,
    importedFrom : qual_pi option,
    isDynamic : bool,
    isMultifile : bool,
    isDiscontiguous : bool,
    isTransparent : bool,
    meta : meta_spec option,
    clauses : (A.term * S.span) list
  }

  type iface = {
    name : string,
    mode : module_mode,
    exportedPreds : (pi * qual_pi) list,
    exportedOps : O.entry list,
    exportedMeta : meta_spec list,
    dependencies : string list
  }

  type resolved_module = {
    name : string,
    file : string,
    exports : export_spec list,
    imports : import_spec list,
    ops : O.table,
    exportedOps : O.entry list,
    metaPreds : meta_spec list,
    directives : mod_directive list,
    preds : pred_def list,
    clauses : (A.term * S.span) list,
    iface : iface
  }

  type resolved_program = {
    mode : module_mode,
    entryModule : string,
    modules : resolved_module list,
    allClauses : (A.term * S.span) list,
    initGoals : (string * A.term * S.span) list
  }

  type config = {
    mode : module_mode,
    parserState : P.state,
    libraryPaths : string list,
    loadFile : string -> string option
  }

  type ext_flags = {
    allowTabling : bool,
    allowChr : bool
  }

  exception ModuleError of {span : S.span, kind : string, message : string}

  val strictIsoConfig : config = {
    mode = Iso13211_2,
    parserState = P.strictIsoState,
    libraryPaths = ["share/rprolog/iso"],
    loadFile = fn _ => NONE
  }

  val quintusConfig : config = {
    mode = Quintus,
    parserState = P.swiState,
    libraryPaths = ["share/rprolog/ext", "share/rprolog/iso"],
    loadFile = fn _ => NONE
  }

  val strictIsoExtFlags : ext_flags = {
    allowTabling = false,
    allowChr = false
  }

  val allExtFlags : ext_flags = {
    allowTabling = true,
    allowChr = true
  }

  fun defaultExtFlagsFor (cfg : config) : ext_flags = {
    allowTabling = Option.isSome (O.lookupPrefix (#ops (#parserState cfg), "table")),
    allowChr = Option.isSome (O.lookupPrefix (#ops (#parserState cfg), "chr_constraint"))
  }

  fun modErr (sp, kind, msg) =
    raise ModuleError {span = sp, kind = kind, message = msg}

  fun formatError {span, kind, message} =
    S.formatSpan span ^ ": module_" ^ kind ^ ": " ^ message

  (* Deterministic list sorting (merge sort) *)
  fun sortBy cmp xs =
    let
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (x :: y :: rest) =
            let val (a, b) = split rest in (x :: a, y :: b) end
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            case cmp (x, y) of
              GREATER => y :: merge (x :: xs, ys)
            | _ => x :: merge (xs, y :: ys)
      fun ms [] = []
        | ms [x] = [x]
        | ms l =
            let val (a, b) = split l in merge (ms a, ms b) end
    in
      ms xs
    end

  fun piCmp (a : pi, b : pi) =
    case String.compare (#name a, #name b) of
      EQUAL => Int.compare (#arity a, #arity b)
    | ord => ord

  fun piEq (a : pi, b : pi) = #name a = #name b andalso #arity a = #arity b

  fun qualPiEq (a : qual_pi, b : qual_pi) =
    #module a = #module b andalso #name a = #name b andalso #arity a = #arity b

  fun piToString ({name, arity} : pi) = name ^ "/" ^ Int.toString arity

  fun opEntryEq (a : O.entry, b : O.entry) =
    #priority a = #priority b andalso #fixity a = #fixity b andalso #name a = #name b

  fun dedupStrings xs =
    let
      val sorted = sortBy String.compare xs
      fun go ([], acc) = List.rev acc
        | go ([x], acc) = List.rev (x :: acc)
        | go (x :: y :: rest, acc) =
            if x = y then go (y :: rest, acc)
            else go (y :: rest, x :: acc)
    in
      go (sorted, [])
    end

  fun parseArity (n : IntInf.int, sp : S.span) : int =
    if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.> (n, IntInf.fromInt 1000000) then
      modErr (sp, "domain_error", "predicate arity must be a non-negative integer")
    else
      IntInf.toInt n

  fun parsePriority (n : IntInf.int, sp : S.span) : int =
    if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.> (n, IntInf.fromInt 1200) then
      modErr (sp, "domain_error", "operator priority must be in 0..1200")
    else
      IntInf.toInt n

  fun splitCommaOrList term =
    case term of
      A.Compound (",", [a, b], _) => splitCommaOrList a @ splitCommaOrList b
    | _ =>
        (case A.asList term of
           SOME (elems, NONE) => elems
         | SOME (_, SOME tail) =>
             modErr (A.spanOf tail, "type_error", "expected proper list")
         | NONE => [term])

  fun splitProperList (term, ctx) =
    case A.asList term of
      SOME (elems, NONE) => elems
    | _ => modErr (A.spanOf term, "type_error", ctx ^ " must be a proper list")

  fun parseOpNames term =
    case term of
      A.Atom (name, _) => [name]
    | _ =>
        let
          val elems = splitProperList (term, "op/3 name argument")
        in
          List.map
            (fn A.Atom (n, _) => n
              | other => modErr (A.spanOf other, "type_error", "operator name must be an atom"))
            elems
        end

  fun parseOpSpec (prioTerm, fixTerm, nameTerm, sp) : O.entry list =
    let
      val prio =
        case prioTerm of
          A.Int (n, nsp) => parsePriority (n, nsp)
        | _ => modErr (A.spanOf prioTerm, "type_error", "operator priority must be an integer")
      val fix =
        case fixTerm of
          A.Atom (fs, fsp) =>
            (case O.fixityFromString fs of
               SOME f => f
             | NONE => modErr (fsp, "domain_error", "invalid operator specifier '" ^ fs ^ "'"))
        | _ => modErr (A.spanOf fixTerm, "type_error", "operator specifier must be an atom")
      val names = parseOpNames nameTerm
    in
      List.map (fn nm => {priority = prio, fixity = fix, name = nm}) names
    end

  fun applyOpEntries (tbl : O.table, entries : O.entry list, sp : S.span) : O.table =
    List.foldl
      (fn ({priority, fixity, name}, acc) =>
        O.define (acc, priority, fixity, name)
        handle O.OpError {kind, message} => modErr (sp, kind, message))
      tbl
      entries

  fun parsePi (term : A.term) : pi * bool * S.span =
    case term of
      A.Compound ("/", [A.Atom (name, _), A.Int (n, nsp)], sp) =>
        ({name = name, arity = parseArity (n, nsp)}, false, sp)
    | A.Compound ("//", [A.Atom (name, _), A.Int (n, nsp)], sp) =>
        ({name = name, arity = parseArity (n, nsp) + 2}, true, sp)
    | _ =>
        modErr (A.spanOf term, "type_error", "expected predicate indicator Name/Arity or Name//Arity")

  fun parsePiStripMod term =
    case term of
      A.Compound (":", [A.Atom (m, _), inner], _) =>
        let val (p, isDcg, sp) = parsePi inner in (SOME m, p, isDcg, sp) end
    | A.Compound (":", [bad, _], _) =>
        modErr (A.spanOf bad, "type_error", "module qualifier must be an atom")
    | _ =>
        let val (p, isDcg, sp) = parsePi term in (NONE, p, isDcg, sp) end

  fun parseExportItem term : export_spec list =
    case term of
      A.Compound ("op", [p, f, n], sp) =>
        List.map
          (fn {priority, fixity, name} =>
            ExportOp {priority = priority, fixity = fixity, name = name, span = sp})
          (parseOpSpec (p, f, n, sp))
    | _ =>
        let val ({name, arity}, isDcg, sp) = parsePi term in
          [ExportPred {name = name, arity = arity, isDcg = isDcg, span = sp}]
        end

  fun parseMetaArg term : meta_arg =
    case term of
      A.Int (n, sp) =>
        if IntInf.>= (n, IntInf.fromInt 0) andalso IntInf.<= (n, IntInf.fromInt 9) then
          MetaGoal (IntInf.toInt n)
        else
          modErr (sp, "domain_error", "meta_predicate integer argument must be in 0..9")
    | A.Atom (":", _) => MetaColon
    | A.Atom ("//", _) => MetaDcg
    | A.Atom ("^", _) => MetaExistential
    | A.Atom ("+", _) => MetaNormal
    | A.Atom ("-", _) => MetaNormal
    | A.Atom ("?", _) => MetaNormal
    | A.Atom ("*", _) => MetaNormal
    | A.Anon _ => MetaNormal
    | _ =>
        modErr (A.spanOf term, "domain_error", "invalid meta_predicate argument specifier")

  fun parseMetaSpec term : meta_spec =
    let
      val inner =
        case term of
          A.Compound (":", [A.Atom _, t], _) => t
        | A.Compound (":", [bad, _], _) =>
            modErr (A.spanOf bad, "type_error", "module qualifier in meta_predicate must be an atom")
        | _ => term
    in
      case inner of
        A.Compound (name, args, sp) =>
          {name = name, arity = List.length args, args = List.map parseMetaArg args, span = sp}
      | A.Atom (name, sp) =>
          {name = name, arity = 0, args = [], span = sp}
      | _ =>
          modErr (A.spanOf inner, "type_error", "meta_predicate head must be callable")
    end

  (* File specification resolution *)
  fun dirOf path =
    let
      val len = String.size path
      fun findSlash i =
        if i < 0 then NONE
        else if String.sub (path, i) = #"/" then SOME i
        else findSlash (i - 1)
    in
      case findSlash (len - 1) of
        NONE => ""
      | SOME 0 => "/"
      | SOME idx => String.substring (path, 0, idx)
    end

  fun joinPath ("", rel) = rel
    | joinPath ("/", rel) = "/" ^ rel
    | joinPath (dir, rel) =
        if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then
          dir ^ rel
        else
          dir ^ "/" ^ rel

  fun hasPlExt s =
    String.isSuffix ".pl" s orelse String.isSuffix ".pro" s

  fun withExts base =
    if hasPlExt base then [base]
    else [base ^ ".pl", base, base ^ ".pro"]

  fun pathFromTerm term =
    case term of
      A.Atom (s, _) => s
    | A.Compound ("/", [a, b], _) => pathFromTerm a ^ "/" ^ pathFromTerm b
    | _ => modErr (A.spanOf term, "type_error", "invalid file specification")

  fun tryCandidates (loadFile : string -> string option, cands : string list) =
    case cands of
      [] => NONE
    | p :: ps =>
        (case loadFile p of
           SOME content => SOME (p, content)
         | NONE => tryCandidates (loadFile, ps))

  fun resolveFileSpec (cfg : config, fromFile : string, spec : A.term, _ : S.span)
      : (string * string) option =
    case spec of
      A.Compound ("library", [subTerm], _) =>
        let
          val rel = pathFromTerm subTerm
          val cands =
            List.concat
              (List.map (fn root => withExts (joinPath (root, rel))) (#libraryPaths cfg))
        in
          tryCandidates (#loadFile cfg, cands)
        end
    | _ =>
        let
          val rel = pathFromTerm spec
          val isAbs = String.size rel > 0 andalso String.sub (rel, 0) = #"/"
          val baseDir = dirOf fromFile
          val cands =
            if isAbs orelse baseDir = "" then
              withExts rel
            else
              withExts (joinPath (baseDir, rel)) @ withExts rel
        in
          tryCandidates (#loadFile cfg, cands)
        end

  (* Pending import/reexport request forms before Phase 2 fixpoint *)
  datatype sel_item =
      SelPred of {origName : string, localName : string, arity : int, isDcg : bool, span : S.span}
    | SelOp of {priority : int, fixity : O.fixity, name : string, span : S.span}

  datatype import_filter =
      FiltAll
    | FiltSelected of sel_item list
    | FiltExcept of sel_item list

  type pending_import = {
    fromModule : string,
    filter : import_filter,
    isReexport : bool,
    span : S.span
  }

  fun parseSelItem term : sel_item list =
    case term of
      A.Compound ("as", [piTerm, aliasTerm], sp) =>
        let
          val ({name, arity}, isDcg, _) = parsePi piTerm
          val localName =
            case aliasTerm of
              A.Atom (a, _) => a
            | _ => modErr (A.spanOf aliasTerm, "type_error", "import alias after 'as' must be an atom")
        in
          [SelPred {origName = name, localName = localName, arity = arity, isDcg = isDcg, span = sp}]
        end
    | A.Compound ("op", [p, f, n], sp) =>
        List.map
          (fn {priority, fixity, name} =>
            SelOp {priority = priority, fixity = fixity, name = name, span = sp})
          (parseOpSpec (p, f, n, sp))
    | _ =>
        let val ({name, arity}, isDcg, sp) = parsePi term in
          [SelPred {origName = name, localName = name, arity = arity, isDcg = isDcg, span = sp}]
        end

  fun parseQuintusImportFilter term : import_filter =
    case term of
      A.Compound ("except", [exclList], _) =>
        let val elems = splitProperList (exclList, "except/1 argument") in
          FiltExcept (List.concat (List.map parseSelItem elems))
        end
    | _ =>
        let val elems = splitProperList (term, "use_module/2 import list") in
          case elems of
            [A.Compound ("except", [exclList], _)] =>
              let val exElems = splitProperList (exclList, "except/1 argument") in
                FiltExcept (List.concat (List.map parseSelItem exElems))
              end
          | _ => FiltSelected (List.concat (List.map parseSelItem elems))
        end

  fun parseIsoPiList term : sel_item list =
    List.concat (List.map parseSelItem (splitCommaOrList term))

  (* Mutable module builder accumulated during Phase 1 *)
  type mod_builder = {
    name : string,
    file : string ref,
    hasInterface : bool ref,
    hasBody : bool ref,
    directExports : export_spec list ref,
    directOpExports : O.entry list ref,
    pendingImports : pending_import list ref,
    ops : O.table ref,
    metaPreds : meta_spec list ref,
    directives : mod_directive list ref,
    rawClauses : (A.term * S.span) list ref,
    dynamicPis : pi list ref,
    multifilePis : pi list ref,
    discontiguousPis : pi list ref,
    transparentPis : pi list ref,
    declaredPis : pi list ref
  }

  fun newModBuilder (name, file, baseOps) : mod_builder = {
    name = name,
    file = ref file,
    hasInterface = ref (name = "user"),
    hasBody = ref false,
    directExports = ref [],
    directOpExports = ref [],
    pendingImports = ref [],
    ops = ref baseOps,
    metaPreds = ref [],
    directives = ref [],
    rawClauses = ref [],
    dynamicPis = ref [],
    multifilePis = ref [],
    discontiguousPis = ref [],
    transparentPis = ref [],
    declaredPis = ref []
  }

  (* Active ISO block state while scanning a file *)
  datatype iso_block =
      InUser
    | InInterface of string * S.span
    | InBody of string * S.span

  (* Session state across all loaded/included files *)
  type session = {
    cfg : config,
    ext : ext_flags,
    mods : mod_builder list ref,
    loadedFiles : (string * string) list ref,  (* (path, primaryModuleName) *)
    includeStack : string list ref
  }

  fun findBuilder (sess : session, name : string) : mod_builder option =
    List.find (fn (m : mod_builder) => #name m = name) (!(#mods sess))

  fun getOrCreateBuilder (sess : session, name : string, file : string) : mod_builder =
    case findBuilder (sess, name) of
      SOME m => m
    | NONE =>
        let
          val m = newModBuilder (name, file, #ops (#parserState (#cfg sess)))
        in
          #mods sess := (!(#mods sess)) @ [m];
          m
        end

  fun lookupLoadedFile (sess : session, path : string) : string option =
    case List.find (fn (p, _) => p = path) (!(#loadedFiles sess)) of
      SOME (_, modName) => SOME modName
    | NONE => NONE

  fun registerLoadedFile (sess : session, path : string, modName : string) =
    let
      val filtered = List.filter (fn (p, _) => p <> path) (!(#loadedFiles sess))
    in
      #loadedFiles sess := (path, modName) :: filtered
    end

  fun applyLiveFlag (st : P.state, flagName : string, valTerm : A.term, sp : S.span) : P.state =
    let
      val l = #lexer st
      fun withL f = {ops = #ops st, lexer = f l}
    in
      case (flagName, valTerm) of
        ("double_quotes", A.Atom (fv, _)) =>
          let
            val dq =
              case fv of
                "codes" => L.DQCodes
              | "chars" => L.DQChars
              | "atom" => L.DQAtom
              | "string" =>
                  if #swiStrings l then L.DQSwiString
                  else modErr (sp, "permission_error",
                               "double_quotes=string requires SWI strings extension")
              | _ => modErr (sp, "domain_error", "invalid double_quotes value '" ^ fv ^ "'")
          in
            withL (fn l => {
              doubleQuotes = dq, backQuotes = #backQuotes l,
              characterEscapes = #characterEscapes l, charConversion = #charConversion l,
              charConvTable = #charConvTable l, rationals = #rationals l,
              swiStrings = #swiStrings l, swiDicts = #swiDicts l,
              unicodeIdentifiers = #unicodeIdentifiers l
            })
          end
      | ("back_quotes", A.Atom (fv, _)) =>
          let
            val bq =
              case fv of
                "codes" => L.BQCodes
              | "chars" => L.BQChars
              | "atom" => L.BQAtom
              | "string" =>
                  if #swiStrings l then L.BQString
                  else modErr (sp, "permission_error",
                               "back_quotes=string requires SWI strings extension")
              | _ => modErr (sp, "domain_error", "invalid back_quotes value '" ^ fv ^ "'")
          in
            withL (fn l => {
              doubleQuotes = #doubleQuotes l, backQuotes = bq,
              characterEscapes = #characterEscapes l, charConversion = #charConversion l,
              charConvTable = #charConvTable l, rationals = #rationals l,
              swiStrings = #swiStrings l, swiDicts = #swiDicts l,
              unicodeIdentifiers = #unicodeIdentifiers l
            })
          end
      | ("character_escapes", A.Atom ("true", _)) =>
          withL (fn l => {
            doubleQuotes = #doubleQuotes l, backQuotes = #backQuotes l,
            characterEscapes = true, charConversion = #charConversion l,
            charConvTable = #charConvTable l, rationals = #rationals l,
            swiStrings = #swiStrings l, swiDicts = #swiDicts l,
            unicodeIdentifiers = #unicodeIdentifiers l
          })
      | ("character_escapes", A.Atom ("false", _)) =>
          withL (fn l => {
            doubleQuotes = #doubleQuotes l, backQuotes = #backQuotes l,
            characterEscapes = false, charConversion = #charConversion l,
            charConvTable = #charConvTable l, rationals = #rationals l,
            swiStrings = #swiStrings l, swiDicts = #swiDicts l,
            unicodeIdentifiers = #unicodeIdentifiers l
          })
      | ("char_conversion", A.Atom ("on", _)) =>
          withL (fn l => {
            doubleQuotes = #doubleQuotes l, backQuotes = #backQuotes l,
            characterEscapes = #characterEscapes l, charConversion = true,
            charConvTable = #charConvTable l, rationals = #rationals l,
            swiStrings = #swiStrings l, swiDicts = #swiDicts l,
            unicodeIdentifiers = #unicodeIdentifiers l
          })
      | ("char_conversion", A.Atom ("off", _)) =>
          withL (fn l => {
            doubleQuotes = #doubleQuotes l, backQuotes = #backQuotes l,
            characterEscapes = #characterEscapes l, charConversion = false,
            charConvTable = #charConvTable l, rationals = #rationals l,
            swiStrings = #swiStrings l, swiDicts = #swiDicts l,
            unicodeIdentifiers = #unicodeIdentifiers l
          })
      | _ => st
    end

  fun applyLiveCharConv (st : P.state, s1 : string, s2 : string, sp : S.span) : P.state =
    case (Utf8.explode s1, Utf8.explode s2) of
      ([c1], [c2]) =>
        let val l = #lexer st in
          {ops = #ops st,
           lexer = {
             doubleQuotes = #doubleQuotes l, backQuotes = #backQuotes l,
             characterEscapes = #characterEscapes l, charConversion = #charConversion l,
             charConvTable = L.setCharConv (#charConvTable l, c1, c2),
             rationals = #rationals l, swiStrings = #swiStrings l,
             swiDicts = #swiDicts l, unicodeIdentifiers = #unicodeIdentifiers l
           }}
        end
    | _ => modErr (sp, "type_error", "char_conversion/2 requires single-character atoms")

  (* Merge exported operators of `srcMod` matching `filter` into `ops`, also
     returning the selected entries so reexporting modules propagate them. *)
  fun selectImportedOps (mode : module_mode, sess : session, fromMod : string, filter : import_filter)
      : O.entry list =
    case findBuilder (sess, fromMod) of
      NONE => []
    | SOME sb =>
        let
          val srcOps = !(#directOpExports sb)
        in
          case mode of
            Iso13211_2 => srcOps
          | Quintus =>
              (case filter of
                 FiltAll => srcOps
               | FiltExcept excl =>
                   List.filter
                     (fn e =>
                       not (List.exists
                              (fn SelOp eo =>
                                    #priority eo = #priority e
                                    andalso #fixity eo = #fixity e
                                    andalso #name eo = #name e
                                | _ => false)
                              excl))
                     srcOps
               | FiltSelected items =>
                   List.filter
                     (fn e =>
                       List.exists
                         (fn SelOp eo =>
                               #priority eo = #priority e
                               andalso #fixity eo = #fixity e
                               andalso #name eo = #name e
                           | _ => false)
                         items)
                     srcOps)
        end

  fun mergeImportedOps (sess : session, ops : O.table, fromMod : string, filter : import_filter, sp : S.span)
      : O.table * O.entry list =
    let
      val selected = selectImportedOps (#mode (#cfg sess), sess, fromMod, filter)
    in
      (applyOpEntries (ops, selected, sp), selected)
    end

  (* Compute initial operator table for an ISO body(M) from M's own interface
     ops plus exported ops of every module M imports/reexports. *)
  fun computeBodyOps (sess : session, mb : mod_builder, sp : S.span) : O.table =
    let
      val base = !(#ops mb)
    in
      List.foldl
        (fn (pi : pending_import, acc) =>
          #1 (mergeImportedOps (sess, acc, #fromModule pi, #filter pi, sp)))
        base
        (!(#pendingImports mb))
    end

  (* Collect any PIs declared inside dynamic/multifile/discontiguous/table/chr_constraint *)
  fun extractDynPis (term : A.term) : (pi * A.term option) list =
    case term of
      A.Compound ("as", [target, _], _) =>
        List.map (fn (p, _) => (p, SOME term)) (extractDynPis target)
    | A.Compound (",", [a, b], _) => extractDynPis a @ extractDynPis b
    | _ =>
        (case A.asList term of
           SOME (elems, NONE) => List.concat (List.map extractDynPis elems)
         | SOME (_, SOME tail) => modErr (A.spanOf tail, "type_error", "expected proper list")
         | NONE =>
             let val (_, p, _, _) = parsePiStripMod term in [(p, NONE)] end)

  fun extractSimplePis term : pi list =
    List.map (fn t => let val (_, p, _, _) = parsePiStripMod t in p end) (splitCommaOrList term)

  fun extractTablePis term : pi list =
    case term of
      A.Compound ("as", [target, _], _) => extractTablePis target
    | A.Compound (",", [a, b], _) => extractTablePis a @ extractTablePis b
    | A.Compound (":", [A.Atom _, inner], _) => extractTablePis inner
    | A.Compound ("/", [A.Atom (name, _), A.Int (n, nsp)], _) =>
        [{name = name, arity = parseArity (n, nsp)}]
    | A.Compound ("//", [A.Atom (name, _), A.Int (n, nsp)], _) =>
        [{name = name, arity = parseArity (n, nsp) + 2}]
    | A.Compound (".", _, _) =>
        (case A.asList term of
           SOME (elems, NONE) => List.concat (List.map extractTablePis elems)
         | _ => [])
    | A.Compound (name, args, _) => [{name = name, arity = List.length args}]
    | _ => []

  fun extractChrPis term : pi list =
    List.mapPartial
      (fn t =>
        case t of
          A.Compound ("/", [A.Atom (name, _), A.Int (n, nsp)], _) =>
            SOME {name = name, arity = parseArity (n, nsp)}
        | A.Compound (name, args, _) => SOME {name = name, arity = List.length args}
        | A.Atom (name, _) => SOME {name = name, arity = 0}
        | _ => NONE)
      (splitCommaOrList term)

  fun addUniquePi (r : pi list ref, p : pi) =
    if List.exists (fn x => piEq (x, p)) (!r) then ()
    else r := (!r) @ [p]

  fun appendRef (r : 'a list ref, x : 'a) = r := (!r) @ [x]

  fun appendListRef (r : 'a list ref, xs : 'a list) = r := (!r) @ xs

  (* Phase 1: load and process items/sources into module builders. *)
  fun processFileSource (sess : session, file : string, src : string) : string =
    let
      val baseState = #parserState (#cfg sess)
      val curParser = ref baseState
      val isoBlock = ref InUser
      val quintusMod : string option ref = ref NONE
      val quintusSawClause = ref false
      val firstIsoMod : string option ref = ref NONE

      val () = registerLoadedFile (sess, file, "user")

      fun currentModName () =
        case #mode (#cfg sess) of
          Iso13211_2 =>
            (case !isoBlock of
               InUser => "user"
             | InInterface (m, _) => m
             | InBody (m, _) => m)
        | Quintus =>
            (case !quintusMod of
               SOME m => m
             | NONE => "user")

      fun inIsoInterface () =
        case (!isoBlock, #mode (#cfg sess)) of
          (InInterface _, Iso13211_2) => true
        | _ => false

      fun loadExternalFile (spec : A.term, sp : S.span) : string =
        case resolveFileSpec (#cfg sess, file, spec, sp) of
          NONE =>
            modErr (sp, "existence_error", "cannot locate source file for directive")
        | SOME (resolvedPath, content) =>
            (case lookupLoadedFile (sess, resolvedPath) of
               SOME modName => modName
             | NONE => processFileSource (sess, resolvedPath, content))

      fun processInclude (spec : A.term, sp : S.span) =
        case resolveFileSpec (#cfg sess, file, spec, sp) of
          NONE =>
            modErr (sp, "existence_error", "cannot locate included file")
        | SOME (resolvedPath, content) =>
            if List.exists (fn p => p = resolvedPath) (!(#includeStack sess)) then
              modErr (sp, "permission_error", "cyclic include of '" ^ resolvedPath ^ "'")
            else
              let
                val oldStack = !(#includeStack sess)
                val () = #includeStack sess := resolvedPath :: oldStack
                val text = S.text {file = resolvedPath, bytes = content}
                fun incLoop lexSt =
                  case P.parseTermPrefix (!curParser, lexSt) of
                    NONE => ()
                  | SOME (term, nextLex) =>
                      (processTerm term; incLoop nextLex)
                val () =
                  (incLoop (L.init text);
                   #includeStack sess := oldStack)
                  handle e => (#includeStack sess := oldStack; raise e)
              in
                ()
              end

      and processDirective (goal : A.term, sp : S.span) =
        let
          val mode = #mode (#cfg sess)
        in
          case goal of
            (* ISO 13211-2: :- module(M). *)
            A.Compound ("module", [modTerm], dsp) =>
              (case mode of
                 Quintus =>
                   modErr (dsp, "permission_error",
                           "ISO 13211-2 module/1 is not permitted under --modules=quintus; use module/2")
               | Iso13211_2 =>
                   (case !isoBlock of
                      InUser =>
                        (case modTerm of
                           A.Atom (mName, _) =>
                             let
                               val mb = getOrCreateBuilder (sess, mName, file)
                             in
                               if !(#hasInterface mb) andalso mName <> "user" then
                                 modErr (dsp, "permission_error",
                                         "duplicate module interface for '" ^ mName ^ "'")
                               else
                                 (#hasInterface mb := true;
                                  #file mb := file;
                                  isoBlock := InInterface (mName, dsp);
                                  (case !firstIsoMod of
                                     NONE => firstIsoMod := SOME mName
                                   | SOME _ => ());
                                  curParser := {ops = #ops baseState, lexer = #lexer (!curParser)})
                             end
                         | _ => modErr (A.spanOf modTerm, "type_error", "module name must be an atom"))
                    | _ =>
                        modErr (dsp, "syntax_error", "nested module/1 inside open module or body block")))

            (* ISO 13211-2: :- end_module(M). *)
          | A.Compound ("end_module", [modTerm], dsp) =>
              (case mode of
                 Quintus =>
                   modErr (dsp, "permission_error", "end_module/1 is ISO 13211-2 only")
               | Iso13211_2 =>
                   (case (!isoBlock, modTerm) of
                      (InInterface (openMod, _), A.Atom (mName, _)) =>
                        if openMod = mName then
                          (isoBlock := InUser;
                           curParser := {ops = #ops baseState, lexer = #lexer (!curParser)})
                        else
                          modErr (dsp, "domain_error",
                                  "end_module(" ^ mName ^ ") does not match module(" ^ openMod ^ ")")
                    | (InInterface _, _) =>
                        modErr (A.spanOf modTerm, "type_error", "end_module/1 argument must be an atom")
                    | _ =>
                        modErr (dsp, "syntax_error", "end_module/1 outside module interface block")))

            (* ISO 13211-2: :- body(M). *)
          | A.Compound ("body", [modTerm], dsp) =>
              (case mode of
                 Quintus =>
                   modErr (dsp, "permission_error", "body/1 is ISO 13211-2 only")
               | Iso13211_2 =>
                   (case !isoBlock of
                      InUser =>
                        (case modTerm of
                           A.Atom (mName, _) =>
                             let
                               val mb = getOrCreateBuilder (sess, mName, file)
                               val bodyOps = computeBodyOps (sess, mb, dsp)
                             in
                               #hasBody mb := true;
                               #ops mb := bodyOps;
                               isoBlock := InBody (mName, dsp);
                               curParser := {ops = bodyOps, lexer = #lexer (!curParser)}
                             end
                         | _ => modErr (A.spanOf modTerm, "type_error", "body module name must be an atom"))
                    | _ =>
                        modErr (dsp, "syntax_error", "nested body/1 inside open module or body block")))

            (* ISO 13211-2: :- end_body(M). *)
          | A.Compound ("end_body", [modTerm], dsp) =>
              (case mode of
                 Quintus =>
                   modErr (dsp, "permission_error", "end_body/1 is ISO 13211-2 only")
               | Iso13211_2 =>
                   (case (!isoBlock, modTerm) of
                      (InBody (openMod, _), A.Atom (mName, _)) =>
                        if openMod = mName then
                          (isoBlock := InUser;
                           curParser := {ops = #ops baseState, lexer = #lexer (!curParser)})
                        else
                          modErr (dsp, "domain_error",
                                  "end_body(" ^ mName ^ ") does not match body(" ^ openMod ^ ")")
                    | (InBody _, _) =>
                        modErr (A.spanOf modTerm, "type_error", "end_body/1 argument must be an atom")
                    | _ =>
                        modErr (dsp, "syntax_error", "end_body/1 outside module body block")))

            (* Quintus/SWI: :- module(M, Exports). *)
          | A.Compound ("module", [modTerm, exportsTerm], dsp) =>
              (case mode of
                 Iso13211_2 =>
                   modErr (dsp, "permission_error",
                           "Quintus-style module/2 directive requires --modules=quintus (ISO 13211-2 is active)")
               | Quintus =>
                   (case (!quintusMod, !quintusSawClause) of
                      (SOME prev, _) =>
                        modErr (dsp, "permission_error",
                                "duplicate module/2 directive in file already defining '" ^ prev ^ "'")
                    | (NONE, true) =>
                        modErr (dsp, "permission_error",
                                "module/2 directive must precede clauses in file")
                    | (NONE, false) =>
                        (case modTerm of
                           A.Atom (mName, _) =>
                             let
                               val mb = getOrCreateBuilder (sess, mName, file)
                               val elems = splitProperList (exportsTerm, "module/2 export list")
                               val expSpecs = List.concat (List.map parseExportItem elems)
                               val opEntries =
                                 List.mapPartial
                                   (fn ExportOp {priority, fixity, name, ...} =>
                                         SOME {priority = priority, fixity = fixity, name = name}
                                     | ExportPred _ => NONE)
                                   expSpecs
                               val ops' = applyOpEntries (#ops (!curParser), opEntries, dsp)
                             in
                               #hasInterface mb := true;
                               #hasBody mb := true;
                               #file mb := file;
                               appendListRef (#directExports mb, expSpecs);
                               appendListRef (#directOpExports mb, opEntries);
                               #ops mb := ops';
                               curParser := {ops = ops', lexer = #lexer (!curParser)};
                               quintusMod := SOME mName;
                               registerLoadedFile (sess, file, mName)
                             end
                         | _ => modErr (A.spanOf modTerm, "type_error", "module/2 name must be an atom"))))

            (* Quintus/SWI: :- use_module(FileSpec). *)
          | A.Compound ("use_module", [specTerm], dsp) =>
              (case mode of
                 Iso13211_2 =>
                   modErr (dsp, "permission_error",
                           "use_module/1 requires --modules=quintus (ISO 13211-2 is active)")
               | Quintus =>
                   let
                     val specs =
                       case A.asList specTerm of
                         SOME (es, NONE) => es
                       | _ => [specTerm]
                     val mb = getOrCreateBuilder (sess, currentModName (), file)
                   in
                     List.app
                       (fn s =>
                         let
                           val targetMod = loadExternalFile (s, dsp)
                           val (ops', _) = mergeImportedOps (sess, #ops (!curParser), targetMod, FiltAll, dsp)
                         in
                           appendRef (#pendingImports mb,
                                      {fromModule = targetMod, filter = FiltAll,
                                       isReexport = false, span = dsp});
                           #ops mb := ops';
                           curParser := {ops = ops', lexer = #lexer (!curParser)}
                         end)
                       specs
                   end)

            (* Quintus/SWI: :- use_module(FileSpec, Imports). *)
          | A.Compound ("use_module", [specTerm, impTerm], dsp) =>
              (case mode of
                 Iso13211_2 =>
                   modErr (dsp, "permission_error",
                           "use_module/2 requires --modules=quintus (ISO 13211-2 is active)")
               | Quintus =>
                   let
                     val mb = getOrCreateBuilder (sess, currentModName (), file)
                     val targetMod = loadExternalFile (specTerm, dsp)
                     val filt = parseQuintusImportFilter impTerm
                     val (ops', _) = mergeImportedOps (sess, #ops (!curParser), targetMod, filt, dsp)
                   in
                     appendRef (#pendingImports mb,
                                {fromModule = targetMod, filter = filt,
                                 isReexport = false, span = dsp});
                     #ops mb := ops';
                     curParser := {ops = ops', lexer = #lexer (!curParser)}
                   end)

            (* :- export(PIList). *)
          | A.Compound ("export", [arg], dsp) =>
              let
                val mb = getOrCreateBuilder (sess, currentModName (), file)
                val () =
                  case (mode, !isoBlock) of
                    (Iso13211_2, InBody _) =>
                      modErr (dsp, "permission_error", "export/1 is only allowed in a module interface")
                  | _ => ()
                val expSpecs = List.concat (List.map parseExportItem (splitCommaOrList arg))
                val opEntries =
                  List.mapPartial
                    (fn ExportOp {priority, fixity, name, ...} =>
                          SOME {priority = priority, fixity = fixity, name = name}
                      | ExportPred _ => NONE)
                    expSpecs
                val ops' = applyOpEntries (#ops (!curParser), opEntries, dsp)
              in
                appendListRef (#directExports mb, expSpecs);
                appendListRef (#directOpExports mb, opEntries);
                #ops mb := ops';
                curParser := {ops = ops', lexer = #lexer (!curParser)}
              end

            (* ISO 13211-2: :- import(M2, PIList). *)
          | A.Compound ("import", [modTerm, pisTerm], dsp) =>
              let
                val mb = getOrCreateBuilder (sess, currentModName (), file)
                val fromMod =
                  case modTerm of
                    A.Atom (m, _) => m
                  | _ => modErr (A.spanOf modTerm, "type_error", "import/2 module name must be an atom")
                val items = parseIsoPiList pisTerm
                val filt = FiltSelected items
                val (ops', _) = mergeImportedOps (sess, #ops (!curParser), fromMod, filt, dsp)
              in
                appendRef (#pendingImports mb,
                           {fromModule = fromMod, filter = filt, isReexport = false, span = dsp});
                #ops mb := ops';
                curParser := {ops = ops', lexer = #lexer (!curParser)}
              end

            (* Quintus: :- reexport(FileSpec). *)
          | A.Compound ("reexport", [specTerm], dsp) =>
              (case mode of
                 Iso13211_2 =>
                   modErr (dsp, "permission_error",
                           "reexport/1 requires --modules=quintus; ISO 13211-2 uses reexport/2")
               | Quintus =>
                   let
                     val specs =
                       case A.asList specTerm of
                         SOME (es, NONE) => es
                       | _ => [specTerm]
                     val mb = getOrCreateBuilder (sess, currentModName (), file)
                   in
                     List.app
                       (fn s =>
                         let
                           val targetMod = loadExternalFile (s, dsp)
                           val (ops', reexpOps) =
                             mergeImportedOps (sess, #ops (!curParser), targetMod, FiltAll, dsp)
                         in
                           appendRef (#pendingImports mb,
                                      {fromModule = targetMod, filter = FiltAll,
                                       isReexport = true, span = dsp});
                           appendListRef (#directOpExports mb, reexpOps);
                           #ops mb := ops';
                           curParser := {ops = ops', lexer = #lexer (!curParser)}
                         end)
                       specs
                   end)

            (* ISO 13211-2: :- reexport(M2, PIList). OR Quintus: :- reexport(FileSpec, Imports). *)
          | A.Compound ("reexport", [firstArg, secondArg], dsp) =>
              (case mode of
                 Iso13211_2 =>
                   let
                     val () =
                       case !isoBlock of
                         InBody _ =>
                           modErr (dsp, "permission_error",
                                   "reexport/2 is only allowed in a module interface")
                       | _ => ()
                     val mb = getOrCreateBuilder (sess, currentModName (), file)
                     val fromMod =
                       case firstArg of
                         A.Atom (m, _) => m
                       | _ => modErr (A.spanOf firstArg, "type_error",
                                      "reexport/2 module name must be an atom")
                     val items = parseIsoPiList secondArg
                     val (ops', reexpOps) =
                       mergeImportedOps (sess, #ops (!curParser), fromMod, FiltSelected items, dsp)
                   in
                     appendRef (#pendingImports mb,
                                {fromModule = fromMod, filter = FiltSelected items,
                                 isReexport = true, span = dsp});
                     appendListRef (#directOpExports mb, reexpOps);
                     #ops mb := ops';
                     curParser := {ops = ops', lexer = #lexer (!curParser)}
                   end
               | Quintus =>
                   let
                     val mb = getOrCreateBuilder (sess, currentModName (), file)
                     val targetMod = loadExternalFile (firstArg, dsp)
                     val filt = parseQuintusImportFilter secondArg
                     val (ops', reexpOps) =
                       mergeImportedOps (sess, #ops (!curParser), targetMod, filt, dsp)
                   in
                     appendRef (#pendingImports mb,
                                {fromModule = targetMod, filter = filt,
                                 isReexport = true, span = dsp});
                     appendListRef (#directOpExports mb, reexpOps);
                     #ops mb := ops';
                     curParser := {ops = ops', lexer = #lexer (!curParser)}
                   end)

            (* :- meta_predicate(Specs). *)
          | A.Compound ("meta_predicate", [arg], _) =>
              let
                val mb = getOrCreateBuilder (sess, currentModName (), file)
                val specs = List.map parseMetaSpec (splitCommaOrList arg)
              in
                appendListRef (#metaPreds mb, specs)
              end

            (* Quintus: :- module_transparent(PIs). *)
          | A.Compound ("module_transparent", [arg], dsp) =>
              (case mode of
                 Iso13211_2 =>
                   modErr (dsp, "permission_error",
                           "module_transparent/1 requires --modules=quintus")
               | Quintus =>
                   let
                     val mb = getOrCreateBuilder (sess, currentModName (), file)
                     val pis = extractSimplePis arg
                   in
                     List.app
                       (fn p =>
                         (addUniquePi (#transparentPis mb, p);
                          appendRef (#directives mb, DirTransparent (p, dsp))))
                       pis
                   end)

            (* :- op(Prio, Fix, Name). *)
          | A.Compound ("op", [p, f, n], dsp) =>
              let
                val mb = getOrCreateBuilder (sess, currentModName (), file)
                val entries = parseOpSpec (p, f, n, dsp)
                val ops' = applyOpEntries (#ops (!curParser), entries, dsp)
                val isExportedOp = inIsoInterface ()
              in
                #ops mb := ops';
                curParser := {ops = ops', lexer = #lexer (!curParser)};
                if isExportedOp then
                  (appendListRef (#directOpExports mb, entries);
                   appendListRef (#directExports mb,
                     List.map (fn {priority, fixity, name} =>
                       ExportOp {priority = priority, fixity = fixity, name = name, span = dsp})
                       entries))
                else ();
                List.app
                  (fn {priority, fixity, name} =>
                    appendRef (#directives mb,
                      DirOp {priority = priority, fixity = fixity, name = name,
                             exported = isExportedOp, span = dsp}))
                  entries
              end

            (* :- include(FileSpec). *)
          | A.Compound ("include", [specTerm], dsp) =>
              processInclude (specTerm, dsp)

            (* :- ensure_loaded(FileSpec). *)
          | A.Compound ("ensure_loaded", [specTerm], dsp) =>
              let
                val specs =
                  case A.asList specTerm of
                    SOME (es, NONE) => es
                  | _ => [specTerm]
              in
                List.app (fn s => ignore (loadExternalFile (s, dsp))) specs
              end

            (* :- dynamic/1 *)
          | A.Compound ("dynamic", [arg], dsp) =>
              let
                val mb = getOrCreateBuilder (sess, currentModName (), file)
                val entries = extractDynPis arg
              in
                List.app
                  (fn (p, rawOpt) =>
                    (addUniquePi (#dynamicPis mb, p);
                     addUniquePi (#declaredPis mb, p);
                     appendRef (#directives mb, DirDynamic (p, rawOpt, dsp))))
                  entries
              end

            (* :- multifile/1 *)
          | A.Compound ("multifile", [arg], dsp) =>
              let
                val mb = getOrCreateBuilder (sess, currentModName (), file)
                val pis = extractSimplePis arg
              in
                List.app
                  (fn p =>
                    (addUniquePi (#multifilePis mb, p);
                     addUniquePi (#declaredPis mb, p);
                     appendRef (#directives mb, DirMultifile (p, dsp))))
                  pis
              end

            (* :- discontiguous/1 *)
          | A.Compound ("discontiguous", [arg], dsp) =>
              let
                val mb = getOrCreateBuilder (sess, currentModName (), file)
                val pis = extractSimplePis arg
              in
                List.app
                  (fn p =>
                    (addUniquePi (#discontiguousPis mb, p);
                     appendRef (#directives mb, DirDiscontiguous (p, dsp))))
                  pis
              end

            (* :- initialization(Goal). *)
          | A.Compound ("initialization", [initGoal], dsp) =>
              let
                val () =
                  if inIsoInterface () then
                    modErr (dsp, "permission_error",
                            "initialization/1 is not permitted inside an ISO module interface")
                  else ()
                val mb = getOrCreateBuilder (sess, currentModName (), file)
              in
                appendRef (#directives mb, DirInit (initGoal, dsp))
              end

            (* :- table(Spec). *)
          | A.Compound ("table", [arg], dsp) =>
              if not (#allowTabling (#ext sess)) then
                modErr (dsp, "permission_error",
                        "table/1 directive is disabled in strict ISO mode (enable --ext=tabling)")
              else
                let
                  val mb = getOrCreateBuilder (sess, currentModName (), file)
                  val pis = extractTablePis arg
                in
                  List.app (fn p => addUniquePi (#declaredPis mb, p)) pis;
                  appendRef (#directives mb, DirTable (arg, dsp))
                end

            (* :- chr_constraint/1, chr_type/1, chr_option/2 *)
          | A.Compound ("chr_constraint", [arg], dsp) =>
              if not (#allowChr (#ext sess)) then
                modErr (dsp, "permission_error",
                        "chr_constraint/1 directive is disabled in strict ISO mode (enable --ext=chr)")
              else
                let
                  val mb = getOrCreateBuilder (sess, currentModName (), file)
                  val pis = extractChrPis arg
                in
                  List.app (fn p => addUniquePi (#declaredPis mb, p)) pis;
                  appendRef (#directives mb, DirChrConstraint (arg, dsp))
                end
          | A.Compound ("chr_type", [arg], dsp) =>
              if not (#allowChr (#ext sess)) then
                modErr (dsp, "permission_error",
                        "chr_type/1 directive is disabled in strict ISO mode (enable --ext=chr)")
              else
                let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                  appendRef (#directives mb, DirChrType (arg, dsp))
                end
          | A.Compound ("chr_option", [k, v], dsp) =>
              if not (#allowChr (#ext sess)) then
                modErr (dsp, "permission_error",
                        "chr_option/2 directive is disabled in strict ISO mode (enable --ext=chr)")
              else
                let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                  appendRef (#directives mb, DirChrOption (k, v, dsp))
                end

            (* :- set_prolog_flag(Flag, Val). *)
          | A.Compound ("set_prolog_flag", [A.Atom (flagName, _), valTerm], dsp) =>
              let
                val mb = getOrCreateBuilder (sess, currentModName (), file)
              in
                curParser := applyLiveFlag (!curParser, flagName, valTerm, dsp);
                appendRef (#directives mb, DirFlag (flagName, valTerm, dsp))
              end

            (* :- char_conversion(C1, C2). *)
          | A.Compound ("char_conversion", [A.Atom (s1, _), A.Atom (s2, _)], dsp) =>
              let
                val mb = getOrCreateBuilder (sess, currentModName (), file)
              in
                curParser := applyLiveCharConv (!curParser, s1, s2, dsp);
                appendRef (#directives mb, DirOther (goal, dsp))
              end

          | _ =>
              let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                appendRef (#directives mb, DirOther (goal, sp))
              end
        end

      and processClause (term : A.term, sp : S.span) =
        if inIsoInterface () then
          modErr (sp, "permission_error", "clauses are not permitted inside an ISO module interface")
        else
          let
            val mb = getOrCreateBuilder (sess, currentModName (), file)
          in
            quintusSawClause := true;
            appendRef (#rawClauses mb, (term, sp))
          end

      and processTerm term =
        case term of
          A.Compound (":-", [goal], sp) => processDirective (goal, sp)
        | _ => processClause (term, A.spanOf term)

      val text = S.text {file = file, bytes = src}
      fun loop lexSt =
        case P.parseTermPrefix (!curParser, lexSt) of
          NONE => ()
        | SOME (term, nextLex) =>
            (processTerm term; loop nextLex)

      val () = loop (L.init text)

      val () =
        case !isoBlock of
          InInterface (m, sp) =>
            modErr (sp, "syntax_error", "unclosed module(" ^ m ^ ") interface block")
        | InBody (m, sp) =>
            modErr (sp, "syntax_error", "unclosed body(" ^ m ^ ") block")
        | InUser => ()

      (* Ensure at least `user` or primary module exists *)
      val primaryMod =
        case #mode (#cfg sess) of
          Quintus =>
            (case !quintusMod of
               SOME m => m
             | NONE => (ignore (getOrCreateBuilder (sess, "user", file)); "user"))
        | Iso13211_2 =>
            (case findBuilder (sess, "user") of
               SOME _ => "user"
             | NONE =>
                 (case !firstIsoMod of
                    SOME m => m
                  | NONE => (ignore (getOrCreateBuilder (sess, "user", file)); "user")))
    in
      registerLoadedFile (sess, file, primaryMod);
      primaryMod
    end

  fun processPreParsedItems (sess : session, file : string, items : A.program_item list) : string =
    let
      (* Reuse the exact same directive/clause logic on pre-parsed items! *)
      val baseState = #parserState (#cfg sess)
      val isoBlock = ref InUser
      val quintusMod : string option ref = ref NONE
      val quintusSawClause = ref false
      val firstIsoMod : string option ref = ref NONE
      val () = registerLoadedFile (sess, file, "user")

      fun currentModName () =
        case #mode (#cfg sess) of
          Iso13211_2 =>
            (case !isoBlock of
               InUser => "user"
             | InInterface (m, _) => m
             | InBody (m, _) => m)
        | Quintus =>
            (case !quintusMod of SOME m => m | NONE => "user")

      fun inIsoInterface () =
        case (!isoBlock, #mode (#cfg sess)) of
          (InInterface _, Iso13211_2) => true
        | _ => false

      fun loadExternal (spec, sp) =
        case resolveFileSpec (#cfg sess, file, spec, sp) of
          NONE => modErr (sp, "existence_error", "cannot locate source file for directive")
        | SOME (resolvedPath, content) =>
            (case lookupLoadedFile (sess, resolvedPath) of
               SOME modName => modName
             | NONE => processFileSource (sess, resolvedPath, content))

      fun stepItem item =
        case item of
          A.Clause (term, sp) =>
            if inIsoInterface () then
              modErr (sp, "permission_error",
                      "clauses are not permitted inside an ISO module interface")
            else
              let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                quintusSawClause := true;
                appendRef (#rawClauses mb, (term, sp))
              end
        | A.Directive (goal, sp) =>
            let val mode = #mode (#cfg sess) in
              case goal of
                A.Compound ("module", [modTerm], dsp) =>
                  (case mode of
                     Quintus =>
                       modErr (dsp, "permission_error",
                               "ISO 13211-2 module/1 is not permitted under --modules=quintus; use module/2")
                   | Iso13211_2 =>
                       (case (!isoBlock, modTerm) of
                          (InUser, A.Atom (mName, _)) =>
                            let val mb = getOrCreateBuilder (sess, mName, file) in
                              if !(#hasInterface mb) andalso mName <> "user" then
                                modErr (dsp, "permission_error",
                                        "duplicate module interface for '" ^ mName ^ "'")
                              else
                                (#hasInterface mb := true;
                                 #file mb := file;
                                 isoBlock := InInterface (mName, dsp);
                                 case !firstIsoMod of NONE => firstIsoMod := SOME mName | SOME _ => ())
                            end
                        | (InUser, _) =>
                            modErr (A.spanOf modTerm, "type_error", "module name must be an atom")
                        | _ =>
                            modErr (dsp, "syntax_error", "nested module/1 inside open block")))
              | A.Compound ("end_module", [modTerm], dsp) =>
                  (case mode of
                     Quintus => modErr (dsp, "permission_error", "end_module/1 is ISO 13211-2 only")
                   | Iso13211_2 =>
                       (case (!isoBlock, modTerm) of
                          (InInterface (openMod, _), A.Atom (mName, _)) =>
                            if openMod = mName then isoBlock := InUser
                            else modErr (dsp, "domain_error",
                                         "end_module(" ^ mName ^ ") does not match module(" ^ openMod ^ ")")
                        | (InInterface _, _) =>
                            modErr (A.spanOf modTerm, "type_error", "end_module/1 argument must be an atom")
                        | _ => modErr (dsp, "syntax_error", "end_module/1 outside module interface")))
              | A.Compound ("body", [modTerm], dsp) =>
                  (case mode of
                     Quintus => modErr (dsp, "permission_error", "body/1 is ISO 13211-2 only")
                   | Iso13211_2 =>
                       (case (!isoBlock, modTerm) of
                          (InUser, A.Atom (mName, _)) =>
                            let val mb = getOrCreateBuilder (sess, mName, file) in
                              #hasBody mb := true;
                              isoBlock := InBody (mName, dsp)
                            end
                        | (InUser, _) =>
                            modErr (A.spanOf modTerm, "type_error", "body module name must be an atom")
                        | _ => modErr (dsp, "syntax_error", "nested body/1 inside open block")))
              | A.Compound ("end_body", [modTerm], dsp) =>
                  (case mode of
                     Quintus => modErr (dsp, "permission_error", "end_body/1 is ISO 13211-2 only")
                   | Iso13211_2 =>
                       (case (!isoBlock, modTerm) of
                          (InBody (openMod, _), A.Atom (mName, _)) =>
                            if openMod = mName then isoBlock := InUser
                            else modErr (dsp, "domain_error",
                                         "end_body(" ^ mName ^ ") does not match body(" ^ openMod ^ ")")
                        | (InBody _, _) =>
                            modErr (A.spanOf modTerm, "type_error", "end_body/1 argument must be an atom")
                        | _ => modErr (dsp, "syntax_error", "end_body/1 outside module body")))
              | A.Compound ("module", [modTerm, exportsTerm], dsp) =>
                  (case mode of
                     Iso13211_2 =>
                       modErr (dsp, "permission_error",
                               "Quintus-style module/2 directive requires --modules=quintus (ISO 13211-2 is active)")
                   | Quintus =>
                       (case (!quintusMod, !quintusSawClause, modTerm) of
                          (SOME prev, _, _) =>
                            modErr (dsp, "permission_error",
                                    "duplicate module/2 directive in file already defining '" ^ prev ^ "'")
                        | (NONE, true, _) =>
                            modErr (dsp, "permission_error", "module/2 directive must precede clauses")
                        | (NONE, false, A.Atom (mName, _)) =>
                            let
                              val mb = getOrCreateBuilder (sess, mName, file)
                              val elems = splitProperList (exportsTerm, "module/2 export list")
                              val expSpecs = List.concat (List.map parseExportItem elems)
                              val opEntries =
                                List.mapPartial
                                  (fn ExportOp {priority, fixity, name, ...} =>
                                        SOME {priority = priority, fixity = fixity, name = name}
                                    | ExportPred _ => NONE)
                                  expSpecs
                            in
                              #hasInterface mb := true;
                              #hasBody mb := true;
                              #file mb := file;
                              appendListRef (#directExports mb, expSpecs);
                              appendListRef (#directOpExports mb, opEntries);
                              #ops mb := applyOpEntries (#ops baseState, opEntries, dsp);
                              quintusMod := SOME mName;
                              registerLoadedFile (sess, file, mName)
                            end
                        | _ => modErr (A.spanOf modTerm, "type_error", "module/2 name must be an atom")))
              | A.Compound ("use_module", [specTerm], dsp) =>
                  (case mode of
                     Iso13211_2 =>
                       modErr (dsp, "permission_error",
                               "use_module/1 requires --modules=quintus (ISO 13211-2 is active)")
                   | Quintus =>
                       let
                         val specs =
                           case A.asList specTerm of SOME (es, NONE) => es | _ => [specTerm]
                         val mb = getOrCreateBuilder (sess, currentModName (), file)
                       in
                         List.app
                           (fn s =>
                             let val targetMod = loadExternal (s, dsp) in
                               appendRef (#pendingImports mb,
                                          {fromModule = targetMod, filter = FiltAll,
                                           isReexport = false, span = dsp})
                             end)
                           specs
                       end)
              | A.Compound ("use_module", [specTerm, impTerm], dsp) =>
                  (case mode of
                     Iso13211_2 =>
                       modErr (dsp, "permission_error",
                               "use_module/2 requires --modules=quintus (ISO 13211-2 is active)")
                   | Quintus =>
                       let
                         val mb = getOrCreateBuilder (sess, currentModName (), file)
                         val targetMod = loadExternal (specTerm, dsp)
                         val filt = parseQuintusImportFilter impTerm
                       in
                         appendRef (#pendingImports mb,
                                    {fromModule = targetMod, filter = filt,
                                     isReexport = false, span = dsp})
                       end)
              | A.Compound ("export", [arg], dsp) =>
                  let
                    val mb = getOrCreateBuilder (sess, currentModName (), file)
                    val () =
                      case (mode, !isoBlock) of
                        (Iso13211_2, InBody _) =>
                          modErr (dsp, "permission_error", "export/1 is only allowed in a module interface")
                      | _ => ()
                    val expSpecs = List.concat (List.map parseExportItem (splitCommaOrList arg))
                    val opEntries =
                      List.mapPartial
                        (fn ExportOp {priority, fixity, name, ...} =>
                              SOME {priority = priority, fixity = fixity, name = name}
                          | ExportPred _ => NONE)
                        expSpecs
                  in
                    appendListRef (#directExports mb, expSpecs);
                    appendListRef (#directOpExports mb, opEntries)
                  end
              | A.Compound ("import", [modTerm, pisTerm], dsp) =>
                  let
                    val mb = getOrCreateBuilder (sess, currentModName (), file)
                    val fromMod =
                      case modTerm of
                        A.Atom (m, _) => m
                      | _ => modErr (A.spanOf modTerm, "type_error", "import/2 module name must be an atom")
                  in
                    appendRef (#pendingImports mb,
                               {fromModule = fromMod, filter = FiltSelected (parseIsoPiList pisTerm),
                                isReexport = false, span = dsp})
                  end
              | A.Compound ("reexport", [specTerm], dsp) =>
                  (case mode of
                     Iso13211_2 =>
                       modErr (dsp, "permission_error",
                               "reexport/1 requires --modules=quintus; ISO 13211-2 uses reexport/2")
                   | Quintus =>
                       let
                         val specs =
                           case A.asList specTerm of SOME (es, NONE) => es | _ => [specTerm]
                         val mb = getOrCreateBuilder (sess, currentModName (), file)
                       in
                         List.app
                           (fn s =>
                             let val targetMod = loadExternal (s, dsp) in
                               appendRef (#pendingImports mb,
                                          {fromModule = targetMod, filter = FiltAll,
                                           isReexport = true, span = dsp})
                             end)
                           specs
                       end)
              | A.Compound ("reexport", [firstArg, secondArg], dsp) =>
                  (case mode of
                     Iso13211_2 =>
                       let
                         val () =
                           case !isoBlock of
                             InBody _ =>
                               modErr (dsp, "permission_error",
                                       "reexport/2 is only allowed in a module interface")
                           | _ => ()
                         val mb = getOrCreateBuilder (sess, currentModName (), file)
                         val fromMod =
                           case firstArg of
                             A.Atom (m, _) => m
                           | _ => modErr (A.spanOf firstArg, "type_error",
                                          "reexport/2 module name must be an atom")
                       in
                         appendRef (#pendingImports mb,
                                    {fromModule = fromMod,
                                     filter = FiltSelected (parseIsoPiList secondArg),
                                     isReexport = true, span = dsp})
                       end
                   | Quintus =>
                       let
                         val mb = getOrCreateBuilder (sess, currentModName (), file)
                         val targetMod = loadExternal (firstArg, dsp)
                         val filt = parseQuintusImportFilter secondArg
                       in
                         appendRef (#pendingImports mb,
                                    {fromModule = targetMod, filter = filt,
                                     isReexport = true, span = dsp})
                       end)
              | A.Compound ("meta_predicate", [arg], _) =>
                  let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                    appendListRef (#metaPreds mb, List.map parseMetaSpec (splitCommaOrList arg))
                  end
              | A.Compound ("module_transparent", [arg], dsp) =>
                  (case mode of
                     Iso13211_2 =>
                       modErr (dsp, "permission_error",
                               "module_transparent/1 requires --modules=quintus")
                   | Quintus =>
                       let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                         List.app
                           (fn p =>
                             (addUniquePi (#transparentPis mb, p);
                              appendRef (#directives mb, DirTransparent (p, dsp))))
                           (extractSimplePis arg)
                       end)
              | A.Compound ("op", [p, f, n], dsp) =>
                  let
                    val mb = getOrCreateBuilder (sess, currentModName (), file)
                    val entries = parseOpSpec (p, f, n, dsp)
                    val isExportedOp = inIsoInterface ()
                  in
                    #ops mb := applyOpEntries (!(#ops mb), entries, dsp);
                    if isExportedOp then
                      (appendListRef (#directOpExports mb, entries);
                       appendListRef (#directExports mb,
                         List.map (fn {priority, fixity, name} =>
                           ExportOp {priority = priority, fixity = fixity, name = name, span = dsp})
                           entries))
                    else ();
                    List.app
                      (fn {priority, fixity, name} =>
                        appendRef (#directives mb,
                          DirOp {priority = priority, fixity = fixity, name = name,
                                 exported = isExportedOp, span = dsp}))
                      entries
                  end
              | A.Compound ("include", [specTerm], dsp) =>
                  (case resolveFileSpec (#cfg sess, file, specTerm, dsp) of
                     NONE => modErr (dsp, "existence_error", "cannot locate included file")
                   | SOME (resolvedPath, content) =>
                       if List.exists (fn p => p = resolvedPath) (!(#includeStack sess)) then
                         modErr (dsp, "permission_error", "cyclic include of '" ^ resolvedPath ^ "'")
                       else
                         let
                           val oldStack = !(#includeStack sess)
                           val () = #includeStack sess := resolvedPath :: oldStack
                           val (incItems, _) = P.parseFile (#parserState (#cfg sess), resolvedPath, content)
                           val () =
                             (List.app stepItem incItems;
                              #includeStack sess := oldStack)
                             handle e => (#includeStack sess := oldStack; raise e)
                         in () end)
              | A.Compound ("ensure_loaded", [specTerm], dsp) =>
                  let
                    val specs =
                      case A.asList specTerm of SOME (es, NONE) => es | _ => [specTerm]
                  in
                    List.app (fn s => ignore (loadExternal (s, dsp))) specs
                  end
              | A.Compound ("dynamic", [arg], dsp) =>
                  let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                    List.app
                      (fn (p, rawOpt) =>
                        (addUniquePi (#dynamicPis mb, p);
                         addUniquePi (#declaredPis mb, p);
                         appendRef (#directives mb, DirDynamic (p, rawOpt, dsp))))
                      (extractDynPis arg)
                  end
              | A.Compound ("multifile", [arg], dsp) =>
                  let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                    List.app
                      (fn p =>
                        (addUniquePi (#multifilePis mb, p);
                         addUniquePi (#declaredPis mb, p);
                         appendRef (#directives mb, DirMultifile (p, dsp))))
                      (extractSimplePis arg)
                  end
              | A.Compound ("discontiguous", [arg], dsp) =>
                  let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                    List.app
                      (fn p =>
                        (addUniquePi (#discontiguousPis mb, p);
                         appendRef (#directives mb, DirDiscontiguous (p, dsp))))
                      (extractSimplePis arg)
                  end
              | A.Compound ("initialization", [initGoal], dsp) =>
                  let
                    val () =
                      if inIsoInterface () then
                        modErr (dsp, "permission_error",
                                "initialization/1 is not permitted inside an ISO module interface")
                      else ()
                    val mb = getOrCreateBuilder (sess, currentModName (), file)
                  in
                    appendRef (#directives mb, DirInit (initGoal, dsp))
                  end
              | A.Compound ("table", [arg], dsp) =>
                  if not (#allowTabling (#ext sess)) then
                    modErr (dsp, "permission_error",
                            "table/1 directive is disabled in strict ISO mode (enable --ext=tabling)")
                  else
                    let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                      List.app (fn p => addUniquePi (#declaredPis mb, p)) (extractTablePis arg);
                      appendRef (#directives mb, DirTable (arg, dsp))
                    end
              | A.Compound ("chr_constraint", [arg], dsp) =>
                  if not (#allowChr (#ext sess)) then
                    modErr (dsp, "permission_error",
                            "chr_constraint/1 directive is disabled in strict ISO mode (enable --ext=chr)")
                  else
                    let val mb = getOrCreateBuilder (sess, currentModName (), file) in
                      List.app (fn p => addUniquePi (#declaredPis mb, p)) (extractChrPis arg);
                      appendRef (#directives mb, DirChrConstraint (arg, dsp))
                    end
              | A.Compound ("chr_type", [arg], dsp) =>
                  if not (#allowChr (#ext sess)) then
                    modErr (dsp, "permission_error",
                            "chr_type/1 directive is disabled in strict ISO mode (enable --ext=chr)")
                  else
                    appendRef (#directives (getOrCreateBuilder (sess, currentModName (), file)),
                               DirChrType (arg, dsp))
              | A.Compound ("chr_option", [k, v], dsp) =>
                  if not (#allowChr (#ext sess)) then
                    modErr (dsp, "permission_error",
                            "chr_option/2 directive is disabled in strict ISO mode (enable --ext=chr)")
                  else
                    appendRef (#directives (getOrCreateBuilder (sess, currentModName (), file)),
                               DirChrOption (k, v, dsp))
              | A.Compound ("set_prolog_flag", [A.Atom (flagName, _), valTerm], dsp) =>
                  appendRef (#directives (getOrCreateBuilder (sess, currentModName (), file)),
                             DirFlag (flagName, valTerm, dsp))
              | _ =>
                  appendRef (#directives (getOrCreateBuilder (sess, currentModName (), file)),
                             DirOther (goal, sp))
            end

      val () = List.app stepItem items
      val () =
        case !isoBlock of
          InInterface (m, sp) =>
            modErr (sp, "syntax_error", "unclosed module(" ^ m ^ ") interface block")
        | InBody (m, sp) =>
            modErr (sp, "syntax_error", "unclosed body(" ^ m ^ ") block")
        | InUser => ()
      val primaryMod =
        case #mode (#cfg sess) of
          Quintus =>
            (case !quintusMod of
               SOME m => m
             | NONE => (ignore (getOrCreateBuilder (sess, "user", file)); "user"))
        | Iso13211_2 =>
            (case findBuilder (sess, "user") of
               SOME _ => "user"
             | NONE =>
                 (case !firstIsoMod of
                    SOME m => m
                  | NONE => (ignore (getOrCreateBuilder (sess, "user", file)); "user")))
    in
      registerLoadedFile (sess, file, primaryMod);
      primaryMod
    end

  (* Detect CHR rule terms so module resolution preserves them cleanly. *)
  fun isChrRuleTerm term =
    let
      fun strip t =
        case t of
          A.Compound ("@", [_, inner], _) => strip inner
        | A.Compound ("pragma", [inner, _], _) => strip inner
        | _ => t
    in
      case strip term of
        A.Compound ("<=>", [_, _], _) => true
      | A.Compound ("==>", [_, _], _) => true
      | _ => false
    end

  (* Extract the defined predicate indicator `(modOpt, pi)` of a clause. *)
  fun clauseHeadPi (term : A.term) : (string option * pi) option =
    let
      fun simpleHead h =
        case h of
          A.Compound (":", [A.Atom (m, _), inner], _) =>
            (case simpleHead inner of
               SOME (_, p) => SOME (SOME m, p)
             | NONE => NONE)
        | A.Atom (name, _) => SOME (NONE, {name = name, arity = 0})
        | A.Compound (name, args, _) => SOME (NONE, {name = name, arity = List.length args})
        | _ => NONE
      fun dcgHead h =
        let
          val nt =
            case h of
              A.Compound (",", [left, _], _) => left
            | A.Compound (":", [m, A.Compound (",", [left, _], _)], sp) =>
                A.Compound (":", [m, left], sp)
            | _ => h
        in
          case simpleHead nt of
            SOME (mOpt, {name, arity}) => SOME (mOpt, {name = name, arity = arity + 2})
          | NONE => NONE
        end
    in
      if isChrRuleTerm term then NONE
      else
        case term of
          A.Compound (":-", [head, _], _) => simpleHead head
        | A.Compound ("-->", [head, _], _) => dcgHead head
        | _ => simpleHead term
    end

  (* ISO 13211-1/2/3 & SWI built-in predicates and built-in meta-predicate specs *)
  fun isBuiltin (mode : module_mode, name : string, arity : int) : bool =
    if String.size name > 0 andalso String.sub (name, 0) = #"$" then true
    else
      case (name, arity) of
        ("true", 0) => true
      | ("fail", 0) => true
      | ("false", 0) => true
      | ("!", 0) => true
      | ("repeat", 0) => true
      | ("call", n) => n >= 1
      | ("\\+", 1) => true
      | ("once", 1) => true
      | ("catch", 3) => true
      | ("throw", 1) => true
      | ("=", 2) => true
      | ("\\=", 2) => true
      | ("unify_with_occurs_check", 2) => true
      | ("==", 2) => true
      | ("\\==", 2) => true
      | ("@<", 2) => true
      | ("@=<", 2) => true
      | ("@>", 2) => true
      | ("@>=", 2) => true
      | ("compare", 3) => true
      | ("sort", 2) => true
      | ("keysort", 2) => true
      | ("var", 1) => true
      | ("nonvar", 1) => true
      | ("atom", 1) => true
      | ("integer", 1) => true
      | ("float", 1) => true
      | ("number", 1) => true
      | ("atomic", 1) => true
      | ("compound", 1) => true
      | ("callable", 1) => true
      | ("ground", 1) => true
      | ("acyclic_term", 1) => true
      | ("functor", 3) => true
      | ("arg", 3) => true
      | ("=..", 2) => true
      | ("copy_term", 2) => true
      | ("subsumes_term", 2) => true
      | ("term_variables", 2) => true
      | ("is", 2) => true
      | ("=:=", 2) => true
      | ("=\\=", 2) => true
      | ("<", 2) => true
      | ("=<", 2) => true
      | (">", 2) => true
      | (">=", 2) => true
      | ("clause", 2) => true
      | ("current_predicate", 1) => true
      | ("predicate_property", 2) => true
      | ("current_module", 1) => true
      | ("asserta", 1) => true
      | ("assertz", 1) => true
      | ("retract", 1) => true
      | ("retractall", 1) => true
      | ("abolish", 1) => true
      | ("findall", 3) => true
      | ("bagof", 3) => true
      | ("setof", 3) => true
      | ("current_input", 1) => true
      | ("current_output", 1) => true
      | ("set_input", 1) => true
      | ("set_output", 1) => true
      | ("open", 3) => true
      | ("open", 4) => true
      | ("close", 1) => true
      | ("close", 2) => true
      | ("flush_output", 0) => true
      | ("flush_output", 1) => true
      | ("stream_property", 2) => true
      | ("at_end_of_stream", 0) => true
      | ("at_end_of_stream", 1) => true
      | ("set_stream_position", 2) => true
      | ("get_char", 1) => true
      | ("get_char", 2) => true
      | ("get_code", 1) => true
      | ("get_code", 2) => true
      | ("peek_char", 1) => true
      | ("peek_char", 2) => true
      | ("peek_code", 1) => true
      | ("peek_code", 2) => true
      | ("put_char", 1) => true
      | ("put_char", 2) => true
      | ("put_code", 1) => true
      | ("put_code", 2) => true
      | ("nl", 0) => true
      | ("nl", 1) => true
      | ("get_byte", 1) => true
      | ("get_byte", 2) => true
      | ("peek_byte", 1) => true
      | ("peek_byte", 2) => true
      | ("put_byte", 1) => true
      | ("put_byte", 2) => true
      | ("read_term", 2) => true
      | ("read_term", 3) => true
      | ("read", 1) => true
      | ("read", 2) => true
      | ("write_term", 2) => true
      | ("write_term", 3) => true
      | ("write", 1) => true
      | ("write", 2) => true
      | ("writeq", 1) => true
      | ("writeq", 2) => true
      | ("write_canonical", 1) => true
      | ("write_canonical", 2) => true
      | ("op", 3) => true
      | ("current_op", 3) => true
      | ("char_conversion", 2) => true
      | ("current_char_conversion", 2) => true
      | ("atom_length", 2) => true
      | ("atom_concat", 3) => true
      | ("sub_atom", 5) => true
      | ("atom_chars", 2) => true
      | ("atom_codes", 2) => true
      | ("char_code", 2) => true
      | ("number_chars", 2) => true
      | ("number_codes", 2) => true
      | ("set_prolog_flag", 2) => true
      | ("current_prolog_flag", 2) => true
      | ("halt", 0) => true
      | ("halt", 1) => true
      | ("phrase", 2) => true
      | ("phrase", 3) => true
      | _ =>
          (case mode of
             Iso13211_2 => false
           | Quintus =>
               (case (name, arity) of
                  ("=@=", 2) => true
                | ("\\=@=", 2) => true
                | ("copy_term", 3) => true
                | ("copy_term_3", 3) => true
                | ("call_continuation", 1) => true
                | ("reset", 3) => true
                | ("shift", 1) => true
                | ("attvar", 1) => true
                | ("put_attr", 3) => true
                | ("get_attr", 3) => true
                | ("del_attr", 2) => true
                | ("get_attrs", 2) => true
                | ("put_attrs", 2) => true
                | ("del_attrs", 1) => true
                | ("freeze", 2) => true
                | ("frozen", 2) => true
                | ("dif", 2) => true
                | ("when", 2) => true
                | ("tnot", 1) => true
                | ("tabled_call", 1) => true
                | ("untable", 1) => true
                | ("abolish_all_tables", 0) => true
                | ("abolish_module_tables", 1) => true
                | ("abolish_table_subgoals", 1) => true
                | ("current_table", 2) => true
                | ("find_chr_constraint", 1) => true
                | ("chr_show_store", 1) => true
                | ("chr_wakeup", 1) => true
                | ("string", 1) => true
                | ("string_length", 2) => true
                | ("string_codes", 2) => true
                | ("string_chars", 2) => true
                | ("string_concat", 3) => true
                | ("sub_string", 5) => true
                | ("split_string", 4) => true
                | ("atom_string", 2) => true
                | ("number_string", 2) => true
                | ("term_string", 2) => true
                | ("term_string", 3) => true
                | ("string_lower", 2) => true
                | ("string_upper", 2) => true
                | ("is_dict", 1) => true
                | ("is_dict", 2) => true
                | ("dict_create", 3) => true
                | ("dict_pairs", 3) => true
                | ("get_dict", 3) => true
                | ("get_dict", 5) => true
                | ("put_dict", 3) => true
                | ("put_dict", 4) => true
                | ("del_dict", 4) => true
                | ("select_dict", 3) => true
                | (":<", 2) => true
                | (">:<", 2) => true
                | ("dict_unify_partial", 2) => true
                | ("dict_subsumes", 2) => true
                | ("b_set_dict", 3) => true
                | ("nb_set_dict", 3) => true
                | ("nb_link_dict", 3) => true
                | ("rational", 1) => true
                | ("rational", 3) => true
                | _ => false))

  fun builtinMetaSpec (name : string, arity : int) : meta_arg list option =
    case (name, arity) of
      ("call", n) =>
        if n >= 1 then SOME (MetaGoal (n - 1) :: List.tabulate (n - 1, fn _ => MetaNormal))
        else NONE
    | ("\\+", 1) => SOME [MetaGoal 0]
    | ("once", 1) => SOME [MetaGoal 0]
    | ("catch", 3) => SOME [MetaGoal 0, MetaNormal, MetaGoal 0]
    | ("findall", 3) => SOME [MetaNormal, MetaGoal 0, MetaNormal]
    | ("bagof", 3) => SOME [MetaNormal, MetaExistential, MetaNormal]
    | ("setof", 3) => SOME [MetaNormal, MetaExistential, MetaNormal]
    | ("phrase", 2) => SOME [MetaDcg, MetaNormal]
    | ("phrase", 3) => SOME [MetaDcg, MetaNormal, MetaNormal]
    | ("asserta", 1) => SOME [MetaColon]
    | ("assertz", 1) => SOME [MetaColon]
    | ("retract", 1) => SOME [MetaColon]
    | ("retractall", 1) => SOME [MetaColon]
    | ("abolish", 1) => SOME [MetaColon]
    | ("clause", 2) => SOME [MetaColon, MetaNormal]
    | ("current_predicate", 1) => SOME [MetaColon]
    | ("predicate_property", 2) => SOME [MetaColon, MetaNormal]
    | ("reset", 3) => SOME [MetaGoal 0, MetaNormal, MetaNormal]
    | ("freeze", 2) => SOME [MetaNormal, MetaGoal 0]
    | ("when", 2) => SOME [MetaNormal, MetaGoal 0]
    | ("tnot", 1) => SOME [MetaGoal 0]
    | ("tabled_call", 1) => SOME [MetaGoal 0]
    | _ => NONE

  (* Phase 2 + Phase 3: Fixpoint export/import resolution, validation, and
     module-qualification of clauses and meta-predicate arguments. *)
  type resolved_export_entry = {
    localPi : pi,
    origin : qual_pi,
    isDcg : bool,
    span : S.span
  }

  type mod_tables = {
    builder : mod_builder,
    expPreds : resolved_export_entry list ref,
    expOps : O.entry list ref,
    impPreds : import_pred_info list ref,
    impOps : import_op_info list ref,
    localDefined : pi list
  }

  fun finalizeSession (sess : session, entryModule : string) : resolved_program =
    let
      val mode = #mode (#cfg sess)
      val builders = !(#mods sess)

      (* Validate ISO 13211-2: every body(M) must have a matching module(M) interface. *)
      val () =
        case mode of
          Iso13211_2 =>
            List.app
              (fn (mb : mod_builder) =>
                if !(#hasBody mb) andalso not (!(#hasInterface mb)) then
                  modErr (S.noSpan, "existence_error",
                          "module body '" ^ #name mb ^ "' has no matching module(" ^ #name mb ^ ") interface")
                else ())
              builders
        | Quintus => ()

      (* Compute locally defined PIs per module *)
      fun collectLocalDefined (mb : mod_builder) : pi list =
        let
          val fromClauses =
            List.mapPartial
              (fn (term, _) =>
                case clauseHeadPi term of
                  SOME (NONE, p) => SOME p
                | SOME (SOME m, p) => if m = #name mb then SOME p else NONE
                | NONE => NONE)
              (!(#rawClauses mb))
          val all = fromClauses @ (!(#declaredPis mb))
          fun dedup ([], acc) = List.rev acc
            | dedup (p :: ps, acc) =
                if List.exists (fn q => piEq (p, q)) acc then dedup (ps, acc)
                else dedup (ps, p :: acc)
        in
          dedup (all, [])
        end

      val tables : mod_tables list =
        List.map
          (fn mb =>
            let
              val initExpPreds =
                List.mapPartial
                  (fn ExportPred {name, arity, isDcg, span} =>
                        SOME {localPi = {name = name, arity = arity},
                              origin = {module = #name mb, name = name, arity = arity},
                              isDcg = isDcg,
                              span = span}
                    | ExportOp _ => NONE)
                  (!(#directExports mb))
            in
              {builder = mb,
               expPreds = ref initExpPreds,
               expOps = ref (!(#directOpExports mb)),
               impPreds = ref [],
               impOps = ref [],
               localDefined = collectLocalDefined mb}
            end)
          builders

      fun findTable name =
        List.find (fn (t : mod_tables) => #name (#builder t) = name) tables

      fun addExportPred (t : mod_tables, entry : resolved_export_entry) : bool =
        case List.find (fn e => piEq (#localPi e, #localPi entry)) (!(#expPreds t)) of
          NONE => (#expPreds t := (!(#expPreds t)) @ [entry]; true)
        | SOME existing =>
            if qualPiEq (#origin existing, #origin entry) then false
            else
              modErr (#span entry, "permission_error",
                      "export conflict in module '" ^ #name (#builder t) ^ "' for "
                      ^ piToString (#localPi entry))

      fun addExportOp (t : mod_tables, entry : O.entry) : bool =
        if List.exists (fn e => opEntryEq (e, entry)) (!(#expOps t)) then false
        else (#expOps t := (!(#expOps t)) @ [entry]; true)

      (* Resolve matching exports from `srcTbl` according to `filter`.
         When `strict = true`, verifies every explicitly named item exists. *)
      fun matchExports (srcTbl : mod_tables, fromMod : string, filt : import_filter, strict : bool)
          : (resolved_export_entry * string) list * O.entry list =
        let
          val srcPreds = !(#expPreds srcTbl)
          val srcOps = !(#expOps srcTbl)
        in
          case filt of
            FiltAll =>
              (List.map (fn e => (e, #name (#localPi e))) srcPreds, srcOps)
          | FiltExcept excl =>
              let
                fun isExclPred (e : resolved_export_entry) =
                  List.exists
                    (fn SelPred sp =>
                          #origName sp = #name (#localPi e) andalso #arity sp = #arity (#localPi e)
                      | _ => false)
                    excl
                fun isExclOp (e : O.entry) =
                  List.exists
                    (fn SelOp eo =>
                          #priority eo = #priority e andalso #fixity eo = #fixity e
                          andalso #name eo = #name e
                      | _ => false)
                    excl
              in
                (List.map (fn e => (e, #name (#localPi e))) (List.filter (not o isExclPred) srcPreds),
                 List.filter (not o isExclOp) srcOps)
              end
          | FiltSelected items =>
              let
                val matchedPreds =
                  List.mapPartial
                    (fn SelPred {origName, localName, arity, span, ...} =>
                          (case List.find (fn e => #name (#localPi e) = origName andalso #arity (#localPi e) = arity) srcPreds of
                             SOME e => SOME (e, localName)
                           | NONE =>
                               if strict then
                                 modErr (span, "permission_error",
                                         "predicate " ^ origName ^ "/" ^ Int.toString arity
                                         ^ " is not exported by module '" ^ fromMod ^ "'")
                               else NONE)
                      | SelOp _ => NONE)
                    items
                val matchedOps =
                  case mode of
                    Iso13211_2 => srcOps
                  | Quintus =>
                      List.mapPartial
                        (fn SelOp {priority, fixity, name, span} =>
                              let val cand = {priority = priority, fixity = fixity, name = name} in
                                if List.exists (fn e => opEntryEq (e, cand)) srcOps then SOME cand
                                else if strict then
                                  modErr (span, "permission_error",
                                          "operator '" ^ name ^ "' is not exported by module '" ^ fromMod ^ "'")
                                else NONE
                              end
                          | SelPred _ => NONE)
                        items
              in
                (matchedPreds, matchedOps)
              end
        end

      (* Phase 2a: Fixpoint propagation for reexports and import+export forwarding *)
      fun propagateOnce () : bool =
        let
          val changed = ref false
        in
          List.app
            (fn (t : mod_tables) =>
              List.app
                (fn (piReq : pending_import) =>
                  if #isReexport piReq then
                    case findTable (#fromModule piReq) of
                      NONE => ()
                    | SOME srcTbl =>
                        let
                          val (preds, ops) =
                            matchExports (srcTbl, #fromModule piReq, #filter piReq, false)
                        in
                          List.app
                            (fn (e, localName) =>
                              let
                                val expEntry = {
                                  localPi = {name = localName, arity = #arity (#localPi e)},
                                  origin = #origin e,
                                  isDcg = #isDcg e,
                                  span = #span piReq
                                }
                              in
                                if addExportPred (t, expEntry) then changed := true else ()
                              end)
                            preds;
                          List.app
                            (fn oe =>
                              if addExportOp (t, oe) then changed := true else ())
                            ops
                        end
                  else
                    (* Check if module explicitly exported something it also imported *)
                    case findTable (#fromModule piReq) of
                      NONE => ()
                    | SOME srcTbl =>
                        let
                          val (preds, _) =
                            matchExports (srcTbl, #fromModule piReq, #filter piReq, false)
                        in
                          List.app
                            (fn (e, localName) =>
                              let
                                val lp = {name = localName, arity = #arity (#localPi e)}
                                val updated =
                                  List.map
                                    (fn ex =>
                                      if piEq (#localPi ex, lp)
                                         andalso #module (#origin ex) = #name (#builder t)
                                         andalso not (List.exists (fn d => piEq (d, lp)) (#localDefined t))
                                         andalso not (qualPiEq (#origin ex, #origin e))
                                      then
                                        (changed := true;
                                         {localPi = #localPi ex, origin = #origin e,
                                          isDcg = #isDcg ex, span = #span ex})
                                      else ex)
                                    (!(#expPreds t))
                              in
                                #expPreds t := updated
                              end)
                            preds
                        end)
                (!(#pendingImports (#builder t))))
            tables;
          !changed
        end

      fun runFixpoint limit =
        if limit <= 0 then ()
        else if propagateOnce () then runFixpoint (limit - 1)
        else ()

      val () = runFixpoint (List.length tables + 4)

      (* Phase 2b: Strictly validate all imports/reexports and detect clashes *)
      val () =
        List.app
          (fn (t : mod_tables) =>
            let
              val mb = #builder t
              val curName = #name mb
              fun addImpPred (ip : import_pred_info) =
                let
                  val lpi = {name = #localName ip, arity = #arity ip}
                in
                  case List.find (fn x => #localName x = #localName ip andalso #arity x = #arity ip)
                                 (!(#impPreds t)) of
                    NONE =>
                      (* Check clash with local definition in this module *)
                      if List.exists (fn d => piEq (d, lpi)) (#localDefined t)
                         andalso not (#module (#origin ip) = curName)
                      then
                        modErr (#span ip, "permission_error",
                                "import of " ^ piToString lpi ^ " from '" ^ #fromModule ip
                                ^ "' conflicts with local definition in '" ^ curName ^ "'")
                      else
                        #impPreds t := (!(#impPreds t)) @ [ip]
                  | SOME existing =>
                      if qualPiEq (#origin existing, #origin ip) then ()
                      else
                        modErr (#span ip, "permission_error",
                                "import clash in module '" ^ curName ^ "' for "
                                ^ piToString lpi ^ " between '" ^ #fromModule existing
                                ^ "' and '" ^ #fromModule ip ^ "'")
                end
              fun addImpOp (io : import_op_info) =
                let
                  val e = {priority = #priority io, fixity = #fixity io, name = #name io}
                in
                  if List.exists (fn x =>
                       #priority x = #priority io andalso #fixity x = #fixity io
                       andalso #name x = #name io) (!(#impOps t))
                  then ()
                  else
                    (#impOps t := (!(#impOps t)) @ [io];
                     #ops mb := applyOpEntries (!(#ops mb), [e], #span io))
                end
            in
              List.app
                (fn (piReq : pending_import) =>
                  case findTable (#fromModule piReq) of
                    NONE =>
                      modErr (#span piReq, "existence_error",
                              "cannot import from unknown module '" ^ #fromModule piReq ^ "'")
                  | SOME srcTbl =>
                      let
                        val (preds, ops) =
                          matchExports (srcTbl, #fromModule piReq, #filter piReq, true)
                      in
                        List.app
                          (fn (e, localName) =>
                            addImpPred {
                              fromModule = #fromModule piReq,
                              origName = #name (#localPi e),
                              localName = localName,
                              arity = #arity (#localPi e),
                              origin = #origin e,
                              span = #span piReq
                            })
                          preds;
                        List.app
                          (fn oe =>
                            addImpOp {
                              fromModule = #fromModule piReq,
                              priority = #priority oe,
                              fixity = #fixity oe,
                              name = #name oe,
                              span = #span piReq
                            })
                          ops
                      end)
                (!(#pendingImports mb))
            end)
          tables

      (* Lookup helper for meta_predicate specs on a qualified predicate *)
      fun lookupMetaSpec (qpi : qual_pi) : meta_arg list option =
        case findTable (#module qpi) of
          NONE => NONE
        | SOME t =>
            (case List.find (fn (ms : meta_spec) => #name ms = #name qpi andalso #arity ms = #arity qpi)
                            (!(#metaPreds (#builder t))) of
               SOME ms => SOME (#args ms)
             | NONE => NONE)

      fun mkCallTerm (name, args, sp) =
        if List.null args then A.Atom (name, sp)
        else A.Compound (name, args, sp)

      fun mkQualTerm (m, inner, sp) =
        A.Compound (":", [A.Atom (m, sp), inner], sp)

      (* Check visibility of `targetMod:name/arity` called from `callerMod` and
         resolve through any reexports to its defining `qual_pi`. *)
      fun resolveQualifiedCall (callerMod : string, targetMod : string, name : string,
                                arity : int, sp : S.span) : qual_pi =
        if targetMod = callerMod then
          (* Own module: check local, then imported, else own *)
          (case findTable callerMod of
             NONE => {module = callerMod, name = name, arity = arity}
           | SOME t =>
               if List.exists (fn d => #name d = name andalso #arity d = arity) (#localDefined t) then
                 {module = callerMod, name = name, arity = arity}
               else
                 (case List.find (fn ip => #localName ip = name andalso #arity ip = arity) (!(#impPreds t)) of
                    SOME ip => #origin ip
                  | NONE => {module = callerMod, name = name, arity = arity}))
        else if targetMod = "system" orelse targetMod = "iso" then
          {module = targetMod, name = name, arity = arity}
        else
          case findTable targetMod of
            NONE =>
              (case mode of
                 Iso13211_2 =>
                   if targetMod = "user" then {module = targetMod, name = name, arity = arity}
                   else modErr (sp, "existence_error",
                                "module '" ^ targetMod ^ "' does not exist")
               | Quintus => {module = targetMod, name = name, arity = arity})
          | SOME targetTbl =>
              (case List.find (fn e => #name (#localPi e) = name andalso #arity (#localPi e) = arity)
                              (!(#expPreds targetTbl)) of
                 SOME exp => #origin exp
               | NONE =>
                   (case mode of
                      Iso13211_2 =>
                        if targetMod = "user" then
                          {module = "user", name = name, arity = arity}
                        else
                          modErr (sp, "permission_error",
                                  "predicate " ^ name ^ "/" ^ Int.toString arity
                                  ^ " is not exported by module '" ^ targetMod ^ "'")
                    | Quintus =>
                        (* Quintus/SWI allows M:Goal to reach private predicates of M *)
                        (case List.find (fn ip => #localName ip = name andalso #arity ip = arity)
                                        (!(#impPreds targetTbl)) of
                           SOME ip => #origin ip
                         | NONE => {module = targetMod, name = name, arity = arity})))

      (* Phase 3: Module-qualify goals, DCG bodies, and meta-predicate arguments *)
      val curMetaVars : string list ref = ref []

      fun isMetaVar (v : string) : bool =
        List.exists (fn x => x = v) (!curMetaVars)

      fun headMetaVars (curMod : string, head : A.term) : string list =
        let
          val (m, inner) =
            case head of
              A.Compound (":", [A.Atom (hm, _), hInner], _) => (hm, hInner)
            | _ => (curMod, head)
        in
          case inner of
            A.Compound (name, args, _) =>
              (case lookupMetaSpec {module = m, name = name, arity = List.length args} of
                 NONE => []
               | SOME specs =>
                   if List.length specs <> List.length args then []
                   else
                     List.mapPartial
                       (fn (spArg, termArg) =>
                          case (spArg, termArg) of
                            (MetaNormal, _) => NONE
                          | (_, A.Var (v, _)) => SOME v
                          | _ => NONE)
                       (ListPair.zip (specs, args)))
          | _ => []
        end

      fun qualifyMetaArg (curTbl : mod_tables, argSpec : meta_arg, arg : A.term) : A.term =
        let
          val curMod = #name (#builder curTbl)
        in
          case argSpec of
            MetaNormal => arg
          | MetaColon =>
              (case arg of
                 A.Compound (":", [A.Atom (tm, _), inner], sp) =>
                   (if mode = Iso13211_2 andalso tm <> curMod then
                      (case inner of
                         A.Compound ("/", [A.Atom (f, _), A.Int (n, nsp)], _) =>
                           ignore (resolveQualifiedCall (curMod, tm, f, parseArity (n, nsp), sp))
                       | A.Compound (":-", [head, _], _) =>
                           (case head of
                              A.Atom (f, _) => ignore (resolveQualifiedCall (curMod, tm, f, 0, sp))
                            | A.Compound (f, xs, _) =>
                                ignore (resolveQualifiedCall (curMod, tm, f, List.length xs, sp))
                            | _ => ())
                       | A.Atom (f, _) => ignore (resolveQualifiedCall (curMod, tm, f, 0, sp))
                       | A.Compound (f, xs, _) =>
                           ignore (resolveQualifiedCall (curMod, tm, f, List.length xs, sp))
                       | _ => ())
                    else ();
                    arg)
               | A.Compound (":", [_, _], _) => arg
               | A.Var (v, _) => if isMetaVar v then arg else mkQualTerm (curMod, arg, A.spanOf arg)
               | _ => mkQualTerm (curMod, arg, A.spanOf arg))
          | MetaExistential =>
              (case arg of
                 A.Compound ("^", [v, inner], sp) =>
                   A.Compound ("^", [v, qualifyMetaArg (curTbl, MetaExistential, inner)], sp)
               | _ => qualifyMetaArg (curTbl, MetaGoal 0, arg))
          | MetaDcg =>
              qualifyDcgBody (curTbl, arg)
          | MetaGoal extra =>
              (case arg of
                 A.Var (v, sp) => if isMetaVar v then arg else mkQualTerm (curMod, arg, sp)
               | A.Anon sp => mkQualTerm (curMod, arg, sp)
               | A.Compound (":", [A.Atom (tm, _), inner], sp) =>
                   (case inner of
                      A.Atom (f, isp) =>
                        let
                          val effArity = extra
                          val qpi = resolveQualifiedCall (curMod, tm, f, effArity, sp)
                        in
                          mkQualTerm (#module qpi, A.Atom (#name qpi, isp), sp)
                        end
                    | A.Compound (f, args, isp) =>
                        if extra = 0 andalso (f = "," orelse f = ";" orelse f = "->" orelse f = "*->" orelse f = "\\+" orelse f = ":") then
                          qualifyGoalInMod (curTbl, tm, inner)
                        else
                          let
                            val effArity = List.length args + extra
                            val qpi = resolveQualifiedCall (curMod, tm, f, effArity, sp)
                          in
                            mkQualTerm (#module qpi, A.Compound (#name qpi, args, isp), sp)
                          end
                    | _ =>
                        if mode = Iso13211_2 andalso curMod <> tm then mkQualTerm (curMod, arg, sp)
                        else arg)
               | A.Compound (":", [_, _], sp) =>
                   if mode = Iso13211_2 then mkQualTerm (curMod, arg, sp) else arg
               | _ =>
                   if extra = 0 then qualifyGoal (curTbl, arg)
                   else
                     (case arg of
                        A.Atom (f, sp) =>
                          let val effArity = extra in
                            case List.find (fn ip => #localName ip = f andalso #arity ip = effArity)
                                           (!(#impPreds curTbl)) of
                              SOME ip => mkQualTerm (#module (#origin ip), A.Atom (#name (#origin ip), sp), sp)
                            | NONE =>
                                if List.exists (fn d => #name d = f andalso #arity d = effArity) (#localDefined curTbl) then
                                  mkQualTerm (curMod, arg, sp)
                                else if isBuiltin (mode, f, effArity) then arg
                                else mkQualTerm (curMod, arg, sp)
                          end
                      | A.Compound (f, args, sp) =>
                          let val effArity = List.length args + extra in
                            case List.find (fn ip => #localName ip = f andalso #arity ip = effArity)
                                           (!(#impPreds curTbl)) of
                              SOME ip =>
                                mkQualTerm (#module (#origin ip),
                                            A.Compound (#name (#origin ip), args, sp), sp)
                            | NONE =>
                                if List.exists (fn d => #name d = f andalso #arity d = effArity) (#localDefined curTbl) then
                                  mkQualTerm (curMod, arg, sp)
                                else if isBuiltin (mode, f, effArity) then arg
                                else mkQualTerm (curMod, arg, sp)
                          end
                      | _ => arg))
        end

      and qualifyMetaArgs (curTbl : mod_tables, metaOpt : meta_arg list option, args : A.term list)
          : A.term list =
        case metaOpt of
          NONE => args
        | SOME specs =>
            if List.length specs = List.length args then
              ListPair.map (fn (s, a) => qualifyMetaArg (curTbl, s, a)) (specs, args)
            else
              args

      and qualifyGoalInMod (callerTbl : mod_tables, targetMod : string, goal : A.term) : A.term =
        let
          val callerMod = #name (#builder callerTbl)
        in
          case goal of
            A.Compound (",", [a, b], sp) =>
              A.Compound (",", [qualifyGoalInMod (callerTbl, targetMod, a),
                                qualifyGoalInMod (callerTbl, targetMod, b)], sp)
          | A.Compound (";", [a, b], sp) =>
              A.Compound (";", [qualifyGoalInMod (callerTbl, targetMod, a),
                                qualifyGoalInMod (callerTbl, targetMod, b)], sp)
          | A.Compound ("->", [a, b], sp) =>
              A.Compound ("->", [qualifyGoalInMod (callerTbl, targetMod, a),
                                 qualifyGoalInMod (callerTbl, targetMod, b)], sp)
          | A.Compound ("*->", [a, b], sp) =>
              A.Compound ("*->", [qualifyGoalInMod (callerTbl, targetMod, a),
                                  qualifyGoalInMod (callerTbl, targetMod, b)], sp)
          | A.Compound ("\\+", [a], sp) =>
              A.Compound ("\\+", [qualifyGoalInMod (callerTbl, targetMod, a)], sp)
          | A.Compound (":", [A.Atom (m2, _), inner], _) =>
              qualifyGoalInMod (callerTbl, m2, inner)
          | A.Atom (name, sp) =>
              if isBuiltin (mode, name, 0) andalso
                 (name = "true" orelse name = "fail" orelse name = "false"
                  orelse name = "!" orelse name = "repeat")
              then goal
              else
                let val qpi = resolveQualifiedCall (callerMod, targetMod, name, 0, sp) in
                  mkQualTerm (#module qpi, A.Atom (#name qpi, sp), sp)
                end
          | A.Compound (name, args, sp) =>
              let
                val arity = List.length args
                val qpi = resolveQualifiedCall (callerMod, targetMod, name, arity, sp)
                val metaOpt = lookupMetaSpec qpi
                val args' = qualifyMetaArgs (callerTbl, metaOpt, args)
              in
                mkQualTerm (#module qpi, A.Compound (#name qpi, args', sp), sp)
              end
          | _ =>
              let val qual = mkQualTerm (targetMod, goal, A.spanOf goal) in
                if mode = Iso13211_2 andalso callerMod <> targetMod then
                  mkQualTerm (callerMod, qual, A.spanOf goal)
                else qual
              end
        end

      and qualifyGoal (curTbl : mod_tables, goal : A.term) : A.term =
        let
          val curMod = #name (#builder curTbl)
        in
          case goal of
            A.Var (v, sp) => if isMetaVar v then goal else mkQualTerm (curMod, goal, sp)
          | A.Anon sp => mkQualTerm (curMod, goal, sp)
          | A.Compound (",", [a, b], sp) =>
              A.Compound (",", [qualifyGoal (curTbl, a), qualifyGoal (curTbl, b)], sp)
          | A.Compound (";", [a, b], sp) =>
              A.Compound (";", [qualifyGoal (curTbl, a), qualifyGoal (curTbl, b)], sp)
          | A.Compound ("->", [a, b], sp) =>
              A.Compound ("->", [qualifyGoal (curTbl, a), qualifyGoal (curTbl, b)], sp)
          | A.Compound ("*->", [a, b], sp) =>
              A.Compound ("*->", [qualifyGoal (curTbl, a), qualifyGoal (curTbl, b)], sp)
          | A.Compound ("\\+", [a], sp) =>
              A.Compound ("\\+", [qualifyGoal (curTbl, a)], sp)
          | A.Compound (":", [A.Atom (targetMod, _), inner], _) =>
              qualifyGoalInMod (curTbl, targetMod, inner)
          | A.Compound (":", [_, _], sp) =>
              if mode = Iso13211_2 then mkQualTerm (curMod, goal, sp) else goal
          | A.Atom (name, sp) =>
              (case List.find (fn ip => #localName ip = name andalso #arity ip = 0) (!(#impPreds curTbl)) of
                 SOME ip => mkQualTerm (#module (#origin ip), A.Atom (#name (#origin ip), sp), sp)
               | NONE =>
                   if List.exists (fn d => #name d = name andalso #arity d = 0) (#localDefined curTbl) then
                     mkQualTerm (curMod, goal, sp)
                   else if isBuiltin (mode, name, 0) then
                     goal
                   else
                     mkQualTerm (curMod, goal, sp))
          | A.Compound (name, args, sp) =>
              let val arity = List.length args in
                case List.find (fn ip => #localName ip = name andalso #arity ip = arity)
                               (!(#impPreds curTbl)) of
                  SOME ip =>
                    let
                      val qpi = #origin ip
                      val args' = qualifyMetaArgs (curTbl, lookupMetaSpec qpi, args)
                    in
                      mkQualTerm (#module qpi, A.Compound (#name qpi, args', sp), sp)
                    end
                | NONE =>
                    if List.exists (fn d => #name d = name andalso #arity d = arity) (#localDefined curTbl) then
                      let
                        val qpi = {module = curMod, name = name, arity = arity}
                        val args' = qualifyMetaArgs (curTbl, lookupMetaSpec qpi, args)
                      in
                        mkQualTerm (curMod, A.Compound (name, args', sp), sp)
                      end
                    else if isBuiltin (mode, name, arity) then
                      let
                        val args' = qualifyMetaArgs (curTbl, builtinMetaSpec (name, arity), args)
                      in
                        A.Compound (name, args', sp)
                      end
                    else
                      let
                        val qpi = {module = curMod, name = name, arity = arity}
                        val args' = qualifyMetaArgs (curTbl, lookupMetaSpec qpi, args)
                      in
                        mkQualTerm (curMod, A.Compound (name, args', sp), sp)
                      end
              end
          | _ => goal
        end

      and qualifyDcgBodyInMod (callerTbl : mod_tables, targetMod : string, body : A.term) : A.term =
        let
          val callerMod = #name (#builder callerTbl)
        in
          case body of
            A.Var (_, sp) => mkQualTerm (targetMod, body, sp)
          | A.Anon sp => mkQualTerm (targetMod, body, sp)
          | A.Atom ("[]", _) => body
          | A.Atom ("!", _) => body
          | A.Atom ("{}", _) => body
          | A.Compound (".", _, _) => body
          | A.Compound ("{}", [g], sp) => A.Compound ("{}", [qualifyGoalInMod (callerTbl, targetMod, g)], sp)
          | A.Compound (",", [a, b], sp) =>
              A.Compound (",", [qualifyDcgBodyInMod (callerTbl, targetMod, a),
                                qualifyDcgBodyInMod (callerTbl, targetMod, b)], sp)
          | A.Compound (";", [a, b], sp) =>
              A.Compound (";", [qualifyDcgBodyInMod (callerTbl, targetMod, a),
                                qualifyDcgBodyInMod (callerTbl, targetMod, b)], sp)
          | A.Compound ("|", [a, b], sp) =>
              A.Compound ("|", [qualifyDcgBodyInMod (callerTbl, targetMod, a),
                                qualifyDcgBodyInMod (callerTbl, targetMod, b)], sp)
          | A.Compound ("->", [a, b], sp) =>
              A.Compound ("->", [qualifyDcgBodyInMod (callerTbl, targetMod, a),
                                 qualifyDcgBodyInMod (callerTbl, targetMod, b)], sp)
          | A.Compound ("*->", [a, b], sp) =>
              A.Compound ("*->", [qualifyDcgBodyInMod (callerTbl, targetMod, a),
                                  qualifyDcgBodyInMod (callerTbl, targetMod, b)], sp)
          | A.Compound ("\\+", [a], sp) =>
              A.Compound ("\\+", [qualifyDcgBodyInMod (callerTbl, targetMod, a)], sp)
          | A.Compound (":", [A.Atom (tm2, _), inner], _) =>
              qualifyDcgBodyInMod (callerTbl, tm2, inner)
          | A.Atom (f, isp) =>
              let val qpi = resolveQualifiedCall (callerMod, targetMod, f, 2, isp) in
                mkQualTerm (#module qpi, A.Atom (#name qpi, isp), isp)
              end
          | A.Compound (f, args, isp) =>
              let val qpi = resolveQualifiedCall (callerMod, targetMod, f, List.length args + 2, isp) in
                mkQualTerm (#module qpi, A.Compound (#name qpi, args, isp), isp)
              end
          | _ => body
        end

      and qualifyDcgBody (curTbl : mod_tables, body : A.term) : A.term =
        let
          val curMod = #name (#builder curTbl)
        in
          case body of
            A.Var (v, sp) => if isMetaVar v then body else mkQualTerm (curMod, body, sp)
          | A.Anon sp => mkQualTerm (curMod, body, sp)
          | A.Atom ("[]", _) => body
          | A.Atom ("!", _) => body
          | A.Atom ("{}", _) => body
          | A.Compound (".", _, _) => body
          | A.Compound ("{}", [g], sp) => A.Compound ("{}", [qualifyGoal (curTbl, g)], sp)
          | A.Compound (",", [a, b], sp) =>
              A.Compound (",", [qualifyDcgBody (curTbl, a), qualifyDcgBody (curTbl, b)], sp)
          | A.Compound (";", [a, b], sp) =>
              A.Compound (";", [qualifyDcgBody (curTbl, a), qualifyDcgBody (curTbl, b)], sp)
          | A.Compound ("|", [a, b], sp) =>
              A.Compound ("|", [qualifyDcgBody (curTbl, a), qualifyDcgBody (curTbl, b)], sp)
          | A.Compound ("->", [a, b], sp) =>
              A.Compound ("->", [qualifyDcgBody (curTbl, a), qualifyDcgBody (curTbl, b)], sp)
          | A.Compound ("*->", [a, b], sp) =>
              A.Compound ("*->", [qualifyDcgBody (curTbl, a), qualifyDcgBody (curTbl, b)], sp)
          | A.Compound ("\\+", [a], sp) =>
              A.Compound ("\\+", [qualifyDcgBody (curTbl, a)], sp)
          | A.Compound (":", [A.Atom (tm, _), inner], _) =>
              qualifyDcgBodyInMod (curTbl, tm, inner)
          | A.Compound (":", [_, _], _) => body
          | A.Atom (name, sp) =>
              let val effArity = 2 in
                case List.find (fn ip => #localName ip = name andalso #arity ip = effArity)
                               (!(#impPreds curTbl)) of
                  SOME ip => mkQualTerm (#module (#origin ip), A.Atom (#name (#origin ip), sp), sp)
                | NONE => mkQualTerm (curMod, body, sp)
              end
          | A.Compound (name, args, sp) =>
              if name = "call" andalso List.length args >= 1 then
                let
                  val g0 = List.hd args
                  val rest = List.tl args
                  val g0' = qualifyMetaArg (curTbl, MetaGoal (List.length rest + 2), g0)
                in
                  A.Compound ("call", g0' :: rest, sp)
                end
              else if name = "phrase" andalso List.length args = 1 then
                A.Compound ("phrase", [qualifyDcgBody (curTbl, List.hd args)], sp)
              else
                let val effArity = List.length args + 2 in
                  case List.find (fn ip => #localName ip = name andalso #arity ip = effArity)
                                 (!(#impPreds curTbl)) of
                    SOME ip =>
                      mkQualTerm (#module (#origin ip), A.Compound (#name (#origin ip), args, sp), sp)
                  | NONE => mkQualTerm (curMod, body, sp)
                end
          | _ => body
        end

      fun qualifyHead (curMod : string, head : A.term) : A.term =
        case head of
          A.Compound (":", [A.Atom _, _], _) => head
        | _ => mkQualTerm (curMod, head, A.spanOf head)

      fun qualifyDcgHead (curMod : string, head : A.term) : A.term =
        case head of
          A.Compound (",", [nt, pb], sp) =>
            A.Compound (",", [qualifyHead (curMod, nt), pb], sp)
        | _ => qualifyHead (curMod, head)

      fun qualifyClause (curTbl : mod_tables, (term : A.term, sp : S.span)) : A.term * S.span =
        let val curMod = #name (#builder curTbl) in
          if isChrRuleTerm term then
            (term, sp)
          else
            case term of
              A.Compound (":-", [head, body], csp) =>
                let
                  val () = curMetaVars := headMetaVars (curMod, head)
                  val qBody = qualifyGoal (curTbl, body)
                  val () = curMetaVars := []
                in
                  (A.Compound (":-", [qualifyHead (curMod, head), qBody], csp), sp)
                end
            | A.Compound ("-->", [head, body], csp) =>
                let
                  val () = curMetaVars := headMetaVars (curMod, head)
                  val qBody = qualifyDcgBody (curTbl, body)
                  val () = curMetaVars := []
                in
                  (A.Compound ("-->", [qualifyDcgHead (curMod, head), qBody], csp), sp)
                end
            | _ =>
                (qualifyHead (curMod, term), sp)
        end

      fun buildResolvedModule (t : mod_tables) : resolved_module =
        let
          val mb = #builder t
          val curMod = #name mb
          val qualClauses = List.map (fn c => qualifyClause (t, c)) (!(#rawClauses mb))
          val qualDirectives =
            List.map
              (fn DirInit (g, sp) => DirInit (qualifyGoal (t, g), sp)
                | d => d)
              (!(#directives mb))

          val allExports : export_spec list =
            List.map
              (fn {localPi, isDcg, span, ...} =>
                ExportPred {name = #name localPi, arity = #arity localPi, isDcg = isDcg, span = span})
              (!(#expPreds t))
            @ List.map
                (fn {priority, fixity, name} =>
                  ExportOp {priority = priority, fixity = fixity, name = name, span = S.noSpan})
                (!(#expOps t))

          val allImports : import_spec list =
            List.map ImportPred (!(#impPreds t))
            @ List.map ImportOp (!(#impOps t))

          (* Build pred_def list covering local definitions and imported predicates *)
          val allPis : pi list =
            let
              val impPis = List.map (fn ip => {name = #localName ip, arity = #arity ip}) (!(#impPreds t))
              val expPis = List.map #localPi (!(#expPreds t))
              val raw = #localDefined t @ impPis @ expPis
              fun dedup ([], acc) = List.rev acc
                | dedup (p :: ps, acc) =
                    if List.exists (fn q => piEq (p, q)) acc then dedup (ps, acc)
                    else dedup (ps, p :: acc)
            in
              sortBy piCmp (dedup (raw, []))
            end

          fun clausesForPi (p : pi) =
            List.filter
              (fn (cTerm, _) =>
                case clauseHeadPi cTerm of
                  SOME (SOME m, cp) => m = curMod andalso piEq (cp, p)
                | SOME (NONE, cp) => piEq (cp, p)
                | NONE => false)
              qualClauses

          val predDefs : pred_def list =
            List.map
              (fn p =>
                let
                  val impOpt =
                    List.find (fn ip => #localName ip = #name p andalso #arity ip = #arity p)
                              (!(#impPreds t))
                  val qual =
                    case impOpt of
                      SOME ip => #origin ip
                    | NONE => {module = curMod, name = #name p, arity = #arity p}
                  val exported = List.exists (fn e => piEq (#localPi e, p)) (!(#expPreds t))
                  val metaOpt =
                    List.find (fn (ms : meta_spec) => #name ms = #name p andalso #arity ms = #arity p)
                              (!(#metaPreds mb))
                in
                  {pi = p,
                   qualified = qual,
                   exported = exported,
                   importedFrom = Option.map #origin impOpt,
                   isDynamic = List.exists (fn x => piEq (x, p)) (!(#dynamicPis mb)),
                   isMultifile = List.exists (fn x => piEq (x, p)) (!(#multifilePis mb)),
                   isDiscontiguous = List.exists (fn x => piEq (x, p)) (!(#discontiguousPis mb)),
                   isTransparent = List.exists (fn x => piEq (x, p)) (!(#transparentPis mb)),
                   meta = metaOpt,
                   clauses = clausesForPi p}
                end)
              allPis

          val sortedExpOps =
            let
              val tbl = List.foldl (fn ({priority, fixity, name}, acc) =>
                                      O.defineUnchecked (acc, priority, fixity, name))
                                   O.empty (!(#expOps t))
            in
              O.all tbl
            end

          val sortedExpPreds =
            sortBy (fn ((p1, _), (p2, _)) => piCmp (p1, p2))
              (List.map (fn e => (#localPi e, #origin e)) (!(#expPreds t)))

          val exportedMeta =
            List.filter
              (fn (ms : meta_spec) =>
                List.exists (fn e => #name (#localPi e) = #name ms andalso #arity (#localPi e) = #arity ms)
                            (!(#expPreds t)))
              (!(#metaPreds mb))

          val deps =
            dedupStrings (List.map #fromModule (!(#pendingImports mb)))

          val ifaceVal : iface = {
            name = curMod,
            mode = mode,
            exportedPreds = sortedExpPreds,
            exportedOps = sortedExpOps,
            exportedMeta = exportedMeta,
            dependencies = deps
          }
        in
          {name = curMod,
           file = !(#file mb),
           exports = allExports,
           imports = allImports,
           ops = !(#ops mb),
           exportedOps = sortedExpOps,
           metaPreds = !(#metaPreds mb),
           directives = qualDirectives,
           preds = predDefs,
           clauses = qualClauses,
           iface = ifaceVal}
        end

      val resolvedMods = List.map buildResolvedModule tables
      val allClauses = List.concat (List.map #clauses resolvedMods)
      val initGoals =
        List.concat
          (List.map
            (fn (rm : resolved_module) =>
              List.mapPartial
                (fn DirInit (g, sp) => SOME (#name rm, g, sp)
                  | _ => NONE)
                (#directives rm))
            resolvedMods)
    in
      {mode = mode,
       entryModule = entryModule,
       modules = resolvedMods,
       allClauses = allClauses,
       initGoals = initGoals}
    end

  fun resolveSourceWith (cfg : config, ext : ext_flags, file : string, src : string) : resolved_program =
    let
      val sess : session = {
        cfg = cfg,
        ext = ext,
        mods = ref [],
        loadedFiles = ref [],
        includeStack = ref [file]
      }
      val entryMod = processFileSource (sess, file, src)
    in
      finalizeSession (sess, entryMod)
    end

  fun resolveSource (cfg : config, file : string, src : string) : resolved_program =
    resolveSourceWith (cfg, defaultExtFlagsFor cfg, file, src)

  fun resolveItemsWith (cfg : config, ext : ext_flags, file : string, items : A.program_item list) : resolved_program =
    let
      val sess : session = {
        cfg = cfg,
        ext = ext,
        mods = ref [],
        loadedFiles = ref [],
        includeStack = ref [file]
      }
      val entryMod = processPreParsedItems (sess, file, items)
    in
      finalizeSession (sess, entryMod)
    end

  fun resolveItems (cfg : config, file : string, items : A.program_item list) : resolved_program =
    resolveItemsWith (cfg, defaultExtFlagsFor cfg, file, items)

  fun findModule (prog : resolved_program, name : string) : resolved_module option =
    List.find (fn (m : resolved_module) => #name m = name) (#modules prog)

  fun isExported (m : resolved_module, target : pi) : bool =
    List.exists
      (fn ExportPred {name, arity, ...} => name = #name target andalso arity = #arity target
        | ExportOp _ => false)
      (#exports m)
end
