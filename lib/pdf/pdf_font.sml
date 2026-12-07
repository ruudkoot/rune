(* PDF Standard 14 and subsetted OpenType Unicode /Type0 CIDFont embedding,
   kerning, measurement, and /ToUnicode CMap integration. *)

structure PdfFontInternal :>
sig
  datatype standard14 =
      Courier | CourierBold | CourierOblique | CourierBoldOblique
    | Helvetica | HelveticaBold | HelveticaOblique | HelveticaBoldOblique
    | TimesRoman | TimesBold | TimesItalic | TimesBoldItalic
    | Symbol | ZapfDingbats

  type font_handle

  val standard14Font : standard14 -> font_handle
  val fromOpenType : OpenType.font -> font_handle
  val encodeUtf8 : font_handle * string -> Word8Vector.vector
  val encodeKerningUtf8 : font_handle * string -> PdfContent.tj_item list
  val measureUtf8 : font_handle * real * string -> real
  val buildToUnicodeCMap : (int * int) list -> Word8Vector.vector
  val parseToUnicodeCMap : Word8Vector.vector -> (int * int list) list
  val embedIntoStore : PdfCos.store * font_handle -> PdfCos.store * PdfCos.obj_ref
  val embedIntoRef : PdfCos.store * PdfCos.obj_ref * font_handle -> PdfCos.store
  val isOpenType : font_handle -> bool
