(* W3C SPARQL 1.1 and SPARQL 1.2 Query Language, Update Language, and
   JSON / XML / CSV / TSV Query Results Formats (docs/plans/lib/rdf.md, M10).

   Implements: RDF_SPARQL *)
structure RdfSparql :> RDF_SPARQL =
struct
  structure T = RdfTerm
  structure G = RdfGraph
  structure V = RdfVocab
  structure J = Json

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
    in lp (k, 0) end

  fun parseIriRef (st : pstate) : string =
    let
      val () = expectChar (st, #"<")
      fun lp acc =
        if eof st then failS (st, "RDF-SPARQL-IRI", "unterminated IRIREF")
        else
          let val c = advance st
          in
            if c = #">" then String.concat (List.rev acc)
            else if c = #"\\" then
              let val ec = advance st
                  val cp = if ec = #"u" then readHexU (st, 4) else if ec = #"U" then readHexU (st, 8) else failS (st, "RDF-SPARQL-IRI", "bad escape")
              in lp (Utf8.encode cp :: acc) end
            else lp (String.str c :: acc)
          end
      val raw = lp []
    in
      if T.isValidIri raw then raw
      else case !(#base st) of
        SOME b => T.resolveIri {base = b, refIri = raw}
      | NONE => raw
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

  fun parsePrefixedIri (st : pstate) : string =
    let
      val () = skipWs st
    in
      if not (eof st) andalso peek st = #"<" then parseIriRef st
      else
        let
          val pfx = parseIdent st
          val () = if eof st orelse advance st <> #":" then failS (st, "RDF-SPARQL-PFX", "expected ':' in prefixed name") else ()
          val locStart = !(#pos st)
          fun scanLoc () =
            if eof st then ()
            else
              let val c = peek st
              in
                if Ascii.isAlphaNum c orelse c = #"_" orelse c = #"-" orelse c = #"%" then (ignore (advance st); scanLoc ())
                else if c = #"\\" then (advanceN (st, 2); scanLoc ())
                else if c = #"." then
                  (case peekAt (st, 1) of
                     SOME nc => if Ascii.isAlphaNum nc orelse nc = #"_" orelse nc = #"-" then (ignore (advance st); scanLoc ()) else ()
                   | NONE => ())
                else ()
              end
          val () = scanLoc ()
          val loc = String.substring (#src st, locStart, !(#pos st) - locStart)
        in
          case List.find (fn (k, _) => k = pfx) (!(#prefixes st)) of
            SOME (_, ns) => ns ^ loc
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
      val q = peek st
      val isLong = (q = #"\"" andalso startsWith (st, "\"\"\"")) orelse (q = #"'" andalso startsWith (st, "'''"))
      val delim = if isLong then String.implode [q, q, q] else String.str q
      val () = advanceN (st, String.size delim)
      fun lp acc =
        if eof st then failS (st, "RDF-SPARQL-STR", "unterminated string")
        else if startsWith (st, delim) then (advanceN (st, String.size delim); String.concat (List.rev acc))
        else
          let val c = advance st
          in
            if c = #"\\" then
              case advance st of
                #"t" => lp ("\t" :: acc) | #"n" => lp ("\n" :: acc) | #"r" => lp ("\r" :: acc)
              | #"b" => lp ("\008" :: acc) | #"f" => lp ("\012" :: acc)
              | #"\"" => lp ("\"" :: acc) | #"'" => lp ("'" :: acc) | #"\\" => lp ("\\" :: acc)
              | #"u" => lp (Utf8.encode (readHexU (st, 4)) :: acc)
              | #"U" => lp (Utf8.encode (readHexU (st, 8)) :: acc)
              | other => lp (String.str other :: acc)
            else lp (String.str c :: acc)
          end
    in lp [] end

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
                  val d = Option.valOf (T.parseDirection (String.extract (raw, dd + 2, NONE)))
              in T.dirLangLit (lex, tg, d) end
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
         fun lp acc =
           (skipWs st;
            if not (eof st) andalso peek st = #")" then (ignore (advance st); List.rev acc)
            else lp (parsePatTerm (st, extraTriples) :: acc))
         val items = lp []
         fun mkList [] = PTerm (T.Iri V.rdfNil)
           | mkList (x :: xs) =
               let val hdB = PBlank (freshBlank st)
                   val rest = mkList xs
               in
                 extraTriples := {s = hdB, p = PathPred (T.Iri V.rdfRest), obj = rest}
                                 :: {s = hdB, p = PathPred (T.Iri V.rdfFirst), obj = x} :: !extraTriples;
                 hdB
               end
       in mkList items end
     else if Ascii.isDigit (peek st) orelse peek st = #"+" orelse peek st = #"-" then PTerm (parseNumberTerm st)
     else if eatKw (st, "true") then PTerm (T.boolLit true)
     else if eatKw (st, "false") then PTerm (T.boolLit false)
     else PTerm (T.Iri (parsePrefixedIri st)))

  and parsePathAtom (st : pstate) : prop_path =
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
     else PathPred (T.Iri (parsePrefixedIri st)))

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
          fun eatSemis () =
            (skipWs st;
             if not (eof st) andalso peek st = #";" then (ignore (advance st); eatSemis (); true) else false)
        in
          if eatSemis () then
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
      else if eatKw (st, "NOT") andalso eatKw (st, "IN") then EIn (true, l, parseArgList st)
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
    (skipWs st;
     if not (eof st) andalso peek st = #"!" then (ignore (advance st); EUn ("!", parseUnary st))
     else if not (eof st) andalso peek st = #"-" andalso
             not (Option.getOpt (Option.map Ascii.isDigit (peekAt (st, 1)), false)) then
       (ignore (advance st); EUn ("-", parseUnary st))
     else if not (eof st) andalso peek st = #"+" andalso
             not (Option.getOpt (Option.map Ascii.isDigit (peekAt (st, 1)), false)) then
       (ignore (advance st); EUn ("+", parseUnary st))
     else parsePrimary st)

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
     else if eatKw (st, "NOT") andalso eatKw (st, "EXISTS") then EExists (true, parseGroupPattern st)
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
       end)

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

          fun loop (curPat : pattern, bgpRev : triple_pat list) : pattern =
            let
              fun flush () =
                if null bgpRev then curPat
                else joinP (curPat, PBgp (List.rev bgpRev))
              val () = skipWs st
            in
              if eof st then failS (st, "RDF-SPARQL-GRP", "unterminated '{'")
              else if peek st = #"}" then (ignore (advance st); flush ())
              else if eatKw (st, "OPTIONAL") then
                let val base = flush ()
                    val optP = parseGroupPattern st
                in loop (PLeftJoin (base, optP), []) end
              else if eatKw (st, "MINUS") then
                let val base = flush ()
                    val mP = parseGroupPattern st
                in loop (PMinus (base, mP), []) end
              else if eatKw (st, "FILTER") then
                let
                  val base = flush ()
                  val () = skipWs st
                  val fExpr =
                    if peekKw (st, "EXISTS") then (ignore (eatKw (st, "EXISTS")); EExists (false, parseGroupPattern st))
                    else if peekKw (st, "NOT") then (ignore (eatKw (st, "NOT")); ignore (eatKw (st, "EXISTS")); EExists (true, parseGroupPattern st))
                    else if peek st = #"(" then (ignore (advance st); let val e = parseExpr st in expectChar (st, #")"); e end)
                    else parsePrimary st
                in loop (joinP (base, PFilter fExpr), []) end
              else if eatKw (st, "BIND") then
                let
                  val base = flush ()
                  val () = expectChar (st, #"(")
                  val e = parseExpr st
                  val () = if not (eatKw (st, "AS")) then failS (st, "RDF-SPARQL-BIND", "expected AS in BIND") else ()
                  val v = parseVar st
                  val () = expectChar (st, #")")
                in loop (joinP (base, PBind (e, v)), []) end
              else if eatKw (st, "GRAPH") then
                let
                  val base = flush ()
                  val dummy = ref []
                  val gRef = parsePatTerm (st, dummy)
                  val gPat = parseGroupPattern st
                in loop (joinP (base, PGraph (gRef, gPat)), []) end
              else if eatKw (st, "VALUES") then
                let val base = flush ()
                    val vp = parseValuesBlock st
                in loop (joinP (base, vp), []) end
              else if eatKw (st, "SERVICE") then
                let
                  val base = flush ()
                  val sil = eatKw (st, "SILENT")
                  val dummy = ref []
                  val ep = parsePatTerm (st, dummy)
                  val startB = !(#pos st)
                  val _ = parseGroupPattern st
                  val raw = String.substring (#src st, startB, !(#pos st) - startB)
                in loop (joinP (base, PService {silent = sil, endpoint = ep, rawQuery = "SELECT * WHERE " ^ raw}), []) end
              else if peek st = #"{" then
                let
                  val base = flush ()
                  val first = parseGroupPattern st
                  fun eatUnions acc =
                    if eatKw (st, "UNION") then eatUnions (PUnion (acc, parseGroupPattern st))
                    else acc
                in loop (joinP (base, eatUnions first), []) end
              else
                let
                  val extra = ref bgpRev
                  val subj = parsePatTerm (st, extra)
                  val () = parsePoList (st, subj, extra)
                  val () = skipWs st
                  val () = if not (eof st) andalso peek st = #"." then ignore (advance st) else ()
                in loop (curPat, !extra) end
            end
        in loop (PBgp [], []) end
    end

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
         in Option.getOpt (Int.fromString (String.substring (#src st, s0, !(#pos st) - s0)), 0) end)
      fun loop () =
        if eatKw (st, "GROUP") andalso eatKw (st, "BY") then
          let
            fun glp acc =
              (skipWs st;
               if eof st orelse peekKw (st, "HAVING") orelse peekKw (st, "ORDER") orelse peekKw (st, "LIMIT") orelse peekKw (st, "OFFSET") orelse peekKw (st, "VALUES") orelse peek st = #"}" then List.rev acc
               else glp (parsePrimary st :: acc))
          in grpRef := glp []; loop () end
        else if eatKw (st, "HAVING") then (havRef := SOME (parsePrimary st); loop ())
        else if eatKw (st, "ORDER") andalso eatKw (st, "BY") then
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
    let
      val st : pstate = {
        src = src, len = String.size src, pos = ref 0, line = ref 1, col = ref 1,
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
    in
      {base = !(#base st), prefixes = !(#prefixes st), fromGraphs = List.rev (!fromRef), fromNamed = List.rev (!fromNamedRef), form = form}
    end

  (* ---- Update Parser ---- *)

  fun parseQuadTemplate (st : pstate) : (pat_term * pat_term * pat_term * pat_term option) list =
    let
      val () = expectChar (st, #"{")
      val outRef = ref ([] : (pat_term * pat_term * pat_term * pat_term option) list)
      fun emitBlock (gOpt : pat_term option, ts : triple_pat list) =
        List.app (fn {s, p, obj} =>
          let val pTerm = case p of PathPred t => PTerm t | PathVar v => PVar v | _ => failS (st, "RDF-SPARQL-UPD", "paths not allowed in quad template")
          in outRef := (s, pTerm, obj, gOpt) :: !outRef end) ts
      fun loop () =
        (skipWs st;
         if not (eof st) andalso peek st = #"}" then ignore (advance st)
         else if eatKw (st, "GRAPH") then
           let
             val dummy = ref []
             val gPt = parsePatTerm (st, dummy)
             val () = expectChar (st, #"{")
             val tsRef = ref ([] : triple_pat list)
             fun inner () =
               (skipWs st;
                if not (eof st) andalso peek st = #"}" then ignore (advance st)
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
    in List.rev (!outRef) end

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
    let
      val st : pstate = {
        src = src, len = String.size src, pos = ref 0, line = ref 1, col = ref 1,
        base = ref (#baseIri opts), prefixes = ref [], bCtr = ref 0, limits = #limits opts
      }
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
                       val bgp = List.map (fn (s, p, obj, _) => {s = s, p = case p of PTerm t => PathPred t | PVar v => PathVar v | _ => PathPred (T.Iri V.rdfType), obj = obj}) dels
                   in UModify {withGraph = NONE, deleteQuads = dels, insertQuads = [], wherePat = PBgp bgp} end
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
        else if datatypeIri = V.xsdString then SOME (String.size lex > 0)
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
             if #datatypeIri l1 = #datatypeIri l2 andalso Option.map Bcp47.toLower (#lang l1) = Option.map Bcp47.toLower (#lang l2) then
               SOME (String.compare (#lex l1, #lex l2))
             else NONE)
    | _ => NONE

  fun rdfEquals (t1 : T.term, t2 : T.term) : bool option =
    if T.sameTerm (t1, t2) then SOME true
    else
      case (t1, t2) of
        (T.Literal l1, T.Literal l2) =>
          if T.literalValueEqual (l1, l2) then SOME true
          else if Option.isSome (compareSparqlTerms (t1, t2)) then SOME false
          else if #datatypeIri l1 = V.xsdString andalso #datatypeIri l2 = V.xsdString then SOME false
          else if #datatypeIri l1 = V.rdfLangString andalso #datatypeIri l2 = V.rdfLangString then SOME false
          else NONE
      | (T.Iri _, T.Iri _) => SOME false
      | (T.Blank _, T.Blank _) => SOME false
      | (T.Iri _, T.Literal _) => SOME false
      | (T.Literal _, T.Iri _) => SOME false
      | _ => SOME false

  fun evalQuery (opts : eval_options) (ds0 : G.dataset) (q : query) : query_result =
    let
      val maxSteps = #maxSparqlSteps (#limits opts)
      val maxRows = #maxSparqlResultRows (#limits opts)
      val steps = ref 0
      fun tick () =
        let val s = !steps + 1
        in steps := s; if s > maxSteps then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-STEPS", "SPARQL step budget exceeded") else () end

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

      fun evalPathPairs (gr : G.graph, path : prop_path, sOpt : T.term option, oOpt : T.term option) : (T.term * T.term * binding) list =
        let val () = tick ()
        in
          case path of
            PathPred p =>
              List.map (fn {s, obj, ...} => (s, obj, [])) (G.match gr {s = sOpt, p = SOME p, obj = oOpt})
          | PathVar v =>
              List.map (fn {s, p, obj} => (s, obj, [(v, p)])) (G.match gr {s = sOpt, p = NONE, obj = oOpt})
          | PathInv inner =>
              List.map (fn (s, obj, b) => (obj, s, b)) (evalPathPairs (gr, inner, oOpt, sOpt))
          | PathAlt (p1, p2) =>
              evalPathPairs (gr, p1, sOpt, oOpt) @ evalPathPairs (gr, p2, sOpt, oOpt)
          | PathSeq (p1, p2) =>
              let val lefts = evalPathPairs (gr, p1, sOpt, NONE)
              in
                List.concat (List.map (fn (s, mid, b1) =>
                  List.mapPartial (fn (_, obj, b2) =>
                    if compatible (b1, b2) then SOME (s, obj, mergeB (b1, b2)) else NONE)
                    (evalPathPairs (gr, p2, SOME mid, oOpt))) lefts)
              end
          | PathZeroOrOne inner =>
              let
                val nodes =
                  case (sOpt, oOpt) of
                    (SOME s, SOME o_) => if T.sameTerm (s, o_) then [(s, o_, [])] else []
                  | (SOME s, NONE) => [(s, s, [])]
                  | (NONE, SOME o_) => [(o_, o_, [])]
                  | (NONE, NONE) => List.map (fn n => (n, n, [])) (G.subjects gr @ G.objects gr)
              in nodes @ evalPathPairs (gr, inner, sOpt, oOpt) end
          | PathOneOrMore inner =>
              let
                val starts =
                  case sOpt of SOME s => [s] | NONE => G.subjects gr
                fun reachFrom start =
                  let
                    val firsts = List.map #2 (evalPathPairs (gr, inner, SOME start, NONE))
                    fun bfs ([], vis) = vis
                      | bfs (u :: qs, vis) =
                          let
                            val () = tick ()
                            val nxts = List.filter (fn v => not (List.exists (fn x => T.sameTerm (x, v)) vis))
                                         (List.map #2 (evalPathPairs (gr, inner, SOME u, NONE)))
                          in bfs (qs @ nxts, vis @ nxts) end
                    val reached = bfs (firsts, firsts)
                  in
                    List.mapPartial (fn t =>
                      case oOpt of
                        NONE => SOME (start, t, [])
                      | SOME want => if T.sameTerm (t, want) then SOME (start, t, []) else NONE) reached
                  end
              in List.concat (List.map reachFrom starts) end
          | PathZeroOrMore inner =>
              let
                val starts =
                  case sOpt of SOME s => [s] | NONE => G.subjects gr @ G.objects gr
                fun reachFrom start =
                  let
                    fun bfs ([], vis) = vis
                      | bfs (u :: qs, vis) =
                          let
                            val () = tick ()
                            val nxts = List.filter (fn v => not (List.exists (fn x => T.sameTerm (x, v)) vis))
                                         (List.map #2 (evalPathPairs (gr, inner, SOME u, NONE)))
                          in bfs (qs @ nxts, vis @ nxts) end
                    val reached = bfs ([start], [start])
                  in
                    List.mapPartial (fn t =>
                      case oOpt of
                        NONE => SOME (start, t, [])
                      | SOME want => if T.sameTerm (t, want) then SOME (start, t, []) else NONE) reached
                  end
              in List.concat (List.map reachFrom starts) end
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
              in fwd @ rev end
        end

      fun evalExpr (gr : G.graph, b : binding, e : expr) : T.term option =
        let val () = tick ()
        in
          case e of
            EVar v => lookup (b, v)
          | ETerm t => SOME t
          | EUn ("!", inner) => Option.map (fn x => T.boolLit (not x)) (Option.mapPartial effectiveBool (evalExpr (gr, b, inner)))
          | EUn ("-", inner) =>
              (case evalExpr (gr, b, inner) of
                 SOME t => numArith ("-", T.intLit (IntInf.fromInt 0), t)
               | NONE => NONE)
          | EUn ("+", inner) => evalExpr (gr, b, inner)
          | EUn _ => NONE
          | EBin ("&&", l, r) =>
              (case (Option.mapPartial effectiveBool (evalExpr (gr, b, l)), Option.mapPartial effectiveBool (evalExpr (gr, b, r))) of
                 (SOME false, _) => SOME (T.boolLit false)
               | (_, SOME false) => SOME (T.boolLit false)
               | (SOME true, SOME true) => SOME (T.boolLit true)
               | _ => NONE)
          | EBin ("||", l, r) =>
              (case (Option.mapPartial effectiveBool (evalExpr (gr, b, l)), Option.mapPartial effectiveBool (evalExpr (gr, b, r))) of
                 (SOME true, _) => SOME (T.boolLit true)
               | (_, SOME true) => SOME (T.boolLit true)
               | (SOME false, SOME false) => SOME (T.boolLit false)
               | _ => NONE)
          | EBin ("=", l, r) =>
              (case (evalExpr (gr, b, l), evalExpr (gr, b, r)) of
                 (SOME tl, SOME tr) => Option.map T.boolLit (rdfEquals (tl, tr))
               | _ => NONE)
          | EBin ("!=", l, r) =>
              (case (evalExpr (gr, b, l), evalExpr (gr, b, r)) of
                 (SOME tl, SOME tr) => Option.map (fn x => T.boolLit (not x)) (rdfEquals (tl, tr))
               | _ => NONE)
          | EBin ("<", l, r) =>
              (case (evalExpr (gr, b, l), evalExpr (gr, b, r)) of
                 (SOME tl, SOME tr) => Option.map (fn ord => T.boolLit (ord = LESS)) (compareSparqlTerms (tl, tr))
               | _ => NONE)
          | EBin ("<=", l, r) =>
              (case (evalExpr (gr, b, l), evalExpr (gr, b, r)) of
                 (SOME tl, SOME tr) => Option.map (fn ord => T.boolLit (ord = LESS orelse ord = EQUAL)) (compareSparqlTerms (tl, tr))
               | _ => NONE)
          | EBin (">", l, r) =>
              (case (evalExpr (gr, b, l), evalExpr (gr, b, r)) of
                 (SOME tl, SOME tr) => Option.map (fn ord => T.boolLit (ord = GREATER)) (compareSparqlTerms (tl, tr))
               | _ => NONE)
          | EBin (">=", l, r) =>
              (case (evalExpr (gr, b, l), evalExpr (gr, b, r)) of
                 (SOME tl, SOME tr) => Option.map (fn ord => T.boolLit (ord = GREATER orelse ord = EQUAL)) (compareSparqlTerms (tl, tr))
               | _ => NONE)
          | EBin (arith, l, r) =>
              (case (evalExpr (gr, b, l), evalExpr (gr, b, r)) of
                 (SOME tl, SOME tr) => numArith (arith, tl, tr)
               | _ => NONE)
          | EIn (neg, target, listEs) =>
              (case evalExpr (gr, b, target) of
                 NONE => NONE
               | SOME tv =>
                   let
                     val found = List.exists (fn le =>
                       case evalExpr (gr, b, le) of SOME lv => rdfEquals (tv, lv) = SOME true | NONE => false) listEs
                   in SOME (T.boolLit (if neg then not found else found)) end)
          | EExists (neg, pat) =>
              let val rs = evalPattern (gr, pat, [b])
                  val ok = not (null rs)
              in SOME (T.boolLit (if neg then not ok else ok)) end
          | EAgg _ => NONE
          | ECall (fnName, args) => evalBuiltin (gr, b, fnName, args)
        end

      and evalBuiltin (gr : G.graph, b : binding, fnName : string, args : expr list) : T.term option =
        case (fnName, args) of
          ("bound", [EVar v]) => SOME (T.boolLit (Option.isSome (lookup (b, v))))
        | ("if", [cond, tE, fE]) =>
            (case Option.mapPartial effectiveBool (evalExpr (gr, b, cond)) of
               SOME true => evalExpr (gr, b, tE)
             | SOME false => evalExpr (gr, b, fE)
             | NONE => NONE)
        | ("coalesce", xs) =>
            let fun lp [] = NONE | lp (e :: es) = (case evalExpr (gr, b, e) of SOME v => SOME v | NONE => lp es)
            in lp xs end
        | ("sameterm", [a, c]) =>
            (case (evalExpr (gr, b, a), evalExpr (gr, b, c)) of
               (SOME t1, SOME t2) => SOME (T.boolLit (T.sameTerm (t1, t2)))
             | _ => NONE)
        | ("isiri", [a]) => Option.map (T.boolLit o T.isIri) (evalExpr (gr, b, a))
        | ("isuri", [a]) => Option.map (T.boolLit o T.isIri) (evalExpr (gr, b, a))
        | ("isblank", [a]) => Option.map (T.boolLit o T.isBlank) (evalExpr (gr, b, a))
        | ("isliteral", [a]) => Option.map (T.boolLit o T.isLiteral) (evalExpr (gr, b, a))
        | ("isnumeric", [a]) => Option.map (T.boolLit o isNumericTerm) (evalExpr (gr, b, a))
        | ("istriple", [a]) => Option.map (T.boolLit o T.isTripleTerm) (evalExpr (gr, b, a))
        | ("triple", [sE, pE, oE]) =>
            (case (evalExpr (gr, b, sE), evalExpr (gr, b, pE), evalExpr (gr, b, oE)) of
               (SOME sv, SOME pv, SOME ov) =>
                 if T.isWellFormedTriple {profile = T.Rdf1_2, generalized = false} {s = sv, p = pv, obj = ov} then
                   SOME (T.TripleTerm (sv, pv, ov))
                 else NONE
             | _ => NONE)
        | ("subject", [a]) => (case evalExpr (gr, b, a) of SOME (T.TripleTerm (s, _, _)) => SOME s | _ => NONE)
        | ("predicate", [a]) => (case evalExpr (gr, b, a) of SOME (T.TripleTerm (_, p, _)) => SOME p | _ => NONE)
        | ("object", [a]) => (case evalExpr (gr, b, a) of SOME (T.TripleTerm (_, _, o_)) => SOME o_ | _ => NONE)
        | ("str", [a]) => (case evalExpr (gr, b, a) of SOME (T.Iri u) => SOME (T.stringLit u) | SOME (T.Literal {lex, ...}) => SOME (T.stringLit lex) | _ => NONE)
        | ("lang", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lang = SOME l, ...}) => SOME (T.stringLit l) | SOME (T.Literal _) => SOME (T.stringLit "") | _ => NONE)
        | ("langdir", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {dir = SOME d, ...}) => SOME (T.stringLit (T.directionToString d)) | SOME (T.Literal _) => SOME (T.stringLit "") | _ => NONE)
        | ("haslang", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lang = SOME _, ...}) => SOME (T.boolLit true) | SOME _ => SOME (T.boolLit false) | _ => NONE)
        | ("haslangdir", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {dir = SOME _, ...}) => SOME (T.boolLit true) | SOME _ => SOME (T.boolLit false) | _ => NONE)
        | ("datatype", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {datatypeIri, ...}) => SOME (T.Iri datatypeIri) | _ => NONE)
        | ("iri", [a]) => (case evalExpr (gr, b, a) of SOME (T.Iri u) => SOME (T.Iri u) | SOME (T.Literal {lex, ...}) => (case #base q of SOME bs => SOME (T.Iri (T.resolveIri {base = bs, refIri = lex})) | NONE => if T.isValidIri lex then SOME (T.Iri lex) else NONE) | _ => NONE)
        | ("uri", [a]) => evalBuiltin (gr, b, "iri", [a])
        | ("bnode", []) => let val k = !bnCtr in bnCtr := k + 1; SOME (T.Blank ("bn" ^ Int.toString k)) end
        | ("bnode", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lex, ...}) => SOME (T.Blank ("bn_" ^ lex)) | _ => NONE)
        | ("strdt", [lexE, dtE]) => (case (evalExpr (gr, b, lexE), evalExpr (gr, b, dtE)) of (SOME (T.Literal {lex, ...}), SOME (T.Iri dt)) => SOME (T.typedLit (lex, dt)) | _ => NONE)
        | ("strlang", [lexE, lgE]) => (case (evalExpr (gr, b, lexE), evalExpr (gr, b, lgE)) of (SOME (T.Literal {lex, ...}), SOME (T.Literal {lex = lg, ...})) => (SOME (T.langLit (lex, lg)) handle _ => NONE) | _ => NONE)
        | ("strlangdir", [lexE, lgE, dE]) =>
            (case (evalExpr (gr, b, lexE), evalExpr (gr, b, lgE), evalExpr (gr, b, dE)) of
               (SOME (T.Literal {lex, ...}), SOME (T.Literal {lex = lg, ...}), SOME (T.Literal {lex = ds, ...})) =>
                 (case T.parseDirection ds of SOME d => (SOME (T.dirLangLit (lex, lg, d)) handle _ => NONE) | NONE => NONE)
             | _ => NONE)
        | ("langmatches", [tE, rE]) =>
            (case (evalExpr (gr, b, tE), evalExpr (gr, b, rE)) of
               (SOME (T.Literal {lex = tg, ...}), SOME (T.Literal {lex = rg, ...})) => SOME (T.boolLit (Bcp47.matchBasic {tag = tg, range = rg}))
             | _ => NONE)
        | ("strlen", [a]) =>
            (case evalExpr (gr, b, a) of
               SOME (T.Literal {lex, ...}) => SOME (T.intLit (IntInf.fromInt (Utf8.size lex)))
             | _ => NONE)
        | ("ucase", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lex, datatypeIri, lang, dir}) => SOME (T.Literal {lex = CaseFold.toUpperString lex, datatypeIri = datatypeIri, lang = lang, dir = dir}) | _ => NONE)
        | ("lcase", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lex, datatypeIri, lang, dir}) => SOME (T.Literal {lex = CaseFold.toLowerString lex, datatypeIri = datatypeIri, lang = lang, dir = dir}) | _ => NONE)
        | ("contains", [a, c]) => (case (evalExpr (gr, b, a), evalExpr (gr, b, c)) of (SOME (T.Literal {lex = s1, ...}), SOME (T.Literal {lex = s2, ...})) => SOME (T.boolLit (String.isSubstring s2 s1)) | _ => NONE)
        | ("strstarts", [a, c]) => (case (evalExpr (gr, b, a), evalExpr (gr, b, c)) of (SOME (T.Literal {lex = s1, ...}), SOME (T.Literal {lex = s2, ...})) => SOME (T.boolLit (String.isPrefix s2 s1)) | _ => NONE)
        | ("strends", [a, c]) => (case (evalExpr (gr, b, a), evalExpr (gr, b, c)) of (SOME (T.Literal {lex = s1, ...}), SOME (T.Literal {lex = s2, ...})) => SOME (T.boolLit (String.isSuffix s2 s1)) | _ => NONE)
        | ("encode_for_uri", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Uri.encodeForUri lex)) | _ => NONE)
        | ("concat", xs) =>
            let val parts = List.mapPartial (fn e => case evalExpr (gr, b, e) of SOME (T.Literal {lex, ...}) => SOME lex | _ => NONE) xs
            in if length parts = length xs then SOME (T.stringLit (String.concat parts)) else NONE end
        | ("substr", sE :: stE :: rest) =>
            (case (evalExpr (gr, b, sE), Option.mapPartial termToReal (evalExpr (gr, b, stE))) of
               (SOME (T.Literal {lex, datatypeIri, lang, dir}), SOME startR) =>
                 let
                   val cps = Vector.fromList (Utf8.explode lex)
                   val n = Vector.length cps
                   fun takeSlice (fromIdx, cnt) =
                     if fromIdx >= n orelse cnt <= 0 then ""
                     else
                       let val stop = Int.min (n, fromIdx + cnt)
                       in Utf8.implode (List.tabulate (stop - fromIdx, fn k => Vector.sub (cps, fromIdx + k))) end
                   val out =
                     if Real.isNan startR orelse (not (Real.isFinite startR) andalso startR > 0.0) then ""
                     else
                       let
                         val start1 =
                           if not (Real.isFinite startR) then 1 - n
                           else Real.round startR handle Overflow => n + 1
                       in
                         case rest of
                           [lenE] =>
                             (case Option.mapPartial termToReal (evalExpr (gr, b, lenE)) of
                                SOME lr =>
                                  if Real.isNan lr orelse lr <= 0.0 then ""
                                  else if not (Real.isFinite lr) then
                                    takeSlice (Int.max (0, start1 - 1), n)
                                  else
                                    let
                                      val lenI = Real.round lr handle Overflow => n + 1
                                      val end1 = start1 + lenI
                                      val from0 = Int.max (0, start1 - 1)
                                      val to0 = Int.max (0, end1 - 1)
                                    in
                                      takeSlice (from0, to0 - from0)
                                    end
                              | NONE => "")
                         | _ =>
                             let val from0 = Int.max (0, start1 - 1)
                             in takeSlice (from0, n - from0) end
                       end
                 in SOME (T.Literal {lex = out, datatypeIri = datatypeIri, lang = lang, dir = dir}) end
             | _ => NONE)
        | ("strbefore", [a, c]) =>
            (case (evalExpr (gr, b, a), evalExpr (gr, b, c)) of
               (SOME (T.Literal {lex = s, ...}), SOME (T.Literal {lex = sub, ...})) =>
                 let
                   val sn = String.size s val subn = String.size sub
                   fun find i = if i + subn > sn then NONE else if String.substring (s, i, subn) = sub then SOME i else find (i + 1)
                 in SOME (T.stringLit (case find 0 of SOME idx => String.substring (s, 0, idx) | NONE => "")) end
             | _ => NONE)
        | ("strafter", [a, c]) =>
            (case (evalExpr (gr, b, a), evalExpr (gr, b, c)) of
               (SOME (T.Literal {lex = s, ...}), SOME (T.Literal {lex = sub, ...})) =>
                 let
                   val sn = String.size s val subn = String.size sub
                   fun find i = if i + subn > sn then NONE else if String.substring (s, i, subn) = sub then SOME i else find (i + 1)
                 in SOME (T.stringLit (case find 0 of SOME idx => String.extract (s, idx + subn, NONE) | NONE => "")) end
             | _ => NONE)
        | ("regex", sE :: patE :: rest) =>
            (case (evalExpr (gr, b, sE), evalExpr (gr, b, patE)) of
               (SOME (T.Literal {lex = s, ...}), SOME (T.Literal {lex = pat, ...})) =>
                 ((let
                     val flg = case rest of [fE] => (case evalExpr (gr, b, fE) of SOME (T.Literal {lex, ...}) => lex | _ => "") | _ => ""
                     val rf : Regex.flags = {
                       dotAll = CharVector.exists (fn c => c = #"s") flg,
                       multiLine = CharVector.exists (fn c => c = #"m") flg,
                       caseInsensitive = CharVector.exists (fn c => c = #"i") flg,
                       ignoreWhitespace = CharVector.exists (fn c => c = #"x") flg,
                       literal = CharVector.exists (fn c => c = #"q") flg
                     }
                     val rx = Regex.compile {dialect = Regex.XPath3_1, flags = rf, maxSteps = SOME 100000} pat
                   in SOME (T.boolLit (Regex.isMatch (rx, s))) end) handle _ => NONE)
             | _ => NONE)
        | ("replace", sE :: patE :: repE :: rest) =>
            (case (evalExpr (gr, b, sE), evalExpr (gr, b, patE), evalExpr (gr, b, repE)) of
               (SOME (T.Literal {lex = s, datatypeIri, lang, dir}), SOME (T.Literal {lex = pat, ...}), SOME (T.Literal {lex = rep, ...})) =>
                 ((let
                     val flg = case rest of [fE] => (case evalExpr (gr, b, fE) of SOME (T.Literal {lex, ...}) => lex | _ => "") | _ => ""
                     val rf : Regex.flags = {
                       dotAll = CharVector.exists (fn c => c = #"s") flg,
                       multiLine = CharVector.exists (fn c => c = #"m") flg,
                       caseInsensitive = CharVector.exists (fn c => c = #"i") flg,
                       ignoreWhitespace = CharVector.exists (fn c => c = #"x") flg,
                       literal = CharVector.exists (fn c => c = #"q") flg
                     }
                     val rx = Regex.compile {dialect = Regex.XPath3_1, flags = rf, maxSteps = SOME 100000} pat
                   in SOME (T.Literal {lex = Regex.replace (rx, s, rep), datatypeIri = datatypeIri, lang = lang, dir = dir}) end) handle _ => NONE)
             | _ => NONE)
        | ("abs", [a]) =>
            (case evalExpr (gr, b, a) of
               SOME (t as T.Literal lit) =>
                 (case T.literalToAtomic lit of
                    SOME {value = XdmAtomic.ADecimal d, ...} => SOME (T.decimalLit (XdmDecimal.toString (XdmDecimal.abs d)))
                  | SOME {value = XdmAtomic.AInteger k, ...} => SOME (T.intLit (IntInf.abs k))
                  | _ => Option.map (T.doubleLit o Real.abs) (termToReal t))
             | _ => NONE)
        | ("ceil", [a]) =>
            (case evalExpr (gr, b, a) of
               SOME (t as T.Literal lit) =>
                 (case T.literalToAtomic lit of
                    SOME {value = XdmAtomic.ADecimal d, ...} => SOME (T.decimalLit (IntInf.toString (XdmDecimal.ceiling d)))
                  | SOME {value = XdmAtomic.AInteger k, ...} => SOME (T.intLit k)
                  | _ => Option.map (fn r => T.intLit (IntInf.fromInt (Real.ceil r))) (termToReal t))
             | _ => NONE)
        | ("floor", [a]) =>
            (case evalExpr (gr, b, a) of
               SOME (t as T.Literal lit) =>
                 (case T.literalToAtomic lit of
                    SOME {value = XdmAtomic.ADecimal d, ...} => SOME (T.decimalLit (IntInf.toString (XdmDecimal.floor d)))
                  | SOME {value = XdmAtomic.AInteger k, ...} => SOME (T.intLit k)
                  | _ => Option.map (fn r => T.intLit (IntInf.fromInt (Real.floor r))) (termToReal t))
             | _ => NONE)
        | ("round", [a]) =>
            (case evalExpr (gr, b, a) of
               SOME (t as T.Literal lit) =>
                 (case T.literalToAtomic lit of
                    SOME {value = XdmAtomic.ADecimal d, ...} => SOME (T.decimalLit (XdmDecimal.toString (XdmDecimal.round (d, 0))))
                  | SOME {value = XdmAtomic.AInteger k, ...} => SOME (T.intLit k)
                  | _ => Option.map (fn r => T.intLit (IntInf.fromInt (Real.round r))) (termToReal t))
             | _ => NONE)
        | ("rand", []) => let val (r, next) = Random.real (!rngRef) in rngRef := next; SOME (T.doubleLit r) end
        | ("now", []) => SOME (T.Literal {lex = nowStr, datatypeIri = V.xsdDateTime, lang = NONE, dir = NONE})
        | ("uuid", []) => SOME (T.Iri ("urn:uuid:" ^ nextUuid ()))
        | ("struuid", []) => SOME (T.stringLit (nextUuid ()))
        | ("md5", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Md5.digestString lex))) | _ => NONE)
        | ("sha1", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Sha1.digestString lex))) | _ => NONE)
        | ("sha256", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Sha256.digestString lex))) | _ => NONE)
        | ("sha384", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Sha384.digestString lex))) | _ => NONE)
        | ("sha512", [a]) => (case evalExpr (gr, b, a) of SOME (T.Literal {lex, ...}) => SOME (T.stringLit (Hex.encode (Sha512.digestString lex))) | _ => NONE)
        | ("year", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (evalExpr (gr, b, a)) of SOME {value = XdmAtomic.ADateTime {year = SOME y, ...}, ...} => SOME (T.intLit y) | SOME {value = XdmAtomic.ADate {year = SOME y, ...}, ...} => SOME (T.intLit y) | _ => NONE)
        | ("month", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (evalExpr (gr, b, a)) of SOME {value = XdmAtomic.ADateTime {month = SOME m, ...}, ...} => SOME (T.intLit (IntInf.fromInt m)) | SOME {value = XdmAtomic.ADate {month = SOME m, ...}, ...} => SOME (T.intLit (IntInf.fromInt m)) | _ => NONE)
        | ("day", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (evalExpr (gr, b, a)) of SOME {value = XdmAtomic.ADateTime {day = SOME d, ...}, ...} => SOME (T.intLit (IntInf.fromInt d)) | SOME {value = XdmAtomic.ADate {day = SOME d, ...}, ...} => SOME (T.intLit (IntInf.fromInt d)) | _ => NONE)
        | ("hours", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (evalExpr (gr, b, a)) of SOME {value = XdmAtomic.ADateTime {hour = SOME h, ...}, ...} => SOME (T.intLit (IntInf.fromInt h)) | _ => NONE)
        | ("minutes", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (evalExpr (gr, b, a)) of SOME {value = XdmAtomic.ADateTime {minute = SOME m, ...}, ...} => SOME (T.intLit (IntInf.fromInt m)) | _ => NONE)
        | ("seconds", [a]) => (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (evalExpr (gr, b, a)) of SOME {value = XdmAtomic.ADateTime {second = SOME s, ...}, ...} => SOME (T.decimalLit (XdmDecimal.toString s)) | _ => NONE)
        | ("tz", [a]) =>
            (case Option.mapPartial (fn T.Literal l => T.literalToAtomic l | _ => NONE) (evalExpr (gr, b, a)) of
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
                case (XdmAtomic.builtinFromName loc, evalExpr (gr, b, a)) of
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

      and evalBgp (gr : G.graph, tps : triple_pat list, curRows : binding list) : binding list =
        List.foldl (fn ({s, p, obj}, rows) =>
          let
            val next =
              List.concat (List.map (fn b =>
                let
                  val sOpt = resolvePatTerm (b, s)
                  val oOpt = resolvePatTerm (b, obj)
                  val matches = evalPathPairs (gr, p, sOpt, oOpt)
                in
                  List.mapPartial (fn (ms, mo, pb) =>
                    if not (compatible (b, pb)) then NONE
                    else
                      let val b0 = mergeB (b, pb)
                      in
                        case bindPatTerm (b0, s, ms) of
                          NONE => NONE
                        | SOME b1 => bindPatTerm (b1, obj, mo)
                      end) matches
                end) rows)
          in
            if length next > maxRows then RdfError.fail (RdfError.LimitExceeded, "RDF-SPARQL-ROWS", "SPARQL intermediate result limit exceeded")
            else next
          end) curRows tps

      and evalPattern (gr : G.graph, pat : pattern, initRows : binding list) : binding list =
        let val () = tick ()
        in
          case pat of
            PBgp tps => evalBgp (gr, tps, initRows)
          | PJoin (p1, p2) =>
              let val r1 = evalPattern (gr, p1, initRows)
              in evalPattern (gr, p2, r1) end
          | PLeftJoin (p1, p2) =>
              let val r1 = evalPattern (gr, p1, initRows)
              in
                List.concat (List.map (fn b =>
                  let val ext = evalPattern (gr, p2, [b])
                  in if null ext then [b] else ext end) r1)
              end
          | PUnion (p1, p2) => evalPattern (gr, p1, initRows) @ evalPattern (gr, p2, initRows)
          | PMinus (p1, p2) =>
              let val r1 = evalPattern (gr, p1, initRows)
                  val r2 = evalPattern (gr, p2, [[]])
              in
                List.filter (fn b1 =>
                  not (List.exists (fn b2 =>
                    let val shared = List.exists (fn (k, _) => Option.isSome (lookup (b2, k))) b1
                    in shared andalso compatible (b1, b2) end) r2)) r1
              end
          | PFilter e =>
              List.filter (fn b => Option.mapPartial effectiveBool (evalExpr (gr, b, e)) = SOME true) initRows
          | PBind (e, v) =>
              List.map (fn b =>
                case evalExpr (gr, b, e) of
                  SOME tv => (case lookup (b, v) of NONE => (v, tv) :: b | SOME _ => b)
                | NONE => b) initRows
          | PGraph (gPt, subP) =>
              List.concat (List.map (fn b =>
                case gPt of
                  PTerm gt =>
                    (case G.namedGraph (ds, gt) of SOME ngr => evalPattern (ngr, subP, [b]) | NONE => [])
                | PVar gv =>
                    (case lookup (b, gv) of
                       SOME gt => (case G.namedGraph (ds, gt) of SOME ngr => evalPattern (ngr, subP, [b]) | NONE => [])
                     | NONE =>
                         List.concat (List.map (fn nm =>
                           let val ngr = Option.valOf (G.namedGraph (ds, nm))
                           in evalPattern (ngr, subP, [(gv, nm) :: b]) end) (G.namedGraphNames ds)))
                | _ => []) initRows)
          | PValues (vars, valRows) =>
              let
                val vBindings = List.map (fn row =>
                  List.mapPartial (fn (v, tOpt) => Option.map (fn t => (v, t)) tOpt) (ListPair.zip (vars, row))) valRows
              in
                List.concat (List.map (fn b1 =>
                  List.mapPartial (fn b2 => if compatible (b1, b2) then SOME (mergeB (b1, b2)) else NONE) vBindings) initRows)
              end
          | PSubSelect sb =>
              let val (_, subRows) = evalSelectBody sb
              in
                List.concat (List.map (fn b1 =>
                  List.mapPartial (fn b2 => if compatible (b1, b2) then SOME (mergeB (b1, b2)) else NONE) subRows) initRows)
              end
          | PService {silent, endpoint, rawQuery} =>
              (case #serviceExecutor opts of
                 NONE => if silent then initRows else RdfError.fail (RdfError.SparqlError, "RDF-SPARQL-SVC", "no serviceExecutor configured for SERVICE")
               | SOME exec =>
                   List.concat (List.map (fn b =>
                     case resolvePatTerm (b, endpoint) of
                       SOME (T.Iri ep) =>
                         let val remoteRows = (exec {endpoint = ep, query = rawQuery}) handle ex => if silent then [[]] else raise ex
                         in List.mapPartial (fn rb => if compatible (b, rb) then SOME (mergeB (b, rb)) else NONE) remoteRows end
                     | _ => if silent then [b] else []) initRows))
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
              let fun ded ([], acc) = List.rev acc
                    | ded (x :: xs, acc) = if List.exists (fn y => T.sameTerm (x, y)) acc then ded (xs, acc) else ded (xs, x :: acc)
              in ded (rawVals, []) end
        in
          case name of
            "count" => SOME (T.intLit (IntInf.fromInt (length vals)))
          | "sum" =>
              (case vals of
                 [] => SOME (T.intLit (IntInf.fromInt 0))
               | x :: xs => List.foldl (fn (v, accOpt) => Option.mapPartial (fn a => numArith ("+", a, v)) accOpt) (SOME x) xs)
          | "avg" =>
              (case vals of
                 [] => SOME (T.intLit (IntInf.fromInt 0))
               | x :: xs =>
                   Option.mapPartial (fn s => numArith ("/", s, T.intLit (IntInf.fromInt (length vals))))
                     (List.foldl (fn (v, accOpt) => Option.mapPartial (fn a => numArith ("+", a, v)) accOpt) (SOME x) xs))
          | "min" =>
              (case vals of
                 [] => NONE
               | x :: xs => SOME (List.foldl (fn (v, m) => if compareSparqlTerms (v, m) = SOME LESS then v else m) x xs))
          | "max" =>
              (case vals of
                 [] => NONE
               | x :: xs => SOME (List.foldl (fn (v, m) => if compareSparqlTerms (v, m) = SOME GREATER then v else m) x xs))
          | "group_concat" =>
              SOME (T.stringLit (String.concatWith (Option.getOpt (sep, " ")) (List.map T.lexicalForm vals)))
          | "sample" => (case vals of x :: _ => SOME x | [] => NONE)
          | _ => NONE
        end

      and evalSelectBody (sb : select_body) : string list * binding list =
        let
          val defG = G.defaultGraph ds
          val rawRows = evalPattern (defG, #wherePat sb, [[]])
          (* Strip internal blank-node bindings "__b:..." *)
          fun cleanB (b : binding) = List.filter (fn (k, _) => not (String.isPrefix "__b:" k)) b
          val cleaned = List.map cleanB rawRows

          (* Detect whether aggregation is active *)
          fun exprHasAgg (EAgg _) = true
            | exprHasAgg (EBin (_, l, r)) = exprHasAgg l orelse exprHasAgg r
            | exprHasAgg (EUn (_, x)) = exprHasAgg x
            | exprHasAgg (ECall (_, xs)) = List.exists exprHasAgg xs
            | exprHasAgg _ = false
          val hasAgg = not (null (#groupBy sb)) orelse Option.isSome (#having sb)
                       orelse List.exists (fn SelAs (e, _) => exprHasAgg e | _ => false) (#items sb)

          fun evalGroupExpr (grpRows : binding list, e : expr) : T.term option =
            case e of
              EAgg a => evalAgg (defG, grpRows, a)
            | EBin (oper, l, r) =>
                (case (evalGroupExpr (grpRows, l), evalGroupExpr (grpRows, r)) of
                   (SOME tl, SOME tr) =>
                     (case oper of
                        "=" => Option.map T.boolLit (rdfEquals (tl, tr))
                      | "!=" => Option.map (fn x => T.boolLit (not x)) (rdfEquals (tl, tr))
                      | "<" => Option.map (fn ord => T.boolLit (ord = LESS)) (compareSparqlTerms (tl, tr))
                      | ">" => Option.map (fn ord => T.boolLit (ord = GREATER)) (compareSparqlTerms (tl, tr))
                      | "<=" => Option.map (fn ord => T.boolLit (ord = LESS orelse ord = EQUAL)) (compareSparqlTerms (tl, tr))
                      | ">=" => Option.map (fn ord => T.boolLit (ord = GREATER orelse ord = EQUAL)) (compareSparqlTerms (tl, tr))
                      | _ => numArith (oper, tl, tr))
                 | _ => NONE)
            | _ => (case grpRows of r0 :: _ => evalExpr (defG, r0, e) | [] => NONE)

          val afterGroup : binding list =
            if not hasAgg then cleaned
            else
              let
                fun keyOf b = List.map (fn ge => evalExpr (defG, b, ge)) (#groupBy sb)
                fun eqKey ([], []) = true
                  | eqKey (SOME a :: xs, SOME c :: ys) = T.sameTerm (a, c) andalso eqKey (xs, ys)
                  | eqKey (NONE :: xs, NONE :: ys) = eqKey (xs, ys)
                  | eqKey _ = false
                fun bucket ([], acc) = List.rev acc
                  | bucket (r :: rs, acc) =
                      let val k = keyOf r
                          fun ins [] = [(k, [r])]
                            | ins ((ek, er) :: rest) = if eqKey (k, ek) then (ek, r :: er) :: rest else (ek, er) :: ins rest
                      in bucket (rs, ins acc) end
                val groups = if null cleaned andalso null (#groupBy sb) then [([], [])] else bucket (cleaned, [])
                val filtered =
                  case #having sb of
                    NONE => groups
                  | SOME he => List.filter (fn (_, grs) => Option.mapPartial effectiveBool (evalGroupExpr (grs, he)) = SOME true) groups
              in
                List.map (fn (_, grs) =>
                  let val rep = case grs of r0 :: _ => r0 | [] => []
                  in
                    List.foldl (fn (it, acc) =>
                      case it of
                        SelVar v => (case lookup (rep, v) of SOME tv => (v, tv) :: acc | NONE => acc)
                      | SelAs (e, v) => (case evalGroupExpr (grs, e) of SOME tv => (v, tv) :: acc | NONE => acc)) [] (#items sb)
                  end) filtered
              end

          (* ORDER BY *)
          val ordered =
            if null (#orderBy sb) then afterGroup
            else
              let
                fun cmpTermOpt (NONE, NONE) = EQUAL
                  | cmpTermOpt (NONE, SOME _) = LESS
                  | cmpTermOpt (SOME _, NONE) = GREATER
                  | cmpTermOpt (SOME a, SOME c) =
                      case compareSparqlTerms (a, c) of
                        SOME ord => ord
                      | NONE => T.compareTerm (a, c)
                fun cmpRow (r1, r2) =
                  let
                    fun lp [] = EQUAL
                      | lp ((isDesc, e) :: rest) =
                          let val ord = cmpTermOpt (evalExpr (defG, r1, e), evalExpr (defG, r2, e))
                              val eff = if isDesc then (case ord of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) else ord
                          in case eff of EQUAL => lp rest | other => other end
                  in lp (#orderBy sb) end
              in ListSort.sort cmpRow afterGroup end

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
            else if hasAgg then ordered
            else
              List.map (fn r =>
                List.mapPartial (fn it =>
                  case it of
                    SelVar v => Option.map (fn tv => (v, tv)) (lookup (r, v))
                  | SelAs (e, v) => Option.map (fn tv => (v, tv)) (evalExpr (defG, r, e))) (#items sb)) ordered

          (* DISTINCT / REDUCED *)
          fun eqRow (r1, r2) =
            List.all (fn v =>
              case (lookup (r1, v), lookup (r2, v)) of
                (NONE, NONE) => true
              | (SOME a, SOME c) => T.sameTerm (a, c)
              | _ => false) projVars
          val deduped =
            if #distinct sb orelse #reduced sb then
              let fun lp ([], acc) = List.rev acc
                    | lp (r :: rs, acc) = if List.exists (fn x => eqRow (r, x)) acc then lp (rs, acc) else lp (rs, r :: acc)
              in lp (projected, []) end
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
          let val (vs, rs) = evalSelectBody sb
          in SelectResult {vars = vs, rows = rs} end
      | QAsk pat =>
          AskResult (not (null (evalPattern (G.defaultGraph ds, pat, [[]]))))
      | QConstruct {template, body} =>
          let
            val (_, rows) = evalSelectBody body
            val bIdx = ref 0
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
            val ts =
              List.concat (List.map (fn row =>
                let val bMap = ref ([] : (string * T.term) list)
                in
                  List.mapPartial (fn {s, p, obj} =>
                    let val pOpt = case p of PathPred t => SOME t | PathVar v => lookup (row, v) | _ => NONE
                    in
                      case (instTerm (row, bMap, s), pOpt, instTerm (row, bMap, obj)) of
                        (SOME sv, SOME pv, SOME ov) =>
                          let val tr = {s = sv, p = pv, obj = ov}
                          in if T.isWellFormedTriple {profile = T.Rdf1_2, generalized = false} tr then SOME tr else NONE end
                      | _ => NONE
                    end) template
                end) rows)
          in GraphResult (G.fromTriples ts) end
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
            (* Concise Bounded Description (CBD) *)
            fun cbd ([], vis, acc) = acc
              | cbd (u :: us, vis, acc) =
                  if List.exists (fn v => T.sameTerm (v, u)) vis then cbd (us, vis, acc)
                  else
                    let val outTs = G.match defG {s = SOME u, p = NONE, obj = NONE}
                        val nextBlanks = List.mapPartial (fn {obj, ...} => if T.isBlank obj then SOME obj else NONE) outTs
                    in cbd (nextBlanks @ us, u :: vis, G.addAll (outTs, acc)) end
          in GraphResult (cbd (nodes, [], G.empty)) end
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
              fun instantiateAll qTmpls =
                List.concat (List.map (fn row =>
                  let val bm = ref []
                  in
                    List.mapPartial (fn (s, p, obj, gOpt) =>
                      let
                        val gn =
                          case (gOpt, withGraph) of
                            (SOME gt, _) => Option.map T.NamedGraph (inst (row, bm, gt))
                          | (NONE, SOME wg) => SOME (T.NamedGraph (T.Iri wg))
                          | (NONE, NONE) => SOME T.DefaultGraph
                      in
                        case (inst (row, bm, s), inst (row, bm, p), inst (row, bm, obj), gn) of
                          (SOME sv, SOME pv, SOME ov, SOME gv) => SOME {s = sv, p = pv, obj = ov, g = gv}
                        | _ => NONE
                      end) qTmpls
                  end) rows)
              val dsAfterDel = List.foldl G.removeQuad ds (instantiateAll deleteQuads)
            in G.addQuads (instantiateAll insertQuads, dsAfterDel) end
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
      fun termEl (t : T.term) : Xml.node =
        case t of
          T.Iri u => #node ns "uri" [] [XmlBuild.txt u]
        | T.Blank id => #node ns "bnode" [] [XmlBuild.txt id]
        | T.Literal {lex, datatypeIri, lang, ...} =>
            let val attrs =
                  (case lang of SOME l => [XmlBuild.xmlLang l] | NONE => [])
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
          Xml.toString (XmlBuild.doc (#el ns "sparql" [#decl ns] [
            #node ns "head" [] (List.map (fn v => #node ns "variable" [XmlBuild.attr ("name", v)] []) vars),
            #node ns "results" [] (List.map (fn r =>
              #node ns "result" [] (List.map (fn (k, tv) => #node ns "binding" [XmlBuild.attr ("name", k)] [termEl tv]) r)) rows)
          ]))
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
                val dt = Xml.attrVal (el, "datatype")
            in
              case (lg, dt) of
                (SOME l, _) => SOME (T.langLit (lex, l))
              | (NONE, SOME d) => SOME (T.Literal {lex = lex, datatypeIri = d, lang = NONE, dir = NONE})
              | _ => SOME (T.stringLit lex)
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
