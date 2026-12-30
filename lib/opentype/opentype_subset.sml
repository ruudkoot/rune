(* Deterministic TrueType and CFF font subsetting with transitive composite closure. *)

(* Implements: OPENTYPE_SUBSET *)
structure OpenTypeSubset :> OPENTYPE_SUBSET =
struct
  structure B = OtBin

  type options = {retainGids : bool, dropHinting : bool}

  type subset_result = {
    font : OpenType.font,
    bytes : Word8Vector.vector,
    oldToNewGid : (int * int) list,
    retainedGids : int vector
  }

  val defaultOptions : options = {retainGids = false, dropHinting = true}

  fun fail (code, off, msg) =
    raise OpenType.OpenTypeError {code = code, offset = off, message = msg}

  fun wrapBin (f : unit -> 'a) : 'a =
    f ()
    handle B.BinError {code, offset, message} =>
      fail (OtGlyf.mapErrCode code, offset, message)

  (* ---- Helper utilities ---- *)

  fun patchU16 (v : Word8Vector.vector, off : int, n : int) : Word8Vector.vector =
    let
      val w = Word.andb (Word.fromInt n, 0wxFFFF)
      val hi = Word8.fromInt (Word.toInt (Word.>> (w, 0w8)))
      val lo = Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))
    in
      Word8Vector.tabulate (Word8Vector.length v, fn i =>
        if i = off then hi else if i = off + 1 then lo else Word8Vector.sub (v, i))
    end

  fun buildHmtx (hmetrics : OpenType.hmetric list) : Word8Vector.vector =
    let val b = B.newBuf (List.length hmetrics * 4)
    in
      List.app (fn {advanceWidth, lsb} => (
        B.putU16 (b, Int.max (0, advanceWidth));
        B.putI16 (b, lsb)
      )) hmetrics;
      B.toVector b
    end

  fun buildPostV3Preserving (postOpt : Word8Vector.vector option) : Word8Vector.vector =
    let
      val b = B.newBuf 32
    in
      B.putU32w (b, 0wx00030000);
      case postOpt of
        SOME p =>
          if Word8Vector.length p >= 32 then
            B.putBytes (b, B.slice (p, 4, 28))
          else
            (B.putFixed (b, 0.0); B.putI16 (b, ~100); B.putI16 (b, 50); B.putZeros (b, 20))
      | NONE =>
          (B.putFixed (b, 0.0); B.putI16 (b, ~100); B.putI16 (b, 50); B.putZeros (b, 20));
      B.toVector b
    end

  val macNames258 : string vector = Vector.fromList [
    ".notdef", ".null", "nonmarkingreturn", "space", "exclam", "quotedbl", "numbersign", "dollar",
    "percent", "ampersand", "quotesingle", "parenleft", "parenright", "asterisk", "plus", "comma",
    "hyphen", "period", "slash", "zero", "one", "two", "three", "four",
    "five", "six", "seven", "eight", "nine", "colon", "semicolon", "less",
    "equal", "greater", "question", "at", "A", "B", "C", "D",
    "E", "F", "G", "H", "I", "J", "K", "L",
    "M", "N", "O", "P", "Q", "R", "S", "T",
    "U", "V", "W", "X", "Y", "Z", "bracketleft", "backslash",
    "bracketright", "asciicircum", "underscore", "grave", "a", "b", "c", "d",
    "e", "f", "g", "h", "i", "j", "k", "l",
    "m", "n", "o", "p", "q", "r", "s", "t",
    "u", "v", "w", "x", "y", "z", "braceleft", "bar",
    "braceright", "asciitilde", "Adieresis", "Aring", "Ccedilla", "Eacute", "Ntilde", "Odieresis",
    "Udieresis", "aacute", "agrave", "acircumflex", "adieresis", "atilde", "aring", "ccedilla",
    "eacute", "egrave", "ecircumflex", "edieresis", "iacute", "igrave", "icircumflex", "idieresis",
    "ntilde", "oacute", "ograve", "ocircumflex", "odieresis", "otilde", "uacute", "ugrave",
    "ucircumflex", "udieresis", "dagger", "degree", "cent", "sterling", "section", "bullet",
    "paragraph", "germandbls", "registered", "copyright", "trademark", "acute", "dieresis", "notequal",
    "AE", "Oslash", "infinity", "plusminus", "lessequal", "greaterequal", "yen", "mu",
    "partialdiff", "summation", "product", "pi", "integral", "ordfeminine", "ordmasculine", "Omega",
    "ae", "oslash", "questiondown", "exclamdown", "logicalnot", "radical", "florin", "approxequal",
    "Delta", "guillemotleft", "guillemotright", "ellipsis", "nonbreakingspace", "Agrave", "Atilde", "Otilde",
    "OE", "oe", "endash", "emdash", "quotedblleft", "quotedblright", "quoteleft", "quoteright",
    "divide", "lozenge", "ydieresis", "Ydieresis", "fraction", "currency", "guilsinglleft", "guilsinglright",
    "fi", "fl", "daggerdbl", "periodcentered", "quotesinglbase", "quotedblbase", "perthousand", "Acircumflex",
    "Ecircumflex", "Aacute", "Edieresis", "Egrave", "Iacute", "Icircumflex", "Idieresis", "Igrave",
    "Oacute", "Ocircumflex", "apple", "Ograve", "Uacute", "Ucircumflex", "Ugrave", "dotlessi",
    "circumflex", "tilde", "macron", "breve", "dotaccent", "ring", "cedilla", "hungarumlaut",
    "ogonek", "caron", "Lslash", "lslash", "Scaron", "scaron", "Zcaron", "zcaron",
    "brokenbar", "Eth", "eth", "Yacute", "yacute", "Thorn", "thorn", "minus",
    "multiply", "onesuperior", "twosuperior", "threesuperior", "onehalf", "onequarter", "threequarters", "franc",
    "Gbreve", "gbreve", "Idotaccent", "Scedilla", "scedilla", "Cacute", "cacute", "Ccaron",
    "ccaron", "dcroat"
  ]

  val macIdxMap : int StringMap.map =
    Vector.foldli (fn (i, s, m) => StringMap.insert (m, s, i)) StringMap.empty macNames258

  fun findMacIdx (name : string) : int option =
    StringMap.find (macIdxMap, name)

  fun buildPostV2Preserving (postOpt : Word8Vector.vector option, glyphNames : string list) : Word8Vector.vector =
    let
      val customNames : string list ref = ref []
      val customMap : int StringMap.map ref = ref StringMap.empty
      val customCount = ref 0
      fun intern name =
        case findMacIdx name of
          SOME idx => idx
        | NONE =>
            (case StringMap.find (!customMap, name) of
               SOME idx => idx
             | NONE =>
                 let
                   val idx = 258 + !customCount
                   val () = customNames := name :: !customNames
                   val () = customMap := StringMap.insert (!customMap, name, idx)
                   val () = customCount := !customCount + 1
                 in idx end)
      val indices = List.map intern glyphNames
      val b = B.newBuf (34 + List.length indices * 2 + 64)
    in
      B.putU32w (b, 0wx00020000);
      (case postOpt of
         SOME p =>
           if Word8Vector.length p >= 32 then B.putBytes (b, B.slice (p, 4, 28))
           else (B.putFixed (b, 0.0); B.putI16 (b, ~100); B.putI16 (b, 50); B.putZeros (b, 20))
       | NONE => (B.putFixed (b, 0.0); B.putI16 (b, ~100); B.putI16 (b, 50); B.putZeros (b, 20)));
      B.putU16 (b, List.length indices);
      List.app (fn idx => B.putU16 (b, idx)) indices;
      List.app (fn s =>
        let val sl = Int.min (255, String.size s)
        in B.putU8 (b, sl); B.putBytes (b, B.stringToBytes (String.substring (s, 0, sl))) end)
        (List.rev (!customNames));
      B.toVector b
    end

  fun packSfntAndParse (sfntVer : Word32.word, tables : (string * Word8Vector.vector) list)
      : OpenType.font * Word8Vector.vector =
    let
      val sorted = B.sortBy (fn ((a, _), (b, _)) => String.compare (a, b)) tables
      val numTables = List.length sorted
      val {searchRange, entrySelector, rangeShift} = B.searchParams numTables
      val headerSize = 12 + numTables * 16
      val b = B.newBuf 2048
      fun pad4Len n = let val r = n mod 4 in if r = 0 then n else n + (4 - r) end
      val () = (
        B.putU32w (b, sfntVer);
        B.putU16 (b, numTables);
        B.putU16 (b, searchRange);
        B.putU16 (b, entrySelector);
        B.putU16 (b, rangeShift)
      )
      fun writeDir ([], _) = ()
        | writeDir ((t, d) :: rest, curOff) =
            let val origLen = Word8Vector.length d
            in
              B.putTag (b, t);
              B.putU32w (b, B.calcChecksumVec d);
              B.putU32 (b, curOff);
              B.putU32 (b, origLen);
              writeDir (rest, curOff + pad4Len origLen)
            end
      val () = writeDir (sorted, headerSize)
      val () = List.app (fn (_, d) => (B.putBytes (b, d); B.pad4 b)) sorted
      val f0 = OpenType.parse (B.toVector b)
      val finalBytes = OpenType.toBytes f0
      val finalFont = OpenType.parse finalBytes
    in
      (finalFont, finalBytes)
    end

  (* ---- Transitive composite closure (TrueType) ---- *)

  fun computeRetainedGids (font : OpenType.font, requested : int list,
                           glyfLocaOpt : (Word8Vector.vector * int vector) option) : int vector =
    let
      val origN = OpenType.glyphCount font
      val seen = Array.array (origN, false)
      val () = Array.update (seen, 0, true) (* always retain GID 0 (.notdef) *)
      val q0 = Queue.enqueue (Queue.empty, (0, 0))
      val qInit =
        List.foldl (fn (g, q) =>
          if g > 0 andalso g < origN andalso not (Array.sub (seen, g)) then
            (Array.update (seen, g, true); Queue.enqueue (q, (g, 0)))
          else q) q0 requested
      val () =
        case glyfLocaOpt of
          NONE => ()
        | SOME (glyf, locaOffs) =>
            let
              fun bfs q =
                case Queue.dequeue q of
                  NONE => ()
                | SOME ((g, depth), rest) =>
                    if depth >= 32 then bfs rest
                    else
                      let
                        val comps = OtGlyf.collectDirectComponents (glyf, locaOffs, origN, g)
                        val nextQ =
                          List.foldl (fn (cg, qq) =>
                            if cg >= 0 andalso cg < origN andalso not (Array.sub (seen, cg)) then
                              (Array.update (seen, cg, true);
                               Queue.enqueue (qq, (cg, depth + 1)))
                            else qq) rest comps
                      in
                        bfs nextQ
                      end
            in
              bfs qInit
            end
      fun collect (i, acc) =
        if i >= origN then Vector.fromList (List.rev acc)
        else collect (i + 1, if Array.sub (seen, i) then i :: acc else acc)
    in
      collect (0, [])
    end

  (* ---- Main subsetting entry points ---- *)

  fun subsetByGlyphIds (opts : options) (font : OpenType.font, reqGids : int list) : subset_result =
    wrapBin (fn () =>
      let
        val origN = OpenType.glyphCount font
        val flv = OpenType.flavor font
        val glyfLocaOpt =
          case flv of
            OpenType.TrueType =>
              (case (OpenType.rawTable (font, "head"),
                     OpenType.rawTable (font, "loca"),
                     OpenType.rawTable (font, "glyf")) of
                 (SOME head, SOME loca, SOME glyf) =>
                   SOME (glyf, OtGlyf.parseLoca (head, loca, origN))
               | _ => fail (OpenType.MissingRequiredTable, NONE, "missing head/loca/glyf tables"))
          | _ => NONE

        val retainedVec = computeRetainedGids (font, reqGids, glyfLocaOpt)
        val nRetained = Vector.length retainedVec
        val retainGids = #retainGids opts
        val dropHinting = #dropHinting opts

        (* Build old -> new GID map and inverse array *)
        val oldToNewArr = Array.array (origN, ~1)
        val (newNumGlyphs, oldToNewList) =
          if retainGids then
            let
              val maxGid = Vector.sub (retainedVec, nRetained - 1)
              val pairs =
                List.tabulate (nRetained, fn i =>
                  let val g = Vector.sub (retainedVec, i)
                  in Array.update (oldToNewArr, g, g); (g, g) end)
            in
              (maxGid + 1, pairs)
            end
          else
            let
              val pairs =
                List.tabulate (nRetained, fn i =>
                  let val g = Vector.sub (retainedVec, i)
                  in Array.update (oldToNewArr, g, i); (g, i) end)
            in
              (nRetained, pairs)
            end

        fun mapOldToNew g =
          if g >= 0 andalso g < origN then
            let val ng = Array.sub (oldToNewArr, g)
            in if ng >= 0 then ng else 0 end
          else 0

        (* Build newToOld lookup: SOME oldGid if retained, NONE if empty retained-GID slot *)
        val newToOldArr = Array.array (newNumGlyphs, NONE : int option)
        val () = List.app (fn (og, ng) => Array.update (newToOldArr, ng, SOME og)) oldToNewList

        (* Rebuild hmtx and hhea *)
        val newHmetrics =
          List.tabulate (newNumGlyphs, fn ng =>
            case Array.sub (newToOldArr, ng) of
              SOME og => OpenType.horizontalMetric (font, og)
            | NONE => {advanceWidth = 0, lsb = 0})
        val newHmtx = buildHmtx newHmetrics
        val origHead =
          case OpenType.rawTable (font, "head") of
            SOME h => h
          | NONE => fail (OpenType.MissingRequiredTable, NONE, "missing head table")
        val origHhea =
          case OpenType.rawTable (font, "hhea") of
            SOME h => h
          | NONE => fail (OpenType.MissingRequiredTable, NONE, "missing hhea table")
        val newHhea = patchU16 (origHhea, 34, newNumGlyphs)

        (* Rebuild cmap: retain all original mappings targeting retained GIDs *)
        val origCmapEntries = OpenType.cmapEntries font
        val newCmapEntries =
          List.foldr (fn ((cp, og), acc) =>
            if og > 0 andalso og < origN then
              let val ng = Array.sub (oldToNewArr, og)
              in if ng > 0 then (cp, ng) :: acc else acc end
            else acc) [] origCmapEntries
        val newCmap = OtCmap.encode newCmapEntries

        (* Optional metadata tables preserved cleanly *)
        val optTables =
          let
            val acc0 = []
            val acc1 = case OpenType.rawTable (font, "OS/2") of SOME d => ("OS/2", d) :: acc0 | NONE => acc0
            val acc2 = case OpenType.rawTable (font, "name") of SOME d => ("name", d) :: acc1 | NONE => acc1
          in
            acc2
          end

        val (subFont, subBytes) =
          case (flv, glyfLocaOpt) of
            (OpenType.TrueType, SOME (glyf, locaOffs)) =>
              let
                val remapFnOpt = if retainGids then NONE else SOME mapOldToNew
                val records =
                  List.tabulate (newNumGlyphs, fn ng =>
                    case Array.sub (newToOldArr, ng) of
                      NONE => Word8Vector.fromList []
                    | SOME og =>
                        let
                          val s = Vector.sub (locaOffs, og)
                          val e = Vector.sub (locaOffs, og + 1)
                          val raw = B.slice (glyf, s, e - s)
                        in
                          OtGlyf.stripHintingAndRemap (raw, dropHinting, remapFnOpt)
                        end)
                val {glyf = newGlyf, loca = newLoca, indexToLocFormat} =
                  OtGlyf.buildGlyfAndLoca records
                val newHead = patchU16 (origHead, 50, indexToLocFormat)
                val newMaxp =
                  case OpenType.rawTable (font, "maxp") of
                    SOME m => patchU16 (m, 4, newNumGlyphs)
                  | NONE => fail (OpenType.MissingRequiredTable, NONE, "missing maxp table")
                val origPostOpt = OpenType.rawTable (font, "post")
                val newPost =
                  case origPostOpt of
                    SOME p =>
                      if Word8Vector.length p >= 4 andalso B.u32w (p, 0) = 0wx00020000 then
                        let
                          val gnames =
                            List.tabulate (newNumGlyphs, fn ng =>
                              if ng = 0 then ".notdef"
                              else
                                case Array.sub (newToOldArr, ng) of
                                  SOME og =>
                                    (case OpenType.glyphName (font, og) of
                                       SOME nm => nm
                                     | NONE => "g" ^ Int.toString ng)
                                | NONE => "g" ^ Int.toString ng)
                        in
                          buildPostV2Preserving (origPostOpt, gnames)
                        end
                      else buildPostV3Preserving origPostOpt
                  | NONE => buildPostV3Preserving NONE
                val hintTables =
                  if dropHinting then []
                  else
                    List.foldl (fn (tag, acc) =>
                      case OpenType.rawTable (font, tag) of
                        SOME d => (tag, d) :: acc
                      | NONE => acc) [] ["fpgm", "prep", "cvt ", "gasp"]
                val allTables =
                  [("head", newHead), ("hhea", newHhea), ("hmtx", newHmtx),
                   ("maxp", newMaxp), ("cmap", newCmap), ("post", newPost),
                   ("loca", newLoca), ("glyf", newGlyf)]
                  @ optTables @ hintTables
              in
                packSfntAndParse (B.sfntTrueType, allTables)
              end
          | _ =>
              (* CFF / CFF2 subsetting: decode retained glyphs and emit clean CFF 1.0 *)
              let
                val isCff2 = (flv = OpenType.Cff2)
                val cffBytes =
                  case OpenType.rawTable (font, if isCff2 then "CFF2" else "CFF ") of
                    SOME d => d
                  | NONE => fail (OpenType.MissingRequiredTable, NONE, "missing CFF table")
                val cf = OtCff.parseCff (cffBytes, isCff2)
                val m = OpenType.metrics font
                val psName = case OpenType.postScriptName font of SOME s => s | NONE => "RuneSubset"
                val usedNames : StringSet.set ref = ref (StringSet.singleton ".notdef")
                fun makeUnique (ng, cand) =
                  if ng = 0 then ".notdef"
                  else
                    let
                      val base = if cand = "" orelse cand = ".notdef" then "g" ^ Int.toString ng else cand
                      fun pick s k =
                        if not (StringSet.member (!usedNames, s)) then
                          (usedNames := StringSet.add (!usedNames, s); s)
                        else pick (base ^ "_" ^ Int.toString k) (k + 1)
                    in pick base 1 end
                val glyphsIn =
                  List.tabulate (newNumGlyphs, fn ng =>
                    case Array.sub (newToOldArr, ng) of
                      NONE =>
                        {name = makeUnique (ng, "g" ^ Int.toString ng), advanceWidth = 0, contours = []}
                    | SOME og =>
                        let
                          val nm =
                            makeUnique (ng, case OtCff.glyphName (cf, og) of
                                              SOME s => s
                                            | NONE => "g" ^ Int.toString ng)
                          val aw = #advanceWidth (OpenType.horizontalMetric (font, og))
                          val ctrs = OtCff.decodeGlyph (cf, og)
                        in
                          {name = nm, advanceWidth = aw, contours = ctrs}
                        end)
                val newCff = OtCff.encodeCff {
                  psName = psName,
                  unitsPerEm = #unitsPerEm m,
                  fontBBox = (#xMin m, #yMin m, #xMax m, #yMax m),
                  glyphs = glyphsIn
                }
                val newHead = patchU16 (origHead, 50, 0)
                val newMaxp =
                  let val mb = B.newBuf 6
                  in B.putU32w (mb, 0wx00005000); B.putU16 (mb, newNumGlyphs); B.toVector mb end
                val newPost = buildPostV3Preserving (OpenType.rawTable (font, "post"))
                val allTables =
                  [("CFF ", newCff), ("head", newHead), ("hhea", newHhea),
                   ("hmtx", newHmtx), ("maxp", newMaxp), ("cmap", newCmap),
                   ("post", newPost)]
                  @ optTables
              in
                packSfntAndParse (B.sfntOtto, allTables)
              end
      in
        {
          font = subFont,
          bytes = subBytes,
          oldToNewGid = oldToNewList,
          retainedGids = retainedVec
        }
      end)

  fun subsetByCodepoints (opts : options) (font : OpenType.font, cps : int list) : subset_result =
    let
      val gids =
        List.foldr (fn (cp, acc) =>
          case OpenType.glyphId (font, cp) of
            SOME g => g :: acc
          | NONE => acc) [] cps
    in
      subsetByGlyphIds opts (font, gids)
    end
end
