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
    let
      val lines = String.fields (fn c => c = #"\n") s
      val opts : RdfNTriples.parse_options = {profile = T.Rdf1_2, generalized = false, limits = limits}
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
            in Option.map AddQuad (!qRef) end
          else if String.isPrefix "D " t then
            let val rest = String.extract (t, 2, NONE)
                val qRef = ref (NONE : T.quad option)
                val () = RdfNTriples.streamNQuadsLine opts ln rest (fn q => qRef := SOME q)
            in Option.map DelQuad (!qRef) end
          else if String.isPrefix "PA " t then
            let val toks = String.tokens Char.isSpace (String.extract (t, 3, NONE))
            in
              case toks of
                pfx :: iriTok :: "." :: _ =>
                  let val p = if String.isSuffix ":" pfx then String.substring (pfx, 0, String.size pfx - 1) else pfx
                      val u = if String.isPrefix "<" iriTok andalso String.isSuffix ">" iriTok then
                                String.substring (iriTok, 1, String.size iriTok - 2) else iriTok
                  in SOME (PrefixAdd (p, u)) end
              | _ => RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-PA", "malformed PA directive on line " ^ Int.toString ln)
            end
          else if String.isPrefix "PD " t then
            let val toks = String.tokens Char.isSpace (String.extract (t, 3, NONE))
            in
              case toks of
                pfx :: "." :: _ =>
                  SOME (PrefixDel (if String.isSuffix ":" pfx then String.substring (pfx, 0, String.size pfx - 1) else pfx))
              | _ => RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-PD", "malformed PD directive on line " ^ Int.toString ln)
            end
          else if String.isPrefix "H " t then
            let val rest = String.extract (t, 2, NONE)
                val toks = String.tokens Char.isSpace rest
            in
              case toks of
                k :: v :: _ => SOME (Header (k, v))
              | _ => RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-H", "malformed H header on line " ^ Int.toString ln)
            end
          else RdfError.fail (RdfError.SyntaxError, "RDF-PATCH-OP", "unknown RDF Patch operation on line " ^ Int.toString ln ^ ": " ^ t)
        end
      fun lp (_, [], acc) = List.rev acc
        | lp (ln, l :: ls, acc) =
            case parseOne (ln, l) of
              NONE => lp (ln + 1, ls, acc)
            | SOME item => lp (ln + 1, ls, item :: acc)
    in lp (1, lines, []) end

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
      fun step ([], cur, _) = cur
        | step (op1 :: rest, cur, savedOpt) =
            case op1 of
              TxBegin => step (rest, cur, SOME cur)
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
