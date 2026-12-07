(* ICC.1:2022-05 (v4.4) and ICC v2.4 color profile management (docs/plans/lib/image.md, M1). *)

(* Implements: ICC *)
structure Icc :> ICC =
struct
  datatype color_space =
      Gray
    | Rgb
    | Cmyk
    | Xyz
    | Lab
    | OtherSpace of string

  datatype device_class =
      Input
    | Display
    | Output
    | DeviceLink
    | ColorSpace
    | Abstract
    | NamedColor

  datatype rendering_intent =
      Perceptual
    | RelativeColorimetric
    | Saturation
    | AbsoluteColorimetric

  type version_info = {major : int, minor : int, bugfix : int}
  type xyz = {x : real, y : real, z : real}
  type cicp_info = {primaries : int, transfer : int, matrix : int, fullRange : bool}

  datatype error_code =
      InvalidHeader
    | InvalidSignature
    | UnsupportedVersion
    | InvalidTagTable
    | OverlappingTags
    | UnsupportedTag
    | MissingRequiredTag
    | IncompatibleSpaces
    | TruncatedData

  type error = {code : error_code, offset : int option, message : string}
  datatype validation = Valid of profile | Invalid of error

  and profile = Profile of {
    bytes : Word8Vector.vector,
    version : version_info,
    deviceClass : device_class,
    dataSpace : color_space,
    pcs : color_space,
    intent : rendering_intent,
    profileId : Word8Vector.vector,
    tags : {sig4 : string, offset : int, size : int} list
  }

  type transform = {
    inChans : int,
    outChans : int,
    eval : real vector -> real vector
  }

  exception IccError of error

  fun fail (code, offOpt, msg) =
    raise IccError {code = code, offset = offOpt, message = msg}

  (* ---- Parsing and validation ---- *)

  fun parseColorSpace (s : string) : color_space =
    case s of
      "GRAY" => Gray
    | "RGB " => Rgb
    | "CMYK" => Cmyk
    | "XYZ " => Xyz
    | "Lab " => Lab
    | _ => OtherSpace s

  fun parseDeviceClass (s : string, off : int) : device_class =
    case s of
      "scnr" => Input
    | "mntr" => Display
    | "prtr" => Output
    | "link" => DeviceLink
    | "spac" => ColorSpace
    | "abst" => Abstract
    | "nmcl" => NamedColor
    | _ => fail (InvalidHeader, SOME off, "unknown ICC device class '" ^ s ^ "'")

  fun parseIntent (v : Word8Vector.vector, off : int) : rendering_intent =
    case IccBin.u32IntOpt (v, off) of
      SOME 0 => Perceptual
    | SOME 1 => RelativeColorimetric
    | SOME 2 => Saturation
    | SOME 3 => AbsoluteColorimetric
    | _ => fail (InvalidHeader, SOME off, "invalid ICC rendering intent")

  (* Merge sort for O(N log N) tag overlap verification. *)
  fun sortTags (cmp : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xr, y :: yr) =
            if cmp (x, y) then x :: merge (xr, y :: yr)
            else y :: merge (x :: xr, yr)
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun go [] = []
        | go [x] = [x]
        | go lst =
            let val (a, b) = split (lst, [], [])
            in merge (go a, go b)
            end
    in
      go xs
    end

  fun checkNoPartialOverlaps (tags : {sig4 : string, offset : int, size : int} list) : unit =
    let
      fun cmp (a : {sig4 : string, offset : int, size : int},
               b : {sig4 : string, offset : int, size : int}) =
        #offset a < #offset b
        orelse (#offset a = #offset b andalso #size a <= #size b)
      val sorted = sortTags cmp tags
      fun sweep ([], _, _, _) = ()
        | sweep ({offset, size, sig4} :: rest, prevOff, prevSz, maxEnd) =
            if offset = prevOff andalso size = prevSz then
              sweep (rest, prevOff, prevSz, maxEnd)
            else if offset < maxEnd then
              fail (OverlappingTags, SOME offset,
                    "tag '" ^ sig4 ^ "' partially overlaps an earlier tag range")
            else
              sweep (rest, offset, size, Int.max (maxEnd, offset + size))
    in
      case sorted of
        [] => ()
      | {offset, size, ...} :: rest =>
          sweep (rest, offset, size, offset + size)
    end

  fun parse (bytes : Word8Vector.vector) : profile =
    let
      val len = Word8Vector.length bytes
      val () =
        if len < 132 then
          fail (TruncatedData, SOME len,
                "ICC profile shorter than 132-byte header and tag count")
        else ()
      val declaredSize =
        case IccBin.u32IntOpt (bytes, 0) of
          SOME sz => sz
        | NONE => fail (InvalidHeader, SOME 0, "ICC profile size exceeds bounds")
      val () =
        if declaredSize <> len then
          fail (InvalidHeader, SOME 0,
                "ICC header profile size (" ^ Int.toString declaredSize
                ^ ") does not match buffer length (" ^ Int.toString len ^ ")")
        else ()
      val () =
        if IccBin.fourCC (bytes, 36) <> "acsp" then
          fail (InvalidSignature, SOME 36, "missing 'acsp' profile file signature")
        else ()
      val major = IccBin.u8 (bytes, 8)
      val minBug = IccBin.u8 (bytes, 9)
      val () =
        if major <> 2 andalso major <> 4 then
          fail (UnsupportedVersion, SOME 8,
                "unsupported ICC major version " ^ Int.toString major)
        else ()
      val ver = {major = major, minor = minBug div 16, bugfix = minBug mod 16}
      val devClass = parseDeviceClass (IccBin.fourCC (bytes, 12), 12)
      val dSpace = parseColorSpace (IccBin.fourCC (bytes, 16))
      val pcsSpace = parseColorSpace (IccBin.fourCC (bytes, 20))
      val () =
        if devClass <> DeviceLink andalso pcsSpace <> Xyz andalso pcsSpace <> Lab then
          fail (InvalidHeader, SOME 20, "non-DeviceLink profile PCS must be XYZ or Lab")
        else ()
      val intent = parseIntent (bytes, 64)
      val profId = IccBin.sliceBytes (bytes, 84, 16)
      val tagCount =
        case IccBin.u32IntOpt (bytes, 128) of
          SOME n => n
        | NONE => fail (InvalidTagTable, SOME 128, "ICC tag count exceeds bounds")
      val () =
        if tagCount > (len - 132) div 12 then
          fail (InvalidTagTable, SOME 128, "ICC tag table extends past end of profile")
        else ()
      val tagTableEnd = 132 + 12 * tagCount

      fun readTags (i, seenSigs, acc) =
        if i >= tagCount then List.rev acc
        else
          let
            val pos = 132 + 12 * i
            val sig4 = IccBin.fourCC (bytes, pos)
            val off =
              case IccBin.u32IntOpt (bytes, pos + 4) of
                SOME v => v
              | NONE => fail (InvalidTagTable, SOME (pos + 4),
                              "tag '" ^ sig4 ^ "' offset exceeds bounds")
            val sz =
              case IccBin.u32IntOpt (bytes, pos + 8) of
                SOME v => v
              | NONE => fail (InvalidTagTable, SOME (pos + 8),
                              "tag '" ^ sig4 ^ "' size exceeds bounds")
            val () =
              if List.exists (fn s => s = sig4) seenSigs then
                fail (InvalidTagTable, SOME pos,
                      "duplicate ICC tag signature '" ^ sig4 ^ "'")
              else ()
            val () =
              if off < tagTableEnd then
                fail (InvalidTagTable, SOME (pos + 4),
                      "tag '" ^ sig4 ^ "' offset precedes end of tag table")
              else ()
            (* ICC.1:2022-05 section 7.3.1 mandates 4-byte tag alignment in v4;
               legacy ICC v2 profiles in the wild (e.g. LCMSLABI.ICM) may omit
               padding after variable-length desc tags. *)
            val () =
              if major = 4 andalso off mod 4 <> 0 then
                fail (InvalidTagTable, SOME (pos + 4),
                      "ICC v4 tag '" ^ sig4 ^ "' offset is not 4-byte aligned")
              else ()
            val () =
              if sz < 4 then
                fail (InvalidTagTable, SOME (pos + 8),
                      "tag '" ^ sig4 ^ "' size shorter than 4-byte type signature")
              else ()
            val () =
              if off > len orelse sz > len - off then
                fail (InvalidTagTable, SOME (pos + 4),
                      "tag '" ^ sig4 ^ "' extends past end of profile")
              else ()
          in
            readTags (i + 1, sig4 :: seenSigs,
                      {sig4 = sig4, offset = off, size = sz} :: acc)
          end

      val tags = readTags (0, [], [])
      val () = checkNoPartialOverlaps tags
    in
      Profile {
        bytes = bytes,
        version = ver,
        deviceClass = devClass,
        dataSpace = dSpace,
        pcs = pcsSpace,
        intent = intent,
        profileId = profId,
        tags = tags
      }
    end

  fun validate (bytes : Word8Vector.vector) : validation =
    Valid (parse bytes)
    handle IccError e => Invalid e

  fun toBytes (Profile {bytes, ...}) = bytes

  (* ---- Metadata accessors ---- *)

  fun version (Profile {version = v, ...}) = v
  fun deviceClass (Profile {deviceClass = c, ...}) = c
  fun dataSpace (Profile {dataSpace = s, ...}) = s
  fun pcs (Profile {pcs = s, ...}) = s
  fun renderingIntent (Profile {intent = i, ...}) = i
  fun profileId (Profile {profileId = id, ...}) = id
  fun computedProfileId (Profile {bytes, ...}) = IccMd5.computeProfileId bytes

  fun findTag (Profile {tags, ...}, name : string)
      : {sig4 : string, offset : int, size : int} option =
    List.find (fn t => #sig4 t = name) tags

  fun tagSignatures (Profile {tags, ...}) =
    List.map #sig4 tags

  fun rawTag (p as Profile {bytes, ...}, sig4 : string) : Word8Vector.vector option =
    case findTag (p, sig4) of
      NONE => NONE
    | SOME {offset, size, ...} => SOME (IccBin.sliceBytes (bytes, offset, size))

  fun description (p as Profile {bytes, ...}) : string option =
    case findTag (p, "desc") of
      NONE => NONE
    | SOME {offset, size, ...} => IccBin.decodeTextTag (bytes, offset, size)

  fun copyright (p as Profile {bytes, ...}) : string option =
    case findTag (p, "cprt") of
      NONE => NONE
    | SOME {offset, size, ...} => IccBin.decodeTextTag (bytes, offset, size)

  fun mediaWhitePoint (p as Profile {bytes, ...}) : xyz option =
    case findTag (p, "wtpt") of
      NONE => NONE
    | SOME {offset, size, ...} => IccBin.decodeXyz (bytes, offset, size)

  fun chromaticAdaptation (p as Profile {bytes, ...}) : real vector option =
    case findTag (p, "chad") of
      NONE => NONE
    | SOME {offset, size, ...} =>
        (case IccBin.decodeSf32 (bytes, offset, size) of
           SOME v => if Vector.length v = 9 then SOME v else NONE
         | NONE => NONE)

  fun cicp (p as Profile {bytes, ...}) : cicp_info option =
    case findTag (p, "cicp") of
      NONE => NONE
    | SOME {offset, size, ...} => IccBin.decodeCicp (bytes, offset, size)

  (* ---- Canonical v4.4 profiles ---- *)

  val srgbProfCache : profile = parse (IccStandard.srgbBytes ())
  val linearSrgbProfCache : profile = parse (IccStandard.linearSrgbBytes ())
  val displayP3ProfCache : profile = parse (IccStandard.displayP3Bytes ())
  val adobeRgb1998ProfCache : profile = parse (IccStandard.adobeRgb1998Bytes ())
  val sgrayProfCache : profile = parse (IccStandard.sgrayBytes ())

  fun srgbProfile () = srgbProfCache
  fun linearSrgbProfile () = linearSrgbProfCache
  fun displayP3Profile () = displayP3ProfCache
  fun adobeRgb1998Profile () = adobeRgb1998ProfCache
  fun sgrayProfile () = sgrayProfCache

  (* ---- PCS / Device encoding and transform compilation ---- *)

  val xyzMax : real = 65535.0 / 32768.0
  val xyzInvMax : real = 32768.0 / 65535.0
  val labV2LScale : real = 65280.0 / 65535.0
  val labV2LInvScale : real = 65535.0 / 65280.0
  val labV2ABScale : real = 256.0 / 65535.0
  val labV2ABInvScale : real = 65535.0 / 256.0

  fun spaceChannelCount (sp : color_space) : int option =
    case sp of
      Gray => SOME 1
    | Rgb => SOME 3
    | Cmyk => SOME 4
    | Xyz => SOME 3
    | Lab => SOME 3
    | OtherSpace s =>
        if String.size s = 4 andalso String.substring (s, 1, 3) = "CLR" then
          let val c = String.sub (s, 0)
          in
            if c >= #"2" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
            else if c >= #"A" andalso c <= #"F" then SOME (10 + Char.ord c - Char.ord #"A")
            else NONE
          end
        else NONE

  fun encodeSpaceToLut (sp : color_space, enc : IccLut.encoding, v : real vector)
      : real vector =
    case sp of
      Xyz =>
        Vector.fromList [
          IccBin.clamp01 (Vector.sub (v, 0) * xyzInvMax),
          IccBin.clamp01 (Vector.sub (v, 1) * xyzInvMax),
          IccBin.clamp01 (Vector.sub (v, 2) * xyzInvMax)
        ]
    | Lab =>
        let
          val l = IccBin.finiteOr0 (Vector.sub (v, 0))
          val a = IccBin.finiteOr0 (Vector.sub (v, 1))
          val b = IccBin.finiteOr0 (Vector.sub (v, 2))
        in
          case enc of
            IccLut.V2Lab =>
              Vector.fromList [
                IccBin.clamp01 ((l / 100.0) * labV2LScale),
                IccBin.clamp01 ((a + 128.0) * labV2ABScale),
                IccBin.clamp01 ((b + 128.0) * labV2ABScale)
              ]
          | IccLut.V4Lab =>
              Vector.fromList [
                IccBin.clamp01 (l / 100.0),
                IccBin.clamp01 ((a + 128.0) / 255.0),
                IccBin.clamp01 ((b + 128.0) / 255.0)
              ]
        end
    | _ => Vector.map IccBin.clamp01 v

  fun decodeLutToSpace (sp : color_space, enc : IccLut.encoding, u : real vector)
      : real vector =
    case sp of
      Xyz =>
        Vector.fromList [
          Vector.sub (u, 0) * xyzMax,
          Vector.sub (u, 1) * xyzMax,
          Vector.sub (u, 2) * xyzMax
        ]
    | Lab =>
        let
          val u0 = Vector.sub (u, 0)
          val u1 = Vector.sub (u, 1)
          val u2 = Vector.sub (u, 2)
        in
          case enc of
            IccLut.V2Lab =>
              Vector.fromList [
                u0 * labV2LInvScale * 100.0,
                u1 * labV2ABInvScale - 128.0,
                u2 * labV2ABInvScale - 128.0
              ]
          | IccLut.V4Lab =>
              Vector.fromList [
                u0 * 100.0,
                u1 * 255.0 - 128.0,
                u2 * 255.0 - 128.0
              ]
        end
    | _ => u

  fun decodeLutToPcsXyz (pcsSp : color_space, enc : IccLut.encoding, u : real vector) : xyz =
    case pcsSp of
      Xyz => {
        x = Vector.sub (u, 0) * xyzMax,
        y = Vector.sub (u, 1) * xyzMax,
        z = Vector.sub (u, 2) * xyzMax
      }
    | Lab =>
        let
          val labV = decodeLutToSpace (Lab, enc, u)
        in
          IccBin.labToXyzD50 (Vector.sub (labV, 0),
                              Vector.sub (labV, 1),
                              Vector.sub (labV, 2))
        end
    | _ => fail (IncompatibleSpaces, NONE, "PCS must be XYZ or Lab")

  fun encodePcsXyzToLut (pcsSp : color_space, enc : IccLut.encoding, c : xyz)
      : real vector =
    case pcsSp of
      Xyz =>
        Vector.fromList [
          IccBin.clamp01 (#x c * xyzInvMax),
          IccBin.clamp01 (#y c * xyzInvMax),
          IccBin.clamp01 (#z c * xyzInvMax)
        ]
    | Lab =>
        let
          val (l, a, b) = IccBin.xyzD50ToLab c
        in
          encodeSpaceToLut (Lab, enc, Vector.fromList [l, a, b])
        end
    | _ => fail (IncompatibleSpaces, NONE, "PCS must be XYZ or Lab")

  (* Absolute Colorimetric media white-point scale factor matching ICC.1:2022-05
     and Little CMS 2.14 (complete observer adaptation state = 1.0). *)
  fun absScaleOf (p as Profile {version = {major, ...}, deviceClass = cls, ...})
      : (real * real * real) option =
    if major < 4 andalso cls = Display andalso not (Option.isSome (chromaticAdaptation p)) then
      NONE
    else
      case mediaWhitePoint p of
        NONE => NONE
      | SOME {x, y, z} =>
          if x > 1e~9 andalso y > 1e~9 andalso z > 1e~9 then
            SOME (x / IccBin.d50X, y / IccBin.d50Y, z / IccBin.d50Z)
          else NONE

  fun applyAbsForward (scaleOpt : (real * real * real) option, {x, y, z} : xyz) : xyz =
    case scaleOpt of
      NONE => {x = x, y = y, z = z}
    | SOME (sx, sy, sz) => {x = x * sx, y = y * sy, z = z * sz}

  fun applyAbsInverse (scaleOpt : (real * real * real) option, {x, y, z} : xyz) : xyz =
    case scaleOpt of
      NONE => {x = x, y = y, z = z}
    | SOME (sx, sy, sz) => {x = x / sx, y = y / sy, z = z / sz}

  fun requireCurveTag (p as Profile {bytes, ...}, name : string) : IccCurve.curve =
    case findTag (p, name) of
      NONE => fail (MissingRequiredTag, NONE, "missing required curve tag '" ^ name ^ "'")
    | SOME {offset, size, ...} =>
        (case IccCurve.parseAt (bytes, offset, size) of
           IccCurve.Parsed (c, _) => c
         | IccCurve.Truncated msg => fail (TruncatedData, SOME offset, msg)
         | IccCurve.Unsupported msg => fail (UnsupportedTag, SOME offset, msg))

  fun requireXyzTag (p as Profile {bytes, ...}, name : string) : xyz =
    case findTag (p, name) of
      NONE => fail (MissingRequiredTag, NONE, "missing required XYZ tag '" ^ name ^ "'")
    | SOME {offset, size, ...} =>
        (case IccBin.decodeXyz (bytes, offset, size) of
           SOME v => v
         | NONE => fail (TruncatedData, SOME offset,
                         "invalid or truncated XYZ tag '" ^ name ^ "'"))

  fun parseLutTag (p as Profile {bytes, ...}, name : string) : IccLut.lut option =
    case findTag (p, name) of
      NONE => NONE
    | SOME {offset, size, ...} =>
        (case IccLut.parse (bytes, offset, size) of
           IccLut.Parsed l => SOME l
         | IccLut.Truncated msg => fail (TruncatedData, SOME offset, msg)
         | IccLut.Unsupported msg => fail (UnsupportedTag, SOME offset, msg))

  fun lookupIntentLut (p : profile, prefix : string, intent : rendering_intent)
      : IccLut.lut option =
    let
      val primary =
        case intent of
          Perceptual => prefix ^ "0"
        | RelativeColorimetric => prefix ^ "1"
        | Saturation => prefix ^ "2"
        | AbsoluteColorimetric => prefix ^ "1"
    in
      case parseLutTag (p, primary) of
        SOME l => SOME l
      | NONE =>
          if primary = prefix ^ "0" then NONE
          else parseLutTag (p, prefix ^ "0")
    end

  fun compileForward (p as Profile {deviceClass = cls, dataSpace = dSp, pcs = pcsSp, ...},
                      intent : rendering_intent)
      : int * (real vector -> xyz) =
    let
      val () =
        if cls = DeviceLink orelse cls = NamedColor then
          fail (IncompatibleSpaces, NONE,
                "DeviceLink and NamedColor profiles do not support toPcsXyz")
        else ()
      val absScale =
        if intent = AbsoluteColorimetric then absScaleOf p else NONE
    in
      case lookupIntentLut (p, "A2B", intent) of
        SOME lut =>
          let
            val inC = IccLut.inChannelsOf lut
            val outC = IccLut.outChannelsOf lut
            val () =
              if outC <> 3 then
                fail (IncompatibleSpaces, NONE,
                      "A2B LUT output channels (" ^ Int.toString outC ^ ") must be 3 for PCS")
              else ()
            val () =
              case spaceChannelCount dSp of
                SOME expected =>
                  if expected <> inC then
                    fail (IncompatibleSpaces, NONE,
                          "A2B LUT input channels do not match profile dataSpace")
                  else ()
              | NONE => ()
            val enc = IccLut.encodingOf lut
            val useMat = (dSp = Xyz)
            val evalLut = IccLut.eval useMat lut
          in
            (inC, fn chans =>
              let
                val uIn = encodeSpaceToLut (dSp, enc, chans)
                val uOut = evalLut uIn
                val pcsXyz = decodeLutToPcsXyz (pcsSp, enc, uOut)
              in
                applyAbsForward (absScale, pcsXyz)
              end)
          end
      | NONE =>
          (case dSp of
             Rgb =>
               let
                 val rC = requireCurveTag (p, "rTRC")
                 val gC = requireCurveTag (p, "gTRC")
                 val bC = requireCurveTag (p, "bTRC")
                 val rX = requireXyzTag (p, "rXYZ")
                 val gX = requireXyzTag (p, "gXYZ")
                 val bX = requireXyzTag (p, "bXYZ")
                 val evR = IccCurve.eval rC
                 val evG = IccCurve.eval gC
                 val evB = IccCurve.eval bC
               in
                 (3, fn chans =>
                   let
                     val lr = evR (Vector.sub (chans, 0))
                     val lg = evG (Vector.sub (chans, 1))
                     val lb = evB (Vector.sub (chans, 2))
                     val pcsXyz = {
                       x = #x rX * lr + #x gX * lg + #x bX * lb,
                       y = #y rX * lr + #y gX * lg + #y bX * lb,
                       z = #z rX * lr + #z gX * lg + #z bX * lb
                     }
                   in
                     applyAbsForward (absScale, pcsXyz)
                   end)
               end
           | Gray =>
               let
                 val kC = requireCurveTag (p, "kTRC")
                 val evK = IccCurve.eval kC
               in
                 (1, fn chans =>
                   let
                     val y = evK (Vector.sub (chans, 0))
                     val pcsXyz =
                       case pcsSp of
                         Lab => IccBin.labToXyzD50 (y * 100.0, 0.0, 0.0)
                       | _ => {x = y * IccBin.d50X, y = y * IccBin.d50Y, z = y * IccBin.d50Z}
                   in
                     applyAbsForward (absScale, pcsXyz)
                   end)
               end
           | _ =>
               fail (MissingRequiredTag, NONE,
                     "profile lacks A2B LUT tags required for its color space"))
    end

  fun compileInverse (p as Profile {deviceClass = cls, dataSpace = dSp, pcs = pcsSp, ...},
                      intent : rendering_intent)
      : int * (xyz -> real vector) =
    let
      val () =
        if cls = DeviceLink orelse cls = Abstract orelse cls = NamedColor then
          fail (IncompatibleSpaces, NONE,
                "DeviceLink, Abstract, and NamedColor profiles do not support fromPcsXyz")
        else ()
      val absScale =
        if intent = AbsoluteColorimetric then absScaleOf p else NONE
    in
      case lookupIntentLut (p, "B2A", intent) of
        SOME lut =>
          let
            val inC = IccLut.inChannelsOf lut
            val outC = IccLut.outChannelsOf lut
            val () =
              if inC <> 3 then
                fail (IncompatibleSpaces, NONE,
                      "B2A LUT input channels (" ^ Int.toString inC ^ ") must be 3 for PCS")
              else ()
            val () =
              case spaceChannelCount dSp of
                SOME expected =>
                  if expected <> outC then
                    fail (IncompatibleSpaces, NONE,
                          "B2A LUT output channels do not match profile dataSpace")
                  else ()
              | NONE => ()
            val enc = IccLut.encodingOf lut
            val useMat = (pcsSp = Xyz)
            val evalLut = IccLut.eval useMat lut
          in
            (outC, fn c =>
              let
                val pcsXyz = applyAbsInverse (absScale, c)
                val uIn = encodePcsXyzToLut (pcsSp, enc, pcsXyz)
                val uOut = evalLut uIn
              in
                decodeLutToSpace (dSp, enc, uOut)
              end)
          end
      | NONE =>
          (case dSp of
             Rgb =>
               let
                 val rC = requireCurveTag (p, "rTRC")
                 val gC = requireCurveTag (p, "gTRC")
                 val bC = requireCurveTag (p, "bTRC")
                 val rX = requireXyzTag (p, "rXYZ")
                 val gX = requireXyzTag (p, "gXYZ")
                 val bX = requireXyzTag (p, "bXYZ")
                 val m = Vector.fromList [
                   #x rX, #x gX, #x bX,
                   #y rX, #y gX, #y bX,
                   #z rX, #z gX, #z bX
                 ]
                 val mInv =
                   case IccBin.mat3Invert m of
                     SOME inv => inv
                   | NONE => fail (InvalidTagTable, NONE,
                                   "singular RGB primary matrix cannot be inverted")
                 val invR = IccCurve.invert rC
                 val invG = IccCurve.invert gC
                 val invB = IccCurve.invert bC
               in
                 (3, fn c =>
                   let
                     val {x, y, z} = applyAbsInverse (absScale, c)
                     val (lr, lg, lb) = IccBin.mat3MulVec (mInv, (x, y, z))
                   in
                     Vector.fromList [invR lr, invG lg, invB lb]
                   end)
               end
           | Gray =>
               let
                 val kC = requireCurveTag (p, "kTRC")
                 val invK = IccCurve.invert kC
               in
                 (1, fn c =>
                   let
                     val pcsXyz = applyAbsInverse (absScale, c)
                     val lin =
                       case pcsSp of
                         Lab =>
                           let val (l, _, _) = IccBin.xyzD50ToLab pcsXyz
                           in IccBin.clamp01 (l / 100.0)
                           end
                       | _ => IccBin.clamp01 (#y pcsXyz)
                   in
                     Vector.fromList [invK lin]
                   end)
               end
           | _ =>
               fail (MissingRequiredTag, NONE,
                     "profile lacks B2A LUT tags required for its color space"))
    end

  fun toPcsXyz (p : profile, intent : rendering_intent) : real vector -> xyz =
    let
      val (inC, fwd) = compileForward (p, intent)
    in
      fn chans =>
        if Vector.length chans <> inC then
          fail (IncompatibleSpaces, NONE,
                "expected " ^ Int.toString inC ^ " input channels, got "
                ^ Int.toString (Vector.length chans))
        else
          fwd chans
    end

  fun fromPcsXyz (p : profile, intent : rendering_intent) : xyz -> real vector =
    let
      val (_, inv) = compileInverse (p, intent)
    in
      inv
    end

  fun createTransform {src : profile, dst : profile, intent : rendering_intent} : transform =
    let
      val (inC, fwd) = compileForward (src, intent)
      val (outC, inv) = compileInverse (dst, intent)
    in
      {
        inChans = inC,
        outChans = outC,
        eval = fn chans => inv (fwd chans)
      }
    end

  fun createDeviceLinkTransform (p as Profile {deviceClass = cls, dataSpace = dSp, pcs = pcsSp, ...})
      : transform =
    let
      val () =
        if cls <> DeviceLink andalso cls <> Abstract then
          fail (IncompatibleSpaces, NONE,
                "createDeviceLinkTransform requires a DeviceLink or Abstract profile")
        else ()
      val lut =
        case parseLutTag (p, "A2B0") of
          SOME l => l
        | NONE => fail (MissingRequiredTag, NONE,
                        "DeviceLink/Abstract profile missing required A2B0 tag")
      val inC = IccLut.inChannelsOf lut
      val outC = IccLut.outChannelsOf lut
      val () =
        case spaceChannelCount dSp of
          SOME expected =>
            if expected <> inC then
              fail (IncompatibleSpaces, NONE,
                    "A2B0 input channels do not match profile dataSpace")
            else ()
        | NONE => ()
      val () =
        case spaceChannelCount pcsSp of
          SOME expected =>
            if expected <> outC then
              fail (IncompatibleSpaces, NONE,
                    "A2B0 output channels do not match profile target space")
            else ()
        | NONE => ()
      val enc = IccLut.encodingOf lut
      val useMat = (dSp = Xyz)
      val evalLut = IccLut.eval useMat lut
    in
      {
        inChans = inC,
        outChans = outC,
        eval = fn chans =>
          let
            val uIn = encodeSpaceToLut (dSp, enc, chans)
            val uOut = evalLut uIn
          in
            decodeLutToSpace (pcsSp, enc, uOut)
          end
      }
    end

  fun applyTransform ({inChans, eval, ...} : transform) (chans : real vector) : real vector =
    if Vector.length chans <> inChans then
      fail (IncompatibleSpaces, NONE,
            "transform expected " ^ Int.toString inChans ^ " input channels, got "
            ^ Int.toString (Vector.length chans))
    else
      eval chans

  fun applyRgb ({inChans, outChans, eval} : transform) (r : real, g : real, b : real)
      : real * real * real =
    if inChans <> 3 orelse outChans <> 3 then
      fail (IncompatibleSpaces, NONE,
            "applyRgb requires a 3-to-3 transform (got "
            ^ Int.toString inChans ^ "-to-" ^ Int.toString outChans ^ ")")
    else
      let
        val out = eval (Vector.fromList [r, g, b])
      in
        (Vector.sub (out, 0), Vector.sub (out, 1), Vector.sub (out, 2))
      end
end
