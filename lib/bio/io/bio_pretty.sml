(* Demand-loaded human-readable lib/pretty layout and structured lib/json
   export formatters for lib/bio data structures. *)

(* Implements: BIO_PRETTY *)
structure BioPretty :> BIO_PRETTY =
struct
  (* ---- Types ---- *)

  datatype role =
      HeaderRole
    | IdRole
    | BaseARole
    | BaseCRole
    | BaseGRole
    | BaseTRole
    | AmbigRole
    | GapRole
    | MatchRole
    | MismatchRole
    | CoordRole
    | MetricRole
    | BranchRole

  (* ---- Formatting Helpers ---- *)

  fun ann (r : role, s : string) : role Pretty.doc =
    Pretty.annotate (r, Pretty.text s)

  fun txt (s : string) : role Pretty.doc = Pretty.text s

  fun tildeToMinus (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun fmtInt (n : int) : string = tildeToMinus (Int.toString n)
  fun fmtInt64 (n : Int64.int) : string = tildeToMinus (Int64.toString n)
  fun fmtIntInf (n : IntInf.int) : string = tildeToMinus (IntInf.toString n)

  fun sanitizeText (s : string) : string =
    String.map (fn c =>
      let val code = Char.ord c in
        if c = #"\t" orelse c = #"\n" orelse c = #"\r" then #" "
        else if code < 32 orelse code = 127 then #"?"
        else c
      end) s

  fun truncateLabel (maxLen : int, s : string) : string =
    let
      val clean = sanitizeText s
    in
      if String.size clean <= maxLen then clean
      else if maxLen <= 3 then String.substring (clean, 0, Int.max (0, maxLen))
      else String.substring (clean, 0, maxLen - 3) ^ "..."
    end

  fun padRight (s : string, w : int) : string =
    let val n = String.size s in
      if n >= w then s
      else s ^ CharVector.tabulate (w - n, fn _ => #" ")
    end

  fun padLeft (s : string, w : int) : string =
    let val n = String.size s in
      if n >= w then s
      else CharVector.tabulate (w - n, fn _ => #" ") ^ s
    end

  fun asciiReal (r : real) : string =
    if not (Real.isFinite r) then
      if Real.isNan r then "NaN"
      else if r > 0.0 then "Inf"
      else "-Inf"
    else
      tildeToMinus (Real.toString r)

  fun fmtFixed (prec : int, r : real) : string =
    if not (Real.isFinite r) then asciiReal r
    else tildeToMinus (Real.fmt (StringCvt.FIX (SOME prec)) r)

  fun jsonReal (r : real) : Json.value =
    if not (Real.isFinite r) then Json.Null
    else
      let
        val s =
          if Real.== (r, 0.0) then "0.0"
          else
            let val raw = asciiReal r in
              if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") raw then raw
              else raw ^ ".0"
            end
      in
        Json.Number s
      end

  fun joinLines (ds : role Pretty.doc list) : role Pretty.doc =
    let
      fun interleave ([], acc) = List.rev acc
        | interleave ([d], acc) = List.rev (d :: acc)
        | interleave (d :: rest, acc) = interleave (rest, Pretty.hardline :: d :: acc)
    in
      Pretty.concat (interleave (ds, []))
    end

  fun baseRole (alpha : BioSeq.alphabet, ch : char) : role option =
    if ch = #"-" orelse ch = #"." then SOME GapRole
    else
      case alpha of
        BioSeq.Protein => NONE
      | BioSeq.Custom => NONE
      | _ =>
          (case Ascii.toUpperChar ch of
             #"A" => SOME BaseARole
           | #"C" => SOME BaseCRole
           | #"G" => SOME BaseGRole
           | #"T" => SOME BaseTRole
           | #"U" => SOME BaseTRole
           | _ => SOME AmbigRole)

  fun seqSliceDoc (alpha : BioSeq.alphabet, s : string, start : int, len : int) : role Pretty.doc =
    let
      fun collect (i, curRole, buf, acc) =
        if i >= start + len then
          let
            val frag = String.implode (List.rev buf)
            val d =
              if frag = "" then []
              else
                case curRole of
                  NONE => [txt frag]
                | SOME r => [ann (r, frag)]
          in
            Pretty.concat (List.rev (d @ acc))
          end
        else
          let
            val ch = String.sub (s, i)
            val r = baseRole (alpha, ch)
          in
            if r = curRole then collect (i + 1, curRole, ch :: buf, acc)
            else
              let
                val frag = String.implode (List.rev buf)
                val acc' =
                  if frag = "" then acc
                  else
                    case curRole of
                      NONE => txt frag :: acc
                    | SOME cr => ann (cr, frag) :: acc
              in
                collect (i + 1, r, [ch], acc')
              end
          end
    in
      if len <= 0 then Pretty.empty
      else collect (start, baseRole (alpha, String.sub (s, start)), [], [])
    end

  fun midlineDoc (s : string, start : int, len : int) : role Pretty.doc =
    let
      fun roleOf #"|" = SOME MatchRole
        | roleOf #":" = SOME MismatchRole
        | roleOf #"." = SOME MismatchRole
        | roleOf _ = NONE
      fun collect (i, curRole, buf, acc) =
        if i >= start + len then
          let
            val frag = String.implode (List.rev buf)
            val d =
              if frag = "" then []
              else
                case curRole of
                  NONE => [txt frag]
                | SOME r => [ann (r, frag)]
          in
            Pretty.concat (List.rev (d @ acc))
          end
        else
          let
            val ch = String.sub (s, i)
            val r = roleOf ch
          in
            if r = curRole then collect (i + 1, curRole, ch :: buf, acc)
            else
              let
                val frag = String.implode (List.rev buf)
                val acc' =
                  if frag = "" then acc
                  else
                    case curRole of
                      NONE => txt frag :: acc
                    | SOME cr => ann (cr, frag) :: acc
              in
                collect (i + 1, r, [ch], acc')
              end
          end
    in
      if len <= 0 then Pretty.empty
      else collect (start, roleOf (String.sub (s, start)), [], [])
    end

  fun countNonGap (s : string, start : int, len : int) : int =
    let
      fun loop (i, c) =
        if i >= start + len then c
        else
          let val ch = String.sub (s, i) in
            loop (i + 1, if ch = #"-" orelse ch = #"." then c else c + 1)
          end
    in
      loop (start, 0)
    end

  (* ---- Pretty.doc Formatters ---- *)

  val maxWidthCap : int = 4096
  val maxAlignCols : int = 200000
  val maxMsaCols : int = 100000
  val maxMsaRows : int = 1000
  val maxTableRows : int = 10000
  val maxCladoNodes : int = 5000

  fun alignmentDoc {lineWidth : int, queryName : string, targetName : string}
                   (q : BioSeq.seq, t : BioSeq.seq, aln : BioAlign.alignment) : role Pretty.doc =
    let
      val width = Int.min (maxWidthCap, if lineWidth < 1 then 60 else lineWidth)
      val {alignedQuery = rawQ, midline = rawM, alignedTarget = rawT} = BioAlign.renderPairwise (q, t, aln)
      val alignedQuery = sanitizeText rawQ
      val midline = sanitizeText rawM
      val alignedTarget = sanitizeText rawT
      val fullCols = String.size alignedQuery
      val totalCols = Int.min (fullCols, maxAlignCols)
      val alpha = BioSeq.alphabetOf q
      val qLbl = truncateLabel (64, if queryName = "" then "Query" else queryName)
      val tLbl = truncateLabel (64, if targetName = "" then "Target" else targetName)
      val nameW = Int.max (String.size qLbl, String.size tLbl) + 1
      val qStart0 = #queryStart aln + 1
      val tStart0 = #targetStart aln + 1

      val headerLine = Pretty.concat [
        ann (HeaderRole, "Alignment "),
        ann (IdRole, qLbl),
        txt " vs ",
        ann (IdRole, tLbl),
        txt " | score=", ann (MetricRole, fmtInt (#score aln)),
        txt " matches=", ann (MetricRole, fmtInt (#matches aln)),
        txt " mismatches=", ann (MetricRole, fmtInt (#mismatches aln)),
        txt " gaps=", ann (MetricRole, fmtInt (#gaps aln))
      ]

      fun buildBlocks (col : int, qPos : int, tPos : int, acc : role Pretty.doc list) =
        if col >= totalCols then List.rev acc
        else
          let
            val chunkLen = Int.min (width, totalCols - col)
            val qBases = countNonGap (alignedQuery, col, chunkLen)
            val tBases = countNonGap (alignedTarget, col, chunkLen)
            val qEnd = if qBases > 0 then qPos + qBases - 1 else qPos
            val tEnd = if tBases > 0 then tPos + tBases - 1 else tPos
            val qPosStr = padLeft (fmtInt qPos, 6)
            val tPosStr = padLeft (fmtInt tPos, 6)
            val prefixBlank = CharVector.tabulate (nameW + 8, fn _ => #" ")

            val qLine = Pretty.concat [
              ann (IdRole, padRight (qLbl, nameW)),
              txt " ",
              ann (CoordRole, qPosStr),
              txt " ",
              seqSliceDoc (alpha, alignedQuery, col, chunkLen),
              txt " ",
              ann (CoordRole, fmtInt qEnd)
            ]
            val mLine = Pretty.concat [
              txt prefixBlank,
              midlineDoc (midline, col, chunkLen)
            ]
            val tLine = Pretty.concat [
              ann (IdRole, padRight (tLbl, nameW)),
              txt " ",
              ann (CoordRole, tPosStr),
              txt " ",
              seqSliceDoc (alpha, alignedTarget, col, chunkLen),
              txt " ",
              ann (CoordRole, fmtInt tEnd)
            ]
            val block = joinLines [qLine, mLine, tLine]
          in
            buildBlocks (col + chunkLen, qPos + qBases, tPos + tBases, block :: acc)
          end

      val blocks = buildBlocks (0, qStart0, tStart0, [])
      val truncFooter =
        if fullCols > totalCols then
          [txt ("... (" ^ fmtInt (fullCols - totalCols) ^ " more columns omitted)")]
        else []
    in
      if List.null blocks then headerLine
      else joinLines ((headerLine :: blocks) @ truncFooter)
    end

  fun msaDoc {blockWidth : int} (m : BioMsa.msa) : role Pretty.doc =
    let
      val width = Int.min (maxWidthCap, if blockWidth < 1 then 60 else blockWidth)
      val alpha = BioMsa.alphabetOf m
      val totalRows = BioMsa.rowCount m
      val totalCols = BioMsa.columnCount m
      val nRows = Int.min (totalRows, maxMsaRows)
      val nCols = Int.min (totalCols, maxMsaCols)
      val rowVec = BioMsa.rows m
      val consStr = sanitizeText (BioSeq.toString (BioMsa.consensus {gapThreshold = 0.5} m))
      val profs = BioMsa.columnProfiles m

      val maxIdLen =
        let
          fun loop (i, mx) =
            if i >= nRows then mx
            else
              let val cleanId = sanitizeText (#id (Vector.sub (rowVec, i))) in
                loop (i + 1, Int.max (String.size cleanId, mx))
              end
        in
          loop (0, 9)
        end
      val nameW = Int.min (24, Int.max (10, maxIdLen)) + 2

      (* Hoist sanitized labels and sequence strings once outside block loop (O(nRows * nCols)) *)
      val rowData =
        Vector.tabulate (nRows, fn rIdx =>
          let
            val r = Vector.sub (rowVec, rIdx)
            val cleanId = sanitizeText (#id r)
            val idLabel =
              if String.size cleanId > nameW - 2 then
                String.substring (cleanId, 0, nameW - 2)
              else cleanId
            val rowStr = sanitizeText (BioSeq.toString (#aligned r))
          in
            (padRight (idLabel, nameW), rowStr)
          end)

      val headerLine = Pretty.concat [
        ann (HeaderRole, "MSA"),
        txt " (", ann (MetricRole, fmtInt totalRows), txt " sequences, ",
        ann (MetricRole, fmtInt totalCols), txt " columns)"
      ]

      fun consMark col =
        let
          val p = Vector.sub (profs, col)
          val gapF = #gapFraction p
        in
          if gapF > 0.5 then #" "
          else
            let
              val nonGapTotal =
                List.foldl (fn ((ch, cnt), s) =>
                  if ch = #"-" orelse ch = #"." then s else s + cnt) 0 (#counts p)
              val maxCnt =
                List.foldl (fn ((ch, cnt), mx) =>
                  if ch = #"-" orelse ch = #"." then mx else Int.max (cnt, mx)) 0 (#counts p)
            in
              if nonGapTotal > 0 andalso maxCnt = nonGapTotal then #"*"
              else if #informationBits p >= 1.0 then #":"
              else if #informationBits p >= 0.5 then #"."
              else #" "
            end
        end

      fun buildBlocks (col : int, acc : role Pretty.doc list) =
        if col >= nCols then List.rev acc
        else
          let
            val chunkLen = Int.min (width, nCols - col)
            val rangeHeader = Pretty.concat [
              txt (padRight ("", nameW)),
              ann (CoordRole, fmtInt (col + 1) ^ ".." ^ fmtInt (col + chunkLen))
            ]
            val seqLines = List.tabulate (nRows, fn rIdx =>
              let
                val (paddedId, rowStr) = Vector.sub (rowData, rIdx)
              in
                Pretty.concat [
                  ann (IdRole, paddedId),
                  seqSliceDoc (alpha, rowStr, col, chunkLen)
                ]
              end)
            val consLine = Pretty.concat [
              ann (HeaderRole, padRight ("Consensus", nameW)),
              seqSliceDoc (alpha, consStr, col, chunkLen)
            ]
            val markStr = CharVector.tabulate (chunkLen, fn j => consMark (col + j))
            val markLine = Pretty.concat [
              txt (padRight ("", nameW)),
              ann (MatchRole, markStr)
            ]
            val blk = joinLines (rangeHeader :: (seqLines @ [consLine, markLine]))
          in
            buildBlocks (col + chunkLen, blk :: acc)
          end
      val truncNotes =
        (if totalRows > nRows then
           [txt ("... (" ^ fmtInt (totalRows - nRows) ^ " more sequences omitted)")]
         else []) @
        (if totalCols > nCols then
           [txt ("... (" ^ fmtInt (totalCols - nCols) ^ " more columns omitted)")]
         else [])
    in
      if nCols = 0 then headerLine
      else joinLines ((headerLine :: buildBlocks (0, [])) @ truncNotes)
    end

  fun flagstatDoc (fs : BioBam.flagstat) : role Pretty.doc =
    let
      fun pct (num : IntInf.int, den : IntInf.int) : string =
        if IntInf.<= (den, IntInf.fromInt 0) then "N/A"
        else
          let val p = (Real.fromLargeInt num * 100.0) / Real.fromLargeInt den
          in fmtFixed (2, p) ^ "%" end

      fun rowLine (passed : IntInf.int, failed : IntInf.int, desc : string, extra : string option) =
        let
          val base = [
            ann (MetricRole, fmtIntInf passed),
            txt " + ",
            ann (MetricRole, fmtIntInf failed),
            txt (" " ^ desc)
          ]
          val tail =
            case extra of
              NONE => []
            | SOME s => [txt " (", ann (CoordRole, s), txt ")"]
        in
          Pretty.concat (base @ tail)
        end

      val z = IntInf.fromInt 0
      val tot = #total fs
    in
      joinLines [
        rowLine (tot, #qcFailed fs, "in total (QC-passed reads + QC-failed reads)", NONE),
        rowLine (#primary fs, z, "primary", NONE),
        rowLine (#secondary fs, z, "secondary", NONE),
        rowLine (#supplementary fs, z, "supplementary", NONE),
        rowLine (#duplicates fs, z, "duplicates", NONE),
        rowLine (#mapped fs, z, "mapped", SOME (pct (#mapped fs, tot) ^ " : N/A")),
        rowLine (#paired fs, z, "paired in sequencing", NONE),
        rowLine (#read1 fs, z, "read1", NONE),
        rowLine (#read2 fs, z, "read2", NONE),
        rowLine (#properlyPaired fs, z, "properly paired", SOME (pct (#properlyPaired fs, #paired fs) ^ " : N/A")),
        rowLine (#withItselfAndMateMapped fs, z, "with itself and mate mapped", NONE),
        rowLine (#singletons fs, z, "singletons", SOME (pct (#singletons fs, #paired fs) ^ " : N/A")),
        rowLine (#mateDiffChr fs, z, "with mate mapped to a different chr", NONE)
      ]
    end

  fun idxstatsDoc (rows : BioBam.idxstats_row list) : role Pretty.doc =
    let
      val hdr = Pretty.concat [
        ann (HeaderRole, padRight ("ref", 16)),
        txt "\t",
        ann (HeaderRole, padLeft ("length", 12)),
        txt "\t",
        ann (HeaderRole, padLeft ("mapped", 12)),
        txt "\t",
        ann (HeaderRole, padLeft ("unmapped", 12))
      ]
      fun fmtRow (r : BioBam.idxstats_row) : role Pretty.doc =
        Pretty.concat [
          ann (IdRole, padRight (sanitizeText (#refName r), 16)),
          txt "\t",
          ann (CoordRole, padLeft (fmtInt64 (#refLength r), 12)),
          txt "\t",
          ann (MetricRole, padLeft (Word64.fmt StringCvt.DEC (#mapped r), 12)),
          txt "\t",
          ann (MetricRole, padLeft (Word64.fmt StringCvt.DEC (#unmapped r), 12))
        ]
      fun takeRows (_, [], acc) = (List.rev acc, 0)
        | takeRows (0, rest, acc) = (List.rev acc, List.length rest)
        | takeRows (k, r :: rs, acc) = takeRows (k - 1, rs, fmtRow r :: acc)
      val (shownRows, omitted) = takeRows (maxTableRows, rows, [])
      val footer =
        if omitted > 0 then [txt ("... (" ^ fmtInt omitted ^ " more rows omitted)")]
        else []
    in
      joinLines ((hdr :: shownRows) @ footer)
    end

  fun fastqQcDoc (qc : BioFastq.qc_summary) : role Pretty.doc =
    let
      fun kv (k : string, v : string) =
        Pretty.concat [
          ann (HeaderRole, padRight (k, 16)),
          txt ": ",
          ann (MetricRole, v)
        ]
      val header = ann (HeaderRole, "FASTQ QC Summary")
      val summaryLines = [
        header,
        kv ("Reads", fmtIntInf (#readCount qc)),
        kv ("Total bases", fmtIntInf (#totalBases qc)),
        kv ("Length range", fmtInt (#minLength qc) ^ ".." ^ fmtInt (#maxLength qc) ^
                            " (mean " ^ fmtFixed (2, #meanLength qc) ^ ")"),
        kv ("GC %", fmtFixed (2, #gcFraction qc * 100.0) ^ "%"),
        kv ("Q20 %", fmtFixed (2, #q20Fraction qc * 100.0) ^ "%"),
        kv ("Q30 %", fmtFixed (2, #q30Fraction qc * 100.0) ^ "%")
      ]
      val cycLen = Vector.length (#perCycle qc)
      val cycHeader = Pretty.concat [
        ann (HeaderRole, padLeft ("Cycle", 6)),
        txt " ",
        ann (HeaderRole, padLeft ("Count", 10)),
        txt " ",
        ann (HeaderRole, padLeft ("Mean", 7)),
        txt " ",
        ann (HeaderRole, padLeft ("Q10", 5)),
        txt " ",
        ann (HeaderRole, padLeft ("Q25", 5)),
        txt " ",
        ann (HeaderRole, padLeft ("Med", 5)),
        txt " ",
        ann (HeaderRole, padLeft ("Q75", 5)),
        txt " ",
        ann (HeaderRole, padLeft ("Q90", 5))
      ]
      fun fmtCyc (cs : BioFastq.cycle_stats) =
        Pretty.concat [
          ann (CoordRole, padLeft (fmtInt (#cycle cs), 6)),
          txt " ",
          ann (MetricRole, padLeft (fmtIntInf (#count cs), 10)),
          txt " ",
          ann (MetricRole, padLeft (fmtFixed (2, #mean cs), 7)),
          txt " ",
          ann (MetricRole, padLeft (fmtInt (#q10 cs), 5)),
          txt " ",
          ann (MetricRole, padLeft (fmtInt (#q25 cs), 5)),
          txt " ",
          ann (MetricRole, padLeft (fmtInt (#median cs), 5)),
          txt " ",
          ann (MetricRole, padLeft (fmtInt (#q75 cs), 5)),
          txt " ",
          ann (MetricRole, padLeft (fmtInt (#q90 cs), 5))
        ]
      val cycLines =
        if cycLen = 0 then []
        else
          let
            val nShow = Int.min (cycLen, 200)
            val rows = List.tabulate (nShow, fn i => fmtCyc (Vector.sub (#perCycle qc, i)))
            val footer =
              if cycLen > nShow then
                [txt ("... (" ^ fmtInt (cycLen - nShow) ^ " more cycles omitted)")]
              else []
          in
            [Pretty.empty, cycHeader] @ rows @ footer
          end
    in
      joinLines (summaryLines @ cycLines)
    end

  fun cladogramDoc {maxWidth : int, showSupport : bool, showLengths : bool}
                   (t : BioPhylo.tree) : role Pretty.doc =
    let
      val width = Int.min (1000, Int.max (30, maxWidth))
      fun blStep (blOpt : real option) : real =
        if showLengths then
          case blOpt of
            SOME b => if Real.isFinite b andalso b > 0.0 then b else 0.0
          | NONE => 1.0
        else 1.0

      fun computeMaxDistAndLabel (rootNode : BioPhylo.node) : real * int =
        let
          val initWork =
            case rootNode of
              BioPhylo.Node {children = [], ...} => []
            | BioPhylo.Node {children, ...} =>
                List.map (fn ch => (ch, 0.0)) children
          fun loop ([], mxDist : real, mxLbl : int) = (mxDist, mxLbl)
            | loop ((BioPhylo.Node {name, branchLength, children, ...}, acc) :: rest, mxDist, mxLbl) =
                let
                  val step = blStep branchLength
                  val nextAcc =
                    let val s = acc + step in
                      if Real.isFinite s then s else mxDist
                    end
                  val lblLen =
                    case children of
                      [] => Int.min (64, String.size (sanitizeText (Option.getOpt (name, "(leaf)"))))
                    | _ => 0
                  val mxLbl' = Int.max (mxLbl, lblLen)
                  val mxDist' = Real.max (mxDist, nextAcc)
                  val nextWork = List.foldl (fn (ch, w) => (ch, nextAcc) :: w) rest (List.rev children)
                in
                  loop (nextWork, mxDist', mxLbl')
                end
        in
          case initWork of
            [] =>
              let
                val lblLen =
                  case rootNode of
                    BioPhylo.Node {name, ...} =>
                      Int.min (64, String.size (sanitizeText (Option.getOpt (name, "(leaf)"))))
              in
                (1.0, Int.max (4, lblLen))
              end
          | _ => loop (initWork, 0.0, 4)
        end

      val (maxDist, maxLabelLen) = computeMaxDistAndLabel (#root t)
      val treeCols = Int.max (12, width - maxLabelLen - (if showLengths then 10 else 3))
      val distDenom = if Real.isFinite maxDist andalso maxDist > 0.0 then maxDist else 1.0

      val linesAcc : role Pretty.doc list ref = ref []
      val renderedNodes = ref 0
      val truncated = ref false

      fun nodeTag (nameOpt : string option, supOpt : real option, blOpt : real option) : role Pretty.doc list =
        let
          val supDocs =
            if showSupport then
              case supOpt of
                SOME s => [txt "[", ann (MetricRole, fmtFixed (1, s)), txt "]"]
              | NONE => []
            else []
          val lenDocs =
            if showLengths then
              case blOpt of
                SOME bl => [txt ":", ann (CoordRole, fmtFixed (3, bl))]
              | NONE => []
            else []
          val nmDocs =
            case nameOpt of
              SOME nm =>
                let val clean = sanitizeText nm in
                  if clean = "" then [] else [txt " ", ann (IdRole, clean)]
                end
            | NONE => []
        in
          supDocs @ lenDocs @ nmDocs
        end

      fun distToCol (d : real) : int =
        let
          val frac =
            if not (Real.isFinite d) orelse distDenom <= 0.0 then 0.0
            else Real.max (0.0, Real.min (1.0, d / distDenom))
        in
          Real.round (frac * Real.fromInt treeCols)
        end

      fun renderAll () : unit =
        let
          fun loop ([] : (BioPhylo.node * role Pretty.doc list * bool * bool * real) list) : unit = ()
            | loop ((BioPhylo.Node {name, branchLength, support, children, ...},
                     prefixParts, isLast, isRoot, cumDist) :: rest) =
                if !renderedNodes >= maxCladoNodes then
                  (truncated := true; ())
                else
                  let
                    val () = renderedNodes := !renderedNodes + 1
                    val stepDist = blStep branchLength
                    val newDist =
                      if isRoot then 0.0
                      else
                        let val s = cumDist + stepDist in
                          if Real.isFinite s then s else distDenom
                        end
                    val colSpan =
                      if isRoot then 0
                      else Int.max (2, distToCol newDist - distToCol cumDist)
                    val branchDash =
                      if isRoot then ""
                      else (if isLast then "`" else "+") ^ CharVector.tabulate (Int.max (1, colSpan - 1), fn _ => #"-")
                    val prefDoc = Pretty.concat (List.rev prefixParts)
                    val branchDoc = if branchDash = "" then Pretty.empty else ann (BranchRole, branchDash)
                  in
                    case children of
                      [] =>
                        let
                          val lbl = sanitizeText (Option.getOpt (name, "(leaf)"))
                          val lenDocs =
                            if showLengths then
                              case branchLength of
                                SOME blv => [txt " (", ann (CoordRole, fmtFixed (3, blv)), txt ")"]
                              | NONE => []
                            else []
                          val lineDoc = Pretty.concat ([prefDoc, branchDoc, txt " ", ann (IdRole, lbl)] @ lenDocs)
                        in
                          linesAcc := lineDoc :: (!linesAcc);
                          loop rest
                        end
                    | _ =>
                        let
                          val internalLabel = nodeTag (name, support, branchLength)
                          val () =
                            if not isRoot orelse not (List.null internalLabel) then
                              linesAcc := Pretty.concat ([prefDoc, branchDoc] @ internalLabel) :: (!linesAcc)
                            else ()
                          val padStr = CharVector.tabulate (Int.max (0, colSpan), fn _ => #" ")
                          val childPref =
                            if isRoot then prefixParts
                            else
                              let val bar = if isLast then " " else "|" in
                                ann (BranchRole, bar ^ padStr) :: prefixParts
                              end
                          val nKids = List.length children
                          fun revKids (_, [], acc) = acc
                            | revKids (idx, ch :: more, acc) =
                                revKids (idx + 1, more, (ch, childPref, idx = nKids - 1, false, newDist) :: acc)
                          val nextWork =
                            List.foldl (fn (f, acc) => f :: acc) rest (revKids (0, children, []))
                        in
                          loop nextWork
                        end
                  end
        in
          loop [(#root t, [], true, true, 0.0)]
        end

      val titleDoc =
        case #name t of
          SOME nm => [Pretty.concat [ann (HeaderRole, "Tree: "), ann (IdRole, sanitizeText nm)]]
        | NONE => []
      val () = renderAll ()
      val truncDoc =
        if !truncated then [txt ("... (tree truncated at " ^ fmtInt maxCladoNodes ^ " nodes)")]
        else []
    in
      joinLines (titleDoc @ List.rev (!linesAcc) @ truncDoc)
    end

  fun diversityDoc (stats : BioPopGen.diversity_stats list) : role Pretty.doc =
    let
      val hdr = Pretty.concat [
        ann (HeaderRole, padRight ("Region", 24)),
        txt " ",
        ann (HeaderRole, padLeft ("Sites", 6)),
        txt " ",
        ann (HeaderRole, padLeft ("N_chr", 6)),
        txt " ",
        ann (HeaderRole, padLeft ("Pi", 10)),
        txt " ",
        ann (HeaderRole, padLeft ("Pi/site", 10)),
        txt " ",
        ann (HeaderRole, padLeft ("Theta_W", 10)),
        txt " ",
        ann (HeaderRole, padLeft ("Tajima_D", 10))
      ]
      fun fmtRow (s : BioPopGen.diversity_stats) : role Pretty.doc =
        let
          val regStr = sanitizeText (BioCoord.formatRegion (#region s))
          val tdStr =
            case #tajimasD s of
              SOME d => fmtFixed (4, d)
            | NONE => "NA"
        in
          Pretty.concat [
            ann (CoordRole, padRight (regStr, 24)),
            txt " ",
            ann (MetricRole, padLeft (fmtInt (#segregatingSites s), 6)),
            txt " ",
            ann (MetricRole, padLeft (fmtInt (#sampleChromosomes s), 6)),
            txt " ",
            ann (MetricRole, padLeft (fmtFixed (4, #pi s), 10)),
            txt " ",
            ann (MetricRole, padLeft (fmtFixed (6, #piPerSite s), 10)),
            txt " ",
            ann (MetricRole, padLeft (fmtFixed (4, #wattersonTheta s), 10)),
            txt " ",
            ann (MetricRole, padLeft (tdStr, 10))
          ]
        end
      fun takeRows (_, [], acc) = (List.rev acc, 0)
        | takeRows (0, rest, acc) = (List.rev acc, List.length rest)
        | takeRows (k, r :: rs, acc) = takeRows (k - 1, rs, fmtRow r :: acc)
      val (shownRows, omitted) = takeRows (maxTableRows, stats, [])
      val footer =
        if omitted > 0 then [txt ("... (" ^ fmtInt omitted ^ " more rows omitted)")]
        else []
    in
      joinLines ((hdr :: shownRows) @ footer)
    end

  (* ---- JSON Export Bridges ---- *)

  fun flagstatToJson (fs : BioBam.flagstat) : Json.value =
    Json.Object [
      ("total", Json.intInf (#total fs)),
      ("primary", Json.intInf (#primary fs)),
      ("secondary", Json.intInf (#secondary fs)),
      ("supplementary", Json.intInf (#supplementary fs)),
      ("duplicates", Json.intInf (#duplicates fs)),
      ("mapped", Json.intInf (#mapped fs)),
      ("paired", Json.intInf (#paired fs)),
      ("read1", Json.intInf (#read1 fs)),
      ("read2", Json.intInf (#read2 fs)),
      ("properlyPaired", Json.intInf (#properlyPaired fs)),
      ("withItselfAndMateMapped", Json.intInf (#withItselfAndMateMapped fs)),
      ("singletons", Json.intInf (#singletons fs)),
      ("mateDiffChr", Json.intInf (#mateDiffChr fs)),
      ("qcFailed", Json.intInf (#qcFailed fs))
    ]

  fun fastqQcToJson (qc : BioFastq.qc_summary) : Json.value =
    let
      fun cycJson (c : BioFastq.cycle_stats) : Json.value =
        Json.Object [
          ("cycle", Json.int (#cycle c)),
          ("count", Json.intInf (#count c)),
          ("mean", jsonReal (#mean c)),
          ("q10", Json.int (#q10 c)),
          ("q25", Json.int (#q25 c)),
          ("median", Json.int (#median c)),
          ("q75", Json.int (#q75 c)),
          ("q90", Json.int (#q90 c))
        ]
      val cycs = Vector.foldr (fn (c, acc) => cycJson c :: acc) [] (#perCycle qc)
    in
      Json.Object [
        ("readCount", Json.intInf (#readCount qc)),
        ("totalBases", Json.intInf (#totalBases qc)),
        ("minLength", Json.int (#minLength qc)),
        ("maxLength", Json.int (#maxLength qc)),
        ("meanLength", jsonReal (#meanLength qc)),
        ("gcFraction", jsonReal (#gcFraction qc)),
        ("q20Fraction", jsonReal (#q20Fraction qc)),
        ("q30Fraction", jsonReal (#q30Fraction qc)),
        ("perCycle", Json.Array cycs)
      ]
    end

  fun optJson (_ : 'a -> Json.value) NONE = Json.Null
    | optJson f (SOME x) = f x

  fun altAlleleToJson (a : BioVcf.alt_allele) : Json.value =
    case a of
      BioVcf.AltBases s => Json.String s
    | BioVcf.AltSymbolic s => Json.String s
    | BioVcf.AltBreakend s => Json.String s
    | BioVcf.AltSpanningDel => Json.String "*"
    | BioVcf.AltNonRef => Json.String "<NON_REF>"

  fun fieldValueToJson (fv : BioVcf.field_value) : Json.value =
    case fv of
      BioVcf.ValFlag => Json.Bool true
    | BioVcf.ValInts xs => Json.Array (List.map (optJson Json.int) xs)
    | BioVcf.ValFloats xs => Json.Array (List.map (optJson jsonReal) xs)
    | BioVcf.ValChars xs => Json.Array (List.map (optJson (fn c => Json.String (String.str c))) xs)
    | BioVcf.ValStrings xs => Json.Array (List.map (optJson Json.String) xs)
    | BioVcf.ValGenotype gt => Json.String (BioVcf.formatGenotype gt)

  fun vcfRecordToJson (item : BioVcf.record) : Json.value =
    let
      val infoJson =
        Json.Object (List.map (fn (k, v) => (k, fieldValueToJson v)) (#info item))
      val samplesJson =
        Vector.foldr (fn (sFields, acc) =>
          Json.Object (List.map (fn (k, v) => (k, fieldValueToJson v)) sFields) :: acc)
          [] (#samples item)
    in
      Json.Object [
        ("chrom", Json.String (#chrom item)),
        ("posZero", Json.intInf (Int64.toLarge (BioCoord.posToZero (#pos item)))),
        ("posOne", Json.intInf (Int64.toLarge (BioCoord.posToOne (#pos item)))),
        ("ids", Json.Array (List.map Json.String (#ids item))),
        ("ref", Json.String (#refAllele item)),
        ("alt", Json.Array (List.map altAlleleToJson (#altAlleles item))),
        ("qual", optJson jsonReal (#qual item)),
        ("filters", Json.Array (List.map Json.String (#filters item))),
        ("info", infoJson),
        ("formatKeys", Json.Array (List.map Json.String (#formatKeys item))),
        ("samples", Json.Array samplesJson)
      ]
    end

  fun phyloToJson (t : BioPhylo.tree) : Json.value =
    let
      datatype pframe =
          PVisit of BioPhylo.node
        | PBuild of {
            id : int,
            name : string option,
            branchLength : real option,
            support : real option,
            meta : (string * string) list,
            nChildren : int
          }
      fun popN (0, acc, xs) = (acc, xs)
        | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
        | popN (_, acc, []) = (acc, [])
      fun loop ([], [rootJson]) = rootJson
        | loop ([], _) = Json.Null
        | loop (PVisit (BioPhylo.Node {id, name, branchLength, support, meta, children}) :: rest, res) =
            let
              val f = PBuild {
                id = id,
                name = name,
                branchLength = branchLength,
                support = support,
                meta = meta,
                nChildren = List.length children
              }
              val nextWork =
                List.foldl (fn (c, acc) => PVisit c :: acc) (f :: rest) (List.rev children)
            in
              loop (nextWork, res)
            end
        | loop (PBuild {id, name, branchLength, support, meta, nChildren} :: rest, res) =
            let
              val (kidJsons, rem) = popN (nChildren, [], res)
              val j = Json.Object [
                ("id", Json.int id),
                ("name", optJson Json.String name),
                ("branchLength", optJson jsonReal branchLength),
                ("support", optJson jsonReal support),
                ("meta", Json.Object (List.map (fn (k, v) => (k, Json.String v)) meta)),
                ("children", Json.Array kidJsons)
              ]
            in
              loop (rest, j :: rem)
            end
    in
      Json.Object [
        ("name", optJson Json.String (#name t)),
        ("rooted", Json.Bool (#rooted t)),
        ("root", loop ([PVisit (#root t)], []))
      ]
    end

  fun gwasHitToJson (hit : BioPopGen.gwas_hit) : Json.value =
    Json.Object [
      ("chrom", Json.String (#chrom hit)),
      ("posZero", Json.intInf (Int64.toLarge (BioCoord.posToZero (#pos hit)))),
      ("posOne", Json.intInf (Int64.toLarge (BioCoord.posToOne (#pos hit)))),
      ("id", optJson Json.String (#id hit)),
      ("beta", jsonReal (#beta hit)),
      ("se", jsonReal (#se hit)),
      ("stat", jsonReal (#stat hit)),
      ("pValue", jsonReal (#pValue hit)),
      ("negLog10P", jsonReal (#negLog10P hit)),
      ("maf", jsonReal (#maf hit)),
      ("nSamples", Json.int (#nSamples hit))
    ]
end
