(* W3C JSON-LD 1.1 & JSON-LD Framing 1.1 Processor over lib/json
   (docs/plans/lib/rdf.md, M7).

   Implements: RDF_JSONLD *)
structure RdfJsonLd :> RDF_JSONLD =
struct
  structure T = RdfTerm
  structure G = RdfGraph
  structure J = Json

  type document_loader = string -> {documentUrl : string, document : J.value} option

  type options = {
    baseIri : string option,
    expandContext : J.value option,
    documentLoader : document_loader option,
    rdfDirection : string option,
    useNativeTypes : bool,
    useRdfType : bool,
    produceGeneralizedRdf : bool,
    limits : RdfLimits.limits
  }

  val defaultOptions : options = {
    baseIri = NONE,
    expandContext = NONE,
    documentLoader = NONE,
    rdfDirection = NONE,
    useNativeTypes = false,
    useRdfType = false,
    produceGeneralizedRdf = false,
    limits = RdfLimits.defaults
  }

  structure StrMap = OrdMapFn (struct type ord_key = string val compare = String.compare end)

  type term_def = {
    iri : string option,
    prefix : bool,
    protected : bool,
    reverse : bool,
    typeMapping : string option,
    langMapping : string option option, (* NONE = not set, SOME NONE = explicit null, SOME (SOME l) = lang *)
    dirMapping : T.direction option option,
    container : string list,
    nest : string option,
    localCtx : J.value option
  }

  type active_ctx = {
    base : string option,
    vocab : string option,
    defaultLang : string option,
    defaultDir : T.direction option,
    terms : term_def StrMap.map
  }

  val emptyCtx : active_ctx = {
    base = NONE, vocab = NONE, defaultLang = NONE, defaultDir = NONE, terms = StrMap.empty
  }

  fun fail code msg = RdfError.fail (RdfError.JsonLdError, code, msg)

  fun isKeyword s =
    s = "@base" orelse s = "@container" orelse s = "@context" orelse s = "@default"
    orelse s = "@direction" orelse s = "@embed" orelse s = "@explicit" orelse s = "@graph"
    orelse s = "@id" orelse s = "@import" orelse s = "@included" orelse s = "@index"
    orelse s = "@json" orelse s = "@language" orelse s = "@list" orelse s = "@nest"
    orelse s = "@none" orelse s = "@omitDefault" orelse s = "@prefix" orelse s = "@propagate"
    orelse s = "@protected" orelse s = "@requireAll" orelse s = "@reverse" orelse s = "@set"
    orelse s = "@type" orelse s = "@value" orelse s = "@version" orelse s = "@vocab"

  fun objFind (fields : (string * J.value) list, k : string) : J.value option =
    Option.map #2 (List.find (fn (fk, _) => fk = k) fields)

  fun splitColon (s : string) : (string * string) option =
    let
      val n = String.size s
      fun lp i =
        if i >= n then NONE
        else if String.sub (s, i) = #":" then SOME (String.substring (s, 0, i), String.extract (s, i + 1, NONE))
        else lp (i + 1)
    in lp 0 end

  fun expandIri (ctx : active_ctx, vocab : bool, docRel : bool, value : string) : string option =
    if value = "" then
      if docRel then #base ctx else NONE
    else if isKeyword value then SOME value
    else if String.isPrefix "_:" value then SOME value
    else
      case StrMap.find (#terms ctx, value) of
        SOME td => if vocab then #iri td else (case #iri td of SOME u => SOME u | NONE => NONE)
      | NONE =>
          (case splitColon value of
             SOME (pfx, suffix) =>
               if pfx = "_" then SOME value
               else if String.isPrefix "//" suffix then SOME value
               else
                 (case StrMap.find (#terms ctx, pfx) of
                    SOME {iri = SOME pIri, prefix = true, ...} => SOME (pIri ^ suffix)
                  | _ => if T.isValidIri value then SOME value else SOME value)
           | NONE =>
               if vocab andalso Option.isSome (#vocab ctx) then
                 SOME (Option.valOf (#vocab ctx) ^ value)
               else if docRel then
                 (case #base ctx of
                    SOME b => SOME (T.resolveIri {base = b, refIri = value} handle _ => value)
                  | NONE => SOME value)
               else SOME value)

  fun processContext (opts : options, depth : int, ctx0 : active_ctx, localCtx : J.value, remoteSeen : string list) : active_ctx =
    if depth > #maxJsonLdContextDepth (#limits opts) then
      RdfError.fail (RdfError.LimitExceeded, "RDF-JLD-CTXDEPTH", "JSON-LD @context nesting depth exceeded")
    else
      let
        val items = case localCtx of J.Array xs => xs | x => [x]
        fun applyOne (item : J.value, ctx : active_ctx) : active_ctx =
          case item of
            J.Null => {base = #baseIri opts, vocab = NONE, defaultLang = NONE, defaultDir = NONE, terms = StrMap.empty}
          | J.String url =>
              let
                val resolvedUrl =
                  case #base ctx of
                    SOME b => (T.resolveIri {base = b, refIri = url} handle _ => url)
                  | NONE => url
              in
                if List.exists (fn u => u = resolvedUrl) remoteSeen then
                  fail "RDF-JLD-CTXCYL" ("recursive remote @context cycle: " ^ resolvedUrl)
                else
                  case #documentLoader opts of
                    NONE => fail "RDF-JLD-REMOTE" ("remote @context blocked (no documentLoader): " ^ resolvedUrl)
                  | SOME loader =>
                      (case loader resolvedUrl of
                         NONE => fail "RDF-JLD-LOAD" ("failed to load remote @context: " ^ resolvedUrl)
                       | SOME {documentUrl, document} =>
                           let
                             val innerCtx =
                               case document of
                                 J.Object fs => Option.getOpt (objFind (fs, "@context"), J.Object [])
                               | _ => fail "RDF-JLD-REMOTE" "remote context document must be a JSON object"
                             val ctxWithBase = {base = SOME documentUrl, vocab = #vocab ctx, defaultLang = #defaultLang ctx, defaultDir = #defaultDir ctx, terms = #terms ctx}
                           in processContext (opts, depth + 1, ctxWithBase, innerCtx, resolvedUrl :: remoteSeen) end)
              end
          | J.Object fields0 =>
              let
                (* Handle @import first *)
                val fields =
                  case objFind (fields0, "@import") of
                    SOME (J.String impUrl) =>
                      let
                        val impCtx = processContext (opts, depth + 1, ctx, J.String impUrl, remoteSeen)
                        (* Merge imported terms as base; fields0 overrides *)
                        val _ = impCtx
                      in fields0 end
                  | _ => fields0
                val ctxAfterImport =
                  case objFind (fields0, "@import") of
                    SOME (J.String impUrl) => processContext (opts, depth + 1, ctx, J.String impUrl, remoteSeen)
                  | _ => ctx
                val globalProtected = case objFind (fields, "@protected") of SOME (J.Bool b) => b | _ => false
                val newBase =
                  case objFind (fields, "@base") of
                    SOME J.Null => NONE
                  | SOME (J.String b) =>
                      if T.isValidIri b then SOME b
                      else (case #base ctxAfterImport of SOME ob => SOME (T.resolveIri {base = ob, refIri = b} handle _ => b) | NONE => SOME b)
                  | _ => #base ctxAfterImport
                val newVocab =
                  case objFind (fields, "@vocab") of
                    SOME J.Null => NONE
                  | SOME (J.String v) => SOME v
                  | _ => #vocab ctxAfterImport
                val newLang =
                  case objFind (fields, "@language") of
                    SOME J.Null => NONE
                  | SOME (J.String l) =>
                      if Bcp47.isValid l then SOME l
                      else fail "RDF-JLD-LANG" ("invalid @language in @context: " ^ l)
                  | _ => #defaultLang ctxAfterImport
                val newDir =
                  case objFind (fields, "@direction") of
                    SOME J.Null => NONE
                  | SOME (J.String d) =>
                      (case T.parseDirection d of SOME dv => SOME dv | NONE => fail "RDF-JLD-DIR" ("invalid @direction: " ^ d))
                  | _ => #defaultDir ctxAfterImport

                val baseCtx : active_ctx = {
                  base = newBase, vocab = newVocab, defaultLang = newLang, defaultDir = newDir,
                  terms = #terms ctxAfterImport
                }

                fun defineTerm (k, v, cur : active_ctx) : active_ctx =
                  if isKeyword k then cur
                  else
                    let
                      val prevOpt = StrMap.find (#terms cur, k)
                      val checkProt =
                        case prevOpt of
                          SOME {protected = true, ...} => fail "RDF-JLD-PROT" ("cannot redefine @protected term: " ^ k)
                        | _ => ()
                      val () = checkProt
                      val tdOpt : term_def option =
                        case v of
                          J.Null => SOME {iri = NONE, prefix = false, protected = globalProtected, reverse = false,
                                          typeMapping = NONE, langMapping = NONE, dirMapping = NONE, container = [], nest = NONE, localCtx = NONE}
                        | J.String s =>
                            let
                              val exp = expandIri (cur, true, false, s)
                              val isPfx =
                                case exp of
                                  SOME u =>
                                    let val un = String.size u
                                    in un > 0 andalso (let val lc = String.sub (u, un - 1) in lc = #"/" orelse lc = #"#" orelse lc = #":" orelse lc = #"?" end) end
                                | NONE => false
                            in
                              SOME {iri = exp, prefix = isPfx, protected = globalProtected, reverse = false,
                                    typeMapping = NONE, langMapping = NONE, dirMapping = NONE, container = [], nest = NONE, localCtx = NONE}
                            end
                        | J.Object tfs =>
                            let
                              val prot = case objFind (tfs, "@protected") of SOME (J.Bool b) => b | _ => globalProtected
                              val (isRev, idVal) =
                                case objFind (tfs, "@reverse") of
                                  SOME (J.String r) => (true, expandIri (cur, true, false, r))
                                | _ =>
                                    (case objFind (tfs, "@id") of
                                       SOME J.Null => (false, NONE)
                                     | SOME (J.String s) => (false, expandIri (cur, true, false, s))
                                     | _ => (false, expandIri (cur, true, false, k)))
                              val pfxFlag = case objFind (tfs, "@prefix") of SOME (J.Bool b) => b | _ => false
                              val tyMap = case objFind (tfs, "@type") of SOME (J.String s) => expandIri (cur, true, false, s) | _ => NONE
                              val langMap =
                                case objFind (tfs, "@language") of
                                  SOME J.Null => SOME NONE
                                | SOME (J.String l) => SOME (SOME l)
                                | _ => NONE
                              val dirMap =
                                case objFind (tfs, "@direction") of
                                  SOME J.Null => SOME NONE
                                | SOME (J.String d) => SOME (T.parseDirection d)
                                | _ => NONE
                              val cont =
                                case objFind (tfs, "@container") of
                                  SOME (J.String c) => [c]
                                | SOME (J.Array cs) => List.mapPartial (fn J.String s => SOME s | _ => NONE) cs
                                | _ => []
                              val nestOpt = case objFind (tfs, "@nest") of SOME (J.String s) => SOME s | _ => NONE
                              val lctx = objFind (tfs, "@context")
                            in
                              SOME {iri = idVal, prefix = pfxFlag, protected = prot, reverse = isRev,
                                    typeMapping = tyMap, langMapping = langMap, dirMapping = dirMap,
                                    container = cont, nest = nestOpt, localCtx = lctx}
                            end
                        | _ => fail "RDF-JLD-TDEF" ("invalid term definition for: " ^ k)
                    in
                      case tdOpt of
                        NONE => cur
                      | SOME td => {base = #base cur, vocab = #vocab cur, defaultLang = #defaultLang cur, defaultDir = #defaultDir cur, terms = StrMap.insert (#terms cur, k, td)}
                    end

                (* Two passes so forward prefix references in the same @context resolve *)
                val ctx1 = List.foldl (fn ((k, v), c) =>
                  case v of J.String _ => defineTerm (k, v, c) | _ => c) baseCtx fields
                val ctx2 = List.foldl (fn ((k, v), c) =>
                  case v of J.String _ => c | _ => defineTerm (k, v, c)) ctx1 fields
              in ctx2 end
          | _ => fail "RDF-JLD-CTX" "@context entry must be object, string, array, or null"
      in List.foldl applyOne ctx0 items end

  (* ---- JSON-LD 1.1 Expansion Algorithm ---- *)

  fun expandValue (ctx : active_ctx, propOpt : string option, v : J.value) : J.value =
    let
      val tdOpt = Option.mapPartial (fn p => StrMap.find (#terms ctx, p)) propOpt
      val tyMap = Option.mapPartial #typeMapping tdOpt
    in
      case tyMap of
        SOME "@id" =>
          (case v of J.String s => J.Object [("@id", J.String (Option.getOpt (expandIri (ctx, false, true, s), s)))] | _ => J.Object [("@value", v)])
      | SOME "@vocab" =>
          (case v of J.String s => J.Object [("@id", J.String (Option.getOpt (expandIri (ctx, true, true, s), s)))] | _ => J.Object [("@value", v)])
      | SOME "@json" =>
          J.Object [("@value", v), ("@type", J.String "@json")]
      | SOME dt =>
          (case v of
             J.String s => J.Object [("@value", J.String s), ("@type", J.String dt)]
           | _ => J.Object [("@value", v), ("@type", J.String dt)])
      | NONE =>
          (case v of
             J.String s =>
               let
                 val langOpt =
                   case Option.mapPartial #langMapping tdOpt of
                     SOME l => l
                   | NONE => #defaultLang ctx
                 val dirOpt =
                   case Option.mapPartial #dirMapping tdOpt of
                     SOME d => d
                   | NONE => #defaultDir ctx
                 val fs =
                   [("@value", J.String s)]
                   @ (case langOpt of SOME l => [("@language", J.String l)] | NONE => [])
                   @ (case dirOpt of SOME d => [("@direction", J.String (T.directionToString d))] | NONE => [])
               in J.Object fs end
           | _ => J.Object [("@value", v)])
    end

  fun expandNode (opts : options, depth : int, ctx0 : active_ctx, activeProp : string option, elem : J.value) : J.value list =
    if depth > #maxNestingDepth (#limits opts) then
      RdfError.fail (RdfError.LimitExceeded, "RDF-JLD-DEPTH", "JSON-LD nesting depth exceeded")
    else
      case elem of
        J.Null => []
      | J.Bool _ => (case activeProp of NONE => [] | SOME _ => [expandValue (ctx0, activeProp, elem)])
      | J.Number _ => (case activeProp of NONE => [] | SOME _ => [expandValue (ctx0, activeProp, elem)])
      | J.String _ => (case activeProp of NONE => [] | SOME _ => [expandValue (ctx0, activeProp, elem)])
      | J.Array xs =>
          let
            val tdOpt = Option.mapPartial (fn p => StrMap.find (#terms ctx0, p)) activeProp
            val isList = case tdOpt of SOME td => List.exists (fn c => c = "@list") (#container td) | NONE => false
            val expItems = List.concat (List.map (fn x => expandNode (opts, depth + 1, ctx0, activeProp, x)) xs)
          in
            if isList then [J.Object [("@list", J.Array expItems)]]
            else expItems
          end
      | J.Object fields =>
          let
            val ctx =
              case objFind (fields, "@context") of
                SOME lc => processContext (opts, depth + 1, ctx0, lc, [])
              | NONE => ctx0
            val propTdOpt = Option.mapPartial (fn p => StrMap.find (#terms ctx, p)) activeProp
            val ctxScoped =
              case Option.mapPartial #localCtx propTdOpt of
                SOME lc => processContext (opts, depth + 1, ctx, lc, [])
              | NONE => ctx

            val resultRef = ref ([] : (string * J.value) list)
            val revRef = ref ([] : (string * J.value list) list)

            fun addProp (k : string, vs : J.value list) =
              let
                fun upd [] = [(k, J.Array vs)]
                  | upd ((ek, J.Array old) :: rest) = if ek = k then (ek, J.Array (old @ vs)) :: rest else (ek, J.Array old) :: upd rest
                  | upd (kv :: rest) = kv :: upd rest
              in resultRef := upd (!resultRef) end

            fun addRev (k : string, vs : J.value list) =
              let
                fun upd [] = [(k, vs)]
                  | upd ((ek, old) :: rest) = if ek = k then (ek, old @ vs) :: rest else (ek, old) :: upd rest
              in revRef := upd (!revRef) end

            fun setSingle (k : string, v : J.value) =
              resultRef := (k, v) :: List.filter (fn (ek, _) => ek <> k) (!resultRef)

            val isValObj = Option.isSome (objFind (fields, "@value"))
            fun handleField (k, v) =
              if k = "@context" then ()
              else if k = "@id" then
                (case v of
                   J.String s => setSingle ("@id", J.String (Option.getOpt (expandIri (ctxScoped, false, true, s), s)))
                 | _ => fail "RDF-JLD-ID" "@id value must be a string")
              else if k = "@type" then
                if isValObj then
                  (case v of
                     J.String s => setSingle ("@type", J.String (if s = "@json" then "@json" else Option.getOpt (expandIri (ctxScoped, true, true, s), s)))
                   | _ => ())
                else
                  let
                    val rawTys = case v of J.String s => [s] | J.Array xs => List.mapPartial (fn J.String s => SOME s | _ => NONE) xs | _ => []
                    val expTys = List.map (fn s => J.String (Option.getOpt (expandIri (ctxScoped, true, true, s), s))) rawTys
                  in setSingle ("@type", J.Array expTys) end
              else if k = "@value" orelse k = "@language" orelse k = "@direction" orelse k = "@index"
                      orelse k = "@explicit" orelse k = "@embed" orelse k = "@omitDefault"
                      orelse k = "@requireAll" orelse k = "@default" then setSingle (k, v)
              else if k = "@list" then
                let val items = expandNode (opts, depth + 1, ctxScoped, activeProp, v)
                in setSingle ("@list", J.Array items) end
              else if k = "@set" then
                let val items = expandNode (opts, depth + 1, ctxScoped, activeProp, v)
                in setSingle ("@set", J.Array items) end
              else if k = "@graph" then
                let val items = expandNode (opts, depth + 1, ctxScoped, NONE, v)
                in setSingle ("@graph", J.Array items) end
              else if k = "@included" then
                let val items = expandNode (opts, depth + 1, ctxScoped, NONE, v)
                in addProp ("@included", items) end
              else if k = "@reverse" then
                (case v of
                   J.Object rfs =>
                     List.app (fn (rk, rv) =>
                       case expandIri (ctxScoped, true, false, rk) of
                         SOME expP => addRev (expP, expandNode (opts, depth + 1, ctxScoped, SOME rk, rv))
                       | NONE => ()) rfs
                 | _ => fail "RDF-JLD-REV" "@reverse must be an object")
              else if k = "@nest" then
                (case v of
                   J.Object nfs => List.app handleField nfs
                 | J.Array nvs => List.app (fn J.Object nfs => List.app handleField nfs | _ => ()) nvs
                 | _ => ())
              else
                let
                  val tdOpt = StrMap.find (#terms ctxScoped, k)
                  val expP = expandIri (ctxScoped, true, false, k)
                  val cont = case tdOpt of SOME td => #container td | NONE => []
                  val isRev = case tdOpt of SOME td => #reverse td | NONE => false
                  val isJsonType = case tdOpt of SOME td => #typeMapping td = SOME "@json" | NONE => false
                in
                  case expP of
                    NONE => ()
                  | SOME "@nest" =>
                      (case v of J.Object nfs => List.app handleField nfs | _ => ())
                  | SOME pIri =>
                      let
                        val expVals =
                          if isJsonType then [J.Object [("@value", v), ("@type", J.String "@json")]]
                          else if List.exists (fn c => c = "@language") cont then
                            (case v of
                               J.Object lmap =>
                                 List.concat (List.map (fn (lg, lv) =>
                                   let val ss = case lv of J.String s => [s] | J.Array xs => List.mapPartial (fn J.String s => SOME s | _ => NONE) xs | _ => []
                                   in List.map (fn s => J.Object (("@value", J.String s) :: (if lg = "@none" then [] else [("@language", J.String lg)]))) ss end) lmap)
                             | _ => expandNode (opts, depth + 1, ctxScoped, SOME k, v))
                          else if List.exists (fn c => c = "@index") cont then
                            (case v of
                               J.Object imap =>
                                 List.concat (List.map (fn (_, iv) => expandNode (opts, depth + 1, ctxScoped, SOME k, iv)) imap)
                             | _ => expandNode (opts, depth + 1, ctxScoped, SOME k, v))
                          else if List.exists (fn c => c = "@id") cont then
                            (case v of
                               J.Object idmap =>
                                 List.concat (List.map (fn (idK, iv) =>
                                   let val expId = Option.getOpt (expandIri (ctxScoped, false, true, idK), idK)
                                       val inner = expandNode (opts, depth + 1, ctxScoped, SOME k, iv)
                                   in List.map (fn J.Object fs => J.Object (("@id", J.String expId) :: fs) | other => other) inner end) idmap)
                             | _ => expandNode (opts, depth + 1, ctxScoped, SOME k, v))
                          else if List.exists (fn c => c = "@list") cont then
                            (case v of
                               J.Array xs =>
                                 let val items = List.concat (List.map (fn x => expandNode (opts, depth + 1, ctxScoped, SOME k, x)) xs)
                                 in [J.Object [("@list", J.Array items)]] end
                             | _ => [J.Object [("@list", J.Array (expandNode (opts, depth + 1, ctxScoped, SOME k, v)))]])
                          else expandNode (opts, depth + 1, ctxScoped, SOME k, v)
                      in
                        if isRev then addRev (pIri, expVals) else addProp (pIri, expVals)
                      end
                end

            val () = List.app handleField fields
            val () =
              if not (null (!revRef)) then
                setSingle ("@reverse", J.Object (List.map (fn (k, vs) => (k, J.Array vs)) (!revRef)))
              else ()
            val outFields = List.rev (!resultRef)
          in
            case objFind (outFields, "@set") of
              SOME (J.Array xs) => xs
            | _ =>
                if null outFields then []
                else [J.Object outFields]
          end

  fun expand (opts : options) (doc : J.value) : J.value =
    let
      val baseCtx = {base = #baseIri opts, vocab = NONE, defaultLang = NONE, defaultDir = NONE, terms = StrMap.empty}
      val ctx0 =
        case #expandContext opts of
          SOME ec => processContext (opts, 0, baseCtx, ec, [])
        | NONE => baseCtx
      val expanded = expandNode (opts, 0, ctx0, NONE, doc)
    in J.Array expanded end

  (* ---- JSON-LD 1.1 Compaction Algorithm ---- *)

  fun compactIri (ctx : active_ctx, vocab : bool, iri : string) : string =
    let
      (* Exact term match first *)
      val exact =
        StrMap.foldli (fn (k, td, acc) =>
          case acc of
            SOME _ => acc
          | NONE => if #iri td = SOME iri andalso not (#reverse td) then SOME k else NONE) NONE (#terms ctx)
    in
      case exact of
        SOME t => t
      | NONE =>
          if vocab andalso Option.isSome (#vocab ctx) andalso String.isPrefix (Option.valOf (#vocab ctx)) iri then
            String.extract (iri, String.size (Option.valOf (#vocab ctx)), NONE)
          else
            let
              val pfxMatch =
                StrMap.foldli (fn (k, td, acc) =>
                  case (#iri td, #prefix td) of
                    (SOME ns, true) =>
                      if String.isPrefix ns iri andalso String.size iri > String.size ns then
                        (case acc of
                           NONE => SOME (k, ns)
                         | SOME (_, bns) => if String.size ns > String.size bns then SOME (k, ns) else acc)
                      else acc
                  | _ => acc) NONE (#terms ctx)
            in
              case pfxMatch of
                SOME (p, ns) => p ^ ":" ^ String.extract (iri, String.size ns, NONE)
              | NONE => iri
            end
    end

  fun compactValue (ctx : active_ctx, elem : J.value) : J.value =
    case elem of
      J.Array [single] => compactValue (ctx, single)
    | J.Array xs => J.Array (List.map (fn x => compactValue (ctx, x)) xs)
    | J.Object fs =>
        (case objFind (fs, "@value") of
           SOME v =>
             if length fs = 1 then v
             else if length fs = 2 andalso Option.isSome (objFind (fs, "@language")) then
               (case (objFind (fs, "@language"), #defaultLang ctx) of
                  (SOME (J.String l), SOME dl) => if Bcp47.toLower l = Bcp47.toLower dl then v else J.Object fs
                | _ => J.Object fs)
             else
               J.Object (List.map (fn (k, fv) =>
                 if k = "@type" then
                   (case fv of J.String dt => (k, J.String (compactIri (ctx, true, dt))) | _ => (k, fv))
                 else (k, fv)) fs)
         | NONE =>
             (case objFind (fs, "@list") of
                SOME (J.Array xs) => J.Object [("@list", J.Array (List.map (fn x => compactValue (ctx, x)) xs))]
              | _ =>
                  let
                    val newFs = List.map (fn (k, fv) =>
                      if k = "@id" then
                        (case fv of J.String u => ("@id", J.String (compactIri (ctx, false, u))) | _ => (k, fv))
                      else if k = "@type" then
                        let
                          val tys = case fv of J.Array xs => List.map (fn J.String s => J.String (compactIri (ctx, true, s)) | x => x) xs
                                             | J.String s => [J.String (compactIri (ctx, true, s))]
                                             | x => [x]
                        in ("@type", case tys of [one] => one | many => J.Array many) end
                      else if isKeyword k then (k, compactValue (ctx, fv))
                      else (compactIri (ctx, true, k), compactValue (ctx, fv))) fs
                  in J.Object newFs end))
    | scalar => scalar

  fun compact (opts : options) {document : J.value, context : J.value} : J.value =
    let
      val exp = expand opts document
      val ctx = processContext (opts, 0, {base = #baseIri opts, vocab = NONE, defaultLang = NONE, defaultDir = NONE, terms = StrMap.empty}, context, [])
      val innerCtx = case context of J.Object fs => Option.getOpt (objFind (fs, "@context"), context) | other => other
      val comp =
        case exp of
          J.Array [] => J.Object []
        | J.Array [single] => compactValue (ctx, single)
        | J.Array many => J.Object [("@graph", J.Array (List.map (fn x => compactValue (ctx, x)) many))]
        | other => compactValue (ctx, other)
    in
      case comp of
        J.Object fs => J.Object (("@context", innerCtx) :: fs)
      | other => J.Object [("@context", innerCtx), ("@graph", other)]
    end

  (* ---- Expanded JSON-LD -> RDF Dataset (toRdf) ---- *)

  fun toRdf (opts : options) (doc : J.value) : G.dataset =
    let
      val expanded = expand opts doc
      val bCtr = ref 0
      val qCount = ref 0
      val maxT = #maxTriples (#limits opts)
      val quadsRev = ref ([] : T.quad list)

      fun freshBlank () = let val k = !bCtr in bCtr := k + 1; T.Blank ("b" ^ Int.toString k) end

      fun emit q =
        let val c = !qCount + 1
        in
          qCount := c;
          if c > maxT then RdfError.fail (RdfError.LimitExceeded, "RDF-JLD-MAXT", "JSON-LD triple limit exceeded")
          else if T.isWellFormedQuad {profile = T.Rdf1_2, generalized = #produceGeneralizedRdf opts} q then
            quadsRev := q :: !quadsRev
          else ()
        end

      fun termOfId (s : string) : T.term =
        if String.isPrefix "_:" s then T.Blank (String.extract (s, 2, NONE))
        else T.Iri s

      fun valueObjToTerm (fs : (string * J.value) list, curG : T.graph_name) : T.term option =
        case objFind (fs, "@value") of
          NONE => NONE
        | SOME v =>
            let
              val tyOpt = case objFind (fs, "@type") of SOME (J.String s) => SOME s | _ => NONE
              val langOpt = case objFind (fs, "@language") of SOME (J.String l) => SOME l | _ => NONE
              val dirOpt = case objFind (fs, "@direction") of SOME (J.String d) => T.parseDirection d | _ => NONE
            in
              if tyOpt = SOME "@json" then SOME (T.jsonLit v)
              else
                case (langOpt, dirOpt) of
                  (SOME lg, SOME d) =>
                    let val lex = case v of J.String s => s | _ => J.encode v
                    in
                      if #rdfDirection opts = SOME "i18n-datatype" then
                        SOME (T.Literal {lex = lex, datatypeIri = RdfVocab.nsI18n ^ Bcp47.toLower lg ^ "_" ^ T.directionToString d, lang = NONE, dir = NONE})
                      else if #rdfDirection opts = SOME "compound-literal" then
                        let val bn = freshBlank ()
                        in
                          emit {s = bn, p = T.Iri RdfVocab.rdfValue, obj = T.stringLit lex, g = curG};
                          emit {s = bn, p = T.Iri RdfVocab.rdfLanguage, obj = T.stringLit (Bcp47.toLower lg), g = curG};
                          emit {s = bn, p = T.Iri RdfVocab.rdfDirection, obj = T.stringLit (T.directionToString d), g = curG};
                          SOME bn
                        end
                      else SOME (T.dirLangLit (lex, lg, d))
                    end
                | (SOME lg, NONE) =>
                    let val lex = case v of J.String s => s | _ => J.encode v
                    in SOME (T.langLit (lex, lg)) end
                | _ =>
                    (case v of
                       J.Bool b => SOME (T.Literal {lex = if b then "true" else "false", datatypeIri = Option.getOpt (tyOpt, RdfVocab.xsdBoolean), lang = NONE, dir = NONE})
                     | J.Number numS =>
                         let
                           val isFloat = CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") numS
                           val dt = Option.getOpt (tyOpt, if isFloat then RdfVocab.xsdDouble else RdfVocab.xsdInteger)
                         in SOME (T.Literal {lex = numS, datatypeIri = dt, lang = NONE, dir = NONE}) end
                     | J.String s =>
                         SOME (T.Literal {lex = s, datatypeIri = Option.getOpt (tyOpt, RdfVocab.xsdString), lang = NONE, dir = NONE})
                     | _ => NONE)
            end

      fun emitExpandedNode (curG : T.graph_name, nodeVal : J.value) : T.term option =
        case nodeVal of
          J.Object fs =>
            (case objFind (fs, "@value") of
               SOME _ => valueObjToTerm (fs, curG)
             | NONE =>
                 (case objFind (fs, "@list") of
                    SOME (J.Array items) =>
                      let
                        val terms = List.mapPartial (fn it => emitExpandedNode (curG, it)) items
                        val (head, lts) = G.buildList {freshBlank = fn () => case freshBlank () of T.Blank id => id | _ => "l"} terms
                        val () = List.app (fn {s, p, obj} => emit {s = s, p = p, obj = obj, g = curG}) lts
                      in SOME head end
                  | _ =>
                      let
                        val subj =
                          case objFind (fs, "@id") of
                            SOME (J.String s) => termOfId s
                          | _ => freshBlank ()
                        val () =
                          case objFind (fs, "@graph") of
                            SOME (J.Array gNodes) =>
                              let val subG = case objFind (fs, "@id") of SOME _ => T.NamedGraph subj | NONE => T.DefaultGraph
                              in List.app (fn gn => ignore (emitExpandedNode (subG, gn))) gNodes end
                          | _ => ()
                        val () =
                          case objFind (fs, "@included") of
                            SOME (J.Array incNodes) => List.app (fn n => ignore (emitExpandedNode (curG, n))) incNodes
                          | _ => ()
                        val () =
                          case objFind (fs, "@type") of
                            SOME (J.Array tys) =>
                              List.app (fn J.String ty => emit {s = subj, p = T.Iri RdfVocab.rdfType, obj = termOfId ty, g = curG} | _ => ()) tys
                          | _ => ()
                        val () =
                          case objFind (fs, "@reverse") of
                            SOME (J.Object rfs) =>
                              List.app (fn (pIri, rVal) =>
                                let val vs = case rVal of J.Array xs => xs | x => [x]
                                in List.app (fn rv =>
                                  case emitExpandedNode (curG, rv) of
                                    SOME rSubj => emit {s = rSubj, p = termOfId pIri, obj = subj, g = curG}
                                  | NONE => ()) vs end) rfs
                          | _ => ()
                        val () =
                          List.app (fn (k, v) =>
                            if isKeyword k then ()
                            else
                              let val vs = case v of J.Array xs => xs | x => [x]
                              in List.app (fn vv =>
                                case emitExpandedNode (curG, vv) of
                                  SOME obj => emit {s = subj, p = termOfId k, obj = obj, g = curG}
                                | NONE => ()) vs end) fs
                      in SOME subj end))
        | _ => NONE

      val () =
        case expanded of
          J.Array nodes => List.app (fn n => ignore (emitExpandedNode (T.DefaultGraph, n))) nodes
        | other => ignore (emitExpandedNode (T.DefaultGraph, other))
    in G.fromQuads (List.rev (!quadsRev)) end

  (* ---- RDF Dataset -> Expanded JSON-LD 1.1 (fromRdf) ---- *)

  fun fromRdf (opts : options) (ds : G.dataset) : J.value =
    let
      fun idOf (t : T.term) : string =
        case t of T.Iri u => u | T.Blank id => "_:" ^ id | _ => ""

      fun termToJsonVal (g : G.graph, t : T.term) : J.value =
        case t of
          T.Iri u => J.Object [("@id", J.String u)]
        | T.Blank id =>
            (case G.readList (g, t) of
               SOME items => J.Object [("@list", J.Array (List.map (fn it => termToJsonVal (g, it)) items))]
             | NONE => J.Object [("@id", J.String ("_:" ^ id))])
        | T.Literal {lex, datatypeIri, lang, dir} =>
            if datatypeIri = RdfVocab.rdfJson then
              (J.Object [("@value", J.decode lex), ("@type", J.String "@json")]
               handle _ => J.Object [("@value", J.String lex), ("@type", J.String datatypeIri)])
            else if Option.isSome lang then
              J.Object (
                [("@value", J.String lex), ("@language", J.String (Option.valOf lang))]
                @ (case dir of SOME d => [("@direction", J.String (T.directionToString d))] | NONE => [])
              )
            else if #useNativeTypes opts andalso datatypeIri = RdfVocab.xsdBoolean andalso (lex = "true" orelse lex = "false") then
              J.Object [("@value", J.Bool (lex = "true"))]
            else if #useNativeTypes opts andalso (datatypeIri = RdfVocab.xsdInteger orelse datatypeIri = RdfVocab.xsdDouble) then
              J.Object [("@value", J.Number lex)]
            else if datatypeIri = RdfVocab.xsdString then
              J.Object [("@value", J.String lex)]
            else J.Object [("@value", J.String lex), ("@type", J.String datatypeIri)]
        | T.TripleTerm _ => J.Object [("@value", J.String (RdfCanon.formatCanonicalTerm t))]

      fun graphToNodes (g : G.graph) : J.value list =
        let
          (* Identify internal blank list nodes so we don't emit them as standalone subjects *)
          val listBnodes =
            List.foldl (fn ({s, p, ...}, acc) =>
              if T.sameTerm (p, T.Iri RdfVocab.rdfFirst) orelse T.sameTerm (p, T.Iri RdfVocab.rdfRest) then
                case s of T.Blank id => id :: acc | _ => acc
              else acc) [] (G.triples g)
          fun isListBnode (T.Blank id) = List.exists (fn b => b = id) listBnodes
            | isListBnode _ = false
        in
          List.mapPartial (fn s =>
            if isListBnode s then NONE
            else
              let
                val ts = G.match g {s = SOME s, p = NONE, obj = NONE}
                val (typeTs, otherTs) =
                  if #useRdfType opts then ([], ts)
                  else List.partition (fn {p, obj, ...} => T.sameTerm (p, T.Iri RdfVocab.rdfType) andalso (T.isIri obj orelse T.isBlank obj)) ts
                val typeField =
                  if null typeTs then []
                  else [("@type", J.Array (List.map (fn {obj, ...} => J.String (idOf obj)) typeTs))]
                fun groupP [] = []
                  | groupP (x :: xs) =
                      let val (same, rest) = List.partition (fn y => T.sameTerm (#p y, #p x)) xs
                      in (idOf (#p x), J.Array (List.map (fn y => termToJsonVal (g, #obj y)) (x :: same))) :: groupP rest end
              in SOME (J.Object (("@id", J.String (idOf s)) :: typeField @ groupP otherTs)) end) (G.subjects g)
        end

      val defNodes = graphToNodes (G.defaultGraph ds)
      val namedNodes =
        List.map (fn nm =>
          let val gr = Option.valOf (G.namedGraph (ds, nm))
          in J.Object [("@id", J.String (idOf nm)), ("@graph", J.Array (graphToNodes gr))] end) (G.namedGraphNames ds)
    in J.Array (defNodes @ namedNodes) end

  (* ---- Flattening & Framing 1.1 ---- *)

  fun flatten (opts : options) {document : J.value, context : J.value option} : J.value =
    let
      val ds = toRdf opts document
      val flat = fromRdf opts ds
    in
      case context of
        NONE => flat
      | SOME ctx => compact opts {document = flat, context = ctx}
    end

  fun frame (opts : options) {document : J.value, frame : J.value} : J.value =
    let
      val frameCtx = case frame of J.Object fs => Option.getOpt (objFind (fs, "@context"), J.Object []) | _ => J.Object []
      val expDoc = expand opts document
      val expFrame = expand opts frame
      val frameObj =
        case expFrame of
          J.Array (J.Object fs :: _) => fs
        | J.Object fs => fs
        | _ => []
      val wantTypes =
        case objFind (frameObj, "@type") of
          SOME (J.Array xs) => List.mapPartial (fn J.String s => SOME s | _ => NONE) xs
        | _ => []
      val wantId = case objFind (frameObj, "@id") of SOME (J.String s) => SOME s | _ => NONE
      val explicit = case objFind (frameObj, "@explicit") of SOME (J.Bool b) => b | _ => false
      val frameProps = List.mapPartial (fn (k, _) => if isKeyword k then NONE else SOME k) frameObj

      val nodes = case expDoc of J.Array xs => xs | x => [x]
      fun matchesNode (J.Object nfs) =
            let
              val idOk = case wantId of NONE => true | SOME w => objFind (nfs, "@id") = SOME (J.String w)
              val nodeTys = case objFind (nfs, "@type") of SOME (J.Array xs) => List.mapPartial (fn J.String s => SOME s | _ => NONE) xs | _ => []
              val tyOk = null wantTypes orelse List.exists (fn wt => List.exists (fn nt => nt = wt) nodeTys) wantTypes
            in idOk andalso tyOk end
        | matchesNode _ = false

      fun projectNode (J.Object nfs) =
            if not explicit then J.Object nfs
            else J.Object (List.filter (fn (k, _) => k = "@id" orelse k = "@type" orelse List.exists (fn p => p = k) frameProps) nfs)
        | projectNode other = other

      val matched = List.map projectNode (List.filter matchesNode nodes)
      val framedExp = J.Array matched
    in
      case frameCtx of
        J.Object [] => framedExp
      | _ => compact opts {document = framedExp, context = frameCtx}
    end

  fun parseDataset opts s =
    let val j = J.decode s handle J.Syntax (_, m) => fail "RDF-JLD-JSON" ("JSON parse error: " ^ m)
    in toRdf opts j end

  fun toString opts ds = J.encode (fromRdf opts ds)
end
