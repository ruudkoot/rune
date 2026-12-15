(* OpenType binary table helpers for lib/font: bounds-checked big-endian I/O,
   Coverage/ClassDef, ScriptList/FeatureList, GDEF (GlyphClassDef, MarkAttachClassDef,
   MarkGlyphSetsDef), GPOS optical size, post isFixedPitch, and ISO/IEC 14496-22
   section 6.3.6 MATH table reader and encoder. *)
structure FontOtTables =
struct
  (* ---- Safe bounds-checked big-endian readers ---- *)

  fun inBounds (v : Word8Vector.vector, off : int, n : int) : bool =
    let val len = Word8Vector.length v
    in off >= 0 andalso n >= 0 andalso off <= len andalso n <= len - off end

  fun u8 (v : Word8Vector.vector, off : int) : int =
    if inBounds (v, off, 1) then Word8.toInt (Word8Vector.sub (v, off))
    else 0

  fun u16 (v : Word8Vector.vector, off : int) : int =
    if inBounds (v, off, 2) then
      Word8.toInt (Word8Vector.sub (v, off)) * 256
      + Word8.toInt (Word8Vector.sub (v, off + 1))
    else 0

  fun i16 (v : Word8Vector.vector, off : int) : int =
    let val x = u16 (v, off)
    in if x >= 32768 then x - 65536 else x end

  fun u32 (v : Word8Vector.vector, off : int) : int =
    if inBounds (v, off, 4) then
      let
        val b0 = Word8.toInt (Word8Vector.sub (v, off))
        val b1 = Word8.toInt (Word8Vector.sub (v, off + 1))
        val b2 = Word8.toInt (Word8Vector.sub (v, off + 2))
        val b3 = Word8.toInt (Word8Vector.sub (v, off + 3))
      in
        if b0 >= 64 then 0
        else ((b0 * 256 + b1) * 256 + b2) * 256 + b3
      end
    else 0

  fun u32w (v : Word8Vector.vector, off : int) : Word32.word =
    if inBounds (v, off, 4) then
      let
        val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off)))
        val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 1)))
        val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 2)))
        val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 3)))
      in
        Word32.orb (
          Word32.orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
          Word32.orb (Word32.<< (b2, 0w8), b3))
      end
    else 0w0

  fun tag (v : Word8Vector.vector, off : int) : string =
    if inBounds (v, off, 4) then
      CharVector.tabulate (4, fn i => Char.chr (Word8.toInt (Word8Vector.sub (v, off + i))))
    else ""

  fun putU16 (x : int) : Word8.word list =
    let val u = Word.andb (Word.fromInt x, 0wxFFFF)
    in
      [Word8.fromInt (Word.toInt (Word.>> (u, 0w8))),
       Word8.fromInt (Word.toInt (Word.andb (u, 0wxFF)))]
    end

  fun putI16 (x : int) : Word8.word list =
    putU16 (if x < 0 then x + 65536 else x)

  fun putU32 (x : int) : Word8.word list =
    let val u = Word32.fromInt x
    in
      [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w24), 0wxFF))),
       Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w16), 0wxFF))),
       Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w8), 0wxFF))),
       Word8.fromInt (Word32.toInt (Word32.andb (u, 0wxFF)))]
    end

  (* ---- Coverage (Formats 1 & 2) and ClassDef (Formats 1 & 2) ---- *)

  fun lookupCoverage (v : Word8Vector.vector, covOff : int, gid : int) : int option =
    let val len = Word8Vector.length v
    in
      if covOff <= 0 orelse covOff + 4 > len then NONE
      else
        let val fmt = u16 (v, covOff)
        in
          if fmt = 1 then
            let val cnt = u16 (v, covOff + 2)
            in
              if covOff + 4 + cnt * 2 > len then NONE
              else
                let
                  val idx = BinarySearch.partitionPoint
                    (fn i => u16 (v, covOff + 4 + i * 2) < gid) (0, cnt)
                in
                  if idx < cnt andalso u16 (v, covOff + 4 + idx * 2) = gid then SOME idx
                  else NONE
                end
            end
          else if fmt = 2 then
            let val cnt = u16 (v, covOff + 2)
            in
              if covOff + 4 + cnt * 6 > len then NONE
              else
                let
                  val idx = BinarySearch.partitionPoint
                    (fn i => u16 (v, covOff + 4 + i * 6 + 2) < gid) (0, cnt)
                in
                  if idx < cnt then
                    let
                      val rOff = covOff + 4 + idx * 6
                      val sg = u16 (v, rOff)
                    in
                      if gid >= sg then SOME (u16 (v, rOff + 4) + (gid - sg))
                      else NONE
                    end
                  else NONE
                end
            end
          else NONE
        end
    end

  fun lookupClassDef (v : Word8Vector.vector, cdOff : int, gid : int) : int =
    let val len = Word8Vector.length v
    in
      if cdOff <= 0 orelse cdOff + 4 > len then 0
      else
        let val fmt = u16 (v, cdOff)
        in
          if fmt = 1 then
            if cdOff + 6 > len then 0
            else
              let
                val startGid = u16 (v, cdOff + 2)
                val cnt = u16 (v, cdOff + 4)
                val idx = gid - startGid
              in
                if idx >= 0 andalso idx < cnt andalso cdOff + 6 + idx * 2 + 2 <= len then
                  u16 (v, cdOff + 6 + idx * 2)
                else 0
              end
          else if fmt = 2 then
            let val cnt = u16 (v, cdOff + 2)
            in
              if cdOff + 4 + cnt * 6 > len then 0
              else
                let
                  val idx = BinarySearch.partitionPoint
                    (fn i => u16 (v, cdOff + 4 + i * 6 + 2) < gid) (0, cnt)
                in
                  if idx < cnt then
                    let
                      val rOff = cdOff + 4 + idx * 6
                      val sg = u16 (v, rOff)
                    in
                      if gid >= sg then u16 (v, rOff + 4) else 0
                    end
                  else 0
                end
            end
          else 0
        end
    end

  (* ---- GDEF table queries ---- *)

  type gdef_info = {
    raw : Word8Vector.vector option,
    glyphClassOff : int,
    markAttachOff : int,
    markGlyphSetsOff : int
  }

  fun readGdef (font : OpenType.font) : gdef_info =
    case OpenType.rawTable (font, "GDEF") of
      NONE => {raw = NONE, glyphClassOff = 0, markAttachOff = 0, markGlyphSetsOff = 0}
    | SOME v =>
        let val len = Word8Vector.length v
        in
          if len < 12 then
            {raw = NONE, glyphClassOff = 0, markAttachOff = 0, markGlyphSetsOff = 0}
          else
            let
              val major = u16 (v, 0)
              val minor = u16 (v, 2)
              val gcOff = u16 (v, 4)
              val maOff = u16 (v, 10)
              val mgsOff =
                if major = 1 andalso minor >= 2 andalso len >= 14 then u16 (v, 12)
                else 0
            in
              {raw = SOME v, glyphClassOff = gcOff, markAttachOff = maOff, markGlyphSetsOff = mgsOff}
            end
        end

  fun gdefGlyphClass (gdef : gdef_info, gid : int) : int =
    case #raw gdef of
      NONE => 0
    | SOME v =>
        if #glyphClassOff gdef = 0 then 0
        else lookupClassDef (v, #glyphClassOff gdef, gid)

  fun gdefMarkAttachClass (gdef : gdef_info, gid : int) : int =
    case #raw gdef of
      NONE => 0
    | SOME v =>
        if #markAttachOff gdef = 0 then 0
        else lookupClassDef (v, #markAttachOff gdef, gid)

  fun gdefInMarkGlyphSet (gdef : gdef_info, setIdx : int, gid : int) : bool =
    case #raw gdef of
      NONE => false
    | SOME v =>
        let
          val mgsOff = #markGlyphSetsOff gdef
          val len = Word8Vector.length v
        in
          if mgsOff <= 0 orelse mgsOff + 4 > len then false
          else
            let val cnt = u16 (v, mgsOff + 2)
            in
              if setIdx < 0 orelse setIdx >= cnt orelse mgsOff + 4 + setIdx * 4 + 4 > len then
                false
              else
                let val covRel = u32 (v, mgsOff + 4 + setIdx * 4)
                in
                  if covRel <= 0 then false
                  else Option.isSome (lookupCoverage (v, mgsOff + covRel, gid))
                end
            end
        end

  (* ---- ScriptList / LangSys / FeatureList resolution ---- *)

  fun sortDedupLookups (xs : (int * int) list) : (int * int) list =
    let
      fun insert ((idx, arg), []) = [(idx, arg)]
        | insert ((idx, arg), (h as (i2, a2)) :: t) =
            if idx < i2 then (idx, arg) :: h :: t
            else if idx = i2 then (idx, if arg <> 0 then arg else a2) :: t
            else h :: insert ((idx, arg), t)
    in
      List.foldl insert [] xs
    end

  fun resolveScriptFeatureIndices (v : Word8Vector.vector, scriptTags : string list,
                                   langTagOpt : string option) : int list option =
    let val len = Word8Vector.length v
    in
      if len < 10 then NONE
      else
        let val slOff = u16 (v, 4)
        in
          if slOff <= 0 orelse slOff + 2 > len then NONE
          else
            let
              val sCnt = u16 (v, slOff)
              fun findScript wantTag =
                let
                  fun lp i =
                    if i >= sCnt orelse slOff + 2 + i * 6 + 6 > len then NONE
                    else if tag (v, slOff + 2 + i * 6) = wantTag then
                      SOME (slOff + u16 (v, slOff + 2 + i * 6 + 4))
                    else lp (i + 1)
                in lp 0 end
              fun tryScripts [] = NONE
                | tryScripts (t :: tr) =
                    case findScript t of
                      SOME off => SOME off
                    | NONE => tryScripts tr
            in
              case tryScripts scriptTags of
                NONE => NONE
              | SOME sOff =>
                  if sOff + 4 > len then NONE
                  else
                    let
                      val defLangRel = u16 (v, sOff)
                      val langCnt = u16 (v, sOff + 2)
                      fun findLang wantLang =
                        let
                          fun lp i =
                            if i >= langCnt orelse sOff + 4 + i * 6 + 6 > len then NONE
                            else if tag (v, sOff + 4 + i * 6) = wantLang then
                              SOME (sOff + u16 (v, sOff + 4 + i * 6 + 4))
                            else lp (i + 1)
                        in lp 0 end
                      val lsOffOpt =
                        case langTagOpt of
                          SOME lt =>
                            (case findLang lt of
                               SOME off => SOME off
                             | NONE => if defLangRel > 0 then SOME (sOff + defLangRel) else NONE)
                        | NONE => if defLangRel > 0 then SOME (sOff + defLangRel) else NONE
                    in
                      case lsOffOpt of
                        NONE => NONE
                      | SOME lsOff =>
                          if lsOff + 6 > len then NONE
                          else
                            let
                              val reqIdx = u16 (v, lsOff + 2)
                              val fCnt = u16 (v, lsOff + 4)
                              fun readF (i, acc) =
                                if i >= fCnt orelse lsOff + 6 + i * 2 + 2 > len then List.rev acc
                                else readF (i + 1, u16 (v, lsOff + 6 + i * 2) :: acc)
                              val base = readF (0, [])
                            in
                              SOME (if reqIdx <> 0xFFFF then reqIdx :: base else base)
                            end
                    end
            end
        end
    end

  (* Returns sorted (lookupIndex, featureArgValue) pairs for enabled features.
     `features` maps feature tag -> value (0 disables, >= 1 enables with value). *)
  fun collectActiveLookups (v : Word8Vector.vector, scriptTags : string list,
                            langTagOpt : string option,
                            features : (string * int) list) : (int * int) list =
    let
      val len = Word8Vector.length v
      fun featValue (t : string) : int option =
        let
          fun lp ([], cur) = cur
            | lp ((ft, fv) :: r, cur) = lp (r, if ft = t then SOME fv else cur)
        in lp (features, NONE) end
    in
      if len < 10 orelse List.null features then []
      else
        let val flOff = u16 (v, 6)
        in
          if flOff <= 0 orelse flOff + 2 > len then []
          else
            let
              val fCnt = u16 (v, flOff)
              val candidateIndices =
                case resolveScriptFeatureIndices (v, scriptTags, langTagOpt) of
                  SOME idxs => idxs
                | NONE => List.tabulate (fCnt, fn i => i)
              fun addFeatureIdx (fIdx, acc) =
                if fIdx < 0 orelse fIdx >= fCnt orelse flOff + 2 + fIdx * 6 + 6 > len then acc
                else
                  let
                    val rOff = flOff + 2 + fIdx * 6
                    val ft = tag (v, rOff)
                    val fRel = u16 (v, rOff + 4)
                  in
                    case featValue ft of
                      NONE => acc
                    | SOME fv =>
                        if fv <= 0 then acc
                        else
                          let val fOff = flOff + fRel
                          in
                            if fOff + 4 > len then acc
                            else
                              let
                                val lkCnt = u16 (v, fOff + 2)
                                fun readLks (k, a) =
                                  if k >= lkCnt orelse fOff + 4 + k * 2 + 2 > len then a
                                  else readLks (k + 1, (u16 (v, fOff + 4 + k * 2), fv) :: a)
                              in readLks (0, acc) end
                          end
                  end
            in
              sortDedupLookups (List.foldl addFeatureIdx [] candidateIndices)
            end
        end
    end

  (* ---- Optical design size from GPOS 'size' feature & post isFixedPitch ---- *)

  fun readOpticalSizeFromGpos (font : OpenType.font) : real option =
    case OpenType.rawTable (font, "GPOS") of
      NONE => NONE
    | SOME gpos =>
        let val len = Word8Vector.length gpos
        in
          if len < 10 then NONE
          else
            let val flOff = u16 (gpos, 6)
            in
              if flOff <= 0 orelse flOff + 2 > len then NONE
              else
                let
                  val cnt = u16 (gpos, flOff)
                  fun scan i =
                    if i >= cnt orelse flOff + 2 + i * 6 + 6 > len then NONE
                    else
                      let
                        val rOff = flOff + 2 + i * 6
                        val ft = tag (gpos, rOff)
                      in
                        if ft = "size" then
                          let val fOff = flOff + u16 (gpos, rOff + 4)
                          in
                            if fOff + 4 > len then NONE
                            else
                              let val fpRel = u16 (gpos, fOff)
                              in
                                if fpRel = 0 orelse fOff + fpRel + 2 > len then NONE
                                else
                                  let val designSz = u16 (gpos, fOff + fpRel)
                                  in
                                    if designSz <= 0 then NONE
                                    (* Standard OpenType size is in decipoints (e.g. 100 = 10pt);
                                       Latin Modern OTFs encode points directly (5..17). *)
                                    else if designSz >= 30 then SOME (Real.fromInt designSz / 10.0)
                                    else SOME (Real.fromInt designSz)
                                  end
                              end
                          end
                        else scan (i + 1)
                      end
                in scan 0 end
            end
        end

  fun isFixedPitch (font : OpenType.font) : bool =
    case OpenType.rawTable (font, "post") of
      NONE => false
    | SOME post =>
        if Word8Vector.length post >= 16 then
          u32w (post, 12) <> 0w0
        else false

  (* ---- ISO/IEC 14496-22 section 6.3.6 OpenType MATH table (delegated to lib/opentype OpenTypeMath) ---- *)

  type math_constants = OpenTypeMath.math_constants
  type glyph_variant = OpenTypeMath.glyph_variant
  type glyph_part = OpenTypeMath.glyph_part
  type glyph_assembly = OpenTypeMath.glyph_assembly
  type glyph_construction = OpenTypeMath.glyph_construction
  datatype math_kern_corner = datatype OpenTypeMath.math_kern_corner
  type math_table = OpenTypeMath.math_table

  val fallbackMathConstants = OpenTypeMath.fallbackConstants
  val readMathTable = OpenTypeMath.readMathTable
  val mathItalicCorrection = OpenTypeMath.italicCorrection
  val mathTopAccentAttachment = OpenTypeMath.topAccentAttachment
  val mathIsExtendedShape = OpenTypeMath.isExtendedShape
  val mathKern = OpenTypeMath.kern
  val mathConstruction = OpenTypeMath.construction
  val buildMathTable = OpenTypeMath.buildMathTable
end
