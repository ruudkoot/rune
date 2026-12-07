(* Deterministic ICC.1:2022-05 (v4.4.0.0) canonical profile builders for sRGB,
   Linear sRGB, Display P3, Adobe RGB (1998), and sGray, with Bradford D65->D50
   chromatic adaptation, ITU-T H.273 cicp tags, and RFC 1321 MD5 Profile IDs. *)
structure IccStandard =
struct
  (* Build a complete 4-byte-aligned ICC v4.4.0.0 profile with deduplicated
     identical tag payloads and a valid RFC 1321 MD5 Profile ID. *)
  fun buildV4Profile {
        deviceClass : string,
        dataSpace : string,
        pcs : string,
        intent : int,
        tags : (string * Word8Vector.vector) list
      } : Word8Vector.vector =
    let
      val tagCount = List.length tags
      val dataStart = 132 + 12 * tagCount

      fun vecEq (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
        let
          val na = Word8Vector.length a
        in
          na = Word8Vector.length b andalso
          let
            fun go i =
              i >= na orelse (Word8Vector.sub (a, i) = Word8Vector.sub (b, i)
                              andalso go (i + 1))
          in
            go 0
          end
        end

      fun findPayload (payload, []) = NONE
        | findPayload (payload, (p, off, sz) :: rest) =
            if vecEq (payload, p) then SOME (off, sz)
            else findPayload (payload, rest)

      fun layout ([], curOff, placed, entriesRev, chunksRev) =
            (curOff, List.rev entriesRev, List.rev chunksRev)
        | layout ((sig4, payload) :: rest, curOff, placed, entriesRev, chunksRev) =
            (case findPayload (payload, placed) of
               SOME (off, sz) =>
                 layout (rest, curOff, placed,
                         (sig4, off, sz) :: entriesRev, chunksRev)
             | NONE =>
                 let
                   val sz = Word8Vector.length payload
                   val padded = IccBin.pad4Vec payload
                   val nextOff = curOff + Word8Vector.length padded
                 in
                   layout (rest, nextOff, (payload, curOff, sz) :: placed,
                           (sig4, curOff, sz) :: entriesRev,
                           padded :: chunksRev)
                 end)

      val (totalSize, entries, dataChunks) = layout (tags, dataStart, [], [], [])

      fun makeHeader (profId : Word8Vector.vector) : Word8Vector.vector =
        Word8Vector.concat [
          IccBin.be32 totalSize,                 (* 0..3: profile size *)
          IccBin.zeros 4,                        (* 4..7: preferred CMM *)
          Word8Vector.fromList [0w4, 0wx40, 0w0, 0w0], (* 8..11: v4.4.0.0 *)
          IccBin.encFourCC deviceClass,          (* 12..15: device class *)
          IccBin.encFourCC dataSpace,            (* 16..19: data color space *)
          IccBin.encFourCC pcs,                  (* 20..23: PCS *)
          IccBin.be16 2022, IccBin.be16 5, IccBin.be16 1, (* 24..29: 2022-05-01 *)
          IccBin.be16 0, IccBin.be16 0, IccBin.be16 0,    (* 30..35: 00:00:00 *)
          IccBin.encFourCC "acsp",               (* 36..39: signature *)
          IccBin.zeros 4,                        (* 40..43: platform *)
          IccBin.zeros 4,                        (* 44..47: flags *)
          IccBin.zeros 4,                        (* 48..51: manufacturer *)
          IccBin.zeros 4,                        (* 52..55: model *)
          IccBin.zeros 8,                        (* 56..63: device attributes *)
          IccBin.be32 intent,                    (* 64..67: rendering intent *)
          IccBin.encS15Fixed16 IccBin.d50X,      (* 68..71: PCS illuminant X *)
          IccBin.encS15Fixed16 IccBin.d50Y,      (* 72..75: PCS illuminant Y *)
          IccBin.encS15Fixed16 IccBin.d50Z,      (* 76..79: PCS illuminant Z *)
          IccBin.encFourCC "RUNE",               (* 80..83: creator *)
          profId,                                (* 84..99: MD5 profile ID *)
          IccBin.zeros 28                        (* 100..127: reserved *)
        ]

      val tagTable =
        Word8Vector.concat (
          IccBin.be32 tagCount ::
          List.map (fn (sig4, off, sz) =>
            Word8Vector.concat [IccBin.encFourCC sig4, IccBin.be32 off, IccBin.be32 sz])
            entries)

      val body = Word8Vector.concat (tagTable :: dataChunks)
      val draft = Word8Vector.concat [makeHeader (IccBin.zeros 16), body]
      val md5Id = IccMd5.computeProfileId draft
    in
      Word8Vector.concat [makeHeader md5Id, body]
    end

  (* D65 (0.3127, 0.3290) -> ICC D50 Bradford chromatic adaptation matrix. *)
  val d65W = IccBin.xyToXyz (0.3127, 0.3290)
  val chadD65ToD50 : real vector =
    IccBin.bradfordMatrix (d65W, (IccBin.d50X, IccBin.d50Y, IccBin.d50Z))

  (* Quantize a 3x3 D50 RGB-to-XYZ matrix to s15Fixed16 ticks so each row sums
     exactly to the ICC D50 PCS illuminant (0xF6D6, 0x10000, 0xD32D). *)
  fun exactD50Columns (m : real vector) : IccBin.xyz * IccBin.xyz * IccBin.xyz =
    let
      fun adjustRow (a, b, c, targetTicks) =
        let
          val qa = Real.round (a * 65536.0)
          val qb = Real.round (b * 65536.0)
          val qc = Real.round (c * 65536.0)
          val diff = targetTicks - (qa + qb + qc)
          val (qa', qb', qc') =
            if Int.abs qa >= Int.abs qb andalso Int.abs qa >= Int.abs qc then
              (qa + diff, qb, qc)
            else if Int.abs qb >= Int.abs qc then
              (qa, qb + diff, qc)
            else
              (qa, qb, qc + diff)
        in
          (Real.fromInt qa' / 65536.0,
           Real.fromInt qb' / 65536.0,
           Real.fromInt qc' / 65536.0)
        end
      val (rx, gx, bx) =
        adjustRow (Vector.sub (m, 0), Vector.sub (m, 1), Vector.sub (m, 2), 63190)
      val (ry, gy, by) =
        adjustRow (Vector.sub (m, 3), Vector.sub (m, 4), Vector.sub (m, 5), 65536)
      val (rz, gz, bz) =
        adjustRow (Vector.sub (m, 6), Vector.sub (m, 7), Vector.sub (m, 8), 54061)
    in
      ({x = rx, y = ry, z = rz},
       {x = gx, y = gy, z = gz},
       {x = bx, y = by, z = bz})
    end

  (* IEC 61966-2-1 sRGB parametricCurveType function 3:
     g = 2.4, a = 1/1.055, b = 0.055/1.055, c = 1/12.92, d = 0.04045. *)
  val srgbParaTag : Word8Vector.vector =
    IccBin.encodePara (3, [2.4, 1.0 / 1.055, 0.055 / 1.055, 1.0 / 12.92, 0.04045])

  val linearParaTag : Word8Vector.vector =
    IccBin.encodePara (0, [1.0])

  (* Exact Adobe RGB (1998) gamma 563 / 256 = 2.19921875. *)
  val adobeParaTag : Word8Vector.vector =
    IccBin.encodePara (0, [563.0 / 256.0])

  val wtptTag : Word8Vector.vector = IccBin.encodeXyz IccBin.d50
  val chadTag : Word8Vector.vector = IccBin.encodeSf32 chadD65ToD50
  val cprtTag : Word8Vector.vector = IccBin.encodeMlucAscii "Public Domain"

  fun buildRgbProfile {
        desc : string,
        prims : {rx : real, ry : real, gx : real, gy : real,
                 bx : real, by : real, wx : real, wy : real},
        trcTag : Word8Vector.vector,
        cicpOpt : IccBin.cicp_info option
      } : Word8Vector.vector =
    let
      val (rXyz, gXyz, bXyz) = exactD50Columns (IccBin.rgbPrimariesToD50 prims)
      val baseTags = [
        ("desc", IccBin.encodeMlucAscii desc),
        ("cprt", cprtTag),
        ("wtpt", wtptTag),
        ("chad", chadTag),
        ("rXYZ", IccBin.encodeXyz rXyz),
        ("gXYZ", IccBin.encodeXyz gXyz),
        ("bXYZ", IccBin.encodeXyz bXyz),
        ("rTRC", trcTag),
        ("gTRC", trcTag),
        ("bTRC", trcTag)
      ]
      val allTags =
        case cicpOpt of
          NONE => baseTags
        | SOME c => baseTags @ [("cicp", IccBin.encodeCicp c)]
    in
      buildV4Profile {
        deviceClass = "mntr",
        dataSpace = "RGB ",
        pcs = "XYZ ",
        intent = 0,
        tags = allTags
      }
    end

  val srgbBytesCache : Word8Vector.vector =
    buildRgbProfile {
      desc = "sRGB IEC61966-2-1",
      prims = {rx = 0.64, ry = 0.33, gx = 0.30, gy = 0.60,
               bx = 0.15, by = 0.06, wx = 0.3127, wy = 0.3290},
      trcTag = srgbParaTag,
      cicpOpt = SOME {primaries = 1, transfer = 13, matrix = 0, fullRange = true}
    }

  val linearSrgbBytesCache : Word8Vector.vector =
    buildRgbProfile {
      desc = "Linear sRGB",
      prims = {rx = 0.64, ry = 0.33, gx = 0.30, gy = 0.60,
               bx = 0.15, by = 0.06, wx = 0.3127, wy = 0.3290},
      trcTag = linearParaTag,
      cicpOpt = SOME {primaries = 1, transfer = 8, matrix = 0, fullRange = true}
    }

  val displayP3BytesCache : Word8Vector.vector =
    buildRgbProfile {
      desc = "Display P3",
      prims = {rx = 0.68, ry = 0.32, gx = 0.265, gy = 0.69,
               bx = 0.15, by = 0.06, wx = 0.3127, wy = 0.3290},
      trcTag = srgbParaTag,
      cicpOpt = SOME {primaries = 12, transfer = 13, matrix = 0, fullRange = true}
    }

  val adobeRgb1998BytesCache : Word8Vector.vector =
    buildRgbProfile {
      desc = "Adobe RGB (1998)",
      prims = {rx = 0.64, ry = 0.33, gx = 0.21, gy = 0.71,
               bx = 0.15, by = 0.06, wx = 0.3127, wy = 0.3290},
      trcTag = adobeParaTag,
      cicpOpt = NONE
    }

  val sgrayBytesCache : Word8Vector.vector =
    buildV4Profile {
      deviceClass = "mntr",
      dataSpace = "GRAY",
      pcs = "XYZ ",
      intent = 0,
      tags = [
        ("desc", IccBin.encodeMlucAscii "sGray"),
        ("cprt", cprtTag),
        ("wtpt", wtptTag),
        ("chad", chadTag),
        ("kTRC", srgbParaTag)
      ]
    }

  fun srgbBytes () = srgbBytesCache
  fun linearSrgbBytes () = linearSrgbBytesCache
  fun displayP3Bytes () = displayP3BytesCache
  fun adobeRgb1998Bytes () = adobeRgb1998BytesCache
  fun sgrayBytes () = sgrayBytesCache
end
