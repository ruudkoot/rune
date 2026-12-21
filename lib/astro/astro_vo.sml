(* IVOA Virtual Observatory interchange: VOTable 1.4/1.5 XML parser and writer
   (`TABLEDATA`, `BINARY`, `BINARY2` over `lib/xml`), DS9 and CRTF sky/pixel
   region codecs & point-in-region tests, and spherical KD-tree / HEALPix
   catalog cone-search and cross-matching.

   Implements: ASTRO_VO *)
structure AstroVo :> ASTRO_VO =
struct
  (* ---- Public Types ---- *)

  datatype votable_encoding =
      VoTableData
    | VoBinary
    | VoBinary2

  type votable_field = {
    id : string option,
    name : string,
    datatypeName : string,
    arraysize : string option,
    unit : string option,
    ucd : string option,
    utype : string option,
    xtype : string option,
    description : string option
  }

  type votable_coosys = {
    id : string,
    system : string,
    equinox : string option,
    epoch : string option
  }

  type votable_table = {
    id : string option,
    name : string option,
    description : string option,
    fields : votable_field list,
    coosys : votable_coosys list,
    data : FitsTable.t
  }

  type votable_doc = {
    version : string,
    description : string option,
    tables : votable_table list
  }

  datatype region_coord_sys =
      RegionPixel
    | RegionSky of AstroFrame.frame

  datatype region_shape =
      RegCircle of {cx : real, cy : real, radius : real}
    | RegEllipse of {cx : real, cy : real, semiMajor : real, semiMinor : real, angleDeg : real}
    | RegBox of {cx : real, cy : real, width : real, height : real, angleDeg : real}
    | RegPolygon of (real * real) list
    | RegAnnulus of {cx : real, cy : real, innerRadius : real, outerRadius : real}
    | RegPoint of {x : real, y : real}
    | RegLine of {x1 : real, y1 : real, x2 : real, y2 : real}
    | RegText of {x : real, y : real, label : string}

  type region = {
    coordSys : region_coord_sys,
    shape : region_shape,
    includeRegion : bool,
    color : string option,
    label : string option,
    tag : string option
  }

  type cross_match = {
    idxA : int,
    idxB : int,
    sepRad : real
  }

  (* ---- Error & General Helpers ---- *)

  val pi = AstroConst.pi
  val degToRad = AstroConst.degToRad
  val radToDeg = AstroConst.radToDeg

  fun fail (code, ctx, msg) =
    raise AstroError.AstroError {code = code, context = ctx, message = msg}

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun formatErr (ctx, msg) = fail (AstroError.FormatError, ctx, msg)
  fun limitErr (ctx, msg) = fail (AstroError.LimitExceeded, ctx, msg)
  fun unsuppErr (ctx, msg) = fail (AstroError.UnsupportedFeature, ctx, msg)

  fun ensureFinite (ctx, name, x) =
    if Real.isFinite x then x
    else invalidArg (ctx, name ^ " must be finite")

  fun isWs c =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trimAscii s =
    let
      val n = String.size s
      fun findStart i =
        if i >= n then n
        else if isWs (String.sub (s, i)) then findStart (i + 1)
        else i
      val st = findStart 0
      fun findEnd i =
        if i <= st then st
        else if isWs (String.sub (s, i - 1)) then findEnd (i - 1)
        else i
      val en = findEnd n
    in
      String.substring (s, st, en - st)
    end

  fun lowerAscii s = String.map Char.toLower s

  fun splitWhitespace s =
    String.tokens isWs s

  fun replaceTilde s =
    String.map (fn #"~" => #"-" | c => c) s

  fun replaceMinusWithTilde s =
    String.map (fn #"-" => #"~" | c => c) s

  fun fmtInt (n : int) : string = replaceTilde (Int.toString n)
  fun fmtInt32 (n : Int32.int) : string = replaceTilde (Int32.toString n)
  fun fmtInt64 (n : Int64.int) : string = replaceTilde (Int64.toString n)

  fun fmtRealWith (spec : StringCvt.realfmt) (x : real) : string =
    if Real.isNan x then "NaN"
    else if not (Real.isFinite x) then
      if x > 0.0 then "Inf" else "-Inf"
    else
      let
        val xClean = if Real.== (x, 0.0) then 0.0 else x
      in
        replaceTilde (Real.fmt spec xClean)
      end

  val fmtReal32 = fmtRealWith (StringCvt.GEN (SOME 9))
  val fmtReal64 = fmtRealWith (StringCvt.GEN (SOME 17))

  fun parseRealStr (ctx, s) : real =
    let
      val t = trimAscii s
      val tl = lowerAscii t
    in
      if tl = "nan" then 0.0 / 0.0
      else if tl = "inf" orelse tl = "+inf" orelse tl = "infinity" orelse tl = "+infinity" then
        1.0 / 0.0
      else if tl = "-inf" orelse tl = "~inf" orelse tl = "-infinity" then
        ~1.0 / 0.0
      else
        let
          val t' =
            if String.size t > 0 andalso String.sub (t, 0) = #"+" then
              String.extract (t, 1, NONE)
            else t
          val tSml = String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) t'
          (* Preserve '+' inside scientific exponent e.g. 1e+5 *)
          val tFixed =
            let
              val n = String.size t'
              fun build (i, acc) =
                if i >= n then String.implode (List.rev acc)
                else
                  let
                    val c = String.sub (t', i)
                  in
                    if c = #"-" then build (i + 1, #"~" :: acc)
                    else build (i + 1, c :: acc)
                  end
            in
              ignore tSml;
              build (0, [])
            end
        in
          case Real.fromString tFixed of
            SOME v =>
              if Real.isNan v orelse Real.isFinite v orelse tl = "inf" orelse tl = "-inf" then v
              else v
          | NONE => formatErr (ctx, "invalid real literal: '" ^ s ^ "'")
        end
    end

  fun parseIntStr (ctx, s) : int =
    let
      val t = trimAscii s
      val t' =
        if String.size t > 0 andalso String.sub (t, 0) = #"+" then
          String.extract (t, 1, NONE)
        else replaceMinusWithTilde t
    in
      case Int.fromString t' of
        SOME v =>
          if Int.toString v = t' orelse String.size t' > 0 then v
          else formatErr (ctx, "invalid integer literal: '" ^ s ^ "'")
      | NONE => formatErr (ctx, "invalid integer literal: '" ^ s ^ "'")
    end

  fun parseIntFull (ctx, s) : int =
    let
      val t = trimAscii s
      val n = String.size t
      val _ = if n = 0 then formatErr (ctx, "empty integer literal") else ()
      val (neg, start) =
        case String.sub (t, 0) of
          #"-" => (true, 1)
        | #"~" => (true, 1)
        | #"+" => (false, 1)
        | _ => (false, 0)
      val _ = if start >= n then formatErr (ctx, "invalid integer literal: '" ^ s ^ "'") else ()
      fun checkDigits i =
        if i >= n then ()
        else
          let val c = String.sub (t, i) in
            if c >= #"0" andalso c <= #"9" then checkDigits (i + 1)
            else formatErr (ctx, "invalid integer literal: '" ^ s ^ "'")
          end
      val _ = checkDigits start
      val body = String.extract (t, start, NONE)
      val smlStr = if neg then "~" ^ body else body
    in
      (case Int.fromString smlStr of
         SOME v => v
       | NONE => formatErr (ctx, "integer literal out of range: '" ^ s ^ "'"))
      handle Overflow => formatErr (ctx, "integer literal out of range: '" ^ s ^ "'")
    end

  fun parseInt32Full (ctx, s) : Int32.int =
    let
      val t = trimAscii s
      val n = String.size t
      val _ = if n = 0 then formatErr (ctx, "empty int32 literal") else ()
      val (neg, start) =
        case String.sub (t, 0) of
          #"-" => (true, 1)
        | #"~" => (true, 1)
        | #"+" => (false, 1)
        | _ => (false, 0)
      val _ = if start >= n then formatErr (ctx, "invalid int32 literal: '" ^ s ^ "'") else ()
      fun checkDigits i =
        if i >= n then ()
        else
          let val c = String.sub (t, i) in
            if c >= #"0" andalso c <= #"9" then checkDigits (i + 1)
            else formatErr (ctx, "invalid int32 literal: '" ^ s ^ "'")
          end
      val _ = checkDigits start
      val body = String.extract (t, start, NONE)
      val smlStr = if neg then "~" ^ body else body
    in
      (case Int32.fromString smlStr of
         SOME v => v
       | NONE => formatErr (ctx, "int32 literal out of range: '" ^ s ^ "'"))
      handle Overflow => formatErr (ctx, "int32 literal out of range: '" ^ s ^ "'")
    end

  fun parseInt64Full (ctx, s) : Int64.int =
    let
      val t = trimAscii s
      val n = String.size t
      val _ = if n = 0 then formatErr (ctx, "empty int64 literal") else ()
      val (neg, start) =
        case String.sub (t, 0) of
          #"-" => (true, 1)
        | #"~" => (true, 1)
        | #"+" => (false, 1)
        | _ => (false, 0)
      val _ = if start >= n then formatErr (ctx, "invalid int64 literal: '" ^ s ^ "'") else ()
      fun checkDigits i =
        if i >= n then ()
        else
          let val c = String.sub (t, i) in
            if c >= #"0" andalso c <= #"9" then checkDigits (i + 1)
            else formatErr (ctx, "invalid int64 literal: '" ^ s ^ "'")
          end
      val _ = checkDigits start
      val body = String.extract (t, start, NONE)
      val smlStr = if neg then "~" ^ body else body
    in
      (case Int64.fromString smlStr of
         SOME v => v
       | NONE => formatErr (ctx, "int64 literal out of range: '" ^ s ^ "'"))
      handle Overflow => formatErr (ctx, "int64 literal out of range: '" ^ s ^ "'")
    end

  (* ======================================================================== *)
  (* ==== 1. IVOA VOTable 1.4 / 1.5 XML Parser & Writer                  ==== *)
  (* ======================================================================== *)

  val votableNsUri = "http://www.ivoa.net/xml/VOTable/v1.4"

  fun isVoNs (uriOpt : string option) : bool =
    case uriOpt of
      NONE => true
    | SOME u => String.isPrefix "http://www.ivoa.net/xml/VOTable" u

  fun elemIs (e : Xml.element, localNm : string) : bool =
    #localName (#name e) = localNm andalso isVoNs (#uri (#name e))

  fun findDirectChild (e : Xml.element, localNm : string) : Xml.element option =
    let
      fun loop [] = NONE
        | loop (Xml.Element ce :: rest) =
            if elemIs (ce, localNm) then SOME ce else loop rest
        | loop (_ :: rest) = loop rest
    in
      loop (#children e)
    end

  fun findDirectChildren (e : Xml.element, localNm : string) : Xml.element list =
    List.foldr (fn (nd, acc) =>
      case nd of
        Xml.Element ce => if elemIs (ce, localNm) then ce :: acc else acc
      | _ => acc) [] (#children e)

  fun checkXmlDepth (ctx : string, maxDepth : int, elem : Xml.element, depth : int) : unit =
    let
      val _ =
        if depth > maxDepth then
          limitErr (ctx, "XML nesting depth " ^ fmtInt depth ^ " exceeds maxXmlDepth " ^ fmtInt maxDepth)
        else ()
    in
      List.app (fn nd =>
        case nd of
          Xml.Element ce => checkXmlDepth (ctx, maxDepth, ce, depth + 1)
        | _ => ()) (#children elem)
    end

  fun parseDatatype (ctx, dt : string) : FitsTable.col_type =
    case dt of
      "boolean" => FitsTable.ColLogical
    | "bit" => FitsTable.ColBit
    | "unsignedByte" => FitsTable.ColByte
    | "short" => FitsTable.ColInt16
    | "int" => FitsTable.ColInt32
    | "long" => FitsTable.ColInt64
    | "char" => FitsTable.ColAscii
    | "unicodeChar" => FitsTable.ColAscii
    | "float" => FitsTable.ColFloat32
    | "double" => FitsTable.ColFloat64
    | "floatComplex" => FitsTable.ColComplex32
    | "doubleComplex" => FitsTable.ColComplex64
    | _ => formatErr (ctx, "unsupported VOTable datatype '" ^ dt ^ "'")

  fun datatypeToVoName (ct : FitsTable.col_type) : string =
    case ct of
      FitsTable.ColLogical => "boolean"
    | FitsTable.ColBit => "bit"
    | FitsTable.ColByte => "unsignedByte"
    | FitsTable.ColInt16 => "short"
    | FitsTable.ColInt32 => "int"
    | FitsTable.ColInt64 => "long"
    | FitsTable.ColAscii => "char"
    | FitsTable.ColFloat32 => "float"
    | FitsTable.ColFloat64 => "double"
    | FitsTable.ColComplex32 => "floatComplex"
    | FitsTable.ColComplex64 => "doubleComplex"

  datatype arraysize_spec =
      ArrScalar
    | ArrFixed of {count : int, dims : int list option}
    | ArrVar of {maxHint : int, fixedPrefixProd : int, dims : int list option}

  fun parseArraysize (ctx : string, arrOpt : string option) : arraysize_spec =
    case arrOpt of
      NONE => ArrScalar
    | SOME raw =>
        let
          val s = trimAscii raw
        in
          if s = "" then ArrScalar
          else if s = "*" then ArrVar {maxHint = 0, fixedPrefixProd = 1, dims = NONE}
          else
            let
              val parts = String.fields (fn c => c = #"x") s
              val nParts = List.length parts
              fun parseParts (i, [], fixedAcc) =
                    let
                      val dims = List.rev fixedAcc
                      val prod = List.foldl (fn (d, acc) =>
                        if d <= 0 then formatErr (ctx, "arraysize dimension must be positive: " ^ s)
                        else
                          let val p = acc * d in p end
                          handle Overflow => formatErr (ctx, "arraysize overflow: " ^ s)) 1 dims
                    in
                      if i = 1 andalso prod = 1 then ArrScalar
                      else ArrFixed {
                        count = prod,
                        dims = if List.length dims > 1 then SOME dims else NONE
                      }
                    end
                | parseParts (i, [last], fixedAcc) =
                    let
                      val mLast = String.size last
                      val _ = if mLast = 0 then formatErr (ctx, "empty dimension in arraysize: " ^ s) else ()
                    in
                      if String.sub (last, mLast - 1) = #"*" then
                        let
                          val numPart = String.substring (last, 0, mLast - 1)
                          val maxHint =
                            if numPart = "" then 0
                            else
                              let val v = parseIntFull (ctx, numPart) in
                                if v <= 0 then formatErr (ctx, "arraysize max must be positive: " ^ s)
                                else v
                              end
                          val prefixDims = List.rev fixedAcc
                          val prefixProd = List.foldl (fn (d, acc) =>
                            acc * d
                            handle Overflow => formatErr (ctx, "arraysize overflow: " ^ s)) 1 prefixDims
                          val allDims =
                            if maxHint > 0 then prefixDims @ [maxHint] else prefixDims
                        in
                          ArrVar {
                            maxHint = maxHint,
                            fixedPrefixProd = prefixProd,
                            dims = if List.length allDims > 1 then SOME allDims else NONE
                          }
                        end
                      else
                        let
                          val d = parseIntFull (ctx, last)
                          val _ = if d <= 0 then formatErr (ctx, "arraysize dimension must be positive: " ^ s) else ()
                        in
                          parseParts (i + 1, [], d :: fixedAcc)
                        end
                    end
                | parseParts (i, hd :: tl, fixedAcc) =
                    let
                      val d = parseIntFull (ctx, hd)
                      val _ = if d <= 0 then formatErr (ctx, "arraysize dimension must be positive: " ^ s) else ()
                    in
                      parseParts (i + 1, tl, d :: fixedAcc)
                    end
              val _ = ignore nParts
            in
              parseParts (0, parts, [])
            end
        end

  fun arraysizeToRepeatAndTdim (ctx : string, arrOpt : string option) : FitsTable.repeat * int list option =
    case parseArraysize (ctx, arrOpt) of
      ArrScalar => (FitsTable.Fixed 1, NONE)
    | ArrFixed {count, dims} => (FitsTable.Fixed count, dims)
    | ArrVar {maxHint, dims, ...} => (FitsTable.VarArray32 maxHint, dims)

  type parsed_field = {
    vo : votable_field,
    spec : FitsTable.column_spec,
    arr : arraysize_spec,
    isUnicode : bool,
    nullSentinel : string option
  }

  fun parseCoosysElem (ctx : string, elem : Xml.element) : votable_coosys =
    let
      val id =
        case Xml.attrVal (elem, "ID") of
          SOME v => v
        | NONE =>
            (case Xml.attrVal (elem, "id") of
               SOME v => v
             | NONE => formatErr (ctx, "<COOSYS> missing required ID attribute"))
      val system = getOpt (Xml.attrVal (elem, "system"), "ICRS")
      val equinox = Xml.attrVal (elem, "equinox")
      val epoch = Xml.attrVal (elem, "epoch")
    in
      {id = id, system = system, equinox = equinox, epoch = epoch}
    end

  fun getDescOpt (elem : Xml.element) : string option =
    case findDirectChild (elem, "DESCRIPTION") of
      NONE => NONE
    | SOME d => SOME (Xml.textContent d)

  fun parseFieldElem (ctx : string, elem : Xml.element) : parsed_field =
    let
      val id = Xml.attrVal (elem, "ID")
      val name =
        case Xml.attrVal (elem, "name") of
          SOME v => v
        | NONE => formatErr (ctx, "<FIELD> missing required name attribute")
      val dtName =
        case Xml.attrVal (elem, "datatype") of
          SOME v => v
        | NONE => formatErr (ctx, "<FIELD> '" ^ name ^ "' missing required datatype attribute")
      val colType = parseDatatype (ctx, dtName)
      val arrOpt = Xml.attrVal (elem, "arraysize")
      val arr = parseArraysize (ctx, arrOpt)
      val (rep, tdim) = arraysizeToRepeatAndTdim (ctx, arrOpt)
      val unit = Xml.attrVal (elem, "unit")
      val ucd = Xml.attrVal (elem, "ucd")
      val utype = Xml.attrVal (elem, "utype")
      val xtype = Xml.attrVal (elem, "xtype")
      val desc = getDescOpt elem
      val nullSentinel =
        case findDirectChild (elem, "VALUES") of
          NONE => NONE
        | SOME vElem => Xml.attrVal (vElem, "null")
      val tnull =
        case (colType, nullSentinel) of
          (FitsTable.ColByte, SOME ns) => (SOME (parseInt64Full (ctx, ns)) handle AstroError.AstroError _ => NONE)
        | (FitsTable.ColInt16, SOME ns) => (SOME (parseInt64Full (ctx, ns)) handle AstroError.AstroError _ => NONE)
        | (FitsTable.ColInt32, SOME ns) => (SOME (parseInt64Full (ctx, ns)) handle AstroError.AstroError _ => NONE)
        | (FitsTable.ColInt64, SOME ns) => (SOME (parseInt64Full (ctx, ns)) handle AstroError.AstroError _ => NONE)
        | _ => NONE
      val vo : votable_field = {
        id = id,
        name = name,
        datatypeName = dtName,
        arraysize = arrOpt,
        unit = unit,
        ucd = ucd,
        utype = utype,
        xtype = xtype,
        description = desc
      }
      val spec : FitsTable.column_spec = {
        name = name,
        colType = colType,
        repeat = rep,
        tdim = tdim,
        unit = unit,
        tscale = NONE,
        tzero = NONE,
        tnull = tnull,
        tdisp = NONE,
        comment = desc
      }
    in
      {
        vo = vo,
        spec = spec,
        arr = arr,
        isUnicode = (dtName = "unicodeChar"),
        nullSentinel = nullSentinel
      }
    end

  (* ---- UTF-16BE <-> UTF-8 for VOTable unicodeChar ---- *)

  fun utf8ToUtf16Units (ctx : string, s : string) : int list =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          case Utf8.decode (s, i) of
            NONE => formatErr (ctx, "invalid UTF-8 in unicodeChar cell")
          | SOME (cp, len) =>
              if cp <= 0xFFFF then loop (i + len, cp :: acc)
              else
                let
                  val u = cp - 0x10000
                  val hi = 0xD800 + (u div 0x400)
                  val lo = 0xDC00 + (u mod 0x400)
                in
                  loop (i + len, lo :: hi :: acc)
                end
    in
      loop (0, [])
    end

  fun utf16UnitsToUtf8 (units : int list) : string =
    let
      fun loop ([], acc) = String.concat (List.rev acc)
        | loop (u1 :: rest, acc) =
            if u1 >= 0xD800 andalso u1 <= 0xDBFF then
              (case rest of
                 u2 :: rest2 =>
                   if u2 >= 0xDC00 andalso u2 <= 0xDFFF then
                     let
                       val cp = 0x10000 + (u1 - 0xD800) * 0x400 + (u2 - 0xDC00)
                     in
                       loop (rest2, Utf8.encode cp :: acc)
                     end
                   else
                     loop (rest, Utf8.encode Utf8.replacement :: acc)
               | [] => loop ([], Utf8.encode Utf8.replacement :: acc))
            else if u1 >= 0xDC00 andalso u1 <= 0xDFFF then
              loop (rest, Utf8.encode Utf8.replacement :: acc)
            else
              loop (rest, Utf8.encode u1 :: acc)
    in
      loop (units, [])
    end

  fun stripTrailingChar (c : char, s : string) : string =
    let
      val n = String.size s
      fun findEnd i =
        if i <= 0 then 0
        else if String.sub (s, i - 1) = c then findEnd (i - 1)
        else i
      val e = findEnd n
    in
      if e = n then s else String.substring (s, 0, e)
    end

  (* ---- TABLEDATA Cell Parsing ---- *)

  fun parseBoolToken (ctx, tok) : bool option =
    case lowerAscii tok of
      "t" => SOME true
    | "true" => SOME true
    | "1" => SOME true
    | "f" => SOME false
    | "false" => SOME false
    | "0" => SOME false
    | "?" => NONE
    | "" => NONE
    | _ => formatErr (ctx, "invalid boolean token in TABLEDATA: '" ^ tok ^ "'")

  fun parseTabledataCell (ctx : string, pf : parsed_field, text : string) : FitsTable.cell =
    let
      val dt = #datatypeName (#vo pf)
      val arr = #arr pf
      val trimmed = trimAscii text
      val isNullSentinel =
        case #nullSentinel pf of
          SOME ns => trimmed = trimAscii ns
        | NONE => false
      fun expectCount (nToks : int) =
        case arr of
          ArrScalar =>
            if nToks = 1 then ()
            else formatErr (ctx, "expected 1 value for scalar column '" ^ #name (#vo pf) ^ "'")
        | ArrFixed {count, ...} =>
            if nToks = count then ()
            else formatErr (ctx, "expected " ^ fmtInt count ^ " values for column '" ^ #name (#vo pf) ^ "'")
        | ArrVar _ => ()
    in
      if dt = "char" orelse dt = "unicodeChar" then
        if isNullSentinel then FitsTable.NullCell
        else FitsTable.AsciiCell text
      else if trimmed = "" orelse isNullSentinel then
        FitsTable.NullCell
      else
        case dt of
          "boolean" =>
            let
              val toks = splitWhitespace trimmed
              val _ = expectCount (List.length toks)
              val boolOpts = List.map (fn tok => parseBoolToken (ctx, tok)) toks
            in
              case (arr, boolOpts) of
                (ArrScalar, [NONE]) => FitsTable.NullCell
              | _ =>
                  if List.all isSome boolOpts then
                    FitsTable.LogicalCell (Vector.fromList (List.map valOf boolOpts))
                  else if List.all (fn x => not (isSome x)) boolOpts then
                    FitsTable.NullCell
                  else
                    FitsTable.LogicalCell (Vector.fromList (List.map (fn x => getOpt (x, false)) boolOpts))
            end
        | "bit" =>
            let
              val bitsRev =
                CharVector.foldl (fn (ch, acc) =>
                  if isWs ch then acc
                  else if ch = #"1" then true :: acc
                  else if ch = #"0" then false :: acc
                  else formatErr (ctx, "invalid bit character in TABLEDATA: '" ^ String.str ch ^ "'"))
                  [] trimmed
              val bits = List.rev bitsRev
              val _ = expectCount (List.length bits)
            in
              FitsTable.BitCell (Vector.fromList bits)
            end
        | "unsignedByte" =>
            let
              val toks = splitWhitespace trimmed
              val _ = expectCount (List.length toks)
              val bytes = List.map (fn tok =>
                let val v = parseIntFull (ctx, tok) in
                  if v < 0 orelse v > 255 then
                    formatErr (ctx, "unsignedByte out of [0, 255]: " ^ tok)
                  else Word8.fromInt v
                end) toks
            in
              FitsTable.ByteCell (Word8Vector.fromList bytes)
            end
        | "short" =>
            let
              val toks = splitWhitespace trimmed
              val _ = expectCount (List.length toks)
              val vals = List.map (fn tok =>
                let val v = parseIntFull (ctx, tok) in
                  if v < ~32768 orelse v > 32767 then
                    formatErr (ctx, "short out of [-32768, 32767]: " ^ tok)
                  else v
                end) toks
            in
              FitsTable.Int16Cell (Vector.fromList vals)
            end
        | "int" =>
            let
              val toks = splitWhitespace trimmed
              val _ = expectCount (List.length toks)
              val vals = List.map (fn tok => parseInt32Full (ctx, tok)) toks
            in
              FitsTable.Int32Cell (Vector.fromList vals)
            end
        | "long" =>
            let
              val toks = splitWhitespace trimmed
              val _ = expectCount (List.length toks)
              val vals = List.map (fn tok => parseInt64Full (ctx, tok)) toks
            in
              FitsTable.Int64Cell (Vector.fromList vals)
            end
        | "float" =>
            let
              val toks = splitWhitespace trimmed
              val _ = expectCount (List.length toks)
              val vals = List.map (fn tok => parseRealStr (ctx, tok)) toks
            in
              case (arr, vals) of
                (ArrScalar, [v]) =>
                  if Real.isNan v then FitsTable.NullCell
                  else FitsTable.Float32Cell (Vector.fromList [v])
              | _ => FitsTable.Float32Cell (Vector.fromList vals)
            end
        | "double" =>
            let
              val toks = splitWhitespace trimmed
              val _ = expectCount (List.length toks)
              val vals = List.map (fn tok => parseRealStr (ctx, tok)) toks
            in
              case (arr, vals) of
                (ArrScalar, [v]) =>
                  if Real.isNan v then FitsTable.NullCell
                  else FitsTable.Float64Cell (Vector.fromList [v])
              | _ => FitsTable.Float64Cell (Vector.fromList vals)
            end
        | "floatComplex" =>
            let
              val toks = splitWhitespace trimmed
              val nToks = List.length toks
              val _ =
                if nToks mod 2 <> 0 then
                  formatErr (ctx, "odd number of components in floatComplex cell")
                else expectCount (nToks div 2)
              fun pairUp ([], acc) = List.rev acc
                | pairUp (a :: b :: rest, acc) =
                    pairUp (rest, {re = parseRealStr (ctx, a), im = parseRealStr (ctx, b)} :: acc)
                | pairUp _ = formatErr (ctx, "invalid floatComplex cell")
              val vals = pairUp (toks, [])
            in
              case (arr, vals) of
                (ArrScalar, [{re, im}]) =>
                  if Real.isNan re andalso Real.isNan im then FitsTable.NullCell
                  else FitsTable.Complex32Cell (Vector.fromList [{re = re, im = im}])
              | _ => FitsTable.Complex32Cell (Vector.fromList vals)
            end
        | "doubleComplex" =>
            let
              val toks = splitWhitespace trimmed
              val nToks = List.length toks
              val _ =
                if nToks mod 2 <> 0 then
                  formatErr (ctx, "odd number of components in doubleComplex cell")
                else expectCount (nToks div 2)
              fun pairUp ([], acc) = List.rev acc
                | pairUp (a :: b :: rest, acc) =
                    pairUp (rest, {re = parseRealStr (ctx, a), im = parseRealStr (ctx, b)} :: acc)
                | pairUp _ = formatErr (ctx, "invalid doubleComplex cell")
              val vals = pairUp (toks, [])
            in
              case (arr, vals) of
                (ArrScalar, [{re, im}]) =>
                  if Real.isNan re andalso Real.isNan im then FitsTable.NullCell
                  else FitsTable.Complex64Cell (Vector.fromList [{re = re, im = im}])
              | _ => FitsTable.Complex64Cell (Vector.fromList vals)
            end
        | _ => formatErr (ctx, "unsupported VOTable datatype '" ^ dt ^ "'")
    end

  (* ---- BINARY / BINARY2 Cell Decoding ---- *)

  fun readCountedLen (ctx : string, lim : AstroError.limits, r : ByteReader.t) : int * ByteReader.t =
    let
      val (w, r1) = ByteReader.readU32BE r
      val n32 = Binary.word32ToInt32 w
      val n = Int32.toInt n32
      val _ =
        if n < 0 then
          formatErr (ctx, "negative variable-length array count in BINARY stream: " ^ fmtInt n)
        else ()
      val _ =
        if IntInf.fromInt n > #maxElements lim then
          limitErr (ctx, "variable-length array count exceeds maxElements")
        else ()
    in
      (n, r1)
    end

  fun readBinaryCell (ctx : string, lim : AstroError.limits, pf : parsed_field, isNull : bool, r : ByteReader.t)
      : FitsTable.cell * ByteReader.t =
    let
      val dt = #datatypeName (#vo pf)
      val arr = #arr pf
      val (nElems, r1) =
        case arr of
          ArrScalar => (1, r)
        | ArrFixed {count, ...} => (count, r)
        | ArrVar _ => readCountedLen (ctx, lim, r)

      fun checkBytes (elemBytes : int) =
        let
          val need = IntInf.fromInt nElems * IntInf.fromInt elemBytes
        in
          if need > IntInf.fromInt (ByteReader.remaining r1) then
            formatErr (ctx, "truncated VOTable BINARY/BINARY2 stream")
          else ()
        end

      fun readI16BE rr =
        let
          val (u, rr1) = ByteReader.readU16BE rr
          val v = if u >= 32768 then u - 65536 else u
        in
          (v, rr1)
        end

      fun readI32BE rr =
        let
          val (w, rr1) = ByteReader.readU32BE rr
        in
          (Binary.word32ToInt32 w, rr1)
        end

      fun readI64BE rr =
        let
          val (w, rr1) = ByteReader.readU64BE rr
          val hi = Word64.toLargeInt (Word64.>> (w, 0w63))
          val low = Word64.toLargeInt (Word64.andb (w, 0wx7FFFFFFFFFFFFFFF))
          val signedInf = if hi = 0 then low else low - IntInf.<< (1, 0w63)
        in
          (Int64.fromLarge signedInf, rr1)
        end

      fun readRepeated (k, stepFn, rr, acc) =
        if k <= 0 then (List.rev acc, rr)
        else
          let val (v, rr1) = stepFn rr
          in readRepeated (k - 1, stepFn, rr1, v :: acc) end
    in
      if dt = "bit" then
        let
          val nBytes = (nElems + 7) div 8
          val _ =
            if nBytes > ByteReader.remaining r1 then
              formatErr (ctx, "truncated VOTable BINARY/BINARY2 bit stream")
            else ()
          val (sl, r2) = ByteReader.readSlice (r1, nBytes)
        in
          if isNull then (FitsTable.NullCell, r2)
          else
            let
              val bits = Vector.tabulate (nElems, fn i =>
                let
                  val byteIdx = i div 8
                  val bitOff = 7 - (i mod 8)
                  val b = Word8.toInt (Word8VectorSlice.sub (sl, byteIdx))
                  val mask = Word8.toInt (Word8.<< (0wx1, Word.fromInt bitOff))
                in
                  Word8.andb (Word8.fromInt b, Word8.fromInt mask) <> 0wx0
                end)
            in
              (FitsTable.BitCell bits, r2)
            end
        end
      else if dt = "char" then
        let
          val _ = checkBytes 1
          val (bytes, r2) = ByteReader.readBytes (r1, nElems)
        in
          if isNull then (FitsTable.NullCell, r2)
          else
            let
              val raw = Byte.bytesToString bytes
              val s =
                case arr of
                  ArrVar _ => raw
                | _ => stripTrailingChar (#"\000", raw)
            in
              (FitsTable.AsciiCell s, r2)
            end
        end
      else if dt = "unicodeChar" then
        let
          val _ = checkBytes 2
          val (units, r2) = readRepeated (nElems, ByteReader.readU16BE, r1, [])
        in
          if isNull then (FitsTable.NullCell, r2)
          else
            let
              val trimmedUnits =
                case arr of
                  ArrVar _ => units
                | _ =>
                    let
                      fun dropTrail [] = []
                        | dropTrail (0 :: xs) = dropTrail xs
                        | dropTrail xs = List.rev xs
                    in
                      dropTrail (List.rev units)
                    end
            in
              (FitsTable.AsciiCell (utf16UnitsToUtf8 trimmedUnits), r2)
            end
        end
      else if dt = "boolean" then
        let
          val _ = checkBytes 1
          val (bytes, r2) = ByteReader.readBytes (r1, nElems)
        in
          if isNull then (FitsTable.NullCell, r2)
          else
            let
              fun decodeByte b =
                case Word8.toInt b of
                  84 => SOME true   (* 'T' *)
                | 116 => SOME true  (* 't' *)
                | 49 => SOME true   (* '1' *)
                | 70 => SOME false  (* 'F' *)
                | 102 => SOME false (* 'f' *)
                | 48 => SOME false  (* '0' *)
                | 0 => NONE
                | 63 => NONE        (* '?' *)
                | 32 => NONE        (* ' ' *)
                | c => formatErr (ctx, "invalid boolean byte in BINARY stream: " ^ fmtInt c)
              val boolOpts = List.tabulate (nElems, fn i => decodeByte (Word8Vector.sub (bytes, i)))
            in
              case (arr, boolOpts) of
                (ArrScalar, [NONE]) => (FitsTable.NullCell, r2)
              | _ =>
                  if List.all isSome boolOpts then
                    (FitsTable.LogicalCell (Vector.fromList (List.map valOf boolOpts)), r2)
                  else if List.all (fn x => not (isSome x)) boolOpts then
                    (FitsTable.NullCell, r2)
                  else
                    (FitsTable.LogicalCell (Vector.fromList (List.map (fn x => getOpt (x, false)) boolOpts)), r2)
            end
        end
      else if dt = "unsignedByte" then
        let
          val _ = checkBytes 1
          val (bytes, r2) = ByteReader.readBytes (r1, nElems)
        in
          if isNull then (FitsTable.NullCell, r2)
          else (FitsTable.ByteCell bytes, r2)
        end
      else if dt = "short" then
        let
          val _ = checkBytes 2
          val (vals, r2) = readRepeated (nElems, readI16BE, r1, [])
        in
          if isNull then (FitsTable.NullCell, r2)
          else (FitsTable.Int16Cell (Vector.fromList vals), r2)
        end
      else if dt = "int" then
        let
          val _ = checkBytes 4
          val (vals, r2) = readRepeated (nElems, readI32BE, r1, [])
        in
          if isNull then (FitsTable.NullCell, r2)
          else (FitsTable.Int32Cell (Vector.fromList vals), r2)
        end
      else if dt = "long" then
        let
          val _ = checkBytes 8
          val (vals, r2) = readRepeated (nElems, readI64BE, r1, [])
        in
          if isNull then (FitsTable.NullCell, r2)
          else (FitsTable.Int64Cell (Vector.fromList vals), r2)
        end
      else if dt = "float" then
        let
          val _ = checkBytes 4
          val (vals, r2) = readRepeated (nElems, ByteReader.readF32BE, r1, [])
        in
          if isNull then (FitsTable.NullCell, r2)
          else
            case (arr, vals) of
              (ArrScalar, [v]) =>
                if Real.isNan v then (FitsTable.NullCell, r2)
                else (FitsTable.Float32Cell (Vector.fromList [v]), r2)
            | _ => (FitsTable.Float32Cell (Vector.fromList vals), r2)
        end
      else if dt = "double" then
        let
          val _ = checkBytes 8
          val (vals, r2) = readRepeated (nElems, ByteReader.readF64BE, r1, [])
        in
          if isNull then (FitsTable.NullCell, r2)
          else
            case (arr, vals) of
              (ArrScalar, [v]) =>
                if Real.isNan v then (FitsTable.NullCell, r2)
                else (FitsTable.Float64Cell (Vector.fromList [v]), r2)
            | _ => (FitsTable.Float64Cell (Vector.fromList vals), r2)
        end
      else if dt = "floatComplex" then
        let
          val _ = checkBytes 8
          fun readC32 rr =
            let
              val (re, rr1) = ByteReader.readF32BE rr
              val (im, rr2) = ByteReader.readF32BE rr1
            in
              ({re = re, im = im}, rr2)
            end
          val (vals, r2) = readRepeated (nElems, readC32, r1, [])
        in
          if isNull then (FitsTable.NullCell, r2)
          else
            case (arr, vals) of
              (ArrScalar, [{re, im}]) =>
                if Real.isNan re andalso Real.isNan im then (FitsTable.NullCell, r2)
                else (FitsTable.Complex32Cell (Vector.fromList [{re = re, im = im}]), r2)
            | _ => (FitsTable.Complex32Cell (Vector.fromList vals), r2)
        end
      else if dt = "doubleComplex" then
        let
          val _ = checkBytes 16
          fun readC64 rr =
            let
              val (re, rr1) = ByteReader.readF64BE rr
              val (im, rr2) = ByteReader.readF64BE rr1
            in
              ({re = re, im = im}, rr2)
            end
          val (vals, r2) = readRepeated (nElems, readC64, r1, [])
        in
          if isNull then (FitsTable.NullCell, r2)
          else
            case (arr, vals) of
              (ArrScalar, [{re, im}]) =>
                if Real.isNan re andalso Real.isNan im then (FitsTable.NullCell, r2)
                else (FitsTable.Complex64Cell (Vector.fromList [{re = re, im = im}]), r2)
            | _ => (FitsTable.Complex64Cell (Vector.fromList vals), r2)
        end
      else formatErr (ctx, "unsupported VOTable datatype '" ^ dt ^ "'")
    end

  fun isZeroByteField (pf : parsed_field) : bool =
    case #arr pf of
      ArrFixed {count = 0, ...} => true
    | _ => false

  fun parseStreamBinary (ctx : string, lim : AstroError.limits, fields : parsed_field list,
                         isBinary2 : bool, streamElem : Xml.element) : FitsTable.t =
    let
      val _ =
        case Xml.attrVal (streamElem, "href") of
          SOME _ => unsuppErr (ctx, "external VOTable STREAM href is not supported")
        | NONE => ()
      val _ =
        case Xml.attrVal (streamElem, "encoding") of
          NONE => ()
        | SOME enc =>
            if lowerAscii (trimAscii enc) = "base64" then ()
            else unsuppErr (ctx, "unsupported STREAM encoding '" ^ enc ^ "'")
      val b64Text = Xml.textContent streamElem
      val _ =
        if IntInf.fromInt (String.size b64Text) > #maxFileBytes lim then
          limitErr (ctx, "VOTable STREAM base64 length exceeds maxFileBytes")
        else ()
      val bytes =
        case Base64.decode b64Text of
          SOME v => v
        | NONE => formatErr (ctx, "invalid Base64 in VOTable STREAM")
      val totalBytes = Word8Vector.length bytes
      val _ =
        if IntInf.fromInt totalBytes > #maxFileBytes lim orelse IntInf.fromInt totalBytes > #maxHeapBytes lim then
          limitErr (ctx, "decoded VOTable BINARY stream exceeds limits")
        else ()
      val nCols = List.length fields
      val _ =
        if nCols = 0 then
          if totalBytes = 0 then ()
          else formatErr (ctx, "non-empty BINARY stream for 0-column table")
        else if not isBinary2 andalso List.all isZeroByteField fields andalso totalBytes > 0 then
          formatErr (ctx, "non-empty BINARY stream for 0-byte row schema")
        else ()
      val nullMaskBytes = if isBinary2 then (nCols + 7) div 8 else 0
      val colArrs = Vector.fromList (List.map (fn _ => DynArray.new (16, FitsTable.NullCell)) fields)
      val fieldVec = Vector.fromList fields
      val r0 = ByteReader.fromVector bytes

      fun readRow (rowIdx : int, r : ByteReader.t) : int =
        if ByteReader.isEmpty r then rowIdx
        else
          let
            val _ =
              if rowIdx >= #maxTableRows lim then
                limitErr (ctx, "VOTable row count exceeds maxTableRows " ^ fmtInt (#maxTableRows lim))
              else ()
            val (maskSliceOpt, r1) =
              if isBinary2 then
                if ByteReader.remaining r < nullMaskBytes then
                  formatErr (ctx, "truncated BINARY2 null bitmask")
                else
                  let val (sl, rr) = ByteReader.readSlice (r, nullMaskBytes)
                  in (SOME sl, rr) end
              else (NONE, r)
            fun colIsNull (j : int) : bool =
              case maskSliceOpt of
                NONE => false
              | SOME sl =>
                  let
                    val b = Word8VectorSlice.sub (sl, j div 8)
                    val bitMask = Word8.>> (0wx80, Word.fromInt (j mod 8))
                  in
                    Word8.andb (b, bitMask) <> 0wx0
                  end
            fun readCols (j : int, rr : ByteReader.t) : ByteReader.t =
              if j >= nCols then rr
              else
                let
                  val pf = Vector.sub (fieldVec, j)
                  val (cell, rr') = readBinaryCell (ctx, lim, pf, colIsNull j, rr)
                in
                  DynArray.push (Vector.sub (colArrs, j), cell);
                  readCols (j + 1, rr')
                end
            val rNext = readCols (0, r1)
          in
            readRow (rowIdx + 1, rNext)
          end

      val _ =
        readRow (0, r0)
        handle ByteReader.Truncated _ =>
          formatErr (ctx, "truncated VOTable BINARY/BINARY2 stream")

      val cols = List.tabulate (nCols, fn j => {
        spec = #spec (Vector.sub (fieldVec, j)),
        cells = DynArray.toVector (Vector.sub (colArrs, j))
      })
    in
      if nCols = 0 then FitsTable.empty []
      else FitsTable.fromColumns cols
    end

  fun parseTableElement (ctx : string, lim : AstroError.limits, inheritedCoosys : votable_coosys list,
                         tblElem : Xml.element) : votable_table =
    let
      val id = Xml.attrVal (tblElem, "ID")
      val name = Xml.attrVal (tblElem, "name")
      val desc = getDescOpt tblElem
      val localCoosys = List.map (fn ce => parseCoosysElem (ctx, ce)) (findDirectChildren (tblElem, "COOSYS"))
      val allCoosys = inheritedCoosys @ localCoosys
      val fieldElems = findDirectChildren (tblElem, "FIELD")
      val nCols = List.length fieldElems
      val _ =
        if nCols > #maxTableCols lim then
          limitErr (ctx, "VOTable column count " ^ fmtInt nCols ^ " exceeds maxTableCols " ^ fmtInt (#maxTableCols lim))
        else ()
      val parsedFields = List.map (fn fe => parseFieldElem (ctx, fe)) fieldElems
      val dataElemOpt = findDirectChild (tblElem, "DATA")
      val fitsTbl =
        case dataElemOpt of
          NONE => FitsTable.empty (List.map #spec parsedFields)
        | SOME dataElem =>
            (case findDirectChild (dataElem, "TABLEDATA") of
               SOME tdElem =>
                 let
                   val trElems = findDirectChildren (tdElem, "TR")
                   val nRows = List.length trElems
                   val _ =
                     if nRows > #maxTableRows lim then
                       limitErr (ctx, "VOTable row count " ^ fmtInt nRows ^ " exceeds maxTableRows " ^ fmtInt (#maxTableRows lim))
                     else ()
                   val colArrs = Vector.fromList (List.map (fn _ => DynArray.new (nRows, FitsTable.NullCell)) parsedFields)
                   val fieldVec = Vector.fromList parsedFields
                   fun processTr trElem =
                     let
                       val tdList = findDirectChildren (trElem, "TD")
                       val _ =
                         if List.length tdList <> nCols then
                           formatErr (ctx, "VOTable <TR> TD count " ^ fmtInt (List.length tdList) ^
                                           " does not match FIELD count " ^ fmtInt nCols)
                         else ()
                       fun step (j, []) = ignore j
                         | step (j, td :: rest) =
                             let
                               val pf = Vector.sub (fieldVec, j)
                               val cell = parseTabledataCell (ctx, pf, Xml.textContent td)
                             in
                               DynArray.push (Vector.sub (colArrs, j), cell);
                               step (j + 1, rest)
                             end
                     in
                       step (0, tdList)
                     end
                   val _ = List.app processTr trElems
                 in
                   if nCols = 0 then FitsTable.empty []
                   else
                     FitsTable.fromColumns (List.tabulate (nCols, fn j => {
                       spec = #spec (Vector.sub (fieldVec, j)),
                       cells = DynArray.toVector (Vector.sub (colArrs, j))
                     }))
                 end
             | NONE =>
                 (case findDirectChild (dataElem, "BINARY2") of
                    SOME b2Elem =>
                      (case findDirectChild (b2Elem, "STREAM") of
                         SOME st => parseStreamBinary (ctx, lim, parsedFields, true, st)
                       | NONE => formatErr (ctx, "<BINARY2> missing <STREAM>"))
                  | NONE =>
                      (case findDirectChild (dataElem, "BINARY") of
                         SOME bElem =>
                           (case findDirectChild (bElem, "STREAM") of
                              SOME st => parseStreamBinary (ctx, lim, parsedFields, false, st)
                            | NONE => formatErr (ctx, "<BINARY> missing <STREAM>"))
                       | NONE => formatErr (ctx, "<DATA> contains no TABLEDATA, BINARY, or BINARY2"))))
    in
      {
        id = id,
        name = name,
        description = desc,
        fields = List.map #vo parsedFields,
        coosys = allCoosys,
        data = fitsTbl
      }
    end

  fun parseVotable (lim : AstroError.limits) (doc : Xml.document) : votable_doc =
    let
      val ctx = "AstroVo.parseVotable"
      val _ = AstroError.validateLimits lim
      val root = #root doc
      val _ = checkXmlDepth (ctx, #maxXmlDepth lim, root, 1)
      val _ =
        if elemIs (root, "VOTABLE") then ()
        else formatErr (ctx, "root element must be VOTABLE")
      val version = getOpt (Xml.attrVal (root, "version"), "1.4")
      val desc = getDescOpt root
      val rootCoosys = List.map (fn ce => parseCoosysElem (ctx, ce)) (findDirectChildren (root, "COOSYS"))

      fun collectResource (resElem : Xml.element, inheritedCoo : votable_coosys list, accRev : votable_table list) : votable_table list =
        let
          val resCoo = inheritedCoo @ List.map (fn ce => parseCoosysElem (ctx, ce)) (findDirectChildren (resElem, "COOSYS"))
          val directTables = List.map (fn te => parseTableElement (ctx, lim, resCoo, te)) (findDirectChildren (resElem, "TABLE"))
          val acc1 = List.revAppend (directTables, accRev)
        in
          List.foldl (fn (subRes, a) => collectResource (subRes, resCoo, a)) acc1 (findDirectChildren (resElem, "RESOURCE"))
        end

      val resources = findDirectChildren (root, "RESOURCE")
      val tablesRev = List.foldl (fn (re, acc) => collectResource (re, rootCoosys, acc)) [] resources
    in
      {
        version = version,
        description = desc,
        tables = List.rev tablesRev
      }
    end

  fun parseVotableString (lim : AstroError.limits) (xmlText : string) : votable_doc =
    let
      val ctx = "AstroVo.parseVotableString"
      val _ = AstroError.validateLimits lim
      val nBytes = IntInf.fromInt (String.size xmlText)
      val _ =
        if nBytes > #maxFileBytes lim then
          limitErr (ctx, "VOTable XML input size " ^ IntInf.toString nBytes ^
                         " exceeds maxFileBytes " ^ IntInf.toString (#maxFileBytes lim))
        else ()
      val maxIntCap : IntInf.int = 1073741824
      val cappedBytes =
        IntInf.toInt (IntInf.min (#maxFileBytes lim, maxIntCap))
      val xmlLimits : XmlConfig.limits = {
        maxInputBytes = SOME cappedBytes,
        maxElementDepth = SOME (#maxXmlDepth lim),
        maxEntityDepth = SOME 16,
        maxEntityExpansions = SOME 1000,
        maxExpandedBytes = SOME cappedBytes,
        maxAttributes = SOME 4096,
        maxTokenBytes = SOME cappedBytes,
        maxDtdStates = SOME 4096
      }
      val cfg = XmlConfig.withLimits xmlLimits XmlConfig.default
      val doc =
        Xml.parseWith cfg xmlText
        handle XmlPos.XmlError err =>
          (case #category err of
             XmlPos.Limit => limitErr (ctx, XmlPos.formatError err)
           | _ => formatErr (ctx, XmlPos.formatError err))
    in
      parseVotable lim doc
    end

  (* ---- VOTable Writer ---- *)

  fun cellToTabledataStr (ctx : string, pf : parsed_field, cell : FitsTable.cell) : string =
    case cell of
      FitsTable.NullCell => ""
    | FitsTable.LogicalCell v =>
        String.concatWith " " (List.tabulate (Vector.length v, fn i =>
          if Vector.sub (v, i) then "T" else "F"))
    | FitsTable.BitCell v =>
        String.implode (List.tabulate (Vector.length v, fn i =>
          if Vector.sub (v, i) then #"1" else #"0"))
    | FitsTable.ByteCell v =>
        String.concatWith " " (List.tabulate (Word8Vector.length v, fn i =>
          fmtInt (Word8.toInt (Word8Vector.sub (v, i)))))
    | FitsTable.Int16Cell v =>
        String.concatWith " " (List.tabulate (Vector.length v, fn i =>
          fmtInt (Vector.sub (v, i))))
    | FitsTable.Int32Cell v =>
        String.concatWith " " (List.tabulate (Vector.length v, fn i =>
          fmtInt32 (Vector.sub (v, i))))
    | FitsTable.Int64Cell v =>
        String.concatWith " " (List.tabulate (Vector.length v, fn i =>
          fmtInt64 (Vector.sub (v, i))))
    | FitsTable.AsciiCell s => s
    | FitsTable.Float32Cell v =>
        String.concatWith " " (List.tabulate (Vector.length v, fn i =>
          fmtReal32 (Vector.sub (v, i))))
    | FitsTable.Float64Cell v =>
        String.concatWith " " (List.tabulate (Vector.length v, fn i =>
          fmtReal64 (Vector.sub (v, i))))
    | FitsTable.Complex32Cell v =>
        String.concatWith " " (List.tabulate (Vector.length v, fn i =>
          let val {re, im} = Vector.sub (v, i)
          in fmtReal32 re ^ " " ^ fmtReal32 im end))
    | FitsTable.Complex64Cell v =>
        String.concatWith " " (List.tabulate (Vector.length v, fn i =>
          let val {re, im} = Vector.sub (v, i)
          in fmtReal64 re ^ " " ^ fmtReal64 im end))

  fun writeBinaryCell (ctx : string, buf : ByteBuf.t, pf : parsed_field, cell : FitsTable.cell) : unit =
    let
      val dt = #datatypeName (#vo pf)
      val arr = #arr pf
      val fixedCountOpt =
        case arr of
          ArrScalar => SOME 1
        | ArrFixed {count, ...} => SOME count
        | ArrVar _ => NONE
      fun writeLenIfVar (n : int) =
        case fixedCountOpt of
          SOME _ => ()
        | NONE => ByteBuf.pushU32BE (buf, Word32.fromInt n)
      fun targetCount (actual : int) : int =
        case fixedCountOpt of
          SOME r => r
        | NONE => actual
      fun writeI16BE (v : int) =
        let val u = if v < 0 then v + 65536 else v
        in ByteBuf.pushU16BE (buf, u) end
      fun writeI32BE (v : Int32.int) =
        ByteBuf.pushU32BE (buf, Binary.int32ToWord32 v)
      fun writeI64BE (v : Int64.int) =
        let
          val large = Int64.toLarge v
          val w = Word64.fromLargeInt large
        in
          ByteBuf.pushU64BEW (buf, w)
        end
    in
      case cell of
        FitsTable.NullCell =>
          (case fixedCountOpt of
             NONE => ByteBuf.pushU32BE (buf, 0w0)
           | SOME r =>
               if dt = "bit" then ByteBuf.pushZeros (buf, (r + 7) div 8)
               else if dt = "boolean" orelse dt = "char" orelse dt = "unsignedByte" then
                 ByteBuf.pushZeros (buf, r)
               else if dt = "short" orelse dt = "unicodeChar" then
                 ByteBuf.pushZeros (buf, 2 * r)
               else if dt = "int" then
                 ByteBuf.pushZeros (buf, 4 * r)
               else if dt = "long" then
                 ByteBuf.pushZeros (buf, 8 * r)
               else if dt = "float" then
                 let fun lp k = if k >= r then () else (ByteBuf.pushF32BE (buf, 0.0 / 0.0); lp (k + 1))
                 in lp 0 end
               else if dt = "double" then
                 let fun lp k = if k >= r then () else (ByteBuf.pushF64BE (buf, 0.0 / 0.0); lp (k + 1))
                 in lp 0 end
               else if dt = "floatComplex" then
                 let fun lp k = if k >= r then () else (ByteBuf.pushF32BE (buf, 0.0 / 0.0); ByteBuf.pushF32BE (buf, 0.0 / 0.0); lp (k + 1))
                 in lp 0 end
               else if dt = "doubleComplex" then
                 let fun lp k = if k >= r then () else (ByteBuf.pushF64BE (buf, 0.0 / 0.0); ByteBuf.pushF64BE (buf, 0.0 / 0.0); lp (k + 1))
                 in lp 0 end
               else formatErr (ctx, "unsupported datatype '" ^ dt ^ "'"))
      | FitsTable.LogicalCell v =>
          let
            val n = targetCount (Vector.length v)
            val _ = writeLenIfVar n
            fun lp i =
              if i >= n then ()
              else
                let val b = if i < Vector.length v then (if Vector.sub (v, i) then 0wx54 else 0wx46) else 0wx00
                in ByteBuf.pushByte (buf, b); lp (i + 1) end
          in lp 0 end
      | FitsTable.BitCell v =>
          let
            val n = targetCount (Vector.length v)
            val _ = writeLenIfVar n
            val nBytes = (n + 7) div 8
            fun lpByte bIdx =
              if bIdx >= nBytes then ()
              else
                let
                  fun accBits (bitPos, w) =
                    if bitPos >= 8 then w
                    else
                      let
                        val idx = bIdx * 8 + bitPos
                        val isSet = idx < n andalso idx < Vector.length v andalso Vector.sub (v, idx)
                        val w' = if isSet then Word8.orb (w, Word8.>> (0wx80, Word.fromInt bitPos)) else w
                      in accBits (bitPos + 1, w') end
                in
                  ByteBuf.pushByte (buf, accBits (0, 0wx0));
                  lpByte (bIdx + 1)
                end
          in lpByte 0 end
      | FitsTable.ByteCell v =>
          let
            val n = targetCount (Word8Vector.length v)
            val _ = writeLenIfVar n
            fun lp i =
              if i >= n then ()
              else (ByteBuf.pushByte (buf, if i < Word8Vector.length v then Word8Vector.sub (v, i) else 0wx0); lp (i + 1))
          in lp 0 end
      | FitsTable.Int16Cell v =>
          let
            val n = targetCount (Vector.length v)
            val _ = writeLenIfVar n
            fun lp i =
              if i >= n then ()
              else (writeI16BE (if i < Vector.length v then Vector.sub (v, i) else 0); lp (i + 1))
          in lp 0 end
      | FitsTable.Int32Cell v =>
          let
            val n = targetCount (Vector.length v)
            val _ = writeLenIfVar n
            fun lp i =
              if i >= n then ()
              else (writeI32BE (if i < Vector.length v then Vector.sub (v, i) else 0); lp (i + 1))
          in lp 0 end
      | FitsTable.Int64Cell v =>
          let
            val n = targetCount (Vector.length v)
            val _ = writeLenIfVar n
            fun lp i =
              if i >= n then ()
              else (writeI64BE (if i < Vector.length v then Vector.sub (v, i) else 0); lp (i + 1))
          in lp 0 end
      | FitsTable.AsciiCell s =>
          if #isUnicode pf then
            let
              val units = utf8ToUtf16Units (ctx, s)
              val n = targetCount (List.length units)
              val _ = writeLenIfVar n
              fun lp (i, us) =
                if i >= n then ()
                else
                  case us of
                    u :: rest => (ByteBuf.pushU16BE (buf, u); lp (i + 1, rest))
                  | [] => (ByteBuf.pushU16BE (buf, 0); lp (i + 1, []))
            in lp (0, units) end
          else
            let
              val n = targetCount (String.size s)
              val _ = writeLenIfVar n
              val slen = String.size s
              fun lp i =
                if i >= n then ()
                else
                  let val b = if i < slen then Word8.fromInt (Char.ord (String.sub (s, i))) else 0wx00
                  in ByteBuf.pushByte (buf, b); lp (i + 1) end
            in lp 0 end
      | FitsTable.Float32Cell v =>
          let
            val n = targetCount (Vector.length v)
            val _ = writeLenIfVar n
            fun lp i =
              if i >= n then ()
              else (ByteBuf.pushF32BE (buf, if i < Vector.length v then Vector.sub (v, i) else 0.0 / 0.0); lp (i + 1))
          in lp 0 end
      | FitsTable.Float64Cell v =>
          let
            val n = targetCount (Vector.length v)
            val _ = writeLenIfVar n
            fun lp i =
              if i >= n then ()
              else (ByteBuf.pushF64BE (buf, if i < Vector.length v then Vector.sub (v, i) else 0.0 / 0.0); lp (i + 1))
          in lp 0 end
      | FitsTable.Complex32Cell v =>
          let
            val n = targetCount (Vector.length v)
            val _ = writeLenIfVar n
            fun lp i =
              if i >= n then ()
              else
                let val {re, im} = if i < Vector.length v then Vector.sub (v, i) else {re = 0.0 / 0.0, im = 0.0 / 0.0}
                in ByteBuf.pushF32BE (buf, re); ByteBuf.pushF32BE (buf, im); lp (i + 1) end
          in lp 0 end
      | FitsTable.Complex64Cell v =>
          let
            val n = targetCount (Vector.length v)
            val _ = writeLenIfVar n
            fun lp i =
              if i >= n then ()
              else
                let val {re, im} = if i < Vector.length v then Vector.sub (v, i) else {re = 0.0 / 0.0, im = 0.0 / 0.0}
                in ByteBuf.pushF64BE (buf, re); ByteBuf.pushF64BE (buf, im); lp (i + 1) end
          in lp 0 end
    end

  fun toVotableXml (enc : votable_encoding) (doc : votable_doc) : Xml.document =
    let
      val ctx = "AstroVo.toVotableXml"
      val vo = XmlBuild.ns {prefix = NONE, uri = votableNsUri}
      val el = #el vo
      val node = #node vo
      val attr = XmlBuild.attr

      fun optAttr (name, SOME v) = [attr (name, v)]
        | optAttr (_, NONE) = []

      fun descNodes (SOME d) = [node "DESCRIPTION" [] [XmlBuild.txt d]]
        | descNodes NONE = []

      fun buildCoosys (c : votable_coosys) : Xml.node =
        node "COOSYS" (
          [attr ("ID", #id c), attr ("system", #system c)] @
          optAttr ("equinox", #equinox c) @
          optAttr ("epoch", #epoch c)
        ) []

      fun buildField (f : votable_field) : Xml.node =
        node "FIELD" (
          optAttr ("ID", #id f) @
          [attr ("name", #name f), attr ("datatype", #datatypeName f)] @
          optAttr ("arraysize", #arraysize f) @
          optAttr ("unit", #unit f) @
          optAttr ("ucd", #ucd f) @
          optAttr ("utype", #utype f) @
          optAttr ("xtype", #xtype f)
        ) (descNodes (#description f))

      fun buildTable (t : votable_table) : Xml.node =
        let
          val fields = #fields t
          val tbl = #data t
          val nCols = FitsTable.ncols tbl
          val nRows = FitsTable.nrows tbl
          val _ =
            if List.length fields <> nCols then
              invalidArg (ctx, "votable_table fields count does not match FitsTable ncols")
            else ()
          val parsedFields = List.map (fn f =>
            let
              val dt = parseDatatype (ctx, #datatypeName f)
              val (rep, tdim) = arraysizeToRepeatAndTdim (ctx, #arraysize f)
              val arr = parseArraysize (ctx, #arraysize f)
            in
              {
                vo = f,
                spec = {
                  name = #name f, colType = dt, repeat = rep, tdim = tdim,
                  unit = #unit f, tscale = NONE, tzero = NONE, tnull = NONE,
                  tdisp = NONE, comment = #description f
                },
                arr = arr,
                isUnicode = (#datatypeName f = "unicodeChar"),
                nullSentinel = NONE
              }
            end) fields
          val colData = Vector.fromList (List.map (fn f => FitsTable.getColumn (tbl, #name f)) fields)
          val pfVec = Vector.fromList parsedFields

          val dataNode =
            case enc of
              VoTableData =>
                let
                  val trNodes = List.tabulate (nRows, fn r =>
                    let
                      val tdNodes = List.tabulate (nCols, fn c =>
                        let
                          val cell = Vector.sub (Vector.sub (colData, c), r)
                          val s = cellToTabledataStr (ctx, Vector.sub (pfVec, c), cell)
                        in
                          if s = "" then node "TD" [] []
                          else node "TD" [] [XmlBuild.txt s]
                        end)
                    in
                      node "TR" [] tdNodes
                    end)
                in
                  node "DATA" [] [node "TABLEDATA" [] trNodes]
                end
            | VoBinary =>
                let
                  val buf = ByteBuf.new (Int.max (64, nRows * nCols * 8))
                  fun writeRow r =
                    if r >= nRows then ()
                    else
                      let
                        fun writeCol c =
                          if c >= nCols then ()
                          else
                            (writeBinaryCell (ctx, buf, Vector.sub (pfVec, c),
                                              Vector.sub (Vector.sub (colData, c), r));
                             writeCol (c + 1))
                      in
                        writeCol 0;
                        writeRow (r + 1)
                      end
                  val _ = writeRow 0
                  val b64 = Base64.encode (ByteBuf.toVector buf)
                  val streamNode =
                    if b64 = "" then node "STREAM" [attr ("encoding", "base64")] []
                    else node "STREAM" [attr ("encoding", "base64")] [XmlBuild.txt b64]
                in
                  node "DATA" [] [node "BINARY" [] [streamNode]]
                end
            | VoBinary2 =>
                let
                  val nullMaskBytes = (nCols + 7) div 8
                  val buf = ByteBuf.new (Int.max (64, nRows * (nullMaskBytes + nCols * 8)))
                  fun writeRow r =
                    if r >= nRows then ()
                    else
                      let
                        fun writeMaskByte bIdx =
                          if bIdx >= nullMaskBytes then ()
                          else
                            let
                              fun accBits (bitPos, w) =
                                if bitPos >= 8 then w
                                else
                                  let
                                    val c = bIdx * 8 + bitPos
                                    val isNull =
                                      if c < nCols then
                                        case Vector.sub (Vector.sub (colData, c), r) of
                                          FitsTable.NullCell => true
                                        | _ => false
                                      else false
                                    val w' = if isNull then Word8.orb (w, Word8.>> (0wx80, Word.fromInt bitPos)) else w
                                  in
                                    accBits (bitPos + 1, w')
                                  end
                            in
                              ByteBuf.pushByte (buf, accBits (0, 0wx0));
                              writeMaskByte (bIdx + 1)
                            end
                        fun writeCol c =
                          if c >= nCols then ()
                          else
                            (writeBinaryCell (ctx, buf, Vector.sub (pfVec, c),
                                              Vector.sub (Vector.sub (colData, c), r));
                             writeCol (c + 1))
                      in
                        writeMaskByte 0;
                        writeCol 0;
                        writeRow (r + 1)
                      end
                  val _ = writeRow 0
                  val b64 = Base64.encode (ByteBuf.toVector buf)
                  val streamNode =
                    if b64 = "" then node "STREAM" [attr ("encoding", "base64")] []
                    else node "STREAM" [attr ("encoding", "base64")] [XmlBuild.txt b64]
                in
                  node "DATA" [] [node "BINARY2" [] [streamNode]]
                end
        in
          node "TABLE" (
            optAttr ("ID", #id t) @
            optAttr ("name", #name t)
          ) (descNodes (#description t) @ List.map buildField fields @ [dataNode])
        end

      val verStr = if trimAscii (#version doc) = "" then "1.4" else #version doc
      val resourceNodes =
        case #tables doc of
          [] => [node "RESOURCE" [] []]
        | ts =>
            List.map (fn t =>
              node "RESOURCE" [] (List.map buildCoosys (#coosys t) @ [buildTable t])
            ) ts
      val rootElem =
        el "VOTABLE" [#decl vo, attr ("version", verStr)]
          (descNodes (#description doc) @ resourceNodes)
    in
      XmlBuild.doc rootElem
    end

  fun fromFitsTable {name : string option, coosys : votable_coosys list, table : FitsTable.t} : votable_table =
    let
      val specs = FitsTable.schema table
      fun specToField (sp : FitsTable.column_spec) : votable_field =
        let
          val dtName = datatypeToVoName (#colType sp)
          val arrSize =
            case (#repeat sp, #tdim sp) of
              (FitsTable.Fixed 1, NONE) =>
                if #colType sp = FitsTable.ColAscii then SOME "1" else NONE
            | (FitsTable.Fixed r, NONE) => SOME (fmtInt r)
            | (FitsTable.Fixed _, SOME dims) =>
                SOME (String.concatWith "x" (List.map fmtInt dims))
            | (FitsTable.VarArray32 m, NONE) =>
                if m > 0 then SOME (fmtInt m ^ "*") else SOME "*"
            | (FitsTable.VarArray64 m, NONE) =>
                if m > 0 then SOME (fmtInt m ^ "*") else SOME "*"
            | (FitsTable.VarArray32 _, SOME dims) =>
                SOME (String.concatWith "x" (List.map fmtInt dims) ^ "*")
            | (FitsTable.VarArray64 _, SOME dims) =>
                SOME (String.concatWith "x" (List.map fmtInt dims) ^ "*")
        in
          {
            id = NONE,
            name = #name sp,
            datatypeName = dtName,
            arraysize = arrSize,
            unit = #unit sp,
            ucd = NONE,
            utype = NONE,
            xtype = NONE,
            description = #comment sp
          }
        end
    in
      {
        id = NONE,
        name = name,
        description = NONE,
        fields = List.map specToField specs,
        coosys = coosys,
        data = table
      }
    end

  (* ======================================================================== *)
  (* ==== 2. DS9 & CRTF Astronomical Regions                             ==== *)
  (* ======================================================================== *)

  fun frameToDs9Name (f : AstroFrame.frame) : string =
    case f of
      AstroFrame.ICRS => "icrs"
    | AstroFrame.FK5 _ => "fk5"
    | AstroFrame.FK4 _ => "fk4"
    | AstroFrame.Galactic => "galactic"
    | AstroFrame.Supergalactic => "supergalactic"
    | AstroFrame.GeocentricMeanEcliptic _ => "ecliptic"
    | AstroFrame.GeocentricTrueEcliptic _ => "ecliptic"
    | AstroFrame.HeliocentricMeanEcliptic _ => "ecliptic"
    | AstroFrame.BarycentricMeanEcliptic _ => "ecliptic"
    | _ => "icrs"

  fun frameToCrtfName (f : AstroFrame.frame) : string =
    case f of
      AstroFrame.ICRS => "ICRS"
    | AstroFrame.FK5 _ => "J2000"
    | AstroFrame.FK4 _ => "B1950"
    | AstroFrame.Galactic => "GALACTIC"
    | AstroFrame.Supergalactic => "SUPERGALACTIC"
    | AstroFrame.GeocentricMeanEcliptic _ => "ECLIPTIC"
    | AstroFrame.GeocentricTrueEcliptic _ => "ECLIPTIC"
    | AstroFrame.HeliocentricMeanEcliptic _ => "ECLIPTIC"
    | AstroFrame.BarycentricMeanEcliptic _ => "ECLIPTIC"
    | _ => "ICRS"

  fun parseCoordSysToken (tok : string) : region_coord_sys option =
    case lowerAscii (trimAscii tok) of
      "image" => SOME RegionPixel
    | "physical" => SOME RegionPixel
    | "linear" => SOME RegionPixel
    | "detector" => SOME RegionPixel
    | "amplifier" => SOME RegionPixel
    | "pixel" => SOME RegionPixel
    | "icrs" => SOME (RegionSky AstroFrame.ICRS)
    | "fk5" => SOME (RegionSky (AstroFrame.FK5 AstroTime.j2000TT))
    | "j2000" => SOME (RegionSky (AstroFrame.FK5 AstroTime.j2000TT))
    | "fk4" => SOME (RegionSky (AstroFrame.FK4 (AstroTime.fromBesselianEpoch (AstroTime.TT, 1950.0))))
    | "b1950" => SOME (RegionSky (AstroFrame.FK4 (AstroTime.fromBesselianEpoch (AstroTime.TT, 1950.0))))
    | "galactic" => SOME (RegionSky AstroFrame.Galactic)
    | "supergalactic" => SOME (RegionSky AstroFrame.Supergalactic)
    | "ecliptic" => SOME (RegionSky (AstroFrame.GeocentricMeanEcliptic AstroTime.j2000TT))
    | _ => NONE

  fun isEquatorialFrame (f : AstroFrame.frame) : bool =
    case f of
      AstroFrame.ICRS => true
    | AstroFrame.GCRS => true
    | AstroFrame.CIRS => true
    | AstroFrame.FK5 _ => true
    | AstroFrame.FK4 _ => true
    | _ => false

  fun hasAnyChar (s : string, cs : char list) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then false
        else
          let val ch = String.sub (s, i)
          in if List.exists (fn c => c = ch) cs then true else lp (i + 1) end
    in
      lp 0
    end

  fun parseRegionCoordDeg (ctx : string, sys : region_coord_sys, isLon : bool, raw : string) : real =
    let
      val s = trimAscii raw
      val sl = lowerAscii s
      fun stripSuffix suf =
        if String.isSuffix suf sl then
          SOME (String.substring (s, 0, String.size s - String.size suf))
        else NONE
    in
      case sys of
        RegionPixel =>
          (case stripSuffix "pix" of
             SOME num => parseRealStr (ctx, num)
           | NONE =>
               (case stripSuffix "p" of
                  SOME num => parseRealStr (ctx, num)
                | NONE =>
                    (case stripSuffix "i" of
                       SOME num => parseRealStr (ctx, num)
                     | NONE => parseRealStr (ctx, s))))
      | RegionSky frame =>
          (case stripSuffix "deg" of
             SOME num => parseRealStr (ctx, num)
           | NONE =>
               (case stripSuffix "rad" of
                  SOME num => parseRealStr (ctx, num) * radToDeg
                | NONE =>
                    if String.isSuffix "r" sl andalso not (hasAnyChar (sl, [#":", #"h", #"d", #"m", #"s", #"'", #"\""])) then
                      parseRealStr (ctx, String.substring (s, 0, String.size s - 1)) * radToDeg
                    else if hasAnyChar (sl, [#"h"]) then
                      AstroConst.toDeg (AstroConst.parseHms s)
                    else if hasAnyChar (sl, [#"d", #"'", #"\""]) then
                      AstroConst.toDeg (AstroConst.parseDms s)
                    else if hasAnyChar (s, [#":"]) then
                      if isLon andalso isEquatorialFrame frame then
                        AstroConst.toDeg (AstroConst.parseHms s)
                      else
                        AstroConst.toDeg (AstroConst.parseDms s)
                    else
                      (* Check CASA dot-DMS like +45.30.15.2 (more than 1 dot!) *)
                      let
                        val dots = List.length (String.fields (fn c => c = #".") s) - 1
                      in
                        if dots >= 2 then
                          let
                            val (signStr, body) =
                              if String.size s > 0 andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"+") then
                                (String.substring (s, 0, 1), String.extract (s, 1, NONE))
                              else ("", s)
                            val parts = String.fields (fn c => c = #".") body
                          in
                            case parts of
                              dStr :: mStr :: sParts =>
                                let
                                  val secStr = String.concatWith "." sParts
                                  val dmsStr = signStr ^ dStr ^ ":" ^ mStr ^ ":" ^ secStr
                                in
                                  AstroConst.toDeg (AstroConst.parseDms dmsStr)
                                end
                            | _ => formatErr (ctx, "malformed coordinate: '" ^ s ^ "'")
                          end
                        else
                          parseRealStr (ctx, s)
                      end))
    end

  fun parseRegionLength (ctx : string, sys : region_coord_sys, raw : string) : real =
    let
      val s = trimAscii raw
      val sl = lowerAscii s
      fun strip suf =
        if String.isSuffix suf sl then
          SOME (String.substring (s, 0, String.size s - String.size suf))
        else NONE
    in
      case sys of
        RegionPixel =>
          (case strip "pix" of
             SOME num => parseRealStr (ctx, num)
           | NONE =>
               (case strip "p" of
                  SOME num => parseRealStr (ctx, num)
                | NONE =>
                    (case strip "i" of
                       SOME num => parseRealStr (ctx, num)
                     | NONE => parseRealStr (ctx, s))))
      | RegionSky _ =>
          (case strip "arcsec" of
             SOME num => parseRealStr (ctx, num) / 3600.0
           | NONE =>
               (case strip "arcmin" of
                  SOME num => parseRealStr (ctx, num) / 60.0
                | NONE =>
                    (case strip "deg" of
                       SOME num => parseRealStr (ctx, num)
                     | NONE =>
                         (case strip "rad" of
                            SOME num => parseRealStr (ctx, num) * radToDeg
                          | NONE =>
                              if String.isSuffix "\"" sl orelse String.isSuffix "s" sl then
                                parseRealStr (ctx, String.substring (s, 0, String.size s - 1)) / 3600.0
                              else if String.isSuffix "'" sl orelse String.isSuffix "m" sl then
                                parseRealStr (ctx, String.substring (s, 0, String.size s - 1)) / 60.0
                              else if String.isSuffix "d" sl then
                                parseRealStr (ctx, String.substring (s, 0, String.size s - 1))
                              else if String.isSuffix "r" sl then
                                parseRealStr (ctx, String.substring (s, 0, String.size s - 1)) * radToDeg
                              else
                                parseRealStr (ctx, s)))))
    end

  fun parseRegionAngleDeg (ctx : string, raw : string) : real =
    let
      val s = trimAscii raw
      val sl = lowerAscii s
    in
      if String.isSuffix "deg" sl then
        parseRealStr (ctx, String.substring (s, 0, String.size s - 3))
      else if String.isSuffix "rad" sl then
        parseRealStr (ctx, String.substring (s, 0, String.size s - 3)) * radToDeg
      else if String.isSuffix "d" sl then
        parseRealStr (ctx, String.substring (s, 0, String.size s - 1))
      else if String.isSuffix "r" sl then
        parseRealStr (ctx, String.substring (s, 0, String.size s - 1)) * radToDeg
      else
        parseRealStr (ctx, s)
    end

  fun splitLines s =
    String.fields (fn c => c = #"\n") (String.translate (fn #"\r" => "" | c => String.str c) s)

  fun isQuoteStart (s : string, i : int) : bool =
    if i = 0 then true
    else
      let val prev = String.sub (s, i - 1) in
        isWs prev orelse prev = #"," orelse prev = #"(" orelse prev = #"[" orelse
        prev = #"=" orelse prev = #"{" orelse prev = #";"
      end

  fun splitStatementsOutsideQuotes (s : string) : string list =
    let
      val n = String.size s
      fun lp (i, start, inQuote : char option, braceDepth : int, acc) =
        if i >= n then
          let val tail = trimAscii (String.substring (s, start, n - start))
          in List.rev (if tail = "" then acc else tail :: acc) end
        else
          let val c = String.sub (s, i) in
            case inQuote of
              SOME q =>
                if c = q then lp (i + 1, start, NONE, braceDepth, acc)
                else lp (i + 1, start, SOME q, braceDepth, acc)
            | NONE =>
                if (c = #"\"" orelse c = #"'") andalso isQuoteStart (s, i) then
                  lp (i + 1, start, SOME c, braceDepth, acc)
                else if c = #"{" then
                  lp (i + 1, start, NONE, braceDepth + 1, acc)
                else if c = #"}" then
                  lp (i + 1, start, NONE, Int.max (0, braceDepth - 1), acc)
                else if c = #";" andalso braceDepth = 0 then
                  let val seg = trimAscii (String.substring (s, start, i - start))
                  in lp (i + 1, i + 1, NONE, 0, if seg = "" then acc else seg :: acc) end
                else lp (i + 1, start, NONE, braceDepth, acc)
          end
    in
      lp (0, 0, NONE, 0, [])
    end

  fun splitShapeAndHashComment (stmt : string) : string * string option =
    let
      val n = String.size stmt
      fun lp (i, inQuote : char option, braceDepth : int) =
        if i >= n then (stmt, NONE)
        else
          let val c = String.sub (stmt, i) in
            case inQuote of
              SOME q =>
                if c = q then lp (i + 1, NONE, braceDepth)
                else lp (i + 1, SOME q, braceDepth)
            | NONE =>
                if (c = #"\"" orelse c = #"'") andalso isQuoteStart (stmt, i) then
                  lp (i + 1, SOME c, braceDepth)
                else if c = #"{" then lp (i + 1, NONE, braceDepth + 1)
                else if c = #"}" then lp (i + 1, NONE, Int.max (0, braceDepth - 1))
                else if c = #"#" andalso braceDepth = 0 then
                  (trimAscii (String.substring (stmt, 0, i)),
                   SOME (trimAscii (String.extract (stmt, i + 1, NONE))))
                else lp (i + 1, NONE, braceDepth)
          end
    in
      lp (0, NONE, 0)
    end

  fun parseKeyValueAttrs (s : string) : (string * string) list =
    let
      val n = String.size s
      fun skipWs i = if i < n andalso (isWs (String.sub (s, i)) orelse String.sub (s, i) = #",") then skipWs (i + 1) else i
      fun readKey i =
        let
          fun lp j =
            if j >= n then j
            else
              let val c = String.sub (s, j) in
                if c = #"=" orelse isWs c orelse c = #"," then j else lp (j + 1)
              end
          val j = lp i
        in
          (String.substring (s, i, j - i), j)
        end
      fun readVal i =
        if i >= n then ("", i)
        else
          let val c = String.sub (s, i) in
            if c = #"{" then
              let
                fun lp (j, depth) =
                  if j >= n then (String.extract (s, i + 1, NONE), n)
                  else
                    let val ch = String.sub (s, j) in
                      if ch = #"{" then lp (j + 1, depth + 1)
                      else if ch = #"}" then
                        if depth <= 1 then (String.substring (s, i + 1, j - (i + 1)), j + 1)
                        else lp (j + 1, depth - 1)
                      else lp (j + 1, depth)
                    end
              in lp (i + 1, 1) end
            else if c = #"\"" orelse c = #"'" then
              let
                fun lp j =
                  if j >= n then (String.extract (s, i + 1, NONE), n)
                  else if String.sub (s, j) = c then (String.substring (s, i + 1, j - (i + 1)), j + 1)
                  else lp (j + 1)
              in lp (i + 1) end
            else
              let
                fun lp j =
                  if j >= n then j
                  else
                    let val ch = String.sub (s, j) in
                      if isWs ch orelse ch = #"," then j else lp (j + 1)
                    end
                val j = lp i
              in (String.substring (s, i, j - i), j) end
          end
      fun lp (i, acc) =
        let val i0 = skipWs i in
          if i0 >= n then List.rev acc
          else
            let
              val (k, i1) = readKey i0
              val i2 = skipWs i1
            in
              if i2 < n andalso String.sub (s, i2) = #"=" then
                let
                  val i3 = skipWs (i2 + 1)
                  val (v, i4) = readVal i3
                in
                  lp (i4, (lowerAscii k, v) :: acc)
                end
              else
                lp (i2, acc)
            end
        end
    in
      lp (0, [])
    end

  type region_defaults = {
    coordSys : region_coord_sys,
    includeRegion : bool,
    color : string option,
    label : string option,
    tag : string option
  }

  fun applyRegionAttrs (attrs : (string * string) list, defs : region_defaults) : region_defaults =
    List.foldl (fn ((k, v), d : region_defaults) =>
      if k = "color" then
        {coordSys = #coordSys d, includeRegion = #includeRegion d, color = SOME v, label = #label d, tag = #tag d}
      else if k = "text" orelse k = "label" then
        {coordSys = #coordSys d, includeRegion = #includeRegion d, color = #color d, label = SOME v, tag = #tag d}
      else if k = "tag" then
        {coordSys = #coordSys d, includeRegion = #includeRegion d, color = #color d, label = #label d, tag = SOME v}
      else if k = "include" then
        let val inc = (v = "1" orelse lowerAscii v = "true")
        in {coordSys = #coordSys d, includeRegion = inc, color = #color d, label = #label d, tag = #tag d} end
      else if k = "coord" then
        (case parseCoordSysToken v of
           SOME cs => {coordSys = cs, includeRegion = #includeRegion d, color = #color d, label = #label d, tag = #tag d}
         | NONE => d)
      else d
    ) defs attrs

  fun parseDs9Args (s : string) : string list =
    let
      val n = String.size s
      fun lp (i, start, inQuote : char option, acc) =
        if i >= n then
          let val tail = trimAscii (String.substring (s, start, n - start))
          in List.rev (if tail = "" then acc else tail :: acc) end
        else
          let val c = String.sub (s, i) in
            case inQuote of
              SOME q =>
                if c = q then lp (i + 1, start, NONE, acc)
                else lp (i + 1, start, SOME q, acc)
            | NONE =>
                if (c = #"\"" orelse c = #"'") andalso isQuoteStart (s, i) then
                  lp (i + 1, start, SOME c, acc)
                else if c = #"," orelse c = #" " orelse c = #"\t" then
                  let val tok = trimAscii (String.substring (s, start, i - start))
                  in lp (i + 1, i + 1, NONE, if tok = "" then acc else tok :: acc) end
                else lp (i + 1, start, NONE, acc)
          end
    in
      lp (0, 0, NONE, [])
    end

  fun parseDs9Regions (text : string) : region list =
    let
      val ctx = "AstroVo.parseDs9Regions"
      val initDefs : region_defaults = {
        coordSys = RegionSky AstroFrame.ICRS,
        includeRegion = true,
        color = NONE,
        label = NONE,
        tag = NONE
      }
      val lines = splitLines text

      fun parseShapeStmt (stmt : string, curSys : region_coord_sys, defs : region_defaults) : region_coord_sys * region list =
        let
          val (body, commentOpt) = splitShapeAndHashComment stmt
          val trimmedBody = trimAscii body
        in
          if trimmedBody = "" then (curSys, [])
          else
            let
              val lowerBody = lowerAscii trimmedBody
            in
              if lowerBody = "global" orelse String.isPrefix "global " lowerBody orelse String.isPrefix "global\t" lowerBody then
                (curSys, [])
              else
                case parseCoordSysToken trimmedBody of
                  SOME cs => (cs, [])
                | NONE =>
                    let
                      val (incFlag, rest0) =
                        if String.sub (trimmedBody, 0) = #"+" then
                          (true, trimAscii (String.extract (trimmedBody, 1, NONE)))
                        else if String.sub (trimmedBody, 0) = #"-" then
                          (false, trimAscii (String.extract (trimmedBody, 1, NONE)))
                        else (#includeRegion defs, trimmedBody)
                      val (shapeNameRaw, argList) =
                        case CharVector.findi (fn (_, c) => c = #"(") rest0 of
                          SOME (openIdx, _) =>
                            let
                              val closeIdx =
                                case CharVector.findi (fn (idx, c) => idx > openIdx andalso c = #")") rest0 of
                                  SOME (k, _) => k
                                | NONE => formatErr (ctx, "unclosed '(' in DS9 region: " ^ trimmedBody)
                              val nm = trimAscii (String.substring (rest0, 0, openIdx))
                              val inside = String.substring (rest0, openIdx + 1, closeIdx - openIdx - 1)
                            in
                              (nm, parseDs9Args inside)
                            end
                        | NONE =>
                            let
                              val parts = splitWhitespace rest0
                            in
                              case parts of
                                [] => formatErr (ctx, "empty DS9 shape")
                              | nm :: args => (nm, parseDs9Args (String.concatWith "," args))
                            end
                      val shapeName = lowerAscii shapeNameRaw
                      val regAttrs =
                        case commentOpt of
                          NONE => defs
                        | SOME cStr => applyRegionAttrs (parseKeyValueAttrs cStr, defs)
                      fun xCoord s = parseRegionCoordDeg (ctx, curSys, true, s)
                      fun yCoord s = parseRegionCoordDeg (ctx, curSys, false, s)
                      fun lenVal s = parseRegionLength (ctx, curSys, s)
                      val shape =
                        case (shapeName, argList) of
                          ("circle", [x, y, r]) =>
                            RegCircle {cx = xCoord x, cy = yCoord y, radius = lenVal r}
                        | ("ellipse", [x, y, a, b, ang]) =>
                            RegEllipse {cx = xCoord x, cy = yCoord y, semiMajor = lenVal a,
                                        semiMinor = lenVal b, angleDeg = parseRegionAngleDeg (ctx, ang)}
                        | ("ellipse", [x, y, a, b]) =>
                            RegEllipse {cx = xCoord x, cy = yCoord y, semiMajor = lenVal a,
                                        semiMinor = lenVal b, angleDeg = 0.0}
                        | ("box", [x, y, w, h, ang]) =>
                            RegBox {cx = xCoord x, cy = yCoord y, width = lenVal w,
                                    height = lenVal h, angleDeg = parseRegionAngleDeg (ctx, ang)}
                        | ("box", [x, y, w, h]) =>
                            RegBox {cx = xCoord x, cy = yCoord y, width = lenVal w,
                                    height = lenVal h, angleDeg = 0.0}
                        | ("polygon", args) =>
                            let
                              fun pairUp ([], acc) = List.rev acc
                                | pairUp (a :: b :: rest, acc) =
                                    pairUp (rest, (xCoord a, yCoord b) :: acc)
                                | pairUp _ = formatErr (ctx, "DS9 polygon requires even number of coordinates")
                              val pts = pairUp (args, [])
                              val _ = if List.length pts < 3 then formatErr (ctx, "DS9 polygon requires at least 3 vertices") else ()
                            in
                              RegPolygon pts
                            end
                        | ("annulus", [x, y, rIn, rOut]) =>
                            RegAnnulus {cx = xCoord x, cy = yCoord y, innerRadius = lenVal rIn, outerRadius = lenVal rOut}
                        | ("point", [x, y]) =>
                            RegPoint {x = xCoord x, y = yCoord y}
                        | ("line", [x1, y1, x2, y2]) =>
                            RegLine {x1 = xCoord x1, y1 = yCoord y1, x2 = xCoord x2, y2 = yCoord y2}
                        | ("text", [x, y]) =>
                            RegText {x = xCoord x, y = yCoord y, label = getOpt (#label regAttrs, "")}
                        | ("text", [x, y, lbl]) =>
                            RegText {x = xCoord x, y = yCoord y, label = lbl}
                        | _ => formatErr (ctx, "unsupported or malformed DS9 region: " ^ trimmedBody)
                      val reg : region = {
                        coordSys = curSys,
                        shape = shape,
                        includeRegion = incFlag,
                        color = #color regAttrs,
                        label = #label regAttrs,
                        tag = #tag regAttrs
                      }
                    in
                      (curSys, [reg])
                    end
            end
        end

      fun processLines ([], _, _, accRev) = List.rev accRev
        | processLines (ln :: rest, curSys, defs, accRev) =
            let
              val t = trimAscii ln
            in
              if t = "" orelse String.sub (t, 0) = #"#" then
                processLines (rest, curSys, defs, accRev)
              else if lowerAscii t = "global" orelse String.isPrefix "global " (lowerAscii t) orelse String.isPrefix "global\t" (lowerAscii t) then
                let
                  val attrPart = trimAscii (String.extract (t, 6, NONE))
                  val defs' = applyRegionAttrs (parseKeyValueAttrs attrPart, defs)
                in
                  processLines (rest, #coordSys defs', defs', accRev)
                end
              else
                let
                  val stmts = splitStatementsOutsideQuotes t
                  val (sys', regsRev) =
                    List.foldl (fn (st, (sAcc, rAcc)) =>
                      let val (sNext, rs) = parseShapeStmt (st, sAcc, defs)
                      in (sNext, List.revAppend (rs, rAcc)) end)
                      (curSys, accRev) stmts
                in
                  processLines (rest, sys', defs, regsRev)
                end
            end
    in
      processLines (lines, RegionSky AstroFrame.ICRS, initDefs, [])
    end

  fun formatDs9Regions (regs : region list) : string =
    let
      fun sysKey RegionPixel = "image"
        | sysKey (RegionSky f) = frameToDs9Name f
      fun fmtShape (sys : region_coord_sys, sh : region_shape) : string =
        let
          val u = case sys of RegionPixel => "" | RegionSky _ => "d"
          fun fr x = fmtReal64 x
        in
          case sh of
            RegCircle {cx, cy, radius} =>
              "circle(" ^ fr cx ^ "," ^ fr cy ^ "," ^ fr radius ^ u ^ ")"
          | RegEllipse {cx, cy, semiMajor, semiMinor, angleDeg} =>
              "ellipse(" ^ fr cx ^ "," ^ fr cy ^ "," ^ fr semiMajor ^ u ^ "," ^ fr semiMinor ^ u ^ "," ^ fr angleDeg ^ ")"
          | RegBox {cx, cy, width, height, angleDeg} =>
              "box(" ^ fr cx ^ "," ^ fr cy ^ "," ^ fr width ^ u ^ "," ^ fr height ^ u ^ "," ^ fr angleDeg ^ ")"
          | RegPolygon pts =>
              let
                val coords = List.foldr (fn ((x, y), acc) => fr x :: fr y :: acc) [] pts
              in
                "polygon(" ^ String.concatWith "," coords ^ ")"
              end
          | RegAnnulus {cx, cy, innerRadius, outerRadius} =>
              "annulus(" ^ fr cx ^ "," ^ fr cy ^ "," ^ fr innerRadius ^ u ^ "," ^ fr outerRadius ^ u ^ ")"
          | RegPoint {x, y} =>
              "point(" ^ fr x ^ "," ^ fr y ^ ")"
          | RegLine {x1, y1, x2, y2} =>
              "line(" ^ fr x1 ^ "," ^ fr y1 ^ "," ^ fr x2 ^ "," ^ fr y2 ^ ")"
          | RegText {x, y, label = _} =>
              "text(" ^ fr x ^ "," ^ fr y ^ ")"
        end
      fun fmtProps (r : region) : string =
        let
          val effLabel =
            case #shape r of
              RegText {label = l, ...} => if l <> "" then SOME l else #label r
            | _ => #label r
          val parts =
            (case #color r of SOME c => ["color=" ^ c] | NONE => []) @
            (case effLabel of SOME l => ["text={" ^ l ^ "}"] | NONE => []) @
            (case #tag r of SOME t => ["tag={" ^ t ^ "}"] | NONE => [])
        in
          case parts of
            [] => ""
          | _ => " # " ^ String.concatWith " " parts
        end
      fun loop ([], _, acc) = String.concat (List.rev acc)
        | loop (r :: rest, prevSysOpt, acc) =
            let
              val sk = sysKey (#coordSys r)
              val acc1 =
                case prevSysOpt of
                  SOME ps => if ps = sk then acc else (sk ^ "\n") :: acc
                | NONE => (sk ^ "\n") :: acc
              val prefix = if #includeRegion r then "" else "-"
              val line = prefix ^ fmtShape (#coordSys r, #shape r) ^ fmtProps r ^ "\n"
            in
              loop (rest, SOME sk, line :: acc1)
            end
    in
      loop (regs, NONE, ["# Region file format: DS9 version 4.1\n"])
    end

  (* ---- CRTF Parser & Formatter ---- *)

  datatype crtf_tok =
      CrtfStr of string
    | CrtfList of crtf_tok list

  fun parseCrtfBracketList (ctx : string, s : string, start : int) : crtf_tok list * int =
    let
      val n = String.size s
      fun skipWs i = if i < n andalso isWs (String.sub (s, i)) then skipWs (i + 1) else i
      fun lp (i, acc) =
        let val i0 = skipWs i in
          if i0 >= n then formatErr (ctx, "unclosed '[' in CRTF region")
          else
            let val c = String.sub (s, i0) in
              if c = #"]" then (List.rev acc, i0 + 1)
              else if c = #"," then lp (i0 + 1, acc)
              else if c = #"[" then
                let
                  val (subList, i1) = parseCrtfBracketList (ctx, s, i0 + 1)
                in
                  lp (i1, CrtfList subList :: acc)
                end
              else if (c = #"'" orelse c = #"\"") andalso isQuoteStart (s, i0) then
                let
                  fun scanQ j =
                    if j >= n then formatErr (ctx, "unterminated string in CRTF region")
                    else if String.sub (s, j) = c then (String.substring (s, i0 + 1, j - (i0 + 1)), j + 1)
                    else scanQ (j + 1)
                  val (strVal, i1) = scanQ (i0 + 1)
                in
                  lp (i1, CrtfStr strVal :: acc)
                end
              else
                let
                  fun scanAtom j =
                    if j >= n then j
                    else
                      let val ch = String.sub (s, j) in
                        if ch = #"," orelse ch = #"]" orelse ch = #"[" then j
                        else scanAtom (j + 1)
                      end
                  val j = scanAtom i0
                  val tok = trimAscii (String.substring (s, i0, j - i0))
                in
                  lp (j, CrtfStr tok :: acc)
                end
            end
        end
    in
      lp (start, [])
    end

  fun parseCrtfRegions (text : string) : region list =
    let
      val ctx = "AstroVo.parseCrtfRegions"
      val initDefs : region_defaults = {
        coordSys = RegionSky (AstroFrame.FK5 AstroTime.j2000TT),
        includeRegion = true,
        color = NONE,
        label = NONE,
        tag = NONE
      }
      val lines = splitLines text

      fun expectPoint (tok : crtf_tok, sys : region_coord_sys) : real * real =
        case tok of
          CrtfList [CrtfStr x, CrtfStr y] =>
            (parseRegionCoordDeg (ctx, sys, true, x), parseRegionCoordDeg (ctx, sys, false, y))
        | _ => formatErr (ctx, "expected [x, y] coordinate pair in CRTF region")

      fun processLines ([], _, accRev) = List.rev accRev
        | processLines (ln :: rest, defs, accRev) =
            let
              val t = trimAscii ln
              val tl = lowerAscii t
            in
              if t = "" orelse String.sub (t, 0) = #"#" then
                processLines (rest, defs, accRev)
              else if tl = "global" orelse String.isPrefix "global " tl orelse String.isPrefix "global\t" tl then
                let
                  val attrPart = trimAscii (String.extract (t, 6, NONE))
                  val defs' = applyRegionAttrs (parseKeyValueAttrs attrPart, defs)
                in
                  processLines (rest, defs', accRev)
                end
              else
                let
                  val (incFlag, rest0) =
                    if String.sub (t, 0) = #"+" then (true, trimAscii (String.extract (t, 1, NONE)))
                    else if String.sub (t, 0) = #"-" then (false, trimAscii (String.extract (t, 1, NONE)))
                    else if String.isPrefix "ann " (lowerAscii t) then (true, trimAscii (String.extract (t, 4, NONE)))
                    else (#includeRegion defs, t)
                  val (shapeNameRaw, argsToks, tailStr) =
                    case CharVector.findi (fn (_, c) => c = #"[") rest0 of
                      SOME (openIdx, _) =>
                        let
                          val nm = lowerAscii (trimAscii (String.substring (rest0, 0, openIdx)))
                          val (toks, afterIdx) = parseCrtfBracketList (ctx, rest0, openIdx + 1)
                          val tail = trimAscii (String.extract (rest0, afterIdx, NONE))
                        in
                          (nm, toks, tail)
                        end
                    | NONE => formatErr (ctx, "expected '[' in CRTF region line: " ^ t)
                  val regAttrs = applyRegionAttrs (parseKeyValueAttrs tailStr, defs)
                  val curSys = #coordSys regAttrs
                  fun lenVal s = parseRegionLength (ctx, curSys, s)
                  val shape =
                    case (shapeNameRaw, argsToks) of
                      ("circle", [ptTok, CrtfStr rStr]) =>
                        let val (cx, cy) = expectPoint (ptTok, curSys)
                        in RegCircle {cx = cx, cy = cy, radius = lenVal rStr} end
                    | ("ellipse", [ptTok, CrtfList [CrtfStr aStr, CrtfStr bStr], CrtfStr paStr]) =>
                        let val (cx, cy) = expectPoint (ptTok, curSys)
                        in RegEllipse {cx = cx, cy = cy, semiMajor = lenVal aStr, semiMinor = lenVal bStr,
                                       angleDeg = parseRegionAngleDeg (ctx, paStr)} end
                    | ("rotbox", [ptTok, CrtfList [CrtfStr wStr, CrtfStr hStr], CrtfStr paStr]) =>
                        let val (cx, cy) = expectPoint (ptTok, curSys)
                        in RegBox {cx = cx, cy = cy, width = lenVal wStr, height = lenVal hStr,
                                   angleDeg = parseRegionAngleDeg (ctx, paStr)} end
                    | ("centerbox", [ptTok, CrtfList [CrtfStr wStr, CrtfStr hStr]]) =>
                        let val (cx, cy) = expectPoint (ptTok, curSys)
                        in RegBox {cx = cx, cy = cy, width = lenVal wStr, height = lenVal hStr, angleDeg = 0.0} end
                    | ("box", [pt1Tok, pt2Tok]) =>
                        let
                          val (x1, y1) = expectPoint (pt1Tok, curSys)
                          val (x2, y2) = expectPoint (pt2Tok, curSys)
                        in
                          RegBox {cx = 0.5 * (x1 + x2), cy = 0.5 * (y1 + y2),
                                  width = Real.abs (x2 - x1), height = Real.abs (y2 - y1), angleDeg = 0.0}
                        end
                    | ("poly", ptsToks) =>
                        let
                          val pts = List.map (fn pt => expectPoint (pt, curSys)) ptsToks
                          val _ = if List.length pts < 3 then formatErr (ctx, "CRTF poly requires at least 3 points") else ()
                        in
                          RegPolygon pts
                        end
                    | ("annulus", [ptTok, CrtfList [CrtfStr rInStr, CrtfStr rOutStr]]) =>
                        let val (cx, cy) = expectPoint (ptTok, curSys)
                        in RegAnnulus {cx = cx, cy = cy, innerRadius = lenVal rInStr, outerRadius = lenVal rOutStr} end
                    | ("symbol", ptTok :: _) =>
                        let val (x, y) = expectPoint (ptTok, curSys)
                        in RegPoint {x = x, y = y} end
                    | ("line", [pt1Tok, pt2Tok]) =>
                        let
                          val (x1, y1) = expectPoint (pt1Tok, curSys)
                          val (x2, y2) = expectPoint (pt2Tok, curSys)
                        in
                          RegLine {x1 = x1, y1 = y1, x2 = x2, y2 = y2}
                        end
                    | ("text", [ptTok, CrtfStr lbl]) =>
                        let val (x, y) = expectPoint (ptTok, curSys)
                        in RegText {x = x, y = y, label = lbl} end
                    | ("text", [ptTok]) =>
                        let val (x, y) = expectPoint (ptTok, curSys)
                        in RegText {x = x, y = y, label = getOpt (#label regAttrs, "")} end
                    | _ => formatErr (ctx, "unsupported or malformed CRTF region: " ^ t)
                  val reg : region = {
                    coordSys = curSys,
                    shape = shape,
                    includeRegion = incFlag,
                    color = #color regAttrs,
                    label = #label regAttrs,
                    tag = #tag regAttrs
                  }
                in
                  processLines (rest, defs, reg :: accRev)
                end
            end
    in
      processLines (lines, initDefs, [])
    end

  fun formatCrtfRegions (regs : region list) : string =
    let
      fun fr x = fmtReal64 x
      fun fmtPt u (x, y) = "[" ^ fr x ^ u ^ ", " ^ fr y ^ u ^ "]"
      fun fmtOne (r : region) : string =
        let
          val (u, coordTag) =
            case #coordSys r of
              RegionPixel => ("pix", "IMAGE")
            | RegionSky f => ("deg", frameToCrtfName f)
          val prefix = if #includeRegion r then "" else "-"
          val shapeStr =
            case #shape r of
              RegCircle {cx, cy, radius} =>
                "circle[" ^ fmtPt u (cx, cy) ^ ", " ^ fr radius ^ u ^ "]"
            | RegEllipse {cx, cy, semiMajor, semiMinor, angleDeg} =>
                "ellipse[" ^ fmtPt u (cx, cy) ^ ", [" ^ fr semiMajor ^ u ^ ", " ^ fr semiMinor ^ u ^ "], " ^ fr angleDeg ^ "deg]"
            | RegBox {cx, cy, width, height, angleDeg} =>
                "rotbox[" ^ fmtPt u (cx, cy) ^ ", [" ^ fr width ^ u ^ ", " ^ fr height ^ u ^ "], " ^ fr angleDeg ^ "deg]"
            | RegPolygon pts =>
                "poly[" ^ String.concatWith ", " (List.map (fmtPt u) pts) ^ "]"
            | RegAnnulus {cx, cy, innerRadius, outerRadius} =>
                "annulus[" ^ fmtPt u (cx, cy) ^ ", [" ^ fr innerRadius ^ u ^ ", " ^ fr outerRadius ^ u ^ "]]"
            | RegPoint {x, y} =>
                "symbol[" ^ fmtPt u (x, y) ^ ", .]"
            | RegLine {x1, y1, x2, y2} =>
                "line[" ^ fmtPt u (x1, y1) ^ ", " ^ fmtPt u (x2, y2) ^ "]"
            | RegText {x, y, label = lbl} =>
                "text[" ^ fmtPt u (x, y) ^ ", '" ^ lbl ^ "']"
          val attrs =
            ["coord=" ^ coordTag] @
            (case #color r of SOME c => ["color=" ^ c] | NONE => []) @
            (case #label r of SOME l => ["label=\"" ^ l ^ "\""] | NONE => []) @
            (case #tag r of SOME t => ["tag=\"" ^ t ^ "\""] | NONE => [])
        in
          prefix ^ shapeStr ^ ", " ^ String.concatWith ", " attrs ^ "\n"
        end
    in
      "#CRTFv0\n" ^ String.concat (List.map fmtOne regs)
    end

  (* ---- 2D & Spherical Region Containment ---- *)

  fun pointOnSegment (px : real, py : real, x1 : real, y1 : real, x2 : real, y2 : real) : bool =
    let
      val dx = x2 - x1
      val dy = y2 - y1
      val lenSq = dx * dx + dy * dy
      val eps = 1.0e~11
    in
      if lenSq <= 1.0e~24 then
        Real.abs (px - x1) <= eps andalso Real.abs (py - y1) <= eps
      else
        let
          val cross = (px - x1) * dy - (py - y1) * dx
          val dist = Real.abs cross / Math.sqrt lenSq
          val dot = (px - x1) * dx + (py - y1) * dy
        in
          dist <= eps andalso dot >= ~eps * Math.sqrt lenSq andalso dot <= lenSq + eps * Math.sqrt lenSq
        end
    end

  fun pointInPolygon2d (px : real, py : real, pts : (real * real) list) : bool =
    case pts of
      [] => false
    | [_] => false
    | [_, _] => false
    | _ =>
        let
          val ptVec = Vector.fromList pts
          val n = Vector.length ptVec
          fun loop (i, inside) =
            if i >= n then inside
            else
              let
                val j = if i = 0 then n - 1 else i - 1
                val (xi, yi) = Vector.sub (ptVec, i)
                val (xj, yj) = Vector.sub (ptVec, j)
              in
                if pointOnSegment (px, py, xj, yj, xi, yi) then true
                else
                  let
                    val crossesY = (yi > py) <> (yj > py)
                    val inside' =
                      if crossesY then
                        let val xInt = xj + (py - yj) * (xi - xj) / (yi - yj)
                        in if px < xInt then not inside else inside end
                      else inside
                  in
                    loop (i + 1, inside')
                  end
              end
        in
          loop (0, false)
        end

  fun shapeContains2d (sh : region_shape) (px : real, py : real) : bool =
    case sh of
      RegCircle {cx, cy, radius} =>
        if radius < 0.0 then false
        else
          let val dx = px - cx val dy = py - cy
          in dx * dx + dy * dy <= radius * radius + 1.0e~24 end
    | RegAnnulus {cx, cy, innerRadius, outerRadius} =>
        if outerRadius < 0.0 orelse outerRadius < innerRadius then false
        else
          let
            val dx = px - cx
            val dy = py - cy
            val r2 = dx * dx + dy * dy
            val rIn = Real.max (0.0, innerRadius)
          in
            r2 >= rIn * rIn - 1.0e~24 andalso r2 <= outerRadius * outerRadius + 1.0e~24
          end
    | RegEllipse {cx, cy, semiMajor, semiMinor, angleDeg} =>
        if semiMajor <= 0.0 orelse semiMinor <= 0.0 then false
        else
          let
            val dx = px - cx
            val dy = py - cy
            val th = angleDeg * degToRad
            val c = Math.cos th
            val s = Math.sin th
            val rx = dx * c + dy * s
            val ry = ~dx * s + dy * c
            val u = rx / semiMajor
            val v = ry / semiMinor
          in
            u * u + v * v <= 1.0 + 1.0e~12
          end
    | RegBox {cx, cy, width, height, angleDeg} =>
        if width < 0.0 orelse height < 0.0 then false
        else
          let
            val dx = px - cx
            val dy = py - cy
            val th = angleDeg * degToRad
            val c = Math.cos th
            val s = Math.sin th
            val rx = dx * c + dy * s
            val ry = ~dx * s + dy * c
          in
            Real.abs rx <= 0.5 * width + 1.0e~12 andalso
            Real.abs ry <= 0.5 * height + 1.0e~12
          end
    | RegPolygon pts => pointInPolygon2d (px, py, pts)
    | RegPoint {x, y} =>
        Real.abs (px - x) <= 1.0e~11 andalso Real.abs (py - y) <= 1.0e~11
    | RegLine {x1, y1, x2, y2} =>
        pointOnSegment (px, py, x1, y1, x2, y2)
    | RegText _ => false

  fun gnomonicProjectDeg (lon0Deg : real, lat0Deg : real) (lonDeg : real, latDeg : real) : (real * real) option =
    let
      val lon0 = lon0Deg * degToRad
      val lat0 = lat0Deg * degToRad
      val lon = lonDeg * degToRad
      val lat = latDeg * degToRad
      val dlon = lon - lon0
      val sLat0 = Math.sin lat0
      val cLat0 = Math.cos lat0
      val sLat = Math.sin lat
      val cLat = Math.cos lat
      val cDlon = Math.cos dlon
      val cosC = sLat0 * sLat + cLat0 * cLat * cDlon
    in
      if cosC <= 1.0e~12 then NONE
      else
        let
          val xi = (cLat * Math.sin dlon) / cosC
          val eta = (cLat0 * sLat - sLat0 * cLat * cDlon) / cosC
        in
          SOME (xi * radToDeg, eta * radToDeg)
        end
    end

  fun unitMeanLonLatDeg (pts : (real * real) list) : (real * real) option =
    case pts of
      [] => NONE
    | _ =>
        let
          val (sx, sy, sz) =
            List.foldl (fn ((lonD, latD), (ax, ay, az)) =>
              let
                val v = AstroConst.sphericalToUnit {lon = AstroConst.deg lonD, lat = AstroConst.deg latD}
              in
                (ax + #x v, ay + #y v, az + #z v)
              end) (0.0, 0.0, 0.0) pts
          val norm = Math.sqrt (sx * sx + sy * sy + sz * sz)
        in
          if norm <= 1.0e~12 then
            (case pts of (x0, y0) :: _ => SOME (x0, y0) | [] => NONE)
          else
            let
              val {lon, lat} = AstroConst.unitToSpherical {x = sx / norm, y = sy / norm, z = sz / norm}
            in
              SOME (AstroConst.toDeg lon, AstroConst.toDeg lat)
            end
        end

  fun sameFrame (f1 : AstroFrame.frame, f2 : AstroFrame.frame) : bool =
    case (f1, f2) of
      (AstroFrame.ICRS, AstroFrame.ICRS) => true
    | (AstroFrame.GCRS, AstroFrame.GCRS) => true
    | (AstroFrame.CIRS, AstroFrame.CIRS) => true
    | (AstroFrame.TIRS, AstroFrame.TIRS) => true
    | (AstroFrame.ITRS, AstroFrame.ITRS) => true
    | (AstroFrame.HADec, AstroFrame.HADec) => true
    | (AstroFrame.AltAz, AstroFrame.AltAz) => true
    | (AstroFrame.Galactic, AstroFrame.Galactic) => true
    | (AstroFrame.Supergalactic, AstroFrame.Supergalactic) => true
    | (AstroFrame.GeocentricMeanEcliptic t1, AstroFrame.GeocentricMeanEcliptic t2) =>
        Real.== (AstroTime.toJd t1, AstroTime.toJd t2)
    | (AstroFrame.GeocentricTrueEcliptic t1, AstroFrame.GeocentricTrueEcliptic t2) =>
        Real.== (AstroTime.toJd t1, AstroTime.toJd t2)
    | (AstroFrame.HeliocentricMeanEcliptic t1, AstroFrame.HeliocentricMeanEcliptic t2) =>
        Real.== (AstroTime.toJd t1, AstroTime.toJd t2)
    | (AstroFrame.BarycentricMeanEcliptic t1, AstroFrame.BarycentricMeanEcliptic t2) =>
        Real.== (AstroTime.toJd t1, AstroTime.toJd t2)
    | (AstroFrame.FK5 t1, AstroFrame.FK5 t2) =>
        Real.== (AstroTime.toJd t1, AstroTime.toJd t2)
    | (AstroFrame.FK4 t1, AstroFrame.FK4 t2) =>
        Real.== (AstroTime.toJd t1, AstroTime.toJd t2)
    | _ => false

  fun isNorthPole (c : AstroFrame.sky_coord) : bool =
    let
      val latDeg = AstroConst.toDeg (#lat c)
      val latRad = AstroConst.toRad (#lat c)
    in
      Real.== (latDeg, 90.0) orelse Real.== (latRad, 0.5 * pi)
    end

  fun isSouthPole (c : AstroFrame.sky_coord) : bool =
    let
      val latDeg = AstroConst.toDeg (#lat c)
      val latRad = AstroConst.toRad (#lat c)
    in
      Real.== (latDeg, ~90.0) orelse Real.== (latRad, ~0.5 * pi)
    end

  fun coordToUnitXyz (c : AstroFrame.sky_coord) : real * real * real =
    if isNorthPole c then (0.0, 0.0, 1.0)
    else if isSouthPole c then (0.0, 0.0, ~1.0)
    else
      let
        val v = AstroConst.sphericalToUnit {lon = #lon c, lat = #lat c}
      in
        (#x v, #y v, #z v)
      end

  fun angularSepRad (a : AstroFrame.sky_coord, b : AstroFrame.sky_coord) : real =
    if not (sameFrame (#frame a, #frame b)) then
      invalidArg ("AstroVo.angularSepRad", "coordinates must have matching frames")
    else if (isNorthPole a andalso isNorthPole b) orelse
            (isSouthPole a andalso isSouthPole b) then 0.0
    else if (isNorthPole a andalso isSouthPole b) orelse
            (isSouthPole a andalso isNorthPole b) then pi
    else
      AstroConst.toRad (AstroFrame.separation (a, b))

  fun regionContainsSky (obsCtx : AstroFrame.obs_context, reg : region) (coord : AstroFrame.sky_coord) : bool =
    let
      val ctx = "AstroVo.regionContainsSky"
    in
      case #coordSys reg of
        RegionPixel =>
          invalidArg (ctx, "cannot test RegionPixel region in sky coordinates without WCS")
      | RegionSky regFrame =>
          let
            val ptInFrame = AstroFrame.transform obsCtx regFrame coord
            val pLonDeg = AstroConst.toDeg (#lon ptInFrame)
            val pLatDeg = AstroConst.toDeg (#lat ptInFrame)
            fun mkCoord (lonD, latD) : AstroFrame.sky_coord = {
              frame = regFrame,
              lon = AstroConst.wrap2Pi (AstroConst.deg lonD),
              lat = AstroConst.deg (Real.max (~90.0, Real.min (90.0, latD))),
              distancePc = NONE
            }
          in
            case #shape reg of
              RegCircle {cx, cy, radius} =>
                if radius < 0.0 then false
                else
                  let val sep = angularSepRad (ptInFrame, mkCoord (cx, cy)) * radToDeg
                  in sep <= radius + 1.0e~12 end
            | RegAnnulus {cx, cy, innerRadius, outerRadius} =>
                if outerRadius < 0.0 orelse outerRadius < innerRadius then false
                else
                  let val sep = angularSepRad (ptInFrame, mkCoord (cx, cy)) * radToDeg
                  in sep >= innerRadius - 1.0e~12 andalso sep <= outerRadius + 1.0e~12 end
            | RegEllipse {cx, cy, semiMajor, semiMinor, angleDeg} =>
                (case gnomonicProjectDeg (cx, cy) (pLonDeg, pLatDeg) of
                   NONE => false
                 | SOME (u, v) =>
                     shapeContains2d (RegEllipse {
                       cx = 0.0, cy = 0.0,
                       semiMajor = semiMajor, semiMinor = semiMinor, angleDeg = angleDeg
                     }) (u, v))
            | RegBox {cx, cy, width, height, angleDeg} =>
                (case gnomonicProjectDeg (cx, cy) (pLonDeg, pLatDeg) of
                   NONE => false
                 | SOME (u, v) =>
                     shapeContains2d (RegBox {
                       cx = 0.0, cy = 0.0,
                       width = width, height = height, angleDeg = angleDeg
                     }) (u, v))
            | RegPolygon pts =>
                (case unitMeanLonLatDeg pts of
                   NONE => false
                 | SOME (lon0, lat0) =>
                     (case gnomonicProjectDeg (lon0, lat0) (pLonDeg, pLatDeg) of
                        NONE => false
                      | SOME (u, v) =>
                          let
                            fun projAll ([], acc) = SOME (List.rev acc)
                              | projAll ((lx, ly) :: rest, acc) =
                                  (case gnomonicProjectDeg (lon0, lat0) (lx, ly) of
                                     NONE => NONE
                                   | SOME p2 => projAll (rest, p2 :: acc))
                          in
                            case projAll (pts, []) of
                              NONE => false
                            | SOME pts2d => pointInPolygon2d (u, v, pts2d)
                          end))
            | RegPoint {x, y} =>
                let val sep = angularSepRad (ptInFrame, mkCoord (x, y)) * radToDeg
                in sep <= 1.0e~10 end
            | RegLine {x1, y1, x2, y2} =>
                (case unitMeanLonLatDeg [(x1, y1), (x2, y2)] of
                   NONE => false
                 | SOME (lon0, lat0) =>
                     (case (gnomonicProjectDeg (lon0, lat0) (pLonDeg, pLatDeg),
                            gnomonicProjectDeg (lon0, lat0) (x1, y1),
                            gnomonicProjectDeg (lon0, lat0) (x2, y2)) of
                        (SOME (u, v), SOME (ax, ay), SOME (bx, by)) =>
                          pointOnSegment (u, v, ax, ay, bx, by)
                      | _ => false))
            | RegText _ => false
          end
    end

  fun regionContainsPixel (wcsOpt : Wcs.t option, reg : region) (x : real, y : real) : bool =
    let
      val ctx = "AstroVo.regionContainsPixel"
      val _ = ensureFinite (ctx, "x", x)
      val _ = ensureFinite (ctx, "y", y)
    in
      case #coordSys reg of
        RegionPixel => shapeContains2d (#shape reg) (x, y)
      | RegionSky _ =>
          (case wcsOpt of
             NONE => invalidArg (ctx, "WCS is required to test sky region in pixel coordinates")
           | SOME w =>
               let
                 val skyCoord = Wcs.pixToSky Wcs.ZeroBased w (x, y)
                 val obsCtx = AstroFrame.defaultObsContext AstroTime.j2000TT
               in
                 regionContainsSky (obsCtx, reg) skyCoord
               end
               handle AstroError.AstroError {code = AstroError.SingularTransform, ...} => false
                    | AstroError.AstroError {code = AstroError.OutOfRange, ...} => false)
    end

  (* ======================================================================== *)
  (* ==== 3. Balanced 3D Unit-Sphere KD-Tree                             ==== *)
  (* ======================================================================== *)

  type 'a sky_entry = {
    idx : int,
    coord : AstroFrame.sky_coord,
    x : real,
    y : real,
    z : real,
    payload : 'a
  }

  datatype 'a kd_node =
      KdEmpty
    | KdLeaf of {
        minX : real, maxX : real,
        minY : real, maxY : real,
        minZ : real, maxZ : real,
        items : 'a sky_entry vector
      }
    | KdSplit of {
        minX : real, maxX : real,
        minY : real, maxY : real,
        minZ : real, maxZ : real,
        axis : int,
        splitVal : real,
        left : 'a kd_node,
        right : 'a kd_node
      }

  type 'a sky_index = {
    size : int,
    frameOpt : AstroFrame.frame option,
    root : 'a kd_node
  }

  fun entryAxisVal (axis : int, e : 'a sky_entry) : real =
    if axis = 0 then #x e else if axis = 1 then #y e else #z e

  fun buildSkyIndex (entries : (AstroFrame.sky_coord * 'a) vector) : 'a sky_index =
    let
      val ctx = "AstroVo.buildSkyIndex"
      val n = Vector.length entries
    in
      if n = 0 then {size = 0, frameOpt = NONE, root = KdEmpty}
      else
        let
          val refFrame = #frame (#1 (Vector.sub (entries, 0)))
          val entryArr : 'a sky_entry array = Array.tabulate (n, fn i =>
            let
              val (c, p) = Vector.sub (entries, i)
              val _ =
                if sameFrame (#frame c, refFrame) then ()
                else invalidArg (ctx, "all coordinates in sky_index must have matching frames")
              val (x, y, z) = coordToUnitXyz c
            in
              {idx = i, coord = c, x = x, y = y, z = z, payload = p}
            end)

          fun swap (i, j) =
            if i = j then ()
            else
              let
                val tmp = Array.sub (entryArr, i)
              in
                Array.update (entryArr, i, Array.sub (entryArr, j));
                Array.update (entryArr, j, tmp)
              end

          (* Dutch-flag 3-way quickselect so duplicate coordinates never degrade to O(N^2) *)
          fun nthElement (axis : int, lo : int, hi : int, k : int) : real =
            if hi - lo <= 1 then entryAxisVal (axis, Array.sub (entryArr, lo))
            else
              let
                val mid = lo + (hi - lo) div 2
                val a = entryAxisVal (axis, Array.sub (entryArr, lo))
                val b = entryAxisVal (axis, Array.sub (entryArr, mid))
                val c = entryAxisVal (axis, Array.sub (entryArr, hi - 1))
                val pivIdx =
                  if (a <= b andalso b <= c) orelse (c <= b andalso b <= a) then mid
                  else if (b <= a andalso a <= c) orelse (c <= a andalso a <= b) then lo
                  else hi - 1
                val pivot = entryAxisVal (axis, Array.sub (entryArr, pivIdx))
                fun part (lt, eq, gt) =
                  if eq > gt then (lt, gt)
                  else
                    let val v = entryAxisVal (axis, Array.sub (entryArr, eq)) in
                      if v < pivot then (swap (lt, eq); part (lt + 1, eq + 1, gt))
                      else if v > pivot then (swap (eq, gt); part (lt, eq, gt - 1))
                      else part (lt, eq + 1, gt)
                    end
                val (lt, gt) = part (lo, lo, hi - 1)
              in
                if k < lt then nthElement (axis, lo, lt, k)
                else if k > gt then nthElement (axis, gt + 1, hi, k)
                else pivot
              end

          fun computeBounds (lo : int, hi : int) =
            let
              val e0 = Array.sub (entryArr, lo)
              fun lp (i, x0, x1, y0, y1, z0, z1) =
                if i >= hi then (x0, x1, y0, y1, z0, z1)
                else
                  let val e = Array.sub (entryArr, i) in
                    lp (i + 1,
                        Real.min (x0, #x e), Real.max (x1, #x e),
                        Real.min (y0, #y e), Real.max (y1, #y e),
                        Real.min (z0, #z e), Real.max (z1, #z e))
                  end
            in
              lp (lo + 1, #x e0, #x e0, #y e0, #y e0, #z e0, #z e0)
            end

          val leafSize = 16

          fun build (lo : int, hi : int) : 'a kd_node =
            let
              val (minX, maxX, minY, maxY, minZ, maxZ) = computeBounds (lo, hi)
            in
              if hi - lo <= leafSize then
                KdLeaf {
                  minX = minX, maxX = maxX,
                  minY = minY, maxY = maxY,
                  minZ = minZ, maxZ = maxZ,
                  items = Vector.tabulate (hi - lo, fn i => Array.sub (entryArr, lo + i))
                }
              else
                let
                  val sx = maxX - minX
                  val sy = maxY - minY
                  val sz = maxZ - minZ
                  val axis =
                    if sx >= sy andalso sx >= sz then 0
                    else if sy >= sz then 1
                    else 2
                  val mid = lo + (hi - lo) div 2
                  val splitVal = nthElement (axis, lo, hi, mid)
                  val leftNode = build (lo, mid)
                  val rightNode = build (mid, hi)
                in
                  KdSplit {
                    minX = minX, maxX = maxX,
                    minY = minY, maxY = maxY,
                    minZ = minZ, maxZ = maxZ,
                    axis = axis,
                    splitVal = splitVal,
                    left = leftNode,
                    right = rightNode
                  }
                end
            end
        in
          {size = n, frameOpt = SOME refFrame, root = build (0, n)}
        end
    end

  fun aabbDistSq (qx : real, qy : real, qz : real,
                  minX : real, maxX : real, minY : real, maxY : real, minZ : real, maxZ : real) : real =
    let
      val dx = if qx < minX then minX - qx else if qx > maxX then qx - maxX else 0.0
      val dy = if qy < minY then minY - qy else if qy > maxY then qy - maxY else 0.0
      val dz = if qz < minZ then minZ - qz else if qz > maxZ then qz - maxZ else 0.0
    in
      dx * dx + dy * dy + dz * dz
    end

  fun nodeMinDistSq (qx : real, qy : real, qz : real, nd : 'a kd_node) : real =
    case nd of
      KdEmpty => 1.0e30
    | KdLeaf {minX, maxX, minY, maxY, minZ, maxZ, ...} =>
        aabbDistSq (qx, qy, qz, minX, maxX, minY, maxY, minZ, maxZ)
    | KdSplit {minX, maxX, minY, maxY, minZ, maxZ, ...} =>
        aabbDistSq (qx, qy, qz, minX, maxX, minY, maxY, minZ, maxZ)

  fun angleToChordSq (rad : real) : real =
    if rad >= pi then 4.0
    else if rad <= 0.0 then 0.0
    else
      let val s = Math.sin (0.5 * rad)
      in 4.0 * s * s end

  fun compareHit ((i1 : int, s1 : real, _), (i2 : int, s2 : real, _)) : order =
    if s1 < s2 then LESS
    else if s1 > s2 then GREATER
    else Int.compare (i1, i2)

  fun coneSearch (index : 'a sky_index) {center : AstroFrame.sky_coord, radius : AstroConst.angle} : (int * real * 'a) list =
    let
      val ctx = "AstroVo.coneSearch"
      val radVal = AstroConst.toRad radius
      val _ =
        if radVal < 0.0 then invalidArg (ctx, "coneSearch radius must be non-negative")
        else ()
    in
      case #frameOpt index of
        NONE => []
      | SOME refFrame =>
          let
            val _ =
              if sameFrame (#frame center, refFrame) then ()
              else invalidArg (ctx, "center coordinate frame does not match sky_index frame")
            val (qx, qy, qz) = coordToUnitXyz center
            val dMaxSq = angleToChordSq radVal
            val pruneSq = dMaxSq * (1.0 + 1.0e~12) + 1.0e~24
            val accRef = ref ([] : (int * real * 'a) list)

            fun visit (nd : 'a kd_node) : unit =
              case nd of
                KdEmpty => ()
              | KdLeaf {minX, maxX, minY, maxY, minZ, maxZ, items} =>
                  if aabbDistSq (qx, qy, qz, minX, maxX, minY, maxY, minZ, maxZ) > pruneSq then ()
                  else
                    Vector.app (fn e =>
                      let
                        val dx = #x e - qx
                        val dy = #y e - qy
                        val dz = #z e - qz
                        val d2 = dx * dx + dy * dy + dz * dz
                      in
                        if d2 <= pruneSq then
                          let
                            val sepRad = angularSepRad (center, #coord e)
                          in
                            if sepRad <= radVal then
                              accRef := (#idx e, sepRad, #payload e) :: !accRef
                            else ()
                          end
                        else ()
                      end) items
              | KdSplit {minX, maxX, minY, maxY, minZ, maxZ, left, right, ...} =>
                  if aabbDistSq (qx, qy, qz, minX, maxX, minY, maxY, minZ, maxZ) > pruneSq then ()
                  else (visit left; visit right)

            val _ = visit (#root index)
          in
            ListSort.sort compareHit (!accRef)
          end
    end

  fun nearestK (index : 'a sky_index) {center : AstroFrame.sky_coord, k : int} : (int * real * 'a) list =
    let
      val ctx = "AstroVo.nearestK"
      val _ =
        if k < 0 then invalidArg (ctx, "nearestK k must be non-negative")
        else ()
    in
      if k = 0 then []
      else
        case #frameOpt index of
          NONE => []
        | SOME refFrame =>
            let
              val _ =
                if sameFrame (#frame center, refFrame) then ()
                else invalidArg (ctx, "center coordinate frame does not match sky_index frame")
              val (qx, qy, qz) = coordToUnitXyz center
              (* Max-heap priority queue ordered so worst (largest sep, or largest idx on tie) is at top *)
              fun cmpWorst ((i1 : int, s1 : real, _), (i2 : int, s2 : real, _)) =
                if s1 > s2 then LESS
                else if s1 < s2 then GREATER
                else Int.compare (i2, i1)
              val pq : (int * real * 'a) PriorityQueue.t = PriorityQueue.new cmpWorst
              val countRef = ref 0
              val pruneSqRef = ref 1.0e30

              fun updateBound () =
                if !countRef < k then pruneSqRef := 1.0e30
                else
                  case PriorityQueue.peek pq of
                    NONE => pruneSqRef := 1.0e30
                  | SOME (_, worstSep, _) =>
                      let val d2 = angleToChordSq worstSep
                      in pruneSqRef := d2 * (1.0 + 1.0e~12) + 1.0e~24 end

              fun consider (e : 'a sky_entry) =
                let
                  val dx = #x e - qx
                  val dy = #y e - qy
                  val dz = #z e - qz
                  val d2 = dx * dx + dy * dy + dz * dz
                in
                  if !countRef < k orelse d2 <= !pruneSqRef then
                    let
                      val sepRad = angularSepRad (center, #coord e)
                      val item = (#idx e, sepRad, #payload e)
                    in
                      if !countRef < k then
                        (PriorityQueue.push (pq, item);
                         countRef := !countRef + 1;
                         updateBound ())
                      else
                        case PriorityQueue.peek pq of
                          SOME worst =>
                            if compareHit (item, worst) = LESS then
                              (ignore (PriorityQueue.pop pq);
                               PriorityQueue.push (pq, item);
                               updateBound ())
                            else ()
                        | NONE => ()
                    end
                  else ()
                end

              fun visit (nd : 'a kd_node) : unit =
                case nd of
                  KdEmpty => ()
                | KdLeaf {minX, maxX, minY, maxY, minZ, maxZ, items} =>
                    if !countRef >= k andalso
                       aabbDistSq (qx, qy, qz, minX, maxX, minY, maxY, minZ, maxZ) > !pruneSqRef then ()
                    else Vector.app consider items
                | KdSplit {minX, maxX, minY, maxY, minZ, maxZ, left, right, ...} =>
                    if !countRef >= k andalso
                       aabbDistSq (qx, qy, qz, minX, maxX, minY, maxY, minZ, maxZ) > !pruneSqRef then ()
                    else
                      let
                        val dl = nodeMinDistSq (qx, qy, qz, left)
                        val dr = nodeMinDistSq (qx, qy, qz, right)
                      in
                        if dl <= dr then
                          (if !countRef < k orelse dl <= !pruneSqRef then visit left else ();
                           if !countRef < k orelse dr <= !pruneSqRef then visit right else ())
                        else
                          (if !countRef < k orelse dr <= !pruneSqRef then visit right else ();
                           if !countRef < k orelse dl <= !pruneSqRef then visit left else ())
                      end

              val _ = visit (#root index)
              fun drain acc =
                case PriorityQueue.pop pq of
                  NONE => acc
                | SOME item => drain (item :: acc)
            in
              ListSort.sort compareHit (drain [])
            end
    end

  fun crossMatch {catA : AstroFrame.sky_coord vector,
                  catB : AstroFrame.sky_coord vector,
                  maxSep : AstroConst.angle} : cross_match vector =
    let
      val ctx = "AstroVo.crossMatch"
      val maxSepRad = AstroConst.toRad maxSep
      val _ =
        if maxSepRad < 0.0 then invalidArg (ctx, "crossMatch maxSep must be non-negative")
        else ()
      val nA = Vector.length catA
      val nB = Vector.length catB
    in
      if nA = 0 orelse nB = 0 then Vector.fromList []
      else
        let
          val bIndexed = Vector.tabulate (nB, fn i => (Vector.sub (catB, i), ()))
          val treeB = buildSkyIndex bIndexed
          val refFrameB = valOf (#frameOpt treeB)
          val maxChordSq = angleToChordSq maxSepRad

          fun findBest (coordA : AstroFrame.sky_coord) : (int * real) option =
            let
              val _ =
                if sameFrame (#frame coordA, refFrameB) then ()
                else invalidArg (ctx, "catA and catB coordinates must have matching frames")
              val (qx, qy, qz) = coordToUnitXyz coordA
              val bestRef = ref (NONE : (int * real) option)
              val pruneSqRef = ref (maxChordSq * (1.0 + 1.0e~12) + 1.0e~24)

              fun consider (e : unit sky_entry) =
                let
                  val dx = #x e - qx
                  val dy = #y e - qy
                  val dz = #z e - qz
                  val d2 = dx * dx + dy * dy + dz * dz
                in
                  if d2 <= !pruneSqRef then
                    let
                      val sepRad = angularSepRad (coordA, #coord e)
                    in
                      if sepRad <= maxSepRad then
                        case !bestRef of
                          NONE =>
                            (bestRef := SOME (#idx e, sepRad);
                             pruneSqRef := angleToChordSq sepRad * (1.0 + 1.0e~12) + 1.0e~24)
                        | SOME (bIdx, bSep) =>
                            if sepRad < bSep orelse (Real.== (sepRad, bSep) andalso #idx e < bIdx) then
                              (bestRef := SOME (#idx e, sepRad);
                               pruneSqRef := angleToChordSq sepRad * (1.0 + 1.0e~12) + 1.0e~24)
                            else ()
                      else ()
                    end
                  else ()
                end

              fun visit (nd : unit kd_node) : unit =
                case nd of
                  KdEmpty => ()
                | KdLeaf {minX, maxX, minY, maxY, minZ, maxZ, items} =>
                    if aabbDistSq (qx, qy, qz, minX, maxX, minY, maxY, minZ, maxZ) > !pruneSqRef then ()
                    else Vector.app consider items
                | KdSplit {minX, maxX, minY, maxY, minZ, maxZ, left, right, ...} =>
                    if aabbDistSq (qx, qy, qz, minX, maxX, minY, maxY, minZ, maxZ) > !pruneSqRef then ()
                    else
                      let
                        val dl = nodeMinDistSq (qx, qy, qz, left)
                        val dr = nodeMinDistSq (qx, qy, qz, right)
                      in
                        if dl <= dr then
                          (if dl <= !pruneSqRef then visit left else ();
                           if dr <= !pruneSqRef then visit right else ())
                        else
                          (if dr <= !pruneSqRef then visit right else ();
                           if dl <= !pruneSqRef then visit left else ())
                      end

              val _ = visit (#root treeB)
            in
              !bestRef
            end

          fun collect (i, acc) =
            if i >= nA then List.rev acc
            else
              case findBest (Vector.sub (catA, i)) of
                NONE => collect (i + 1, acc)
              | SOME (j, sep) => collect (i + 1, {idxA = i, idxB = j, sepRad = sep} :: acc)
        in
          Vector.fromList (collect (0, []))
        end
    end
end
