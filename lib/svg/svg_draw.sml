(* Demand-loaded bidirectional SVG 1.1/2 <-> Draw.scene bridge and pure-SML
   SVG software rasterizer inside lib/svg (docs/plans/lib/plot.md, M11). *)

(* Implements: SVG_DRAW *)
structure SvgDraw :> SVG_DRAW =
struct
  structure G = Geom2d
  structure P = DrawPath

  type import_limits = {maxUseDepth : int, maxNodes : int}

  val defaultImportLimits : import_limits = {
    maxUseDepth = 32,
    maxNodes = 100000
  }

  (* ---- Small AVL string map for deterministic O(log n) ID lookup ---- *)

  datatype 'a smap =
      MEmpty
    | MNode of int * string * 'a * 'a smap * 'a smap

  fun mHeight MEmpty = 0
    | mHeight (MNode (h, _, _, _, _)) = h

  fun mkMNode (k, v, l, r) =
    let val hl = mHeight l; val hr = mHeight r
    in MNode ((if hl > hr then hl else hr) + 1, k, v, l, r) end

  fun mBalance (k, v, l, r) =
    let val hl = mHeight l; val hr = mHeight r
    in
      if hl > hr + 1 then
        (case l of
           MNode (_, lk, lv, ll, lr) =>
             if mHeight ll >= mHeight lr then
               mkMNode (lk, lv, ll, mkMNode (k, v, lr, r))
             else
               (case lr of
                  MNode (_, lrk, lrv, lrl, lrr) =>
                    mkMNode (lrk, lrv, mkMNode (lk, lv, ll, lrl), mkMNode (k, v, lrr, r))
                | MEmpty => mkMNode (k, v, l, r))
         | MEmpty => mkMNode (k, v, l, r))
      else if hr > hl + 1 then
        (case r of
           MNode (_, rk, rv, rl, rr) =>
             if mHeight rr >= mHeight rl then
               mkMNode (rk, rv, mkMNode (k, v, l, rl), rr)
             else
               (case rl of
                  MNode (_, rlk, rlv, rll, rlr) =>
                    mkMNode (rlk, rlv, mkMNode (k, v, l, rll), mkMNode (rk, rv, rlr, rr))
                | MEmpty => mkMNode (k, v, l, r))
         | MEmpty => mkMNode (k, v, l, r))
      else mkMNode (k, v, l, r)
    end

  fun mapInsertFirst (m : 'a smap, k : string, v : 'a) : 'a smap =
    case m of
      MEmpty => MNode (1, k, v, MEmpty, MEmpty)
    | MNode (_, nk, nv, l, r) =>
        (case String.compare (k, nk) of
           LESS => mBalance (nk, nv, mapInsertFirst (l, k, v), r)
         | GREATER => mBalance (nk, nv, l, mapInsertFirst (r, k, v))
         | EQUAL => m)

  fun mapFind (m : 'a smap, k : string) : 'a option =
    case m of
      MEmpty => NONE
    | MNode (_, nk, nv, l, r) =>
        (case String.compare (k, nk) of
           LESS => mapFind (l, k)
         | GREATER => mapFind (r, k)
         | EQUAL => SOME nv)

  (* ---- Numeric, ASCII, and URI utilities ---- *)

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun isFinitePt ({x, y} : G.point) : bool =
    Real.isFinite x andalso Real.isFinite y

  fun isFiniteSeg (s : G.segment) : bool =
    case s of
      G.SegLine (p0, p1) => isFinitePt p0 andalso isFinitePt p1
    | G.SegQuad (p0, p1, p2) => isFinitePt p0 andalso isFinitePt p1 andalso isFinitePt p2
    | G.SegCubic (p0, p1, p2, p3) =>
        isFinitePt p0 andalso isFinitePt p1 andalso isFinitePt p2 andalso isFinitePt p3
    | G.SegArc a =>
        isFinitePt (#from a) andalso isFinitePt (#to a)
        andalso Real.isFinite (#rx a) andalso Real.isFinite (#ry a)
        andalso Real.isFinite (#xAxisRotationDeg a)

  fun isFiniteMat ({a, b, c, d, e, f} : G.matrix) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c
    andalso Real.isFinite d andalso Real.isFinite e andalso Real.isFinite f

  fun isIdentityMat ({a, b, c, d, e, f} : G.matrix) : bool =
    Real.abs (a - 1.0) <= 1.0e~12 andalso Real.abs b <= 1.0e~12
    andalso Real.abs c <= 1.0e~12 andalso Real.abs (d - 1.0) <= 1.0e~12
    andalso Real.abs e <= 1.0e~12 andalso Real.abs f <= 1.0e~12

  fun asciiLowerChar (c : char) : char =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun asciiLower (s : string) : string =
    CharVector.tabulate (String.size s, fn i => asciiLowerChar (String.sub (s, i)))

  fun isWsp (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso isWsp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isWsp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun extractLocalId (raw : string) : string option =
    let
      val t = trimAscii raw
      val u =
        if String.size t >= 5 andalso asciiLower (String.substring (t, 0, 4)) = "url("
           andalso String.sub (t, String.size t - 1) = #")" then
          let
            val inner = trimAscii (String.substring (t, 4, String.size t - 5))
            val n = String.size inner
          in
            if n >= 2 andalso ((String.sub (inner, 0) = #"\"" andalso String.sub (inner, n - 1) = #"\"")
                               orelse (String.sub (inner, 0) = #"'" andalso String.sub (inner, n - 1) = #"'")) then
              trimAscii (String.substring (inner, 1, n - 2))
            else inner
          end
        else t
    in
      if String.size u > 1 andalso String.sub (u, 0) = #"#" then
        SOME (String.extract (u, 1, NONE))
      else NONE
    end

  fun hashIdToTagInt (s : string) : int =
    let
      val n = String.size s
      fun lp (i, h : Word.word) =
        if i >= n then
          let val v = Word.toInt (Word.andb (h, 0wx3FFFFFFF))
          in if v = 0 then 1 else v end
        else
          let
            val b = Word.fromInt (Char.ord (String.sub (s, i)))
            val h1 = Word.xorb (h, b)
            val h2 = Word.andb (Word.* (h1, 0w16777619), 0wx7FFFFFFF)
          in
            lp (i + 1, h2)
          end
    in
      lp (0, 0w2166136261)
    end

  fun parseSignedAsciiInt (s : string) : int option =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            if String.sub (t, 0) = #"-" then (true, 1)
            else if String.sub (t, 0) = #"+" then (false, 1)
            else (false, 0)
          fun lp (i, acc) =
            if i >= n then SOME (if neg then ~acc else acc)
            else
              let val c = String.sub (t, i)
              in
                if c >= #"0" andalso c <= #"9" then
                  lp (i + 1, acc * 10 + (Char.ord c - Char.ord #"0"))
                else NONE
              end
        in
          if start >= n then NONE else (lp (start, 0) handle Overflow => NONE)
        end
    end

  (* ---- Pure-SML Base64 & Minimal PNG Data-URI Codec (using lib/compress) ---- *)

  val b64Alphabet : string =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

  fun b64Encode (data : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length data
      val outLen = ((n + 2) div 3) * 4
      val arr = CharArray.array (outLen, #"=")
      fun encChar k = String.sub (b64Alphabet, k)
      fun lp (i, j) =
        if i >= n then ()
        else
          let
            val b0 = Word8.toInt (Word8Vector.sub (data, i))
            val has1 = i + 1 < n
            val has2 = i + 2 < n
            val b1 = if has1 then Word8.toInt (Word8Vector.sub (data, i + 1)) else 0
            val b2 = if has2 then Word8.toInt (Word8Vector.sub (data, i + 2)) else 0
            val triple = b0 * 65536 + b1 * 256 + b2
          in
            CharArray.update (arr, j, encChar ((triple div 262144) mod 64));
            CharArray.update (arr, j + 1, encChar ((triple div 4096) mod 64));
            if has1 then CharArray.update (arr, j + 2, encChar ((triple div 64) mod 64)) else ();
            if has2 then CharArray.update (arr, j + 3, encChar (triple mod 64)) else ();
            lp (i + 3, j + 4)
          end
      val () = lp (0, 0)
    in
      CharArray.vector arr
    end

  fun b64Val (c : char) : int =
    if c >= #"A" andalso c <= #"Z" then Char.ord c - Char.ord #"A"
    else if c >= #"a" andalso c <= #"z" then Char.ord c - Char.ord #"a" + 26
    else if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0" + 52
    else if c = #"+" orelse c = #"-" then 62
    else if c = #"/" orelse c = #"_" then 63
    else ~1

  fun b64Decode (s : string) : Word8Vector.vector option =
    let
      val n = String.size s
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else
          let val c = String.sub (s, i)
          in
            if isWsp c then collect (i + 1, acc)
            else collect (i + 1, c :: acc)
          end
      val chars = collect (0, [])
      val m = List.length chars
      val cv = Vector.fromList chars
      fun go (i, outRev) =
        if i >= m then SOME (Word8Vector.fromList (List.rev outRev))
        else if i + 1 >= m then NONE
        else
          let
            val c0 = Vector.sub (cv, i)
            val c1 = Vector.sub (cv, i + 1)
            val c2 = if i + 2 < m then Vector.sub (cv, i + 2) else #"="
            val c3 = if i + 3 < m then Vector.sub (cv, i + 3) else #"="
            val v0 = b64Val c0
            val v1 = b64Val c1
          in
            if v0 < 0 orelse v1 < 0 then NONE
            else
              let
                val b0 = Word8.fromInt ((v0 * 4) + (v1 div 16))
              in
                if c2 = #"=" then
                  SOME (Word8Vector.fromList (List.rev (b0 :: outRev)))
                else
                  let val v2 = b64Val c2
                  in
                    if v2 < 0 then NONE
                    else
                      let val b1 = Word8.fromInt (((v1 mod 16) * 16) + (v2 div 4))
                      in
                        if c3 = #"=" then
                          SOME (Word8Vector.fromList (List.rev (b1 :: b0 :: outRev)))
                        else
                          let val v3 = b64Val c3
                          in
                            if v3 < 0 then NONE
                            else
                              let val b2 = Word8.fromInt (((v2 mod 4) * 64) + v3)
                              in go (i + 4, b2 :: b1 :: b0 :: outRev) end
                          end
                      end
                  end
              end
          end
    in
      if m = 0 then SOME (Word8Vector.fromList [])
      else go (0, [])
    end

  fun u32BeBytes (w : Word32.word) : Word8Vector.vector =
    Word8Vector.fromList [
      Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))),
      Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))),
      Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))),
      Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))
    ]

  fun readU32Be (v : Word8Vector.vector, off : int) : int =
    Word8.toInt (Word8Vector.sub (v, off)) * 16777216
    + Word8.toInt (Word8Vector.sub (v, off + 1)) * 65536
    + Word8.toInt (Word8Vector.sub (v, off + 2)) * 256
    + Word8.toInt (Word8Vector.sub (v, off + 3))

  fun pngChunk (chunkType : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val typeBytes = Byte.stringToBytes chunkType
      val crc = Crc32.finish (Crc32.update (Crc32.update (Crc32.init, typeBytes), payload))
    in
      Word8Vector.concat [
        u32BeBytes (Word32.fromInt (Word8Vector.length payload)),
        typeBytes,
        payload,
        u32BeBytes crc
      ]
    end

  fun encodeImageToPng (img : Image.t) : Word8Vector.vector =
    let
      val w = Image.width img
      val h = Image.height img
      val aMode = Image.alphaMode img
      val isOpaque = (aMode = Image.Opaque)
      val colors = if isOpaque then 3 else 4
      val raw = Word8Array.array (w * h * colors, 0w0)
      fun fillRow y =
        if y >= h then ()
        else
          let
            fun fillCol x =
              if x >= w then ()
              else
                let
                  val (rb, gb, bb, ab) = Image.getRgba8 (img, x, y)
                  val (r', g', b', a') =
                    case aMode of
                      Image.Premultiplied =>
                        let val ai = Word8.toInt ab
                        in
                          if ai = 0 then (0w0, 0w0, 0w0, 0w0)
                          else if ai = 255 then (rb, gb, bb, ab)
                          else
                            let
                              fun unp v =
                                Word8.fromInt (Int.min (255, (Word8.toInt v * 255 + ai div 2) div ai))
                            in (unp rb, unp gb, unp bb, ab) end
                        end
                    | Image.Opaque => (rb, gb, bb, 0w255)
                    | Image.Unassociated => (rb, gb, bb, ab)
                  val off = (y * w + x) * colors
                in
                  Word8Array.update (raw, off, r');
                  Word8Array.update (raw, off + 1, g');
                  Word8Array.update (raw, off + 2, b');
                  if not isOpaque then Word8Array.update (raw, off + 3, a') else ();
                  fillCol (x + 1)
                end
          in
            fillCol 0;
            fillRow (y + 1)
          end
      val () = fillRow 0
      val packed = Word8Array.vector raw
      val filtered =
        Predictor.apply {
          kind = Predictor.PngOptimum,
          columns = w,
          colors = colors,
          bitsPerComponent = 8
        } packed
      val idatPayload = Zlib.compress Deflate.Default filtered
      val colorType = if isOpaque then 0w2 else 0w6
      val ihdrPayload = Word8Vector.concat [
        u32BeBytes (Word32.fromInt w),
        u32BeBytes (Word32.fromInt h),
        Word8Vector.fromList [0w8, colorType, 0w0, 0w0, 0w0]
      ]
      val pngSig = Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]
    in
      Word8Vector.concat [
        pngSig,
        pngChunk ("IHDR", ihdrPayload),
        pngChunk ("IDAT", idatPayload),
        pngChunk ("IEND", Word8Vector.fromList [])
      ]
    end

  fun decodePngToImage (bytes : Word8Vector.vector) : Image.t option =
    let
      val n = Word8Vector.length bytes
      val pngSig = Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]
      fun sigOk i =
        if i >= 8 then true
        else Word8Vector.sub (bytes, i) = Word8Vector.sub (pngSig, i) andalso sigOk (i + 1)
    in
      if n < 33 orelse not (sigOk 0) then NONE
      else
        let
          fun parseChunks (pos, ihdrOpt, plteOpt, trnsOpt, idatsRev) =
            if pos + 12 > n then (ihdrOpt, plteOpt, trnsOpt, List.rev idatsRev)
            else
              let
                val clen = readU32Be (bytes, pos)
              in
                if clen < 0 orelse pos + 12 + clen > n then
                  (ihdrOpt, plteOpt, trnsOpt, List.rev idatsRev)
                else
                  let
                    val ctype = Byte.unpackStringVec (Word8VectorSlice.slice (bytes, pos + 4, SOME 4))
                    val cdata = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, pos + 8, SOME clen))
                    val nextPos = pos + 12 + clen
                  in
                    if ctype = "IHDR" andalso clen = 13 then
                      parseChunks (nextPos, SOME cdata, plteOpt, trnsOpt, idatsRev)
                    else if ctype = "PLTE" then
                      parseChunks (nextPos, ihdrOpt, SOME cdata, trnsOpt, idatsRev)
                    else if ctype = "tRNS" then
                      parseChunks (nextPos, ihdrOpt, plteOpt, SOME cdata, idatsRev)
                    else if ctype = "IDAT" then
                      parseChunks (nextPos, ihdrOpt, plteOpt, trnsOpt, cdata :: idatsRev)
                    else if ctype = "IEND" then
                      (ihdrOpt, plteOpt, trnsOpt, List.rev idatsRev)
                    else
                      parseChunks (nextPos, ihdrOpt, plteOpt, trnsOpt, idatsRev)
                  end
              end
          val (ihdrOpt, plteOpt, trnsOpt, idats) = parseChunks (8, NONE, NONE, NONE, [])
        in
          case ihdrOpt of
            NONE => NONE
          | SOME ihdr =>
              let
                val w = readU32Be (ihdr, 0)
                val h = readU32Be (ihdr, 4)
                val bitDepth = Word8.toInt (Word8Vector.sub (ihdr, 8))
                val colorType = Word8.toInt (Word8Vector.sub (ihdr, 9))
                val comp = Word8.toInt (Word8Vector.sub (ihdr, 10))
                val filt = Word8.toInt (Word8Vector.sub (ihdr, 11))
                val interlace = Word8.toInt (Word8Vector.sub (ihdr, 12))
                val colorsOpt =
                  case colorType of
                    0 => SOME 1
                  | 2 => SOME 3
                  | 3 => SOME 1
                  | 4 => SOME 2
                  | 6 => SOME 4
                  | _ => NONE
              in
                if w <= 0 orelse h <= 0 orelse w > 16384 orelse h > 16384
                   orelse w > Int.quot (64 * 1024 * 1024, h)
                   orelse bitDepth <> 8 orelse comp <> 0 orelse filt <> 0 orelse interlace <> 0
                   orelse List.null idats then NONE
                else
                  case colorsOpt of
                    NONE => NONE
                  | SOME colors =>
                      let
                        val expectedBytes = h * (1 + w * colors)
                        val inflated = Zlib.decompressWithLimit (SOME expectedBytes) (Word8Vector.concat idats)
                        val raw =
                          Predictor.unapply {
                            kind = Predictor.PngNone,
                            columns = w,
                            colors = colors,
                            bitsPerComponent = 8
                          } inflated
                      in
                        case colorType of
                          0 => SOME (Image.fromBytes {
                                 width = w, height = h, layout = Image.Gray8,
                                 colorSpace = Image.SGray, alpha = Image.Opaque, bytes = raw
                               })
                        | 2 => SOME (Image.fromBytes {
                                 width = w, height = h, layout = Image.Rgb8,
                                 colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = raw
                               })
                        | 4 => SOME (Image.fromBytes {
                                 width = w, height = h, layout = Image.GrayAlpha8,
                                 colorSpace = Image.SGray, alpha = Image.Unassociated, bytes = raw
                               })
                        | 6 => SOME (Image.fromBytes {
                                 width = w, height = h, layout = Image.Rgba8,
                                 colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = raw
                               })
                        | 3 =>
                            (case plteOpt of
                               NONE => NONE
                             | SOME plte =>
                                 let
                                   val nEnt = Word8Vector.length plte div 3
                                   val out = Word8Array.array (w * h * 4, 0w255)
                                   fun expand i =
                                     if i >= w * h then ()
                                     else
                                       let
                                         val idx = Word8.toInt (Word8Vector.sub (raw, i))
                                         val ci = if idx < nEnt then idx else 0
                                         val r = if nEnt > 0 then Word8Vector.sub (plte, ci * 3) else 0w0
                                         val g = if nEnt > 0 then Word8Vector.sub (plte, ci * 3 + 1) else 0w0
                                         val b = if nEnt > 0 then Word8Vector.sub (plte, ci * 3 + 2) else 0w0
                                         val a =
                                           case trnsOpt of
                                             SOME tr =>
                                               if ci < Word8Vector.length tr then Word8Vector.sub (tr, ci)
                                               else 0w255
                                           | NONE => 0w255
                                       in
                                         Word8Array.update (out, i * 4, r);
                                         Word8Array.update (out, i * 4 + 1, g);
                                         Word8Array.update (out, i * 4 + 2, b);
                                         Word8Array.update (out, i * 4 + 3, a);
                                         expand (i + 1)
                                       end
                                   val () = expand 0
                                 in
                                   SOME (Image.fromBytes {
                                     width = w, height = h, layout = Image.Rgba8,
                                     colorSpace = Image.SRgb, alpha = Image.Unassociated,
                                     bytes = Word8Array.vector out
                                   })
                                 end)
                        | _ => NONE
                      end
                      handle _ => NONE
              end
        end
    end

  fun decodeDataUriImage (href : string) : Image.t option =
    let
      val t = trimAscii href
    in
      if String.size t < 5 orelse asciiLower (String.substring (t, 0, 5)) <> "data:" then NONE
      else
        let
          val rest = String.extract (t, 5, NONE)
          val n = String.size rest
          fun findComma i =
            if i >= n then NONE
            else if String.sub (rest, i) = #"," then SOME i
            else findComma (i + 1)
        in
          case findComma 0 of
            NONE => NONE
          | SOME cIdx =>
              let
                val meta = asciiLower (String.substring (rest, 0, cIdx))
                val payload = String.extract (rest, cIdx + 1, NONE)
              in
                if String.isSubstring "image/png" meta andalso String.isSubstring ";base64" meta then
                  (case b64Decode payload of
                     SOME pngBytes => decodePngToImage pngBytes
                   | NONE => NONE)
                else NONE
              end
        end
    end

  (* ---- SVG Import: DOM -> Draw.scene ---- *)

  fun hasStyleSheetNodes (nodes : Svg.node list) : bool =
    List.exists (fn n =>
      case n of
        Svg.StyleSheet _ => true
      | Svg.SvgEl r => hasStyleSheetNodes (#children r)
      | Svg.Group r => hasStyleSheetNodes (#children r)
      | Svg.Defs r => hasStyleSheetNodes (#children r)
      | Svg.Symbol r => hasStyleSheetNodes (#children r)
      | Svg.Switch r => hasStyleSheetNodes (#children r)
      | Svg.Anchor r => hasStyleSheetNodes (#children r)
      | Svg.Pattern r => hasStyleSheetNodes (#children r)
      | Svg.ClipPath r => hasStyleSheetNodes (#children r)
      | Svg.Mask r => hasStyleSheetNodes (#children r)
      | Svg.Marker r => hasStyleSheetNodes (#children r)
      | _ => false) nodes

  fun nodeIdOpt (n : Svg.node) : string option =
    case n of
      Svg.SvgEl r => #id (#common r)
    | Svg.Group r => #id (#common r)
    | Svg.Defs r => #id (#common r)
    | Svg.Symbol r => #id (#common r)
    | Svg.Use r => #id (#common r)
    | Svg.Switch r => #id (#common r)
    | Svg.Anchor r => #id (#common r)
    | Svg.Shape r => #id (#common r)
    | Svg.Text r => #id (#common r)
    | Svg.Image r => #id (#common r)
    | Svg.ForeignObject r => #id (#common r)
    | Svg.LinearGradient r => #id (#common r)
    | Svg.RadialGradient r => #id (#common r)
    | Svg.Pattern r => #id (#common r)
    | Svg.ClipPath r => #id (#common r)
    | Svg.Mask r => #id (#common r)
    | Svg.Marker r => #id (#common r)
    | Svg.Filter r => #id (#common r)
    | Svg.StyleSheet r => #id (#common r)
    | Svg.Title r => #id (#common r)
    | Svg.Desc r => #id (#common r)
    | Svg.Metadata r => #id (#common r)
    | Svg.View r => #id (#common r)
    | _ => NONE

  fun indexIds (nodes : Svg.node list, acc0 : Svg.node smap) : Svg.node smap =
    List.foldl (fn (n, acc) =>
      let
        val acc1 =
          case nodeIdOpt n of
            SOME idStr => if String.size idStr > 0 then mapInsertFirst (acc, idStr, n) else acc
          | NONE => acc
      in
        case n of
          Svg.SvgEl r => indexIds (#children r, acc1)
        | Svg.Group r => indexIds (#children r, acc1)
        | Svg.Defs r => indexIds (#children r, acc1)
        | Svg.Symbol r => indexIds (#children r, acc1)
        | Svg.Switch r => indexIds (#children r, acc1)
        | Svg.Anchor r => indexIds (#children r, acc1)
        | Svg.Pattern r => indexIds (#children r, acc1)
        | Svg.ClipPath r => indexIds (#children r, acc1)
        | Svg.Mask r => indexIds (#children r, acc1)
        | Svg.Marker r => indexIds (#children r, acc1)
        | _ => acc1
      end) acc0 nodes

  type inh_style = {
    fill : SvgStyle.paint,
    fillRule : Draw.fill_rule,
    fillOpacity : real,
    stroke : SvgStyle.paint,
    strokeWidth : CssValue.length,
    strokeOpacity : real,
    strokeLinecap : P.line_cap,
    strokeLinejoin : SvgStyle.linejoin,
    strokeMiterlimit : real,
    strokeDasharray : CssValue.length list,
    strokeDashoffset : CssValue.length,
    color : Color.t,
    visibility : SvgStyle.visibility,
    colorInterp : SvgStyle.color_interp,
    fontFamilies : string list,
    fontSizePx : real,
    fontWeight : int,
    fontSlant : FontBook.slant,
    textAnchor : SvgStyle.text_anchor,
    dominantBaseline : SvgStyle.dominant_baseline,
    paintOrder : SvgStyle.paint_step list,
    clipRule : Draw.fill_rule,
    contextFill : SvgStyle.paint option,
    contextStroke : SvgStyle.paint option
  }

  val initialStyle : inh_style = {
    fill = SvgStyle.PaintColor Color.black,
    fillRule = Draw.NonZero,
    fillOpacity = 1.0,
    stroke = SvgStyle.PaintNone,
    strokeWidth = CssValue.DimLen (1.0, CssValue.Px),
    strokeOpacity = 1.0,
    strokeLinecap = P.CapButt,
    strokeLinejoin = SvgStyle.Miter,
    strokeMiterlimit = 4.0,
    strokeDasharray = [],
    strokeDashoffset = CssValue.ZeroLen,
    color = Color.black,
    visibility = SvgStyle.Visible,
    colorInterp = SvgStyle.InterpAuto,
    fontFamilies = ["sans-serif"],
    fontSizePx = 16.0,
    fontWeight = 400,
    fontSlant = FontBook.Upright,
    textAnchor = SvgStyle.AnchorStart,
    dominantBaseline = SvgStyle.BaselineAuto,
    paintOrder = [SvgStyle.StepFill, SvgStyle.StepStroke, SvgStyle.StepMarkers],
    clipRule = Draw.NonZero,
    contextFill = NONE,
    contextStroke = NONE
  }

  fun parseFontFamilies (raw : string) : string list =
    let
      val parts = String.fields (fn c => c = #",") raw
      fun clean s =
        let
          val t = trimAscii s
          val n = String.size t
        in
          if n >= 2 andalso ((String.sub (t, 0) = #"\"" andalso String.sub (t, n - 1) = #"\"")
                             orelse (String.sub (t, 0) = #"'" andalso String.sub (t, n - 1) = #"'")) then
            trimAscii (String.substring (t, 1, n - 2))
          else t
        end
    in
      List.filter (fn s => String.size s > 0) (List.map clean parts)
    end

  fun parseFontWeight (raw : string, parentW : int) : int =
    let val t = asciiLower (trimAscii raw)
    in
      if t = "normal" then 400
      else if t = "bold" then 700
      else if t = "bolder" then Int.min (900, parentW + 100)
      else if t = "lighter" then Int.max (100, parentW - 100)
      else
        case parseSignedAsciiInt t of
          SOME w => Int.max (100, Int.min (900, w))
        | NONE => parentW
    end

  fun parseFontSlant (raw : string) : FontBook.slant =
    let val t = asciiLower (trimAscii raw)
    in
      if t = "italic" then FontBook.Italic
      else if t = "oblique" then FontBook.Oblique
      else FontBook.Upright
    end

  fun mapFillRule SvgStyle.NonZero = Draw.NonZero
    | mapFillRule SvgStyle.EvenOdd = Draw.EvenOdd

  fun mapLinecap SvgStyle.Butt = P.CapButt
    | mapLinecap SvgStyle.RoundCap = P.CapRound
    | mapLinecap SvgStyle.SquareCap = P.CapSquare

  fun mapLinejoin (lj : SvgStyle.linejoin, miterLim : real) : P.line_join =
    case lj of
      SvgStyle.Miter => P.JoinMiter (Real.max (1.0, miterLim))
    | SvgStyle.MiterClip => P.JoinMiter (Real.max (1.0, miterLim))
    | SvgStyle.ArcsJoin => P.JoinMiter (Real.max (1.0, miterLim))
    | SvgStyle.RoundJoin => P.JoinRound
    | SvgStyle.Bevel => P.JoinBevel

  fun mapBlendMode (raw : string option) : Draw.blend_mode =
    case raw of
      NONE => Draw.SrcOver
    | SOME s =>
        (case asciiLower (trimAscii s) of
           "multiply" => Draw.Multiply
         | "screen" => Draw.Screen
         | "overlay" => Draw.Overlay
         | "darken" => Draw.Darken
         | "lighten" => Draw.Lighten
         | _ => Draw.SrcOver)

  fun effectiveProps (common : Svg.common) : SvgStyle.props =
    if List.null (#inlineStyle common) then #style common
    else SvgStyle.merge (#style common, SvgStyle.fromDeclarations (#inlineStyle common))

  fun makeResolveEnv (vpW : real, vpH : real, fontSizePx : real, rootFontSizePx : real, pctBase : real)
      : CssValue.resolve_env = {
    dpi = 96.0,
    fontSizePx = fontSizePx,
    rootFontSizePx = rootFontSizePx,
    viewportWidthPx = vpW,
    viewportHeightPx = vpH,
    percentBasePx = pctBase
  }

  fun resolveLen (vpW : real, vpH : real, fontSz : real, rootFontSz : real, pctBase : real,
                  defaultVal : real, lenOpt : CssValue.length option) : real =
    case lenOpt of
      NONE => defaultVal
    | SOME l =>
        (case CssValue.resolveLengthPx (makeResolveEnv (vpW, vpH, fontSz, rootFontSz, pctBase)) l of
           SOME v => if Real.isFinite v then v else defaultVal
         | NONE => defaultVal)

  fun diagBase (vpW : real, vpH : real) : real =
    Math.sqrt ((vpW * vpW + vpH * vpH) * 0.5)

  fun inheritStyle (parent : inh_style, props : SvgStyle.props, vpW : real, vpH : real, rootFontSz : real)
      : inh_style =
    let
      val nextFontSize =
        case #fontSize props of
          NONE => #fontSizePx parent
        | SOME l =>
            let val v = resolveLen (vpW, vpH, #fontSizePx parent, rootFontSz, #fontSizePx parent, #fontSizePx parent, SOME l)
            in if v > 0.0 then v else #fontSizePx parent end
      val nextColor = getOpt (#color props, #color parent)
      val nextMiter =
        case #strokeMiterlimit props of
          SOME m => if Real.isFinite m andalso m >= 1.0 then m else #strokeMiterlimit parent
        | NONE => #strokeMiterlimit parent
    in
      {
        fill = getOpt (#fill props, #fill parent),
        fillRule = case #fillRule props of SOME r => mapFillRule r | NONE => #fillRule parent,
        fillOpacity = case #fillOpacity props of SOME a => clamp01 a | NONE => #fillOpacity parent,
        stroke = getOpt (#stroke props, #stroke parent),
        strokeWidth = getOpt (#strokeWidth props, #strokeWidth parent),
        strokeOpacity = case #strokeOpacity props of SOME a => clamp01 a | NONE => #strokeOpacity parent,
        strokeLinecap = case #strokeLinecap props of SOME lc => mapLinecap lc | NONE => #strokeLinecap parent,
        strokeLinejoin = getOpt (#strokeLinejoin props, #strokeLinejoin parent),
        strokeMiterlimit = nextMiter,
        strokeDasharray = getOpt (#strokeDasharray props, #strokeDasharray parent),
        strokeDashoffset = getOpt (#strokeDashoffset props, #strokeDashoffset parent),
        color = nextColor,
        visibility = getOpt (#visibility props, #visibility parent),
        colorInterp = getOpt (#colorInterpolation props, #colorInterp parent),
        fontFamilies =
          (case #fontFamily props of
             SOME fam =>
               let val fs = parseFontFamilies fam
               in if List.null fs then #fontFamilies parent else fs end
           | NONE => #fontFamilies parent),
        fontSizePx = nextFontSize,
        fontWeight =
          (case #fontWeight props of
             SOME w => parseFontWeight (w, #fontWeight parent)
           | NONE => #fontWeight parent),
        fontSlant =
          (case #fontStyle props of
             SOME st => parseFontSlant st
           | NONE => #fontSlant parent),
        textAnchor = getOpt (#textAnchor props, #textAnchor parent),
        dominantBaseline = getOpt (#dominantBaseline props, #dominantBaseline parent),
        paintOrder = getOpt (#paintOrder props, #paintOrder parent),
        clipRule = case #clipRule props of SOME r => mapFillRule r | NONE => #clipRule parent,
        contextFill = #contextFill parent,
        contextStroke = #contextStroke parent
      }
    end

  fun findDeclText (decls : CssSyntax.declaration list, nameLower : string) : string option =
    let
      fun go ([], found) = found
        | go ((d : CssSyntax.declaration) :: rest, found) =
            if asciiLower (#name d) = nameLower then
              go (rest, SOME (trimAscii (CssSyntax.formatValues (#value d))))
            else go (rest, found)
    in
      go (decls, NONE)
    end

  fun parseStopAlpha (s : string) : real option =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n > 0 andalso String.sub (t, n - 1) = #"%" then
        Option.map (fn v => clamp01 (v / 100.0)) (SvgNum.parse (String.substring (t, 0, n - 1)))
      else
        Option.map clamp01 (SvgNum.parse t)
    end

  fun resolveGradientStops (stops : Svg.gradient_stop list, curColor : Color.t, paintAlpha : real)
      : Draw.gradient_stop list =
    let
      fun one (st : Svg.gradient_stop, (prevOff, acc)) =
        let
          val rawOff = clamp01 (#offset st)
          val off = if rawOff < prevOff then prevOff else rawOff
          val decls = #inlineStyle (#common st) @ #customDecls (#style (#common st))
          val baseCol =
            case #color st of
              SOME c => c
            | NONE =>
                (case findDeclText (decls, "stop-color") of
                   SOME s =>
                     if asciiLower s = "currentcolor" then curColor
                     else (case Color.parse s of SOME c => c | NONE => Color.black)
                 | NONE => Color.black)
          val stopOp =
            case #opacity st of
              SOME a => clamp01 a
            | NONE =>
                (case findDeclText (decls, "stop-opacity") of
                   SOME s => (case parseStopAlpha s of SOME a => a | NONE => 1.0)
                 | NONE => 1.0)
          val finalA = clamp01 (Color.alpha baseCol * stopOp * paintAlpha)
          val finalCol = Color.withAlpha finalA baseCol
        in
          (off, {offset = off, color = finalCol} :: acc)
        end
      val (_, revStops) = List.foldl one (0.0, []) stops
    in
      List.rev revStops
    end

  fun resolveObbCoord (defaultFrac : real, lenOpt : CssValue.length option) : real =
    case lenOpt of
      NONE => defaultFrac
    | SOME CssValue.ZeroLen => 0.0
    | SOME (CssValue.DimLen (v, CssValue.Percent)) =>
        if Real.isFinite v then v / 100.0 else defaultFrac
    | SOME (CssValue.DimLen (v, CssValue.Px)) =>
        if Real.isFinite v then v else defaultFrac
    | SOME l =>
        (case CssValue.resolveLengthPx (makeResolveEnv (1.0, 1.0, 16.0, 16.0, 1.0)) l of
           SOME v => if Real.isFinite v then v else defaultFrac
         | NONE => defaultFrac)

  fun affineTransformLinearGradient (m : G.matrix, p0 : G.point, p1 : G.point) : (G.point * G.point) option =
    let
      val dx = #x p1 - #x p0
      val dy = #y p1 - #y p0
      val lenSq = dx * dx + dy * dy
    in
      if not (Real.isFinite lenSq) orelse lenSq <= 1.0e~18 orelse not (isFiniteMat m) then NONE
      else
        let
          val det = #a m * #d m - #b m * #c m
        in
          if Real.abs det <= 1.0e~15 then NONE
          else
            let
              (* g_local = (p1 - p0) / |p1 - p0|^2, g_user = A^{-T} * g_local *)
              val glx = dx / lenSq
              val gly = dy / lenSq
              val gux = (#d m * glx - #b m * gly) / det
              val guy = (~(#c m) * glx + #a m * gly) / det
              val gLenSq = gux * gux + guy * guy
            in
              if not (Real.isFinite gLenSq) orelse gLenSq <= 1.0e~18 then NONE
              else
                let
                  val p0' = G.applyPoint (m, p0)
                  val p1' = G.pt (#x p0' + gux / gLenSq, #y p0' + guy / gLenSq)
                in
                  if isFinitePt p0' andalso isFinitePt p1' then SOME (p0', p1') else NONE
                end
            end
        end
    end

  fun isUniformSimilarity (m : G.matrix) : real option =
    let
      val s1Sq = #a m * #a m + #b m * #b m
      val s2Sq = #c m * #c m + #d m * #d m
      val dot = #a m * #c m + #b m * #d m
    in
      if s1Sq > 1.0e~15
         andalso Real.abs (s1Sq - s2Sq) <= 1.0e~6 * s1Sq
         andalso Real.abs dot <= 1.0e~6 * s1Sq
      then SOME (Math.sqrt s1Sq)
      else NONE
    end

  fun expandSpreadLinear (spread : Svg.spread_method, p0 : G.point, p1 : G.point,
                          stops : Draw.gradient_stop list)
      : G.point * G.point * Draw.gradient_stop list =
    case spread of
      Svg.Pad => (p0, p1, stops)
    | _ =>
        if List.length stops < 2 then (p0, p1, stops)
        else
          let
            val kNeg = 4
            val kPos = 5
            val totalPeriods = Real.fromInt (kNeg + kPos)
            val dx = #x p1 - #x p0
            val dy = #y p1 - #y p0
            val q0 = G.pt (#x p0 - Real.fromInt kNeg * dx, #y p0 - Real.fromInt kNeg * dy)
            val q1 = G.pt (#x p0 + Real.fromInt kPos * dx, #y p0 + Real.fromInt kPos * dy)
            fun buildPeriod (idx, acc) =
              if idx >= kNeg + kPos then List.rev acc
              else
                let
                  val periodIdx = idx - kNeg
                  val rev = (spread = Svg.Reflect) andalso (Int.abs periodIdx mod 2 = 1)
                  val pStops =
                    if rev then
                      List.rev (List.map (fn {offset, color} =>
                        {offset = (Real.fromInt idx + (1.0 - offset)) / totalPeriods,
                         color = color}) stops)
                    else
                      List.map (fn {offset, color} =>
                        {offset = (Real.fromInt idx + offset) / totalPeriods,
                         color = color}) stops
                in
                  buildPeriod (idx + 1, List.revAppend (pStops, acc))
                end
          in
            (q0, q1, buildPeriod (0, []))
          end

  fun shapeToContours (sh : Svg.shape, vpW : real, vpH : real, fontSz : real, rootFontSz : real)
      : G.segment list list =
    let
      fun rxOpt (def, l) = resolveLen (vpW, vpH, fontSz, rootFontSz, vpW, def, l)
      fun ryOpt (def, l) = resolveLen (vpW, vpH, fontSz, rootFontSz, vpH, def, l)
      fun rdOpt (def, l) = resolveLen (vpW, vpH, fontSz, rootFontSz, diagBase (vpW, vpH), def, l)
    in
      case sh of
        Svg.Rect {x, y, width, height, rx, ry} =>
          let
            val xv = rxOpt (0.0, x)
            val yv = ryOpt (0.0, y)
            val wv = rxOpt (0.0, SOME width)
            val hv = ryOpt (0.0, SOME height)
          in
            if wv <= 0.0 orelse hv <= 0.0 then []
            else
              let
                val (rxv, ryv) =
                  case (rx, ry) of
                    (NONE, NONE) => (0.0, 0.0)
                  | (SOME a, NONE) =>
                      let val v = rxOpt (0.0, SOME a) in (v, v) end
                  | (NONE, SOME b) =>
                      let val v = ryOpt (0.0, SOME b) in (v, v) end
                  | (SOME a, SOME b) => (rxOpt (0.0, SOME a), ryOpt (0.0, SOME b))
                val rxC = Real.min (wv * 0.5, Real.max (0.0, rxv))
                val ryC = Real.min (hv * 0.5, Real.max (0.0, ryv))
                val box = {minX = xv, minY = yv, maxX = xv + wv, maxY = yv + hv}
              in
                if rxC > 1.0e~9 andalso ryC > 1.0e~9 then
                  P.roundedRect (box, rxC, ryC)
                else
                  P.rect box
              end
          end
      | Svg.Circle {cx, cy, r} =>
          let
            val cxv = rxOpt (0.0, cx)
            val cyv = ryOpt (0.0, cy)
            val rv = rdOpt (0.0, SOME r)
          in
            if rv <= 0.0 then [] else P.circle (G.pt (cxv, cyv), rv)
          end
      | Svg.Ellipse {cx, cy, rx, ry} =>
          let
            val cxv = rxOpt (0.0, cx)
            val cyv = ryOpt (0.0, cy)
            val rxv = rxOpt (0.0, SOME rx)
            val ryv = ryOpt (0.0, SOME ry)
          in
            if rxv <= 0.0 orelse ryv <= 0.0 then []
            else P.ellipse (G.pt (cxv, cyv), rxv, ryv)
          end
      | Svg.Line {x1, y1, x2, y2} =>
          let
            val p1 = G.pt (rxOpt (0.0, x1), ryOpt (0.0, y1))
            val p2 = G.pt (rxOpt (0.0, x2), ryOpt (0.0, y2))
          in
            P.polyline (Vector.fromList [p1, p2])
          end
      | Svg.Polyline pts => P.polyline (Vector.fromList pts)
      | Svg.Polygon pts => P.polygon (Vector.fromList pts)
      | Svg.Path {d, ...} => SvgPath.toSubpaths (SvgPath.arcsToCubics d)
    end

  fun contoursBBox (contours : G.segment list list) : G.bbox =
    List.foldl (fn (segs, bb0) =>
      List.foldl (fn (s, bb) =>
        if isFiniteSeg s then G.unionBBox (bb, G.Box (G.segmentBounds s)) else bb) bb0 segs)
      G.EmptyBox contours

  fun transformContours (m : G.matrix, contours : G.segment list list) : G.segment list list =
    List.map (fn segs =>
      List.mapPartial (fn s =>
        if isFiniteSeg s then
          let val s' = G.transformSegment (m, s)
          in if isFiniteSeg s' then SOME s' else NONE end
        else NONE) segs) contours

  fun combineGroup (ns : Draw.node list) : Draw.node =
    let
      val filtered = List.filter (fn Draw.Empty => false | _ => true) ns
    in
      case filtered of
        [] => Draw.Empty
      | [single] => single
      | many => Draw.Group many
    end

  fun collapseSvgWhitespace (preserve : bool, s : string) : string =
    if preserve then
      String.translate (fn #"\n" => " " | #"\r" => " " | #"\t" => " " | c => str c) s
    else
      let
        val n = String.size s
        fun lp (i, prevSpace, acc) =
          if i >= n then String.implode (List.rev acc)
          else
            let val c = String.sub (s, i)
            in
              if c = #"\n" orelse c = #"\r" orelse c = #"\t" orelse c = #" " then
                if prevSpace then lp (i + 1, true, acc)
                else lp (i + 1, true, #" " :: acc)
              else lp (i + 1, false, c :: acc)
            end
      in
        lp (0, false, [])
      end

  fun isMonospaceFamilies (fams : string list) : bool =
    List.exists (fn f =>
      let val lo = asciiLower f
      in lo = "monospace" orelse String.isSubstring "mono" lo orelse String.isSubstring "courier" lo end) fams

  fun makeFontQuery (st : inh_style) : FontBook.query = {
    families = #fontFamilies st,
    weight = #fontWeight st,
    slant = #fontSlant st,
    stretch = FontBook.NormalStretch,
    monospace = isMonospaceFamilies (#fontFamilies st)
  }

  fun toDrawWithLimits (book : FontBook.t, lim : import_limits) (rawDoc : Svg.document) : Draw.scene =
    let
      val () =
        if #maxUseDepth lim < 0 orelse #maxNodes lim < 0 then
          raise Svg.SvgError {
            code = "USE-EXPANSION-LIMIT",
            message = "SvgDraw import_limits must be non-negative"
          }
        else ()

      val doc =
        if hasStyleSheetNodes (#children (#root rawDoc)) then
          (SvgEdit.inlineStylesheets {media = CssMedia.defaultEnv, dropStyleElements = true} rawDoc)
          handle _ => rawDoc
        else rawDoc

      val root = #root doc
      val idMap = indexIds (#children root, MEmpty)
      val nodeCountRef = ref 0

      fun bumpNode () : unit = (
        nodeCountRef := !nodeCountRef + 1;
        if !nodeCountRef > #maxNodes lim then
          raise Svg.SvgError {
            code = "USE-EXPANSION-LIMIT",
            message = "SVG node expansion exceeded maxNodes (" ^ Int.toString (#maxNodes lim) ^ ")"
          }
        else ()
      )

      (* Root dimensions & viewBox *)
      val vbOpt = #viewBox root
      val (vbW0, vbH0) =
        case vbOpt of
          SOME vb => (if #width vb > 0.0 then #width vb else 300.0,
                      if #height vb > 0.0 then #height vb else 150.0)
        | NONE => (300.0, 150.0)

      val rootStyle = inheritStyle (initialStyle, effectiveProps (#common root), vbW0, vbH0, 16.0)
      val rootFontSz = #fontSizePx rootStyle

      val wResolved =
        case #width root of
          SOME l => CssValue.resolveLengthPx (makeResolveEnv (vbW0, vbH0, rootFontSz, rootFontSz, vbW0)) l
        | NONE => NONE
      val hResolved =
        case #height root of
          SOME l => CssValue.resolveLengthPx (makeResolveEnv (vbW0, vbH0, rootFontSz, rootFontSz, vbH0)) l
        | NONE => NONE

      val (sceneW, sceneH) =
        case (wResolved, hResolved, vbOpt) of
          (SOME w, SOME h, _) => (w, h)
        | (SOME w, NONE, SOME vb) =>
            (w, if #width vb > 0.0 andalso #height vb > 0.0 then w * (#height vb / #width vb) else vbH0)
        | (NONE, SOME h, SOME vb) =>
            (if #width vb > 0.0 andalso #height vb > 0.0 then h * (#width vb / #height vb) else vbW0, h)
        | (SOME w, NONE, NONE) => (w, 150.0)
        | (NONE, SOME h, NONE) => (300.0, h)
        | (NONE, NONE, SOME vb) => (#width vb, #height vb)
        | (NONE, NONE, NONE) => (300.0, 150.0)

      val sceneW' = if Real.isFinite sceneW andalso sceneW > 0.0 then sceneW else 300.0
      val sceneH' = if Real.isFinite sceneH andalso sceneH > 0.0 then sceneH else 150.0

      (* Detect optional background sentinel emitted by SvgDraw.fromDraw,
         skipping any leading <defs> / metadata nodes prepended by SvgBuild.buildDoc *)
      fun extractBackground (kids : Svg.node list) : Color.t option * Svg.node list =
        let
          fun isBgRect (Svg.Shape {shape = Svg.Rect _, common, ...}) =
                Option.isSome (List.find (fn (k, v) => k = "rune-background" andalso v = "true") (#dataAttrs common))
            | isBgRect _ = false
          fun go ([], prefixRev) = (NONE, kids)
            | go (n :: rest, prefixRev) =
                if isBgRect n then
                  (case n of
                     Svg.Shape {common, ...} =>
                       let
                         val eff = effectiveProps common
                         val bgOpt =
                           case #fill eff of
                             SOME (SvgStyle.PaintColor c) =>
                               let val fo = getOpt (#fillOpacity eff, 1.0)
                               in SOME (Color.withAlpha (clamp01 (Color.alpha c * fo)) c) end
                           | _ => NONE
                       in
                         (bgOpt, List.revAppend (prefixRev, rest))
                       end
                   | _ => (NONE, kids))
                else
                  case n of
                    Svg.Defs _ => go (rest, n :: prefixRev)
                  | Svg.Title _ => go (rest, n :: prefixRev)
                  | Svg.Desc _ => go (rest, n :: prefixRev)
                  | Svg.Metadata _ => go (rest, n :: prefixRev)
                  | Svg.Comment _ => go (rest, n :: prefixRev)
                  | Svg.PI _ => go (rest, n :: prefixRev)
                  | _ => (NONE, kids)
        in
          go (kids, [])
        end

      (* Gradient href inheritance resolvers *)
      fun resolveLinGradChain (g, visited : string list) =
        case #href g of
          NONE => g
        | SOME hrefStr =>
            (case extractLocalId hrefStr of
               NONE => g
             | SOME tid =>
                 if List.exists (fn s => s = tid) visited orelse List.length visited >= 32 then g
                 else
                   case mapFind (idMap, tid) of
                     SOME (Svg.LinearGradient parentRaw) =>
                       let
                         val p = resolveLinGradChain (parentRaw, tid :: visited)
                         fun optOver (NONE, b) = b | optOver (a, _) = a
                       in
                         {
                           x1 = optOver (#x1 g, #x1 p),
                           y1 = optOver (#y1 g, #y1 p),
                           x2 = optOver (#x2 g, #x2 p),
                           y2 = optOver (#y2 g, #y2 p),
                           gradientUnits = optOver (#gradientUnits g, #gradientUnits p),
                           gradientTransform = if List.null (#gradientTransform g) then #gradientTransform p else #gradientTransform g,
                           spreadMethod = optOver (#spreadMethod g, #spreadMethod p),
                           href = NONE,
                           common = #common g,
                           stops = if List.null (#stops g) then #stops p else #stops g
                         }
                       end
                   | SOME (Svg.RadialGradient parentRad) =>
                       let
                         val pStops = #stops parentRad
                       in
                         {
                           x1 = #x1 g, y1 = #y1 g, x2 = #x2 g, y2 = #y2 g,
                           gradientUnits = #gradientUnits g,
                           gradientTransform = #gradientTransform g,
                           spreadMethod = #spreadMethod g,
                           href = NONE,
                           common = #common g,
                           stops = if List.null (#stops g) then pStops else #stops g
                         }
                       end
                   | _ => g)

      fun resolveRadGradChain (g, visited : string list) =
        case #href g of
          NONE => g
        | SOME hrefStr =>
            (case extractLocalId hrefStr of
               NONE => g
             | SOME tid =>
                 if List.exists (fn s => s = tid) visited orelse List.length visited >= 32 then g
                 else
                   case mapFind (idMap, tid) of
                     SOME (Svg.RadialGradient parentRaw) =>
                       let
                         val p = resolveRadGradChain (parentRaw, tid :: visited)
                         fun optOver (NONE, b) = b | optOver (a, _) = a
                       in
                         {
                           cx = optOver (#cx g, #cx p),
                           cy = optOver (#cy g, #cy p),
                           r = optOver (#r g, #r p),
                           fx = optOver (#fx g, #fx p),
                           fy = optOver (#fy g, #fy p),
                           fr = optOver (#fr g, #fr p),
                           gradientUnits = optOver (#gradientUnits g, #gradientUnits p),
                           gradientTransform = if List.null (#gradientTransform g) then #gradientTransform p else #gradientTransform g,
                           spreadMethod = optOver (#spreadMethod g, #spreadMethod p),
                           href = NONE,
                           common = #common g,
                           stops = if List.null (#stops g) then #stops p else #stops g
                         }
                       end
                   | SOME (Svg.LinearGradient parentLin) =>
                       {
                         cx = #cx g, cy = #cy g, r = #r g, fx = #fx g, fy = #fy g, fr = #fr g,
                         gradientUnits = #gradientUnits g,
                         gradientTransform = #gradientTransform g,
                         spreadMethod = #spreadMethod g,
                         href = NONE,
                         common = #common g,
                         stops = if List.null (#stops g) then #stops parentLin else #stops g
                       }
                   | _ => g)

      (* Resolved paint may require wrapping geometry in a gradient-space Transform (for anisotropic radial gradients) *)
      datatype resolved_paint =
          RpNone
        | RpDirect of Draw.paint
        | RpTransformed of G.matrix * Draw.paint

      fun gradInterpSpace (gradCommon : Svg.common, inh : inh_style) : ColorPalette.interp_space =
        let
          val eff = effectiveProps gradCommon
          val ci = getOpt (#colorInterpolation eff, #colorInterp inh)
        in
          case ci of
            SvgStyle.InterpLinearRgb => ColorPalette.InterpLinearRgb
          | _ => ColorPalette.InterpSrgb
        end

      fun bboxMatrix (bb : G.bbox) : G.matrix option =
        case bb of
          G.EmptyBox => NONE
        | G.Box b =>
            let val bw = #maxX b - #minX b; val bh = #maxY b - #minY b
            in
              if bw <= 1.0e~12 orelse bh <= 1.0e~12 then NONE
              else SOME (G.mul (G.translate (#minX b, #minY b), G.scale (bw, bh)))
            end

      fun resolvePaint (paint : SvgStyle.paint, paintAlpha : real, st : inh_style,
                        shapeBBox : G.bbox, vpW : real, vpH : real,
                        useDepth : int, useStack : string list,
                        patStack : string list) : resolved_paint =
        if paintAlpha <= 1.0e~9 then RpNone
        else
          case paint of
            SvgStyle.PaintNone => RpNone
          | SvgStyle.PaintCurrentColor =>
              let val c = #color st
              in RpDirect (Draw.Solid (Color.withAlpha (clamp01 (Color.alpha c * paintAlpha)) c)) end
          | SvgStyle.PaintColor c =>
              RpDirect (Draw.Solid (Color.withAlpha (clamp01 (Color.alpha c * paintAlpha)) c))
          | SvgStyle.ContextFill =>
              (case #contextFill st of
                 SOME p => resolvePaint (p, paintAlpha, st, shapeBBox, vpW, vpH, useDepth, useStack, patStack)
               | NONE => RpNone)
          | SvgStyle.ContextStroke =>
              (case #contextStroke st of
                 SOME p => resolvePaint (p, paintAlpha, st, shapeBBox, vpW, vpH, useDepth, useStack, patStack)
               | NONE => RpNone)
          | SvgStyle.PaintServer {iri, fallback} =>
              let
                fun useFallback () =
                  case fallback of
                    SOME fb => resolvePaint (fb, paintAlpha, st, shapeBBox, vpW, vpH, useDepth, useStack, patStack)
                  | NONE => RpNone
              in
                case extractLocalId iri of
                  NONE => useFallback ()
                | SOME tid =>
                    (case mapFind (idMap, tid) of
                       SOME (Svg.LinearGradient lgRaw) =>
                         let
                           val lg = resolveLinGradChain (lgRaw, [tid])
                           val stops = resolveGradientStops (#stops lg, #color st, paintAlpha)
                         in
                           case stops of
                             [] => RpNone
                           | [s0] => RpDirect (Draw.Solid (#color s0))
                           | _ =>
                               let
                                 val space = gradInterpSpace (#common lg, st)
                                 val units = getOpt (#gradientUnits lg, Svg.ObjectBoundingBox)
                                 val gtMat = SvgTransform.toMatrix (#gradientTransform lg)
                                 val spread = getOpt (#spreadMethod lg, Svg.Pad)
                                 val (p0Local, p1Local, mFullOpt) =
                                   case units of
                                     Svg.ObjectBoundingBox =>
                                       let
                                         val x1 = resolveObbCoord (0.0, #x1 lg)
                                         val y1 = resolveObbCoord (0.0, #y1 lg)
                                         val x2 = resolveObbCoord (1.0, #x2 lg)
                                         val y2 = resolveObbCoord (0.0, #y2 lg)
                                         val mOpt = Option.map (fn mb => G.mul (mb, gtMat)) (bboxMatrix shapeBBox)
                                       in
                                         (G.pt (x1, y1), G.pt (x2, y2), mOpt)
                                       end
                                   | Svg.UserSpaceOnUse =>
                                       let
                                         val fSz = #fontSizePx st
                                         val x1 = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, 0.0, #x1 lg)
                                         val y1 = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 0.0, #y1 lg)
                                         val x2 = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, vpW, #x2 lg)
                                         val y2 = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 0.0, #y2 lg)
                                       in
                                         (G.pt (x1, y1), G.pt (x2, y2), SOME gtMat)
                                       end
                               in
                                 case mFullOpt of
                                   NONE =>
                                     let val lastStop = List.last stops
                                     in RpDirect (Draw.Solid (#color lastStop)) end
                                 | SOME mFull =>
                                     (case affineTransformLinearGradient (mFull, p0Local, p1Local) of
                                        NONE => RpDirect (Draw.Solid (#color (List.last stops)))
                                      | SOME (p0u, p1u) =>
                                          let
                                            val (fp0, fp1, fStops) = expandSpreadLinear (spread, p0u, p1u, stops)
                                          in
                                            RpDirect (Draw.LinearGradient {
                                              p0 = fp0, p1 = fp1, space = space, stops = fStops
                                            })
                                          end)
                               end
                         end
                     | SOME (Svg.RadialGradient rgRaw) =>
                         let
                           val rg = resolveRadGradChain (rgRaw, [tid])
                           val stops = resolveGradientStops (#stops rg, #color st, paintAlpha)
                         in
                           case stops of
                             [] => RpNone
                           | [s0] => RpDirect (Draw.Solid (#color s0))
                           | _ =>
                               let
                                 val space = gradInterpSpace (#common rg, st)
                                 val units = getOpt (#gradientUnits rg, Svg.ObjectBoundingBox)
                                 val gtMat = SvgTransform.toMatrix (#gradientTransform rg)
                                 val (cx, cy, r, fx, fy, mFullOpt) =
                                   case units of
                                     Svg.ObjectBoundingBox =>
                                       let
                                         val cxv = resolveObbCoord (0.5, #cx rg)
                                         val cyv = resolveObbCoord (0.5, #cy rg)
                                         val rv = resolveObbCoord (0.5, #r rg)
                                         val fxv = resolveObbCoord (cxv, #fx rg)
                                         val fyv = resolveObbCoord (cyv, #fy rg)
                                         val mOpt = Option.map (fn mb => G.mul (mb, gtMat)) (bboxMatrix shapeBBox)
                                       in
                                         (cxv, cyv, rv, fxv, fyv, mOpt)
                                       end
                                   | Svg.UserSpaceOnUse =>
                                       let
                                         val fSz = #fontSizePx st
                                         val cxv = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, vpW * 0.5, #cx rg)
                                         val cyv = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, vpH * 0.5, #cy rg)
                                         val rv = resolveLen (vpW, vpH, fSz, rootFontSz, diagBase (vpW, vpH), diagBase (vpW, vpH) * 0.5, #r rg)
                                         val fxv = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, cxv, #fx rg)
                                         val fyv = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, cyv, #fy rg)
                                       in
                                         (cxv, cyv, rv, fxv, fyv, SOME gtMat)
                                       end
                               in
                                 if r <= 1.0e~12 then RpDirect (Draw.Solid (#color (List.last stops)))
                                 else
                                   case mFullOpt of
                                     NONE => RpDirect (Draw.Solid (#color (List.last stops)))
                                   | SOME mFull =>
                                       (case isUniformSimilarity mFull of
                                          SOME sc =>
                                            RpDirect (Draw.RadialGradient {
                                              center = G.applyPoint (mFull, G.pt (cx, cy)),
                                              focal = G.applyPoint (mFull, G.pt (fx, fy)),
                                              radius = r * sc,
                                              space = space,
                                              stops = stops
                                            })
                                        | NONE =>
                                            RpTransformed (mFull, Draw.RadialGradient {
                                              center = G.pt (cx, cy),
                                              focal = G.pt (fx, fy),
                                              radius = r,
                                              space = space,
                                              stops = stops
                                            }))
                               end
                         end
                     | SOME (Svg.Pattern pat) =>
                         if List.exists (fn s => s = tid) patStack orelse List.length patStack >= 8 then
                           useFallback ()
                         else
                           let
                             val pUnits = getOpt (#patternUnits pat, Svg.ObjectBoundingBox)
                             val pcUnits = getOpt (#patternContentUnits pat, Svg.UserSpaceOnUse)
                             val fSz = #fontSizePx st
                             val (px, py, pw, ph) =
                               case pUnits of
                                 Svg.UserSpaceOnUse =>
                                   (resolveLen (vpW, vpH, fSz, rootFontSz, vpW, 0.0, #x pat),
                                    resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 0.0, #y pat),
                                    resolveLen (vpW, vpH, fSz, rootFontSz, vpW, 0.0, #width pat),
                                    resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 0.0, #height pat))
                               | Svg.ObjectBoundingBox =>
                                   (case shapeBBox of
                                      G.Box b =>
                                        let val bw = #maxX b - #minX b; val bh = #maxY b - #minY b
                                        in
                                          (#minX b + resolveObbCoord (0.0, #x pat) * bw,
                                           #minY b + resolveObbCoord (0.0, #y pat) * bh,
                                           resolveObbCoord (0.0, #width pat) * bw,
                                           resolveObbCoord (0.0, #height pat) * bh)
                                        end
                                    | G.EmptyBox => (0.0, 0.0, 0.0, 0.0))
                           in
                             if pw <= 1.0e~6 orelse ph <= 1.0e~6 orelse pw > 2048.0 orelse ph > 2048.0 then
                               useFallback ()
                             else
                               let
                                 val patStyle = inheritStyle (st, effectiveProps (#common pat), pw, ph, rootFontSz)
                                 val innerNodes =
                                   List.map (fn ch =>
                                     lowerNode (ch, patStyle, pw, ph, useDepth, useStack, [], [], tid :: patStack))
                                     (#children pat)
                                 val contentRoot = combineGroup innerNodes
                                 val mappedContent =
                                   case #viewBox pat of
                                     SOME vb =>
                                       let
                                         val par = getOpt (#preserveAspectRatio pat, {align = G.XMidYMid, meetOrSlice = G.Meet})
                                         val m = G.viewBoxMatrix {
                                           viewBox = G.boxFromRect {x = #minX vb, y = #minY vb, width = #width vb, height = #height vb},
                                           viewport = G.boxFromRect {x = 0.0, y = 0.0, width = pw, height = ph},
                                           align = #align par, meetOrSlice = #meetOrSlice par
                                         }
                                       in Draw.Transform (m, contentRoot) end
                                   | NONE =>
                                       (case (pcUnits, shapeBBox) of
                                          (Svg.ObjectBoundingBox, G.Box b) =>
                                            Draw.scale (#maxX b - #minX b, #maxY b - #minY b) contentRoot
                                        | _ => contentRoot)
                                 val tileW = Int.max (1, Int.min (2048, Real.ceil pw))
                                 val tileH = Int.max (1, Int.min (2048, Real.ceil ph))
                                 val tileScene : Draw.scene = {
                                   widthPt = Real.fromInt tileW,
                                   heightPt = Real.fromInt tileH,
                                   background = NONE,
                                   root = Draw.Opacity (paintAlpha,
                                            Draw.scale (Real.fromInt tileW / pw, Real.fromInt tileH / ph) mappedContent)
                                 }
                                 val tileOpts : DrawRaster.options = {
                                   dpi = 72.0, tolerancePx = 0.1, hintText = FontRaster.HintNone,
                                   lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
                                 }
                                 val tileImg = DrawRaster.rasterize (book, tileOpts) tileScene
                                 val ptMat = SvgTransform.toMatrix (#patternTransform pat)
                                 val tileMat =
                                   G.mul (ptMat,
                                     G.mul (G.translate (px, py),
                                       G.scale (pw / Real.fromInt tileW, ph / Real.fromInt tileH)))
                               in
                                 RpDirect (Draw.ImagePattern {image = tileImg, transform = tileMat, bilinear = true})
                               end
                               handle DrawRaster.RasterLimitError _ => useFallback ()
                           end
                     | _ => useFallback ())
              end

      and collectClipContours (nodes : Svg.node list, st : inh_style, vpW : real, vpH : real,
                               useDepth : int, useStack : string list, curM : G.matrix)
          : G.segment list list * Draw.fill_rule =
        let
          fun one (n, (accC, ruleAcc)) =
            let val () = bumpNode ()
            in
              case n of
                Svg.Shape {shape, common, ...} =>
                  let
                    val eff = effectiveProps common
                  in
                    if #display eff = SOME "none" then (accC, ruleAcc)
                    else
                      let
                        val st' = inheritStyle (st, eff, vpW, vpH, rootFontSz)
                        val m = G.mul (curM, SvgTransform.toMatrix (#transform common))
                        val cs = transformContours (m, shapeToContours (shape, vpW, vpH, #fontSizePx st', rootFontSz))
                      in
                        (accC @ cs, #clipRule st')
                      end
                  end
              | Svg.Use {href, x, y, common, ...} =>
                  (case extractLocalId href of
                     NONE => (accC, ruleAcc)
                   | SOME tid =>
                       if List.exists (fn s => s = tid) useStack orelse useDepth >= #maxUseDepth lim then
                         raise Svg.SvgError {
                           code = "USE-EXPANSION-LIMIT",
                           message = "cyclic or overly deep <use> inside <clipPath>: #" ^ tid
                         }
                       else
                         case mapFind (idMap, tid) of
                           NONE => (accC, ruleAcc)
                         | SOME target =>
                             let
                               val eff = effectiveProps common
                               val st' = inheritStyle (st, eff, vpW, vpH, rootFontSz)
                               val tx = resolveLen (vpW, vpH, #fontSizePx st', rootFontSz, vpW, 0.0, x)
                               val ty = resolveLen (vpW, vpH, #fontSizePx st', rootFontSz, vpH, 0.0, y)
                               val m = G.mul (curM, G.mul (SvgTransform.toMatrix (#transform common), G.translate (tx, ty)))
                               val (cs, r) = collectClipContours ([target], st', vpW, vpH, useDepth + 1, tid :: useStack, m)
                             in
                               (accC @ cs, r)
                             end)
              | Svg.Text _ =>
                  (* Extract glyph outlines for text inside clipPath *)
                  let
                    val node = lowerNode (n, st, vpW, vpH, useDepth, useStack, [], [], [])
                    fun extractContours (Draw.GlyphRun {origin, glyphs, ...}) =
                          let
                            fun step ([], _, _, acc) = acc
                              | step ((g : FontShape.shaped_glyph) :: rest, px, py, acc) =
                                  let
                                    val gx = px + #xOffsetPt g
                                    val gy = py - #yOffsetPt g
                                    val out = OpenTypeOutline.glyphOutline (#font g, #glyphId g)
                                    val upm = Real.fromInt (Int.max (1, #unitsPerEm (OpenType.metrics (#font g))))
                                    val s = #sizePt g / upm
                                    val mat = G.mul (curM, G.mul (G.translate (gx, gy), G.scale (s, ~s)))
                                    val cs = transformContours (mat, #contours out)
                                  in
                                    step (rest, px + #xAdvancePt g, py - #yAdvancePt g, acc @ cs)
                                  end
                                  handle OpenType.OpenTypeError _ =>
                                    step (rest, px + #xAdvancePt g, py - #yAdvancePt g, acc)
                          in
                            step (glyphs, #x origin, #y origin, [])
                          end
                      | extractContours (Draw.Group ns) = List.concat (List.map extractContours ns)
                      | extractContours (Draw.Transform (tm, c)) = transformContours (tm, extractContours c)
                      | extractContours (Draw.Tagged {child, ...}) = extractContours child
                      | extractContours _ = []
                  in
                    (accC @ extractContours node, ruleAcc)
                  end
              | _ => (accC, ruleAcc)
            end
        in
          List.foldl one ([], #clipRule st) nodes
        end

      and wrapCommonEffects (common : Svg.common, eff : SvgStyle.props, st : inh_style,
                             innerNode : Draw.node, localBBoxFn : unit -> G.bbox,
                             vpW : real, vpH : real,
                             useDepth : int, useStack : string list,
                             clipStack : string list, maskStack : string list,
                             patStack : string list) : Draw.node =
        case innerNode of
          Draw.Empty => Draw.Empty
        | _ =>
            let
              (* 1. ClipPath *)
              val afterClip =
                case #clipPath eff of
                  NONE => innerNode
                | SOME cpRef =>
                    if asciiLower (trimAscii cpRef) = "none" then innerNode
                    else
                      (case extractLocalId cpRef of
                         NONE => innerNode
                       | SOME cid =>
                           if List.exists (fn s => s = cid) clipStack orelse List.length clipStack >= 32 then
                             raise Svg.SvgError {
                               code = "USE-EXPANSION-LIMIT",
                               message = "cyclic or overly deep <clipPath>: #" ^ cid
                             }
                           else
                             case mapFind (idMap, cid) of
                               SOME (Svg.ClipPath cp) =>
                                 let
                                   val cpStyle = inheritStyle (st, effectiveProps (#common cp), vpW, vpH, rootFontSz)
                                   val cpMat = SvgTransform.toMatrix (#transform (#common cp))
                                   val baseM =
                                     case getOpt (#clipPathUnits cp, Svg.UserSpaceOnUse) of
                                       Svg.ObjectBoundingBox =>
                                         (case bboxMatrix (localBBoxFn ()) of
                                            SOME mb => G.mul (mb, cpMat)
                                          | NONE => cpMat)
                                     | Svg.UserSpaceOnUse => cpMat
                                   val (clipCs, clipRule) =
                                     collectClipContours (#children cp, cpStyle, vpW, vpH, useDepth, useStack, baseM)
                                   val clipped1 =
                                     if List.null clipCs then Draw.Empty
                                     else Draw.Clip {contours = clipCs, rule = clipRule, child = innerNode}
                                 in
                                   (* Honor clip-path on the <clipPath> element itself *)
                                   case #clipPath (effectiveProps (#common cp)) of
                                     SOME nestedCp =>
                                       wrapCommonEffects (Svg.emptyCommon,
                                         SvgStyle.merge (SvgStyle.empty, SvgStyle.fromDeclarations
                                           (CssSyntax.parseDeclarations ("clip-path: " ^ nestedCp))),
                                         cpStyle, clipped1, localBBoxFn, vpW, vpH,
                                         useDepth, useStack, cid :: clipStack, maskStack, patStack)
                                   | NONE => clipped1
                                 end
                             | _ => innerNode)

              (* 2. Mask *)
              val afterMask =
                case #mask eff of
                  NONE => afterClip
                | SOME mRef =>
                    if asciiLower (trimAscii mRef) = "none" then afterClip
                    else
                      (case extractLocalId mRef of
                         NONE => afterClip
                       | SOME mid =>
                           if List.exists (fn s => s = mid) maskStack orelse List.length maskStack >= 32 then
                             raise Svg.SvgError {
                               code = "USE-EXPANSION-LIMIT",
                               message = "cyclic or overly deep <mask>: #" ^ mid
                             }
                           else
                             case mapFind (idMap, mid) of
                               SOME (Svg.Mask mk) =>
                                 let
                                   val mkEff = effectiveProps (#common mk)
                                   val mkStyle = inheritStyle (st, mkEff, vpW, vpH, rootFontSz)
                                   val mode =
                                     case #maskType mk of
                                       SOME Svg.MaskAlpha => Draw.MaskAlpha
                                     | SOME Svg.MaskLuminance => Draw.MaskLuminance
                                     | NONE =>
                                         (case findDeclText (#inlineStyle (#common mk) @ #customDecls mkEff, "mask-type") of
                                            SOME s =>
                                              if asciiLower s = "alpha" then Draw.MaskAlpha
                                              else Draw.MaskLuminance
                                          | NONE => Draw.MaskLuminance)
                                   val maskKids =
                                     List.map (fn ch =>
                                       lowerNode (ch, mkStyle, vpW, vpH, useDepth, useStack, clipStack, mid :: maskStack, patStack))
                                       (#children mk)
                                   val maskNode0 = combineGroup maskKids
                                   val maskNode1 =
                                     case getOpt (#maskContentUnits mk, Svg.UserSpaceOnUse) of
                                       Svg.ObjectBoundingBox =>
                                         (case bboxMatrix (localBBoxFn ()) of
                                            SOME mb => Draw.Transform (mb, maskNode0)
                                          | NONE => maskNode0)
                                     | Svg.UserSpaceOnUse => maskNode0
                                 in
                                   Draw.Mask {mode = mode, mask = maskNode1, child = afterClip}
                                 end
                             | _ => afterClip)

              (* 3. Opacity *)
              val afterOpacity =
                case #opacity eff of
                  NONE => afterMask
                | SOME opVal =>
                    let val a = clamp01 opVal
                    in
                      if a <= 1.0e~9 then Draw.Empty
                      else if a >= 1.0 - 1.0e~9 then afterMask
                      else Draw.Opacity (a, afterMask)
                    end

              (* 4. Blend mode *)
              val afterBlend =
                case mapBlendMode (#mixBlendMode eff) of
                  Draw.SrcOver => afterOpacity
                | bm => Draw.Blend (bm, afterOpacity)

              (* 5. Semantic Tagged ID (data-rune-tag-id or SVG id attribute) *)
              val afterTag =
                let
                  val explicitIdOpt =
                    case List.find (fn (k, _) => k = "rune-tag-id") (#dataAttrs common) of
                      SOME (_, v) => parseSignedAsciiInt v
                    | NONE => NONE
                  val tagOpt =
                    case explicitIdOpt of
                      SOME tid => SOME (tid, getOpt (#role common, ""))
                    | NONE =>
                        (case #id common of
                           NONE => NONE
                         | SOME idStr =>
                             if String.size idStr = 0 then NONE
                             else
                               let
                                 val tid =
                                   if String.isPrefix "tag-" idStr then
                                     (case parseSignedAsciiInt (String.extract (idStr, 4, NONE)) of
                                        SOME n => n
                                      | NONE => hashIdToTagInt idStr)
                                   else hashIdToTagInt idStr
                                 val roleStr = getOpt (#role common, idStr)
                               in
                                 SOME (tid, roleStr)
                               end)
                in
                  case tagOpt of
                    NONE => afterBlend
                  | SOME (tid, roleStr) => Draw.Tagged {id = tid, role = roleStr, child = afterBlend}
                end

              (* 6. Element transform *)
              val m = SvgTransform.toMatrix (#transform common)
            in
              if not (isFiniteMat m) then Draw.Empty
              else if isIdentityMat m then afterTag
              else Draw.Transform (m, afterTag)
            end

      and buildStrokeStyle (st : inh_style, vpW : real, vpH : real) : P.stroke_style =
        let
          val fSz = #fontSizePx st
          val diag = diagBase (vpW, vpH)
          val sw = resolveLen (vpW, vpH, fSz, rootFontSz, diag, 1.0, SOME (#strokeWidth st))
          val dashes =
            List.map (fn l => resolveLen (vpW, vpH, fSz, rootFontSz, diag, 0.0, SOME l))
              (#strokeDasharray st)
          val dashOff = resolveLen (vpW, vpH, fSz, rootFontSz, diag, 0.0, SOME (#strokeDashoffset st))
        in
          {
            widthPt = Real.max (0.0, sw),
            cap = #strokeLinecap st,
            join = mapLinejoin (#strokeLinejoin st, #strokeMiterlimit st),
            dash = dashes,
            dashOffset = dashOff
          }
        end

      and paintFillNode (contours : G.segment list list, rule : Draw.fill_rule, rp : resolved_paint)
          : Draw.node =
        case rp of
          RpNone => Draw.Empty
        | RpDirect p => Draw.Fill {contours = contours, rule = rule, paint = p}
        | RpTransformed (mGrad, p) =>
            (case G.inverse mGrad of
               NONE => Draw.Empty
             | SOME invM =>
                 Draw.Transform (mGrad,
                   Draw.Fill {contours = transformContours (invM, contours), rule = rule, paint = p}))

      and paintStrokeNode (contours : G.segment list list, style : P.stroke_style, rp : resolved_paint)
          : Draw.node =
        if #widthPt style <= 1.0e~9 then Draw.Empty
        else
          case rp of
            RpNone => Draw.Empty
          | RpDirect p => Draw.Stroke {contours = contours, style = style, paint = p}
          | RpTransformed (mGrad, p) =>
              paintFillNode (P.strokeToFill style contours, Draw.NonZero, RpTransformed (mGrad, p))

      and lowerMarkerAt (markerId : string, pos : G.point, angleRad : real, isStart : bool,
                         strokeW : real, st : inh_style, vpW : real, vpH : real,
                         useDepth : int, useStack : string list,
                         clipStack : string list, maskStack : string list,
                         patStack : string list) : Draw.node =
        if useDepth >= #maxUseDepth lim then Draw.Empty
        else
          case mapFind (idMap, markerId) of
            SOME (Svg.Marker mk) =>
              let
                val () = bumpNode ()
                val fSz = #fontSizePx st
                val mw = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, 3.0, #markerWidth mk)
                val mh = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 3.0, #markerHeight mk)
              in
                if mw <= 0.0 orelse mh <= 0.0 then Draw.Empty
                else
                  let
                    val sc =
                      case #markerUnits mk of
                        SOME s => if asciiLower (trimAscii s) = "userspaceonuse" then 1.0 else strokeW
                      | NONE => strokeW
                    val rotRad =
                      case #orient mk of
                        SOME (Svg.OrientAngleDeg deg) => deg * Math.pi / 180.0
                      | SOME Svg.OrientAutoStartReverse =>
                          if isStart then angleRad + Math.pi else angleRad
                      | _ => angleRad
                    val (vbMat, contentW, contentH) =
                      case #viewBox mk of
                        SOME vb =>
                          let
                            val par = getOpt (#preserveAspectRatio mk, {align = G.XMidYMid, meetOrSlice = G.Meet})
                            val m = G.viewBoxMatrix {
                              viewBox = G.boxFromRect {x = #minX vb, y = #minY vb, width = #width vb, height = #height vb},
                              viewport = G.boxFromRect {x = 0.0, y = 0.0, width = mw * sc, height = mh * sc},
                              align = #align par, meetOrSlice = #meetOrSlice par
                            }
                          in (m, #width vb, #height vb) end
                      | NONE => (G.scale (sc, sc), mw, mh)
                    fun evalRef (defaultVal, rcOpt, axisLen) =
                      case rcOpt of
                        NONE => defaultVal
                      | SOME (Svg.RefLen l) => resolveLen (contentW, contentH, fSz, rootFontSz, axisLen, defaultVal, SOME l)
                      | SOME Svg.RefLeft => 0.0
                      | SOME Svg.RefTop => 0.0
                      | SOME Svg.RefCenter => axisLen * 0.5
                      | SOME Svg.RefRight => axisLen
                      | SOME Svg.RefBottom => axisLen
                    val rx = evalRef (0.0, #refX mk, contentW)
                    val ry = evalRef (0.0, #refY mk, contentH)
                    val refPt = G.applyPoint (vbMat, G.pt (rx, ry))
                    val mkStyle0 = inheritStyle (st, effectiveProps (#common mk), contentW, contentH, rootFontSz)
                    val mkStyle = {
                      fill = #fill mkStyle0, fillRule = #fillRule mkStyle0, fillOpacity = #fillOpacity mkStyle0,
                      stroke = #stroke mkStyle0, strokeWidth = #strokeWidth mkStyle0, strokeOpacity = #strokeOpacity mkStyle0,
                      strokeLinecap = #strokeLinecap mkStyle0, strokeLinejoin = #strokeLinejoin mkStyle0,
                      strokeMiterlimit = #strokeMiterlimit mkStyle0, strokeDasharray = #strokeDasharray mkStyle0,
                      strokeDashoffset = #strokeDashoffset mkStyle0, color = #color mkStyle0,
                      visibility = #visibility mkStyle0, colorInterp = #colorInterp mkStyle0,
                      fontFamilies = #fontFamilies mkStyle0, fontSizePx = #fontSizePx mkStyle0,
                      fontWeight = #fontWeight mkStyle0, fontSlant = #fontSlant mkStyle0,
                      textAnchor = #textAnchor mkStyle0, dominantBaseline = #dominantBaseline mkStyle0,
                      paintOrder = #paintOrder mkStyle0, clipRule = #clipRule mkStyle0,
                      contextFill = SOME (#fill st), contextStroke = SOME (#stroke st)
                    }
                    val kids =
                      List.map (fn c =>
                        lowerNode (c, mkStyle, contentW, contentH, useDepth + 1, markerId :: useStack,
                                   clipStack, maskStack, patStack)) (#children mk)
                    val placeM =
                      G.mul (G.translate (#x pos, #y pos),
                        G.mul (G.rotateRad rotRad,
                          G.mul (G.translate (~(#x refPt), ~(#y refPt)), vbMat)))
                  in
                    Draw.Transform (placeM, combineGroup kids)
                  end
              end
          | _ => Draw.Empty

      and lowerMarkers (eff : SvgStyle.props, st : inh_style, contours : G.segment list list,
                        strokeW : real, vpW : real, vpH : real,
                        useDepth : int, useStack : string list,
                        clipStack : string list, maskStack : string list,
                        patStack : string list) : Draw.node list =
        let
          val mStartId = Option.mapPartial extractLocalId (#markerStart eff)
          val mMidId = Option.mapPartial extractLocalId (#markerMid eff)
          val mEndId = Option.mapPartial extractLocalId (#markerEnd eff)
        in
          if not (Option.isSome mStartId orelse Option.isSome mMidId orelse Option.isSome mEndId) then []
          else
            let
              fun segStartPt s = G.evalSegment (s, 0.0)
              fun segEndPt s = G.evalSegment (s, 1.0)
              val segs = List.concat contours
            in
              case segs of
                [] => []
              | firstSeg :: _ =>
                  let
                    val lastSeg = List.last segs
                    val startNode =
                      case mStartId of
                        NONE => []
                      | SOME mid =>
                          [lowerMarkerAt (mid, segStartPt firstSeg,
                             getOpt (G.startAngleRad firstSeg, 0.0), true, strokeW,
                             st, vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)]
                    val midNodes =
                      case mMidId of
                        NONE => []
                      | SOME mid =>
                          let
                            fun walkPairs ([], acc) = List.rev acc
                              | walkPairs ([_], acc) = List.rev acc
                              | walkPairs (s1 :: (rest as (s2 :: _)), acc) =
                                  let
                                    val a1 = getOpt (G.endAngleRad s1, 0.0)
                                    val a2 = getOpt (G.startAngleRad s2, a1)
                                    val vx = Math.cos a1 + Math.cos a2
                                    val vy = Math.sin a1 + Math.sin a2
                                    val avgA = if vx * vx + vy * vy > 1.0e~12 then Math.atan2 (vy, vx) else a1
                                    val n = lowerMarkerAt (mid, segEndPt s1, avgA, false, strokeW,
                                              st, vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
                                  in
                                    walkPairs (rest, n :: acc)
                                  end
                          in
                            walkPairs (segs, [])
                          end
                    val endNode =
                      case mEndId of
                        NONE => []
                      | SOME mid =>
                          [lowerMarkerAt (mid, segEndPt lastSeg,
                             getOpt (G.endAngleRad lastSeg, 0.0), false, strokeW,
                             st, vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)]
                  in
                    startNode @ midNodes @ endNode
                  end
            end
        end

      and lowerText (trec, st0 : inh_style, vpW : real, vpH : real,
                     useDepth : int, useStack : string list,
                     clipStack : string list, maskStack : string list,
                     patStack : string list) : Draw.node =
        let
          val eff = effectiveProps (#common trec)
        in
          if #display eff = SOME "none" then Draw.Empty
          else
            let
              val st = inheritStyle (st0, eff, vpW, vpH, rootFontSz)
              val fSz = #fontSizePx st
              val x0 = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, 0.0,
                         case #x trec of h :: _ => SOME h | [] => NONE)
              val y0 = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 0.0,
                         case #y trec of h :: _ => SOME h | [] => NONE)
              val dx0 = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, 0.0,
                          case #dx trec of h :: _ => SOME h | [] => NONE)
              val dy0 = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 0.0,
                          case #dy trec of h :: _ => SOME h | [] => NONE)
              val preserveWsp =
                (case #whiteSpace eff of
                   SOME s => String.isPrefix "pre" (asciiLower (trimAscii s))
                 | NONE => false)
                orelse List.exists (fn a =>
                  #localName (#name a) = "space" andalso asciiLower (trimAscii (#value a)) = "preserve")
                  (#extraAttrs (#common trec))

              (* Flatten text_child tree into positioned spans *)
              type flat_span = {
                text : string,
                style : inh_style,
                absX : real option,
                absY : real option,
                dx : real,
                dy : real
              }

              fun collectSpans (children : Svg.text_child list, curSt : inh_style, acc : flat_span list)
                  : flat_span list =
                List.foldl (fn (ch, a) =>
                  case ch of
                    Svg.TextChars s =>
                      let val s' = collapseSvgWhitespace (preserveWsp, s)
                      in
                        if String.size s' = 0 then a
                        else {text = s', style = curSt, absX = NONE, absY = NONE, dx = 0.0, dy = 0.0} :: a
                      end
                  | Svg.TSpan sp =>
                      let
                        val spEff = effectiveProps (#common sp)
                      in
                        if #display spEff = SOME "none" then a
                        else
                          let
                            val spSt = inheritStyle (curSt, spEff, vpW, vpH, rootFontSz)
                            val spFSz = #fontSizePx spSt
                            val sxOpt = case #x sp of h :: _ => SOME (resolveLen (vpW, vpH, spFSz, rootFontSz, vpW, 0.0, SOME h)) | [] => NONE
                            val syOpt = case #y sp of h :: _ => SOME (resolveLen (vpW, vpH, spFSz, rootFontSz, vpH, 0.0, SOME h)) | [] => NONE
                            val sdx = case #dx sp of h :: _ => resolveLen (vpW, vpH, spFSz, rootFontSz, vpW, 0.0, SOME h) | [] => 0.0
                            val sdy = case #dy sp of h :: _ => resolveLen (vpW, vpH, spFSz, rootFontSz, vpH, 0.0, SOME h) | [] => 0.0
                            val subRev = collectSpans (#children sp, spSt, [])
                            val sub = List.rev subRev
                          in
                            case sub of
                              [] => a
                            | first :: rest =>
                                let
                                  val first' = {
                                    text = #text first,
                                    style = #style first,
                                    absX = case sxOpt of SOME _ => sxOpt | NONE => #absX first,
                                    absY = case syOpt of SOME _ => syOpt | NONE => #absY first,
                                    dx = sdx + #dx first,
                                    dy = sdy + #dy first
                                  }
                                in
                                  List.revAppend (first' :: rest, a)
                                end
                          end
                      end
                  | Svg.TextAnchor ta =>
                      let
                        val taEff = effectiveProps (#common ta)
                        val taSt = inheritStyle (curSt, taEff, vpW, vpH, rootFontSz)
                      in
                        collectSpans (#children ta, taSt, a)
                      end
                  | Svg.TextPath tp =>
                      let
                        val tpEff = effectiveProps (#common tp)
                        val tpSt = inheritStyle (curSt, tpEff, vpW, vpH, rootFontSz)
                      in
                        collectSpans (#children tp, tpSt, a)
                      end
                  | Svg.TextRaw _ => a) acc children

              val rawSpans = List.rev (collectSpans (#children trec, st, []))
              (* Trim leading whitespace on first span and trailing whitespace on last span unless preserve *)
              val spans =
                if preserveWsp then rawSpans
                else
                  let
                    fun trimLead [] = []
                      | trimLead (sp :: rest) =
                          let
                            val s = #text sp
                            val n = String.size s
                            fun lo i = if i < n andalso String.sub (s, i) = #" " then lo (i + 1) else i
                            val a = lo 0
                          in
                            if a >= n then trimLead rest
                            else {text = String.extract (s, a, NONE), style = #style sp,
                                  absX = #absX sp, absY = #absY sp, dx = #dx sp, dy = #dy sp} :: rest
                          end
                    fun trimTrail xs =
                      let
                        fun go [] = []
                          | go (sp :: rest) =
                              let
                                val s = #text sp
                                val n = String.size s
                                fun hi i = if i > 0 andalso String.sub (s, i - 1) = #" " then hi (i - 1) else i
                                val b = hi n
                              in
                                if b <= 0 then go rest
                                else {text = String.substring (s, 0, b), style = #style sp,
                                      absX = #absX sp, absY = #absY sp, dx = #dx sp, dy = #dy sp} :: rest
                              end
                      in List.rev (go (List.rev xs)) end
                  in
                    trimTrail (trimLead rawSpans)
                  end

              (* Shape each span and lay out sequentially, applying text-anchor per chunk *)
              val shapedSpans =
                List.map (fn sp =>
                  let
                    val spSt = #style sp
                    val q = makeFontQuery spSt
                    val baseOpts = FontShape.defaultOptions (#fontSizePx spSt)
                    val sOpts : FontShape.shape_options = {
                      sizePt = #sizePt baseOpts,
                      script = #script baseOpts,
                      language = #language baseOpts,
                      dir = #dir baseOpts,
                      features = #features baseOpts,
                      tabularNums = false
                    }
                    val gs = FontShape.shapeRun (book, q, sOpts, #text sp)
                    val met = FontShape.measureRun gs
                  in
                    (sp, gs, met)
                  end) spans

              fun placeSpans ([], _, _, acc) = List.rev acc
                | placeSpans ((sp, gs, met) :: rest, penX, penY, acc) =
                    let
                      val sx = getOpt (#absX sp, penX) + #dx sp
                      val sy = getOpt (#absY sp, penY) + #dy sp
                    in
                      placeSpans (rest, sx + #advancePt met, sy, (sp, gs, met, sx, sy) :: acc)
                    end

              val placed = placeSpans (shapedSpans, x0 + dx0, y0 + dy0, [])
              val totalAdv =
                List.foldl (fn ((_, _, met, _, _), s) => s + #advancePt met) 0.0 placed
              val maxAsc =
                List.foldl (fn ((_, _, met, _, _), m) => Real.max (m, #ascentPt met)) 0.0 placed
              val maxDesc =
                List.foldl (fn ((_, _, met, _, _), m) => Real.max (m, #descentPt met)) 0.0 placed

              val anchorDx =
                case #textAnchor st of
                  SvgStyle.AnchorStart => 0.0
                | SvgStyle.AnchorMiddle => ~0.5 * totalAdv
                | SvgStyle.AnchorEnd => ~totalAdv

              val baseDy =
                case #dominantBaseline st of
                  SvgStyle.BaselineAuto => 0.0
                | SvgStyle.BaselineAlphabetic => 0.0
                | SvgStyle.BaselineIdeographic => 0.0
                | SvgStyle.BaselineCentral => 0.35 * maxAsc
                | SvgStyle.BaselineMiddle => 0.35 * maxAsc
                | SvgStyle.BaselineHanging => maxAsc
                | SvgStyle.BaselineTextBeforeEdge => maxAsc
                | SvgStyle.BaselineTextAfterEdge => ~maxDesc

              val textNodes =
                List.map (fn (sp, gs, met, sx, sy) =>
                  let
                    val spSt = #style sp
                  in
                    if #visibility spSt <> SvgStyle.Visible orelse List.null gs then Draw.Empty
                    else
                      let
                        val orig = G.pt (sx + anchorDx, sy + baseDy)
                        val textBb =
                          G.Box {
                            minX = #x orig,
                            minY = #y orig - #ascentPt met,
                            maxX = #x orig + #advancePt met,
                            maxY = #y orig + #descentPt met
                          }
                        val fillRp = resolvePaint (#fill spSt, #fillOpacity spSt, spSt, textBb, vpW, vpH, useDepth, useStack, patStack)
                        val strokeRp = resolvePaint (#stroke spSt, #strokeOpacity spSt, spSt, textBb, vpW, vpH, useDepth, useStack, patStack)
                        val fillNode =
                          case fillRp of
                            RpNone => Draw.Empty
                          | RpDirect p => Draw.GlyphRun {origin = orig, glyphs = gs, paint = p}
                          | RpTransformed (mG, p) =>
                              let
                                val outlines =
                                  let
                                    fun collectG ([], _, _, acc) = acc
                                      | collectG ((g : FontShape.shaped_glyph) :: r, px, py, acc) =
                                          let
                                            val out = OpenTypeOutline.glyphOutline (#font g, #glyphId g)
                                            val upm = Real.fromInt (Int.max (1, #unitsPerEm (OpenType.metrics (#font g))))
                                            val s = #sizePt g / upm
                                            val mat = G.mul (G.translate (px + #xOffsetPt g, py - #yOffsetPt g), G.scale (s, ~s))
                                          in
                                            collectG (r, px + #xAdvancePt g, py - #yAdvancePt g,
                                                      acc @ transformContours (mat, #contours out))
                                          end
                                          handle OpenType.OpenTypeError _ =>
                                            collectG (r, px + #xAdvancePt g, py - #yAdvancePt g, acc)
                                  in
                                    collectG (gs, #x orig, #y orig, [])
                                  end
                              in
                                paintFillNode (outlines, Draw.NonZero, RpTransformed (mG, p))
                              end
                        val strokeNode =
                          case strokeRp of
                            RpNone => Draw.Empty
                          | _ =>
                              let
                                val outlines =
                                  let
                                    fun collectG ([], _, _, acc) = acc
                                      | collectG ((g : FontShape.shaped_glyph) :: r, px, py, acc) =
                                          let
                                            val out = OpenTypeOutline.glyphOutline (#font g, #glyphId g)
                                            val upm = Real.fromInt (Int.max (1, #unitsPerEm (OpenType.metrics (#font g))))
                                            val s = #sizePt g / upm
                                            val mat = G.mul (G.translate (px + #xOffsetPt g, py - #yOffsetPt g), G.scale (s, ~s))
                                          in
                                            collectG (r, px + #xAdvancePt g, py - #yAdvancePt g,
                                                      acc @ transformContours (mat, #contours out))
                                          end
                                          handle OpenType.OpenTypeError _ =>
                                            collectG (r, px + #xAdvancePt g, py - #yAdvancePt g, acc)
                                  in
                                    collectG (gs, #x orig, #y orig, [])
                                  end
                              in
                                paintStrokeNode (outlines, buildStrokeStyle (spSt, vpW, vpH), strokeRp)
                              end
                      in
                        combineGroup [fillNode, strokeNode]
                      end
                  end) placed

              val inner = combineGroup textNodes
            in
              wrapCommonEffects (#common trec, eff, st, inner, fn () => Draw.bounds inner,
                                 vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
            end
        end

      and lowerNode (node : Svg.node, st0 : inh_style, vpW : real, vpH : real,
                     useDepth : int, useStack : string list,
                     clipStack : string list, maskStack : string list,
                     patStack : string list) : Draw.node =
        let val () = bumpNode ()
        in
          case node of
            Svg.Defs _ => Draw.Empty
          | Svg.Symbol _ => Draw.Empty
          | Svg.LinearGradient _ => Draw.Empty
          | Svg.RadialGradient _ => Draw.Empty
          | Svg.Pattern _ => Draw.Empty
          | Svg.ClipPath _ => Draw.Empty
          | Svg.Mask _ => Draw.Empty
          | Svg.Marker _ => Draw.Empty
          | Svg.Filter _ => Draw.Empty
          | Svg.StyleSheet _ => Draw.Empty
          | Svg.Title _ => Draw.Empty
          | Svg.Desc _ => Draw.Empty
          | Svg.Metadata _ => Draw.Empty
          | Svg.View _ => Draw.Empty
          | Svg.Anim _ => Draw.Empty
          | Svg.ForeignObject _ => Draw.Empty
          | Svg.RawElement _ => Draw.Empty
          | Svg.Comment _ => Draw.Empty
          | Svg.PI _ => Draw.Empty

          | Svg.Group {common, children} =>
              let val eff = effectiveProps common
              in
                if #display eff = SOME "none" then Draw.Empty
                else
                  let
                    val st = inheritStyle (st0, eff, vpW, vpH, rootFontSz)
                    val kids =
                      List.map (fn c =>
                        lowerNode (c, st, vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack))
                        children
                    val inner = combineGroup kids
                  in
                    wrapCommonEffects (common, eff, st, inner, fn () => Draw.bounds inner,
                                       vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
                  end
              end

          | Svg.Anchor {common, children, ...} =>
              let val eff = effectiveProps common
              in
                if #display eff = SOME "none" then Draw.Empty
                else
                  let
                    val st = inheritStyle (st0, eff, vpW, vpH, rootFontSz)
                    val kids =
                      List.map (fn c =>
                        lowerNode (c, st, vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack))
                        children
                    val inner = combineGroup kids
                  in
                    wrapCommonEffects (common, eff, st, inner, fn () => Draw.bounds inner,
                                       vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
                  end
              end

          | Svg.Switch {common, children} =>
              let val eff = effectiveProps common
              in
                if #display eff = SOME "none" then Draw.Empty
                else
                  let
                    val st = inheritStyle (st0, eff, vpW, vpH, rootFontSz)
                    fun firstRenderable [] = Draw.Empty
                      | firstRenderable (c :: rest) =
                          let val n = lowerNode (c, st, vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
                          in case n of Draw.Empty => firstRenderable rest | _ => n end
                    val inner = firstRenderable children
                  in
                    wrapCommonEffects (common, eff, st, inner, fn () => Draw.bounds inner,
                                       vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
                  end
              end

          | Svg.SvgEl r =>
              let val eff = effectiveProps (#common r)
              in
                if #display eff = SOME "none" then Draw.Empty
                else
                  let
                    val st = inheritStyle (st0, eff, vpW, vpH, rootFontSz)
                    val fSz = #fontSizePx st
                    val nx = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, 0.0, #x r)
                    val ny = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 0.0, #y r)
                    val nw = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, vpW, #width r)
                    val nh = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, vpH, #height r)
                  in
                    if nw <= 0.0 orelse nh <= 0.0 then Draw.Empty
                    else
                      let
                        val (childVpW, childVpH, vbM) =
                          case #viewBox r of
                            SOME vb =>
                              let
                                val par = getOpt (#preserveAspectRatio r, {align = G.XMidYMid, meetOrSlice = G.Meet})
                                val m = G.viewBoxMatrix {
                                  viewBox = G.boxFromRect {x = #minX vb, y = #minY vb, width = #width vb, height = #height vb},
                                  viewport = G.boxFromRect {x = 0.0, y = 0.0, width = nw, height = nh},
                                  align = #align par, meetOrSlice = #meetOrSlice par
                                }
                              in (#width vb, #height vb, m) end
                          | NONE => (nw, nh, G.identity)
                        val kids =
                          List.map (fn c =>
                            lowerNode (c, st, childVpW, childVpH, useDepth, useStack, clipStack, maskStack, patStack))
                            (#children r)
                        val body0 = combineGroup kids
                        val body1 = if isIdentityMat vbM then body0 else Draw.Transform (vbM, body0)
                        val overflowVisible =
                          case #overflow eff of
                            SOME s => asciiLower (trimAscii s) = "visible"
                          | NONE => false
                        val body2 =
                          if overflowVisible then body1
                          else Draw.Clip {
                            contours = P.rect {minX = 0.0, minY = 0.0, maxX = nw, maxY = nh},
                            rule = Draw.NonZero,
                            child = body1
                          }
                        val body3 =
                          if Real.abs nx <= 1.0e~12 andalso Real.abs ny <= 1.0e~12 then body2
                          else Draw.translate (nx, ny) body2
                      in
                        wrapCommonEffects (#common r, eff, st, body3,
                                           fn () => G.Box {minX = nx, minY = ny, maxX = nx + nw, maxY = ny + nh},
                                           vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
                      end
                  end
              end

          | Svg.Use {href, x, y, width, height, common} =>
              let val eff = effectiveProps common
              in
                if #display eff = SOME "none" then Draw.Empty
                else
                  case extractLocalId href of
                    NONE => Draw.Empty
                  | SOME tid =>
                      if List.exists (fn s => s = tid) useStack orelse useDepth >= #maxUseDepth lim then
                        raise Svg.SvgError {
                          code = "USE-EXPANSION-LIMIT",
                          message = "cyclic or overly deep <use> reference: #" ^ tid
                        }
                      else
                        case mapFind (idMap, tid) of
                          NONE => Draw.Empty
                        | SOME target =>
                            let
                              val stBase = inheritStyle (st0, eff, vpW, vpH, rootFontSz)
                              val st = {
                                fill = #fill stBase, fillRule = #fillRule stBase, fillOpacity = #fillOpacity stBase,
                                stroke = #stroke stBase, strokeWidth = #strokeWidth stBase, strokeOpacity = #strokeOpacity stBase,
                                strokeLinecap = #strokeLinecap stBase, strokeLinejoin = #strokeLinejoin stBase,
                                strokeMiterlimit = #strokeMiterlimit stBase, strokeDasharray = #strokeDasharray stBase,
                                strokeDashoffset = #strokeDashoffset stBase, color = #color stBase,
                                visibility = #visibility stBase, colorInterp = #colorInterp stBase,
                                fontFamilies = #fontFamilies stBase, fontSizePx = #fontSizePx stBase,
                                fontWeight = #fontWeight stBase, fontSlant = #fontSlant stBase,
                                textAnchor = #textAnchor stBase, dominantBaseline = #dominantBaseline stBase,
                                paintOrder = #paintOrder stBase, clipRule = #clipRule stBase,
                                contextFill = SOME (#fill stBase), contextStroke = SOME (#stroke stBase)
                              }
                              val fSz = #fontSizePx st
                              val tx = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, 0.0, x)
                              val ty = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 0.0, y)
                              val instantiated =
                                case target of
                                  Svg.Symbol sym =>
                                    let
                                      val wOpt = case width of SOME _ => width | NONE => #width sym
                                      val hOpt = case height of SOME _ => height | NONE => #height sym
                                      val synSvg = Svg.SvgEl {
                                        x = NONE, y = NONE,
                                        width = wOpt, height = hOpt,
                                        viewBox = #viewBox sym,
                                        preserveAspectRatio = #preserveAspectRatio sym,
                                        common = #common sym,
                                        children = #children sym
                                      }
                                    in
                                      lowerNode (synSvg, st, vpW, vpH, useDepth + 1, tid :: useStack,
                                                 clipStack, maskStack, patStack)
                                    end
                                | Svg.SvgEl sr =>
                                    let
                                      val synSvg = Svg.SvgEl {
                                        x = #x sr, y = #y sr,
                                        width = (case width of SOME _ => width | NONE => #width sr),
                                        height = (case height of SOME _ => height | NONE => #height sr),
                                        viewBox = #viewBox sr,
                                        preserveAspectRatio = #preserveAspectRatio sr,
                                        common = #common sr,
                                        children = #children sr
                                      }
                                    in
                                      lowerNode (synSvg, st, vpW, vpH, useDepth + 1, tid :: useStack,
                                                 clipStack, maskStack, patStack)
                                    end
                                | _ =>
                                    lowerNode (target, st, vpW, vpH, useDepth + 1, tid :: useStack,
                                               clipStack, maskStack, patStack)
                              val shifted =
                                if Real.abs tx <= 1.0e~12 andalso Real.abs ty <= 1.0e~12 then instantiated
                                else Draw.translate (tx, ty) instantiated
                            in
                              wrapCommonEffects (common, eff, st, shifted, fn () => Draw.bounds shifted,
                                                 vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
                            end
              end

          | Svg.Shape {shape, common, ...} =>
              let val eff = effectiveProps common
              in
                if #display eff = SOME "none" then Draw.Empty
                else
                  let
                    val st = inheritStyle (st0, eff, vpW, vpH, rootFontSz)
                  in
                    if #visibility st <> SvgStyle.Visible then Draw.Empty
                    else
                      let
                        val contours = shapeToContours (shape, vpW, vpH, #fontSizePx st, rootFontSz)
                      in
                        if List.null contours then Draw.Empty
                        else
                          let
                            val bb = contoursBBox contours
                            val isLineOnly = case shape of Svg.Line _ => true | _ => false
                            val fillRp =
                              if isLineOnly then RpNone
                              else resolvePaint (#fill st, #fillOpacity st, st, bb, vpW, vpH, useDepth, useStack, patStack)
                            val strokeRp =
                              resolvePaint (#stroke st, #strokeOpacity st, st, bb, vpW, vpH, useDepth, useStack, patStack)
                            val strokeSt = buildStrokeStyle (st, vpW, vpH)
                            val markerNodes =
                              lowerMarkers (eff, st, contours, #widthPt strokeSt, vpW, vpH,
                                            useDepth, useStack, clipStack, maskStack, patStack)

                            val inner =
                              case (#paintOrder st, fillRp, strokeRp, markerNodes) of
                                ([SvgStyle.StepFill, SvgStyle.StepStroke, SvgStyle.StepMarkers],
                                 RpDirect fp, RpDirect sp, []) =>
                                  if #widthPt strokeSt > 1.0e~9 then
                                    Draw.FillAndStroke {
                                      contours = contours,
                                      rule = #fillRule st,
                                      fill = fp,
                                      style = strokeSt,
                                      stroke = sp
                                    }
                                  else
                                    Draw.Fill {contours = contours, rule = #fillRule st, paint = fp}
                              | _ =>
                                  let
                                    fun emitStep SvgStyle.StepFill = [paintFillNode (contours, #fillRule st, fillRp)]
                                      | emitStep SvgStyle.StepStroke = [paintStrokeNode (contours, strokeSt, strokeRp)]
                                      | emitStep SvgStyle.StepMarkers = markerNodes
                                    val steps =
                                      if List.null (#paintOrder st) then
                                        [SvgStyle.StepFill, SvgStyle.StepStroke, SvgStyle.StepMarkers]
                                      else #paintOrder st
                                  in
                                    combineGroup (List.concat (List.map emitStep steps))
                                  end
                          in
                            wrapCommonEffects (common, eff, st, inner, fn () => bb,
                                               vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
                          end
                      end
                  end
              end

          | Svg.Text trec =>
              lowerText (trec, st0, vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)

          | Svg.Image {href, x, y, width, height, preserveAspectRatio, common} =>
              let val eff = effectiveProps common
              in
                if #display eff = SOME "none" then Draw.Empty
                else
                  let val st = inheritStyle (st0, eff, vpW, vpH, rootFontSz)
                  in
                    if #visibility st <> SvgStyle.Visible then Draw.Empty
                    else
                      case Option.mapPartial decodeDataUriImage href of
                        NONE => Draw.Empty
                      | SOME img =>
                          let
                            val fSz = #fontSizePx st
                            val ix = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, 0.0, x)
                            val iy = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, 0.0, y)
                            val iw = resolveLen (vpW, vpH, fSz, rootFontSz, vpW, Real.fromInt (Image.width img), width)
                            val ih = resolveLen (vpW, vpH, fSz, rootFontSz, vpH, Real.fromInt (Image.height img), height)
                          in
                            if iw <= 0.0 orelse ih <= 0.0 then Draw.Empty
                            else
                              let
                                val par = getOpt (preserveAspectRatio, {align = G.XMidYMid, meetOrSlice = G.Meet})
                                val natW = Real.fromInt (Image.width img)
                                val natH = Real.fromInt (Image.height img)
                                val destBox = {minX = ix, minY = iy, maxX = ix + iw, maxY = iy + ih}
                                val rNode =
                                  if #align par = G.AlignNone then
                                    Draw.Raster {image = img, dest = destBox, bilinear = true}
                                  else
                                    let
                                      val m = G.viewBoxMatrix {
                                        viewBox = {minX = 0.0, minY = 0.0, maxX = natW, maxY = natH},
                                        viewport = destBox,
                                        align = #align par,
                                        meetOrSlice = #meetOrSlice par
                                      }
                                      val p0 = G.applyPoint (m, G.origin)
                                      val p1 = G.applyPoint (m, G.pt (natW, natH))
                                      val placed = Draw.Raster {
                                        image = img,
                                        dest = {minX = #x p0, minY = #y p0, maxX = #x p1, maxY = #y p1},
                                        bilinear = true
                                      }
                                    in
                                      case #meetOrSlice par of
                                        G.Slice =>
                                          Draw.Clip {contours = P.rect destBox, rule = Draw.NonZero, child = placed}
                                      | G.Meet => placed
                                    end
                              in
                                wrapCommonEffects (common, eff, st, rNode, fn () => G.Box destBox,
                                                   vpW, vpH, useDepth, useStack, clipStack, maskStack, patStack)
                              end
                          end
                  end
              end
        end

      val (bgOpt, effectiveChildren) = extractBackground (#children root)

      val (childVpW, childVpH, rootVbMat) =
        case vbOpt of
          SOME vb =>
            let
              val par = getOpt (#preserveAspectRatio root, {align = G.XMidYMid, meetOrSlice = G.Meet})
              val m = G.viewBoxMatrix {
                viewBox = G.boxFromRect {x = #minX vb, y = #minY vb, width = #width vb, height = #height vb},
                viewport = G.boxFromRect {x = 0.0, y = 0.0, width = sceneW', height = sceneH'},
                align = #align par,
                meetOrSlice = #meetOrSlice par
              }
            in
              (#width vb, #height vb, m)
            end
        | NONE => (sceneW', sceneH', G.identity)

      val rootEff = effectiveProps (#common root)
      val loweredKids =
        if #display rootEff = SOME "none" then []
        else
          List.map (fn c =>
            lowerNode (c, rootStyle, childVpW, childVpH, 0, [], [], [], []))
            effectiveChildren

      val rootBody0 = combineGroup loweredKids
      val rootBody1 =
        if isIdentityMat rootVbMat then rootBody0
        else Draw.Transform (rootVbMat, rootBody0)
      val rootFinal =
        wrapCommonEffects (#common root, rootEff, rootStyle, rootBody1,
                           fn () => G.Box {minX = 0.0, minY = 0.0, maxX = sceneW', maxY = sceneH'},
                           sceneW', sceneH', 0, [], [], [], [])
    in
      {
        widthPt = sceneW',
        heightPt = sceneH',
        background = bgOpt,
        root = rootFinal
      }
    end

  fun toDraw (book : FontBook.t) (doc : Svg.document) : Draw.scene =
    toDrawWithLimits (book, defaultImportLimits) doc

  (* ---- SVG Export: Draw.scene -> Svg.document ---- *)

  fun pxLen (v : real) : CssValue.length =
    CssValue.DimLen (v, CssValue.Px)

  fun contoursToSvgPath (closeSubpaths : bool, contours : G.segment list list) : SvgPath.t =
    let
      fun segStart s =
        case s of
          G.SegLine (p0, _) => p0
        | G.SegQuad (p0, _, _) => p0
        | G.SegCubic (p0, _, _, _) => p0
        | G.SegArc a => #from a
      fun segEnd s =
        case s of
          G.SegLine (_, p1) => p1
        | G.SegQuad (_, _, p2) => p2
        | G.SegCubic (_, _, _, p3) => p3
        | G.SegArc a => #to a

      fun oneContour (segs : G.segment list) : SvgPath.cmd list =
        let
          val valid = List.filter isFiniteSeg segs
        in
          case valid of
            [] => []
          | first :: _ =>
              let
                val startPt = segStart first
                fun walk ([], _, acc) = List.rev acc
                  | walk (s :: rest, curPtOpt, acc) =
                      let
                        val sp = segStart s
                        val ep = segEnd s
                        val acc1 =
                          case curPtOpt of
                            NONE => SvgPath.MoveTo {rel = false, pt = sp} :: acc
                          | SOME cp =>
                              if G.dist (cp, sp) > 1.0e~6 then
                                SvgPath.MoveTo {rel = false, pt = sp} :: acc
                              else acc
                        val cmd =
                          case s of
                            G.SegLine (_, p1) => SvgPath.LineTo {rel = false, pt = p1}
                          | G.SegQuad (_, c, p2) => SvgPath.QuadTo {rel = false, c = c, pt = p2}
                          | G.SegCubic (_, c1, c2, p3) =>
                              SvgPath.CubicTo {rel = false, c1 = c1, c2 = c2, pt = p3}
                          | G.SegArc a =>
                              SvgPath.ArcTo {
                                rel = false,
                                rx = #rx a, ry = #ry a,
                                xAxisRotation = #xAxisRotationDeg a,
                                largeArc = #largeArc a,
                                sweep = #sweep a,
                                pt = #to a
                              }
                      in
                        walk (rest, SOME ep, cmd :: acc1)
                      end
                val cmds = walk (valid, NONE, [])
                val lastPt = segEnd (List.last valid)
              in
                if closeSubpaths andalso G.dist (startPt, lastPt) <= 1.0e~6 then
                  cmds @ [SvgPath.ClosePath]
                else cmds
              end
        end
    in
      List.concat (List.map oneContour contours)
    end

  fun sortGradientStops (stops : Draw.gradient_stop list) : (real * Color.t) list =
    let
      val pairs =
        List.mapPartial (fn {offset, color} =>
          if Real.isFinite offset then SOME (clamp01 offset, color) else NONE) stops
      fun insert (x as (ox, _), []) = [x]
        | insert (x as (ox, _), (y as (oy, _)) :: ys) =
            if ox <= oy then x :: y :: ys else y :: insert (x, ys)
    in
      List.foldl insert [] pairs
    end

  fun makeSvgStops (space : ColorPalette.interp_space, stops : Draw.gradient_stop list)
      : Svg.gradient_stop list * SvgStyle.color_interp option =
    let
      val sorted = sortGradientStops stops
      fun toSvgStop (off, col) : Svg.gradient_stop =
        let
          val a = Color.alpha col
          val rgb = Color.withAlpha 1.0 col
          val opOpt = if a < 1.0 - 1.0e~6 then SOME a else NONE
        in
          {offset = clamp01 off, color = SOME rgb, opacity = opOpt, common = Svg.emptyCommon}
        end
    in
      case sorted of
        [] => ([], NONE)
      | [s] => ([toSvgStop s], NONE)
      | _ =>
          (case space of
             ColorPalette.InterpSrgb =>
               (List.map toSvgStop sorted, NONE)
           | ColorPalette.InterpLinearRgb =>
               (List.map toSvgStop sorted, SOME SvgStyle.InterpLinearRgb)
           | _ =>
               (* Sample Oklab / Oklch ramps into 17 sRGB stops so SVG viewers match perceptual gradient *)
               let
                 val n = 17
                 val sampled =
                   List.tabulate (n, fn i =>
                     let val t = Real.fromInt i / Real.fromInt (n - 1)
                     in toSvgStop (t, ColorPalette.ramp space sorted t) end)
               in
                 (sampled, NONE)
               end)
    end

  fun setStyleColorInterp (ciOpt : SvgStyle.color_interp option) : Svg.common =
    case ciOpt of
      NONE => Svg.emptyCommon
    | SOME ci =>
        let
          val s = SvgStyle.empty
          val props : SvgStyle.props = {
            fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
            stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
            strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
            strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
            strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
            paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
            markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
            clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
            color = #color s, colorInterpolation = SOME ci,
            colorInterpolationFilters = #colorInterpolationFilters s,
            display = #display s, visibility = #visibility s, overflow = #overflow s,
            mixBlendMode = #mixBlendMode s, isolation = #isolation s,
            fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
            fontStyle = #fontStyle s, textAnchor = #textAnchor s,
            dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
            whiteSpace = #whiteSpace s, customDecls = #customDecls s
          }
        in
          {
            id = NONE, classes = [], lang = NONE, tabindex = NONE,
            transform = [], style = props, inlineStyle = [],
            ariaLabel = NONE, role = NONE, dataAttrs = [], extraAttrs = []
          }
        end

  fun withIdCommon (idStr : string, c : Svg.common) : Svg.common = {
    id = SOME idStr, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
    transform = #transform c, style = #style c, inlineStyle = #inlineStyle c,
    ariaLabel = #ariaLabel c, role = #role c, dataAttrs = #dataAttrs c, extraAttrs = #extraAttrs c
  }

  fun withInlineStyle (cssText : string, c : Svg.common) : Svg.common = {
    id = #id c, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
    transform = #transform c, style = #style c,
    inlineStyle = #inlineStyle c @ CssSyntax.parseDeclarations cssText,
    ariaLabel = #ariaLabel c, role = #role c, dataAttrs = #dataAttrs c, extraAttrs = #extraAttrs c
  }

  fun fromDraw (sc : Draw.scene) : Svg.document =
    let
      val w = if Real.isFinite (#widthPt sc) andalso #widthPt sc > 0.0 then #widthPt sc else 1.0
      val h = if Real.isFinite (#heightPt sc) andalso #heightPt sc > 0.0 then #heightPt sc else 1.0

      val defsRef : SvgBuild.defs_builder ref = ref SvgBuild.emptyDefs

      fun registerDef (prefix : string, mk : string -> Svg.node) : string =
        let val (idStr, b') = SvgBuild.addDef prefix mk (!defsRef)
        in defsRef := b'; idStr end

      val tagBuckets : (int * int) list array = Array.array (256, [])
      fun allocTagId (id : int) : string =
        let
          val base =
            if id >= 0 then "tag-" ^ Int.toString id
            else "tag-n" ^ Int.toString (~id)
          val b = Word.toInt (Word.andb (Word.fromInt id, 0wxFF))
          val bucket = Array.sub (tagBuckets, b)
          fun bump [] = (1, [(id, 1)])
            | bump ((k, n) :: rest) =
                if k = id then (n + 1, (k, n + 1) :: rest)
                else
                  let val (c, rest') = bump rest
                  in (c, (k, n) :: rest') end
          val (count, bucket') = bump bucket
          val () = Array.update (tagBuckets, b, bucket')
        in
          if count = 1 then base else base ^ "-" ^ Int.toString count
        end

      fun emitPaint (p : Draw.paint) : SvgStyle.paint =
        case p of
          Draw.Solid col => SvgStyle.PaintColor col
        | Draw.LinearGradient {p0, p1, space, stops} =>
            if not (isFinitePt p0 andalso isFinitePt p1) then SvgStyle.PaintNone
            else
              let
                val (svgStops, ciOpt) = makeSvgStops (space, stops)
              in
                if List.null svgStops then SvgStyle.PaintNone
                else
                  let
                    val gid = registerDef ("lg", fn idStr =>
                      Svg.LinearGradient {
                        x1 = SOME (pxLen (#x p0)),
                        y1 = SOME (pxLen (#y p0)),
                        x2 = SOME (pxLen (#x p1)),
                        y2 = SOME (pxLen (#y p1)),
                        gradientUnits = SOME Svg.UserSpaceOnUse,
                        gradientTransform = [],
                        spreadMethod = SOME Svg.Pad,
                        href = NONE,
                        common = withIdCommon (idStr, setStyleColorInterp ciOpt),
                        stops = svgStops
                      })
                  in
                    SvgStyle.PaintServer {iri = "#" ^ gid, fallback = NONE}
                  end
              end
        | Draw.RadialGradient {center, focal, radius, space, stops} =>
            if not (isFinitePt center andalso isFinitePt focal andalso Real.isFinite radius)
               orelse radius <= 0.0 then SvgStyle.PaintNone
            else
              let
                val (svgStops, ciOpt) = makeSvgStops (space, stops)
              in
                if List.null svgStops then SvgStyle.PaintNone
                else
                  let
                    val gid = registerDef ("rg", fn idStr =>
                      Svg.RadialGradient {
                        cx = SOME (pxLen (#x center)),
                        cy = SOME (pxLen (#y center)),
                        r = SOME (pxLen radius),
                        fx = SOME (pxLen (#x focal)),
                        fy = SOME (pxLen (#y focal)),
                        fr = NONE,
                        gradientUnits = SOME Svg.UserSpaceOnUse,
                        gradientTransform = [],
                        spreadMethod = SOME Svg.Pad,
                        href = NONE,
                        common = withIdCommon (idStr, setStyleColorInterp ciOpt),
                        stops = svgStops
                      })
                  in
                    SvgStyle.PaintServer {iri = "#" ^ gid, fallback = NONE}
                  end
              end
        | Draw.ImagePattern {image, transform, ...} =>
            let
              val iw = Real.fromInt (Image.width image)
              val ih = Real.fromInt (Image.height image)
              val dataUri = "data:image/png;base64," ^ b64Encode (encodeImageToPng image)
              val patTr =
                if isFiniteMat transform andalso not (isIdentityMat transform) then
                  [SvgTransform.Matrix transform]
                else []
              val pid = registerDef ("pat", fn idStr =>
                Svg.Pattern {
                  x = SOME (pxLen 0.0), y = SOME (pxLen 0.0),
                  width = SOME (pxLen iw), height = SOME (pxLen ih),
                  viewBox = NONE, preserveAspectRatio = NONE,
                  patternUnits = SOME Svg.UserSpaceOnUse,
                  patternContentUnits = SOME Svg.UserSpaceOnUse,
                  patternTransform = patTr,
                  href = NONE,
                  common = withIdCommon (idStr, Svg.emptyCommon),
                  children = [
                    Svg.Image {
                      href = SOME dataUri,
                      x = SOME (pxLen 0.0), y = SOME (pxLen 0.0),
                      width = SOME (pxLen iw), height = SOME (pxLen ih),
                      preserveAspectRatio = SOME {align = G.AlignNone, meetOrSlice = G.Meet},
                      common = Svg.emptyCommon
                    }
                  ]
                })
            in
              SvgStyle.PaintServer {iri = "#" ^ pid, fallback = NONE}
            end

      fun svgFillRule Draw.NonZero = SvgStyle.NonZero
        | svgFillRule Draw.EvenOdd = SvgStyle.EvenOdd

      fun strokeMods (style : P.stroke_style, sp : SvgStyle.paint) : SvgBuild.mod_fn list =
        let
          val base = [
            SvgBuild.stroke sp,
            SvgBuild.strokeWidth (if Real.isFinite (#widthPt style) andalso #widthPt style > 0.0 then #widthPt style else 0.0),
            SvgBuild.linecap (case #cap style of
              P.CapButt => SvgStyle.Butt
            | P.CapRound => SvgStyle.RoundCap
            | P.CapSquare => SvgStyle.SquareCap),
            SvgBuild.linejoin (case #join style of
              P.JoinMiter _ => SvgStyle.Miter
            | P.JoinRound => SvgStyle.RoundJoin
            | P.JoinBevel => SvgStyle.Bevel)
          ]
          val miterMod =
            case #join style of
              P.JoinMiter lim =>
                if Real.isFinite lim andalso lim >= 1.0 andalso Real.abs (lim - 4.0) > 1.0e~6 then
                  [fn c =>
                     let val s = #style c
                     in {
                       id = #id c, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
                       transform = #transform c,
                       style = {
                         fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
                         stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
                         strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
                         strokeMiterlimit = SOME lim, strokeDasharray = #strokeDasharray s,
                         strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
                         paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
                         markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
                         clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
                         color = #color s, colorInterpolation = #colorInterpolation s,
                         colorInterpolationFilters = #colorInterpolationFilters s,
                         display = #display s, visibility = #visibility s, overflow = #overflow s,
                         mixBlendMode = #mixBlendMode s, isolation = #isolation s,
                         fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
                         fontStyle = #fontStyle s, textAnchor = #textAnchor s,
                         dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
                         whiteSpace = #whiteSpace s, customDecls = #customDecls s
                       },
                       inlineStyle = #inlineStyle c, ariaLabel = #ariaLabel c,
                       role = #role c, dataAttrs = #dataAttrs c, extraAttrs = #extraAttrs c
                     } end]
                else []
            | _ => []
          val dashMods =
            let
              val validDashes = List.filter (fn d => Real.isFinite d andalso d >= 0.0) (#dash style)
            in
              if List.null validDashes then []
              else
                let
                  val dOff =
                    if Real.isFinite (#dashOffset style) andalso Real.abs (#dashOffset style) > 1.0e~9 then
                      [SvgBuild.dashOffset (#dashOffset style)]
                    else []
                in
                  SvgBuild.dash validDashes :: dOff
                end
            end
        in
          base @ miterMod @ dashMods
        end

      fun glyphContoursAt (font : OpenType.font, gid : int, sizePt : real, gx : real, gy : real)
          : G.segment list list =
        let
          val upm = Real.fromInt (Int.max (1, #unitsPerEm (OpenType.metrics font)))
          val s = sizePt / upm
          val out = OpenTypeOutline.glyphOutline (font, gid)
          val m = G.mul (G.translate (gx, gy), G.scale (s, ~s))
        in
          transformContours (m, #contours out)
        end
        handle OpenType.OpenTypeError _ => []

      fun emitNode (depth : int, n : Draw.node) : Svg.node list =
        if depth > 256 then []
        else
          case n of
            Draw.Empty => []
          | Draw.Fill {contours, rule, paint} =>
              let val d = contoursToSvgPath (true, contours)
              in
                if List.null d then []
                else
                  let
                    val fp = emitPaint paint
                    val mods =
                      [SvgBuild.fill fp, SvgBuild.stroke SvgStyle.PaintNone]
                      @ (case rule of Draw.EvenOdd => [SvgBuild.fillRule SvgStyle.EvenOdd] | Draw.NonZero => [])
                  in
                    [SvgBuild.path mods d]
                  end
              end
          | Draw.Stroke {contours, style, paint} =>
              let val d = contoursToSvgPath (false, contours)
              in
                if List.null d orelse not (Real.isFinite (#widthPt style)) orelse #widthPt style <= 0.0 then []
                else
                  let val sp = emitPaint paint
                  in [SvgBuild.path (SvgBuild.noFill :: strokeMods (style, sp)) d] end
              end
          | Draw.FillAndStroke {contours, rule, fill, style, stroke} =>
              let val d = contoursToSvgPath (true, contours)
              in
                if List.null d then []
                else
                  let
                    val fp = emitPaint fill
                    val sp = emitPaint stroke
                    val ruleMods =
                      case rule of Draw.EvenOdd => [SvgBuild.fillRule SvgStyle.EvenOdd] | Draw.NonZero => []
                    val stMods =
                      if Real.isFinite (#widthPt style) andalso #widthPt style > 0.0 then
                        strokeMods (style, sp)
                      else [SvgBuild.stroke SvgStyle.PaintNone]
                  in
                    [SvgBuild.path (SvgBuild.fill fp :: ruleMods @ stMods) d]
                  end
              end
          | Draw.GlyphRun {origin, glyphs, paint} =>
              if not (isFinitePt origin) then []
              else
                let
                  fun collect ([], _, _, acc) = acc
                    | collect ((g : FontShape.shaped_glyph) :: rest, px, py, acc) =
                        let
                          val cs = glyphContoursAt (#font g, #glyphId g, #sizePt g,
                                                    px + #xOffsetPt g, py - #yOffsetPt g)
                        in
                          collect (rest, px + #xAdvancePt g, py - #yAdvancePt g, acc @ cs)
                        end
                  val allCs = collect (glyphs, #x origin, #y origin, [])
                  val d = contoursToSvgPath (true, allCs)
                in
                  if List.null d then []
                  else [SvgBuild.path [SvgBuild.fill (emitPaint paint), SvgBuild.stroke SvgStyle.PaintNone] d]
                end
          | Draw.Paragraph {origin, paragraph, paint} =>
              if not (isFinitePt origin) then []
              else
                let
                  val ox = #x origin
                  val oy = #y origin
                  fun lineCs (ln : FontLayout.line) =
                    let
                      val baseY = oy + #baselineYPt ln
                      val gCs =
                        List.concat (List.map (fn (g : FontLayout.positioned_glyph) =>
                          glyphContoursAt (#font g, #glyphId g, #sizePt g, ox + #xPt g, baseY - #yPt g))
                          (#glyphs ln))
                      val rCs =
                        List.concat (List.map (fn (r : FontLayout.rule_box) =>
                          if #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then []
                          else
                            let val x0 = ox + #xPt r; val y1 = baseY - #yPt r
                            in P.rect {minX = x0, minY = y1 - #heightPt r, maxX = x0 + #widthPt r, maxY = y1} end)
                          (#rules ln))
                    in gCs @ rCs end
                  val allCs = List.concat (List.map lineCs (#lines paragraph))
                  val d = contoursToSvgPath (true, allCs)
                in
                  if List.null d then []
                  else [SvgBuild.path [SvgBuild.fill (emitPaint paint), SvgBuild.stroke SvgStyle.PaintNone] d]
                end
          | Draw.Math {origin, mathBox, paint} =>
              if not (isFinitePt origin) then []
              else
                let
                  val outlines = FontMath.toOutlinesPt mathBox
                  val toDown = G.mul (G.translate (#x origin, #y origin), G.scale (1.0, ~1.0))
                  val allCs = transformContours (toDown, outlines)
                  val d = contoursToSvgPath (true, allCs)
                in
                  if List.null d then []
                  else [SvgBuild.path [SvgBuild.fill (emitPaint paint), SvgBuild.stroke SvgStyle.PaintNone] d]
                end
          | Draw.Raster {image, dest, ...} =>
              if not (Real.isFinite (#minX dest) andalso Real.isFinite (#minY dest)
                      andalso Real.isFinite (#maxX dest) andalso Real.isFinite (#maxY dest)) then []
              else
                let
                  val x0 = Real.min (#minX dest, #maxX dest)
                  val y0 = Real.min (#minY dest, #maxY dest)
                  val dw = Real.max (#minX dest, #maxX dest) - x0
                  val dh = Real.max (#minY dest, #maxY dest) - y0
                in
                  if dw <= 1.0e~9 orelse dh <= 1.0e~9 then []
                  else
                    let
                      val dataUri = "data:image/png;base64," ^ b64Encode (encodeImageToPng image)
                    in
                      [Svg.Image {
                        href = SOME dataUri,
                        x = SOME (pxLen x0), y = SOME (pxLen y0),
                        width = SOME (pxLen dw), height = SOME (pxLen dh),
                        preserveAspectRatio = SOME {align = G.AlignNone, meetOrSlice = G.Meet},
                        common = Svg.emptyCommon
                      }]
                    end
                end
          | Draw.Tagged {id, role, child} =>
              let
                val kids = emitNode (depth + 1, child)
              in
                if List.null kids then []
                else
                  let
                    val idStr = allocTagId id
                    val mods =
                      [SvgBuild.id idStr, SvgBuild.data ("rune-tag-id", SvgNum.formatInt id)]
                      @ (if String.size role > 0 then [SvgBuild.role role] else [])
                  in
                    [SvgBuild.g mods kids]
                  end
              end
          | Draw.Group ns =>
              let val kids = List.concat (List.map (fn c => emitNode (depth + 1, c)) ns)
              in
                case kids of
                  [] => []
                | [single] => [single]
                | many => [SvgBuild.g [] many]
              end
          | Draw.Transform (m, child) =>
              if not (isFiniteMat m) then []
              else
                let val kids = emitNode (depth + 1, child)
                in
                  if List.null kids then []
                  else if isIdentityMat m then kids
                  else [SvgBuild.g [SvgBuild.matrix m] kids]
                end
          | Draw.Clip {contours, rule, child} =>
              let
                val d = contoursToSvgPath (true, contours)
                val kids = emitNode (depth + 1, child)
              in
                if List.null d orelse List.null kids then []
                else
                  let
                    val clipRuleMod =
                      case rule of
                        Draw.EvenOdd =>
                          [fn c => withInlineStyle ("clip-rule: evenodd", c)]
                      | Draw.NonZero => []
                    val cid = registerDef ("clip", fn idStr =>
                      Svg.ClipPath {
                        clipPathUnits = SOME Svg.UserSpaceOnUse,
                        common = withIdCommon (idStr, Svg.emptyCommon),
                        children = [SvgBuild.path clipRuleMod d]
                      })
                  in
                    [SvgBuild.g [SvgBuild.clipPath cid] kids]
                  end
              end
          | Draw.Mask {mode, mask, child} =>
              let
                val maskKids = emitNode (depth + 1, mask)
                val childKids = emitNode (depth + 1, child)
              in
                if List.null maskKids orelse List.null childKids then []
                else
                  let
                    val (mt, mtCss) =
                      case mode of
                        Draw.MaskAlpha => (Svg.MaskAlpha, "mask-type: alpha")
                      | Draw.MaskLuminance => (Svg.MaskLuminance, "mask-type: luminance")
                    val mid = registerDef ("mask", fn idStr =>
                      Svg.Mask {
                        x = NONE, y = NONE, width = NONE, height = NONE,
                        maskUnits = SOME Svg.UserSpaceOnUse,
                        maskContentUnits = SOME Svg.UserSpaceOnUse,
                        maskType = SOME mt,
                        common = withInlineStyle (mtCss, withIdCommon (idStr, Svg.emptyCommon)),
                        children = maskKids
                      })
                  in
                    [SvgBuild.g [SvgBuild.mask mid] childKids]
                  end
              end
          | Draw.Opacity (alpha, child) =>
              if not (Real.isFinite alpha) orelse alpha <= 1.0e~9 then []
              else
                let val kids = emitNode (depth + 1, child)
                in
                  if List.null kids then []
                  else if alpha >= 1.0 - 1.0e~9 then kids
                  else [SvgBuild.g [SvgBuild.opacity (clamp01 alpha)] kids]
                end
          | Draw.Blend (mode, child) =>
              let val kids = emitNode (depth + 1, child)
              in
                if List.null kids then []
                else
                  case mode of
                    Draw.SrcOver => kids
                  | _ =>
                      let
                        val bmStr =
                          case mode of
                            Draw.SrcOver => "normal"
                          | Draw.Multiply => "multiply"
                          | Draw.Screen => "screen"
                          | Draw.Overlay => "overlay"
                          | Draw.Darken => "darken"
                          | Draw.Lighten => "lighten"
                        val modFn : SvgBuild.mod_fn = fn c =>
                          withInlineStyle ("mix-blend-mode: " ^ bmStr, c)
                      in
                        [SvgBuild.g [modFn] kids]
                      end
              end

      val bgNodes =
        case #background sc of
          NONE => []
        | SOME bg =>
            [SvgBuild.rect [
               SvgBuild.fillColor bg,
               SvgBuild.stroke SvgStyle.PaintNone,
               SvgBuild.data ("rune-background", "true")
             ] {x = 0.0, y = 0.0, width = w, height = h}]

      val bodyNodes = emitNode (0, #root sc)
    in
      SvgBuild.buildDoc
        {
          width = SOME w,
          height = SOME h,
          viewBox = {minX = 0.0, minY = 0.0, width = w, height = h}
        }
        (!defsRef)
        (bgNodes @ bodyNodes)
    end

  fun rasterize (book : FontBook.t, opts : DrawRaster.options) (doc : Svg.document) : Image.t =
    DrawRaster.rasterize (book, opts) (toDraw book doc)
end
