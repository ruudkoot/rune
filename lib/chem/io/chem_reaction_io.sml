(* Chemical reaction I/O codecs: Reaction SMILES/SMIRKS and MDL RXN V2000/V3000
   and RDfile parsers and writers.

   Implements: CHEM_REACTION_IO *)
structure ChemReactionIo :> CHEM_REACTION_IO =
struct
  fun isDigit (c : char) : bool = c >= #"0" andalso c <= #"9"
  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trim (s : string) : string =
    Substring.string
      (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))

  fun stripUtf8Bom (s : string) : string =
    if String.size s >= 3
       andalso Char.ord (String.sub (s, 0)) = 239
       andalso Char.ord (String.sub (s, 1)) = 187
       andalso Char.ord (String.sub (s, 2)) = 191
    then String.substring (s, 3, String.size s - 3)
    else s

  fun splitLines (s0 : string) : string list =
    let
      val s = stripUtf8Bom s0
      val n = String.size s
      fun go (i, start, acc) =
        if i >= n then
          if start >= n then List.rev acc
          else List.rev (String.substring (s, start, n - start) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\n" then
              go (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
            else if c = #"\r" then
              let
                val ln = String.substring (s, start, i - start)
                val nextI = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
              in
                go (nextI, nextI, ln :: acc)
              end
            else go (i + 1, start, acc)
          end
    in
      go (0, 0, [])
    end

  fun splitFields (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i = if i < n andalso isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun takeTok i = if i < n andalso not (isSpace (String.sub (s, i))) then takeTok (i + 1) else i
      fun go (i, acc) =
        let val i0 = skipWs i
        in
          if i0 >= n then List.rev acc
          else
            let val i1 = takeTok i0
            in go (i1, String.substring (s, i0, i1 - i0) :: acc)
            end
        end
    in
      go (0, [])
    end

  fun sliceSafe (s : string, lo : int, hi : int) : string =
    let
      val n = String.size s
      val a = Int.max (0, Int.min (lo, n))
      val b = Int.max (a, Int.min (hi, n))
    in
      String.substring (s, a, b - a)
    end

  fun sliceTrim (s : string, lo : int, hi : int) : string =
    trim (sliceSafe (s, lo, hi))

  fun padLeft (width : int, s : string) : string =
    let val n = String.size s
    in
      if n >= width then s
      else String.implode (List.tabulate (width - n, fn _ => #" ")) ^ s
    end

  fun fmtIntWidth (width : int, n : int) : string =
    let
      val raw = Int.toString n
      val ascii = String.map (fn c => if c = #"~" then #"-" else c) raw
    in
      padLeft (width, ascii)
    end

  fun parseIntInfStrict (s : string, ctx : string) : IntInf.int =
    let
      val t = trim s
      val n = String.size t
      fun ok i =
        if i >= n then true
        else isDigit (String.sub (t, i)) andalso ok (i + 1)
    in
      if n = 0 then
        ChemError.fail (ChemError.Format, "RXN-INT", "empty integer in " ^ ctx)
      else
        let
          val c0 = String.sub (t, 0)
          val (isNeg, start) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
        in
          if start >= n orelse not (ok start) then
            ChemError.fail (ChemError.Format, "RXN-INT",
              "invalid integer '" ^ s ^ "' in " ^ ctx)
          else
            let
              val digits = if start = 0 then t else String.substring (t, start, n - start)
              val smlStr = if isNeg then "~" ^ digits else digits
            in
              case IntInf.fromString smlStr of
                SOME v => v
              | NONE => ChemError.fail (ChemError.Format, "RXN-INT",
                  "invalid integer '" ^ s ^ "' in " ^ ctx)
            end
        end
    end

  fun parseIntStrict (s : string, ctx : string) : int =
    let
      val v = parseIntInfStrict (s, ctx)
      val minI = IntInf.fromInt (Option.getOpt (Int.minInt, ~1073741824))
      val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
    in
      if IntInf.< (v, minI) orelse IntInf.> (v, maxI) then
        ChemError.fail (ChemError.LimitExceeded, "RXN-INT-RANGE",
          "integer out of range in " ^ ctx)
      else IntInf.toInt v
    end

  fun checkInputLimit (lim : ChemLimits.limits, s : string, code : string) : unit =
    (ChemLimits.validate lim;
     if IntInf.> (IntInf.fromInt (String.size s), #maxInputBytes lim) then
       ChemError.fail (ChemError.LimitExceeded, code,
         "input byte length exceeds maxInputBytes")
     else ())

  (* ---- Reaction SMILES / SMIRKS ---- *)

  fun splitTopLevelDots (s : string) : string list =
    let
      val t = trim s
      val n = String.size t
    in
      if n = 0 then []
      else
        let
          fun loop (i, paren, inBrk, start, acc) =
            if i >= n then
              let val seg = String.substring (t, start, n - start)
              in
                if seg = "" then
                  ChemError.fail (ChemError.Syntax, "RXN-DOT-TRAIL",
                    "trailing '.' in reaction component list")
                else List.rev (seg :: acc)
              end
            else
              let val c = String.sub (t, i)
              in
                if inBrk then
                  if c = #"]" then loop (i + 1, paren, false, start, acc)
                  else loop (i + 1, paren, true, start, acc)
                else if c = #"[" then loop (i + 1, paren, true, start, acc)
                else if c = #"(" then loop (i + 1, paren + 1, false, start, acc)
                else if c = #")" then loop (i + 1, Int.max (0, paren - 1), false, start, acc)
                else if c = #"." andalso paren = 0 then
                  let val seg = String.substring (t, start, i - start)
                  in
                    if seg = "" then
                      ChemError.fail (ChemError.Syntax, "RXN-DOT-EMPTY",
                        "empty component around '.' in reaction SMILES/SMIRKS")
                    else loop (i + 1, 0, false, i + 1, seg :: acc)
                  end
                else loop (i + 1, paren, false, start, acc)
              end
        in
          loop (0, 0, false, 0, [])
        end
    end

  fun splitReactionArrows (s : string) : string * string * string =
    let
      val n = String.size s
      fun findArrows (i, inBrk, acc) =
        if i >= n then List.rev acc
        else
          let val c = String.sub (s, i)
          in
            if inBrk then
              if c = #"]" then findArrows (i + 1, false, acc)
              else findArrows (i + 1, true, acc)
            else if c = #"[" then findArrows (i + 1, true, acc)
            else if c = #">" then findArrows (i + 1, false, i :: acc)
            else findArrows (i + 1, false, acc)
          end
    in
      case findArrows (0, false, []) of
        [p1, p2] =>
          (String.substring (s, 0, p1),
           String.substring (s, p1 + 1, p2 - p1 - 1),
           String.substring (s, p2 + 1, n - p2 - 1))
      | _ =>
          ChemError.fail (ChemError.Reaction, "RXN-SMIRKS-ARROWS",
            "Reaction SMILES/SMIRKS must contain exactly two '>' separators")
    end

  fun parseReactionComponent (lim : ChemLimits.limits, compStr : string) : ChemMol.t * string =
    let
      val c = trim compStr
      val tmplMol = ChemReaction.templateMolFromSmarts lim c
      val smiOk =
        SOME (ChemSmiles.parseUnsanitized lim c)
        handle ChemError.Error _ => NONE
    in
      case smiOk of
        SOME m =>
          (ignore (ChemSmarts.compileWith lim c handle ChemError.Error _ => ChemSmarts.compile "*");
           (m, c))
      | NONE =>
          (ignore (ChemSmarts.compileWith lim c);
           (tmplMol, c))
    end

  fun parseSmirksWith (lim : ChemLimits.limits) (raw : string) : ChemReaction.reaction =
    let
      val () = checkInputLimit (lim, raw, "RXN-SMIRKS-BYTES")
      val t = trim (stripUtf8Bom raw)
      val n = String.size t
      val () =
        if n = 0 then
          ChemError.fail (ChemError.Syntax, "RXN-SMIRKS-EMPTY", "empty Reaction SMILES/SMIRKS")
        else ()
      fun findWs i =
        if i >= n then n
        else if isSpace (String.sub (t, i)) then i
        else findWs (i + 1)
      val coreEnd = findWs 0
      val coreStr = String.substring (t, 0, coreEnd)
      val tailStr = trim (String.substring (t, coreEnd, n - coreEnd))
      val (cxProps, titleStr) =
        if tailStr = "" then ([], "")
        else if String.sub (tailStr, 0) = #"|" then
          let
            val m = String.size tailStr
            fun findBar i =
              if i >= m then NONE
              else if String.sub (tailStr, i) = #"|" then SOME i
              else findBar (i + 1)
          in
            case findBar 1 of
              NONE =>
                ChemError.fail (ChemError.Syntax, "RXN-CX-UNCLOSED",
                  "unclosed '|' in CXSMILES reaction extension")
            | SOME endB =>
                let
                  val cxBody = String.substring (tailStr, 1, endB - 1)
                  val restT = trim (String.substring (tailStr, endB + 1, m - endB - 1))
                in
                  ([("cxsmiles", cxBody)], restT)
                end
          end
        else ([], tailStr)

      val (rPart, aPart, pPart) = splitReactionArrows coreStr
      val rComps = splitTopLevelDots rPart
      val aComps = splitTopLevelDots aPart
      val pComps = splitTopLevelDots pPart

      val rParsed = List.map (fn s => parseReactionComponent (lim, s)) rComps
      val aParsed = List.map (fn s => parseReactionComponent (lim, s)) aComps
      val pParsed = List.map (fn s => parseReactionComponent (lim, s)) pComps
    in
      ChemReaction.fromTemplates {
        reactants = List.map #1 rParsed,
        agents = List.map #1 aParsed,
        products = List.map #1 pParsed,
        reactantSmarts = SOME (List.map #2 rParsed),
        agentSmarts = SOME (List.map #2 aParsed),
        productSmarts = SOME (List.map #2 pParsed),
        props = cxProps,
        title = titleStr
      }
    end

  fun parseSmirks (s : string) : ChemReaction.reaction =
    parseSmirksWith ChemLimits.defaults s

  fun toSmirks (rxn : ChemReaction.reaction) : string =
    let
      fun molListToSmiles ms =
        List.map (ChemSmiles.toSmiles {isomeric = true, canonical = false, kekule = false}) ms
      val {reactantSmarts, agentSmarts, productSmarts} = ChemReaction.templateSmarts rxn
      val rStrs =
        case reactantSmarts of
          SOME ss => ss
        | NONE => molListToSmiles (ChemReaction.reactants rxn)
      val aStrs =
        case agentSmarts of
          SOME ss => ss
        | NONE => molListToSmiles (ChemReaction.agents rxn)
      val pStrs =
        case productSmarts of
          SOME ss => ss
        | NONE => molListToSmiles (ChemReaction.products rxn)
      val core =
        String.concatWith "." rStrs ^ ">" ^ String.concatWith "." aStrs ^ ">"
        ^ String.concatWith "." pStrs
      val cxSuffix =
        case List.find (fn (k, _) => k = "cxsmiles") (ChemReaction.props rxn) of
          SOME (_, cx) => if cx = "" then "" else " |" ^ cx ^ "|"
        | NONE => ""
    in
      core ^ cxSuffix
    end

  (* ---- MDL RXN V2000 & V3000 ---- *)

  fun sanitizeRxnTitle (s : string) : string =
    let val clean = String.map (fn c => if c = #"\n" orelse c = #"\r" then #" " else c) s
    in
      if String.size clean > 80 then String.substring (clean, 0, 80) else clean
    end

  fun toRxnV2000 (rxn : ChemReaction.reaction) : string =
    let
      val rs = ChemReaction.reactants rxn
      val ps = ChemReaction.products rxn
      val ags = ChemReaction.agents rxn
      val nR = List.length rs
      val nP = List.length ps
      val nA = List.length ags
      val () =
        if nR > 999 orelse nP > 999 orelse nA > 999 then
          ChemError.fail (ChemError.Format, "RXN-V2000-LIMIT",
            "RXN V2000 supports at most 999 reactants, products, and agents")
        else ()
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf, "$RXN\n")
      val () = CharBuf.pushString (buf, sanitizeRxnTitle (ChemReaction.title rxn) ^ "\n")
      val () = CharBuf.pushString (buf, "      RuneChem\n\n")
      val countsSuffix = if nA > 0 then fmtIntWidth (3, nA) else ""
      val () = CharBuf.pushString (buf,
        fmtIntWidth (3, nR) ^ fmtIntWidth (3, nP) ^ countsSuffix ^ "\n")
      fun emitMol m =
        (CharBuf.pushString (buf, "$MOL\n");
         CharBuf.pushString (buf, ChemMolFile.toMolV2000 m))
    in
      List.app emitMol rs;
      List.app emitMol ps;
      List.app emitMol ags;
      CharBuf.toString buf
    end

  fun extractV3000CtabLines (molStr : string) : string list =
    let
      val lines = splitLines molStr
      fun dropUntilCtab [] = []
        | dropUntilCtab (ln :: lns) =
            if String.isPrefix "M  V30 BEGIN CTAB" (trim ln) then ln :: lns
            else dropUntilCtab lns
      fun takeThroughEndCtab ([], acc) = List.rev acc
        | takeThroughEndCtab (ln :: lns, acc) =
            if String.isPrefix "M  V30 END CTAB" (trim ln) then List.rev (ln :: acc)
            else takeThroughEndCtab (lns, ln :: acc)
    in
      takeThroughEndCtab (dropUntilCtab lines, [])
    end

  fun toRxnV3000 (rxn : ChemReaction.reaction) : string =
    let
      val rs = ChemReaction.reactants rxn
      val ps = ChemReaction.products rxn
      val ags = ChemReaction.agents rxn
      val nR = List.length rs
      val nP = List.length ps
      val nA = List.length ags
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf, "$RXN V3000\n")
      val () = CharBuf.pushString (buf, sanitizeRxnTitle (ChemReaction.title rxn) ^ "\n")
      val () = CharBuf.pushString (buf, "      RuneChem\n\n")
      val agStr = if nA > 0 then " " ^ Int.toString nA else ""
      val () = CharBuf.pushString (buf,
        "M  V30 COUNTS " ^ Int.toString nR ^ " " ^ Int.toString nP ^ agStr ^ "\n")
      fun emitGroup (tag : string, ms : ChemMol.t list) : unit =
        (CharBuf.pushString (buf, "M  V30 BEGIN " ^ tag ^ "\n");
         List.app (fn m =>
           List.app (fn ln =>
             (CharBuf.pushString (buf, ln); CharBuf.pushChar (buf, #"\n")))
             (extractV3000CtabLines (ChemMolFile.toMolV3000 m))) ms;
         CharBuf.pushString (buf, "M  V30 END " ^ tag ^ "\n"))
    in
      emitGroup ("REACTANT", rs);
      emitGroup ("PRODUCT", ps);
      if nA > 0 then emitGroup ("AGENT", ags) else ();
      CharBuf.pushString (buf, "M  END\n");
      CharBuf.toString buf
    end

  fun parseRxnV2000Lines (lim : ChemLimits.limits, titleStr : string,
                          countsLine : string, restLines : string list) : ChemReaction.reaction =
    let
      val nR = parseIntStrict (sliceSafe (countsLine, 0, 3), "RXN V2000 reactant count")
      val nP = parseIntStrict (sliceSafe (countsLine, 3, 6), "RXN V2000 product count")
      val nA =
        let val sA = sliceTrim (countsLine, 6, 9)
        in if sA = "" then 0 else parseIntStrict (sA, "RXN V2000 agent count")
        end
      val () =
        if nR < 0 orelse nP < 0 orelse nA < 0 then
          ChemError.fail (ChemError.Format, "RXN-NEG-COUNTS",
            "negative component counts in RXN V2000")
        else if nR + nP + nA > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "RXN-MAX-COMPS",
            "RXN component count exceeds limits")
        else ()
      val totalNeeded = nR + nP + nA

      fun collectMolBlocks ([], curOpt, acc) =
            (case curOpt of
               NONE => List.rev acc
             | SOME cur => List.rev (String.concatWith "\n" (List.rev cur) ^ "\n" :: acc))
        | collectMolBlocks (ln :: lns, curOpt, acc) =
            if trim ln = "$MOL" then
              let
                val acc' =
                  case curOpt of
                    NONE => acc
                  | SOME cur => (String.concatWith "\n" (List.rev cur) ^ "\n") :: acc
              in
                collectMolBlocks (lns, SOME [], acc')
              end
            else
              case curOpt of
                NONE => collectMolBlocks (lns, NONE, acc)
              | SOME cur => collectMolBlocks (lns, SOME (ln :: cur), acc)

      val blocks = collectMolBlocks (restLines, NONE, [])
      val () =
        if List.length blocks <> totalNeeded then
          ChemError.fail (ChemError.Format, "RXN-MOL-COUNT",
            "expected " ^ Int.toString totalNeeded ^ " $MOL blocks in RXN, found "
            ^ Int.toString (List.length blocks))
        else ()

      val mols = List.map (ChemMolFile.parseMolWith lim) blocks
      fun takeN (0, xs) = ([], xs)
        | takeN (_, []) = ([], [])
        | takeN (k, x :: xs) =
            let val (a, b) = takeN (k - 1, xs)
            in (x :: a, b)
            end
      val (rMols, afterR) = takeN (nR, mols)
      val (pMols, aMols) = takeN (nP, afterR)
    in
      ChemReaction.fromParts {
        reactants = rMols,
        agents = aMols,
        products = pMols,
        props = [],
        title = titleStr
      }
    end

  fun parseV3000CtabBlock (lim : ChemLimits.limits, ctabLines : string list) : ChemMol.t =
    let
      val hdr = "\n  RuneChem          2D\n\n  0  0  0     0  0            999 V3000\n"
      val body = String.concatWith "\n" ctabLines ^ "\nM  END\n"
    in
      ChemMolFile.parseMolWith lim (hdr ^ body)
    end

  fun parseRxnV3000Lines (lim : ChemLimits.limits, titleStr : string,
                          restLines : string list) : ChemReaction.reaction =
    let
      datatype sec = Top | ReactSec | ProdSec | AgentSec
      val secRef = ref Top
      val inCtab = ref false
      val ctabLinesRev = ref ([] : string list)
      val rListRev = ref ([] : ChemMol.t list)
      val pListRev = ref ([] : ChemMol.t list)
      val aListRev = ref ([] : ChemMol.t list)
      val compCount = ref 0
      val expectedCounts = ref (NONE : (int * int * int) option)

      fun joinContinuations ([], acc) = List.rev acc
        | joinContinuations (ln :: lns, acc) =
            let val t = trim ln
            in
              if String.isPrefix "M  V30 " t andalso String.isSuffix "-" t then
                let
                  val cb = CharBuf.new 128
                  val () = CharBuf.pushString (cb, String.substring (t, 0, String.size t - 1))
                  fun gather [] = (CharBuf.toString cb, [])
                    | gather (l2 :: rest2) =
                        let val t2 = trim l2
                        in
                          if String.isPrefix "M  V30 " t2 then
                            let val body2 = String.substring (t2, 7, String.size t2 - 7)
                            in
                              if String.isSuffix "-" body2 then
                                (CharBuf.pushString (cb, String.substring (body2, 0, String.size body2 - 1));
                                 gather rest2)
                              else
                                (CharBuf.pushString (cb, body2);
                                 (CharBuf.toString cb, rest2))
                            end
                          else (CharBuf.toString cb, l2 :: rest2)
                        end
                  val (joined, rem) = gather lns
                in
                  joinContinuations (rem, joined :: acc)
                end
              else joinContinuations (lns, ln :: acc)
            end

      val lines = joinContinuations (restLines, [])
      val sawMend = ref false

      fun finishCtab () =
        let
          val () =
            if !compCount >= #maxAtoms lim then
              ChemError.fail (ChemError.LimitExceeded, "RXN-MAX-COMPS",
                "RXN V3000 component count exceeds limits")
            else ()
          val m = parseV3000CtabBlock (lim, List.rev (!ctabLinesRev))
        in
          inCtab := false;
          ctabLinesRev := [];
          compCount := !compCount + 1;
          case !secRef of
            ReactSec => rListRev := m :: !rListRev
          | ProdSec => pListRev := m :: !pListRev
          | AgentSec => aListRev := m :: !aListRev
          | Top => ()
        end

      fun step ln =
        let val t = trim ln
        in
          if t = "M  END" then sawMend := true
          else if not (String.isPrefix "M  V30 " t) then ()
          else
            let
              val payload = trim (String.substring (t, 7, String.size t - 7))
              val toks = splitFields payload
            in
              if !inCtab then
                (ctabLinesRev := ln :: !ctabLinesRev;
                 case toks of
                   ["END", "CTAB"] => finishCtab ()
                 | _ => ())
              else
                case (!secRef, toks) of
                  (Top, "COUNTS" :: nrS :: npS :: restS) =>
                    let
                      val nrInf = parseIntInfStrict (nrS, "RXN V3000 reactants")
                      val npInf = parseIntInfStrict (npS, "RXN V3000 products")
                      val naInf =
                        case restS of
                          naS :: _ => parseIntInfStrict (naS, "RXN V3000 agents")
                        | [] => IntInf.fromInt 0
                      val zero = IntInf.fromInt 0
                      val totalInf = IntInf.+ (nrInf, IntInf.+ (npInf, naInf))
                    in
                      if IntInf.< (nrInf, zero) orelse IntInf.< (npInf, zero) orelse IntInf.< (naInf, zero) then
                        ChemError.fail (ChemError.Format, "RXN-V30-NEG",
                          "negative counts in RXN V3000")
                      else if IntInf.> (totalInf, IntInf.fromInt (#maxAtoms lim)) then
                        ChemError.fail (ChemError.LimitExceeded, "RXN-MAX-COMPS",
                          "RXN V3000 component count exceeds limits")
                      else
                        expectedCounts := SOME (IntInf.toInt nrInf, IntInf.toInt npInf, IntInf.toInt naInf)
                    end
                | (Top, ["BEGIN", "REACTANT"]) => secRef := ReactSec
                | (Top, ["BEGIN", "PRODUCT"]) => secRef := ProdSec
                | (Top, ["BEGIN", "AGENT"]) => secRef := AgentSec
                | (ReactSec, ["END", "REACTANT"]) => secRef := Top
                | (ProdSec, ["END", "PRODUCT"]) => secRef := Top
                | (AgentSec, ["END", "AGENT"]) => secRef := Top
                | (_, ["BEGIN", "CTAB"]) =>
                    (inCtab := true; ctabLinesRev := [ln])
                | _ => ()
            end
        end

      val () = List.app step lines
      val () =
        if !inCtab then
          ChemError.fail (ChemError.Format, "RXN-V30-TRUNC",
            "unterminated CTAB block in RXN V3000")
        else if not (!sawMend) then
          ChemError.fail (ChemError.Format, "RXN-V30-MEND",
            "missing M  END in RXN V3000")
        else ()
      val rList = List.rev (!rListRev)
      val pList = List.rev (!pListRev)
      val aList = List.rev (!aListRev)
      val () =
        case !expectedCounts of
          NONE => ()
        | SOME (er, ep, ea) =>
            if List.length rList <> er orelse List.length pList <> ep
               orelse List.length aList <> ea
            then ChemError.fail (ChemError.Format, "RXN-V30-CNT",
              "RXN V3000 COUNTS mismatch")
            else ()
    in
      ChemReaction.fromParts {
        reactants = rList,
        agents = aList,
        products = pList,
        props = [],
        title = titleStr
      }
    end

  fun parseRxnLines (lim : ChemLimits.limits, lines : string list) : ChemReaction.reaction =
    case lines of
      hdr :: titleLn :: _ :: _ :: rest =>
        let val hTrim = trim hdr
        in
          if hTrim = "$RXN V3000" then
            parseRxnV3000Lines (lim, trim titleLn, rest)
          else if hTrim = "$RXN" then
            (case rest of
               countsLn :: molLines =>
                 parseRxnV2000Lines (lim, trim titleLn, countsLn, molLines)
             | [] =>
                 ChemError.fail (ChemError.Format, "RXN-COUNTS",
                   "missing counts line in RXN V2000"))
          else
            ChemError.fail (ChemError.Format, "RXN-HEADER",
              "expected '$RXN' or '$RXN V3000' header")
        end
    | _ =>
        ChemError.fail (ChemError.Format, "RXN-HEADER",
          "MDL RXN record requires at least 4 header lines")

  fun parseRxnWith (lim : ChemLimits.limits) (s : string) : ChemReaction.reaction =
    (checkInputLimit (lim, s, "RXN-INPUT-BYTES");
     parseRxnLines (lim, splitLines s))

  fun parseRxn (s : string) : ChemReaction.reaction =
    parseRxnWith ChemLimits.defaults s

  (* ---- MDL RDfile ---- *)

  fun parseRdfileWith (lim : ChemLimits.limits) (s : string) : ChemReaction.reaction list =
    let
      val () = checkInputLimit (lim, s, "RDF-INPUT-BYTES")
      val lines = splitLines s
    in
      case lines of
        [] => ChemError.fail (ChemError.Format, "RDF-HEADER", "empty RDfile")
      | hdr :: rest0 =>
          if not (String.isPrefix "$RDFILE" (trim hdr)) then
            ChemError.fail (ChemError.Format, "RDF-HEADER", "expected '$RDFILE' header")
          else
            let
              val rest1 =
                case rest0 of
                  ln :: more =>
                    if String.isPrefix "$DATM" (trim ln) then more else rest0
                | [] => []

              fun isRecordStart (t : string) : bool =
                String.isPrefix "$RFMT" t
                orelse String.isPrefix "$MFMT" t
                orelse t = "$RXN"
                orelse t = "$RXN V3000"

              fun splitDataAndRest ([], curKeyOpt, curValLines, propsRev) =
                    let
                      val propsRev' =
                        case curKeyOpt of
                          NONE => propsRev
                        | SOME k => (k, String.concatWith "\n" (List.rev curValLines)) :: propsRev
                    in
                      (List.rev propsRev', [])
                    end
                | splitDataAndRest (ln :: lns, curKeyOpt, curValLines, propsRev) =
                    let val t = trim ln
                    in
                      if isRecordStart t then
                        let
                          val propsRev' =
                            case curKeyOpt of
                              NONE => propsRev
                            | SOME k => (k, String.concatWith "\n" (List.rev curValLines)) :: propsRev
                        in
                          (List.rev propsRev', ln :: lns)
                        end
                      else if String.isPrefix "$DTYPE" t then
                        let
                          val propsRev' =
                            case curKeyOpt of
                              NONE => propsRev
                            | SOME k => (k, String.concatWith "\n" (List.rev curValLines)) :: propsRev
                          val kStr = trim (String.substring (t, 6, String.size t - 6))
                        in
                          splitDataAndRest (lns, SOME kStr, [], propsRev')
                        end
                      else if String.isPrefix "$DATUM" t then
                        let val vStr = trim (String.substring (t, 6, String.size t - 6))
                        in splitDataAndRest (lns, curKeyOpt, [vStr], propsRev)
                        end
                      else
                        case curKeyOpt of
                          NONE => splitDataAndRest (lns, NONE, [], propsRev)
                        | SOME _ => splitDataAndRest (lns, curKeyOpt, ln :: curValLines, propsRev)
                    end

              fun takeUntilDataOrRec ([], acc) = (List.rev acc, [])
                | takeUntilDataOrRec (ln :: lns, acc) =
                    let val t = trim ln
                    in
                      if String.isPrefix "$DTYPE" t
                         orelse String.isPrefix "$RFMT" t
                         orelse String.isPrefix "$MFMT" t
                         orelse (not (List.null acc)
                                 andalso (t = "$RXN" orelse t = "$RXN V3000"))
                      then (List.rev acc, ln :: lns)
                      else takeUntilDataOrRec (lns, ln :: acc)
                    end

              fun parseRecords ([], acc) = List.rev acc
                | parseRecords (ln :: lns, acc) =
                    let val t = trim ln
                    in
                      if t = "" then parseRecords (lns, acc)
                      else if String.isPrefix "$RFMT" t then
                        let
                          val afterRfmt =
                            case lns of
                              l2 :: more2 =>
                                if String.isPrefix "$RIREG" (trim l2)
                                   orelse String.isPrefix "$REREG" (trim l2)
                                then more2
                                else lns
                            | [] => []
                          val (rxnBodyLines, afterBody) = takeUntilDataOrRec (afterRfmt, [])
                          val baseRxn = parseRxnLines (lim, rxnBodyLines)
                          val (recProps, nextRecLines) = splitDataAndRest (afterBody, NONE, [], [])
                          val fullRxn = ChemReaction.fromParts {
                            reactants = ChemReaction.reactants baseRxn,
                            agents = ChemReaction.agents baseRxn,
                            products = ChemReaction.products baseRxn,
                            props = ChemReaction.props baseRxn @ recProps,
                            title = ChemReaction.title baseRxn
                          }
                        in
                          parseRecords (nextRecLines, fullRxn :: acc)
                        end
                      else if t = "$RXN" orelse t = "$RXN V3000" then
                        let
                          val (rxnBodyLines, afterBody) = takeUntilDataOrRec (ln :: lns, [])
                          val baseRxn = parseRxnLines (lim, rxnBodyLines)
                          val (recProps, nextRecLines) = splitDataAndRest (afterBody, NONE, [], [])
                          val fullRxn = ChemReaction.fromParts {
                            reactants = ChemReaction.reactants baseRxn,
                            agents = ChemReaction.agents baseRxn,
                            products = ChemReaction.products baseRxn,
                            props = ChemReaction.props baseRxn @ recProps,
                            title = ChemReaction.title baseRxn
                          }
                        in
                          parseRecords (nextRecLines, fullRxn :: acc)
                        end
                      else if String.isPrefix "$MFMT" t then
                        let
                          val (molLines, afterBody) = takeUntilDataOrRec (lns, [])
                          val mol = ChemMolFile.parseMolWith lim (String.concatWith "\n" molLines ^ "\n")
                          val (recProps, nextRecLines) = splitDataAndRest (afterBody, NONE, [], [])
                          val molRxn = ChemReaction.fromParts {
                            reactants = [mol],
                            agents = [],
                            products = [],
                            props = recProps,
                            title = ChemMol.title mol
                          }
                        in
                          parseRecords (nextRecLines, molRxn :: acc)
                        end
                      else
                        ChemError.fail (ChemError.Format, "RDF-RECORD",
                          "unexpected line in RDfile: " ^ ln)
                    end
            in
              parseRecords (rest1, [])
            end
    end

  fun parseRdfile (s : string) : ChemReaction.reaction list =
    parseRdfileWith ChemLimits.defaults s

  fun toRdfile (rxns : ChemReaction.reaction list) : string =
    let
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf, "$RDFILE 1\n")
      val () = CharBuf.pushString (buf, "$DATM    2026-12-21\n")
      fun needsV3000 (rxn : ChemReaction.reaction) : bool =
        let
          val rs = ChemReaction.reactants rxn
          val ags = ChemReaction.agents rxn
          val ps = ChemReaction.products rxn
        in
          List.length rs > 999 orelse List.length ps > 999 orelse List.length ags > 999
          orelse List.exists (fn m =>
            ChemMol.atomCount m > 999
            orelse ChemMol.bondCount m > 999
            orelse not (List.null (ChemMol.stereoGroups m)))
            (rs @ ags @ ps)
        end
      fun cleanKey k =
        String.map (fn c => if c = #"\n" orelse c = #"\r" then #" " else c) k
      fun emitOne (idx, rxn) =
        let
          val rxnBlock =
            if needsV3000 rxn then toRxnV3000 rxn else toRxnV2000 rxn
        in
          CharBuf.pushString (buf, "$RFMT $RIREG " ^ Int.toString idx ^ "\n");
          CharBuf.pushString (buf, rxnBlock);
          List.app (fn (k, v) =>
            if k = "cxsmiles" then ()
            else
              (CharBuf.pushString (buf, "$DTYPE " ^ cleanKey k ^ "\n");
               CharBuf.pushString (buf, "$DATUM " ^ v ^ "\n")))
            (ChemReaction.props rxn)
        end
      fun loop (_, []) = ()
        | loop (i, r :: rs) = (emitOne (i, r); loop (i + 1, rs))
    in
      loop (1, rxns);
      CharBuf.toString buf
    end
end
