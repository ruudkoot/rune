(* RDF Patch 1.0 codec, structural diff, and transactional apply
   (docs/plans/lib/rdf.md, M4).

   Implements: RDF_PATCH *)
structure RdfPatch :> RDF_PATCH =
struct
  structure T = RdfTerm
  structure G = RdfGraph

  datatype op_item =
      Header of string * string
    | TxBegin
    | TxCommit
    | TxAbort
    | AddQuad of T.quad
    | DelQuad of T.quad
    | PrefixAdd of string * string
    | PrefixDel of string

  fun parse (limits : RdfLimits.limits) (s : string) : op_item list =
    if String.size s > #maxInputBytes limits then
      RdfError.fail (RdfError.LimitExceeded, "RDF-PATCH-SIZE", "RDF Patch input exceeds maxInputBytes")
    else
      let
        val maxOps = #maxTriples limits
        val lines = String.fields (fn c => c = #"\n") s
        val opts : RdfNTriples.parse_options = {profile = T.Rdf1_2, generalized = false, limits = limits}
        fun trailingOk [] = true
          | trailingOk (tok :: _) = String.isPrefix "#" tok
        fun parseOne (ln, raw) =
          let val t = Ascii.trim raw
          in
            if t = "" orelse String.isPrefix "#" t then NONE
            else if t = "TX ." then SOME TxBegin
            else if t = "TC ." then SOME TxCommit
            else if t = "TA ." then SOME TxAbort
            else if String.isPrefix "A " t then
              let val rest = String.extract (t, 2, NONE)
                  val qRef = ref (NONE : T.quad option)
                  val () = RdfNTriples.streamNQuadsLine opts ln rest (fn q => qRef := SOME q)
              in
                case !qRef of
                  SOME q => SOME (AddQuad q)
                | NONE => RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-A", "missing quad in A operation on line " ^ Int.toString ln)
              end
            else if String.isPrefix "D " t then
              let val rest = String.extract (t, 2, NONE)
                  val qRef = ref (NONE : T.quad option)
                  val () = RdfNTriples.streamNQuadsLine opts ln rest (fn q => qRef := SOME q)
              in
                case !qRef of
                  SOME q => SOME (DelQuad q)
                | NONE => RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-D", "missing quad in D operation on line " ^ Int.toString ln)
              end
            else if String.isPrefix "PA " t then
              let val toks = String.tokens Char.isSpace (String.extract (t, 3, NONE))
              in
                case toks of
                  pfx :: iriTok :: "." :: rest =>
                    if not (trailingOk rest) then
                      RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-PA", "trailing tokens after PA on line " ^ Int.toString ln)
                    else if not (String.isPrefix "<" iriTok andalso String.isSuffix ">" iriTok andalso String.size iriTok > 2) then
                      RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-PA", "expected <IRI> in PA on line " ^ Int.toString ln)
                    else
                      let val p = if String.isSuffix ":" pfx then String.substring (pfx, 0, String.size pfx - 1) else pfx
                          val u = String.substring (iriTok, 1, String.size iriTok - 2)
                      in
                        if T.isValidIri u then SOME (PrefixAdd (p, u))
                        else RdfError.fail (RdfError.IriError, "RDF-PATCH-PA", "invalid IRI in PA on line " ^ Int.toString ln)
                      end
                | _ => RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-PA", "malformed PA directive on line " ^ Int.toString ln)
              end
            else if String.isPrefix "PD " t then
              let val toks = String.tokens Char.isSpace (String.extract (t, 3, NONE))
              in
                case toks of
                  pfx :: "." :: rest =>
                    if not (trailingOk rest) then
                      RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-PD", "trailing tokens after PD on line " ^ Int.toString ln)
                    else
                      SOME (PrefixDel (if String.isSuffix ":" pfx then String.substring (pfx, 0, String.size pfx - 1) else pfx))
                | _ => RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-PD", "malformed PD directive on line " ^ Int.toString ln)
              end
            else if String.isPrefix "H " t then
              let
                val rest = Ascii.trim (String.extract (t, 2, NONE))
                val n = String.size rest
                fun findWs i =
                  if i >= n orelse Char.isSpace (String.sub (rest, i)) then i else findWs (i + 1)
                val kEnd = findWs 0
              in
                if kEnd = 0 orelse kEnd >= n then
                  RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-H", "malformed H header on line " ^ Int.toString ln)
                else
                  let
                    val k = String.substring (rest, 0, kEnd)
                    val afterK = Ascii.trim (String.extract (rest, kEnd, NONE))
                    val vRaw =
                      if String.isSuffix "." afterK then
                        Ascii.trim (String.substring (afterK, 0, String.size afterK - 1))
                      else afterK
                  in
                    if vRaw = "" then
                      RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-H", "empty H header value on line " ^ Int.toString ln)
                    else SOME (Header (k, vRaw))
                  end
              end
            else RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-OP", "unknown RDF Patch operation on line " ^ Int.toString ln ^ ": " ^ t)
          end
        fun lp (_, [], cnt, acc) = (ignore cnt; List.rev acc)
          | lp (ln, l :: ls, cnt, acc) =
              case parseOne (ln, l) of
                NONE => lp (ln + 1, ls, cnt, acc)
              | SOME item =>
                  let val c = cnt + 1
                  in
                    if c > maxOps then RdfError.fail (RdfError.LimitExceeded, "RDF-PATCH-MAX", "RDF Patch operation limit exceeded")
                    else lp (ln + 1, ls, c, item :: acc)
                  end
      in lp (1, lines, 0, []) end

  fun formatOp (item : op_item) : string =
    case item of
      Header (k, v) => "H " ^ k ^ " " ^ v ^ " .\n"
    | TxBegin => "TX .\n"
    | TxCommit => "TC .\n"
    | TxAbort => "TA .\n"
    | AddQuad q => "A " ^ RdfNTriples.formatQuad q
    | DelQuad q => "D " ^ RdfNTriples.formatQuad q
    | PrefixAdd (p, u) => "PA " ^ p ^ ": <" ^ u ^ "> .\n"
    | PrefixDel p => "PD " ^ p ^ ": .\n"

  fun toString ops = String.concat (List.map formatOp ops)

  fun diffGraphs {source, target} : op_item list =
    let
      val dels = List.map (fn {s, p, obj} => DelQuad {s = s, p = p, obj = obj, g = T.DefaultGraph}) (G.triples (G.diff (source, target)))
      val adds = List.map (fn {s, p, obj} => AddQuad {s = s, p = p, obj = obj, g = T.DefaultGraph}) (G.triples (G.diff (target, source)))
    in if null dels andalso null adds then [] else [TxBegin] @ dels @ adds @ [TxCommit] end

  fun diffDatasets {source, target} : op_item list =
    let
      val dels = List.mapPartial (fn q => if G.containsQuad (target, q) then NONE else SOME (DelQuad q)) (G.quads source)
      val adds = List.mapPartial (fn q => if G.containsQuad (source, q) then NONE else SOME (AddQuad q)) (G.quads target)
    in if null dels andalso null adds then [] else [TxBegin] @ dels @ adds @ [TxCommit] end

  fun applyToDataset (ops : op_item list, ds0 : G.dataset) : G.dataset =
    let
      fun step ([], cur, savedOpt) = Option.getOpt (savedOpt, cur)
        | step (op1 :: rest, cur, savedOpt) =
            case op1 of
              TxBegin => step (rest, cur, SOME (Option.getOpt (savedOpt, cur)))
            | TxCommit => step (rest, cur, NONE)
            | TxAbort => step (rest, Option.getOpt (savedOpt, cur), NONE)
            | AddQuad q => step (rest, G.addQuad (q, cur), savedOpt)
            | DelQuad q => step (rest, G.removeQuad (q, cur), savedOpt)
            | Header _ => step (rest, cur, savedOpt)
            | PrefixAdd _ => step (rest, cur, savedOpt)
            | PrefixDel _ => step (rest, cur, savedOpt)
    in step (ops, ds0, NONE) end

  fun applyToGraph (ops, g) = G.defaultGraph (applyToDataset (ops, G.fromGraph g))
end
