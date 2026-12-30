(* HarfBuzz-model OpenType GDEF, GSUB (Lookups 1..8), and GPOS (Lookups 1..9)
   shaping engine with legacy kern fallback, Arabic contextual joining,
   GDEF mark filtering, lookup recursion cap <= 64, and expansion cap <= 8x. *)

(* Implements: FONT_SHAPE *)
structure FontShape :> FONT_SHAPE =
struct
  structure Ot = FontOtTables
  structure G = Geom2d

  type feature = {tag : string, value : int}

  type shaped_glyph = {
    font : OpenType.font,
    glyphId : int,
    codepoint : int option,
    cluster : int,
    sizePt : real,
    xAdvancePt : real,
    yAdvancePt : real,
    xOffsetPt : real,
    yOffsetPt : real
  }

  type shape_options = {
    sizePt : real,
    script : string option,
    language : string option,
    dir : FontBidi.dir,
    features : feature list,
    tabularNums : bool
  }

  type run_metrics = {
    advancePt : real,
    ascentPt : real,
    descentPt : real,
    bboxPt : G.bbox
  }

  val maxRecursionDepth : int = 64

  fun defaultOptions (sizePt : real) : shape_options = {
    sizePt = sizePt,
    script = NONE,
    language = NONE,
    dir = FontBidi.Ltr,
    features = [],
    tabularNums = true
  }

  (* ---- ISO 15924 script tag -> OpenType script tags ---- *)

  fun otScriptTags (scOpt : string option) : string list =
    case scOpt of
      NONE => ["DFLT", "latn"]
    | SOME sc =>
        (case sc of
           "Latn" => ["latn", "DFLT"]
         | "Arab" => ["arab", "DFLT"]
         | "Hebr" => ["hebr", "DFLT"]
         | "Grek" => ["grek", "DFLT"]
         | "Cyrl" => ["cyrl", "DFLT"]
         | "Deva" => ["dev2", "deva", "DFLT"]
         | "Beng" => ["bng2", "beng", "DFLT"]
         | "Hani" => ["hani", "DFLT"]
         | "Hira" => ["kana", "DFLT"]
         | "Kana" => ["kana", "DFLT"]
         | "Hang" => ["hang", "DFLT"]
         | "Thai" => ["thai", "DFLT"]
         | "Armn" => ["armn", "DFLT"]
         | "Geor" => ["geor", "DFLT"]
         | "Syrc" => ["syrc", "DFLT"]
         | "Zmth" => ["math", "DFLT"]
         | "math" => ["math", "DFLT"]
         | _ =>
             if String.size sc = 4 then [Ascii.toLower sc, "DFLT"]
             else ["DFLT", "latn"])

  (* ---- Working buffer glyph item ---- *)
  (* maskBit: 0 = global, 1 = isol, 2 = init, 3 = medi, 4 = fina *)
  type buf_glyph = {
    gid : int,
    cp : int option,
    cluster : int,
    arabForm : int,
    ligId : int,
    ligComp : int,
    xAdv : int,
    yAdv : int,
    xOff : int,
    yOff : int
  }

  fun mkBufGlyph (gid : int, cp : int option, cluster : int, arabForm : int) : buf_glyph = {
    gid = gid,
    cp = cp,
    cluster = cluster,
    arabForm = arabForm,
    ligId = 0,
    ligComp = 0,
    xAdv = 0,
    yAdv = 0,
    xOff = 0,
    yOff = 0
  }

  (* ---- Arabic contextual joining analysis (isol=1, init=2, medi=3, fina=4) ---- *)

  fun computeArabicForms (cps : int vector) : int vector =
    let
      val n = Vector.length cps
      val jts = Vector.tabulate (n, fn i => Script.joiningType (Vector.sub (cps, i)))
      val forms = Array.array (n, 0)
      val prevNt = Array.array (n, Script.JoinU)
      val nextNt = Array.array (n, Script.JoinU)
      fun joinsLeft jt = jt = Script.JoinL orelse jt = Script.JoinD orelse jt = Script.JoinC
      fun joinsRight jt = jt = Script.JoinR orelse jt = Script.JoinD orelse jt = Script.JoinC
      fun fillPrev (i, cur) =
        if i >= n then ()
        else
          let
            val () = Array.update (prevNt, i, cur)
            val jt = Vector.sub (jts, i)
            val nextCur = if jt = Script.JoinT then cur else jt
          in fillPrev (i + 1, nextCur) end
      fun fillNext (i, cur) =
        if i < 0 then ()
        else
          let
            val () = Array.update (nextNt, i, cur)
            val jt = Vector.sub (jts, i)
            val nextCur = if jt = Script.JoinT then cur else jt
          in fillNext (i - 1, nextCur) end
      val () = fillPrev (0, Script.JoinU)
      val () = fillNext (n - 1, Script.JoinU)
      fun assign i =
        if i >= n then ()
        else
          let
            val jt = Vector.sub (jts, i)
          in
            if jt = Script.JoinR orelse jt = Script.JoinL orelse jt = Script.JoinD then
              let
                val pJt = Array.sub (prevNt, i)
                val nJt = Array.sub (nextNt, i)
                val connPrev = joinsLeft pJt andalso joinsRight jt
                val connNext = joinsLeft jt andalso joinsRight nJt
                val form =
                  case (connPrev, connNext) of
                    (false, false) => 1 (* isol *)
                  | (false, true)  => 2 (* init *)
                  | (true, true)   => 3 (* medi *)
                  | (true, false)  => 4 (* fina *)
              in
                Array.update (forms, i, form)
              end
            else ();
            assign (i + 1)
          end
      val () = assign 0
    in
      Array.vector forms
    end

  (* ---- LookupFlag & GDEF glyph skip predicate ---- *)

  fun shouldSkip (gdef : Ot.gdef_info, lkFlag : int, markFilterSet : int option, gid : int) : bool =
    let
      val wf = Word.fromInt lkFlag
      val cls = Ot.gdefGlyphClass (gdef, gid)
    in
      if cls = 1 andalso Word.andb (wf, 0wx0002) <> 0w0 then true
      else if cls = 2 andalso Word.andb (wf, 0wx0004) <> 0w0 then true
      else if cls = 3 then
        if Word.andb (wf, 0wx0008) <> 0w0 then true
        else
          let val mat = Word.toInt (Word.>> (wf, 0w8))
          in
            if mat <> 0 andalso Ot.gdefMarkAttachClass (gdef, gid) <> mat then true
            else
              case markFilterSet of
                SOME setIdx => not (Ot.gdefInMarkGlyphSet (gdef, setIdx, gid))
              | NONE => false
          end
      else false
    end

  (* Check if a glyph at idx matches the per-glyph Arabic form mask required by a lookup *)
  fun matchesFormMask (reqForm : int, g : buf_glyph) : bool =
    reqForm = 0 orelse #arabForm g = reqForm

  (* Zero-copy GID view over either an immutable vector or mutable array *)
  type gid_view = {len : int, gidAt : int -> int}

  (* Next/prev non-skipped index in view *)
  fun nextActive (view : gid_view, gdef : Ot.gdef_info, lkFlag : int,
                  mfs : int option, startIdx : int) : int option =
    let
      val n = #len view
      val gidAt = #gidAt view
      fun lp i =
        if i >= n then NONE
        else if shouldSkip (gdef, lkFlag, mfs, gidAt i) then lp (i + 1)
        else SOME i
    in lp startIdx end

  fun prevActive (view : gid_view, gdef : Ot.gdef_info, lkFlag : int,
                  mfs : int option, startIdx : int) : int option =
    let
      val gidAt = #gidAt view
      fun lp i =
        if i < 0 then NONE
        else if shouldSkip (gdef, lkFlag, mfs, gidAt i) then lp (i - 1)
        else SOME i
    in lp startIdx end

  (* Read lookup header via OpenTypeLayout *)
  fun readLookupHeader (tbl : Word8Vector.vector, llOff : int, lkIdx : int)
      : (int * int * int list * int option) option =
    case OpenTypeLayout.readLookupHeader (tbl, llOff, lkIdx) of
      NONE => NONE
    | SOME {lookupType, lookupFlag, subtableOffsets, markFilteringSet} =>
        SOME (lookupType, lookupFlag, subtableOffsets, markFilteringSet)

  (* ---- Context / ChainingContext matching helpers (shared by GSUB 5/6 and GPOS 7/8) ---- *)

  (* Match input sequence of length `cnt` starting at `pos` (where pos already matched first element).
     Returns `SOME matchedIndices` (list of indices in view for positions 0..cnt-1) if all match. *)
  fun matchForward (view : gid_view, gdef : Ot.gdef_info, lkFlag : int,
                    mfs : int option, startPos : int, preds : (int -> bool) list)
      : int list option =
    let
      val gidAt = #gidAt view
      fun lp (_, [], acc) = SOME (List.rev acc)
        | lp (cur, p :: ps, acc) =
            case nextActive (view, gdef, lkFlag, mfs, cur) of
              NONE => NONE
            | SOME idx =>
                if p (gidAt idx) then lp (idx + 1, ps, idx :: acc)
                else NONE
    in
      lp (startPos + 1, preds, [startPos])
    end

  fun matchLookahead (view : gid_view, gdef : Ot.gdef_info, lkFlag : int,
                      mfs : int option, afterIdx : int, preds : (int -> bool) list) : bool =
    let
      val gidAt = #gidAt view
      fun lp (_, []) = true
        | lp (cur, p :: ps) =
            case nextActive (view, gdef, lkFlag, mfs, cur) of
              NONE => false
            | SOME idx =>
                if p (gidAt idx) then lp (idx + 1, ps)
                else false
    in lp (afterIdx + 1, preds) end

  (* Backtrack sequences in OpenType are ordered in reverse (closest preceding glyph first). *)
  fun matchBacktrack (view : gid_view, gdef : Ot.gdef_info, lkFlag : int,
                      mfs : int option, beforeIdx : int, preds : (int -> bool) list) : bool =
    let
      val gidAt = #gidAt view
      fun lp (_, []) = true
        | lp (cur, p :: ps) =
            case prevActive (view, gdef, lkFlag, mfs, cur) of
              NONE => false
            | SOME idx =>
                if p (gidAt idx) then lp (idx - 1, ps)
                else false
    in lp (beforeIdx - 1, preds) end

  (* Parse Context (Types 5/7) subtable match -> SOME (matchedPositions, (seqIdx, lookupIdx) list) *)
  fun matchContextSubtable (tbl : Word8Vector.vector, stOff : int, buf : gid_view,
                            pos : int, gdef : Ot.gdef_info, lkFlag : int, mfs : int option)
      : (int list * (int * int) list) option =
    let
      val len = Word8Vector.length tbl
      val g0 = #gidAt buf pos
      fun readSeqLookups (off, cnt) =
        if off + cnt * 4 > len then []
        else List.tabulate (cnt, fn k => (Ot.u16 (tbl, off + k * 4), Ot.u16 (tbl, off + k * 4 + 2)))
    in
      if stOff <= 0 orelse stOff + 6 > len then NONE
      else
        let val fmt = Ot.u16 (tbl, stOff)
        in
          if fmt = 1 then
            let
              val covRel = Ot.u16 (tbl, stOff + 2)
              val setCnt = Ot.u16 (tbl, stOff + 4)
            in
              case Ot.lookupCoverage (tbl, stOff + covRel, g0) of
                NONE => NONE
              | SOME covIdx =>
                  if covIdx >= setCnt orelse stOff + 6 + covIdx * 2 + 2 > len then NONE
                  else
                    let val setOff = stOff + Ot.u16 (tbl, stOff + 6 + covIdx * 2)
                    in
                      if setOff + 2 > len then NONE
                      else
                        let
                          val ruleCnt = Ot.u16 (tbl, setOff)
                          fun tryRule i =
                            if i >= ruleCnt orelse setOff + 2 + i * 2 + 2 > len then NONE
                            else
                              let val rOff = setOff + Ot.u16 (tbl, setOff + 2 + i * 2)
                              in
                                if rOff + 4 > len then tryRule (i + 1)
                                else
                                  let
                                    val gCnt = Ot.u16 (tbl, rOff)
                                    val lCnt = Ot.u16 (tbl, rOff + 2)
                                  in
                                    if gCnt < 1 orelse rOff + 4 + (gCnt - 1) * 2 + lCnt * 4 > len then
                                      tryRule (i + 1)
                                    else
                                      let
                                        val preds = List.tabulate (gCnt - 1, fn k =>
                                          let val want = Ot.u16 (tbl, rOff + 4 + k * 2)
                                          in fn g => g = want end)
                                      in
                                        case matchForward (buf, gdef, lkFlag, mfs, pos, preds) of
                                          SOME idxs => SOME (idxs, readSeqLookups (rOff + 4 + (gCnt - 1) * 2, lCnt))
                                        | NONE => tryRule (i + 1)
                                      end
                                  end
                              end
                        in tryRule 0 end
                    end
            end
          else if fmt = 2 then
            if stOff + 8 > len then NONE
            else
              let
                val covRel = Ot.u16 (tbl, stOff + 2)
                val cdOff = stOff + Ot.u16 (tbl, stOff + 4)
                val setCnt = Ot.u16 (tbl, stOff + 6)
              in
                case Ot.lookupCoverage (tbl, stOff + covRel, g0) of
                  NONE => NONE
                | SOME _ =>
                    let val c0 = Ot.lookupClassDef (tbl, cdOff, g0)
                    in
                      if c0 < 0 orelse c0 >= setCnt orelse stOff + 8 + c0 * 2 + 2 > len then NONE
                      else
                        let val csRel = Ot.u16 (tbl, stOff + 8 + c0 * 2)
                        in
                          if csRel = 0 then NONE
                          else
                            let val csOff = stOff + csRel
                            in
                              if csOff + 2 > len then NONE
                              else
                                let
                                  val ruleCnt = Ot.u16 (tbl, csOff)
                                  fun tryRule i =
                                    if i >= ruleCnt orelse csOff + 2 + i * 2 + 2 > len then NONE
                                    else
                                      let val rOff = csOff + Ot.u16 (tbl, csOff + 2 + i * 2)
                                      in
                                        if rOff + 4 > len then tryRule (i + 1)
                                        else
                                          let
                                            val gCnt = Ot.u16 (tbl, rOff)
                                            val lCnt = Ot.u16 (tbl, rOff + 2)
                                          in
                                            if gCnt < 1 orelse rOff + 4 + (gCnt - 1) * 2 + lCnt * 4 > len then
                                              tryRule (i + 1)
                                            else
                                              let
                                                val preds = List.tabulate (gCnt - 1, fn k =>
                                                  let val wantCls = Ot.u16 (tbl, rOff + 4 + k * 2)
                                                  in fn g => Ot.lookupClassDef (tbl, cdOff, g) = wantCls end)
                                              in
                                                case matchForward (buf, gdef, lkFlag, mfs, pos, preds) of
                                                  SOME idxs => SOME (idxs, readSeqLookups (rOff + 4 + (gCnt - 1) * 2, lCnt))
                                                | NONE => tryRule (i + 1)
                                              end
                                          end
                                      end
                                in tryRule 0 end
                            end
                        end
                    end
              end
          else if fmt = 3 then
            let
              val gCnt = Ot.u16 (tbl, stOff + 2)
              val lCnt = Ot.u16 (tbl, stOff + 4)
            in
              if gCnt < 1 orelse stOff + 6 + gCnt * 2 + lCnt * 4 > len then NONE
              else
                let
                  val cov0 = stOff + Ot.u16 (tbl, stOff + 6)
                in
                  case Ot.lookupCoverage (tbl, cov0, g0) of
                    NONE => NONE
                  | SOME _ =>
                      let
                        val preds = List.tabulate (gCnt - 1, fn k =>
                          let val cOff = stOff + Ot.u16 (tbl, stOff + 6 + (k + 1) * 2)
                          in fn g => Option.isSome (Ot.lookupCoverage (tbl, cOff, g)) end)
                      in
                        case matchForward (buf, gdef, lkFlag, mfs, pos, preds) of
                          SOME idxs => SOME (idxs, readSeqLookups (stOff + 6 + gCnt * 2, lCnt))
                        | NONE => NONE
                      end
                end
            end
          else NONE
        end
    end

  (* Parse ChainingContext (Types 6/8) subtable match -> SOME (matchedPositions, (seqIdx, lookupIdx) list) *)
  fun matchChainingSubtable (tbl : Word8Vector.vector, stOff : int, buf : gid_view,
                             pos : int, gdef : Ot.gdef_info, lkFlag : int, mfs : int option)
      : (int list * (int * int) list) option =
    let
      val len = Word8Vector.length tbl
      val g0 = #gidAt buf pos
      fun readSeqLookups (off, cnt) =
        if off + cnt * 4 > len then []
        else List.tabulate (cnt, fn k => (Ot.u16 (tbl, off + k * 4), Ot.u16 (tbl, off + k * 4 + 2)))
      fun lastOf [] = pos
        | lastOf [x] = x
        | lastOf (_ :: r) = lastOf r
    in
      if stOff <= 0 orelse stOff + 6 > len then NONE
      else
        let val fmt = Ot.u16 (tbl, stOff)
        in
          if fmt = 1 then
            let
              val covRel = Ot.u16 (tbl, stOff + 2)
              val setCnt = Ot.u16 (tbl, stOff + 4)
            in
              case Ot.lookupCoverage (tbl, stOff + covRel, g0) of
                NONE => NONE
              | SOME covIdx =>
                  if covIdx >= setCnt orelse stOff + 6 + covIdx * 2 + 2 > len then NONE
                  else
                    let val setOff = stOff + Ot.u16 (tbl, stOff + 6 + covIdx * 2)
                    in
                      if setOff + 2 > len then NONE
                      else
                        let
                          val ruleCnt = Ot.u16 (tbl, setOff)
                          fun tryRule i =
                            if i >= ruleCnt orelse setOff + 2 + i * 2 + 2 > len then NONE
                            else
                              let val rOff = setOff + Ot.u16 (tbl, setOff + 2 + i * 2)
                              in
                                if rOff + 2 > len then tryRule (i + 1)
                                else
                                  let
                                    val bCnt = Ot.u16 (tbl, rOff)
                                    val inOff = rOff + 2 + bCnt * 2
                                  in
                                    if inOff + 2 > len then tryRule (i + 1)
                                    else
                                      let
                                        val iCnt = Ot.u16 (tbl, inOff)
                                        val laOff = inOff + 2 + Int.max (0, iCnt - 1) * 2
                                      in
                                        if iCnt < 1 orelse laOff + 2 > len then tryRule (i + 1)
                                        else
                                          let
                                            val laCnt = Ot.u16 (tbl, laOff)
                                            val lkOff = laOff + 2 + laCnt * 2
                                          in
                                            if lkOff + 2 > len then tryRule (i + 1)
                                            else
                                              let
                                                val lCnt = Ot.u16 (tbl, lkOff)
                                                val bPreds = List.tabulate (bCnt, fn k =>
                                                  let val w = Ot.u16 (tbl, rOff + 2 + k * 2) in fn g => g = w end)
                                                val iPreds = List.tabulate (iCnt - 1, fn k =>
                                                  let val w = Ot.u16 (tbl, inOff + 2 + k * 2) in fn g => g = w end)
                                                val laPreds = List.tabulate (laCnt, fn k =>
                                                  let val w = Ot.u16 (tbl, laOff + 2 + k * 2) in fn g => g = w end)
                                              in
                                                if not (matchBacktrack (buf, gdef, lkFlag, mfs, pos, bPreds)) then
                                                  tryRule (i + 1)
                                                else
                                                  case matchForward (buf, gdef, lkFlag, mfs, pos, iPreds) of
                                                    NONE => tryRule (i + 1)
                                                  | SOME idxs =>
                                                      if matchLookahead (buf, gdef, lkFlag, mfs, lastOf idxs, laPreds) then
                                                        SOME (idxs, readSeqLookups (lkOff + 2, lCnt))
                                                      else tryRule (i + 1)
                                              end
                                          end
                                      end
                                  end
                              end
                        in tryRule 0 end
                    end
            end
          else if fmt = 2 then
            if stOff + 12 > len then NONE
            else
              let
                val covRel = Ot.u16 (tbl, stOff + 2)
                val bCdOff = stOff + Ot.u16 (tbl, stOff + 4)
                val iCdOff = stOff + Ot.u16 (tbl, stOff + 6)
                val laCdOff = stOff + Ot.u16 (tbl, stOff + 8)
                val setCnt = Ot.u16 (tbl, stOff + 10)
              in
                case Ot.lookupCoverage (tbl, stOff + covRel, g0) of
                  NONE => NONE
                | SOME _ =>
                    let val c0 = Ot.lookupClassDef (tbl, iCdOff, g0)
                    in
                      if c0 < 0 orelse c0 >= setCnt orelse stOff + 12 + c0 * 2 + 2 > len then NONE
                      else
                        let val csRel = Ot.u16 (tbl, stOff + 12 + c0 * 2)
                        in
                          if csRel = 0 then NONE
                          else
                            let val csOff = stOff + csRel
                            in
                              if csOff + 2 > len then NONE
                              else
                                let
                                  val ruleCnt = Ot.u16 (tbl, csOff)
                                  fun tryRule i =
                                    if i >= ruleCnt orelse csOff + 2 + i * 2 + 2 > len then NONE
                                    else
                                      let val rOff = csOff + Ot.u16 (tbl, csOff + 2 + i * 2)
                                      in
                                        if rOff + 2 > len then tryRule (i + 1)
                                        else
                                          let
                                            val bCnt = Ot.u16 (tbl, rOff)
                                            val inOff = rOff + 2 + bCnt * 2
                                          in
                                            if inOff + 2 > len then tryRule (i + 1)
                                            else
                                              let
                                                val iCnt = Ot.u16 (tbl, inOff)
                                                val laOff = inOff + 2 + Int.max (0, iCnt - 1) * 2
                                              in
                                                if iCnt < 1 orelse laOff + 2 > len then tryRule (i + 1)
                                                else
                                                  let
                                                    val laCnt = Ot.u16 (tbl, laOff)
                                                    val lkOff = laOff + 2 + laCnt * 2
                                                  in
                                                    if lkOff + 2 > len then tryRule (i + 1)
                                                    else
                                                      let
                                                        val lCnt = Ot.u16 (tbl, lkOff)
                                                        val bPreds = List.tabulate (bCnt, fn k =>
                                                          let val w = Ot.u16 (tbl, rOff + 2 + k * 2)
                                                          in fn g => Ot.lookupClassDef (tbl, bCdOff, g) = w end)
                                                        val iPreds = List.tabulate (iCnt - 1, fn k =>
                                                          let val w = Ot.u16 (tbl, inOff + 2 + k * 2)
                                                          in fn g => Ot.lookupClassDef (tbl, iCdOff, g) = w end)
                                                        val laPreds = List.tabulate (laCnt, fn k =>
                                                          let val w = Ot.u16 (tbl, laOff + 2 + k * 2)
                                                          in fn g => Ot.lookupClassDef (tbl, laCdOff, g) = w end)
                                                      in
                                                        if not (matchBacktrack (buf, gdef, lkFlag, mfs, pos, bPreds)) then
                                                          tryRule (i + 1)
                                                        else
                                                          case matchForward (buf, gdef, lkFlag, mfs, pos, iPreds) of
                                                            NONE => tryRule (i + 1)
                                                          | SOME idxs =>
                                                              if matchLookahead (buf, gdef, lkFlag, mfs, lastOf idxs, laPreds) then
                                                                SOME (idxs, readSeqLookups (lkOff + 2, lCnt))
                                                              else tryRule (i + 1)
                                                      end
                                                  end
                                              end
                                          end
                                      end
                                in tryRule 0 end
                            end
                        end
                    end
              end
          else if fmt = 3 then
            let
              val bCnt = Ot.u16 (tbl, stOff + 2)
              val inOff = stOff + 4 + bCnt * 2
            in
              if inOff + 2 > len then NONE
              else
                let
                  val iCnt = Ot.u16 (tbl, inOff)
                  val laOff = inOff + 2 + iCnt * 2
                in
                  if iCnt < 1 orelse laOff + 2 > len then NONE
                  else
                    let
                      val laCnt = Ot.u16 (tbl, laOff)
                      val lkOff = laOff + 2 + laCnt * 2
                    in
                      if lkOff + 2 > len then NONE
                      else
                        let
                          val lCnt = Ot.u16 (tbl, lkOff)
                          val cov0 = stOff + Ot.u16 (tbl, inOff + 2)
                        in
                          case Ot.lookupCoverage (tbl, cov0, g0) of
                            NONE => NONE
                          | SOME _ =>
                              let
                                val bPreds = List.tabulate (bCnt, fn k =>
                                  let val cOff = stOff + Ot.u16 (tbl, stOff + 4 + k * 2)
                                  in fn g => Option.isSome (Ot.lookupCoverage (tbl, cOff, g)) end)
                                val iPreds = List.tabulate (iCnt - 1, fn k =>
                                  let val cOff = stOff + Ot.u16 (tbl, inOff + 2 + (k + 1) * 2)
                                  in fn g => Option.isSome (Ot.lookupCoverage (tbl, cOff, g)) end)
                                val laPreds = List.tabulate (laCnt, fn k =>
                                  let val cOff = stOff + Ot.u16 (tbl, laOff + 2 + k * 2)
                                  in fn g => Option.isSome (Ot.lookupCoverage (tbl, cOff, g)) end)
                              in
                                if not (matchBacktrack (buf, gdef, lkFlag, mfs, pos, bPreds)) then NONE
                                else
                                  case matchForward (buf, gdef, lkFlag, mfs, pos, iPreds) of
                                    NONE => NONE
                                  | SOME idxs =>
                                      if matchLookahead (buf, gdef, lkFlag, mfs, lastOf idxs, laPreds) then
                                        SOME (idxs, readSeqLookups (lkOff + 2, lCnt))
                                      else NONE
                              end
                        end
                    end
                end
            end
          else NONE
        end
    end

  (* ---- GSUB engine (Lookups 1..8) ---- *)

  (* Mutable resizable glyph buffer for O(1) in-place 1->1 GSUB updates *)
  type gbuf = {arr : buf_glyph array ref, len : int ref}

  val dummyGlyph : buf_glyph = mkBufGlyph (0, NONE, 0, 0)

  fun gbufFromVector (v : buf_glyph vector) : gbuf =
    let
      val n = Vector.length v
      val cap = Int.max (16, n)
      val arr = Array.tabulate (cap, fn i => if i < n then Vector.sub (v, i) else dummyGlyph)
    in
      {arr = ref arr, len = ref n}
    end

  fun gbufToVector (gb : gbuf) : buf_glyph vector =
    let
      val a = !(#arr gb)
      val n = !(#len gb)
    in
      Vector.tabulate (n, fn i => Array.sub (a, i))
    end

  fun gbufLen (gb : gbuf) : int = !(#len gb)
  fun gbufSub (gb : gbuf, i : int) : buf_glyph = Array.sub (!(#arr gb), i)
  fun gbufSet (gb : gbuf, i : int, g : buf_glyph) : unit = Array.update (!(#arr gb), i, g)

  fun gbufView (gb : gbuf) : gid_view =
    {len = !(#len gb), gidAt = fn i => #gid (Array.sub (!(#arr gb), i))}

  fun gbufSplice (gb : gbuf, pos : int, delCount : int, insertList : buf_glyph list) : unit =
    case (delCount, insertList) of
      (1, [rep]) => gbufSet (gb, pos, rep)
    | _ =>
        let
          val oldA = !(#arr gb)
          val n = !(#len gb)
          val insLen = List.length insertList
          val after = pos + delCount
          val newLen = n - delCount + insLen
          val tailLen = n - after
          val curCap = Array.length oldA
          val dstA =
            if newLen <= curCap then oldA
            else
              let
                val newCap = Int.max (newLen, curCap * 2)
                val na = Array.array (newCap, dummyGlyph)
                fun copyPre i =
                  if i >= pos then ()
                  else (Array.update (na, i, Array.sub (oldA, i)); copyPre (i + 1))
                val () = copyPre 0
                val () = #arr gb := na
              in na end
          val () =
            if newLen > curCap then
              let
                fun copyTail k =
                  if k >= tailLen then ()
                  else (Array.update (dstA, pos + insLen + k, Array.sub (oldA, after + k));
                        copyTail (k + 1))
              in copyTail 0 end
            else if insLen > delCount then
              let
                fun shiftRight k =
                  if k < 0 then ()
                  else (Array.update (dstA, pos + insLen + k, Array.sub (dstA, after + k));
                        shiftRight (k - 1))
              in shiftRight (tailLen - 1) end
            else if insLen < delCount then
              let
                fun shiftLeft k =
                  if k >= tailLen then ()
                  else (Array.update (dstA, pos + insLen + k, Array.sub (dstA, after + k));
                        shiftLeft (k + 1))
              in shiftLeft 0 end
            else ()
          fun writeIns (_, []) = ()
            | writeIns (k, x :: xs) = (Array.update (dstA, pos + k, x); writeIns (k + 1, xs))
          val () = writeIns (0, insertList)
          val () = #len gb := newLen
        in () end

  fun matchMultipleSubtable (gsub : Word8Vector.vector, stOff : int, cur : buf_glyph,
                             curTotalLen : int, maxOutLen : int) : buf_glyph list option =
    let val len = Word8Vector.length gsub
    in
      if stOff <= 0 orelse stOff + 6 > len then NONE
      else
        let
          val fmt = Ot.u16 (gsub, stOff)
          val covOff = stOff + Ot.u16 (gsub, stOff + 2)
          val seqCnt = Ot.u16 (gsub, stOff + 4)
        in
          if fmt <> 1 then NONE
          else
            case Ot.lookupCoverage (gsub, covOff, #gid cur) of
              NONE => NONE
            | SOME covIdx =>
                if covIdx >= seqCnt orelse stOff + 6 + covIdx * 2 + 2 > len then NONE
                else
                  let val seqOff = stOff + Ot.u16 (gsub, stOff + 6 + covIdx * 2)
                  in
                    if seqOff + 2 > len then NONE
                    else
                      let val gCnt = Ot.u16 (gsub, seqOff)
                      in
                        if gCnt <= 0 orelse seqOff + 2 + gCnt * 2 > len
                           orelse curTotalLen - 1 + gCnt > maxOutLen then NONE
                        else
                          SOME (List.tabulate (gCnt, fn k =>
                            {gid = Ot.u16 (gsub, seqOff + 2 + k * 2),
                             cp = if k = 0 then #cp cur else NONE,
                             cluster = #cluster cur,
                             arabForm = #arabForm cur,
                             ligId = 0, ligComp = 0,
                             xAdv = 0, yAdv = 0, xOff = 0, yOff = 0}))
                      end
                  end
        end
    end

  fun matchLigatureSubtable (gsub : Word8Vector.vector, stOff : int, view : gid_view,
                             glyphAt : int -> buf_glyph, gdef : Ot.gdef_info,
                             lkFlag : int, mfs : int option, nextLigId : int ref,
                             pos : int) : (int * buf_glyph list) option =
    let
      val len = Word8Vector.length gsub
      val cur = glyphAt pos
    in
      if stOff <= 0 orelse stOff + 6 > len then NONE
      else
        let
          val fmt = Ot.u16 (gsub, stOff)
          val covOff = stOff + Ot.u16 (gsub, stOff + 2)
          val lsCnt = Ot.u16 (gsub, stOff + 4)
        in
          if fmt <> 1 then NONE
          else
            case Ot.lookupCoverage (gsub, covOff, #gid cur) of
              NONE => NONE
            | SOME covIdx =>
                if covIdx >= lsCnt orelse stOff + 6 + covIdx * 2 + 2 > len then NONE
                else
                  let val lsOff = stOff + Ot.u16 (gsub, stOff + 6 + covIdx * 2)
                  in
                    if lsOff + 2 > len then NONE
                    else
                      let
                        val ligCnt = Ot.u16 (gsub, lsOff)
                        fun tryLig i =
                          if i >= ligCnt orelse lsOff + 2 + i * 2 + 2 > len then NONE
                          else
                            let val ligOff = lsOff + Ot.u16 (gsub, lsOff + 2 + i * 2)
                            in
                              if ligOff + 4 > len then tryLig (i + 1)
                              else
                                let
                                  val ligGlyph = Ot.u16 (gsub, ligOff)
                                  val compCnt = Ot.u16 (gsub, ligOff + 2)
                                in
                                  if compCnt < 1 orelse ligOff + 4 + (compCnt - 1) * 2 > len then
                                    tryLig (i + 1)
                                  else
                                    let
                                      val preds = List.tabulate (compCnt - 1, fn k =>
                                        let val w = Ot.u16 (gsub, ligOff + 4 + k * 2)
                                        in fn g => g = w end)
                                    in
                                      case matchForward (view, gdef, lkFlag, mfs, pos, preds) of
                                        NONE => tryLig (i + 1)
                                      | SOME compIdxs =>
                                          let
                                            val lid = !nextLigId + 1
                                            val () = nextLigId := lid
                                            val lastIdx = List.foldl Int.max pos compIdxs
                                            val minCluster =
                                              List.foldl (fn (idx, m) =>
                                                Int.min (m, #cluster (glyphAt idx)))
                                                (#cluster cur) compIdxs
                                            fun compNumOf idx =
                                              let
                                                fun go ([], k) = k
                                                  | go (c :: cr, k) =
                                                      if idx <= c then k else go (cr, k + 1)
                                              in go (compIdxs, 0) end
                                            fun isComp idx = List.exists (fn c => c = idx) compIdxs
                                            fun collectMarks (k, acc) =
                                              if k > lastIdx then List.rev acc
                                              else if isComp k then collectMarks (k + 1, acc)
                                              else
                                                let val g = glyphAt k
                                                in
                                                  collectMarks (k + 1,
                                                    {gid = #gid g, cp = #cp g, cluster = minCluster,
                                                     arabForm = #arabForm g, ligId = lid,
                                                     ligComp = Int.max (1, compNumOf k),
                                                     xAdv = #xAdv g, yAdv = #yAdv g,
                                                     xOff = #xOff g, yOff = #yOff g} :: acc)
                                                end
                                            val ligRec = {
                                              gid = ligGlyph, cp = #cp cur, cluster = minCluster,
                                              arabForm = #arabForm cur, ligId = lid, ligComp = 0,
                                              xAdv = 0, yAdv = 0, xOff = 0, yOff = 0
                                            }
                                            val marks = collectMarks (pos + 1, [])
                                          in
                                            SOME (lastIdx, ligRec :: marks)
                                          end
                                    end
                                end
                            end
                      in tryLig 0 end
                  end
        end
    end

  fun applyGsubAt (gsub : Word8Vector.vector, llOff : int, gdef : Ot.gdef_info,
                   nextLigId : int ref, maxOutLen : int, nestedBudget : int ref,
                   depth : int, lkIdx : int, featArg : int, reqForm : int,
                   gb : gbuf, pos : int) : int option =
    if depth >= maxRecursionDepth orelse pos < 0 orelse pos >= gbufLen gb then NONE
    else if depth > 0 andalso !nestedBudget <= 0 then NONE
    else
      let
        val () = if depth > 0 then nestedBudget := !nestedBudget - 1 else ()
      in
        case readLookupHeader (gsub, llOff, lkIdx) of
          NONE => NONE
        | SOME (lkType, lkFlag, subOffs, mfs) =>
            let
              val cur = gbufSub (gb, pos)
              val len = Word8Vector.length gsub
            in
              if shouldSkip (gdef, lkFlag, mfs, #gid cur) orelse not (matchesFormMask (reqForm, cur)) then
                NONE
              else
                let
                  fun trySub (t : int, stOff : int) : int option =
                    if stOff <= 0 orelse stOff + 4 > len then NONE
                    else if t = 7 then
                      (* ExtensionSubst *)
                      (case OpenTypeLayout.readExtensionSubtable (gsub, stOff) of
                         SOME {lookupType = extType, subtableOffset} =>
                           if extType = 7 then NONE else trySub (extType, subtableOffset)
                       | NONE => NONE)
                    else if t = 1 then
                      (* SingleSubst *)
                      if stOff + 6 > len then NONE
                      else
                        let
                          val fmt = Ot.u16 (gsub, stOff)
                          val covOff = stOff + Ot.u16 (gsub, stOff + 2)
                        in
                          case Ot.lookupCoverage (gsub, covOff, #gid cur) of
                            NONE => NONE
                          | SOME covIdx =>
                              let
                                val newGidOpt =
                                  if fmt = 1 then
                                    let val d = Ot.i16 (gsub, stOff + 4)
                                    in SOME (Word.toInt (Word.andb (Word.fromInt (#gid cur + d), 0wxFFFF))) end
                                  else if fmt = 2 then
                                    let val cnt = Ot.u16 (gsub, stOff + 4)
                                    in
                                      if covIdx < cnt andalso stOff + 6 + covIdx * 2 + 2 <= len then
                                        SOME (Ot.u16 (gsub, stOff + 6 + covIdx * 2))
                                      else NONE
                                    end
                                  else NONE
                              in
                                case newGidOpt of
                                  NONE => NONE
                                | SOME ng =>
                                    let
                                      val rep = {
                                        gid = ng, cp = #cp cur, cluster = #cluster cur,
                                        arabForm = #arabForm cur, ligId = #ligId cur, ligComp = #ligComp cur,
                                        xAdv = #xAdv cur, yAdv = #yAdv cur, xOff = #xOff cur, yOff = #yOff cur
                                      }
                                    in gbufSet (gb, pos, rep); SOME (pos + 1) end
                              end
                        end
                    else if t = 2 then
                      (* MultipleSubst *)
                      (case matchMultipleSubtable (gsub, stOff, cur, gbufLen gb, maxOutLen) of
                         NONE => NONE
                       | SOME reps =>
                           (gbufSplice (gb, pos, 1, reps);
                            SOME (pos + List.length reps)))
                    else if t = 3 then
                      (* AlternateSubst: feature value is 1-based (1 -> alt[0], 2 -> alt[1]) *)
                      if stOff + 6 > len then NONE
                      else
                        let
                          val fmt = Ot.u16 (gsub, stOff)
                          val covOff = stOff + Ot.u16 (gsub, stOff + 2)
                          val asCnt = Ot.u16 (gsub, stOff + 4)
                        in
                          if fmt <> 1 then NONE
                          else
                            case Ot.lookupCoverage (gsub, covOff, #gid cur) of
                              NONE => NONE
                            | SOME covIdx =>
                                if covIdx >= asCnt orelse stOff + 6 + covIdx * 2 + 2 > len then NONE
                                else
                                  let val asOff = stOff + Ot.u16 (gsub, stOff + 6 + covIdx * 2)
                                  in
                                    if asOff + 2 > len then NONE
                                    else
                                      let val gCnt = Ot.u16 (gsub, asOff)
                                      in
                                        if gCnt <= 0 orelse asOff + 2 + gCnt * 2 > len then NONE
                                        else
                                          let
                                            val pickIdx = Int.max (0, Int.min (gCnt - 1, featArg - 1))
                                            val ng = Ot.u16 (gsub, asOff + 2 + pickIdx * 2)
                                            val rep = {
                                              gid = ng, cp = #cp cur, cluster = #cluster cur,
                                              arabForm = #arabForm cur, ligId = #ligId cur, ligComp = #ligComp cur,
                                              xAdv = #xAdv cur, yAdv = #yAdv cur, xOff = #xOff cur, yOff = #yOff cur
                                            }
                                          in gbufSet (gb, pos, rep); SOME (pos + 1) end
                                      end
                                  end
                        end
                    else if t = 4 then
                      (* LigatureSubst *)
                      (case matchLigatureSubtable (gsub, stOff, gbufView gb, fn k => gbufSub (gb, k),
                                                   gdef, lkFlag, mfs, nextLigId, pos) of
                         NONE => NONE
                       | SOME (lastIdx, repl) =>
                           let val delSpan = lastIdx - pos + 1
                           in
                             gbufSplice (gb, pos, delSpan, repl);
                             SOME (pos + List.length repl)
                           end)
                    else if t = 5 orelse t = 6 then
                      (* ContextSubst (5) / ChainingContextSubst (6) *)
                      let
                        val view = gbufView gb
                        val mRes =
                          if t = 5 then matchContextSubtable (gsub, stOff, view, pos, gdef, lkFlag, mfs)
                          else matchChainingSubtable (gsub, stOff, view, pos, gdef, lkFlag, mfs)
                      in
                        case mRes of
                          NONE => NONE
                        | SOME (matchedIdxs, seqLookups) =>
                            let
                              val idxArr = Array.fromList matchedIdxs
                              val nMatched = Array.length idxArr
                              fun runNested [] = Array.sub (idxArr, nMatched - 1) + 1
                                | runNested ((sIdx, subLk) :: rest) =
                                    if sIdx < 0 orelse sIdx >= nMatched then runNested rest
                                    else
                                      let
                                        val targetPos = Array.sub (idxArr, sIdx)
                                        val prevLen = gbufLen gb
                                      in
                                        case applyGsubAt (gsub, llOff, gdef, nextLigId, maxOutLen,
                                                          nestedBudget, depth + 1, subLk, featArg, 0,
                                                          gb, targetPos) of
                                          NONE => runNested rest
                                        | SOME _ =>
                                            let
                                              val delta = gbufLen gb - prevLen
                                              fun shift k =
                                                if k >= nMatched then ()
                                                else
                                                  (Array.update (idxArr, k, Array.sub (idxArr, k) + delta);
                                                   shift (k + 1))
                                              val () = if delta <> 0 then shift (sIdx + 1) else ()
                                            in
                                              runNested rest
                                            end
                                      end
                            in
                              SOME (runNested seqLookups)
                            end
                      end
                    else if t = 8 then
                      (* ReverseChainingSingleSubst *)
                      if stOff + 6 > len then NONE
                      else
                        let
                          val fmt = Ot.u16 (gsub, stOff)
                          val covOff = stOff + Ot.u16 (gsub, stOff + 2)
                        in
                          if fmt <> 1 then NONE
                          else
                            case Ot.lookupCoverage (gsub, covOff, #gid cur) of
                              NONE => NONE
                            | SOME covIdx =>
                                let
                                  val bCnt = Ot.u16 (gsub, stOff + 4)
                                  val laOff = stOff + 6 + bCnt * 2
                                in
                                  if laOff + 2 > len then NONE
                                  else
                                    let
                                      val laCnt = Ot.u16 (gsub, laOff)
                                      val subOff = laOff + 2 + laCnt * 2
                                    in
                                      if subOff + 2 > len then NONE
                                      else
                                        let val sCnt = Ot.u16 (gsub, subOff)
                                        in
                                          if covIdx >= sCnt orelse subOff + 2 + covIdx * 2 + 2 > len then NONE
                                          else
                                            let
                                              val view = gbufView gb
                                              val bPreds = List.tabulate (bCnt, fn k =>
                                                let val cOff = stOff + Ot.u16 (gsub, stOff + 6 + k * 2)
                                                in fn g => Option.isSome (Ot.lookupCoverage (gsub, cOff, g)) end)
                                              val laPreds = List.tabulate (laCnt, fn k =>
                                                let val cOff = stOff + Ot.u16 (gsub, laOff + 2 + k * 2)
                                                in fn g => Option.isSome (Ot.lookupCoverage (gsub, cOff, g)) end)
                                            in
                                              if matchBacktrack (view, gdef, lkFlag, mfs, pos, bPreds)
                                                 andalso matchLookahead (view, gdef, lkFlag, mfs, pos, laPreds)
                                              then
                                                let
                                                  val ng = Ot.u16 (gsub, subOff + 2 + covIdx * 2)
                                                  val rep = {
                                                    gid = ng, cp = #cp cur, cluster = #cluster cur,
                                                    arabForm = #arabForm cur, ligId = #ligId cur, ligComp = #ligComp cur,
                                                    xAdv = #xAdv cur, yAdv = #yAdv cur, xOff = #xOff cur, yOff = #yOff cur
                                                  }
                                                in gbufSet (gb, pos, rep); SOME (pos - 1) end
                                              else NONE
                                            end
                                        end
                                    end
                                end
                        end
                    else NONE

                  fun tryAll [] = NONE
                    | tryAll (stOff :: rest) =
                        case trySub (lkType, stOff) of
                          SOME r => SOME r
                        | NONE => tryAll rest
                in
                  tryAll subOffs
                end
            end
      end

  fun resolveGsubSubtables (gsub : Word8Vector.vector, lkType : int, subOffs : int list)
      : (int * int) list =
    if lkType <> 7 then List.map (fn off => (lkType, off)) subOffs
    else
      List.mapPartial (fn stOff =>
        case OpenTypeLayout.readExtensionSubtable (gsub, stOff) of
          SOME {lookupType = extType, subtableOffset} =>
            if extType = 7 then NONE else SOME (extType, subtableOffset)
        | NONE => NONE) subOffs

  fun applyGsubLookup (gsub : Word8Vector.vector, llOff : int, gdef : Ot.gdef_info,
                       nextLigId : int ref, maxOutLen : int, nestedBudget : int ref,
                       lkIdx : int, featArg : int, reqForm : int,
                       buf : buf_glyph vector) : buf_glyph vector =
    case readLookupHeader (gsub, llOff, lkIdx) of
      NONE => buf
    | SOME (lkType, lkFlag, subOffs, mfs) =>
        let
          val resolved = resolveGsubSubtables (gsub, lkType, subOffs)
          val allStreamable =
            not (List.null resolved)
            andalso List.all (fn (t, _) => t = 2 orelse t = 4) resolved
          val isRev =
            case resolved of
              (8, _) :: _ => true
            | _ => false
        in
          if allStreamable then
            (* Strictly O(n) streaming pass for top-level MultipleSubst / LigatureSubst *)
            let
              val n = Vector.length buf
              val view : gid_view = {len = n, gidAt = fn i => #gid (Vector.sub (buf, i))}
              fun glyphAt i = Vector.sub (buf, i)
              fun loop (i, outLen, outRev) =
                if i >= n then Vector.fromList (List.rev outRev)
                else
                  let
                    val cur = Vector.sub (buf, i)
                  in
                    if shouldSkip (gdef, lkFlag, mfs, #gid cur) orelse not (matchesFormMask (reqForm, cur)) then
                      loop (i + 1, outLen + 1, cur :: outRev)
                    else
                      let
                        val curTotal = outLen + (n - i)
                        fun trySubs [] = loop (i + 1, outLen + 1, cur :: outRev)
                          | trySubs ((2, stOff) :: rest) =
                              (case matchMultipleSubtable (gsub, stOff, cur, curTotal, maxOutLen) of
                                 NONE => trySubs rest
                               | SOME reps =>
                                   loop (i + 1, outLen + List.length reps, List.revAppend (reps, outRev)))
                          | trySubs ((4, stOff) :: rest) =
                              (case matchLigatureSubtable (gsub, stOff, view, glyphAt,
                                                           gdef, lkFlag, mfs, nextLigId, i) of
                                 NONE => trySubs rest
                               | SOME (lastIdx, repl) =>
                                   loop (lastIdx + 1, outLen + List.length repl, List.revAppend (repl, outRev)))
                          | trySubs (_ :: rest) = trySubs rest
                      in
                        trySubs resolved
                      end
                  end
            in
              loop (0, 0, [])
            end
          else
            let
              val gb = gbufFromVector buf
              val () =
                if isRev then
                  let
                    fun revScan i =
                      if i < 0 then ()
                      else
                        (ignore (applyGsubAt (gsub, llOff, gdef, nextLigId, maxOutLen,
                                              nestedBudget, 0, lkIdx, featArg, reqForm, gb, i));
                         revScan (i - 1))
                  in revScan (gbufLen gb - 1) end
                else
                  let
                    fun fwdScan i =
                      if i >= gbufLen gb then ()
                      else
                        case applyGsubAt (gsub, llOff, gdef, nextLigId, maxOutLen,
                                          nestedBudget, 0, lkIdx, featArg, reqForm, gb, i) of
                          SOME nextI => fwdScan (Int.max (i + 1, nextI))
                        | NONE => fwdScan (i + 1)
                  in fwdScan 0 end
            in
              gbufToVector gb
            end
        end

  (* ---- GPOS engine (Lookups 1..9) ---- *)

  val valueRecordSize = OpenTypeLayout.valueRecordSize

  fun addValueRecord (arr : buf_glyph array, idx : int, vr : OpenTypeLayout.value_record) : unit =
    let val g = Array.sub (arr, idx)
    in
      Array.update (arr, idx, {
        gid = #gid g, cp = #cp g, cluster = #cluster g, arabForm = #arabForm g,
        ligId = #ligId g, ligComp = #ligComp g,
        xAdv = #xAdv g + #xAdv vr, yAdv = #yAdv g + #yAdv vr,
        xOff = #xOff g + #xPos vr, yOff = #yOff g + #yPos vr
      })
    end

  fun addPos (arr : buf_glyph array, idx : int, xp : int, yp : int, xa : int, ya : int) : unit =
    addValueRecord (arr, idx, {xPos = xp, yPos = yp, xAdv = xa, yAdv = ya})

  fun readAnchor (v : Word8Vector.vector, off : int) : (int * int) option =
    if off <= 0 orelse off + 6 > Word8Vector.length v then NONE
    else SOME (Ot.i16 (v, off + 2), Ot.i16 (v, off + 4))

  fun readMarkEntry (v : Word8Vector.vector, maOff : int, covIdx : int) : (int * (int * int)) option =
    let val len = Word8Vector.length v
    in
      if maOff <= 0 orelse maOff + 2 > len then NONE
      else
        let val cnt = Ot.u16 (v, maOff)
        in
          if covIdx < 0 orelse covIdx >= cnt orelse maOff + 2 + covIdx * 4 + 4 > len then NONE
          else
            let
              val mCls = Ot.u16 (v, maOff + 2 + covIdx * 4)
              val aRel = Ot.u16 (v, maOff + 2 + covIdx * 4 + 2)
            in
              Option.map (fn pt => (mCls, pt)) (readAnchor (v, maOff + aRel))
            end
        end
    end

  fun sumAdvances (arr : buf_glyph array, lo : int, hi : int) : int =
    let
      fun lp (k, acc) =
        if k >= hi then acc
        else lp (k + 1, acc + #xAdv (Array.sub (arr, k)))
    in lp (lo, 0) end

  fun applyGposAt (gpos : Word8Vector.vector, llOff : int, gdef : Ot.gdef_info,
                   isRtl : bool, nestedBudget : int ref, depth : int,
                   lkIdx : int, arr : buf_glyph array, view : gid_view, pos : int) : int option =
    if depth >= maxRecursionDepth orelse pos < 0 orelse pos >= Array.length arr then NONE
    else if depth > 0 andalso !nestedBudget <= 0 then NONE
    else
      let
        val () = if depth > 0 then nestedBudget := !nestedBudget - 1 else ()
      in
        case readLookupHeader (gpos, llOff, lkIdx) of
          NONE => NONE
        | SOME (lkType, lkFlag, subOffs, mfs) =>
            let
              val cur = Array.sub (arr, pos)
              val len = Word8Vector.length gpos
            in
              if shouldSkip (gdef, lkFlag, mfs, #gid cur) then NONE
              else
                let
                  fun trySub (t : int, stOff : int) : int option =
                    if stOff <= 0 orelse stOff + 4 > len then NONE
                    else if t = 9 then
                      (* ExtensionPos *)
                      (case OpenTypeLayout.readExtensionSubtable (gpos, stOff) of
                         SOME {lookupType = extType, subtableOffset} =>
                           if extType = 9 then NONE else trySub (extType, subtableOffset)
                       | NONE => NONE)
                    else if t = 1 then
                      (* SinglePos *)
                      if stOff + 6 > len then NONE
                      else
                        let
                          val fmt = Ot.u16 (gpos, stOff)
                          val covOff = stOff + Ot.u16 (gpos, stOff + 2)
                          val vf = Ot.u16 (gpos, stOff + 4)
                        in
                          case Ot.lookupCoverage (gpos, covOff, #gid cur) of
                            NONE => NONE
                          | SOME covIdx =>
                              if fmt = 1 then
                                let val vr = OpenTypeLayout.readValueRecord (gpos, stOff + 6, vf)
                                in addValueRecord (arr, pos, vr); SOME (pos + 1) end
                              else if fmt = 2 then
                                let
                                  val cnt = Ot.u16 (gpos, stOff + 6)
                                  val vrSz = valueRecordSize vf
                                in
                                  if covIdx < cnt andalso stOff + 8 + covIdx * vrSz + vrSz <= len then
                                    let val vr = OpenTypeLayout.readValueRecord (gpos, stOff + 8 + covIdx * vrSz, vf)
                                    in addValueRecord (arr, pos, vr); SOME (pos + 1) end
                                  else NONE
                                end
                              else NONE
                        end
                    else if t = 2 then
                      (* PairPos (delegated to OpenTypeLayout.queryPairPosSubtable) *)
                      (case nextActive (view, gdef, lkFlag, mfs, pos + 1) of
                         NONE => NONE
                       | SOME pos2 =>
                           let val g2 = #gid (Array.sub (arr, pos2))
                           in
                             case OpenTypeLayout.queryPairPosSubtable (gpos, stOff, #gid cur, g2) of
                               NONE => NONE
                             | SOME {value1, value2, hasSecond} =>
                                 (addValueRecord (arr, pos, value1);
                                  addValueRecord (arr, pos2, value2);
                                  SOME (if hasSecond then pos2 + 1 else pos2))
                           end)
                    else if t = 3 then
                      (* CursiveAttachment *)
                      if stOff + 6 > len then NONE
                      else
                        (case nextActive (view, gdef, lkFlag, mfs, pos + 1) of
                           NONE => NONE
                         | SOME pos2 =>
                             let
                               val covOff = stOff + Ot.u16 (gpos, stOff + 2)
                               val ecCnt = Ot.u16 (gpos, stOff + 4)
                             in
                               case (Ot.lookupCoverage (gpos, covOff, #gid cur),
                                     Ot.lookupCoverage (gpos, covOff, #gid (Array.sub (arr, pos2)))) of
                                 (SOME c1, SOME c2) =>
                                   if c1 >= ecCnt orelse c2 >= ecCnt
                                      orelse stOff + 6 + Int.max (c1, c2) * 4 + 4 > len then NONE
                                   else
                                     let
                                       val exitRel = Ot.u16 (gpos, stOff + 6 + c1 * 4 + 2)
                                       val entryRel = Ot.u16 (gpos, stOff + 6 + c2 * 4)
                                     in
                                       if exitRel = 0 orelse entryRel = 0 then NONE
                                       else
                                         case (readAnchor (gpos, stOff + exitRel),
                                               readAnchor (gpos, stOff + entryRel)) of
                                           (SOME (ex, ey), SOME (nx, ny)) =>
                                             let
                                               val rtlFlag = Word.andb (Word.fromInt lkFlag, 0wx0001) <> 0w0
                                               val dy = ey - ny
                                             in
                                               if rtlFlag then
                                                 addPos (arr, pos, 0, #yOff (Array.sub (arr, pos2)) - dy,
                                                         ex - #xAdv cur, 0)
                                               else
                                                 (addPos (arr, pos, 0, 0, ex - #xAdv cur, 0);
                                                  addPos (arr, pos2, ~nx, #yOff cur + dy, 0, 0));
                                               SOME pos2
                                             end
                                         | _ => NONE
                                     end
                               | _ => NONE
                             end)
                    else if t = 4 then
                      (* MarkToBase *)
                      if stOff + 12 > len then NONE
                      else
                        let
                          val mCovOff = stOff + Ot.u16 (gpos, stOff + 2)
                          val bCovOff = stOff + Ot.u16 (gpos, stOff + 4)
                          val clsCnt = Ot.u16 (gpos, stOff + 6)
                          val maOff = stOff + Ot.u16 (gpos, stOff + 8)
                          val baOff = stOff + Ot.u16 (gpos, stOff + 10)
                        in
                          case Ot.lookupCoverage (gpos, mCovOff, #gid cur) of
                            NONE => NONE
                          | SOME mCovIdx =>
                              let
                                fun findBase k =
                                  if k < 0 then NONE
                                  else
                                    let val cls = Ot.gdefGlyphClass (gdef, #gid (Array.sub (arr, k)))
                                    in if cls = 3 then findBase (k - 1) else SOME k end
                              in
                                case findBase (pos - 1) of
                                  NONE => NONE
                                | SOME bPos =>
                                    let val bg = Array.sub (arr, bPos)
                                    in
                                      case (Ot.lookupCoverage (gpos, bCovOff, #gid bg),
                                            readMarkEntry (gpos, maOff, mCovIdx)) of
                                        (SOME bCovIdx, SOME (mCls, (mx, my))) =>
                                          if baOff + 2 > len orelse mCls >= clsCnt then NONE
                                          else
                                            let
                                              val bCnt = Ot.u16 (gpos, baOff)
                                              val aOffPtr = baOff + 2 + (bCovIdx * clsCnt + mCls) * 2
                                            in
                                              if bCovIdx >= bCnt orelse aOffPtr + 2 > len then NONE
                                              else
                                                let val aRel = Ot.u16 (gpos, aOffPtr)
                                                in
                                                  if aRel = 0 then NONE
                                                  else
                                                    case readAnchor (gpos, baOff + aRel) of
                                                      NONE => NONE
                                                    | SOME (bx, by) =>
                                                        let
                                                          val advAdj =
                                                            if isRtl then ~(sumAdvances (arr, bPos + 1, pos + 1))
                                                            else sumAdvances (arr, bPos, pos)
                                                          val dx = #xOff bg + bx - mx - advAdj
                                                          val dy = #yOff bg + by - my
                                                          val g = Array.sub (arr, pos)
                                                        in
                                                          Array.update (arr, pos, {
                                                            gid = #gid g, cp = #cp g, cluster = #cluster g,
                                                            arabForm = #arabForm g, ligId = #ligId g, ligComp = #ligComp g,
                                                            xAdv = #xAdv g, yAdv = #yAdv g, xOff = dx, yOff = dy
                                                          });
                                                          SOME (pos + 1)
                                                        end
                                                end
                                            end
                                      | _ => NONE
                                    end
                              end
                        end
                    else if t = 5 then
                      (* MarkToLigature *)
                      if stOff + 12 > len then NONE
                      else
                        let
                          val mCovOff = stOff + Ot.u16 (gpos, stOff + 2)
                          val lCovOff = stOff + Ot.u16 (gpos, stOff + 4)
                          val clsCnt = Ot.u16 (gpos, stOff + 6)
                          val maOff = stOff + Ot.u16 (gpos, stOff + 8)
                          val laOff = stOff + Ot.u16 (gpos, stOff + 10)
                        in
                          case Ot.lookupCoverage (gpos, mCovOff, #gid cur) of
                            NONE => NONE
                          | SOME mCovIdx =>
                              let
                                fun findLig k =
                                  if k < 0 then NONE
                                  else
                                    let val cls = Ot.gdefGlyphClass (gdef, #gid (Array.sub (arr, k)))
                                    in if cls = 3 then findLig (k - 1) else SOME k end
                              in
                                case findLig (pos - 1) of
                                  NONE => NONE
                                | SOME lPos =>
                                    let val lg = Array.sub (arr, lPos)
                                    in
                                      case (Ot.lookupCoverage (gpos, lCovOff, #gid lg),
                                            readMarkEntry (gpos, maOff, mCovIdx)) of
                                        (SOME lCovIdx, SOME (mCls, (mx, my))) =>
                                          if laOff + 2 > len orelse mCls >= clsCnt then NONE
                                          else
                                            let val lCnt = Ot.u16 (gpos, laOff)
                                            in
                                              if lCovIdx >= lCnt orelse laOff + 2 + lCovIdx * 2 + 2 > len then NONE
                                              else
                                                let val attOff = laOff + Ot.u16 (gpos, laOff + 2 + lCovIdx * 2)
                                                in
                                                  if attOff + 2 > len then NONE
                                                  else
                                                    let
                                                      val compCnt = Ot.u16 (gpos, attOff)
                                                      val compIdx =
                                                        if #ligId cur > 0 andalso #ligId cur = #ligId lg andalso #ligComp cur > 0
                                                        then Int.min (compCnt - 1, #ligComp cur - 1)
                                                        else compCnt - 1
                                                      val aOffPtr = attOff + 2 + (compIdx * clsCnt + mCls) * 2
                                                    in
                                                      if compIdx < 0 orelse aOffPtr + 2 > len then NONE
                                                      else
                                                        let val aRel = Ot.u16 (gpos, aOffPtr)
                                                        in
                                                          if aRel = 0 then NONE
                                                          else
                                                            case readAnchor (gpos, attOff + aRel) of
                                                              NONE => NONE
                                                            | SOME (lx, ly) =>
                                                                let
                                                                  val advAdj =
                                                                    if isRtl then ~(sumAdvances (arr, lPos + 1, pos + 1))
                                                                    else sumAdvances (arr, lPos, pos)
                                                                  val dx = #xOff lg + lx - mx - advAdj
                                                                  val dy = #yOff lg + ly - my
                                                                  val g = Array.sub (arr, pos)
                                                                in
                                                                  Array.update (arr, pos, {
                                                                    gid = #gid g, cp = #cp g, cluster = #cluster g,
                                                                    arabForm = #arabForm g, ligId = #ligId g, ligComp = #ligComp g,
                                                                    xAdv = #xAdv g, yAdv = #yAdv g, xOff = dx, yOff = dy
                                                                  });
                                                                  SOME (pos + 1)
                                                                end
                                                        end
                                                    end
                                                end
                                            end
                                      | _ => NONE
                                    end
                              end
                        end
                    else if t = 6 then
                      (* MarkToMark *)
                      if stOff + 12 > len then NONE
                      else
                        let
                          val m1CovOff = stOff + Ot.u16 (gpos, stOff + 2)
                          val m2CovOff = stOff + Ot.u16 (gpos, stOff + 4)
                          val clsCnt = Ot.u16 (gpos, stOff + 6)
                          val m1aOff = stOff + Ot.u16 (gpos, stOff + 8)
                          val m2aOff = stOff + Ot.u16 (gpos, stOff + 10)
                        in
                          case Ot.lookupCoverage (gpos, m1CovOff, #gid cur) of
                            NONE => NONE
                          | SOME m1CovIdx =>
                              (case prevActive (view, gdef, lkFlag, mfs, pos - 1) of
                                 NONE => NONE
                               | SOME m2Pos =>
                                   let val m2g = Array.sub (arr, m2Pos)
                                   in
                                     case (Ot.lookupCoverage (gpos, m2CovOff, #gid m2g),
                                           readMarkEntry (gpos, m1aOff, m1CovIdx)) of
                                       (SOME m2CovIdx, SOME (m1Cls, (mx, my))) =>
                                         if m2aOff + 2 > len orelse m1Cls >= clsCnt then NONE
                                         else
                                           let
                                             val m2Cnt = Ot.u16 (gpos, m2aOff)
                                             val aOffPtr = m2aOff + 2 + (m2CovIdx * clsCnt + m1Cls) * 2
                                           in
                                             if m2CovIdx >= m2Cnt orelse aOffPtr + 2 > len then NONE
                                             else
                                               let val aRel = Ot.u16 (gpos, aOffPtr)
                                               in
                                                 if aRel = 0 then NONE
                                                 else
                                                   case readAnchor (gpos, m2aOff + aRel) of
                                                     NONE => NONE
                                                   | SOME (bx, by) =>
                                                       let
                                                         val advAdj =
                                                           if isRtl then ~(sumAdvances (arr, m2Pos + 1, pos + 1))
                                                           else sumAdvances (arr, m2Pos, pos)
                                                         val dx = #xOff m2g + bx - mx - advAdj
                                                         val dy = #yOff m2g + by - my
                                                         val g = Array.sub (arr, pos)
                                                       in
                                                         Array.update (arr, pos, {
                                                           gid = #gid g, cp = #cp g, cluster = #cluster g,
                                                           arabForm = #arabForm g, ligId = #ligId g, ligComp = #ligComp g,
                                                           xAdv = #xAdv g, yAdv = #yAdv g, xOff = dx, yOff = dy
                                                         });
                                                         SOME (pos + 1)
                                                       end
                                               end
                                           end
                                     | _ => NONE
                                   end)
                        end
                    else if t = 7 orelse t = 8 then
                      (* ContextPos (7) / ChainingContextPos (8) *)
                      let
                        val mRes =
                          if t = 7 then matchContextSubtable (gpos, stOff, view, pos, gdef, lkFlag, mfs)
                          else matchChainingSubtable (gpos, stOff, view, pos, gdef, lkFlag, mfs)
                      in
                        case mRes of
                          NONE => NONE
                        | SOME (matchedIdxs, seqLookups) =>
                            let
                              val idxVec = Vector.fromList matchedIdxs
                              val nMatched = Vector.length idxVec
                              fun runNested [] = ()
                                | runNested ((sIdx, subLk) :: rest) =
                                    (if sIdx >= 0 andalso sIdx < nMatched then
                                       ignore (applyGposAt (gpos, llOff, gdef, isRtl, nestedBudget,
                                                            depth + 1, subLk, arr, view,
                                                            Vector.sub (idxVec, sIdx)))
                                     else ();
                                     runNested rest)
                              val () = runNested seqLookups
                            in
                              SOME (Vector.sub (idxVec, nMatched - 1) + 1)
                            end
                      end
                    else NONE

                  fun tryAll [] = NONE
                    | tryAll (stOff :: rest) =
                        case trySub (lkType, stOff) of
                          SOME r => SOME r
                        | NONE => tryAll rest
                in
                  tryAll subOffs
                end
            end
      end

  fun applyGposLookup (gpos : Word8Vector.vector, llOff : int, gdef : Ot.gdef_info,
                       isRtl : bool, nestedBudget : int ref, lkIdx : int,
                       arr : buf_glyph array, view : gid_view) : unit =
    let
      val n = Array.length arr
      fun scan i =
        if i >= n then ()
        else
          case applyGposAt (gpos, llOff, gdef, isRtl, nestedBudget, 0, lkIdx, arr, view, i) of
            SOME nextI => scan (Int.max (i + 1, nextI))
          | NONE => scan (i + 1)
    in scan 0 end

  (* Legacy kern Format 0 fallback (delegated to OpenTypeLayout) *)
  val queryLegacyKern = OpenTypeLayout.queryLegacyKern

  (* ---- Shape one uniform-font segment ---- *)

  fun shapeSegment (font : OpenType.font, opts : shape_options,
                    items : (int * int) list) : shaped_glyph list =
    if List.null items orelse not (Real.isFinite (#sizePt opts)) orelse #sizePt opts <= 0.0 then []
    else
      let
        val m = OpenType.metrics font
        val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
        val safeSizePt = #sizePt opts
        val scale = safeSizePt / upm
        val gdef = Ot.readGdef font
        val scriptTags = otScriptTags (#script opts)
        val isArab = List.exists (fn s => s = "arab") scriptTags
        val isRtl = #dir opts = FontBidi.Rtl

        val itemsVec = Vector.fromList items
        val cpsVec = Vector.map #1 itemsVec
        val arabForms = if isArab then computeArabicForms cpsVec else Vector.tabulate (Vector.length cpsVec, fn _ => 0)

        (* Map codepoints -> initial glyph buffer (with BiDi mirroring for RTL) *)
        val initBuf : buf_glyph vector =
          Vector.tabulate (Vector.length itemsVec, fn i =>
            let
              val (cp, cluster) = Vector.sub (itemsVec, i)
              val lookupCp =
                if isRtl then
                  (case FontBidi.mirrorCodepoint cp of SOME mp => mp | NONE => cp)
                else cp
              val gid = case OpenType.glyphId (font, lookupCp) of SOME g => g | NONE => 0
              val af = Vector.sub (arabForms, i)
            in
              mkBufGlyph (gid, SOME cp, cluster, af)
            end)

        (* Build active feature list *)
        val defaultFeats : (string * int) list =
          [("ccmp", 1), ("locl", 1), ("rlig", 1), ("liga", 1), ("clig", 1), ("calt", 1),
           ("kern", 1), ("mark", 1), ("mkmk", 1), ("curs", 1), ("dist", 1),
           ("abvm", 1), ("blwm", 1)]
          @ (if #tabularNums opts then [("tnum", 1)] else [])
        val userFeats = List.map (fn f : feature => (#tag f, #value f)) (#features opts)
        val mergedFeats = defaultFeats @ userFeats

        fun isFeatEnabled (tagName : string) : bool =
          let
            fun lp ([], cur) = cur
              | lp ((t, v) :: r, cur) = lp (r, if t = tagName then v > 0 else cur)
          in lp (mergedFeats, false) end

        val nextLigId = ref 0
        val maxOutLen = Int.max (64, Vector.length initBuf * 8)
        val gsubNestedBudget = ref (Int.max (4096, Vector.length initBuf * 32))

        (* 1. Apply GSUB lookups in LookupList order *)
        val afterGsub : buf_glyph vector =
          case OpenType.rawTable (font, "GSUB") of
            NONE => initBuf
          | SOME gsub =>
              if Word8Vector.length gsub < 10 then initBuf
              else
                let
                  val llOff = Ot.u16 (gsub, 8)
                  val globLookups =
                    Ot.collectActiveLookups (gsub, scriptTags, #language opts, mergedFeats)
                  (* For Arabic, collect isol/init/medi/fina separately with per-glyph form masks *)
                  val arabLookups =
                    if not isArab then []
                    else
                      let
                        fun tagLks (t, mask) =
                          List.map (fn (li, fv) => (li, fv, mask))
                            (Ot.collectActiveLookups (gsub, scriptTags, #language opts, [(t, 1)]))
                      in
                        tagLks ("isol", 1) @ tagLks ("init", 2) @ tagLks ("medi", 3) @ tagLks ("fina", 4)
                      end
                  val allGsub =
                    let
                      val taggedGlob = List.map (fn (li, fv) => (li, fv, 0)) globLookups
                      val sorted =
                        ListSort.sort (fn ((i1, _, m1), (i2, _, m2)) =>
                          case Int.compare (i1, i2) of
                            EQUAL => Int.compare (m2, m1) (* prefer masked Arabic entry over 0 *)
                          | ord => ord) (arabLookups @ taggedGlob)
                      fun dedup ([], acc) = List.rev acc
                        | dedup ((x as (i1, _, m1)) :: rest, acc) =
                            (case acc of
                               (i0, _, m0) :: _ =>
                                 if i1 = i0 andalso (m1 = m0 orelse m1 = 0) then dedup (rest, acc)
                                 else dedup (rest, x :: acc)
                             | [] => dedup (rest, [x]))
                    in
                      dedup (sorted, [])
                    end
                in
                  List.foldl (fn ((lkIdx, fv, mask), b) =>
                    applyGsubLookup (gsub, llOff, gdef, nextLigId, maxOutLen,
                                     gsubNestedBudget, lkIdx, fv, mask, b))
                    initBuf allGsub
                end

        (* 2. Populate nominal horizontal advances from hmtx *)
        val nOut = Vector.length afterGsub
        val posArr : buf_glyph array =
          Array.tabulate (nOut, fn i =>
            let
              val g = Vector.sub (afterGsub, i)
              val hm = OpenType.horizontalMetric (font, #gid g)
                       handle OpenType.OpenTypeError _ => {advanceWidth = 0, lsb = 0}
            in
              {gid = #gid g, cp = #cp g, cluster = #cluster g, arabForm = #arabForm g,
               ligId = #ligId g, ligComp = #ligComp g,
               xAdv = #advanceWidth hm, yAdv = 0, xOff = 0, yOff = 0}
            end)

        (* 3. Apply GPOS lookups in LookupList order (or legacy kern fallback) *)
        val gposView : gid_view = {len = nOut, gidAt = fn i => #gid (Array.sub (posArr, i))}
        val gposNestedBudget = ref (Int.max (4096, nOut * 32))
        val appliedGposKern = ref false
        val () =
          case OpenType.rawTable (font, "GPOS") of
            NONE => ()
          | SOME gpos =>
              if Word8Vector.length gpos < 10 then ()
              else
                let
                  val llOff = Ot.u16 (gpos, 8)
                  val gposLookups =
                    Ot.collectActiveLookups (gpos, scriptTags, #language opts, mergedFeats)
                  val kernOnly =
                    Ot.collectActiveLookups (gpos, scriptTags, #language opts, [("kern", 1)])
                  val () = if not (List.null kernOnly) then appliedGposKern := true else ()
                in
                  List.app (fn (lkIdx, _) =>
                    applyGposLookup (gpos, llOff, gdef, isRtl, gposNestedBudget,
                                     lkIdx, posArr, gposView)) gposLookups
                end

        val () =
          if (not (!appliedGposKern)) andalso isFeatEnabled "kern" then
            case OpenType.rawTable (font, "kern") of
              NONE => ()
            | SOME kern =>
                let
                  fun lp i =
                    if i + 1 >= nOut then ()
                    else
                      let
                        val g1 = Array.sub (posArr, i)
                        val g2 = Array.sub (posArr, i + 1)
                        val k = queryLegacyKern (kern, #gid g1, #gid g2)
                      in
                        if k <> 0 then addPos (posArr, i, 0, 0, k, 0) else ();
                        lp (i + 1)
                      end
                in lp 0 end
          else ()

        (* 4. For RTL runs, reverse glyph order into visual left-to-right order *)
        val finalList : buf_glyph list =
          let val raw = List.tabulate (nOut, fn i => Array.sub (posArr, i))
          in if isRtl then List.rev raw else raw end
      in
        List.map (fn g => {
          font = font,
          glyphId = #gid g,
          codepoint = #cp g,
          cluster = #cluster g,
          sizePt = safeSizePt,
          xAdvancePt = Real.fromInt (#xAdv g) * scale,
          yAdvancePt = Real.fromInt (#yAdv g) * scale,
          xOffsetPt = Real.fromInt (#xOff g) * scale,
          yOffsetPt = Real.fromInt (#yOff g) * scale
        }) finalList
      end

  (* ---- Public shapeRun with per-codepoint font fallback segmentation ---- *)

  fun headChecksum (f : OpenType.font) : (Word8.word * Word8.word * Word8.word * Word8.word) option =
    case OpenType.rawTable (f, "head") of
      SOME v =>
        if Word8Vector.length v >= 12 then
          SOME (Word8Vector.sub (v, 8), Word8Vector.sub (v, 9),
                Word8Vector.sub (v, 10), Word8Vector.sub (v, 11))
        else NONE
    | NONE => NONE

  fun sameFont (f1 : OpenType.font, f2 : OpenType.font) : bool =
    OpenType.familyName f1 = OpenType.familyName f2
    andalso OpenType.styleName f1 = OpenType.styleName f2
    andalso OpenType.postScriptName f1 = OpenType.postScriptName f2
    andalso OpenType.glyphCount f1 = OpenType.glyphCount f2
    andalso headChecksum f1 = headChecksum f2

  fun shapeRun (book : FontBook.t, query : FontBook.query, opts : shape_options, text : string)
      : shaped_glyph list =
    let
      val n = String.size text
    in
      if n = 0 orelse not (Real.isFinite (#sizePt opts)) orelse #sizePt opts <= 0.0 then []
      else
        let
          val primary = FontBook.resolveOptical (book, query, #sizePt opts)
          val isRtl = (#dir opts = FontBidi.Rtl)
          fun decode (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val (cp, len) = Utf8.next (text, i)
                val lookupCp =
                  if isRtl then
                    (case FontBidi.mirrorCodepoint cp of SOME mp => mp | NONE => cp)
                  else cp
                val f =
                  if Option.isSome (OpenType.glyphId (primary, lookupCp)) then primary
                  else FontBook.resolveForCodepoint (book, query, lookupCp)
              in
                decode (i + len, (f, cp, i) :: acc)
              end
          val decoded = decode (0, [])

          (* Group contiguous items that resolved to the same font *)
          fun group ([], curOpt, acc) =
                (case curOpt of
                   NONE => List.rev acc
                 | SOME (f, xs) => List.rev ((f, List.rev xs) :: acc))
            | group ((f, cp, cl) :: rest, curOpt, acc) =
                (case curOpt of
                   NONE => group (rest, SOME (f, [(cp, cl)]), acc)
                 | SOME (cf, xs) =>
                     if sameFont (cf, f) then group (rest, SOME (cf, (cp, cl) :: xs), acc)
                     else group (rest, SOME (f, [(cp, cl)]), (cf, List.rev xs) :: acc))

          val segments = group (decoded, NONE, [])
          val shapedSegs = List.map (fn (f, xs) => shapeSegment (f, opts, xs)) segments
        in
          if isRtl then List.concat (List.rev shapedSegs)
          else List.concat shapedSegs
        end
    end

  (* ---- Outlines and measurement ---- *)

  fun glyphOutlinePt (g : shaped_glyph) : G.segment list list =
    if not (Real.isFinite (#sizePt g)) orelse #sizePt g <= 0.0 then []
    else
      let
        val m = OpenType.metrics (#font g)
        val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
        val s = #sizePt g / upm
        val mat = G.scale (s, s)
        val out = OpenTypeOutline.glyphOutline (#font g, #glyphId g)
      in
        List.map (List.map (fn seg => G.transformSegment (mat, seg))) (#contours out)
      end
      handle OpenType.OpenTypeError _ => []

  fun measureRun (glyphs : shaped_glyph list) : run_metrics =
    let
      fun step (g : shaped_glyph, (penX, penY, maxAsc, maxDesc, bb)) =
        let
          val m = OpenType.metrics (#font g)
          val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
          val s = if Real.isFinite (#sizePt g) andalso #sizePt g > 0.0 then #sizePt g / upm else 0.0
          val asc = Real.fromInt (#ascender m) * s
          val desc = Real.abs (Real.fromInt (#descender m)) * s
          val gx = penX + #xOffsetPt g
          val gy = penY + #yOffsetPt g
          val gbb =
            if s <= 0.0 then G.EmptyBox
            else
              let
                val out = OpenTypeOutline.glyphOutline (#font g, #glyphId g)
                val mat = G.mul (G.translate (gx, gy), G.scale (s, s))
              in
                G.applyBBox (mat, #bbox out)
              end
              handle OpenType.OpenTypeError _ => G.EmptyBox
        in
          (penX + #xAdvancePt g,
           penY + #yAdvancePt g,
           Real.max (maxAsc, asc),
           Real.max (maxDesc, desc),
           G.unionBBox (bb, gbb))
        end
      val (advX, _, maxAsc, maxDesc, bb) = List.foldl step (0.0, 0.0, 0.0, 0.0, G.EmptyBox) glyphs
    in
      {advancePt = advX, ascentPt = maxAsc, descentPt = maxDesc, bboxPt = bb}
    end
end
