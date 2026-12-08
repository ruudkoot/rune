(* HarfBuzz-model OpenType GDEF, GSUB (Lookups 1..8), and GPOS (Lookups 1..9)
   shaping engine with legacy kern fallback, Arabic contextual joining,
   GDEF mark filtering, lookup recursion cap <= 64, and expansion cap <= 8x. *)

(* Implements: FONT_SHAPE *)
structure FontShape :> FONT_SHAPE =
struct
  structure Ot = FontOtTables
  structure U = FontUcdTables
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
             if String.size sc = 4 then [CharVector.map Char.toLower sc, "DFLT"]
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
      val jts = Vector.tabulate (n, fn i => U.joiningType (Vector.sub (cps, i)))
      val forms = Array.array (n, 0)
      fun joinsLeft jt = jt = U.jtL orelse jt = U.jtD orelse jt = U.jtC
      fun joinsRight jt = jt = U.jtR orelse jt = U.jtD orelse jt = U.jtC
      fun prevNonTrans i =
        if i < 0 then U.jtU
        else
          let val jt = Vector.sub (jts, i)
          in if jt = U.jtT then prevNonTrans (i - 1) else jt end
      fun nextNonTrans i =
        if i >= n then U.jtU
        else
          let val jt = Vector.sub (jts, i)
          in if jt = U.jtT then nextNonTrans (i + 1) else jt end
      fun assign i =
        if i >= n then ()
        else
          let
            val jt = Vector.sub (jts, i)
          in
            if jt = U.jtR orelse jt = U.jtL orelse jt = U.jtD then
              let
                val pJt = prevNonTrans (i - 1)
                val nJt = nextNonTrans (i + 1)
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

  (* Next/prev non-skipped index in vector *)
  fun nextActive (buf : buf_glyph vector, gdef : Ot.gdef_info, lkFlag : int,
                  mfs : int option, startIdx : int) : int option =
    let
      val n = Vector.length buf
      fun lp i =
        if i >= n then NONE
        else if shouldSkip (gdef, lkFlag, mfs, #gid (Vector.sub (buf, i))) then lp (i + 1)
        else SOME i
    in lp startIdx end

  fun prevActive (buf : buf_glyph vector, gdef : Ot.gdef_info, lkFlag : int,
                  mfs : int option, startIdx : int) : int option =
    let
      fun lp i =
        if i < 0 then NONE
        else if shouldSkip (gdef, lkFlag, mfs, #gid (Vector.sub (buf, i))) then lp (i - 1)
        else SOME i
    in lp startIdx end

  (* Read lookup header: (lkType, lkFlag, subtableOffsets, markFilterSetOpt) *)
  fun readLookupHeader (tbl : Word8Vector.vector, llOff : int, lkIdx : int)
      : (int * int * int list * int option) option =
    let val len = Word8Vector.length tbl
    in
      if llOff <= 0 orelse llOff + 2 > len then NONE
      else
        let val lkCnt = Ot.u16 (tbl, llOff)
        in
          if lkIdx < 0 orelse lkIdx >= lkCnt orelse llOff + 2 + lkIdx * 2 + 2 > len then NONE
          else
            let val lkOff = llOff + Ot.u16 (tbl, llOff + 2 + lkIdx * 2)
            in
              if lkOff + 6 > len then NONE
              else
                let
                  val lkType = Ot.u16 (tbl, lkOff)
                  val lkFlag = Ot.u16 (tbl, lkOff + 2)
                  val stCnt = Ot.u16 (tbl, lkOff + 4)
                  val subs =
                    List.tabulate (stCnt, fn i =>
                      if lkOff + 6 + i * 2 + 2 <= len then
                        lkOff + Ot.u16 (tbl, lkOff + 6 + i * 2)
                      else 0)
                  val useMfs = Word.andb (Word.fromInt lkFlag, 0wx0010) <> 0w0
                  val mfsOff = lkOff + 6 + stCnt * 2
                  val mfs =
                    if useMfs andalso mfsOff + 2 <= len then SOME (Ot.u16 (tbl, mfsOff))
                    else NONE
                in
                  SOME (lkType, lkFlag, subs, mfs)
                end
            end
        end
    end

  (* ---- Context / ChainingContext matching helpers (shared by GSUB 5/6 and GPOS 7/8) ---- *)

  (* Match input sequence of length `cnt` starting at `pos` (where pos already matched first element).
     Returns `SOME matchedIndices` (vector of indices in buf for positions 0..cnt-1) if all match. *)
  fun matchForward (buf : buf_glyph vector, gdef : Ot.gdef_info, lkFlag : int,
                    mfs : int option, startPos : int, preds : (int -> bool) list)
      : int list option =
    let
      fun lp (_, [], acc) = SOME (List.rev acc)
        | lp (cur, p :: ps, acc) =
            case nextActive (buf, gdef, lkFlag, mfs, cur) of
              NONE => NONE
            | SOME idx =>
                if p (#gid (Vector.sub (buf, idx))) then lp (idx + 1, ps, idx :: acc)
                else NONE
    in
      lp (startPos + 1, preds, [startPos])
    end

  fun matchLookahead (buf : buf_glyph vector, gdef : Ot.gdef_info, lkFlag : int,
                      mfs : int option, afterIdx : int, preds : (int -> bool) list) : bool =
    let
      fun lp (_, []) = true
        | lp (cur, p :: ps) =
            case nextActive (buf, gdef, lkFlag, mfs, cur) of
              NONE => false
            | SOME idx =>
                if p (#gid (Vector.sub (buf, idx))) then lp (idx + 1, ps)
                else false
    in lp (afterIdx + 1, preds) end

  (* Backtrack sequences in OpenType are ordered in reverse (closest preceding glyph first). *)
  fun matchBacktrack (buf : buf_glyph vector, gdef : Ot.gdef_info, lkFlag : int,
                      mfs : int option, beforeIdx : int, preds : (int -> bool) list) : bool =
    let
      fun lp (_, []) = true
        | lp (cur, p :: ps) =
            case prevActive (buf, gdef, lkFlag, mfs, cur) of
              NONE => false
            | SOME idx =>
                if p (#gid (Vector.sub (buf, idx))) then lp (idx - 1, ps)
                else false
    in lp (beforeIdx - 1, preds) end

  (* Parse Context (Types 5/7) subtable match -> SOME (matchedPositions, (seqIdx, lookupIdx) list) *)
  fun matchContextSubtable (tbl : Word8Vector.vector, stOff : int, buf : buf_glyph vector,
                            pos : int, gdef : Ot.gdef_info, lkFlag : int, mfs : int option)
      : (int list * (int * int) list) option =
    let
      val len = Word8Vector.length tbl
      val g0 = #gid (Vector.sub (buf, pos))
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
  fun matchChainingSubtable (tbl : Word8Vector.vector, stOff : int, buf : buf_glyph vector,
                             pos : int, gdef : Ot.gdef_info, lkFlag : int, mfs : int option)
      : (int list * (int * int) list) option =
    let
      val len = Word8Vector.length tbl
      val g0 = #gid (Vector.sub (buf, pos))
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

  fun spliceVec (v : buf_glyph vector, pos : int, delCount : int, insertList : buf_glyph list)
      : buf_glyph vector =
    let
      val n = Vector.length v
      val insLen = List.length insertList
      val after = pos + delCount
      val newLen = n - delCount + insLen
      val insVec = Vector.fromList insertList
    in
      Vector.tabulate (newLen, fn i =>
        if i < pos then Vector.sub (v, i)
        else if i < pos + insLen then Vector.sub (insVec, i - pos)
        else Vector.sub (v, after + (i - pos - insLen)))
    end

  fun applyGsubAt (gsub : Word8Vector.vector, llOff : int, gdef : Ot.gdef_info,
                   nextLigId : int ref, maxOutLen : int, depth : int,
                   lkIdx : int, featArg : int, reqForm : int,
                   buf : buf_glyph vector, pos : int) : (buf_glyph vector * int) option =
    if depth >= maxRecursionDepth orelse pos < 0 orelse pos >= Vector.length buf then NONE
    else
      case readLookupHeader (gsub, llOff, lkIdx) of
        NONE => NONE
      | SOME (lkType, lkFlag, subOffs, mfs) =>
          let
            val cur = Vector.sub (buf, pos)
            val len = Word8Vector.length gsub
          in
            if shouldSkip (gdef, lkFlag, mfs, #gid cur) orelse not (matchesFormMask (reqForm, cur)) then
              NONE
            else
              let
                fun trySub (t : int, stOff : int) : (buf_glyph vector * int) option =
                  if stOff <= 0 orelse stOff + 4 > len then NONE
                  else if t = 7 then
                    (* ExtensionSubst *)
                    if stOff + 8 > len then NONE
                    else trySub (Ot.u16 (gsub, stOff + 2), stOff + Ot.u32 (gsub, stOff + 4))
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
                                  in SOME (spliceVec (buf, pos, 1, [rep]), pos + 1) end
                            end
                      end
                  else if t = 2 then
                    (* MultipleSubst *)
                    if stOff + 6 > len then NONE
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
                                      if seqOff + 2 + gCnt * 2 > len
                                         orelse Vector.length buf - 1 + gCnt > maxOutLen then NONE
                                      else
                                        let
                                          val reps = List.tabulate (gCnt, fn k =>
                                            {gid = Ot.u16 (gsub, seqOff + 2 + k * 2),
                                             cp = if k = 0 then #cp cur else NONE,
                                             cluster = #cluster cur,
                                             arabForm = #arabForm cur,
                                             ligId = 0, ligComp = 0,
                                             xAdv = 0, yAdv = 0, xOff = 0, yOff = 0})
                                        in
                                          SOME (spliceVec (buf, pos, 1, reps), pos + gCnt)
                                        end
                                    end
                                end
                      end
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
                                        in SOME (spliceVec (buf, pos, 1, [rep]), pos + 1) end
                                    end
                                end
                      end
                  else if t = 4 then
                    (* LigatureSubst *)
                    if stOff + 6 > len then NONE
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
                                                    case matchForward (buf, gdef, lkFlag, mfs, pos, preds) of
                                                      NONE => tryLig (i + 1)
                                                    | SOME compIdxs =>
                                                        (* Keep skipped marks between components, attach to ligature *)
                                                        let
                                                          val lid = !nextLigId + 1
                                                          val () = nextLigId := lid
                                                          val lastIdx = List.foldl Int.max pos compIdxs
                                                          val minCluster =
                                                            List.foldl (fn (idx, m) =>
                                                              Int.min (m, #cluster (Vector.sub (buf, idx))))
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
                                                              let val g = Vector.sub (buf, k)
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
                                                          val delSpan = lastIdx - pos + 1
                                                          val newBuf = spliceVec (buf, pos, delSpan, ligRec :: marks)
                                                        in
                                                          SOME (newBuf, pos + 1 + List.length marks)
                                                        end
                                                  end
                                              end
                                          end
                                    in tryLig 0 end
                                end
                      end
                  else if t = 5 orelse t = 6 then
                    (* ContextSubst (5) / ChainingContextSubst (6) *)
                    let
                      val mRes =
                        if t = 5 then matchContextSubtable (gsub, stOff, buf, pos, gdef, lkFlag, mfs)
                        else matchChainingSubtable (gsub, stOff, buf, pos, gdef, lkFlag, mfs)
                    in
                      case mRes of
                        NONE => NONE
                      | SOME (matchedIdxs, seqLookups) =>
                          let
                            val idxArr = Array.fromList matchedIdxs
                            val nMatched = Array.length idxArr
                            fun runNested ([], curBuf) = (curBuf, Array.sub (idxArr, nMatched - 1) + 1)
                              | runNested ((sIdx, subLk) :: rest, curBuf) =
                                  if sIdx < 0 orelse sIdx >= nMatched then runNested (rest, curBuf)
                                  else
                                    let val targetPos = Array.sub (idxArr, sIdx)
                                    in
                                      case applyGsubAt (gsub, llOff, gdef, nextLigId, maxOutLen,
                                                        depth + 1, subLk, featArg, 0, curBuf, targetPos) of
                                        NONE => runNested (rest, curBuf)
                                      | SOME (newBuf, _) =>
                                          let
                                            val delta = Vector.length newBuf - Vector.length curBuf
                                            fun shift k =
                                              if k >= nMatched then ()
                                              else
                                                (Array.update (idxArr, k, Array.sub (idxArr, k) + delta);
                                                 shift (k + 1))
                                            val () = if delta <> 0 then shift (sIdx + 1) else ()
                                          in
                                            runNested (rest, newBuf)
                                          end
                                    end
                          in
                            SOME (runNested (seqLookups, buf))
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
                                            val bPreds = List.tabulate (bCnt, fn k =>
                                              let val cOff = stOff + Ot.u16 (gsub, stOff + 6 + k * 2)
                                              in fn g => Option.isSome (Ot.lookupCoverage (gsub, cOff, g)) end)
                                            val laPreds = List.tabulate (laCnt, fn k =>
                                              let val cOff = stOff + Ot.u16 (gsub, laOff + 2 + k * 2)
                                              in fn g => Option.isSome (Ot.lookupCoverage (gsub, cOff, g)) end)
                                          in
                                            if matchBacktrack (buf, gdef, lkFlag, mfs, pos, bPreds)
                                               andalso matchLookahead (buf, gdef, lkFlag, mfs, pos, laPreds)
                                            then
                                              let
                                                val ng = Ot.u16 (gsub, subOff + 2 + covIdx * 2)
                                                val rep = {
                                                  gid = ng, cp = #cp cur, cluster = #cluster cur,
                                                  arabForm = #arabForm cur, ligId = #ligId cur, ligComp = #ligComp cur,
                                                  xAdv = #xAdv cur, yAdv = #yAdv cur, xOff = #xOff cur, yOff = #yOff cur
                                                }
                                              in SOME (spliceVec (buf, pos, 1, [rep]), pos - 1) end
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

  fun isReverseGsubLookup (gsub : Word8Vector.vector, llOff : int, lkIdx : int) : bool =
    case readLookupHeader (gsub, llOff, lkIdx) of
      NONE => false
    | SOME (8, _, _, _) => true
    | SOME (7, _, stOff :: _, _) =>
        stOff > 0 andalso stOff + 4 <= Word8Vector.length gsub andalso Ot.u16 (gsub, stOff + 2) = 8
    | _ => false

  fun applyGsubLookup (gsub : Word8Vector.vector, llOff : int, gdef : Ot.gdef_info,
                       nextLigId : int ref, maxOutLen : int,
                       lkIdx : int, featArg : int, reqForm : int,
                       buf : buf_glyph vector) : buf_glyph vector =
    if isReverseGsubLookup (gsub, llOff, lkIdx) then
      let
        fun revScan (curBuf, i) =
          if i < 0 then curBuf
          else
            case applyGsubAt (gsub, llOff, gdef, nextLigId, maxOutLen, 0, lkIdx, featArg, reqForm, curBuf, i) of
              SOME (nb, _) => revScan (nb, i - 1)
            | NONE => revScan (curBuf, i - 1)
      in revScan (buf, Vector.length buf - 1) end
    else
      let
        fun fwdScan (curBuf, i) =
          if i >= Vector.length curBuf then curBuf
          else
            case applyGsubAt (gsub, llOff, gdef, nextLigId, maxOutLen, 0, lkIdx, featArg, reqForm, curBuf, i) of
              SOME (nb, nextI) => fwdScan (nb, Int.max (i + 1, nextI))
            | NONE => fwdScan (curBuf, i + 1)
      in fwdScan (buf, 0) end

  (* ---- GPOS engine (Lookups 1..9) ---- *)

  fun popcount8 (vf : int) : int =
    let
      val w = Word.andb (Word.fromInt vf, 0wxFF)
      fun lp (b, acc) =
        if b >= 8 then acc
        else lp (b + 1, if Word.andb (Word.>> (w, Word.fromInt b), 0w1) <> 0w0 then acc + 1 else acc)
    in lp (0, 0) end

  fun valueRecordSize (vf : int) : int = popcount8 vf * 2

  fun readValueRecord (v : Word8Vector.vector, off : int, vf : int) : int * int * int * int =
    let
      val w = Word.fromInt vf
      val len = Word8Vector.length v
      fun bit b = Word.andb (w, b) <> 0w0
      fun rd (b, curOff) =
        if bit b then
          let val vl = if curOff + 2 <= len then Ot.i16 (v, curOff) else 0
          in (vl, curOff + 2) end
        else (0, curOff)
      val (xp, o1) = rd (0wx0001, off)
      val (yp, o2) = rd (0wx0002, o1)
      val (xa, o3) = rd (0wx0004, o2)
      val (ya, _)  = rd (0wx0008, o3)
    in (xp, yp, xa, ya) end

  fun addPos (arr : buf_glyph array, idx : int, xp : int, yp : int, xa : int, ya : int) : unit =
    let val g = Array.sub (arr, idx)
    in
      Array.update (arr, idx, {
        gid = #gid g, cp = #cp g, cluster = #cluster g, arabForm = #arabForm g,
        ligId = #ligId g, ligComp = #ligComp g,
        xAdv = #xAdv g + xa, yAdv = #yAdv g + ya,
        xOff = #xOff g + xp, yOff = #yOff g + yp
      })
    end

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
                   isRtl : bool, depth : int, lkIdx : int, arr : buf_glyph array, pos : int) : int option =
    if depth >= maxRecursionDepth orelse pos < 0 orelse pos >= Array.length arr then NONE
    else
      case readLookupHeader (gpos, llOff, lkIdx) of
        NONE => NONE
      | SOME (lkType, lkFlag, subOffs, mfs) =>
          let
            val n = Array.length arr
            val cur = Array.sub (arr, pos)
            val len = Word8Vector.length gpos
            val bufVec = Array.vector arr
          in
            if shouldSkip (gdef, lkFlag, mfs, #gid cur) then NONE
            else
              let
                fun trySub (t : int, stOff : int) : int option =
                  if stOff <= 0 orelse stOff + 4 > len then NONE
                  else if t = 9 then
                    (* ExtensionPos *)
                    if stOff + 8 > len then NONE
                    else trySub (Ot.u16 (gpos, stOff + 2), stOff + Ot.u32 (gpos, stOff + 4))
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
                              let val (xp, yp, xa, ya) = readValueRecord (gpos, stOff + 6, vf)
                              in addPos (arr, pos, xp, yp, xa, ya); SOME (pos + 1) end
                            else if fmt = 2 then
                              let
                                val cnt = Ot.u16 (gpos, stOff + 6)
                                val vrSz = valueRecordSize vf
                              in
                                if covIdx < cnt andalso stOff + 8 + covIdx * vrSz + vrSz <= len then
                                  let val (xp, yp, xa, ya) = readValueRecord (gpos, stOff + 8 + covIdx * vrSz, vf)
                                  in addPos (arr, pos, xp, yp, xa, ya); SOME (pos + 1) end
                                else NONE
                              end
                            else NONE
                      end
                  else if t = 2 then
                    (* PairPos *)
                    if stOff + 10 > len then NONE
                    else
                      (case nextActive (bufVec, gdef, lkFlag, mfs, pos + 1) of
                         NONE => NONE
                       | SOME pos2 =>
                           let
                             val g2 = #gid (Array.sub (arr, pos2))
                             val fmt = Ot.u16 (gpos, stOff)
                             val covOff = stOff + Ot.u16 (gpos, stOff + 2)
                             val vf1 = Ot.u16 (gpos, stOff + 4)
                             val vf2 = Ot.u16 (gpos, stOff + 6)
                             val vr1Sz = valueRecordSize vf1
                             val vr2Sz = valueRecordSize vf2
                             val pairVrSz = vr1Sz + vr2Sz
                           in
                             case Ot.lookupCoverage (gpos, covOff, #gid cur) of
                               NONE => NONE
                             | SOME covIdx =>
                                 if fmt = 1 then
                                   let val psCnt = Ot.u16 (gpos, stOff + 8)
                                   in
                                     if covIdx >= psCnt orelse stOff + 10 + covIdx * 2 + 2 > len then NONE
                                     else
                                       let val psOff = stOff + Ot.u16 (gpos, stOff + 10 + covIdx * 2)
                                       in
                                         if psOff + 2 > len then NONE
                                         else
                                           let
                                             val pvCnt = Ot.u16 (gpos, psOff)
                                             val recSz = 2 + pairVrSz
                                             fun bsearch (lo, hi) =
                                               if lo > hi then NONE
                                               else
                                                 let
                                                   val mid = lo + (hi - lo) div 2
                                                   val rOff = psOff + 2 + mid * recSz
                                                 in
                                                   if rOff + recSz > len then NONE
                                                   else
                                                     let val sg = Ot.u16 (gpos, rOff)
                                                     in
                                                       if g2 < sg then bsearch (lo, mid - 1)
                                                       else if g2 > sg then bsearch (mid + 1, hi)
                                                       else SOME (rOff + 2)
                                                     end
                                                 end
                                           in
                                             case bsearch (0, pvCnt - 1) of
                                               NONE => NONE
                                             | SOME vrOff =>
                                                 let
                                                   val (xp1, yp1, xa1, ya1) = readValueRecord (gpos, vrOff, vf1)
                                                   val (xp2, yp2, xa2, ya2) = readValueRecord (gpos, vrOff + vr1Sz, vf2)
                                                 in
                                                   addPos (arr, pos, xp1, yp1, xa1, ya1);
                                                   addPos (arr, pos2, xp2, yp2, xa2, ya2);
                                                   SOME (if vf2 <> 0 then pos2 + 1 else pos2)
                                                 end
                                           end
                                       end
                                   end
                                 else if fmt = 2 then
                                   if stOff + 16 > len then NONE
                                   else
                                     let
                                       val cd1Off = stOff + Ot.u16 (gpos, stOff + 8)
                                       val cd2Off = stOff + Ot.u16 (gpos, stOff + 10)
                                       val c1Cnt = Ot.u16 (gpos, stOff + 12)
                                       val c2Cnt = Ot.u16 (gpos, stOff + 14)
                                       val c1 = Ot.lookupClassDef (gpos, cd1Off, #gid cur)
                                       val c2 = Ot.lookupClassDef (gpos, cd2Off, g2)
                                     in
                                       if c1 < 0 orelse c1 >= c1Cnt orelse c2 < 0 orelse c2 >= c2Cnt then NONE
                                       else
                                         let val vrOff = stOff + 16 + (c1 * c2Cnt + c2) * pairVrSz
                                         in
                                           if vrOff + pairVrSz > len then NONE
                                           else
                                             let
                                               val (xp1, yp1, xa1, ya1) = readValueRecord (gpos, vrOff, vf1)
                                               val (xp2, yp2, xa2, ya2) = readValueRecord (gpos, vrOff + vr1Sz, vf2)
                                             in
                                               addPos (arr, pos, xp1, yp1, xa1, ya1);
                                               addPos (arr, pos2, xp2, yp2, xa2, ya2);
                                               SOME (if vf2 <> 0 then pos2 + 1 else pos2)
                                             end
                                         end
                                     end
                                 else NONE
                           end)
                  else if t = 3 then
                    (* CursiveAttachment *)
                    if stOff + 6 > len then NONE
                    else
                      (case nextActive (bufVec, gdef, lkFlag, mfs, pos + 1) of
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
                                                        val advAdj = if isRtl then 0 else sumAdvances (arr, bPos, pos)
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
                                                                val advAdj = if isRtl then 0 else sumAdvances (arr, lPos, pos)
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
                            (case prevActive (bufVec, gdef, lkFlag, mfs, pos - 1) of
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
                                                       val advAdj = if isRtl then 0 else sumAdvances (arr, m2Pos, pos)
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
                        if t = 7 then matchContextSubtable (gpos, stOff, bufVec, pos, gdef, lkFlag, mfs)
                        else matchChainingSubtable (gpos, stOff, bufVec, pos, gdef, lkFlag, mfs)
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
                                     ignore (applyGposAt (gpos, llOff, gdef, isRtl, depth + 1, subLk,
                                                          arr, Vector.sub (idxVec, sIdx)))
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

  fun applyGposLookup (gpos : Word8Vector.vector, llOff : int, gdef : Ot.gdef_info,
                       isRtl : bool, lkIdx : int, arr : buf_glyph array) : unit =
    let
      val n = Array.length arr
      fun scan i =
        if i >= n then ()
        else
          case applyGposAt (gpos, llOff, gdef, isRtl, 0, lkIdx, arr, i) of
            SOME nextI => scan (Int.max (i + 1, nextI))
          | NONE => scan (i + 1)
    in scan 0 end

  (* Legacy kern Format 0 fallback (MS v0 & Apple AAT v1) *)
  fun queryLegacyKern (kern : Word8Vector.vector, lg : int, rg : int) : int =
    let
      val len = Word8Vector.length kern
      fun bsearch (pairsOff, nPairs) =
        let
          fun lp (lo, hi) =
            if lo > hi then NONE
            else
              let
                val mid = lo + (hi - lo) div 2
                val pOff = pairsOff + mid * 6
              in
                if pOff + 6 > len then NONE
                else
                  let
                    val a = Ot.u16 (kern, pOff)
                    val b = Ot.u16 (kern, pOff + 2)
                  in
                    if lg < a orelse (lg = a andalso rg < b) then lp (lo, mid - 1)
                    else if lg > a orelse (lg = a andalso rg > b) then lp (mid + 1, hi)
                    else SOME (Ot.i16 (kern, pOff + 4))
                  end
              end
        in lp (0, nPairs - 1) end
    in
      if len < 4 then 0
      else
        let val ver = Ot.u16 (kern, 0)
        in
          if ver = 0 then
            let
              val nTbl = Ot.u16 (kern, 2)
              fun scan (i, pos, acc) =
                if i >= nTbl orelse pos + 6 > len then acc
                else
                  let
                    val subLen = Ot.u16 (kern, pos + 2)
                    val cov = Word.fromInt (Ot.u16 (kern, pos + 4))
                    val fmt = Word.toInt (Word.>> (cov, 0w8))
                    val horiz = Word.andb (cov, 0wx01) <> 0w0
                    val minimum = Word.andb (cov, 0wx02) <> 0w0
                    val cross = Word.andb (cov, 0wx04) <> 0w0
                    val ovr = Word.andb (cov, 0wx08) <> 0w0
                    val nxt = pos + Int.max (6, subLen)
                  in
                    if fmt = 0 andalso horiz andalso (not minimum) andalso (not cross) andalso pos + 14 <= len then
                      let val nPairs = Ot.u16 (kern, pos + 6)
                      in
                        case bsearch (pos + 14, nPairs) of
                          NONE => scan (i + 1, nxt, acc)
                        | SOME v => scan (i + 1, nxt, if ovr then v else acc + v)
                      end
                    else scan (i + 1, nxt, acc)
                  end
            in scan (0, 4, 0) end
          else if len >= 8 andalso Ot.u32w (kern, 0) = 0wx00010000 then
            let
              val nTbl = Ot.u32 (kern, 4)
              fun scan (i, pos, acc) =
                if i >= nTbl orelse pos + 8 > len then acc
                else
                  let
                    val subLen = Ot.u32 (kern, pos)
                    val cov = Word.fromInt (Ot.u16 (kern, pos + 4))
                    val fmt = Word.toInt (Word.andb (cov, 0wxFF))
                    val vert = Word.andb (cov, 0wx8000) <> 0w0
                    val cross = Word.andb (cov, 0wx4000) <> 0w0
                    val nxt = pos + Int.max (8, subLen)
                  in
                    if fmt = 0 andalso (not vert) andalso (not cross) andalso pos + 16 <= len then
                      let val nPairs = Ot.u16 (kern, pos + 8)
                      in
                        case bsearch (pos + 16, nPairs) of
                          NONE => scan (i + 1, nxt, acc)
                        | SOME v => scan (i + 1, nxt, acc + v)
                      end
                    else scan (i + 1, nxt, acc)
                  end
            in scan (0, 8, 0) end
          else 0
        end
    end

  (* ---- Shape one uniform-font segment ---- *)

  fun shapeSegment (font : OpenType.font, opts : shape_options,
                    items : (int * int) list) : shaped_glyph list =
    if List.null items then []
    else
      let
        val m = OpenType.metrics font
        val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
        val scale = #sizePt opts / upm
        val gdef = Ot.readGdef font
        val scriptTags = otScriptTags (#script opts)
        val isArab = List.exists (fn s => s = "arab") scriptTags
        val isRtl = #dir opts = FontBidi.Rtl

        val cpsVec = Vector.fromList (List.map #1 items)
        val arabForms = if isArab then computeArabicForms cpsVec else Vector.tabulate (Vector.length cpsVec, fn _ => 0)

        (* Map codepoints -> initial glyph buffer (with BiDi mirroring for RTL) *)
        val initBuf : buf_glyph vector =
          Vector.tabulate (List.length items, fn i =>
            let
              val (cp, cluster) = List.nth (items, i)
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
                      fun ins (x as (i1, _, _), []) = [x]
                        | ins (x as (i1, _, _), (y as (i2, _, _)) :: ys) =
                            if i1 < i2 then x :: y :: ys
                            else y :: ins (x, ys)
                    in
                      List.foldl ins [] (arabLookups @ taggedGlob)
                    end
                in
                  List.foldl (fn ((lkIdx, fv, mask), b) =>
                    applyGsubLookup (gsub, llOff, gdef, nextLigId, maxOutLen, lkIdx, fv, mask, b))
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
                    applyGposLookup (gpos, llOff, gdef, isRtl, lkIdx, posArr)) gposLookups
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
          sizePt = #sizePt opts,
          xAdvancePt = Real.fromInt (#xAdv g) * scale,
          yAdvancePt = Real.fromInt (#yAdv g) * scale,
          xOffsetPt = Real.fromInt (#xOff g) * scale,
          yOffsetPt = Real.fromInt (#yOff g) * scale
        }) finalList
      end

  (* ---- Public shapeRun with per-codepoint font fallback segmentation ---- *)

  fun sameFont (f1 : OpenType.font, f2 : OpenType.font) : bool =
    OpenType.familyName f1 = OpenType.familyName f2
    andalso OpenType.styleName f1 = OpenType.styleName f2
    andalso OpenType.postScriptName f1 = OpenType.postScriptName f2
    andalso OpenType.glyphCount f1 = OpenType.glyphCount f2

  fun shapeRun (book : FontBook.t, query : FontBook.query, opts : shape_options, text : string)
      : shaped_glyph list =
    let
      val n = String.size text
    in
      if n = 0 then []
      else
        let
          val primary = FontBook.resolveOptical (book, query, #sizePt opts)
          fun decode (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val (cp, len) = Utf8.next (text, i)
                val f =
                  if Option.isSome (OpenType.glyphId (primary, cp)) then primary
                  else FontBook.resolveForCodepoint (book, query, cp)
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
          if #dir opts = FontBidi.Rtl then List.concat (List.rev shapedSegs)
          else List.concat shapedSegs
        end
    end

  (* ---- Outlines and measurement ---- *)

  fun glyphOutlinePt (g : shaped_glyph) : G.segment list list =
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
          val s = #sizePt g / upm
          val asc = Real.fromInt (#ascender m) * s
          val desc = Real.abs (Real.fromInt (#descender m)) * s
          val gx = penX + #xOffsetPt g
          val gy = penY + #yOffsetPt g
          val gbb =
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
