(* W3C SPARQL 1.1 and SPARQL 1.2 Query Language, Update Language, and
   JSON / XML / CSV / TSV Query Results Formats (docs/plans/lib/rdf.md, M10).

   Implements: RDF_SPARQL *)
structure RdfSparql :> RDF_SPARQL =
struct
  structure T = RdfTerm
  structure G = RdfGraph
  structure V = RdfVocab
  structure J = Json

  structure TermKey =
  struct
    type ord_key = T.term
    val compare = T.compareTerm
  end

  structure TermSet = OrdSetFn (TermKey)

  structure TermPairKey =
  struct
    type ord_key = T.term * T.term
    fun compare ((a1, b1), (a2, b2)) =
      case T.compareTerm (a1, a2) of
        EQUAL => T.compareTerm (b1, b2)
      | ord => ord
  end

  structure TermPairSet = OrdSetFn (TermPairKey)

  structure TermOptListKey =
  struct
    type ord_key = T.term option list
    fun cmpOpt (NONE, NONE) = EQUAL
      | cmpOpt (NONE, SOME _) = LESS
      | cmpOpt (SOME _, NONE) = GREATER
      | cmpOpt (SOME a, SOME b) = T.compareTerm (a, b)
    fun compare ([], []) = EQUAL
      | compare ([], _ :: _) = LESS
      | compare (_ :: _, []) = GREATER
      | compare (x :: xs, y :: ys) =
          case cmpOpt (x, y) of
            EQUAL => compare (xs, ys)
          | ord => ord
  end

  structure TermOptListMap = OrdMapFn (TermOptListKey)
  structure TermOptListSet = OrdSetFn (TermOptListKey)

  type binding = (string * T.term) list

  datatype query_result =
      SelectResult of {vars : string list, rows : binding list}
    | AskResult of bool
    | GraphResult of G.graph

  type service_executor = {endpoint : string, query : string} -> binding list

  type eval_options = {
    baseIri : string option,
    nowUtc : string option,
    serviceExecutor : service_executor option,
    limits : RdfLimits.limits
  }

  val defaultOptions : eval_options = {
    baseIri = NONE,
    nowUtc = NONE,
    serviceExecutor = NONE,
    limits = RdfLimits.defaults
  }

  (* ---- Internal AST ---- *)

  datatype pat_term =
      PVar of string
    | PTerm of T.term
    | PBlank of string
    | PTriple of pat_term * pat_term * pat_term

  datatype prop_path =
      PathPred of T.term
    | PathVar of string
    | PathInv of prop_path
    | PathSeq of prop_path * prop_path
    | PathAlt of prop_path * prop_path
    | PathZeroOrMore of prop_path
    | PathOneOrMore of prop_path
    | PathZeroOrOne of prop_path
    | PathNegSet of (bool * T.term) list (* (isInv, iri) *)

  type triple_pat = {s : pat_term, p : prop_path, obj : pat_term}

  datatype expr =
      EVar of string
    | ETerm of T.term
    | EBin of string * expr * expr
    | EUn of string * expr
    | EIn of bool * expr * expr list
    | ECall of string * expr list
    | EAgg of {name : string, distinct : bool, arg : expr option, sep : string option}
    | EExists of bool * pattern

  and pattern =
      PBgp of triple_pat list
    | PJoin of pattern * pattern
    | PLeftJoin of pattern * pattern
    | PUnion of pattern * pattern
    | PMinus of pattern * pattern
    | PFilter of expr
    | PBind of expr * string
    | PGraph of pat_term * pattern
    | PValues of string list * (T.term option list) list
    | PSubSelect of select_body
    | PService of {silent : bool, endpoint : pat_term, rawQuery : string}

  and select_item =
      SelVar of string
    | SelAs of expr * string

  withtype select_body = {
    distinct : bool,
    reduced : bool,
    star : bool,
    items : select_item list,
    wherePat : pattern,
    groupBy : expr list,
    having : expr option,
    orderBy : (bool * expr) list, (* true = DESC *)
    limit : int option,
    offset : int option
  }

  datatype query_form =
      QSelect of select_body
    | QAsk of pattern
    | QConstruct of {template : triple_pat list, body : select_body}
    | QDescribe of {targets : pat_term list, whereOpt : pattern option}

  type query = {
    base : string option,
    prefixes : (string * string) list,
    fromGraphs : string list,
    fromNamed : string list,
    form : query_form
  }

  datatype graph_ref =
      GrDefault
    | GrNamed
    | GrAll
    | GrIri of string

  datatype update_op =
      UInsertData of T.quad list
    | UDeleteData of T.quad list
    | UModify of {
        withGraph : string option,
        deleteQuads : (pat_term * pat_term * pat_term * pat_term option) list,
        insertQuads : (pat_term * pat_term * pat_term * pat_term option) list,
        wherePat : pattern
      }
    | UClear of {silent : bool, target : graph_ref}
    | UDrop of {silent : bool, target : graph_ref}
    | UCreate of {silent : bool, graphIri : string}
    | UCopy of {silent : bool, src : graph_ref, dst : graph_ref}
    | UMove of {silent : bool, src : graph_ref, dst : graph_ref}
    | UAdd of {silent : bool, src : graph_ref, dst : graph_ref}

  type update = {
    base : string option,
    prefixes : (string * string) list,
    ops : update_op list
  }

  (* ---- Lexer & Recursive-Descent Parser ---- *)

  type pstate = {
    src : string,
    len : int,
    pos : int ref,
    line : int ref,
    col : int ref,
    depth : int ref,
    base : string option ref,
    prefixes : (string * string) list ref,
    bCtr : int ref,
    limits : RdfLimits.limits
  }

  fun failS (st : pstate, code, msg) =
    RdfError.failAt (
      RdfError.SparqlError,
      code,
      SOME {byteOffset = IntInf.fromInt (!(#pos st)), bitOffset = 0, line = !(#line st), column = !(#col st)},
      msg
    )

  fun withDepth (st : pstate) (f : unit -> 'a) : 'a =
    let
      val d = !(#depth st) + 1
    in
      if d > #maxNestingDepth (#limits st) then
        RdfError.failAt (
          RdfError.LimitExceeded,
          "RDF-SPARQL-DEPTH",
          SOME {byteOffset = IntInf.fromInt (!(#pos st)), bitOffset = 0, line = !(#line st), column = !(#col st)},
          "SPARQL nesting depth exceeded"
        )
      else
        let
          val () = #depth st := d
          val res = (f ()) handle ex => (#depth st := d - 1; raise ex)
          val () = #depth st := d - 1
        in res end
    end

  fun eof (st : pstate) = !(#pos st) >= #len st
  fun peek (st : pstate) = String.sub (#src st, !(#pos st))
  fun peekAt (st : pstate, d) =
    let val i = !(#pos st) + d in if i < #len st then SOME (String.sub (#src st, i)) else NONE end
  fun startsWith (st : pstate, s : string) =
    let val n = String.size s val p = !(#pos st)
    in p + n <= #len st andalso String.substring (#src st, p, n) = s end

  fun advance (st : pstate) =
    let val i = !(#pos st) val c = String.sub (#src st, i)
    in
      #pos st := i + 1;
      if c = #"\n" then (#line st := !(#line st) + 1; #col st := 1) else #col st := !(#col st) + 1;
      c
    end

  fun advanceN (st, 0) = () | advanceN (st, k) = (ignore (advance st); advanceN (st, k - 1))
  fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun skipWs (st : pstate) =
    if eof st then ()
    else
      let val c = peek st
      in
        if isWs c then (ignore (advance st); skipWs st)
        else if c = #"#" then
          let fun sl () = if eof st then () else if advance st = #"\n" then () else sl ()
          in sl (); skipWs st end
        else ()
      end

  fun isWordBoundary (st : pstate, afterPos : int) =
    if afterPos >= #len st then true
    else
      let val c = String.sub (#src st, afterPos)
      in not (Ascii.isAlphaNum c orelse c = #"_" orelse c = #"-") end

  fun peekKw (st : pstate, kw : string) : bool =
    let val () = skipWs st
        val n = String.size kw
        val p = !(#pos st)
    in
      p + n <= #len st
      andalso Ascii.toLower (String.substring (#src st, p, n)) = Ascii.toLower kw
      andalso isWordBoundary (st, p + n)
    end

  fun eatKw (st : pstate, kw : string) : bool =
    if peekKw (st, kw) then (advanceN (st, String.size kw); true) else false

  fun expectChar (st : pstate, ch : char) =
    (skipWs st;
     if eof st orelse advance st <> ch then
       failS (st, "RDF-SPARQL-TOK", "expected '" ^ String.str ch ^ "'")
     else ())

  fun freshBlank (st : pstate) =
    let val k = !(#bCtr st) in #bCtr st := k + 1; "sp" ^ Int.toString k end

  val hexVal = Ascii.hexVal

  fun readHexU (st : pstate, k : int) =
    let
      fun lp (0, acc) = acc
        | lp (m, acc) =
            if eof st then failS (st, "RDF-SPARQL-ESC", "incomplete unicode escape")
            else case hexVal (advance st) of SOME d => lp (m - 1, acc * 16 + d) | NONE => failS (st, "RDF-SPARQL-ESC", "bad hex")
      val cp = lp (k, 0)
    in
      if cp > 0x10FFFF orelse (cp >= 0xD800 andalso cp <= 0xDFFF) then
        failS (st, "RDF-SPARQL-SURR", "invalid Unicode scalar value in escape")
      else cp
    end

  fun parseIriRef (st : pstate) : string =
    let
      val () = expectChar (st, #"<")
      val maxIri = #maxIriBytes (#limits st)
      fun lp (acc, n) =
        if n > maxIri then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-IRILEN", "IRI exceeds maxIriBytes")
        else if eof st then failS (st, "RDF-SPARQL-IRI", "unterminated IRIREF")
        else
          let val c = advance st val b = Char.ord c
          in
            if c = #">" then String.concat (List.rev acc)
            else if c = #"\\" then
              if eof st then failS (st, "RDF-SPARQL-IRI", "unterminated escape in IRIREF")
              else
                let val ec = advance st
                    val cp = if ec = #"u" then readHexU (st, 4) else if ec = #"U" then readHexU (st, 8) else failS (st, "RDF-SPARQL-IRI", "bad escape")
                    val enc = Utf8.encode cp
                in
                  if cp <= 0x20 orelse (cp >= 0x7F andalso cp <= 0x9F)
                     orelse cp = 0x3C orelse cp = 0x3E orelse cp = 0x22
                     orelse cp = 0x7B orelse cp = 0x7D orelse cp = 0x7C orelse cp = 0x5E
                     orelse cp = 0x60 orelse cp = 0x5C then
                    failS (st, "RDF-SPARQL-IRICHAR", "disallowed escaped character in IRIREF")
                  else lp (enc :: acc, n + String.size enc)
                end
            else if b <= 0x20 orelse b = 0x7F orelse c = #"<" orelse c = #"\"" orelse c = #"{" orelse c = #"}"
                    orelse c = #"|" orelse c = #"^" orelse c = #"`" then
              failS (st, "RDF-SPARQL-IRICHAR", "disallowed character in IRIREF")
            else lp (String.str c :: acc, n + 1)
          end
      val raw = lp ([], 0)
    in
      if T.isValidIri raw then raw
      else case !(#base st) of
        SOME b => (T.resolveIri {base = b, refIri = raw} handle RdfError.Error e => failS (st, #code e, #message e))
      | NONE => failS (st, "RDF-SPARQL-RELIRI", "relative or invalid IRI <" ^ raw ^ "> without BASE")
    end

  fun parseIdent (st : pstate) : string =
    let
      val start = !(#pos st)
      fun lp () =
        if not (eof st) andalso (Ascii.isAlphaNum (peek st) orelse peek st = #"_" orelse peek st = #"-" orelse peek st = #".") then
          (ignore (advance st); lp ())
        else ()
      val () = lp ()
      val raw = String.substring (#src st, start, !(#pos st) - start)
    in
      if String.size raw > 0 andalso String.sub (raw, String.size raw - 1) = #"." then
        (#pos st := !(#pos st) - 1; #col st := !(#col st) - 1; String.substring (raw, 0, String.size raw - 1))
      else raw
    end

  fun isPnLocalEsc c =
    c = #"_" orelse c = #"~" orelse c = #"." orelse c = #"-" orelse c = #"!"
    orelse c = #"$" orelse c = #"&" orelse c = #"'" orelse c = #"(" orelse c = #")"
    orelse c = #"*" orelse c = #"+" orelse c = #"," orelse c = #";" orelse c = #"="
    orelse c = #"/" orelse c = #"?" orelse c = #"#" orelse c = #"@" orelse c = #"%"

  fun parsePrefixedIri (st : pstate) : string =
    let
      val () = skipWs st
    in
      if not (eof st) andalso peek st = #"<" then parseIriRef st
      else
        let
          val pfx = parseIdent st
          val () = if eof st orelse advance st <> #":" then failS (st, "RDF-SPARQL-PFX", "expected ':' in prefixed name") else ()
          val maxIri = #maxIriBytes (#limits st)
          fun scanLoc (acc, n) =
            if n > maxIri then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-IRILEN", "prefixed IRI exceeds maxIriBytes")
            else if eof st then String.concat (List.rev acc)
            else
              let val c = peek st
              in
                if Ascii.isAlphaNum c orelse c = #"_" orelse c = #"-" orelse c = #":" then
                  (ignore (advance st); scanLoc (String.str c :: acc, n + 1))
                else if c = #"%" then
                  (case (peekAt (st, 1), peekAt (st, 2)) of
                     (SOME h1, SOME h2) =>
                       if Option.isSome (hexVal h1) andalso Option.isSome (hexVal h2) then
                         let val chunk = String.substring (#src st, !(#pos st), 3)
                         in advanceN (st, 3); scanLoc (chunk :: acc, n + 3) end
                       else failS (st, "RDF-SPARQL-PCT", "invalid percent-escape in prefixed name")
                   | _ => failS (st, "RDF-SPARQL-PCT", "incomplete percent-escape in prefixed name"))
                else if c = #"\\" then
                  (ignore (advance st);
                   if eof st then failS (st, "RDF-SPARQL-ESC", "dangling backslash in prefixed name")
                   else
                     let val ec = advance st
                     in
                       if isPnLocalEsc ec then scanLoc (String.str ec :: acc, n + 1)
                       else failS (st, "RDF-SPARQL-ESC", "invalid PN_LOCAL escape in prefixed name")
                     end)
                else if c = #"." then
                  (case peekAt (st, 1) of
                     SOME nc =>
                       if Ascii.isAlphaNum nc orelse nc = #"_" orelse nc = #"-" orelse nc = #"\\" orelse nc = #"%" orelse nc = #":" then
                         (ignore (advance st); scanLoc ("." :: acc, n + 1))
                       else String.concat (List.rev acc)
                   | NONE => String.concat (List.rev acc))
                else String.concat (List.rev acc)
              end
          val loc = scanLoc ([], 0)
        in
          case List.find (fn (k, _) => k = pfx) (!(#prefixes st)) of
            SOME (_, ns) =>
              let val full = ns ^ loc
              in
                if String.size full > maxIri then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-IRILEN", "prefixed IRI exceeds maxIriBytes")
                else full
              end
          | NONE => failS (st, "RDF-SPARQL-UNDEF", "undeclared prefix '" ^ pfx ^ ":'")
        end
    end

  fun parseVar (st : pstate) : string =
    let
      val () = skipWs st
      val c = if eof st then failS (st, "RDF-SPARQL-VAR", "expected variable") else advance st
      val () = if c <> #"?" andalso c <> #"$" then failS (st, "RDF-SPARQL-VAR", "expected '?' or '$'") else ()
      val start = !(#pos st)
      fun lp () = if not (eof st) andalso (Ascii.isAlphaNum (peek st) orelse peek st = #"_") then (ignore (advance st); lp ()) else ()
      val () = lp ()
      val v = String.substring (#src st, start, !(#pos st) - start)
    in if v = "" then failS (st, "RDF-SPARQL-VAR", "empty variable name") else v end

  fun parseString (st : pstate) : string =
    let
      val () = skipWs st
      val () = if eof st then failS (st, "RDF-SPARQL-STR", "expected string literal") else ()
      val q = peek st
      val isLong = (q = #"\"" andalso startsWith (st, "\"\"\"")) orelse (q = #"'" andalso startsWith (st, "'''"))
      val delim = if isLong then String.implode [q, q, q] else String.str q
      val () = advanceN (st, String.size delim)
      val maxLit = #maxLiteralBytes (#limits st)
      fun countQuotes k =
        if k >= 6 then 6
        else case peekAt (st, k) of SOME c => if c = q then countQuotes (k + 1) else k | NONE => k
      fun lp (acc, n) =
        if n > maxLit then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-LITLEN", "literal exceeds maxLiteralBytes")
        else if eof st then failS (st, "RDF-SPARQL-STR", "unterminated string")
        else if isLong andalso startsWith (st, delim) then
          let val qc = countQuotes 0
          in
            if qc = 4 then (advanceN (st, 4); String.concat (List.rev (String.str q :: acc)))
            else if qc = 5 then (advanceN (st, 5); String.concat (List.rev (String.implode [q, q] :: acc)))
            else (advanceN (st, 3); String.concat (List.rev acc))
          end
        else if not isLong andalso peek st = q then (ignore (advance st); String.concat (List.rev acc))
        else
          let val c = advance st
          in
            if not isLong andalso (c = #"\n" orelse c = #"\r") then
              failS (st, "RDF-SPARQL-STR", "unescaped newline in short string")
            else if c = #"\\" then
              if eof st then failS (st, "RDF-SPARQL-ESC", "unterminated escape in string")
              else
                case advance st of
                  #"t" => lp ("\t" :: acc, n + 1) | #"n" => lp ("\n" :: acc, n + 1) | #"r" => lp ("\r" :: acc, n + 1)
                | #"b" => lp ("\008" :: acc, n + 1) | #"f" => lp ("\012" :: acc, n + 1)
                | #"\"" => lp ("\"" :: acc, n + 1) | #"'" => lp ("'" :: acc, n + 1) | #"\\" => lp ("\\" :: acc, n + 1)
                | #"u" => let val enc = Utf8.encode (readHexU (st, 4)) in lp (enc :: acc, n + String.size enc) end
                | #"U" => let val enc = Utf8.encode (readHexU (st, 8)) in lp (enc :: acc, n + String.size enc) end
                | _ => failS (st, "RDF-SPARQL-ESC", "invalid escape sequence in string")
            else lp (String.str c :: acc, n + 1)
          end
    in lp ([], 0) end

  fun parseLiteralTerm (st : pstate) : T.term =
    let
      val lex = parseString st
    in
      if not (eof st) andalso peek st = #"@" then
        let
          val _ = advance st
          val s0 = !(#pos st)
          fun sc () = if not (eof st) andalso (Ascii.isAlphaNum (peek st) orelse peek st = #"-") then (ignore (advance st); sc ()) else ()
          val () = sc ()
          val raw = String.substring (#src st, s0, !(#pos st) - s0)
          fun findDD i =
            if i + 1 >= String.size raw then NONE
            else if String.sub (raw, i) = #"-" andalso String.sub (raw, i + 1) = #"-" then SOME i
            else findDD (i + 1)
        in
          case findDD 0 of
            NONE => T.langLit (lex, raw)
          | SOME dd =>
              let val tg = String.substring (raw, 0, dd)
                  val ds = String.extract (raw, dd + 2, NONE)
              in
                case T.parseDirection ds of
                  SOME d => T.dirLangLit (lex, tg, d)
                | NONE => failS (st, "RDF-SPARQL-DIR", "invalid language direction: " ^ ds)
              end
        end
      else if startsWith (st, "^^") then
        (advanceN (st, 2); T.typedLit (lex, parsePrefixedIri st))
      else T.stringLit lex
    end

  fun parseNumberTerm (st : pstate) : T.term =
    let
      val () = skipWs st
      val start = !(#pos st)
      val _ = if not (eof st) andalso (peek st = #"+" orelse peek st = #"-") then ignore (advance st) else ()
      fun dig () = if not (eof st) andalso Ascii.isDigit (peek st) then (ignore (advance st); dig ()) else ()
      val () = dig ()
      val isDec =
        if not (eof st) andalso peek st = #"." then
          case peekAt (st, 1) of SOME c => if Ascii.isDigit c then (ignore (advance st); dig (); true) else false | NONE => false
        else false
      val isDbl =
        if not (eof st) andalso (peek st = #"e" orelse peek st = #"E") then
          (ignore (advance st);
           if not (eof st) andalso (peek st = #"+" orelse peek st = #"-") then ignore (advance st) else ();
           dig (); true)
        else false
      val lex = String.substring (#src st, start, !(#pos st) - start)
    in
      if isDbl then T.Literal {lex = lex, datatypeIri = V.xsdDouble, lang = NONE, dir = NONE}
      else if isDec then T.Literal {lex = lex, datatypeIri = V.xsdDecimal, lang = NONE, dir = NONE}
      else T.Literal {lex = lex, datatypeIri = V.xsdInteger, lang = NONE, dir = NONE}
    end

  fun parsePrologue (st : pstate) =
    (skipWs st;
     if eatKw (st, "BASE") then (skipWs st; #base st := SOME (parseIriRef st); parsePrologue st)
     else if eatKw (st, "PREFIX") then
       let
         val () = skipWs st
         val pfx = parseIdent st
         val () = expectChar (st, #":")
         val () = skipWs st
         val ns = parseIriRef st
       in #prefixes st := (pfx, ns) :: !(#prefixes st); parsePrologue st end
     else if eatKw (st, "VERSION") then (ignore (parseString st); parsePrologue st)
     else ())

  fun parsePatTerm (st : pstate, extraTriples : triple_pat list ref) : pat_term =
    withDepth st (fn () =>
      (skipWs st;
       if eof st then failS (st, "RDF-SPARQL-EOF", "expected term or variable")
       else if peek st = #"?" orelse peek st = #"$" then PVar (parseVar st)
       else if startsWith (st, "<<(") then
         let
           val () = advanceN (st, 3)
           val ts = parsePatTerm (st, extraTriples)
           val tp = parsePatTerm (st, extraTriples)
           val to_ = parsePatTerm (st, extraTriples)
           val () = skipWs st
           val () = if startsWith (st, ")>>") then advanceN (st, 3) else failS (st, "RDF-SPARQL-TT", "expected ')>>'")
         in PTriple (ts, tp, to_) end
       else if startsWith (st, "<<") then
         let
           val () = advanceN (st, 2)
           val ts = parsePatTerm (st, extraTriples)
           val tp = parsePatTerm (st, extraTriples)
           val to_ = parsePatTerm (st, extraTriples)
           val () = skipWs st
           val reif =
             if not (eof st) andalso peek st = #"~" then
               (ignore (advance st); skipWs st;
                if startsWith (st, ">>") then PBlank (freshBlank st)
                else parsePatTerm (st, extraTriples))
             else PBlank (freshBlank st)
           val () = skipWs st
           val () = if startsWith (st, ">>") then advanceN (st, 2) else failS (st, "RDF-SPARQL-RT", "expected '>>'")
           val () = extraTriples := {s = reif, p = PathPred (T.Iri V.rdfReifies), obj = PTriple (ts, tp, to_)} :: !extraTriples
         in reif end
       else if peek st = #"<" then PTerm (T.Iri (parseIriRef st))
       else if peek st = #"\"" orelse peek st = #"'" then PTerm (parseLiteralTerm st)
       else if startsWith (st, "_:") then (advanceN (st, 2); PBlank (parseIdent st))
       else if peek st = #"[" then
         let
           val _ = advance st
           val bn = PBlank (freshBlank st)
           val () = skipWs st
         in
           if not (eof st) andalso peek st = #"]" then (ignore (advance st); bn)
           else (parsePoList (st, bn, extraTriples); expectChar (st, #"]"); bn)
         end
       else if peek st = #"(" then
         let
           val _ = advance st
           val maxItems = Int.min (#maxTriples (#limits st), #maxBlankNodes (#limits st))
           fun lp (cnt, acc) =
             (skipWs st;
              if eof st then failS (st, "RDF-SPARQL-LIST", "unterminated collection '('")
              else if peek st = #")" then (ignore (advance st); acc)
              else if cnt >= maxItems then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-LISTMAX", "SPARQL collection exceeds limit")
              else lp (cnt + 1, parsePatTerm (st, extraTriples) :: acc))
           val itemsRev = lp (0, [])
           fun mkList ([], head) = head
             | mkList (x :: xs, head) =
                 let val hdB = PBlank (freshBlank st)
                 in
                   extraTriples := {s = hdB, p = PathPred (T.Iri V.rdfRest), obj = head}
                                   :: {s = hdB, p = PathPred (T.Iri V.rdfFirst), obj = x} :: !extraTriples;
                   mkList (xs, hdB)
                 end
         in mkList (itemsRev, PTerm (T.Iri V.rdfNil)) end
       else if Ascii.isDigit (peek st) orelse peek st = #"+" orelse peek st = #"-" then PTerm (parseNumberTerm st)
       else if eatKw (st, "true") then PTerm (T.boolLit true)
       else if eatKw (st, "false") then PTerm (T.boolLit false)
       else PTerm (T.Iri (parsePrefixedIri st))))

  and parsePathAtom (st : pstate) : prop_path =
    withDepth st (fn () =>
      (skipWs st;
       if eof st then failS (st, "RDF-SPARQL-PATH", "expected property path")
       else if peek st = #"?" orelse peek st = #"$" then PathVar (parseVar st)
       else if peek st = #"^" then (ignore (advance st); PathInv (parsePathAtom st))
       else if peek st = #"(" then (ignore (advance st); let val p = parsePathAlt st in expectChar (st, #")"); p end)
       else if peek st = #"!" then
         let
           val _ = advance st
           val () = skipWs st
           fun readOne () =
             let val inv = if not (eof st) andalso peek st = #"^" then (ignore (advance st); true) else false
                 val u = if eatKw (st, "a") then V.rdfType else parsePrefixedIri st
             in (inv, T.Iri u) end
         in
           if not (eof st) andalso peek st = #"(" then
             let
               val _ = advance st
               fun lp acc =
                 let val item = readOne ()
                     val () = skipWs st
                 in
                   if not (eof st) andalso peek st = #"|" then (ignore (advance st); lp (item :: acc))
                   else (expectChar (st, #")"); PathNegSet (List.rev (item :: acc)))
                 end
             in lp [] end
           else PathNegSet [readOne ()]
         end
       else if eatKw (st, "a") then PathPred (T.Iri V.rdfType)
       else PathPred (T.Iri (parsePrefixedIri st))))

  and parsePathElt (st : pstate) : prop_path =
    let val a = parsePathAtom st
    in
      if not (eof st) andalso peek st = #"*" then (ignore (advance st); PathZeroOrMore a)
      else if not (eof st) andalso peek st = #"+" then (ignore (advance st); PathOneOrMore a)
      else if not (eof st) andalso peek st = #"?" andalso
              (case peekAt (st, 1) of SOME c => not (Ascii.isAlphaNum c orelse c = #"_") | NONE => true) then
        (ignore (advance st); PathZeroOrOne a)
      else a
    end

  and parsePathSeq (st : pstate) : prop_path =
    let
      fun lp left =
        (skipWs st;
         if not (eof st) andalso peek st = #"/" then (ignore (advance st); lp (PathSeq (left, parsePathElt st)))
         else left)
    in lp (parsePathElt st) end

  and parsePathAlt (st : pstate) : prop_path =
    let
      fun lp left =
        (skipWs st;
         if not (eof st) andalso peek st = #"|" then (ignore (advance st); lp (PathAlt (left, parsePathSeq st)))
         else left)
    in lp (parsePathSeq st) end

  and parsePoList (st : pstate, subj : pat_term, outRef : triple_pat list ref) : unit =
    let
      fun eatObjs pred =
        let
          val obj = parsePatTerm (st, outRef)
          val () = outRef := {s = subj, p = pred, obj = obj} :: !outRef
          val () = skipWs st
        in
          if not (eof st) andalso peek st = #"," then (ignore (advance st); eatObjs pred) else ()
        end
      fun loop () =
        let
          val pred = parsePathAlt st
          val () = eatObjs pred
          fun eatSemis seen =
            (skipWs st;
             if not (eof st) andalso peek st = #";" then (ignore (advance st); eatSemis true) else seen)
        in
          if eatSemis false then
            (skipWs st;
             if eof st orelse peek st = #"." orelse peek st = #"]" orelse peek st = #"}" then ()
             else loop ())
          else ()
        end
    in loop () end

  (* ---- Expression Parser ---- *)

  and parseExpr (st : pstate) : expr = parseOr st

  and parseOr (st : pstate) : expr =
    let
      fun lp l = (skipWs st; if startsWith (st, "||") then (advanceN (st, 2); lp (EBin ("||", l, parseAnd st))) else l)
    in lp (parseAnd st) end

  and parseAnd (st : pstate) : expr =
    let
      fun lp l = (skipWs st; if startsWith (st, "&&") then (advanceN (st, 2); lp (EBin ("&&", l, parseRel st))) else l)
    in lp (parseRel st) end

  and parseRel (st : pstate) : expr =
    let
      val l = parseAdd st
      val () = skipWs st
    in
      if startsWith (st, "!=") then (advanceN (st, 2); EBin ("!=", l, parseAdd st))
      else if startsWith (st, "<=") then (advanceN (st, 2); EBin ("<=", l, parseAdd st))
      else if startsWith (st, ">=") then (advanceN (st, 2); EBin (">=", l, parseAdd st))
      else if not (eof st) andalso peek st = #"=" then (ignore (advance st); EBin ("=", l, parseAdd st))
      else if not (eof st) andalso peek st = #"<" then (ignore (advance st); EBin ("<", l, parseAdd st))
      else if not (eof st) andalso peek st = #">" then (ignore (advance st); EBin (">", l, parseAdd st))
      else if eatKw (st, "IN") then EIn (false, l, parseArgList st)
      else if eatKw (st, "NOT") then
        if eatKw (st, "IN") then EIn (true, l, parseArgList st)
        else failS (st, "RDF-SPARQL-EXPR", "expected IN after NOT")
      else l
    end

  and parseAdd (st : pstate) : expr =
    let
      fun lp l =
        (skipWs st;
         if not (eof st) andalso peek st = #"+" then (ignore (advance st); lp (EBin ("+", l, parseMul st)))
         else if not (eof st) andalso peek st = #"-" then (ignore (advance st); lp (EBin ("-", l, parseMul st)))
         else l)
    in lp (parseMul st) end

  and parseMul (st : pstate) : expr =
    let
      fun lp l =
        (skipWs st;
         if not (eof st) andalso peek st = #"*" then (ignore (advance st); lp (EBin ("*", l, parseUnary st)))
         else if not (eof st) andalso peek st = #"/" then (ignore (advance st); lp (EBin ("/", l, parseUnary st)))
         else l)
    in lp (parseUnary st) end

  and parseUnary (st : pstate) : expr =
    withDepth st (fn () =>
      (skipWs st;
       if not (eof st) andalso peek st = #"!" then (ignore (advance st); EUn ("!", parseUnary st))
       else if not (eof st) andalso peek st = #"-" andalso
               not (Option.getOpt (Option.map Ascii.isDigit (peekAt (st, 1)), false)) then
         (ignore (advance st); EUn ("-", parseUnary st))
       else if not (eof st) andalso peek st = #"+" andalso
               not (Option.getOpt (Option.map Ascii.isDigit (peekAt (st, 1)), false)) then
         (ignore (advance st); EUn ("+", parseUnary st))
       else parsePrimary st))

  and parseArgList (st : pstate) : expr list =
    let
      val () = expectChar (st, #"(")
      val () = skipWs st
    in
      if not (eof st) andalso peek st = #")" then (ignore (advance st); [])
      else
        let
          fun lp acc =
            let val e = parseExpr st
                val () = skipWs st
            in
              if not (eof st) andalso peek st = #"," then (ignore (advance st); lp (e :: acc))
              else (expectChar (st, #")"); List.rev (e :: acc))
            end
        in lp [] end
    end

  and parsePrimary (st : pstate) : expr =
    withDepth st (fn () =>
      (skipWs st;
       if eof st then failS (st, "RDF-SPARQL-EXPR", "expected expression")
       else if peek st = #"(" then (ignore (advance st); let val e = parseExpr st in expectChar (st, #")"); e end)
       else if peek st = #"?" orelse peek st = #"$" then EVar (parseVar st)
       else if peek st = #"\"" orelse peek st = #"'" then ETerm (parseLiteralTerm st)
       else if peek st = #"<" then
         let val u = parseIriRef st
             val () = skipWs st
         in if not (eof st) andalso peek st = #"(" then ECall (u, parseArgList st) else ETerm (T.Iri u) end
       else if Ascii.isDigit (peek st) orelse peek st = #"+" orelse peek st = #"-" then ETerm (parseNumberTerm st)
       else if eatKw (st, "EXISTS") then EExists (false, parseGroupPattern st)
       else if eatKw (st, "NOT") then
         if eatKw (st, "EXISTS") then EExists (true, parseGroupPattern st)
         else failS (st, "RDF-SPARQL-EXPR", "expected EXISTS after NOT")
       else if eatKw (st, "true") then ETerm (T.boolLit true)
       else if eatKw (st, "false") then ETerm (T.boolLit false)
       else
         let
           val saved = !(#pos st) val sL = !(#line st) val sC = !(#col st)
           val word = parseIdent st
           val () = skipWs st
         in
           if not (eof st) andalso peek st = #":" then
             let
               val () = (#pos st := saved; #line st := sL; #col st := sC)
               val u = parsePrefixedIri st
               val () = skipWs st
             in if not (eof st) andalso peek st = #"(" then ECall (u, parseArgList st) else ETerm (T.Iri u) end
           else if not (eof st) andalso peek st = #"(" then
             let val low = Ascii.toLower word
             in
               if low = "count" orelse low = "sum" orelse low = "min" orelse low = "max"
                  orelse low = "avg" orelse low = "group_concat" orelse low = "sample" then
                 let
                   val _ = advance st
                   val dist = eatKw (st, "DISTINCT")
                   val () = skipWs st
                   val argOpt =
                     if not (eof st) andalso peek st = #"*" then (ignore (advance st); NONE)
                     else SOME (parseExpr st)
                   val () = skipWs st
                   val sepOpt =
                     if not (eof st) andalso peek st = #";" then
                       (ignore (advance st);
                        if eatKw (st, "SEPARATOR") then (expectChar (st, #"="); SOME (parseString st)) else NONE)
                     else NONE
                   val () = expectChar (st, #")")
                 in EAgg {name = low, distinct = dist, arg = argOpt, sep = sepOpt} end
               else ECall (low, parseArgList st)
             end
           else failS (st, "RDF-SPARQL-EXPR", "unexpected identifier in expression: " ^ word)
         end))

  (* ---- Graph Pattern Parser ---- *)

  and parseValuesBlock (st : pstate) : pattern =
    let
      val () = skipWs st
      val vars =
        if not (eof st) andalso peek st = #"(" then
          let val _ = advance st
              fun lp acc = (skipWs st; if not (eof st) andalso peek st = #")" then (ignore (advance st); List.rev acc) else lp (parseVar st :: acc))
          in lp [] end
        else [parseVar st]
      val () = expectChar (st, #"{")
      fun parseValItem () =
        (skipWs st;
         if eatKw (st, "UNDEF") then NONE
         else
           let val dummy = ref []
           in case parsePatTerm (st, dummy) of PTerm t => SOME t | _ => NONE end)
      fun parseRows acc =
        (skipWs st;
         if not (eof st) andalso peek st = #"}" then (ignore (advance st); List.rev acc)
         else if length vars = 1 andalso peek st <> #"(" then parseRows ([parseValItem ()] :: acc)
         else
           let
             val () = expectChar (st, #"(")
             fun rowLp rAcc =
               (skipWs st;
                if not (eof st) andalso peek st = #")" then (ignore (advance st); List.rev rAcc)
                else rowLp (parseValItem () :: rAcc))
           in parseRows (rowLp [] :: acc) end)
    in PValues (vars, parseRows []) end

  and parseGroupPattern (st : pstate) : pattern =
    withDepth st (fn () =>
      let
        val () = expectChar (st, #"{")
        val () = skipWs st
      in
        if peekKw (st, "SELECT") then
          let val sb = parseSelectBody st
              val () = expectChar (st, #"}")
          in PSubSelect sb end
        else
          let
            fun joinP (PBgp [], p) = p
              | joinP (p, PBgp []) = p
              | joinP (a, b) = PJoin (a, b)

            (* Per W3C SPARQL 1.1 section 18.2.2.2, FILTERs apply to the entire enclosing group graph pattern *)
            fun loop (curPat : pattern, bgpRev : triple_pat list, filtersRev : expr list) : pattern =
              let
                fun flush () =
                  if null bgpRev then curPat
                  else joinP (curPat, PBgp (List.rev bgpRev))
                val () = skipWs st
              in
                if eof st then failS (st, "RDF-SPARQL-GRP", "unterminated '{'")
                else if peek st = #"}" then
                  (ignore (advance st);
                   List.foldl (fn (fe, p) => joinP (p, PFilter fe)) (flush ()) (List.rev filtersRev))
                else if eatKw (st, "OPTIONAL") then
                  let val base = flush ()
                      val optP = parseGroupPattern st
                  in loop (PLeftJoin (base, optP), [], filtersRev) end
                else if eatKw (st, "MINUS") then
                  let val base = flush ()
                      val mP = parseGroupPattern st
                  in loop (PMinus (base, mP), [], filtersRev) end
                else if eatKw (st, "FILTER") then
                  let
                    val base = flush ()
                    val () = skipWs st
                    val fExpr =
                      if peekKw (st, "EXISTS") then (ignore (eatKw (st, "EXISTS")); EExists (false, parseGroupPattern st))
                      else if peekKw (st, "NOT") then
                        (ignore (eatKw (st, "NOT"));
                         if eatKw (st, "EXISTS") then EExists (true, parseGroupPattern st)
                         else failS (st, "RDF-SPARQL-FILTER", "expected EXISTS after FILTER NOT"))
                      else if peek st = #"(" then (ignore (advance st); let val e = parseExpr st in expectChar (st, #")"); e end)
                      else parsePrimary st
                  in loop (base, [], fExpr :: filtersRev) end
                else if eatKw (st, "BIND") then
                  let
                    val base = flush ()
                    val () = expectChar (st, #"(")
                    val e = parseExpr st
                    val () = if not (eatKw (st, "AS")) then failS (st, "RDF-SPARQL-BIND", "expected AS in BIND") else ()
                    val v = parseVar st
                    val () = expectChar (st, #")")
                  in loop (joinP (base, PBind (e, v)), [], filtersRev) end
                else if eatKw (st, "GRAPH") then
                  let
                    val base = flush ()
                    val dummy = ref []
                    val gRef = parsePatTerm (st, dummy)
                    val gPat = parseGroupPattern st
                  in loop (joinP (base, PGraph (gRef, gPat)), [], filtersRev) end
                else if eatKw (st, "VALUES") then
                  let val base = flush ()
                      val vp = parseValuesBlock st
                  in loop (joinP (base, vp), [], filtersRev) end
                else if eatKw (st, "SERVICE") then
                  let
                    val base = flush ()
                    val sil = eatKw (st, "SILENT")
                    val dummy = ref []
                    val ep = parsePatTerm (st, dummy)
                    val startB = !(#pos st)
                    val _ = parseGroupPattern st
                    val raw = String.substring (#src st, startB, !(#pos st) - startB)
                  in loop (joinP (base, PService {silent = sil, endpoint = ep, rawQuery = "SELECT * WHERE " ^ raw}), [], filtersRev) end
                else if peek st = #"{" then
                  let
                    val base = flush ()
                    val first = parseGroupPattern st
                    fun eatUnions acc =
                      if eatKw (st, "UNION") then eatUnions (PUnion (acc, parseGroupPattern st))
                      else acc
                  in loop (joinP (base, eatUnions first), [], filtersRev) end
                else
                  let
                    val extra = ref bgpRev
                    val subj = parsePatTerm (st, extra)
                    val () = parsePoList (st, subj, extra)
                    val () = skipWs st
                    val () = if not (eof st) andalso peek st = #"." then ignore (advance st) else ()
                  in loop (curPat, !extra, filtersRev) end
              end
          in loop (PBgp [], [], []) end
      end)

  and parseSelectBody (st : pstate) : select_body =
    let
      val () = if not (eatKw (st, "SELECT")) then failS (st, "RDF-SPARQL-SEL", "expected SELECT") else ()
      val dist = eatKw (st, "DISTINCT")
      val red = if dist then false else eatKw (st, "REDUCED")
      val () = skipWs st
      val (star, items) =
        if not (eof st) andalso peek st = #"*" then (ignore (advance st); (true, []))
        else
          let
            fun lp acc =
              (skipWs st;
               if eof st orelse peekKw (st, "WHERE") orelse peekKw (st, "FROM") orelse peek st = #"{" then (false, List.rev acc)
               else if peek st = #"(" then
                 let
                   val _ = advance st
                   val e = parseExpr st
                   val () = if not (eatKw (st, "AS")) then failS (st, "RDF-SPARQL-AS", "expected AS in projection") else ()
                   val v = parseVar st
                   val () = expectChar (st, #")")
                 in lp (SelAs (e, v) :: acc) end
               else lp (SelVar (parseVar st) :: acc))
          in lp [] end
      (* Optional FROM / FROM NAMED ignored here (collected at top-level) *)
      val () = ignore (eatKw (st, "WHERE"))
      val wPat = parseGroupPattern st
      val (grp, hav, ord, lim, off) = parseModifiers st
    in {distinct = dist, reduced = red, star = star, items = items, wherePat = wPat, groupBy = grp, having = hav, orderBy = ord, limit = lim, offset = off} end

  and parseModifiers (st : pstate) =
    let
      val grpRef = ref ([] : expr list)
      val havRef = ref (NONE : expr option)
      val ordRef = ref ([] : (bool * expr) list)
      val limRef = ref (NONE : int option)
      val offRef = ref (NONE : int option)
      fun parseInt () =
        (skipWs st;
         let val s0 = !(#pos st)
             fun lp () = if not (eof st) andalso Ascii.isDigit (peek st) then (ignore (advance st); lp ()) else ()
             val () = lp ()
             val raw = String.substring (#src st, s0, !(#pos st) - s0)
         in
           if raw = "" then failS (st, "RDF-SPARQL-INT", "expected non-negative integer")
           else
             case IntInf.fromString raw of
               NONE => failS (st, "RDF-SPARQL-INT", "invalid integer: " ^ raw)
             | SOME k =>
                 let val cap = IntInf.fromInt 1000000000
                 in IntInf.toInt (if IntInf.> (k, cap) then cap else k) end
         end)
      fun loop () =
        if eatKw (st, "GROUP") then
          if not (eatKw (st, "BY")) then failS (st, "RDF-SPARQL-MOD", "expected BY after GROUP")
          else
            let
              fun glp acc =
                (skipWs st;
                 if eof st orelse peekKw (st, "HAVING") orelse peekKw (st, "ORDER") orelse peekKw (st, "LIMIT") orelse peekKw (st, "OFFSET") orelse peekKw (st, "VALUES") orelse peek st = #"}" then List.rev acc
                 else glp (parsePrimary st :: acc))
            in grpRef := glp []; loop () end
        else if eatKw (st, "HAVING") then (havRef := SOME (parsePrimary st); loop ())
        else if eatKw (st, "ORDER") then
          if not (eatKw (st, "BY")) then failS (st, "RDF-SPARQL-MOD", "expected BY after ORDER")
          else
            let
              fun olp acc =
                (skipWs st;
                 if eof st orelse peekKw (st, "LIMIT") orelse peekKw (st, "OFFSET") orelse peekKw (st, "VALUES") orelse peek st = #"}" then List.rev acc
                 else if eatKw (st, "DESC") then olp ((true, parsePrimary st) :: acc)
                 else if eatKw (st, "ASC") then olp ((false, parsePrimary st) :: acc)
                 else olp ((false, parsePrimary st) :: acc))
            in ordRef := olp []; loop () end
        else if eatKw (st, "LIMIT") then (limRef := SOME (parseInt ()); loop ())
        else if eatKw (st, "OFFSET") then (offRef := SOME (parseInt ()); loop ())
        else ()
      val () = loop ()
    in (!grpRef, !havRef, !ordRef, !limRef, !offRef) end

  fun parseQuery (opts : eval_options) (src : string) : query =
    if String.size src > #maxInputBytes (#limits opts) then
      RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-SIZE", "SPARQL query exceeds maxInputBytes")
    else
      let
        val st : pstate = {
          src = src, len = String.size src, pos = ref 0, line = ref 1, col = ref 1, depth = ref 0,
          base = ref (#baseIri opts), prefixes = ref [], bCtr = ref 0, limits = #limits opts
        }
      val () = parsePrologue st
      val fromRef = ref ([] : string list)
      val fromNamedRef = ref ([] : string list)
      fun eatFroms () =
        if eatKw (st, "FROM") then
          if eatKw (st, "NAMED") then (fromNamedRef := parsePrefixedIri st :: !fromNamedRef; eatFroms ())
          else (fromRef := parsePrefixedIri st :: !fromRef; eatFroms ())
        else ()
      val form =
        if peekKw (st, "SELECT") then
          let
            val () = ignore (eatKw (st, "SELECT"))
            val dist = eatKw (st, "DISTINCT")
            val red = if dist then false else eatKw (st, "REDUCED")
            val () = skipWs st
            val (star, items) =
              if not (eof st) andalso peek st = #"*" then (ignore (advance st); (true, []))
              else
                let
                  fun lp acc =
                    (skipWs st;
                     if eof st orelse peekKw (st, "WHERE") orelse peekKw (st, "FROM") orelse peek st = #"{" then (false, List.rev acc)
                     else if peek st = #"(" then
                       let val _ = advance st
                           val e = parseExpr st
                           val () = if not (eatKw (st, "AS")) then failS (st, "RDF-SPARQL-AS", "expected AS") else ()
                           val v = parseVar st
                           val () = expectChar (st, #")")
                       in lp (SelAs (e, v) :: acc) end
                     else lp (SelVar (parseVar st) :: acc))
                in lp [] end
            val () = eatFroms ()
            val () = ignore (eatKw (st, "WHERE"))
            val wPat = parseGroupPattern st
            val (grp, hav, ord, lim, off) = parseModifiers st
            val wPat2 = if eatKw (st, "VALUES") then PJoin (wPat, parseValuesBlock st) else wPat
          in QSelect {distinct = dist, reduced = red, star = star, items = items, wherePat = wPat2, groupBy = grp, having = hav, orderBy = ord, limit = lim, offset = off} end
        else if eatKw (st, "ASK") then
          let val () = eatFroms ()
              val () = ignore (eatKw (st, "WHERE"))
          in QAsk (parseGroupPattern st) end
        else if eatKw (st, "CONSTRUCT") then
          if eatKw (st, "WHERE") then
            let
              val p = parseGroupPattern st
              val tmpl = case p of PBgp ts => ts | _ => []
              val (grp, hav, ord, lim, off) = parseModifiers st
            in QConstruct {template = tmpl, body = {distinct = false, reduced = false, star = true, items = [], wherePat = p, groupBy = grp, having = hav, orderBy = ord, limit = lim, offset = off}} end
          else
            let
              val () = expectChar (st, #"{")
              val tmplRef = ref ([] : triple_pat list)
              fun tlp () =
                (skipWs st;
                 if not (eof st) andalso peek st = #"}" then ignore (advance st)
                 else
                   let val subj = parsePatTerm (st, tmplRef)
                       val () = parsePoList (st, subj, tmplRef)
                       val () = skipWs st
                       val () = if not (eof st) andalso peek st = #"." then ignore (advance st) else ()
                   in tlp () end)
              val () = tlp ()
              val () = eatFroms ()
              val () = ignore (eatKw (st, "WHERE"))
              val wPat = parseGroupPattern st
              val (grp, hav, ord, lim, off) = parseModifiers st
            in QConstruct {template = List.rev (!tmplRef), body = {distinct = false, reduced = false, star = true, items = [], wherePat = wPat, groupBy = grp, having = hav, orderBy = ord, limit = lim, offset = off}} end
        else if eatKw (st, "DESCRIBE") then
          let
            val () = skipWs st
            val dummy = ref []
            val targets =
              if not (eof st) andalso peek st = #"*" then (ignore (advance st); [])
              else
                let fun lp acc =
                      (skipWs st;
                       if eof st orelse peekKw (st, "WHERE") orelse peekKw (st, "FROM") orelse peek st = #"{" then List.rev acc
                       else lp (parsePatTerm (st, dummy) :: acc))
                in lp [] end
            val () = eatFroms ()
            val wOpt =
              if eatKw (st, "WHERE") orelse (skipWs st; not (eof st) andalso peek st = #"{") then
                SOME (parseGroupPattern st)
              else NONE
          in QDescribe {targets = targets, whereOpt = wOpt} end
        else failS (st, "RDF-SPARQL-FORM", "expected SELECT, ASK, CONSTRUCT, or DESCRIBE")
        val () = skipWs st
        val () = if not (eof st) then failS (st, "RDF-SPARQL-TRAIL", "unexpected trailing tokens in SPARQL query") else ()
      in
        {base = !(#base st), prefixes = !(#prefixes st), fromGraphs = List.rev (!fromRef), fromNamed = List.rev (!fromNamedRef), form = form}
      end

  (* ---- Update Parser ---- *)

  fun parseQuadTemplate (st : pstate) : (pat_term * pat_term * pat_term * pat_term option) list =
    withDepth st (fn () =>
      let
        val () = expectChar (st, #"{")
        val outRef = ref ([] : (pat_term * pat_term * pat_term * pat_term option) list)
        fun emitBlock (gOpt : pat_term option, ts : triple_pat list) =
          List.app (fn {s, p, obj} =>
            let val pTerm = case p of PathPred t => PTerm t | PathVar v => PVar v | _ => failS (st, "RDF-SPARQL-UPD", "paths not allowed in quad template")
            in outRef := (s, pTerm, obj, gOpt) :: !outRef end) ts
        fun loop () =
          (skipWs st;
           if eof st then failS (st, "RDF-SPARQL-UPD", "unterminated quad template '{'")
           else if peek st = #"}" then ignore (advance st)
           else if eatKw (st, "GRAPH") then
             let
               val dummy = ref []
               val gPt = parsePatTerm (st, dummy)
               val () = expectChar (st, #"{")
               val tsRef = ref ([] : triple_pat list)
               fun inner () =
                 (skipWs st;
                  if eof st then failS (st, "RDF-SPARQL-UPD", "unterminated GRAPH '{' in quad template")
                  else if peek st = #"}" then ignore (advance st)
                  else (let val s = parsePatTerm (st, tsRef) in parsePoList (st, s, tsRef) end;
                        skipWs st; if not (eof st) andalso peek st = #"." then ignore (advance st) else ();
                        inner ()))
               val () = inner ()
               val () = emitBlock (SOME gPt, List.rev (!tsRef))
             in loop () end
           else
             let
               val tsRef = ref ([] : triple_pat list)
               val s = parsePatTerm (st, tsRef)
               val () = parsePoList (st, s, tsRef)
               val () = skipWs st
               val () = if not (eof st) andalso peek st = #"." then ignore (advance st) else ()
               val () = emitBlock (NONE, List.rev (!tsRef))
             in loop () end)
        val () = loop ()
      in List.rev (!outRef) end)

  fun parseGraphRef (st : pstate) : graph_ref =
    if eatKw (st, "DEFAULT") then GrDefault
    else if eatKw (st, "NAMED") then GrNamed
    else if eatKw (st, "ALL") then GrAll
    else (ignore (eatKw (st, "GRAPH")); GrIri (parsePrefixedIri st))

  fun groundQuadTemplate (st : pstate, qs : (pat_term * pat_term * pat_term * pat_term option) list) : T.quad list =
    let
      fun ground (PTerm t) = t
        | ground (PBlank id) = T.Blank id
        | ground (PTriple (s, p, obj)) = T.TripleTerm (ground s, ground p, ground obj)
        | ground (PVar v) = failS (st, "RDF-SPARQL-DATA", "variable ?" ^ v ^ " not permitted in INSERT/DELETE DATA")
    in
      List.map (fn (s, p, obj, gOpt) => {
        s = ground s, p = ground p, obj = ground obj,
        g = case gOpt of NONE => T.DefaultGraph | SOME gt => T.NamedGraph (ground gt)
      }) qs
    end

  fun parseUpdate (opts : eval_options) (src : string) : update =
    if String.size src > #maxInputBytes (#limits opts) then
      RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-SIZE", "SPARQL update exceeds maxInputBytes")
    else
      let
        val st : pstate = {
          src = src, len = String.size src, pos = ref 0, line = ref 1, col = ref 1, depth = ref 0,
          base = ref (#baseIri opts), prefixes = ref [], bCtr = ref 0, limits = #limits opts
        }
        fun quadTemplateToWherePat (qs : (pat_term * pat_term * pat_term * pat_term option) list) : pattern =
          let
            fun mkTp (s, p, obj) =
              {s = s, p = case p of PTerm t => PathPred t | PVar v => PathVar v | _ => PathPred (T.Iri V.rdfType), obj = obj}
            fun joinP (PBgp [], p) = p
              | joinP (p, PBgp []) = p
              | joinP (a, b) = PJoin (a, b)
          in
            List.foldl (fn ((s, p, obj, gOpt), acc) =>
              let val pat = case gOpt of NONE => PBgp [mkTp (s, p, obj)] | SOME gt => PGraph (gt, PBgp [mkTp (s, p, obj)])
              in joinP (acc, pat) end) (PBgp []) qs
          end
        fun loop acc =
          (parsePrologue st;
           skipWs st;
           if eof st then List.rev acc
           else
             let
               val opItem =
                 if eatKw (st, "INSERT") then
                   if eatKw (st, "DATA") then UInsertData (groundQuadTemplate (st, parseQuadTemplate st))
                   else
                     let val ins = parseQuadTemplate st
                         val () = ignore (eatKw (st, "WHERE"))
                         val wp = parseGroupPattern st
                     in UModify {withGraph = NONE, deleteQuads = [], insertQuads = ins, wherePat = wp} end
                 else if eatKw (st, "DELETE") then
                   if eatKw (st, "DATA") then UDeleteData (groundQuadTemplate (st, parseQuadTemplate st))
                   else if eatKw (st, "WHERE") then
                     let val dels = parseQuadTemplate st
                     in UModify {withGraph = NONE, deleteQuads = dels, insertQuads = [], wherePat = quadTemplateToWherePat dels} end
                   else
                     let val dels = parseQuadTemplate st
                         val ins = if eatKw (st, "INSERT") then parseQuadTemplate st else []
                         val () = ignore (eatKw (st, "WHERE"))
                         val wp = parseGroupPattern st
                     in UModify {withGraph = NONE, deleteQuads = dels, insertQuads = ins, wherePat = wp} end
                 else if eatKw (st, "WITH") then
                   let val wg = parsePrefixedIri st
                       val dels = if eatKw (st, "DELETE") then parseQuadTemplate st else []
                       val ins = if eatKw (st, "INSERT") then parseQuadTemplate st else []
                       val () = ignore (eatKw (st, "WHERE"))
                       val wp = parseGroupPattern st
                   in UModify {withGraph = SOME wg, deleteQuads = dels, insertQuads = ins, wherePat = wp} end
                 else if eatKw (st, "CLEAR") then UClear {silent = eatKw (st, "SILENT"), target = parseGraphRef st}
                 else if eatKw (st, "DROP") then UDrop {silent = eatKw (st, "SILENT"), target = parseGraphRef st}
                 else if eatKw (st, "CREATE") then
                   let val sil = eatKw (st, "SILENT")
                       val () = ignore (eatKw (st, "GRAPH"))
                   in UCreate {silent = sil, graphIri = parsePrefixedIri st} end
                 else if eatKw (st, "COPY") then
                   let val sil = eatKw (st, "SILENT") val s = parseGraphRef st val () = ignore (eatKw (st, "TO")) in UCopy {silent = sil, src = s, dst = parseGraphRef st} end
                 else if eatKw (st, "MOVE") then
                   let val sil = eatKw (st, "SILENT") val s = parseGraphRef st val () = ignore (eatKw (st, "TO")) in UMove {silent = sil, src = s, dst = parseGraphRef st} end
                 else if eatKw (st, "ADD") then
                   let val sil = eatKw (st, "SILENT") val s = parseGraphRef st val () = ignore (eatKw (st, "TO")) in UAdd {silent = sil, src = s, dst = parseGraphRef st} end
                 else failS (st, "RDF-SPARQL-UPD", "unknown SPARQL Update operation")
               val () = skipWs st
               val () = if not (eof st) andalso peek st = #";" then ignore (advance st) else ()
             in loop (opItem :: acc) end)
      in {base = !(#base st), prefixes = !(#prefixes st), ops = loop []} end

  (* ---- SPARQL 1.1/1.2 Evaluation Engine ---- *)

  fun lookup (b : binding, v : string) : T.term option =
    Option.map #2 (List.find (fn (k, _) => k = v) b)

  fun compatible (b1 : binding, b2 : binding) : bool =
    List.all (fn (k, v1) => case lookup (b2, k) of NONE => true | SOME v2 => T.sameTerm (v1, v2)) b1

  fun mergeB (b1 : binding, b2 : binding) : binding =
    b1 @ List.filter (fn (k, _) => not (Option.isSome (lookup (b1, k)))) b2

  fun effectiveBool (t : T.term) : bool option =
    case t of
      T.Literal {lex, datatypeIri, ...} =>
        if datatypeIri = V.xsdBoolean then
          if lex = "true" orelse lex = "1" then SOME true
          else if lex = "false" orelse lex = "0" then SOME false
          else NONE
        else if datatypeIri = V.xsdString orelse datatypeIri = V.rdfLangString orelse datatypeIri = V.rdfDirLangString then
          SOME (String.size lex > 0)
        else
          (case T.literalToAtomic {lex = lex, datatypeIri = datatypeIri, lang = NONE, dir = NONE} of
             SOME a =>
               (case #value a of
                  XdmAtomic.AInteger k => SOME (k <> IntInf.fromInt 0)
                | XdmAtomic.ADecimal d => SOME (XdmDecimal.compare (d, XdmDecimal.zero) <> EQUAL)
                | XdmAtomic.ADouble r => SOME (not (Real.isNan r) andalso not (Real.== (r, 0.0)))
                | XdmAtomic.AFloat f => SOME (not (Real32.isNan f) andalso not (Real32.== (f, 0.0)))
                | _ => NONE)
           | NONE => NONE)
    | _ => NONE

  fun isNanTerm (T.Literal lit) : bool =
        (case T.literalToAtomic lit of
           SOME {value = XdmAtomic.ADouble r, ...} => Real.isNan r
         | SOME {value = XdmAtomic.AFloat f, ...} => Real32.isNan f
         | _ => false)
    | isNanTerm _ = false

  fun isKnownTypedLiteral (lit : T.literal) : bool =
    #datatypeIri lit = V.xsdString
    orelse #datatypeIri lit = V.rdfLangString
    orelse #datatypeIri lit = V.rdfDirLangString
    orelse Option.isSome (T.literalToAtomic lit)

  fun intInfToXsdStr (k : IntInf.int) : string =
    let val s = IntInf.toString k
    in if String.size s > 0 andalso String.sub (s, 0) = #"~" then "-" ^ String.extract (s, 1, NONE) else s end

  fun isNumericTerm (T.Literal lit) =
        (case T.literalToAtomic lit of
           SOME a => (case #value a of XdmAtomic.AInteger _ => true | XdmAtomic.ADecimal _ => true | XdmAtomic.ADouble _ => true | XdmAtomic.AFloat _ => true | _ => false)
         | NONE => false)
    | isNumericTerm _ = false

  fun termToReal (T.Literal lit) : real option =
        (case T.literalToAtomic lit of
           SOME a =>
             (case #value a of
                XdmAtomic.AInteger k => SOME (Real.fromLargeInt k)
              | XdmAtomic.ADecimal d => SOME (XdmDecimal.toReal d)
              | XdmAtomic.ADouble r => SOME r
              | XdmAtomic.AFloat f => SOME (Real32.toLarge f)
              | _ => NONE)
         | NONE => NONE)
    | termToReal _ = NONE

  fun decimalArith (opName : string, d1 : XdmDecimal.decimal, d2 : XdmDecimal.decimal) : T.term option =
    ((case opName of
        "+" => SOME (T.decimalLit (XdmDecimal.toString (XdmDecimal.add (d1, d2))))
      | "-" => SOME (T.decimalLit (XdmDecimal.toString (XdmDecimal.sub (d1, d2))))
      | "*" => SOME (T.decimalLit (XdmDecimal.toString (XdmDecimal.mul (d1, d2))))
      | "/" =>
          if XdmDecimal.compare (d2, XdmDecimal.zero) = EQUAL then NONE
          else SOME (T.decimalLit (XdmDecimal.toString (XdmDecimal.divWithPrecision 18 (d1, d2))))
      | _ => NONE)
     handle XdmDecimal.DecimalOverflow => NONE | XdmDecimal.DivideByZero => NONE)

  fun numArith (opName : string, t1 : T.term, t2 : T.term) : T.term option =
    case (t1, t2) of
      (T.Literal l1, T.Literal l2) =>
        (case (T.literalToAtomic l1, T.literalToAtomic l2) of
           (SOME a1, SOME a2) =>
             (case (#value a1, #value a2) of
                (XdmAtomic.AInteger i1, XdmAtomic.AInteger i2) =>
                  (case opName of
                     "+" => SOME (T.intLit (IntInf.+ (i1, i2)))
                   | "-" => SOME (T.intLit (IntInf.- (i1, i2)))
                   | "*" => SOME (T.intLit (IntInf.* (i1, i2)))
                   | "/" => decimalArith ("/", XdmDecimal.fromIntInf i1, XdmDecimal.fromIntInf i2)
                   | _ => NONE)
              | (XdmAtomic.ADecimal d1, XdmAtomic.ADecimal d2) => decimalArith (opName, d1, d2)
              | (XdmAtomic.ADecimal d1, XdmAtomic.AInteger i2) => decimalArith (opName, d1, XdmDecimal.fromIntInf i2)
              | (XdmAtomic.AInteger i1, XdmAtomic.ADecimal d2) => decimalArith (opName, XdmDecimal.fromIntInf i1, d2)
              | _ =>
                  (case (termToReal t1, termToReal t2) of
                     (SOME r1, SOME r2) =>
                       let
                         val res =
                           case opName of
                             "+" => SOME (r1 + r2)
                           | "-" => SOME (r1 - r2)
                           | "*" => SOME (r1 * r2)
                           | "/" => if Real.== (r2, 0.0) then NONE else SOME (r1 / r2)
                           | _ => NONE
                       in
                         Option.map T.doubleLit res
                       end
                   | _ => NONE))
         | _ => NONE)
    | _ => NONE

  fun compareSparqlTerms (t1 : T.term, t2 : T.term) : order option =
    case (t1, t2) of
      (T.Literal l1, T.Literal l2) =>
        (case (T.literalToAtomic l1, T.literalToAtomic l2) of
           (SOME a1, SOME a2) =>
             (case XdmAtomic.compareNumericExact (a1, a2) of
                SOME ord => SOME ord
              | NONE =>
                  (case (#value a1, #value a2) of
                     (XdmAtomic.ADateTime d1, XdmAtomic.ADateTime d2) => XdmAtomic.compareDates (d1, d2, NONE)
                   | (XdmAtomic.ADate d1, XdmAtomic.ADate d2) => XdmAtomic.compareDates (d1, d2, NONE)
                   | (XdmAtomic.ATime d1, XdmAtomic.ATime d2) => XdmAtomic.compareDates (d1, d2, NONE)
                   | (XdmAtomic.AString s1, XdmAtomic.AString s2) => SOME (String.compare (s1, s2))
                   | (XdmAtomic.ABool b1, XdmAtomic.ABool b2) => SOME (if b1 = b2 then EQUAL else if b1 then GREATER else LESS)
                   | _ => NONE))
         | _ =>
             if (#datatypeIri l1 = V.rdfLangString orelse #datatypeIri l1 = V.rdfDirLangString)
                andalso #datatypeIri l1 = #datatypeIri l2
                andalso Option.map Bcp47.toLower (#lang l1) = Option.map Bcp47.toLower (#lang l2)
                andalso #dir l1 = #dir l2 then
               SOME (String.compare (#lex l1, #lex l2))
             else NONE)
    | _ => NONE

  (* W3C SPARQL 1.1 section 15.1 total order: Blank < IRI < Literal < TripleTerm *)
  fun sparqlOrderTerm (t1 : T.term, t2 : T.term) : order =
    case (t1, t2) of
      (T.Blank a, T.Blank b) => String.compare (a, b)
    | (T.Blank _, _) => LESS
    | (_, T.Blank _) => GREATER
    | (T.Iri a, T.Iri b) => String.compare (a, b)
    | (T.Iri _, _) => LESS
    | (_, T.Iri _) => GREATER
    | (T.Literal _, T.Literal _) =>
        (case compareSparqlTerms (t1, t2) of
           SOME ord => ord
         | NONE => T.compareTerm (t1, t2))
    | (T.Literal _, _) => LESS
    | (_, T.Literal _) => GREATER
    | (T.TripleTerm (s1, p1, o1), T.TripleTerm (s2, p2, o2)) =>
        (case sparqlOrderTerm (s1, s2) of
           EQUAL =>
             (case sparqlOrderTerm (p1, p2) of
                EQUAL => sparqlOrderTerm (o1, o2)
              | ord => ord)
         | ord => ord)

  fun rdfEquals (t1 : T.term, t2 : T.term) : bool option =
    if isNanTerm t1 orelse isNanTerm t2 then SOME false
    else if T.sameTerm (t1, t2) then SOME true
    else
      case (t1, t2) of
        (T.Literal l1, T.Literal l2) =>
          if T.literalValueEqual (l1, l2) then SOME true
          else if Option.isSome (compareSparqlTerms (t1, t2)) then SOME false
          else if isKnownTypedLiteral l1 andalso isKnownTypedLiteral l2 then SOME false
          else NONE
      | (T.Iri _, T.Iri _) => SOME false
      | (T.Blank _, T.Blank _) => SOME false
      | (T.Iri _, T.Literal _) => SOME false
      | (T.Literal _, T.Iri _) => SOME false
      | (T.TripleTerm (s1, p1, o1), T.TripleTerm (s2, p2, o2)) =>
          (case (rdfEquals (s1, s2), rdfEquals (p1, p2), rdfEquals (o1, o2)) of
             (SOME true, SOME true, SOME true) => SOME true
           | (SOME false, _, _) => SOME false
           | (_, SOME false, _) => SOME false
           | (_, _, SOME false) => SOME false
           | _ => NONE)
      | _ => SOME false

  fun evalQuery (opts : eval_options) (ds0 : G.dataset) (q : query) : query_result =
    let
      val maxSteps = #maxSparqlSteps (#limits opts)
      val maxRows = #maxSparqlResultRows (#limits opts)
      val maxTriples = #maxTriples (#limits opts)
      val steps = ref 0
      fun tick () =
        let val s = !steps + 1
        in steps := s; if s > maxSteps then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-STEPS", "SPARQL step budget exceeded") else () end
      fun checkRows (rows : binding list) : binding list =
        if length rows > maxRows then
          RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL intermediate result limit exceeded")
        else rows
      fun checkPairs (ps : (T.term * T.term * binding) list) : (T.term * T.term * binding) list =
        if length ps > maxRows then
          RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL property path result limit exceeded")
        else ps

      val nowStr = case #nowUtc opts of SOME s => s | NONE => CalendarFormat.toRfc3339Utc (DateTime.now ())
      val rngRef = ref (Random.fromSeed (0w13372026 : Word64.word))
      val bnCtr = ref 0

      fun nextUuid () =
        let
          val (w1, r1) = Random.word64 (!rngRef)
          val (w2, r2) = Random.word64 r1
          val () = rngRef := r2
          fun hex8 (w : Word64.word) =
            let fun dig n = String.sub ("0123456789abcdef", Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt (n * 4)), 0w15)))
            in String.implode (List.tabulate (16, fn i => dig (15 - i))) end
          val s = hex8 w1 ^ hex8 w2
        in
          String.substring (s, 0, 8) ^ "-" ^ String.substring (s, 8, 4) ^ "-4"
          ^ String.substring (s, 13, 3) ^ "-8" ^ String.substring (s, 17, 3) ^ "-" ^ String.substring (s, 20, 12)
        end

      (* Effective dataset from FROM / FROM NAMED *)
      val ds =
        if null (#fromGraphs q) andalso null (#fromNamed q) then ds0
        else
          let
            val defG =
              List.foldl (fn (u, acc) =>
                case G.namedGraph (ds0, T.Iri u) of SOME gr => G.union (acc, gr) | NONE => acc) G.empty (#fromGraphs q)
            val d1 = G.fromGraph defG
          in
            List.foldl (fn (u, acc) =>
              case G.namedGraph (ds0, T.Iri u) of SOME gr => G.withNamedGraph (T.Iri u, gr, acc) | NONE => acc) d1 (#fromNamed q)
          end

      fun resolvePatTerm (b : binding, pt : pat_term) : T.term option =
        case pt of
          PTerm t => SOME t
        | PVar v => lookup (b, v)
        | PBlank id => lookup (b, "__b:" ^ id)
        | PTriple (s, p, obj) =>
            (case (resolvePatTerm (b, s), resolvePatTerm (b, p), resolvePatTerm (b, obj)) of
               (SOME sv, SOME pv, SOME ov) => SOME (T.TripleTerm (sv, pv, ov))
             | _ => NONE)

      fun bindPatTerm (b : binding, pt : pat_term, v : T.term) : binding option =
        case pt of
          PTerm t => if T.sameTerm (t, v) then SOME b else NONE
        | PVar nm => (case lookup (b, nm) of NONE => SOME ((nm, v) :: b) | SOME old => if T.sameTerm (old, v) then SOME b else NONE)
        | PBlank id => (case lookup (b, "__b:" ^ id) of NONE => SOME (("__b:" ^ id, v) :: b) | SOME old => if T.sameTerm (old, v) then SOME b else NONE)
        | PTriple (ps, pp, po) =>
            (case v of
               T.TripleTerm (vs, vp, vo) =>
                 (case bindPatTerm (b, ps, vs) of
                    NONE => NONE
                  | SOME b1 => (case bindPatTerm (b1, pp, vp) of NONE => NONE | SOME b2 => bindPatTerm (b2, po, vo)))
             | _ => NONE)

      fun allGraphNodes (gr : G.graph) : T.term list =
        let
          val s0 = List.foldl (fn (t, acc) => TermSet.add (acc, t)) TermSet.empty (G.subjects gr)
          val s1 = List.foldl (fn (t, acc) => TermSet.add (acc, t)) s0 (G.objects gr)
        in TermSet.toList s1 end

      fun dedupPathPairs (ps : (T.term * T.term * binding) list) : (T.term * T.term * binding) list =
        let
          fun lp ([], _, acc) = List.rev acc
            | lp ((item as (s, obj, _)) :: rest, seen, acc) =
                if TermPairSet.member (seen, (s, obj)) then lp (rest, seen, acc)
                else lp (rest, TermPairSet.add (seen, (s, obj)), item :: acc)
        in lp (ps, TermPairSet.empty, []) end

      fun bfsReach (gr : G.graph, stepPath : prop_path, includeZero : bool, start : T.term) : T.term list =
        let
          fun bfs ([], [], vis, outRev) = (ignore vis; List.rev outRev)
            | bfs ([], back, vis, outRev) = bfs (List.rev back, [], vis, outRev)
            | bfs (u :: front, back, vis, outRev) =
                let
                  val () = tick ()
                  val nexts = List.map #2 (evalPathPairs (gr, stepPath, SOME u, NONE))
                  val (back', vis', outRev') =
                    List.foldl (fn (v, (bk, vs, orv)) =>
                      if TermSet.member (vs, v) then (bk, vs, orv)
                      else
                        let val vs' = TermSet.add (vs, v)
                        in
                          if TermSet.size vs' > maxRows then
                            RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL path traversal limit exceeded")
                          else (v :: bk, vs', v :: orv)
                        end) (back, vis, outRev) nexts
                in bfs (front, back', vis', outRev') end
        in
          if includeZero then
            bfs ([start], [], TermSet.singleton start, [start])
          else
            let
              val firsts = List.map #2 (evalPathPairs (gr, stepPath, SOME start, NONE))
              val (q0, vis0, out0) =
                List.foldl (fn (v, (q, vs, orv)) =>
                  if TermSet.member (vs, v) then (q, vs, orv)
                  else (v :: q, TermSet.add (vs, v), v :: orv)) ([], TermSet.empty, []) firsts
            in bfs (List.rev q0, [], vis0, out0) end
        end

      and evalPathPairs (gr : G.graph, path : prop_path, sOpt : T.term option, oOpt : T.term option) : (T.term * T.term * binding) list =
        let val () = tick ()
        in
          case path of
            PathPred p =>
              checkPairs (List.map (fn {s, obj, ...} => (s, obj, [])) (G.match gr {s = sOpt, p = SOME p, obj = oOpt}))
          | PathVar v =>
              checkPairs (List.map (fn {s, p, obj} => (s, obj, [(v, p)])) (G.match gr {s = sOpt, p = NONE, obj = oOpt}))
          | PathInv inner =>
              List.map (fn (s, obj, b) => (obj, s, b)) (evalPathPairs (gr, inner, oOpt, sOpt))
          | PathAlt (p1, p2) =>
              checkPairs (evalPathPairs (gr, p1, sOpt, oOpt) @ evalPathPairs (gr, p2, sOpt, oOpt))
          | PathSeq (p1, p2) =>
              let
                val lefts = evalPathPairs (gr, p1, sOpt, NONE)
                val outRev = ref ([] : (T.term * T.term * binding) list)
                val cnt = ref 0
                val () = List.app (fn (s, mid, b1) =>
                  List.app (fn (_, obj, b2) =>
                    (tick ();
                     if compatible (b1, b2) then
                       let val c = !cnt + 1
                       in
                         cnt := c;
                         if c > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL PathSeq limit exceeded")
                         else outRev := (s, obj, mergeB (b1, b2)) :: !outRev
                       end
                     else ())) (evalPathPairs (gr, p2, SOME mid, oOpt))) lefts
              in List.rev (!outRev) end
          | PathZeroOrOne inner =>
              let
                val zeroPairs =
                  case (sOpt, oOpt) of
                    (SOME s, SOME o_) => if T.sameTerm (s, o_) then [(s, o_, [])] else []
                  | (SOME s, NONE) => [(s, s, [])]
                  | (NONE, SOME o_) => [(o_, o_, [])]
                  | (NONE, NONE) => List.map (fn n => (n, n, [])) (allGraphNodes gr)
              in checkPairs (dedupPathPairs (zeroPairs @ evalPathPairs (gr, inner, sOpt, oOpt))) end
          | PathOneOrMore inner =>
              (case (sOpt, oOpt) of
                 (NONE, SOME target) =>
                   let val reached = bfsReach (gr, PathInv inner, false, target)
                   in checkPairs (List.map (fn s => (s, target, [])) reached) end
               | _ =>
                   let
                     val starts = case sOpt of SOME s => [s] | NONE => allGraphNodes gr
                     val outRev = ref ([] : (T.term * T.term * binding) list)
                     val cnt = ref 0
                     val () = List.app (fn start =>
                       let val reached = bfsReach (gr, inner, false, start)
                       in
                         List.app (fn t =>
                           let val ok = case oOpt of NONE => true | SOME want => T.sameTerm (t, want)
                           in
                             if ok then
                               let val c = !cnt + 1
                               in
                                 cnt := c;
                                 if c > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL PathOneOrMore limit exceeded")
                                 else outRev := (start, t, []) :: !outRev
                               end
                             else ()
                           end) reached
                       end) starts
                   in List.rev (!outRev) end)
          | PathZeroOrMore inner =>
              (case (sOpt, oOpt) of
                 (NONE, SOME target) =>
                   let val reached = bfsReach (gr, PathInv inner, true, target)
                   in checkPairs (List.map (fn s => (s, target, [])) reached) end
               | _ =>
                   let
                     val starts = case sOpt of SOME s => [s] | NONE => allGraphNodes gr
                     val outRev = ref ([] : (T.term * T.term * binding) list)
                     val cnt = ref 0
                     val () = List.app (fn start =>
                       let val reached = bfsReach (gr, inner, true, start)
                       in
                         List.app (fn t =>
                           let val ok = case oOpt of NONE => true | SOME want => T.sameTerm (t, want)
                           in
                             if ok then
                               let val c = !cnt + 1
                               in
                                 cnt := c;
                                 if c > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL PathZeroOrMore limit exceeded")
                                 else outRev := (start, t, []) :: !outRev
                               end
                             else ()
                           end) reached
                       end) starts
                   in List.rev (!outRev) end)
          | PathNegSet items =>
              let
                val fwdExcl = List.mapPartial (fn (inv, t) => if inv then NONE else SOME t) items
                val revExcl = List.mapPartial (fn (inv, t) => if inv then SOME t else NONE) items
                val fwd =
                  if null fwdExcl andalso not (null revExcl) then []
                  else List.mapPartial (fn {s, p, obj} =>
                    if List.exists (fn ex => T.sameTerm (p, ex)) fwdExcl then NONE else SOME (s, obj, []))
                    (G.match gr {s = sOpt, p = NONE, obj = oOpt})
                val rev =
                  if null revExcl then []
                  else List.mapPartial (fn {s, p, obj} =>
                    if List.exists (fn ex => T.sameTerm (p, ex)) revExcl then NONE else SOME (obj, s, []))
                    (G.match gr {s = oOpt, p = NONE, obj = sOpt})
              in checkPairs (fwd @ rev) end
        end

      fun evalExprFull (gr : G.graph, b : binding, aggRowsOpt : binding list option, rowSalt : int, e : expr) : T.term option =
        let val () = tick ()
            fun ev x = evalExprFull (gr, b, aggRowsOpt, rowSalt, x)
        in
          case e of
            EVar v => lookup (b, v)
          | ETerm t => SOME t
          | EUn ("!", inner) => Option.map (fn x => T.boolLit (not x)) (Option.mapPartial effectiveBool (ev inner))
          | EUn ("-", inner) =>
              (case ev inner of
                 SOME t => numArith ("-", T.intLit (IntInf.fromInt 0), t)
               | NONE => NONE)
          | EUn ("+", inner) => ev inner
          | EUn _ => NONE
          | EBin ("&&", l, r) =>
              (case (Option.mapPartial effectiveBool (ev l), Option.mapPartial effectiveBool (ev r)) of
                 (SOME false, _) => SOME (T.boolLit false)
               | (_, SOME false) => SOME (T.boolLit false)
               | (SOME true, SOME true) => SOME (T.boolLit true)
               | _ => NONE)
          | EBin ("||", l, r) =>
              (case (Option.mapPartial effectiveBool (ev l), Option.mapPartial effectiveBool (ev r)) of
                 (SOME true, _) => SOME (T.boolLit true)
               | (_, SOME true) => SOME (T.boolLit true)
               | (SOME false, SOME false) => SOME (T.boolLit false)
               | _ => NONE)
          | EBin ("=", l, r) =>
              (case (ev l, ev r) of
                 (SOME tl, SOME tr) => Option.map T.boolLit (rdfEquals (tl, tr))
               | _ => NONE)
          | EBin ("!=", l, r) =>
              (case (ev l, ev r) of
                 (SOME tl, SOME tr) => Option.map (fn x => T.boolLit (not x)) (rdfEquals (tl, tr))
               | _ => NONE)
          | EBin ("<", l, r) =>
              (case (ev l, ev r) of
                 (SOME tl, SOME tr) => Option.map (fn ord => T.boolLit (ord = LESS)) (compareSparqlTerms (tl, tr))
               | _ => NONE)
          | EBin ("<=", l, r) =>
              (case (ev l, ev r) of
                 (SOME tl, SOME tr) => Option.map (fn ord => T.boolLit (ord = LESS orelse ord = EQUAL)) (compareSparqlTerms (tl, tr))
               | _ => NONE)
          | EBin (">", l, r) =>
              (case (ev l, ev r) of
                 (SOME tl, SOME tr) => Option.map (fn ord => T.boolLit (ord = GREATER)) (compareSparqlTerms (tl, tr))
               | _ => NONE)
          | EBin (">=", l, r) =>
              (case (ev l, ev r) of
                 (SOME tl, SOME tr) => Option.map (fn ord => T.boolLit (ord = GREATER orelse ord = EQUAL)) (compareSparqlTerms (tl, tr))
               | _ => NONE)
          | EBin (arith, l, r) =>
              (case (ev l, ev r) of
                 (SOME tl, SOME tr) => numArith (arith, tl, tr)
               | _ => NONE)
          | EIn (neg, target, listEs) =>
              (* W3C SPARQL 1.1 section 17.4.1.9-10 3-valued IN / NOT IN *)
              (case ev target of
                 NONE => NONE
               | SOME tv =>
                   let
                     fun scan ([], sawErr) =
                           if sawErr then NONE
                           else SOME (T.boolLit neg)
                       | scan (le :: rest, sawErr) =
                           (case ev le of
                              NONE => scan (rest, true)
                            | SOME lv =>
                                (case rdfEquals (tv, lv) of
                                   SOME true => SOME (T.boolLit (not neg))
                                 | SOME false => scan (rest, sawErr)
                                 | NONE => scan (rest, true)))
                   in scan (listEs, false) end)
          | EExists (neg, pat) =>
              let val rs = evalPattern (gr, pat, [b])
                  val ok = not (null rs)
              in SOME (T.boolLit (if neg then not ok else ok)) end
          | EAgg a =>
              (case aggRowsOpt of
                 SOME grpRows => evalAgg (gr, grpRows, a)
               | NONE => NONE)
          | ECall (fnName, args) => evalBuiltin (gr, b, aggRowsOpt, rowSalt, fnName, args)
        end

      and evalExpr (gr : G.graph, b : binding, e : expr) : T.term option =
        evalExprFull (gr, b, NONE, 0, e)

      and evalBuiltin (gr : G.graph, b : binding, aggRowsOpt : binding list option, rowSalt : int, fnName : string, args : expr list) : T.term option =
        let fun ev x = evalExprFull (gr, b, aggRowsOpt, rowSalt, x)
        in
        case (fnName, args) of
          ("bound", [EVar v]) => SOME (T.boolLit (Option.isSome (lookup (b, v))))
        | ("if", [cond, tE, fE]) =>
            (case Option.mapPartial effectiveBool (ev cond) of
               SOME true => ev tE
             | SOME false => ev fE
             | NONE => NONE)
        | ("coalesce", xs) =>
            let fun lp [] = NONE | lp (e :: es) = (case ev e of SOME v => SOME v | NONE => lp es)
            in lp xs end
        | ("sameterm", [a, c]) =>
            (case (ev a, ev c) of
               (SOME t1, SOME t2) => SOME (T.boolLit (T.sameTerm (t1, t2)))
             | _ => NONE)
        | ("isiri", [a]) => Option.map (T.boolLit o T.isIri) (ev a)
        | ("isuri", [a]) => Option.map (T.boolLit o T.isIri) (ev a)
        | ("isblank", [a]) => Option.map (T.boolLit o T.isBlank) (ev a)
        | ("isliteral", [a]) => Option.map (T.boolLit o T.isLiteral) (ev a)
        | ("isnumeric", [a]) => Option.map (T.boolLit o isNumericTerm) (ev a)
        | ("istriple", [a]) => Option.map (T.boolLit o T.isTripleTerm) (ev a)
        | ("triple", [sE, pE, oE]) =>
            (case (ev sE, ev pE, ev oE) of
               (SOME sv, SOME pv, SOME ov) =>
                 if T.isWellFormedTriple {profile = T.Rdf1_2, generalized = false} {s = sv, p = pv, obj = ov} then
                   SOME (T.TripleTerm (sv, pv, ov))
                 else NONE
             | _ => NONE)
        | ("subject", [a]) => (case ev a of SOME (T.TripleTerm (s, _, _)) => SOME s | _ => NONE)
        | ("predicate", [a]) => (case ev a of SOME (T.TripleTerm (_, p, _)) => SOME p | _ => NONE)
        | ("object", [a]) => (case ev a of SOME (T.TripleTerm (_, _, o_)) => SOME o_ | _ => NONE)
        | ("str", [a]) => (case ev a of SOME (T.Iri u) => SOME (T.stringLit u) | SOME (T.Literal {lex, ...}) => SOME (T.stringLit lex) | _ => NONE)
        | ("lang", [a]) => (case ev a of SOME (T.Literal {lang = SOME l, ...}) => SOME (T.stringLit l) | SOME (T.Literal _) => SOME (T.stringLit "") | _ => NONE)
        | ("langdir", [a]) => (case ev a of SOME (T.Literal {dir = SOME d, ...}) => SOME (T.stringLit (T.directionToString d)) | SOME (T.Literal _) => SOME (T.stringLit "") | _ => NONE)
        | ("haslang", [a]) => (case ev a of SOME (T.Literal {lang = SOME _, ...}) => SOME (T.boolLit true) | SOME _ => SOME (T.boolLit false) | _ => NONE)
        | ("haslangdir", [a]) => (case ev a of SOME (T.Literal {dir = SOME _, ...}) => SOME (T.boolLit true) | SOME _ => SOME (T.boolLit false) | _ => NONE)
        | ("datatype", [a]) => (case ev a of SOME (T.Literal {datatypeIri, ...}) => SOME (T.Iri datatypeIri) | _ => NONE)
        | ("iri", [a]) =>
            (case ev a of
               SOME (T.Iri u) => SOME (T.Iri u)
             | SOME (T.Literal {lex, datatypeIri, ...}) =>
                 if datatypeIri <> V.xsdString then NONE
                 else
                   ((case #base q of
                       SOME bs => SOME (T.Iri (T.resolveIri {base = bs, refIri = lex}))
                     | NONE => if T.isValidIri lex then SOME (T.Iri lex) else NONE)
                    handle RdfError.Error _ => NONE)
             | _ => NONE)
        | ("uri", [a]) => evalBuiltin (gr, b, aggRowsOpt, rowSalt, "iri", [a])
        | ("bnode", []) => let val k = !bnCtr in bnCtr := k + 1; SOME (T.Blank ("bn" ^ Int.toString k)) end
        | ("bnode", [a]) =>
            (case ev a of
               SOME (T.Literal {lex, datatypeIri, ...}) =>
                 if datatypeIri = V.xsdString then SOME (T.Blank ("bn_" ^ Int.toString rowSalt ^ "_" ^ lex))
                 else NONE
             | _ => NONE)
        | ("strdt", [lexE, dtE]) =>
            (case (ev lexE, ev dtE) of
               (SOME (T.Literal {lex, datatypeIri, lang = NONE, dir = NONE}), SOME (T.Iri dt)) =>
                 if datatypeIri = V.xsdString then (SOME (T.typedLit (lex, dt)) handle RdfError.Error _ => NONE)
                 else NONE
             | _ => NONE)
        | ("strlang", [lexE, lgE]) =>
            (case (ev lexE, ev lgE) of
               (SOME (T.Literal {lex, datatypeIri, lang = NONE, dir = NONE}), SOME (T.Literal {lex = lg, datatypeIri = lgDt, ...})) =>
                 if datatypeIri = V.xsdString andalso lgDt = V.xsdString then
                   (SOME (T.langLit (lex, lg)) handle RdfError.Error _ => NONE)
                 else NONE
             | _ => NONE)
        | ("strlangdir", [lexE, lgE, dE]) =>
            (case (ev lexE, ev lgE, ev dE) of
               (SOME (T.Literal {lex, datatypeIri, lang = NONE, dir = NONE}), SOME (T.Literal {lex = lg, datatypeIri = lgDt, ...}), SOME (T.Literal {lex = ds, datatypeIri = dDt, ...})) =>
                 if datatypeIri = V.xsdString andalso lgDt = V.xsdString andalso dDt = V.xsdString then
                   (case T.parseDirection ds of SOME d => (SOME (T.dirLangLit (lex, lg, d)) handle RdfError.Error _ => NONE) | NONE => NONE)
                 else NONE
             | _ => NONE)
        | ("langmatches", [tE, rE]) =>
            (case (ev tE, ev rE) of
               (SOME (T.Literal {lex = tg, ...}), SOME (T.Literal {lex = rg, ...})) => SOME (T.boolLit (Bcp47.matchBasic {tag = tg, range = rg}))
             | _ => NONE)
        | ("strlen", [a]) =>
            (case ev a of
               SOME (T.Literal {lex, ...}) => SOME (T.intLit (IntInf.fromInt (Utf8.size lex)))
             | _ => NONE)
        | ("ucase", [a]) => (case ev a of SOME (T.Literal {lex, datatypeIri, lang, dir}) => SOME (T.Literal {lex = CaseFold.toUpperString lex, datatypeIri = datatypeIri, lang = lang, dir = dir}) | _ => NONE)
        | ("lcase", [a]) => (case ev a of SOME (T.Literal {lex, datatypeIri, lang, dir}) => SOME (T.Literal {lex = CaseFold.toLowerString lex, datatypeIri = datatypeIri, lang = lang, dir = dir}) | _ => NONE)
        | ("contains", [a, c]) => (case (ev a, ev c) of (SOME (T.Literal {lex = s1, ...}), SOME (T.Literal {lex = s2, ...})) => SOME (T.boolLit (String.isSubstring s2 s1)) | _ => NONE)
        | ("strstarts", [a, c]) => (case (ev a, ev c) of (SOME (T.Literal {lex = s1, ...}), SOME (T.Literal {lex = s2, ...})) => SOME (T.boolLit (String.isPrefix s2 s1)) | _ => NONE)
        | ("strends", [a, c]) => (case (ev a, ev c) of (SOME (T.Literal {lex = s1, ...}), SOME (T.Literal {lex = s2, ...})) => SOME (T.boolLit (String.isSuffix s2 s1)) | _ => NONE)
        | ("encode_for_uri", [a]) => (case ev a of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Uri.encodeForUri lex)) | _ => NONE)
        | ("concat", xs) =>
            let
              val lits = List.mapPartial (fn e => case ev e of SOME (T.Literal lit) => SOME lit | _ => NONE) xs
            in
              if length lits <> length xs then NONE
              else
                let
                  val joined = String.concat (List.map #lex lits)
                in
                  case lits of
                    [] => SOME (T.stringLit "")
                  | first :: rest =>
                      (case (#lang first, #dir first) of
                         (SOME lg, dirOpt) =>
                           if List.all (fn l => Option.map Bcp47.toLower (#lang l) = SOME (Bcp47.toLower lg) andalso #dir l = dirOpt) rest then
                             SOME (T.Literal {lex = joined, datatypeIri = #datatypeIri first, lang = SOME lg, dir = dirOpt})
                           else SOME (T.stringLit joined)
                       | _ => SOME (T.stringLit joined))
                end
            end
        | ("substr", sE :: stE :: rest) =>
            (case (ev sE, Option.mapPartial termToReal (ev stE)) of
               (SOME (T.Literal {lex, datatypeIri, lang, dir}), SOME startR) =>
                 let
                   val cps = Vector.fromList (Utf8.explode lex)
                   val n = Vector.length cps
                   fun takeSlice (fromIdx, cnt) =
                     if fromIdx >= n orelse cnt <= 0 then ""
                     else
                       let val stop = Int.min (n, fromIdx + cnt)
                       in Utf8.implode (List.tabulate (stop - fromIdx, fn k => Vector.sub (cps, fromIdx + k))) end
                   val outOpt : string option =
                     case rest of
                       [lenE] =>
                         (case Option.mapPartial termToReal (ev lenE) of
                            NONE => NONE
                          | SOME lr =>
                              if Real.isNan startR orelse Real.isNan lr
                                 orelse (not (Real.isFinite startR) andalso startR > 0.0)
                                 orelse lr <= 0.0 then SOME ""
                              else if not (Real.isFinite startR) andalso not (Real.isFinite lr) then
                                (* -INF + +INF is NaN -> "" per XPath fn:substring *)
                                SOME ""
                              else
                                let
                                  val rn1 = Real.fromInt (n + 1)
                                  val startF = if Real.isFinite startR then Real.realFloor (startR + 0.5) else startR
                                  val lenF = if Real.isFinite lr then Real.realFloor (lr + 0.5) else lr
                                  val endF = startF + lenF
                                  val from0 =
                                    if startF <= 1.0 then 0
                                    else if startF >= rn1 then n
                                    else Real.round startF - 1
                                  val to0 =
                                    if Real.isNan endF orelse endF <= 1.0 then 0
                                    else if endF >= rn1 then n
                                    else Real.round endF - 1
                                in SOME (takeSlice (from0, Int.max (0, to0 - from0))) end)
                     | [] =>
                         if Real.isNan startR orelse (not (Real.isFinite startR) andalso startR > 0.0) then SOME ""
                         else
                           let
                             val rn1 = Real.fromInt (n + 1)
                             val startF = if Real.isFinite startR then Real.realFloor (startR + 0.5) else startR
                             val from0 =
                               if startF <= 1.0 then 0
                               else if startF >= rn1 then n
                               else Real.round startF - 1
                           in SOME (takeSlice (from0, Int.max (0, n - from0))) end
                     | _ => NONE
                 in Option.map (fn out => T.Literal {lex = out, datatypeIri = datatypeIri, lang = lang, dir = dir}) outOpt end
             | _ => NONE)
        | ("strbefore", [a, c]) =>
            (case (ev a, ev c) of
               (SOME (T.Literal {lex = s, datatypeIri, lang, dir}), SOME (T.Literal {lex = sub, ...})) =>
                 let
                   val sn = String.size s val subn = String.size sub
                   fun find i = if i + subn > sn then NONE else if String.substring (s, i, subn) = sub then SOME i else find (i + 1)
                 in
                   case find 0 of
                     SOME idx => SOME (T.Literal {lex = String.substring (s, 0, idx), datatypeIri = datatypeIri, lang = lang, dir = dir})
                   | NONE => SOME (T.stringLit "")
                 end
             | _ => NONE)
        | ("strafter", [a, c]) =>
            (case (ev a, ev c) of
               (SOME (T.Literal {lex = s, datatypeIri, lang, dir}), SOME (T.Literal {lex = sub, ...})) =>
                 let
                   val sn = String.size s val subn = String.size sub
                   fun find i = if i + subn > sn then NONE else if String.substring (s, i, subn) = sub then SOME i else find (i + 1)
                 in
                   case find 0 of
                     SOME idx => SOME (T.Literal {lex = String.extract (s, idx + subn, NONE), datatypeIri = datatypeIri, lang = lang, dir = dir})
                   | NONE => SOME (T.stringLit "")
                 end
             | _ => NONE)
        | ("regex", sE :: patE :: rest) =>
            (case (ev sE, ev patE) of
               (SOME (T.Literal {lex = s, ...}), SOME (T.Literal {lex = pat, ...})) =>
                 let
                   val flgOpt =
                     case rest of
                       [] => SOME ""
                     | [fE] => (case ev fE of SOME (T.Literal {lex, ...}) => SOME lex | _ => NONE)
                     | _ => NONE
                 in
                   case flgOpt of
                     NONE => NONE
                   | SOME flg =>
                       let
                         val rf : Regex.flags = {
                           dotAll = CharVector.exists (fn c => c = #"s") flg,
                           multiLine = CharVector.exists (fn c => c = #"m") flg,
                           caseInsensitive = CharVector.exists (fn c => c = #"i") flg,
                           ignoreWhitespace = CharVector.exists (fn c => c = #"x") flg,
                           literal = CharVector.exists (fn c => c = #"q") flg
                         }
                         val rxStepCap = Int.min (100000, maxSteps)
                         val rxOpt = SOME (Regex.compile {dialect = Regex.XPath3_1, flags = rf, maxSteps = SOME rxStepCap} pat)
                                     handle Regex.RegexError _ => NONE
                       in
                         case rxOpt of
                           NONE => NONE
                         | SOME rx =>
                             (SOME (T.boolLit (Regex.isMatch (rx, s)))
                              handle Regex.RegexError {code, message, ...} =>
                                if code = "PCRE-STEPS" orelse String.isSubstring "step" (Ascii.toLower message) then
                                  RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-REGEX", message)
                                else NONE)
                       end
                 end
             | _ => NONE)
        | ("replace", sE :: patE :: repE :: rest) =>
            (case (ev sE, ev patE, ev repE) of
               (SOME (T.Literal {lex = s, datatypeIri, lang, dir}), SOME (T.Literal {lex = pat, ...}), SOME (T.Literal {lex = rep, ...})) =>
                 let
                   val flgOpt =
                     case rest of
                       [] => SOME ""
                     | [fE] => (case ev fE of SOME (T.Literal {lex, ...}) => SOME lex | _ => NONE)
                     | _ => NONE
                 in
                   case flgOpt of
                     NONE => NONE
                   | SOME flg =>
                       let
                         val rf : Regex.flags = {
                           dotAll = CharVector.exists (fn c => c = #"s") flg,
                           multiLine = CharVector.exists (fn c => c = #"m") flg,
                           caseInsensitive = CharVector.exists (fn c => c = #"i") flg,
                           ignoreWhitespace = CharVector.exists (fn c => c = #"x") flg,
                           literal = CharVector.exists (fn c => c = #"q") flg
                         }
                         val rxStepCap = Int.min (100000, maxSteps)
                         val rxOpt = SOME (Regex.compile {dialect = Regex.XPath3_1, flags = rf, maxSteps = SOME rxStepCap} pat)
                                     handle Regex.RegexError _ => NONE
                       in
                         case rxOpt of
                           NONE => NONE
                         | SOME rx =>
                             (SOME (T.Literal {lex = Regex.replace (rx, s, rep), datatypeIri = datatypeIri, lang = lang, dir = dir})
                              handle Regex.RegexError {code, message, ...} =>
                                if code = "PCRE-STEPS" orelse String.isSubstring "step" (Ascii.toLower message) then
                                  RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-REGEX", message)
                                else NONE)
                       end
                 end
             | _ => NONE)
        | ("abs", [a]) =>
            (case ev a of
               SOME (t as T.Literal lit) =>
                 (case T.literalToAtomic lit of
                    SOME {value = XdmAtomic.ADecimal d, ...} => SOME (T.decimalLit (XdmDecimal.toString (XdmDecimal.abs d)))
                  | SOME {value = XdmAtomic.AInteger k, ...} => SOME (T.intLit (IntInf.abs k))
                  | _ => Option.map (T.doubleLit o Real.abs) (termToReal t))
             | _ => NONE)
        | ("ceil", [a]) =>
            (case ev a of
               SOME (t as T.Literal lit) =>
                 (case T.literalToAtomic lit of
                    SOME {value = XdmAtomic.ADecimal d, ...} => SOME (T.decimalLit (intInfToXsdStr (XdmDecimal.ceiling d)))
                  | SOME {value = XdmAtomic.AInteger k, ...} => SOME (T.intLit k)
                  | _ => Option.map (fn r => T.doubleLit (if Real.isFinite r then Real.realCeil r else r)) (termToReal t))
             | _ => NONE)
        | ("floor", [a]) =>
            (case ev a of
               SOME (t as T.Literal lit) =>
                 (case T.literalToAtomic lit of
                    SOME {value = XdmAtomic.ADecimal d, ...} => SOME (T.decimalLit (intInfToXsdStr (XdmDecimal.floor d)))
                  | SOME {value = XdmAtomic.AInteger k, ...} => SOME (T.intLit k)
                  | _ => Option.map (fn r => T.doubleLit (if Real.isFinite r then Real.realFloor r else r)) (termToReal t))
             | _ => NONE)
        | ("round", [a]) =>
            (case ev a of
               SOME (t as T.Literal lit) =>
                 (case T.literalToAtomic lit of
                    SOME {value = XdmAtomic.ADecimal d, ...} => SOME (T.decimalLit (XdmDecimal.toString (XdmDecimal.round (d, 0))))
                  | SOME {value = XdmAtomic.AInteger k, ...} => SOME (T.intLit k)
                  | _ =>
                      Option.map (fn r =>
                        if not (Real.isFinite r) then T.doubleLit r
                        else if r >= ~0.5 andalso r < 0.0 then T.doubleLit (~0.0)
                        else T.doubleLit (Real.realFloor (r + 0.5))) (termToReal t))
             | _ => NONE)
        | ("rand", []) => let val (r, next) = Random.real (!rngRef) in rngRef := next; SOME (T.doubleLit r) end
        | ("now", []) => SOME (T.Literal {lex = nowStr, datatypeIri = V.xsdDateTime, lang = NONE, dir = NONE})
        | ("uuid", []) => SOME (T.Iri ("urn:uuid:" ^ nextUuid ()))
        | ("struuid", []) => SOME (T.stringLit (nextUuid ()))
        | ("md5", [a]) => (case ev a of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Md5.digestString lex))) | _ => NONE)
        | ("sha1", [a]) => (case ev a of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Sha1.digestString lex))) | _ => NONE)
        | ("sha256", [a]) => (case ev a of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Sha256.digestString lex))) | _ => NONE)
        | ("sha384", [a]) => (case ev a of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Sha384.digestString lex))) | _ => NONE)
        | ("sha512", [a]) => (case ev a of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Sha512.digestString lex))) | _ => NONE)
        | ("year", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (ev a) of SOME {value = XdmAtomic.ADateTime {year = SOME y, ...}, ...} => SOME (T.intLit y) | SOME {value = XdmAtomic.ADate {year = SOME y, ...}, ...} => SOME (T.intLit y) | _ => NONE)
        | ("month", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (ev a) of SOME {value = XdmAtomic.ADateTime {month = SOME m, ...}, ...} => SOME (T.intLit (IntInf.fromInt m)) | SOME {value = XdmAtomic.ADate {month = SOME m, ...}, ...} => SOME (T.intLit (IntInf.fromInt m)) | _ => NONE)
        | ("day", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (ev a) of SOME {value = XdmAtomic.ADateTime {day = SOME d, ...}, ...} => SOME (T.intLit (IntInf.fromInt d)) | SOME {value = XdmAtomic.ADate {day = SOME d, ...}, ...} => SOME (T.intLit (IntInf.fromInt d)) | _ => NONE)
        | ("hours", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (ev a) of SOME {value = XdmAtomic.ADateTime {hour = SOME h, ...}, ...} => SOME (T.intLit (IntInf.fromInt h)) | _ => NONE)
        | ("minutes", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (ev a) of SOME {value = XdmAtomic.ADateTime {minute = SOME m, ...}, ...} => SOME (T.intLit (IntInf.fromInt m)) | _ => NONE)
        | ("seconds", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (ev a) of SOME {value = XdmAtomic.ADateTime {second = SOME s, ...}, ...} => SOME (T.decimalLit (XdmDecimal.toString s)) | _ => NONE)
        | ("tz", [a]) =>
            (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (ev a) of
               SOME {value = XdmAtomic.ADateTime {tzMinutes = SOME 0, ...}, ...} => SOME (T.stringLit "Z")
             | SOME {value = XdmAtomic.ADateTime {tzMinutes = SOME m, ...}, ...} =>
                 let val sgn = if m < 0 then "-" else "+"
                     val am = Int.abs m
                     fun p2 k = if k < 10 then "0" ^ Int.toString k else Int.toString k
                 in SOME (T.stringLit (sgn ^ p2 (am div 60) ^ ":" ^ p2 (am mod 60))) end
             | SOME {value = XdmAtomic.ADateTime {tzMinutes = NONE, ...}, ...} => SOME (T.stringLit "")
             | _ => NONE)
        | (castIri, [a]) =>
            (* XSD constructor cast xsd:integer(?x), xsd:double(?x), etc. *)
            if String.isPrefix V.nsXsd castIri then
              let val loc = String.extract (castIri, String.size V.nsXsd, NONE)
              in
                case (XdmAtomic.builtinFromName loc, ev a) of
                  (SOME bt, SOME t) =>
                    ((let val srcA = case t of T.Literal lit => Option.getOpt (T.literalToAtomic lit, XdmAtomic.parseLexical (XdmAtomic.String, #lex lit))
                                             | _ => XdmAtomic.parseLexical (XdmAtomic.String, T.lexicalForm t)
                          val casted = XdmAtomic.castBuiltin (srcA, bt)
                      in SOME (T.Literal {lex = XdmAtomic.canonicalString casted, datatypeIri = castIri, lang = NONE, dir = NONE}) end)
                     handle XdmAtomic.CastError _ => NONE)
                | _ => NONE
              end
            else NONE
        | _ => NONE
        end

      and evalBgp (gr : G.graph, tps : triple_pat list, curRows : binding list) : binding list =
        List.foldl (fn ({s, p, obj}, rows) =>
          let
            val outRev = ref ([] : binding list)
            val cnt = ref 0
            val () = List.app (fn b =>
              let
                val sOpt = resolvePatTerm (b, s)
                val oOpt = resolvePatTerm (b, obj)
                val matches = evalPathPairs (gr, p, sOpt, oOpt)
              in
                List.app (fn (ms, mo, pb) =>
                  (tick ();
                   if not (compatible (b, pb)) then ()
                   else
                     let val b0 = mergeB (b, pb)
                     in
                       case bindPatTerm (b0, s, ms) of
                         NONE => ()
                       | SOME b1 =>
                           (case bindPatTerm (b1, obj, mo) of
                              NONE => ()
                            | SOME b2 =>
                                let val c = !cnt + 1
                                in
                                  cnt := c;
                                  if c > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL intermediate result limit exceeded")
                                  else outRev := b2 :: !outRev
                                end)
                     end)) matches
              end) rows
          in List.rev (!outRev) end) curRows tps

      and evalPattern (gr : G.graph, pat : pattern, initRows : binding list) : binding list =
        let val () = tick ()
        in
          case pat of
            PBgp tps => evalBgp (gr, tps, initRows)
          | PJoin (p1, p2) =>
              let val r1 = checkRows (evalPattern (gr, p1, initRows))
              in checkRows (evalPattern (gr, p2, r1)) end
          | PLeftJoin (p1, p2) =>
              let
                val r1 = checkRows (evalPattern (gr, p1, initRows))
                val outRev = ref ([] : binding list)
                val cnt = ref 0
                val () = List.app (fn b =>
                  let
                    val ext = evalPattern (gr, p2, [b])
                    val chosen = if null ext then [b] else ext
                  in
                    List.app (fn row =>
                      let val c = !cnt + 1
                      in
                        cnt := c;
                        if c > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL OPTIONAL result limit exceeded")
                        else outRev := row :: !outRev
                      end) chosen
                  end) r1
              in List.rev (!outRev) end
          | PUnion (p1, p2) =>
              checkRows (evalPattern (gr, p1, initRows) @ evalPattern (gr, p2, initRows))
          | PMinus (p1, p2) =>
              let val r1 = checkRows (evalPattern (gr, p1, initRows))
                  val r2 = checkRows (evalPattern (gr, p2, [[]]))
              in
                List.filter (fn b1 =>
                  not (List.exists (fn b2 =>
                    (tick ();
                     let val shared = List.exists (fn (k, _) => Option.isSome (lookup (b2, k))) b1
                     in shared andalso compatible (b1, b2) end)) r2)) r1
              end
          | PFilter e =>
              List.filter (fn b => Option.mapPartial effectiveBool (evalExpr (gr, b, e)) = SOME true) initRows
          | PBind (e, v) =>
              let
                fun mapWithSalt (_, [], acc) = List.rev acc
                  | mapWithSalt (idx, b :: bs, acc) =
                      let
                        val b' =
                          case evalExprFull (gr, b, NONE, idx, e) of
                            SOME tv => (case lookup (b, v) of NONE => (v, tv) :: b | SOME _ => b)
                          | NONE => b
                      in mapWithSalt (idx + 1, bs, b' :: acc) end
              in mapWithSalt (0, initRows, []) end
          | PGraph (gPt, subP) =>
              let
                val outRev = ref ([] : binding list)
                val cnt = ref 0
                fun addRows rs =
                  List.app (fn r =>
                    let val c = !cnt + 1
                    in
                      cnt := c;
                      if c > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL GRAPH result limit exceeded")
                      else outRev := r :: !outRev
                    end) rs
                val () = List.app (fn b =>
                  case gPt of
                    PTerm gt =>
                      (case G.namedGraph (ds, gt) of SOME ngr => addRows (evalPattern (ngr, subP, [b])) | NONE => ())
                  | PVar gv =>
                      (case lookup (b, gv) of
                         SOME gt => (case G.namedGraph (ds, gt) of SOME ngr => addRows (evalPattern (ngr, subP, [b])) | NONE => ())
                       | NONE =>
                           List.app (fn nm =>
                             let val ngr = Option.valOf (G.namedGraph (ds, nm))
                             in addRows (evalPattern (ngr, subP, [(gv, nm) :: b])) end) (G.namedGraphNames ds))
                  | _ => ()) initRows
              in List.rev (!outRev) end
          | PValues (vars, valRows) =>
              let
                val vBindings = List.map (fn row =>
                  List.mapPartial (fn (v, tOpt) => Option.map (fn t => (v, t)) tOpt) (ListPair.zip (vars, row))) valRows
                val outRev = ref ([] : binding list)
                val cnt = ref 0
                val () = List.app (fn b1 =>
                  List.app (fn b2 =>
                    (tick ();
                     if compatible (b1, b2) then
                       let val c = !cnt + 1
                       in
                         cnt := c;
                         if c > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL VALUES join limit exceeded")
                         else outRev := mergeB (b1, b2) :: !outRev
                       end
                     else ())) vBindings) initRows
              in List.rev (!outRev) end
          | PSubSelect sb =>
              let
                val (_, subRows) = evalSelectBody (gr, sb)
                val outRev = ref ([] : binding list)
                val cnt = ref 0
                val () = List.app (fn b1 =>
                  List.app (fn b2 =>
                    (tick ();
                     if compatible (b1, b2) then
                       let val c = !cnt + 1
                       in
                         cnt := c;
                         if c > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL subquery join limit exceeded")
                         else outRev := mergeB (b1, b2) :: !outRev
                       end
                     else ())) subRows) initRows
              in List.rev (!outRev) end
          | PService {silent, endpoint, rawQuery} =>
              (case #serviceExecutor opts of
                 NONE => if silent then initRows else RdfError.fail (RdfError.SparqlError, "RDF-SPARQL-SVC", "no serviceExecutor configured for SERVICE")
               | SOME exec =>
                   let
                     val outRev = ref ([] : binding list)
                     val cnt = ref 0
                     val () = List.app (fn b =>
                       case resolvePatTerm (b, endpoint) of
                         SOME (T.Iri ep) =>
                           let val remoteRows = (exec {endpoint = ep, query = rawQuery}) handle ex => if silent then [[]] else raise ex
                           in
                             List.app (fn rb =>
                               (tick ();
                                if compatible (b, rb) then
                                  let val c = !cnt + 1
                                  in
                                    cnt := c;
                                    if c > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL SERVICE join limit exceeded")
                                    else outRev := mergeB (b, rb) :: !outRev
                                  end
                                else ())) remoteRows
                           end
                       | _ => if silent then outRev := b :: !outRev else ()) initRows
                   in List.rev (!outRev) end)
        end

      and evalAgg (gr : G.graph, rows : binding list, {name, distinct, arg, sep} : {name : string, distinct : bool, arg : expr option, sep : string option}) : T.term option =
        let
          val rawVals =
            case arg of
              NONE => List.map (fn _ => T.intLit (IntInf.fromInt 1)) rows
            | SOME e => List.mapPartial (fn b => evalExpr (gr, b, e)) rows
          val vals =
            if not distinct then rawVals
            else
              let fun ded ([], _, acc) = List.rev acc
                    | ded (x :: xs, seen, acc) =
                        if TermSet.member (seen, x) then ded (xs, seen, acc)
                        else ded (xs, TermSet.add (seen, x), x :: acc)
              in ded (rawVals, TermSet.empty, []) end
          fun sumNums xs =
            case xs of
              [] => SOME (T.intLit (IntInf.fromInt 0))
            | x :: rest =>
                if not (isNumericTerm x) then NONE
                else List.foldl (fn (v, accOpt) => Option.mapPartial (fn a => numArith ("+", a, v)) accOpt) (SOME x) rest
        in
          case name of
            "count" => SOME (T.intLit (IntInf.fromInt (length vals)))
          | "sum" => sumNums vals
          | "avg" =>
              (case vals of
                 [] => SOME (T.intLit (IntInf.fromInt 0))
               | _ =>
                   Option.mapPartial (fn s => numArith ("/", s, T.intLit (IntInf.fromInt (length vals)))) (sumNums vals))
          | "min" =>
              (case vals of
                 [] => NONE
               | x :: xs => SOME (List.foldl (fn (v, m) => if sparqlOrderTerm (v, m) = LESS then v else m) x xs))
          | "max" =>
              (case vals of
                 [] => NONE
               | x :: xs => SOME (List.foldl (fn (v, m) => if sparqlOrderTerm (v, m) = GREATER then v else m) x xs))
          | "group_concat" =>
              SOME (T.stringLit (String.concatWith (Option.getOpt (sep, " ")) (List.map T.lexicalForm vals)))
          | "sample" => (case vals of x :: _ => SOME x | [] => NONE)
          | _ => NONE
        end

      and evalSelectBody (activeGr : G.graph, sb : select_body) : string list * binding list =
        let
          val rawRows = evalPattern (activeGr, #wherePat sb, [[]])
          (* Strip internal blank-node bindings "__b:..." *)
          fun cleanB (b : binding) = List.filter (fn (k, _) => not (String.isPrefix "__b:" k)) b
          val cleaned = List.map cleanB rawRows

          (* Detect whether aggregation is active *)
          fun exprHasAgg (EAgg _) = true
            | exprHasAgg (EBin (_, l, r)) = exprHasAgg l orelse exprHasAgg r
            | exprHasAgg (EUn (_, x)) = exprHasAgg x
            | exprHasAgg (EIn (_, x, xs)) = exprHasAgg x orelse List.exists exprHasAgg xs
            | exprHasAgg (ECall (_, xs)) = List.exists exprHasAgg xs
            | exprHasAgg _ = false
          val hasAgg = not (null (#groupBy sb)) orelse Option.isSome (#having sb)
                       orelse List.exists (fn SelAs (e, _) => exprHasAgg e | _ => false) (#items sb)
                       orelse List.exists (fn (_, e) => exprHasAgg e) (#orderBy sb)

          (* Each entry before ORDER BY/Project carries (rowBinding, aggRowsOpt) *)
          val extendedRows : (binding * binding list option) list =
            if not hasAgg then
              let
                fun extendOne (idx, r) =
                  let
                    val rExt =
                      List.foldl (fn (it, acc) =>
                        case it of
                          SelVar _ => acc
                        | SelAs (e, v) =>
                            (case evalExprFull (activeGr, acc, NONE, idx, e) of
                               SOME tv => (v, tv) :: List.filter (fn (k, _) => k <> v) acc
                             | NONE => acc)) r (#items sb)
                  in (rExt, NONE) end
                fun lp (_, [], acc) = List.rev acc
                  | lp (idx, r :: rs, acc) = lp (idx + 1, rs, extendOne (idx, r) :: acc)
              in lp (0, cleaned, []) end
            else
              let
                fun keyOf b = List.map (fn ge => evalExpr (activeGr, b, ge)) (#groupBy sb)
                val groups : (T.term option list * binding list) list =
                  if null cleaned andalso null (#groupBy sb) then [([], [])]
                  else
                    let
                      val (_, orderRev, grpMap) =
                        List.foldl (fn (r, (idx, ordR, m)) =>
                          let val k = keyOf r
                          in
                            case TermOptListMap.find (m, k) of
                              SOME rsRev => (idx + 1, ordR, TermOptListMap.insert (m, k, r :: rsRev))
                            | NONE => (idx + 1, k :: ordR, TermOptListMap.insert (m, k, [r]))
                          end) (0, [], TermOptListMap.empty) cleaned
                    in
                      List.map (fn k => (k, List.rev (Option.getOpt (TermOptListMap.find (grpMap, k), [])))) (List.rev orderRev)
                    end
                val filtered =
                  case #having sb of
                    NONE => groups
                  | SOME he =>
                      List.filter (fn (_, grs) =>
                        let val rep = case grs of r0 :: _ => r0 | [] => []
                        in Option.mapPartial effectiveBool (evalExprFull (activeGr, rep, SOME grs, 0, he)) = SOME true end) groups
                fun buildGroupRow (idx, (_, grs)) =
                  let
                    val rep = case grs of r0 :: _ => r0 | [] => []
                    val outB =
                      List.foldl (fn (it, acc) =>
                        case it of
                          SelVar v => (case lookup (rep, v) of SOME tv => (v, tv) :: acc | NONE => acc)
                        | SelAs (e, v) =>
                            (case evalExprFull (activeGr, rep, SOME grs, idx, e) of
                               SOME tv => (v, tv) :: acc
                             | NONE => acc)) [] (#items sb)
                  in (outB, SOME grs) end
                fun lp (_, [], acc) = List.rev acc
                  | lp (idx, g :: gs, acc) = lp (idx + 1, gs, buildGroupRow (idx, g) :: acc)
              in lp (0, filtered, []) end

          (* ORDER BY (W3C SPARQL 1.1 section 15.1: unbound < Blank < IRI < Literal < TripleTerm) *)
          val ordered : binding list =
            if null (#orderBy sb) then List.map #1 extendedRows
            else
              let
                fun cmpTermOpt (NONE, NONE) = EQUAL
                  | cmpTermOpt (NONE, SOME _) = LESS
                  | cmpTermOpt (SOME _, NONE) = GREATER
                  | cmpTermOpt (SOME a, SOME c) = sparqlOrderTerm (a, c)
                fun cmpRow ((r1, agg1), (r2, agg2)) =
                  let
                    fun lp [] = EQUAL
                      | lp ((isDesc, e) :: rest) =
                          let val ord = cmpTermOpt (evalExprFull (activeGr, r1, agg1, 0, e), evalExprFull (activeGr, r2, agg2, 0, e))
                              val eff = if isDesc then (case ord of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) else ord
                          in case eff of EQUAL => lp rest | other => other end
                  in lp (#orderBy sb) end
              in List.map #1 (ListSort.sort cmpRow extendedRows) end

          (* Projection *)
          val projVars : string list =
            if #star sb then
              let
                fun collect [] acc = List.rev acc
                  | collect (b :: bs) acc =
                      collect bs (List.foldl (fn ((k, _), a) => if List.exists (fn x => x = k) a then a else k :: a) acc b)
              in collect ordered [] end
            else List.map (fn SelVar v => v | SelAs (_, v) => v) (#items sb)

          val projected =
            if #star sb then ordered
            else
              List.map (fn r =>
                List.mapPartial (fn v => Option.map (fn tv => (v, tv)) (lookup (r, v))) projVars) ordered

          (* DISTINCT / REDUCED in O(R log R) *)
          val deduped =
            if #distinct sb orelse #reduced sb then
              let
                fun rowKey r = List.map (fn v => lookup (r, v)) projVars
                fun lp ([], _, acc) = List.rev acc
                  | lp (r :: rs, seen, acc) =
                      let val k = rowKey r
                      in
                        if TermOptListSet.member (seen, k) then lp (rs, seen, acc)
                        else lp (rs, TermOptListSet.add (seen, k), r :: acc)
                      end
              in lp (projected, TermOptListSet.empty, []) end
            else projected

          (* OFFSET / LIMIT *)
          val afterOff =
            case #offset sb of
              NONE => deduped
            | SOME off => if off >= length deduped then [] else List.drop (deduped, off)
          val finalRows =
            case #limit sb of
              NONE => afterOff
            | SOME lim => List.take (afterOff, Int.min (lim, length afterOff))
        in (projVars, finalRows) end
    in
      case #form q of
        QSelect sb =>
          let val (vs, rs) = evalSelectBody (G.defaultGraph ds, sb)
          in SelectResult {vars = vs, rows = rs} end
      | QAsk pat =>
          AskResult (not (null (evalPattern (G.defaultGraph ds, pat, [[]]))))
      | QConstruct {template, body} =>
          let
            val (_, rows) = evalSelectBody (G.defaultGraph ds, body)
            val bIdx = ref 0
            val outTsRev = ref ([] : T.triple list)
            val outCnt = ref 0
            fun instTerm (b, bMapRef, pt) =
              case pt of
                PTerm t => SOME t
              | PVar v => lookup (b, v)
              | PBlank id =>
                  (case List.find (fn (k, _) => k = id) (!bMapRef) of
                     SOME (_, bn) => SOME bn
                   | NONE =>
                       let val k = !bIdx
                           val () = bIdx := k + 1
                           val bn = T.Blank ("c" ^ Int.toString k)
                       in bMapRef := (id, bn) :: !bMapRef; SOME bn end)
              | PTriple (s, p, obj) =>
                  (case (instTerm (b, bMapRef, s), instTerm (b, bMapRef, p), instTerm (b, bMapRef, obj)) of
                     (SOME sv, SOME pv, SOME ov) => SOME (T.TripleTerm (sv, pv, ov))
                   | _ => NONE)
            val () = List.app (fn row =>
              let val bMap = ref ([] : (string * T.term) list)
              in
                List.app (fn {s, p, obj} =>
                  (tick ();
                   let val pOpt = case p of PathPred t => SOME t | PathVar v => lookup (row, v) | _ => NONE
                   in
                     case (instTerm (row, bMap, s), pOpt, instTerm (row, bMap, obj)) of
                       (SOME sv, SOME pv, SOME ov) =>
                         let val tr = {s = sv, p = pv, obj = ov}
                         in
                           if T.isWellFormedTriple {profile = T.Rdf1_2, generalized = false} tr then
                             let val c = !outCnt + 1
                             in
                               outCnt := c;
                               if c > maxTriples then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-MAXT", "CONSTRUCT exceeded maxTriples")
                               else outTsRev := tr :: !outTsRev
                             end
                           else ()
                         end
                     | _ => ()
                   end)) template
              end) rows
          in GraphResult (G.fromTriples (List.rev (!outTsRev))) end
      | QDescribe {targets, whereOpt} =>
          let
            val defG = G.defaultGraph ds
            val nodes =
              case whereOpt of
                NONE => List.mapPartial (fn PTerm t => SOME t | _ => NONE) targets
              | SOME wp =>
                  let val rows = evalPattern (defG, wp, [[]])
                  in
                    if null targets then List.concat (List.map (List.map #2) rows)
                    else List.concat (List.map (fn r => List.mapPartial (fn PTerm t => SOME t | PVar v => lookup (r, v) | _ => NONE) targets) rows)
                  end
            (* Concise Bounded Description (CBD) with O(log V) visited set and step/triple cap *)
            fun cbd ([], _, acc) = acc
              | cbd (u :: us, vis, acc) =
                  if TermSet.member (vis, u) then cbd (us, vis, acc)
                  else
                    let
                      val () = tick ()
                      val outTs = G.match defG {s = SOME u, p = NONE, obj = NONE}
                      val acc' = G.addAll (outTs, acc)
                      val () =
                        if G.size acc' > maxTriples then
                          RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-MAXT", "DESCRIBE exceeded maxTriples")
                        else ()
                      val nextBlanks = List.mapPartial (fn {obj, ...} => if T.isBlank obj then SOME obj else NONE) outTs
                    in cbd (nextBlanks @ us, TermSet.add (vis, u), acc') end
          in GraphResult (cbd (nodes, TermSet.empty, G.empty)) end
    end

  fun query opts ds s = evalQuery opts ds (parseQuery opts s)
  fun queryGraph opts g s = query opts (G.fromGraph g) s

  (* ---- SPARQL Update Evaluator ---- *)

  fun evalUpdate (opts : eval_options) (ds0 : G.dataset) (u : update) : G.dataset =
    let
      fun graphOf (ds, GrDefault) = G.defaultGraph ds
        | graphOf (ds, GrIri iri) = Option.getOpt (G.namedGraph (ds, T.Iri iri), G.empty)
        | graphOf (ds, _) = G.unionGraph ds
      fun applyOp (op1, ds) =
        case op1 of
          UInsertData qs => G.addQuads (qs, ds)
        | UDeleteData qs => List.foldl G.removeQuad ds qs
        | UClear {target, ...} =>
            (case target of
               GrDefault => G.withDefaultGraph (G.empty, ds)
             | GrNamed => G.fromGraph (G.defaultGraph ds)
             | GrAll => G.emptyDataset
             | GrIri iri => G.withNamedGraph (T.Iri iri, G.empty, ds))
        | UDrop {target, ...} =>
            (case target of
               GrDefault => G.withDefaultGraph (G.empty, ds)
             | GrNamed => G.fromGraph (G.defaultGraph ds)
             | GrAll => G.emptyDataset
             | GrIri iri => G.removeNamedGraph (T.Iri iri, ds))
        | UCreate {graphIri, ...} =>
            if Option.isSome (G.namedGraph (ds, T.Iri graphIri)) then ds
            else G.withNamedGraph (T.Iri graphIri, G.empty, ds)
        | UCopy {src, dst, ...} =>
            let val sg = graphOf (ds, src)
            in case dst of GrDefault => G.withDefaultGraph (sg, ds) | GrIri iri => G.withNamedGraph (T.Iri iri, sg, ds) | _ => ds end
        | UAdd {src, dst, ...} =>
            let val sg = graphOf (ds, src)
            in case dst of
                 GrDefault => G.withDefaultGraph (G.union (G.defaultGraph ds, sg), ds)
               | GrIri iri => G.withNamedGraph (T.Iri iri, G.union (Option.getOpt (G.namedGraph (ds, T.Iri iri), G.empty), sg), ds)
               | _ => ds end
        | UMove {src, dst, ...} =>
            let val ds1 = applyOp (UCopy {silent = true, src = src, dst = dst}, ds)
            in if src = dst then ds1 else applyOp (UDrop {silent = true, target = src}, ds1) end
        | UModify {withGraph, deleteQuads, insertQuads, wherePat} =>
            let
              val effPat = case withGraph of SOME wg => PGraph (PTerm (T.Iri wg), wherePat) | NONE => wherePat
              val selQ : query = {
                base = #base u, prefixes = #prefixes u, fromGraphs = [], fromNamed = [],
                form = QSelect {distinct = false, reduced = false, star = true, items = [], wherePat = effPat, groupBy = [], having = NONE, orderBy = [], limit = NONE, offset = NONE}
              }
              val rows = case evalQuery opts ds selQ of SelectResult {rows, ...} => rows | _ => []
              val bIdx = ref 0
              fun inst (r, bm, PTriple (s, p, obj)) =
                    (case (inst (r, bm, s), inst (r, bm, p), inst (r, bm, obj)) of (SOME a, SOME c, SOME d) => SOME (T.TripleTerm (a, c, d)) | _ => NONE)
                | inst (_, _, PTerm t) = SOME t
                | inst (r, _, PVar v) = lookup (r, v)
                | inst (_, bm, PBlank id) =
                    (case List.find (fn (k, _) => k = id) (!bm) of
                       SOME (_, bn) => SOME bn
                     | NONE => let val k = !bIdx val () = bIdx := k + 1 val bn = T.Blank ("u" ^ Int.toString k) in bm := (id, bn) :: !bm; SOME bn end)
              val maxT = #maxTriples (#limits opts)
              fun instantiateAll (checkCap : bool) qTmpls =
                let
                  val outRev = ref ([] : T.quad list)
                  val cnt = ref 0
                  val () = List.app (fn row =>
                    let val bm = ref []
                    in
                      List.app (fn (s, p, obj, gOpt) =>
                        let
                          val gn =
                            case (gOpt, withGraph) of
                              (SOME gt, _) => Option.map T.NamedGraph (inst (row, bm, gt))
                            | (NONE, SOME wg) => SOME (T.NamedGraph (T.Iri wg))
                            | (NONE, NONE) => SOME T.DefaultGraph
                        in
                          case (inst (row, bm, s), inst (row, bm, p), inst (row, bm, obj), gn) of
                            (SOME sv, SOME pv, SOME ov, SOME gv) =>
                              let val q = {s = sv, p = pv, obj = ov, g = gv}
                              in
                                if T.isWellFormedQuad {profile = T.Rdf1_2, generalized = false} q then
                                  let val c = !cnt + 1
                                  in
                                    cnt := c;
                                    if checkCap andalso c > maxT then
                                      RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-MAXT", "SPARQL Update exceeded maxTriples")
                                    else outRev := q :: !outRev
                                  end
                                else ()
                              end
                          | _ => ()
                        end) qTmpls
                    end) rows
                in List.rev (!outRev) end
              val dsAfterDel = List.foldl G.removeQuad ds (instantiateAll false deleteQuads)
            in G.addQuads (instantiateAll true insertQuads, dsAfterDel) end
    in List.foldl applyOp ds0 (#ops u) end

  fun executeUpdate opts ds s = evalUpdate opts ds (parseUpdate opts s)

  (* ---- W3C SPARQL Query Results Formats (JSON, XML, CSV, TSV) ---- *)

  fun termToJson (t : T.term) : J.value =
    case t of
      T.Iri u => J.Object [("type", J.String "uri"), ("value", J.String u)]
    | T.Blank id => J.Object [("type", J.String "bnode"), ("value", J.String id)]
    | T.Literal {lex, datatypeIri, lang, dir} =>
        J.Object (
          [("type", J.String "literal"), ("value", J.String lex)]
          @ (case lang of SOME l => [("xml:lang", J.String l)] | NONE => [])
          @ (case dir of SOME d => [("its:dir", J.String (T.directionToString d))] | NONE => [])
          @ (if Option.isSome lang orelse datatypeIri = V.xsdString then [] else [("datatype", J.String datatypeIri)])
        )
    | T.TripleTerm (s, p, obj) =>
        J.Object [("type", J.String "triple"), ("value", J.Object [("subject", termToJson s), ("predicate", termToJson p), ("object", termToJson obj)])]

  fun jsonToTerm (J.Object fs) : T.term option =
        let
          fun gS k = case List.find (fn (fk, _) => fk = k) fs of SOME (_, J.String s) => SOME s | _ => NONE
        in
          case gS "type" of
            SOME "uri" => Option.map T.Iri (gS "value")
          | SOME "bnode" => Option.map T.Blank (gS "value")
          | SOME "literal" =>
              (case (gS "value", gS "xml:lang", gS "its:dir", gS "datatype") of
                 (SOME lex, SOME lg, SOME ds, _) => Option.map (fn d => T.dirLangLit (lex, lg, d)) (T.parseDirection ds)
               | (SOME lex, SOME lg, NONE, _) => SOME (T.langLit (lex, lg))
               | (SOME lex, NONE, _, SOME dt) => SOME (T.Literal {lex = lex, datatypeIri = dt, lang = NONE, dir = NONE})
               | (SOME lex, NONE, _, NONE) => SOME (T.stringLit lex)
               | _ => NONE)
          | SOME "triple" =>
              (case List.find (fn (fk, _) => fk = "value") fs of
                 SOME (_, J.Object tfs) =>
                   let fun gT k = Option.mapPartial jsonToTerm (Option.map #2 (List.find (fn (fk, _) => fk = k) tfs))
                   in case (gT "subject", gT "predicate", gT "object") of (SOME s, SOME p, SOME obj) => SOME (T.TripleTerm (s, p, obj)) | _ => NONE end
               | _ => NONE)
          | _ => NONE
        end
    | jsonToTerm _ = NONE

  fun toJsonResults (res : query_result) : string =
    case res of
      AskResult b => J.encode (J.Object [("head", J.Object []), ("boolean", J.Bool b)])
    | SelectResult {vars, rows} =>
        J.encode (J.Object [
          ("head", J.Object [("vars", J.Array (List.map J.String vars))]),
          ("results", J.Object [("bindings", J.Array (List.map (fn r => J.Object (List.map (fn (k, v) => (k, termToJson v)) r)) rows))])
        ])
    | GraphResult _ => RdfError.fail (RdfError.SparqlError, "RDF-SPARQL-RES", "GraphResult cannot be serialized as SPARQL JSON results")

  fun parseJsonResults (s : string) : query_result =
    let
      val jv = J.decode s handle JsonPos.JsonError e => RdfError.fail (RdfError.SparqlError, "RDF-SPARQL-JSON", #message e)
    in
      case jv of
        J.Object fs =>
          (case List.find (fn (k, _) => k = "boolean") fs of
             SOME (_, J.Bool b) => AskResult b
           | _ =>
               let
                 val vars =
                   case List.find (fn (k, _) => k = "head") fs of
                     SOME (_, J.Object hfs) =>
                       (case List.find (fn (k, _) => k = "vars") hfs of
                          SOME (_, J.Array xs) => List.mapPartial (fn J.String v => SOME v | _ => NONE) xs
                        | _ => [])
                   | _ => []
                 val rows =
                   case List.find (fn (k, _) => k = "results") fs of
                     SOME (_, J.Object rfs) =>
                       (case List.find (fn (k, _) => k = "bindings") rfs of
                          SOME (_, J.Array bs) =>
                            List.map (fn J.Object bfs => List.mapPartial (fn (k, tv) => Option.map (fn t => (k, t)) (jsonToTerm tv)) bfs | _ => []) bs
                        | _ => [])
                   | _ => []
               in SelectResult {vars = vars, rows = rows} end)
      | _ => RdfError.fail (RdfError.SparqlError, "RDF-SPARQL-JSON", "expected JSON object")
    end

  val sparqlXmlNs = "http://www.w3.org/2005/sparql-results#"

  fun toXmlResults (res : query_result) : string =
    let
      val ns = XmlBuild.ns {prefix = NONE, uri = sparqlXmlNs}
      val itsNs = XmlBuild.ns {prefix = SOME "its", uri = V.nsIts}
      val hasDirRef = ref false
      fun termEl (t : T.term) : Xml.node =
        case t of
          T.Iri u => #node ns "uri" [] [XmlBuild.txt u]
        | T.Blank id => #node ns "bnode" [] [XmlBuild.txt id]
        | T.Literal {lex, datatypeIri, lang, dir} =>
            let val attrs =
                  (case lang of SOME l => [XmlBuild.xmlLang l] | NONE => [])
                  @ (case dir of SOME d => (hasDirRef := true; [#attr itsNs ("dir", T.directionToString d)]) | NONE => [])
                  @ (if Option.isSome lang orelse datatypeIri = V.xsdString then [] else [XmlBuild.attr ("datatype", datatypeIri)])
            in #node ns "literal" attrs [XmlBuild.txt lex] end
        | T.TripleTerm (s, p, obj) =>
            #node ns "triple" [] [
              #node ns "subject" [] [termEl s],
              #node ns "predicate" [] [termEl p],
              #node ns "object" [] [termEl obj]
            ]
    in
      case res of
        AskResult b =>
          Xml.toString (XmlBuild.doc (#el ns "sparql" [#decl ns] [
            #node ns "head" [] [],
            #node ns "boolean" [] [XmlBuild.txt (if b then "true" else "false")]
          ]))
      | SelectResult {vars, rows} =>
          let
            val rowEls = List.map (fn r =>
              #node ns "result" [] (List.map (fn (k, tv) => #node ns "binding" [XmlBuild.attr ("name", k)] [termEl tv]) r)) rows
            val rootDecls = if !hasDirRef then [#decl ns, #decl itsNs] else [#decl ns]
          in
            Xml.toString (XmlBuild.doc (#el ns "sparql" rootDecls [
              #node ns "head" [] (List.map (fn v => #node ns "variable" [XmlBuild.attr ("name", v)] []) vars),
              #node ns "results" [] rowEls
            ]))
          end
      | GraphResult _ => RdfError.fail (RdfError.SparqlError, "RDF-SPARQL-RES", "GraphResult cannot be serialized as SPARQL XML results")
    end

  fun parseXmlResults (s : string) : query_result =
    let
      val doc = Xml.parse s handle XmlPos.XmlError {message, ...} => RdfError.fail (RdfError.SparqlError, "RDF-SPARQL-XML", message)
      val root = #root doc
      fun parseTermEl (el : Xml.element) : T.term option =
        case #localName (#name el) of
          "uri" => SOME (T.Iri (Xml.textContent el))
        | "bnode" => SOME (T.Blank (Xml.textContent el))
        | "literal" =>
            let val lex = Xml.textContent el
                val lg = Xml.attrValQ (el, {uri = SOME XmlName.xmlNamespace, localName = "lang"})
                val dirOpt = Option.mapPartial T.parseDirection (Xml.attrValQ (el, {uri = SOME V.nsIts, localName = "dir"}))
                val dt = Xml.attrVal (el, "datatype")
            in
              case (lg, dirOpt, dt) of
                (SOME l, SOME d, _) => (SOME (T.dirLangLit (lex, l, d)) handle RdfError.Error _ => NONE)
              | (SOME l, NONE, _) => (SOME (T.langLit (lex, l)) handle RdfError.Error _ => NONE)
              | (NONE, _, SOME d) => SOME (T.Literal {lex = lex, datatypeIri = d, lang = NONE, dir = NONE})
              | _ => SOME (T.stringLit lex)
            end
        | "triple" =>
            let
              fun subTerm nm =
                case Xml.findChild (el, {uri = SOME sparqlXmlNs, localName = nm}) of
                  SOME c => (case Xml.childElements c of child :: _ => parseTermEl child | [] => NONE)
                | NONE => NONE
            in
              case (subTerm "subject", subTerm "predicate", subTerm "object") of
                (SOME s, SOME p, SOME obj) => SOME (T.TripleTerm (s, p, obj))
              | _ => NONE
            end
        | _ => NONE
    in
      case Xml.findChild (root, {uri = SOME sparqlXmlNs, localName = "boolean"}) of
        SOME bEl => AskResult (Ascii.trim (Xml.textContent bEl) = "true")
      | NONE =>
          let
            val vars =
              case Xml.findChild (root, {uri = SOME sparqlXmlNs, localName = "head"}) of
                SOME hEl => List.mapPartial (fn e => Xml.attrVal (e, "name")) (Xml.findChildren (hEl, {uri = SOME sparqlXmlNs, localName = "variable"}))
              | NONE => []
            val rows =
              case Xml.findChild (root, {uri = SOME sparqlXmlNs, localName = "results"}) of
                SOME rEl =>
                  List.map (fn resEl =>
                    List.mapPartial (fn bEl =>
                      case (Xml.attrVal (bEl, "name"), Xml.childElements bEl) of
                        (SOME nm, c :: _) => Option.map (fn t => (nm, t)) (parseTermEl c)
                      | _ => NONE) (Xml.findChildren (resEl, {uri = SOME sparqlXmlNs, localName = "binding"})))
                    (Xml.findChildren (rEl, {uri = SOME sparqlXmlNs, localName = "result"}))
              | NONE => []
          in SelectResult {vars = vars, rows = rows} end
    end

  fun toCsvResults (SelectResult {vars, rows}) : string =
        let
          val tbl : Csv.table = {
            headers = Vector.fromList vars,
            rows = Vector.fromList (List.map (fn r =>
              Vector.fromList (List.map (fn v =>
                case lookup (r, v) of
                  NONE => ""
                | SOME t => T.lexicalForm t) vars)) rows)
          }
        in
          Csv.toString Csv.defaultOptions tbl
        end
    | toCsvResults (AskResult b) =
        Csv.toString Csv.defaultOptions {
          headers = Vector.fromList ["boolean"],
          rows = Vector.fromList [Vector.fromList [if b then "true" else "false"]]
        }
    | toCsvResults _ = RdfError.fail (RdfError.SparqlError, "RDF-SPARQL-CSV", "GraphResult cannot be serialized as CSV")

  fun toTsvResults (SelectResult {vars, rows}) : string =
        let
          val hdr = String.concatWith "\t" (List.map (fn v => "?" ^ v) vars) ^ "\n"
          val lines = List.map (fn r =>
            String.concatWith "\t" (List.map (fn v =>
              case lookup (r, v) of NONE => "" | SOME t => RdfCanon.formatCanonicalTerm t) vars) ^ "\n") rows
        in hdr ^ String.concat lines end
    | toTsvResults (AskResult b) = "?boolean\n" ^ (if b then "true" else "false") ^ "\n"
    | toTsvResults _ = RdfError.fail (RdfError.SparqlError, "RDF-SPARQL-TSV", "GraphResult cannot be serialized as TSV")
end