end =
struct
  datatype standard14 =
      Courier | CourierBold | CourierOblique | CourierBoldOblique
    | Helvetica | HelveticaBold | HelveticaOblique | HelveticaBoldOblique
    | TimesRoman | TimesBold | TimesItalic | TimesBoldItalic
    | Symbol | ZapfDingbats

  datatype font_handle =
      Std14 of standard14
    | OtFont of {
        font : OpenType.font,
        used : (int * int) list ref
      }

  fun standard14Font f = Std14 f

  fun fromOpenType ot = OtFont {font = ot, used = ref []}

  fun isOpenType (OtFont _) = true
    | isOpenType (Std14 _) = false

  fun std14BaseName f =
    case f of
      Courier => "Courier"
    | CourierBold => "Courier-Bold"
    | CourierOblique => "Courier-Oblique"
    | CourierBoldOblique => "Courier-BoldOblique"
    | Helvetica => "Helvetica"
    | HelveticaBold => "Helvetica-Bold"
    | HelveticaOblique => "Helvetica-Oblique"
    | HelveticaBoldOblique => "Helvetica-BoldOblique"
    | TimesRoman => "Times-Roman"
    | TimesBold => "Times-Bold"
    | TimesItalic => "Times-Italic"
    | TimesBoldItalic => "Times-BoldItalic"
    | Symbol => "Symbol"
    | ZapfDingbats => "ZapfDingbats"

  fun std14UsesWinAnsi f =
    case f of
      Symbol => false
    | ZapfDingbats => false
    | _ => true

  fun encodeStd14Byte (f : standard14, cp : int) : int =
    case f of
      Symbol =>
        (case PdfCmap.unicodeToSymbol cp of SOME b => b | NONE => 0x3F)
    | ZapfDingbats =>
        (case PdfCmap.unicodeToZapf cp of SOME b => b | NONE => 0x3F)
    | _ =>
        (case PdfCmap.unicodeToWinAnsi cp of SOME b => b | NONE => 0x3F)

  fun std14GlyphWidth (f : standard14, b : int) : int =
    case f of
      Courier => 600
    | CourierBold => 600
    | CourierOblique => 600
    | CourierBoldOblique => 600
    | Helvetica => PdfCmap.asciiWidth (PdfCmap.helvWidths, b, 556)
    | HelveticaOblique => PdfCmap.asciiWidth (PdfCmap.helvWidths, b, 556)
    | HelveticaBold => PdfCmap.asciiWidth (PdfCmap.helvBoldWidths, b, 556)
    | HelveticaBoldOblique => PdfCmap.asciiWidth (PdfCmap.helvBoldWidths, b, 556)
    | TimesRoman => PdfCmap.asciiWidth (PdfCmap.timesWidths, b, 500)
    | TimesBold => PdfCmap.asciiWidth (PdfCmap.timesBoldWidths, b, 500)
    | TimesItalic => PdfCmap.asciiWidth (PdfCmap.timesItalicWidths, b, 500)
    | TimesBoldItalic => PdfCmap.asciiWidth (PdfCmap.timesBoldItalicWidths, b, 500)
    | Symbol => 548
    | ZapfDingbats => 790

  fun encodeUtf8 (fh : font_handle, text : string) : Word8Vector.vector =
    let
      val cps = Utf8.explode text
    in
      case fh of
        Std14 s14 =>
          let
            val b = PdfLex.mkBuf (List.length cps)
            val () = List.app (fn cp => PdfLex.bufPushIntByte (b, encodeStd14Byte (s14, cp))) cps
          in
            PdfLex.bufToVector b
          end
      | OtFont {font, used} =>
          let
            val b = PdfLex.mkBuf (List.length cps * 2)
            val () =
              List.app (fn cp =>
                let
                  val gid =
                    case OpenType.glyphId (font, cp) of
                      SOME g => g
                    | NONE => 0
                  val () = if gid <> 0 then used := (gid, cp) :: !used else ()
                in
                  PdfLex.bufPushIntByte (b, (gid div 256) mod 256);
                  PdfLex.bufPushIntByte (b, gid mod 256)
                end) cps
          in
            PdfLex.bufToVector b
          end
    end

  fun encodeKerningUtf8 (fh : font_handle, text : string) : PdfContent.tj_item list =
    case fh of
      Std14 _ =>
        let val bs = encodeUtf8 (fh, text)
        in
          if Word8Vector.length bs = 0 then []
          else [PdfContent.TjText bs]
        end
    | OtFont {font, used} =>
        let
          val cps = Utf8.explode text
          val upem = Real.fromInt (Int.max (1, #unitsPerEm (OpenType.metrics font)))
          fun go ([], _, curBuf, itemsAcc) =
                let
                  val itemsFinal =
                    if PdfLex.bufLength curBuf > 0 then
                      PdfContent.TjText (PdfLex.bufToVector curBuf) :: itemsAcc
                    else itemsAcc
                in
                  List.rev itemsFinal
                end
            | go (cp :: rest, prevGidOpt, curBuf, itemsAcc) =
                let
                  val gid =
                    case OpenType.glyphId (font, cp) of
                      SOME g => g
                    | NONE => 0
                  val () = if gid <> 0 then used := (gid, cp) :: !used else ()
                  val kern =
                    case prevGidOpt of
                      SOME prevGid => OpenTypeLayout.kerningPair (font, prevGid, gid)
                    | NONE => 0
                in
                  if kern <> 0 then
                    let
                      val items1 =
                        if PdfLex.bufLength curBuf > 0 then
                          PdfContent.TjText (PdfLex.bufToVector curBuf) :: itemsAcc
                        else itemsAcc
                      (* ISO 32000-2 section 9.4.3: positive TJ adjustment moves left *)
                      val tjVal = ~ (Real.fromInt kern * 1000.0 / upem)
                      val items2 = PdfContent.TjAdjust tjVal :: items1
                      val nextBuf = PdfLex.mkBuf 32
                      val () = (
                        PdfLex.bufPushIntByte (nextBuf, (gid div 256) mod 256);
                        PdfLex.bufPushIntByte (nextBuf, gid mod 256)
                      )
                    in
                      go (rest, SOME gid, nextBuf, items2)
                    end
                  else (
                    PdfLex.bufPushIntByte (curBuf, (gid div 256) mod 256);
                    PdfLex.bufPushIntByte (curBuf, gid mod 256);
                    go (rest, SOME gid, curBuf, itemsAcc)
                  )
                end
        in
          go (cps, NONE, PdfLex.mkBuf (List.length cps * 2), [])
        end

  fun measureUtf8 (fh : font_handle, fontSizePt : real, text : string) : real =
    let
      val cps = Utf8.explode text
    in
      case fh of
        Std14 s14 =>
          let
            val total1000 =
              List.foldl (fn (cp, acc) => acc + std14GlyphWidth (s14, encodeStd14Byte (s14, cp))) 0 cps
          in
            Real.fromInt total1000 * fontSizePt / 1000.0
          end
      | OtFont {font, ...} =>
          let
            val upem = Real.fromInt (Int.max (1, #unitsPerEm (OpenType.metrics font)))
            fun lp ([], _, accUnits) = Real.fromInt accUnits * fontSizePt / upem
              | lp (cp :: rest, prevOpt, accUnits) =
                  let
                    val gid = case OpenType.glyphId (font, cp) of SOME g => g | NONE => 0
                    val adv = #advanceWidth (OpenType.horizontalMetric (font, gid))
                    val kern =
                      case prevOpt of
                        SOME pg => OpenTypeLayout.kerningPair (font, pg, gid)
                      | NONE => 0
                  in
                    lp (rest, SOME gid, accUnits + adv + kern)
                  end
          in
            lp (cps, NONE, 0)
          end
    end

  val buildToUnicodeCMap = PdfCmap.buildToUnicodeCMap
  val parseToUnicodeCMap = PdfCmap.parseToUnicodeCMap

  (* ---- OpenType subsetting and COS embedding ---- *)

  fun sanitizePsName (raw : string) : string =
    let
      val chars =
        List.filter (fn c =>
          let val o' = Char.ord c
          in o' >= 0x21 andalso o' <= 0x7E
             andalso c <> #"/" andalso c <> #"%" andalso c <> #"(" andalso c <> #")"
             andalso c <> #"<" andalso c <> #">" andalso c <> #"[" andalso c <> #"]"
             andalso c <> #"{" andalso c <> #"}" andalso c <> #"#"
          end) (String.explode raw)
      val s = String.implode chars
    in
      if String.size s = 0 then "RuneFont" else s
    end

  fun subsetTag (psName : string, retainedGids : int vector) : string =
    let
      val b = PdfLex.mkBuf (String.size psName + Vector.length retainedGids * 4 + 8)
      val () = PdfLex.bufPushString (b, psName ^ ":")
      val () = Vector.app (fn g => PdfLex.bufPushString (b, PdfLex.formatInt g ^ ",")) retainedGids
      val digest = Sha256.digest (Byte.bytesToString (PdfLex.bufToVector b))
      fun letter i =
        Char.chr (Char.ord #"A" + (Char.ord (String.sub (digest, i)) mod 26))
    in
      CharVector.tabulate (6, letter)
    end

  fun scale1000 (upem : int, v : int) : int =
    Real.round (Real.fromInt v * 1000.0 / Real.fromInt (Int.max (1, upem)))

  (* Compact sorted (gid, width1000) list into PDF /W [startGid [w0 w1 ...]] array *)
  fun buildWArray (gidWidths : (int * int) list) : PdfCos.obj =
    let
      fun groupRuns [] = []
        | groupRuns ((g0, w0) :: rest) =
            let
              fun go ([], rStart, _, wAcc, outAcc) =
                    List.rev ((rStart, List.rev wAcc) :: outAcc)
                | go ((g, w) :: xs, rStart, prevG, wAcc, outAcc) =
                    if g = prevG + 1 then
                      go (xs, rStart, g, w :: wAcc, outAcc)
                    else
                      go (xs, g, g, [w], (rStart, List.rev wAcc) :: outAcc)
            in
              go (rest, g0, g0, [w0], [])
            end
      val runs = groupRuns gidWidths
      val elems =
        List.concat (List.map (fn (startGid, ws) =>
          [PdfCos.Int startGid,
           PdfCos.Array (Vector.fromList (List.map PdfCos.Int ws))]) runs)
    in
      PdfCos.Array (Vector.fromList elems)
    end

  (* Reuse existing sub-object references if fontRef was already embedded earlier *)
  fun existingSubRefs (st : PdfCos.store, fontRef : PdfCos.obj_ref)
      : {cidRef : PdfCos.obj_ref, descRef : PdfCos.obj_ref,
         ffRef : PdfCos.obj_ref, tuRef : PdfCos.obj_ref} option =
    case PdfCos.lookup (st, fontRef) of
      SOME (PdfCos.Dict fDict) =>
        (case (PdfCos.dictGet (fDict, "DescendantFonts"), PdfCos.dictGet (fDict, "ToUnicode")) of
           (SOME (PdfCos.Array arr), SOME (PdfCos.Ref tuRef)) =>
             if Vector.length arr >= 1 then
               (case Vector.sub (arr, 0) of
                  PdfCos.Ref cidRef =>
                    (case PdfCos.lookup (st, cidRef) of
                       SOME (PdfCos.Dict cidDict) =>
                         (case PdfCos.dictGet (cidDict, "FontDescriptor") of
                            SOME (PdfCos.Ref descRef) =>
                              (case PdfCos.lookup (st, descRef) of
                                 SOME (PdfCos.Dict descDict) =>
                                   let
                                     val ffOpt =
                                       case PdfCos.dictGet (descDict, "FontFile2") of
                                         SOME (PdfCos.Ref r) => SOME r
                                       | _ =>
                                           (case PdfCos.dictGet (descDict, "FontFile3") of
                                              SOME (PdfCos.Ref r) => SOME r
                                            | _ => NONE)
                                   in
                                     case ffOpt of
                                       SOME ffRef => SOME {cidRef = cidRef, descRef = descRef,
                                                           ffRef = ffRef, tuRef = tuRef}
                                     | NONE => NONE
                                   end
                               | _ => NONE)
                          | _ => NONE)
                     | _ => NONE)
                | _ => NONE)
             else NONE
         | _ => NONE)
    | _ => NONE

  fun embedIntoRef (st0 : PdfCos.store, fontRef : PdfCos.obj_ref, fh : font_handle) : PdfCos.store =
    case fh of
      Std14 s14 =>
        let
          val base = [
            ("Type", PdfCos.Name "Font"),
            ("Subtype", PdfCos.Name "Type1"),
            ("BaseFont", PdfCos.Name (std14BaseName s14))
          ]
          val dict =
            if std14UsesWinAnsi s14 then
              base @ [("Encoding", PdfCos.Name "WinAnsiEncoding")]
            else base
        in
          PdfCos.update (st0, fontRef, PdfCos.Dict dict)
        end
    | OtFont {font, used} =>
        let
          (* Collect (gid, cp) pairs: use recorded used glyphs, or all cmap entries if none *)
          val rawPairs =
            case !used of
              [] =>
                List.foldr (fn ((cp, gid), acc) =>
                  if gid > 0 then (gid, cp) :: acc else acc) [] (OpenType.cmapEntries font)
            | xs => List.rev xs

          val pairMap =
            List.foldl (fn ((gid, cp), m) =>
              if gid > 0 then
                case PdfCmap.imapFind (m, gid) of
                  SOME _ => m
                | NONE => PdfCmap.imapInsert (m, gid, cp)
              else m) PdfCmap.E rawPairs
          val sortedPairs = PdfCmap.imapFoldr (fn (g, cp, acc) => (g, cp) :: acc) [] pairMap
          val reqGids = List.map #1 sortedPairs

          val subRes =
            OpenTypeSubset.subsetByGlyphIds {retainGids = true, dropHinting = true} (font, reqGids)
          val subsetBytes = #bytes subRes
          val retainedGids = #retainedGids subRes

          val m = OpenType.metrics font
          val upem = #unitsPerEm m
          val rawPs = case OpenType.postScriptName font of SOME s => s | NONE => "RuneFont"
          val psName = sanitizePsName rawPs
          val taggedName = subsetTag (psName, retainedGids) ^ "+" ^ psName

          val flv = OpenType.flavor font
          val isTrueType = (flv = OpenType.TrueType)
          val compressedFont =
            PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} subsetBytes
          val ffStream =
            if isTrueType then
              PdfCos.Stream {
                dict = [
                  ("Length", PdfCos.Int (Word8Vector.length compressedFont)),
                  ("Length1", PdfCos.Int (Word8Vector.length subsetBytes)),
                  ("Filter", PdfCos.Name "FlateDecode")
                ],
                rawData = compressedFont
              }
            else
              PdfCos.Stream {
                dict = [
                  ("Subtype", PdfCos.Name "OpenType"),
                  ("Length", PdfCos.Int (Word8Vector.length compressedFont)),
                  ("Filter", PdfCos.Name "FlateDecode")
                ],
                rawData = compressedFont
              }

          val toUnicodeRaw = PdfCmap.buildToUnicodeCMap sortedPairs
          val toUnicodeComp =
            PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} toUnicodeRaw
          val tuStream = PdfCos.Stream {
            dict = [
              ("Length", PdfCos.Int (Word8Vector.length toUnicodeComp)),
              ("Filter", PdfCos.Name "FlateDecode")
            ],
            rawData = toUnicodeComp
          }

          val flags =
            let
              val f0 = 4 (* Symbolic *)
              val f1 = if Real.abs (#italicAngle m) > 1.0e~4 then f0 + 64 else f0
            in f1 end
          val capH =
            case #capHeight m of
              SOME c => scale1000 (upem, c)
            | NONE => scale1000 (upem, #ascender m)
          val stemV =
            case #weightClass m of
              SOME w => if w >= 600 then 120 else 80
            | NONE => 80
          val bbox = PdfCos.Array (Vector.fromList [
            PdfCos.Int (scale1000 (upem, #xMin m)),
            PdfCos.Int (scale1000 (upem, #yMin m)),
            PdfCos.Int (scale1000 (upem, #xMax m)),
            PdfCos.Int (scale1000 (upem, #yMax m))
          ])

          val dw = scale1000 (upem, #advanceWidth (OpenType.horizontalMetric (font, 0)))
          val gidWidths =
            Vector.foldr (fn (gid, acc) =>
              (gid, scale1000 (upem, #advanceWidth (OpenType.horizontalMetric (font, gid)))) :: acc)
              [] retainedGids
          val wArr = buildWArray gidWidths

          val (st1, ffRef, tuRef, descRef, cidRef) =
            case existingSubRefs (st0, fontRef) of
              SOME {cidRef, descRef, ffRef, tuRef} =>
                let
                  val s1 = PdfCos.update (st0, ffRef, ffStream)
                  val s2 = PdfCos.update (s1, tuRef, tuStream)
                in
                  (s2, ffRef, tuRef, descRef, cidRef)
                end
            | NONE =>
                let
                  val (s1, ffRef) = PdfCos.alloc (st0, ffStream)
                  val (s2, tuRef) = PdfCos.alloc (s1, tuStream)
                  val (s3, descRef) = PdfCos.alloc (s2, PdfCos.Null)
                  val (s4, cidRef) = PdfCos.alloc (s3, PdfCos.Null)
                in
                  (s4, ffRef, tuRef, descRef, cidRef)
                end

          val ffKey = if isTrueType then "FontFile2" else "FontFile3"
          val descDict = PdfCos.Dict [
            ("Type", PdfCos.Name "FontDescriptor"),
            ("FontName", PdfCos.Name taggedName),
            ("Flags", PdfCos.Int flags),
            ("FontBBox", bbox),
            ("ItalicAngle", PdfCos.Real (#italicAngle m)),
            ("Ascent", PdfCos.Int (scale1000 (upem, #ascender m))),
            ("Descent", PdfCos.Int (scale1000 (upem, #descender m))),
            ("CapHeight", PdfCos.Int capH),
            ("StemV", PdfCos.Int stemV),
            (ffKey, PdfCos.Ref ffRef)
          ]
          val st2 = PdfCos.update (st1, descRef, descDict)

          val cidSysInfo = PdfCos.Dict [
            ("Registry", PdfCos.Str (Byte.stringToBytes "Adobe")),
            ("Ordering", PdfCos.Str (Byte.stringToBytes "Identity")),
            ("Supplement", PdfCos.Int 0)
          ]
          val cidSubtype = if isTrueType then "CIDFontType2" else "CIDFontType0"
          val cidBase = [
            ("Type", PdfCos.Name "Font"),
            ("Subtype", PdfCos.Name cidSubtype),
            ("BaseFont", PdfCos.Name taggedName),
            ("CIDSystemInfo", cidSysInfo),
            ("FontDescriptor", PdfCos.Ref descRef),
            ("DW", PdfCos.Int dw),
            ("W", wArr)
          ]
          val cidDict =
            PdfCos.Dict (
              if isTrueType then cidBase @ [("CIDToGIDMap", PdfCos.Name "Identity")]
              else cidBase)
          val st3 = PdfCos.update (st2, cidRef, cidDict)

          val type0Dict = PdfCos.Dict [
            ("Type", PdfCos.Name "Font"),
            ("Subtype", PdfCos.Name "Type0"),
            ("BaseFont", PdfCos.Name taggedName),
            ("Encoding", PdfCos.Name "Identity-H"),
            ("DescendantFonts", PdfCos.Array (Vector.fromList [PdfCos.Ref cidRef])),
            ("ToUnicode", PdfCos.Ref tuRef)
          ]
        in
          PdfCos.update (st3, fontRef, type0Dict)
        end

  fun embedIntoStore (st0 : PdfCos.store, fh : font_handle) : PdfCos.store * PdfCos.obj_ref =
    let
      val (st1, fontRef) = PdfCos.alloc (st0, PdfCos.Null)
      val st2 = embedIntoRef (st1, fontRef, fh)
    in
      (st2, fontRef)
    end
end

(* Implements: PDF_FONT *)
structure PdfFont : PDF_FONT =
struct
  datatype standard14 = datatype PdfFontInternal.standard14
  type font_handle = PdfFontInternal.font_handle

  val standard14Font = PdfFontInternal.standard14Font
  val fromOpenType = PdfFontInternal.fromOpenType
  val encodeUtf8 = PdfFontInternal.encodeUtf8
  val encodeKerningUtf8 = PdfFontInternal.encodeKerningUtf8
  val measureUtf8 = PdfFontInternal.measureUtf8
  val buildToUnicodeCMap = PdfFontInternal.buildToUnicodeCMap
  val parseToUnicodeCMap = PdfFontInternal.parseToUnicodeCMap
  val embedIntoStore = PdfFontInternal.embedIntoStore
end
