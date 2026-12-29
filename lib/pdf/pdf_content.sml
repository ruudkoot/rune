(* Bidirectional PDF page and Form XObject graphics content-stream parser,
   serializer, and Geom2d / Color constructors (ISO 32000-2 sections 8-9). *)

(* Implements: PDF_CONTENT *)
structure PdfContent :> PDF_CONTENT =
struct
  datatype tj_item =
      TjText of Word8Vector.vector
    | TjAdjust of real

  datatype op_code =
      Save
    | Restore
    | ConcatMatrix of Geom2d.matrix
    | SetLineWidth of real
    | SetLineCap of int
    | SetLineJoin of int
    | SetMiterLimit of real
    | SetDash of real list * real
    | SetRenderingIntent of string
    | SetFlatness of real
    | SetExtGState of string
    | MoveTo of real * real
    | LineTo of real * real
    | CurveTo of real * real * real * real * real * real
    | CurveToV of real * real * real * real
    | CurveToY of real * real * real * real
    | Rect of real * real * real * real
    | ClosePath
    | Stroke
    | CloseStroke
    | Fill
    | FillEvenOdd
    | FillStroke
    | FillStrokeEvenOdd
    | CloseFillStroke
    | CloseFillStrokeEvenOdd
    | EndPath
    | Clip
    | ClipEvenOdd
    | SetFillGray of real
    | SetStrokeGray of real
    | SetFillRgb of real * real * real
    | SetStrokeRgb of real * real * real
    | SetFillCmyk of real * real * real * real
    | SetStrokeCmyk of real * real * real * real
    | SetFillColorSpace of string
    | SetStrokeColorSpace of string
    | SetFillColorN of real list * string option
    | SetStrokeColorN of real list * string option
    | PaintShading of string
    | PaintXObject of string
    | InlineImage of {dict : (string * PdfCos.obj) list, data : Word8Vector.vector}
    | BeginText
    | EndText
    | SetCharSpacing of real
    | SetWordSpacing of real
    | SetHorizScale of real
    | SetLeading of real
    | SetFont of string * real
    | SetTextRenderMode of int
    | SetTextRise of real
    | MoveText of real * real
    | MoveTextSetLeading of real * real
    | SetTextMatrix of Geom2d.matrix
    | NextLine
    | ShowText of Word8Vector.vector
    | NextLineShowText of Word8Vector.vector
    | NextLineSpacingShowText of real * real * Word8Vector.vector
    | ShowTextAdjusted of tj_item list
    | BeginMarked of string
    | BeginMarkedProps of string * PdfCos.obj
    | EndMarked
    | RawOp of string * PdfCos.obj list

  (* ---- Helpers ---- *)

  fun failSyntax offOpt msg = PdfLex.fail PdfCos.SyntaxError offOpt msg
  fun failTrunc offOpt msg = PdfLex.fail PdfCos.TruncatedData offOpt msg

  fun expectReal (ob : PdfCos.obj, opName : string, off : int) : real =
    case PdfCos.asReal ob of
      SOME r => r
    | NONE => failSyntax (SOME off) ("operator '" ^ opName ^ "' expects numeric operand")

  fun expectInt (ob : PdfCos.obj, opName : string, off : int) : int =
    case ob of
      PdfCos.Int k => k
    | _ => failSyntax (SOME off) ("operator '" ^ opName ^ "' expects integer operand")

  fun expectName (ob : PdfCos.obj, opName : string, off : int) : string =
    case ob of
      PdfCos.Name s => s
    | _ => failSyntax (SOME off) ("operator '" ^ opName ^ "' expects name operand")

  fun expectStr (ob : PdfCos.obj, opName : string, off : int) : Word8Vector.vector =
    case ob of
      PdfCos.Str v => v
    | _ => failSyntax (SOME off) ("operator '" ^ opName ^ "' expects string operand")

  fun expectArity (opName : string, expected : int, args : PdfCos.obj list, off : int) : unit =
    if List.length args = expected then ()
    else
      failSyntax (SOME off)
        ("operator '" ^ opName ^ "' expects " ^ PdfLex.formatInt expected
         ^ " operand(s), got " ^ PdfLex.formatInt (List.length args))

  fun parseColorN (opName : string, args : PdfCos.obj list, allowName : bool, off : int)
      : real list * string option =
    let
      fun go ([], numsAcc) = (List.rev numsAcc, NONE)
        | go ([PdfCos.Name nm], numsAcc) =
            if allowName then (List.rev numsAcc, SOME nm)
            else failSyntax (SOME off) ("operator '" ^ opName ^ "' does not accept a pattern name")
        | go (ob :: rest, numsAcc) =
            go (rest, expectReal (ob, opName, off) :: numsAcc)
    in
      case args of
        [] => failSyntax (SOME off) ("operator '" ^ opName ^ "' expects at least one operand")
      | _ => go (args, [])
    end

  fun buildOp (opName : string, args : PdfCos.obj list, off : int) : op_code =
    case opName of
      "q" => (expectArity ("q", 0, args, off); Save)
    | "Q" => (expectArity ("Q", 0, args, off); Restore)
    | "cm" =>
        (case args of
           [a, b, c, d, e, f] =>
             ConcatMatrix {
               a = expectReal (a, "cm", off),
               b = expectReal (b, "cm", off),
               c = expectReal (c, "cm", off),
               d = expectReal (d, "cm", off),
               e = expectReal (e, "cm", off),
               f = expectReal (f, "cm", off)
             }
         | _ => (expectArity ("cm", 6, args, off); Save))
    | "w" =>
        (case args of
           [x] => SetLineWidth (expectReal (x, "w", off))
         | _ => (expectArity ("w", 1, args, off); Save))
    | "J" =>
        (case args of
           [x] => SetLineCap (expectInt (x, "J", off))
         | _ => (expectArity ("J", 1, args, off); Save))
    | "j" =>
        (case args of
           [x] => SetLineJoin (expectInt (x, "j", off))
         | _ => (expectArity ("j", 1, args, off); Save))
    | "M" =>
        (case args of
           [x] => SetMiterLimit (expectReal (x, "M", off))
         | _ => (expectArity ("M", 1, args, off); Save))
    | "d" =>
        (case args of
           [PdfCos.Array arr, phase] =>
             let
               val dashes =
                 Vector.foldr (fn (el, acc) => expectReal (el, "d", off) :: acc) [] arr
             in
               SetDash (dashes, expectReal (phase, "d", off))
             end
         | [_, _] => failSyntax (SOME off) "operator 'd' expects array and number"
         | _ => (expectArity ("d", 2, args, off); Save))
    | "ri" =>
        (case args of
           [x] => SetRenderingIntent (expectName (x, "ri", off))
         | _ => (expectArity ("ri", 1, args, off); Save))
    | "i" =>
        (case args of
           [x] => SetFlatness (expectReal (x, "i", off))
         | _ => (expectArity ("i", 1, args, off); Save))
    | "gs" =>
        (case args of
           [x] => SetExtGState (expectName (x, "gs", off))
         | _ => (expectArity ("gs", 1, args, off); Save))
    | "m" =>
        (case args of
           [x, y] => MoveTo (expectReal (x, "m", off), expectReal (y, "m", off))
         | _ => (expectArity ("m", 2, args, off); Save))
    | "l" =>
        (case args of
           [x, y] => LineTo (expectReal (x, "l", off), expectReal (y, "l", off))
         | _ => (expectArity ("l", 2, args, off); Save))
    | "c" =>
        (case args of
           [x1, y1, x2, y2, x3, y3] =>
             CurveTo (expectReal (x1, "c", off), expectReal (y1, "c", off),
                      expectReal (x2, "c", off), expectReal (y2, "c", off),
                      expectReal (x3, "c", off), expectReal (y3, "c", off))
         | _ => (expectArity ("c", 6, args, off); Save))
    | "v" =>
        (case args of
           [x2, y2, x3, y3] =>
             CurveToV (expectReal (x2, "v", off), expectReal (y2, "v", off),
                       expectReal (x3, "v", off), expectReal (y3, "v", off))
         | _ => (expectArity ("v", 4, args, off); Save))
    | "y" =>
        (case args of
           [x1, y1, x3, y3] =>
             CurveToY (expectReal (x1, "y", off), expectReal (y1, "y", off),
                       expectReal (x3, "y", off), expectReal (y3, "y", off))
         | _ => (expectArity ("y", 4, args, off); Save))
    | "re" =>
        (case args of
           [x, y, w, h] =>
             Rect (expectReal (x, "re", off), expectReal (y, "re", off),
                   expectReal (w, "re", off), expectReal (h, "re", off))
         | _ => (expectArity ("re", 4, args, off); Save))
    | "h" => (expectArity ("h", 0, args, off); ClosePath)
    | "S" => (expectArity ("S", 0, args, off); Stroke)
    | "s" => (expectArity ("s", 0, args, off); CloseStroke)
    | "f" => (expectArity ("f", 0, args, off); Fill)
    | "F" => (expectArity ("F", 0, args, off); Fill)
    | "f*" => (expectArity ("f*", 0, args, off); FillEvenOdd)
    | "B" => (expectArity ("B", 0, args, off); FillStroke)
    | "B*" => (expectArity ("B*", 0, args, off); FillStrokeEvenOdd)
    | "b" => (expectArity ("b", 0, args, off); CloseFillStroke)
    | "b*" => (expectArity ("b*", 0, args, off); CloseFillStrokeEvenOdd)
    | "n" => (expectArity ("n", 0, args, off); EndPath)
    | "W" => (expectArity ("W", 0, args, off); Clip)
    | "W*" => (expectArity ("W*", 0, args, off); ClipEvenOdd)
    | "g" =>
        (case args of
           [x] => SetFillGray (expectReal (x, "g", off))
         | _ => (expectArity ("g", 1, args, off); Save))
    | "G" =>
        (case args of
           [x] => SetStrokeGray (expectReal (x, "G", off))
         | _ => (expectArity ("G", 1, args, off); Save))
    | "rg" =>
        (case args of
           [r, g, b] =>
             SetFillRgb (expectReal (r, "rg", off), expectReal (g, "rg", off),
                         expectReal (b, "rg", off))
         | _ => (expectArity ("rg", 3, args, off); Save))
    | "RG" =>
        (case args of
           [r, g, b] =>
             SetStrokeRgb (expectReal (r, "RG", off), expectReal (g, "RG", off),
                           expectReal (b, "RG", off))
         | _ => (expectArity ("RG", 3, args, off); Save))
    | "k" =>
        (case args of
           [c, m, y, k] =>
             SetFillCmyk (expectReal (c, "k", off), expectReal (m, "k", off),
                          expectReal (y, "k", off), expectReal (k, "k", off))
         | _ => (expectArity ("k", 4, args, off); Save))
    | "K" =>
        (case args of
           [c, m, y, k] =>
             SetStrokeCmyk (expectReal (c, "K", off), expectReal (m, "K", off),
                            expectReal (y, "K", off), expectReal (k, "K", off))
         | _ => (expectArity ("K", 4, args, off); Save))
    | "cs" =>
        (case args of
           [x] => SetFillColorSpace (expectName (x, "cs", off))
         | _ => (expectArity ("cs", 1, args, off); Save))
    | "CS" =>
        (case args of
           [x] => SetStrokeColorSpace (expectName (x, "CS", off))
         | _ => (expectArity ("CS", 1, args, off); Save))
    | "sc" => SetFillColorN (parseColorN ("sc", args, false, off))
    | "scn" => SetFillColorN (parseColorN ("scn", args, true, off))
    | "SC" => SetStrokeColorN (parseColorN ("SC", args, false, off))
    | "SCN" => SetStrokeColorN (parseColorN ("SCN", args, true, off))
    | "sh" =>
        (case args of
           [x] => PaintShading (expectName (x, "sh", off))
         | _ => (expectArity ("sh", 1, args, off); Save))
    | "Do" =>
        (case args of
           [x] => PaintXObject (expectName (x, "Do", off))
         | _ => (expectArity ("Do", 1, args, off); Save))
    | "BT" => (expectArity ("BT", 0, args, off); BeginText)
    | "ET" => (expectArity ("ET", 0, args, off); EndText)
    | "Tc" =>
        (case args of
           [x] => SetCharSpacing (expectReal (x, "Tc", off))
         | _ => (expectArity ("Tc", 1, args, off); Save))
    | "Tw" =>
        (case args of
           [x] => SetWordSpacing (expectReal (x, "Tw", off))
         | _ => (expectArity ("Tw", 1, args, off); Save))
    | "Tz" =>
        (case args of
           [x] => SetHorizScale (expectReal (x, "Tz", off))
         | _ => (expectArity ("Tz", 1, args, off); Save))
    | "TL" =>
        (case args of
           [x] => SetLeading (expectReal (x, "TL", off))
         | _ => (expectArity ("TL", 1, args, off); Save))
    | "Tf" =>
        (case args of
           [nm, sz] => SetFont (expectName (nm, "Tf", off), expectReal (sz, "Tf", off))
         | _ => (expectArity ("Tf", 2, args, off); Save))
    | "Tr" =>
        (case args of
           [x] => SetTextRenderMode (expectInt (x, "Tr", off))
         | _ => (expectArity ("Tr", 1, args, off); Save))
    | "Ts" =>
        (case args of
           [x] => SetTextRise (expectReal (x, "Ts", off))
         | _ => (expectArity ("Ts", 1, args, off); Save))
    | "Td" =>
        (case args of
           [tx, ty] => MoveText (expectReal (tx, "Td", off), expectReal (ty, "Td", off))
         | _ => (expectArity ("Td", 2, args, off); Save))
    | "TD" =>
        (case args of
           [tx, ty] => MoveTextSetLeading (expectReal (tx, "TD", off), expectReal (ty, "TD", off))
         | _ => (expectArity ("TD", 2, args, off); Save))
    | "Tm" =>
        (case args of
           [a, b, c, d, e, f] =>
             SetTextMatrix {
               a = expectReal (a, "Tm", off),
               b = expectReal (b, "Tm", off),
               c = expectReal (c, "Tm", off),
               d = expectReal (d, "Tm", off),
               e = expectReal (e, "Tm", off),
               f = expectReal (f, "Tm", off)
             }
         | _ => (expectArity ("Tm", 6, args, off); Save))
    | "T*" => (expectArity ("T*", 0, args, off); NextLine)
    | "Tj" =>
        (case args of
           [s] => ShowText (expectStr (s, "Tj", off))
         | _ => (expectArity ("Tj", 1, args, off); Save))
    | "'" =>
        (case args of
           [s] => NextLineShowText (expectStr (s, "'", off))
         | _ => (expectArity ("'", 1, args, off); Save))
    | "\"" =>
        (case args of
           [aw, ac, s] =>
             NextLineSpacingShowText (expectReal (aw, "\"", off), expectReal (ac, "\"", off),
                                      expectStr (s, "\"", off))
         | _ => (expectArity ("\"", 3, args, off); Save))
    | "TJ" =>
        (case args of
           [PdfCos.Array arr] =>
             let
               val items =
                 Vector.foldr (fn (el, acc) =>
                   case el of
                     PdfCos.Str v => TjText v :: acc
                   | _ =>
                       (case PdfCos.asReal el of
                          SOME r => TjAdjust r :: acc
                        | NONE => failSyntax (SOME off) "invalid item in TJ array")) [] arr
             in
               ShowTextAdjusted items
             end
         | [_] => failSyntax (SOME off) "operator 'TJ' expects an array operand"
         | _ => (expectArity ("TJ", 1, args, off); Save))
    | "BMC" =>
        (case args of
           [nm] => BeginMarked (expectName (nm, "BMC", off))
         | _ => (expectArity ("BMC", 1, args, off); Save))
    | "BDC" =>
        (case args of
           [nm, props] => BeginMarkedProps (expectName (nm, "BDC", off), props)
         | _ => (expectArity ("BDC", 2, args, off); Save))
    | "EMC" => (expectArity ("EMC", 0, args, off); EndMarked)
    | _ => RawOp (opName, args)

  (* ---- Inline image BI .. ID .. EI parser (ISO 32000-2 section 8.9.7) ---- *)

  fun byteAt (v : Word8Vector.vector, i : int) : int =
    Word8.toInt (Word8Vector.sub (v, i))

  fun dictGetAny (d : (string * PdfCos.obj) list, k1 : string, k2 : string) : PdfCos.obj option =
    case PdfCos.dictGet (d, k1) of
      SOME x => SOME x
    | NONE => PdfCos.dictGet (d, k2)

  fun expectedUncompressedInlineLen (d : (string * PdfCos.obj) list, maxBytes : int) : int option =
    case dictGetAny (d, "F", "Filter") of
      SOME PdfCos.Null => NONE
    | SOME _ => NONE
    | NONE =>
        (case (dictGetAny (d, "W", "Width"), dictGetAny (d, "H", "Height")) of
           (SOME (PdfCos.Int w), SOME (PdfCos.Int h)) =>
             if w < 0 orelse h < 0 then NONE
             else
               let
                 val isMask =
                   case dictGetAny (d, "IM", "ImageMask") of
                     SOME (PdfCos.Bool true) => true
                   | _ => false
                 val dimsOpt =
                   if isMask then SOME (1, 1)
                   else
                     let
                       val bpcOpt =
                         case dictGetAny (d, "BPC", "BitsPerComponent") of
                           SOME (PdfCos.Int b) =>
                             if b = 1 orelse b = 2 orelse b = 4 orelse b = 8 orelse b = 16 then
                               SOME b
                             else NONE
                         | _ => NONE
                       val compsOpt =
                         case dictGetAny (d, "CS", "ColorSpace") of
                           SOME (PdfCos.Name "G") => SOME 1
                         | SOME (PdfCos.Name "DeviceGray") => SOME 1
                         | SOME (PdfCos.Name "RGB") => SOME 3
                         | SOME (PdfCos.Name "DeviceRGB") => SOME 3
                         | SOME (PdfCos.Name "CMYK") => SOME 4
                         | SOME (PdfCos.Name "DeviceCMYK") => SOME 4
                         | SOME (PdfCos.Array arr) =>
                             if Vector.length arr >= 1 then
                               (case Vector.sub (arr, 0) of
                                  PdfCos.Name "I" => SOME 1
                                | PdfCos.Name "Indexed" => SOME 1
                                | _ => NONE)
                             else NONE
                         | _ => NONE
                     in
                       case (compsOpt, bpcOpt) of
                         (SOME c, SOME b) => SOME (c, b)
                       | _ => NONE
                     end
               in
                 case dimsOpt of
                   SOME (comps, bpc) =>
                     let
                       val bitsPerRowInf =
                         IntInf.* (IntInf.* (IntInf.fromInt w, IntInf.fromInt comps),
                                   IntInf.fromInt bpc)
                       val rowBytesInf =
                         IntInf.div (IntInf.+ (bitsPerRowInf, IntInf.fromInt 7), IntInf.fromInt 8)
                       val totalInf = IntInf.* (rowBytesInf, IntInf.fromInt h)
                     in
                       if IntInf.<= (totalInf, IntInf.fromInt maxBytes) then
                         SOME (IntInf.toInt totalInf)
                       else NONE
                     end
                 | NONE => NONE
               end
         | _ => NONE)

  fun looksLikeContentAfterEI (v : Word8Vector.vector, pos : int) : bool =
    let
      val n = Word8Vector.length v
      val limit = Int.min (n, pos + 32)
      fun check i =
        if i >= limit then true
        else
          let val c = byteAt (v, i)
          in
            (* Stop scanning at string/comment/hex opener which may contain anything *)
            if c = 0x28 (* '(' *) orelse c = 0x3C (* '<' *) orelse c = 0x25 (* '%' *) then true
            else if PdfLex.isWhitespaceByte c orelse (c >= 0x21 andalso c <= 0x7E) then
              check (i + 1)
            else false
          end
    in
      check pos
    end

  fun parseInlineImage (v : Word8Vector.vector, posAfterBI : int)
      : {dict : (string * PdfCos.obj) list, data : Word8Vector.vector} * int =
    let
      val n = Word8Vector.length v

      fun parsePairs (p0, acc) =
        let val p = PdfLex.skipWsAndComments (v, p0)
        in
          if p >= n then
            failTrunc (SOME p) "unterminated inline image before ID"
          else
            case PdfLex.matchKeywordAt (v, p, "ID") of
              SOME pAfterID => (PdfLex.dedupDictRev acc, pAfterID)
            | NONE =>
                if byteAt (v, p) <> 0x2F (* '/' *) then
                  failSyntax (SOME p) "expected name key or ID in inline image dictionary"
                else
                  let
                    val (key, p1) = PdfLex.parseNameAt (v, p)
                    val (value, p2) =
                      PdfLex.parseObjectWith {allowRefs = false, allowStream = false,
                                              resolveLength = fn _ => NONE} (v, p1)
                  in
                    parsePairs (p2, (key, value) :: acc)
                  end
        end

      val (dict, pAfterID) = parsePairs (posAfterBI, [])

      (* Single whitespace byte after ID (or CRLF as one EOL) *)
      val dataStart =
        if pAfterID >= n then
          failTrunc (SOME pAfterID) "truncated inline image after ID"
        else if pAfterID + 1 < n
                andalso byteAt (v, pAfterID) = 0x0D
                andalso byteAt (v, pAfterID + 1) = 0x0A
        then pAfterID + 2
        else if PdfLex.isWhitespaceByte (byteAt (v, pAfterID)) then
          pAfterID + 1
        else
          failSyntax (SOME pAfterID) "expected whitespace byte after inline image ID"

      fun checkEIAt (lenVal : int) : (Word8Vector.vector * int) option =
        if lenVal < 0 orelse lenVal > n - dataStart then NONE
        else
          let
            val pEndData = dataStart + lenVal
            val pEI = PdfLex.skipWsAndComments (v, pEndData)
          in
            case PdfLex.matchKeywordAt (v, pEI, "EI") of
              SOME pAfterEI =>
                SOME (Word8VectorSlice.vector (Word8VectorSlice.slice (v, dataStart, SOME lenVal)),
                      pAfterEI)
            | NONE => NONE
          end

      (* 1. Explicit PDF 2.0 /L or /Length *)
      val explicitRes =
        case dictGetAny (dict, "L", "Length") of
          SOME (PdfCos.Int k) =>
            (case checkEIAt k of
               SOME r => SOME r
             | NONE => failSyntax (SOME dataStart) "inline image /L does not match EI")
        | _ => NONE

      (* 2. Exact uncompressed byte count if known *)
      val exactRes =
        case explicitRes of
          SOME r => SOME r
        | NONE =>
            (case expectedUncompressedInlineLen (dict, n - dataStart) of
               SOME k => checkEIAt k
             | NONE => NONE)

      (* 3. General scan for whitespace + EI + boundary + plausible trailing content *)
      val (imgData, pAfterEI) =
        case exactRes of
          SOME r => r
        | NONE =>
            let
              fun scan (p, fallback : (int * int) option) =
                if p + 2 > n then
                  (case fallback of
                     SOME (dEnd, afterEI) =>
                       (Word8VectorSlice.vector
                          (Word8VectorSlice.slice (v, dataStart, SOME (dEnd - dataStart))),
                        afterEI)
                   | NONE => failTrunc (SOME dataStart) "missing EI terminator for inline image")
                else if byteAt (v, p) = 0x45 (* 'E' *)
                        andalso byteAt (v, p + 1) = 0x49 (* 'I' *)
                        andalso (p = dataStart orelse PdfLex.isWhitespaceByte (byteAt (v, p - 1)))
                        andalso (p + 2 = n orelse not (PdfLex.isRegularByte (byteAt (v, p + 2))))
                then
                  let
                    val dEnd =
                      if p >= dataStart + 2
                         andalso byteAt (v, p - 2) = 0x0D
                         andalso byteAt (v, p - 1) = 0x0A
                      then p - 2
                      else if p > dataStart andalso PdfLex.isWhitespaceByte (byteAt (v, p - 1)) then
                        p - 1
                      else p
                    val afterEI = p + 2
                  in
                    if looksLikeContentAfterEI (v, afterEI) then
                      (Word8VectorSlice.vector
                         (Word8VectorSlice.slice (v, dataStart, SOME (dEnd - dataStart))),
                       afterEI)
                    else
                      scan (p + 1, case fallback of NONE => SOME (dEnd, afterEI) | SOME _ => fallback)
                  end
                else
                  scan (p + 1, fallback)
            in
              scan (dataStart, NONE)
            end
    in
      ({dict = dict, data = imgData}, pAfterEI)
    end

  (* ---- Content stream parser ---- *)

  val maxGStateDepth = 256

  fun parse (v : Word8Vector.vector) : op_code list =
    let
      val n = Word8Vector.length v

      fun loop (pos0 : int, qDepth : int, operandsRev : PdfCos.obj list, opsAcc : op_code list) : op_code list =
        let val p = PdfLex.skipWsAndComments (v, pos0)
        in
          if p >= n then
            case operandsRev of
              [] => List.rev opsAcc
            | _ => failSyntax (SOME p) "trailing operands without operator at end of content stream"
          else
            let val c = byteAt (v, p)
            in
              if c = 0x28 (* '(' *) orelse c = 0x2F (* '/' *) orelse c = 0x5B (* '[' *)
                 orelse c = 0x3C (* '<' *)
              then
                let
                  val (ob, p') =
                    PdfLex.parseObjectWith {allowRefs = false, allowStream = false,
                                            resolveLength = fn _ => NONE} (v, p)
                in
                  loop (p', qDepth, ob :: operandsRev, opsAcc)
                end
              else if PdfLex.isDelimiterByte c then
                failSyntax (SOME p) ("unexpected delimiter in content stream: " ^ String.str (Char.chr c))
              else
                let val (tok, p1) = PdfLex.readRegularToken (v, p)
                in
                  if tok = "true" then loop (p1, qDepth, PdfCos.Bool true :: operandsRev, opsAcc)
                  else if tok = "false" then loop (p1, qDepth, PdfCos.Bool false :: operandsRev, opsAcc)
                  else if tok = "null" then loop (p1, qDepth, PdfCos.Null :: operandsRev, opsAcc)
                  else
                    case PdfLex.parsePdfNumber (tok, p) of
                      SOME numObj => loop (p1, qDepth, numObj :: operandsRev, opsAcc)
                    | NONE =>
                        if tok = "BI" then
                          let
                            val () =
                              case operandsRev of
                                [] => ()
                              | _ => failSyntax (SOME p) "unexpected operands before BI"
                            val (img, pAfterEI) = parseInlineImage (v, p1)
                          in
                            loop (pAfterEI, qDepth, [], InlineImage img :: opsAcc)
                          end
                        else
                          let
                            val opVal = buildOp (tok, List.rev operandsRev, p)
                            val nextQDepth =
                              case opVal of
                                Save =>
                                  let val d' = qDepth + 1
                                  in
                                    if d' > maxGStateDepth then
                                      PdfLex.fail PdfCos.LimitExceeded (SOME p)
                                        "graphics state stack depth (q/Q) exceeded limit"
                                    else d'
                                  end
                              | Restore => Int.max (0, qDepth - 1)
                              | _ => qDepth
                          in
                            loop (p1, nextQDepth, [], opVal :: opsAcc)
                          end
                end
            end
        end
    in
      loop (0, 0, [], [])
    end

  (* ---- Content stream serializer ---- *)

  fun pushReal (b : PdfLex.buf, x : real) : unit =
    PdfLex.bufPushString (b, PdfCos.formatReal x)

  fun pushReals (b : PdfLex.buf, xs : real list) : unit =
    let
      fun go ([], _) = ()
        | go (x :: rest, first) = (
            if not first then PdfLex.bufPushIntByte (b, 0x20) else ();
            pushReal (b, x);
            go (rest, false)
          )
    in
      go (xs, true)
    end

  fun pushMatrix (b : PdfLex.buf, {a, b = mb, c, d, e, f} : Geom2d.matrix) : unit =
    pushReals (b, [a, mb, c, d, e, f])

  fun serializeOpToBuf (b : PdfLex.buf, opv : op_code) : unit =
    case opv of
      Save => PdfLex.bufPushString (b, "q")
    | Restore => PdfLex.bufPushString (b, "Q")
    | ConcatMatrix m => (pushMatrix (b, m); PdfLex.bufPushString (b, " cm"))
    | SetLineWidth w => (pushReal (b, w); PdfLex.bufPushString (b, " w"))
    | SetLineCap cap => (PdfLex.bufPushString (b, PdfLex.formatInt cap ^ " J"))
    | SetLineJoin jn => (PdfLex.bufPushString (b, PdfLex.formatInt jn ^ " j"))
    | SetMiterLimit m => (pushReal (b, m); PdfLex.bufPushString (b, " M"))
    | SetDash (dashes, phase) => (
        PdfLex.bufPushIntByte (b, 0x5B); (* '[' *)
        pushReals (b, dashes);
        PdfLex.bufPushString (b, "] ");
        pushReal (b, phase);
        PdfLex.bufPushString (b, " d")
      )
    | SetRenderingIntent ri => (PdfLex.encodeNameToBuf (b, ri); PdfLex.bufPushString (b, " ri"))
    | SetFlatness fl => (pushReal (b, fl); PdfLex.bufPushString (b, " i"))
    | SetExtGState gs => (PdfLex.encodeNameToBuf (b, gs); PdfLex.bufPushString (b, " gs"))
    | MoveTo (x, y) => (pushReals (b, [x, y]); PdfLex.bufPushString (b, " m"))
    | LineTo (x, y) => (pushReals (b, [x, y]); PdfLex.bufPushString (b, " l"))
    | CurveTo (x1, y1, x2, y2, x3, y3) => (
        pushReals (b, [x1, y1, x2, y2, x3, y3]);
        PdfLex.bufPushString (b, " c")
      )
    | CurveToV (x2, y2, x3, y3) => (pushReals (b, [x2, y2, x3, y3]); PdfLex.bufPushString (b, " v"))
    | CurveToY (x1, y1, x3, y3) => (pushReals (b, [x1, y1, x3, y3]); PdfLex.bufPushString (b, " y"))
    | Rect (x, y, w, h) => (pushReals (b, [x, y, w, h]); PdfLex.bufPushString (b, " re"))
    | ClosePath => PdfLex.bufPushString (b, "h")
    | Stroke => PdfLex.bufPushString (b, "S")
    | CloseStroke => PdfLex.bufPushString (b, "s")
    | Fill => PdfLex.bufPushString (b, "f")
    | FillEvenOdd => PdfLex.bufPushString (b, "f*")
    | FillStroke => PdfLex.bufPushString (b, "B")
    | FillStrokeEvenOdd => PdfLex.bufPushString (b, "B*")
    | CloseFillStroke => PdfLex.bufPushString (b, "b")
    | CloseFillStrokeEvenOdd => PdfLex.bufPushString (b, "b*")
    | EndPath => PdfLex.bufPushString (b, "n")
    | Clip => PdfLex.bufPushString (b, "W")
    | ClipEvenOdd => PdfLex.bufPushString (b, "W*")
    | SetFillGray g => (pushReal (b, g); PdfLex.bufPushString (b, " g"))
    | SetStrokeGray g => (pushReal (b, g); PdfLex.bufPushString (b, " G"))
    | SetFillRgb (r, g, bl) => (pushReals (b, [r, g, bl]); PdfLex.bufPushString (b, " rg"))
    | SetStrokeRgb (r, g, bl) => (pushReals (b, [r, g, bl]); PdfLex.bufPushString (b, " RG"))
    | SetFillCmyk (c, m, y, k) => (pushReals (b, [c, m, y, k]); PdfLex.bufPushString (b, " k"))
    | SetStrokeCmyk (c, m, y, k) => (pushReals (b, [c, m, y, k]); PdfLex.bufPushString (b, " K"))
    | SetFillColorSpace cs => (PdfLex.encodeNameToBuf (b, cs); PdfLex.bufPushString (b, " cs"))
    | SetStrokeColorSpace cs => (PdfLex.encodeNameToBuf (b, cs); PdfLex.bufPushString (b, " CS"))
    | SetFillColorN (cs, nmOpt) => (
        if List.null cs andalso not (Option.isSome nmOpt) then
          failSyntax NONE "SetFillColorN requires at least one color component or pattern name"
        else ();
        pushReals (b, cs);
        (case nmOpt of
           NONE => ()
         | SOME nm => (
             if not (List.null cs) then PdfLex.bufPushIntByte (b, 0x20) else ();
             PdfLex.encodeNameToBuf (b, nm)
           ));
        PdfLex.bufPushString (b, " scn")
      )
    | SetStrokeColorN (cs, nmOpt) => (
        if List.null cs andalso not (Option.isSome nmOpt) then
          failSyntax NONE "SetStrokeColorN requires at least one color component or pattern name"
        else ();
        pushReals (b, cs);
        (case nmOpt of
           NONE => ()
         | SOME nm => (
             if not (List.null cs) then PdfLex.bufPushIntByte (b, 0x20) else ();
             PdfLex.encodeNameToBuf (b, nm)
           ));
        PdfLex.bufPushString (b, " SCN")
      )
    | PaintShading nm => (PdfLex.encodeNameToBuf (b, nm); PdfLex.bufPushString (b, " sh"))
    | PaintXObject nm => (PdfLex.encodeNameToBuf (b, nm); PdfLex.bufPushString (b, " Do"))
    | InlineImage {dict, data} => (
        PdfLex.bufPushString (b, "BI");
        List.app (fn (k, v) => (
          PdfLex.bufPushIntByte (b, 0x20);
          PdfLex.encodeNameToBuf (b, k);
          PdfLex.bufPushIntByte (b, 0x20);
          PdfLex.serializeObjToBuf (b, v)
        )) dict;
        PdfLex.bufPushString (b, "\nID\n");
        PdfLex.bufPushVec (b, data);
        PdfLex.bufPushString (b, "\nEI")
      )
    | BeginText => PdfLex.bufPushString (b, "BT")
    | EndText => PdfLex.bufPushString (b, "ET")
    | SetCharSpacing tc => (pushReal (b, tc); PdfLex.bufPushString (b, " Tc"))
    | SetWordSpacing tw => (pushReal (b, tw); PdfLex.bufPushString (b, " Tw"))
    | SetHorizScale tz => (pushReal (b, tz); PdfLex.bufPushString (b, " Tz"))
    | SetLeading tl => (pushReal (b, tl); PdfLex.bufPushString (b, " TL"))
    | SetFont (nm, sz) => (
        PdfLex.encodeNameToBuf (b, nm);
        PdfLex.bufPushIntByte (b, 0x20);
        pushReal (b, sz);
        PdfLex.bufPushString (b, " Tf")
      )
    | SetTextRenderMode m => PdfLex.bufPushString (b, PdfLex.formatInt m ^ " Tr")
    | SetTextRise ts => (pushReal (b, ts); PdfLex.bufPushString (b, " Ts"))
    | MoveText (tx, ty) => (pushReals (b, [tx, ty]); PdfLex.bufPushString (b, " Td"))
    | MoveTextSetLeading (tx, ty) => (pushReals (b, [tx, ty]); PdfLex.bufPushString (b, " TD"))
    | SetTextMatrix m => (pushMatrix (b, m); PdfLex.bufPushString (b, " Tm"))
    | NextLine => PdfLex.bufPushString (b, "T*")
    | ShowText v => (PdfLex.encodeLiteralStringToBuf (b, v); PdfLex.bufPushString (b, " Tj"))
    | NextLineShowText v => (PdfLex.encodeLiteralStringToBuf (b, v); PdfLex.bufPushString (b, " '"))
    | NextLineSpacingShowText (aw, ac, v) => (
        pushReals (b, [aw, ac]);
        PdfLex.bufPushIntByte (b, 0x20);
        PdfLex.encodeLiteralStringToBuf (b, v);
        PdfLex.bufPushString (b, " \"")
      )
    | ShowTextAdjusted items =>
        let
          fun pushItems ([], _) = ()
            | pushItems (it :: rest, first) = (
                if not first then PdfLex.bufPushIntByte (b, 0x20) else ();
                (case it of
                   TjText v => PdfLex.encodeLiteralStringToBuf (b, v)
                 | TjAdjust r => pushReal (b, r));
                pushItems (rest, false)
              )
        in
          PdfLex.bufPushIntByte (b, 0x5B); (* '[' *)
          pushItems (items, true);
          PdfLex.bufPushString (b, "] TJ")
        end
    | BeginMarked tag => (PdfLex.encodeNameToBuf (b, tag); PdfLex.bufPushString (b, " BMC"))
    | BeginMarkedProps (tag, props) => (
        PdfLex.encodeNameToBuf (b, tag);
        PdfLex.bufPushIntByte (b, 0x20);
        PdfLex.serializeObjToBuf (b, props);
        PdfLex.bufPushString (b, " BDC")
      )
    | EndMarked => PdfLex.bufPushString (b, "EMC")
    | RawOp (nm, args) =>
        let
          val m = String.size nm
          fun allValid i =
            if i >= m then true
            else
              let val c = Char.ord (String.sub (nm, i))
              in
                c >= 0x21 andalso c <= 0x7E
                andalso PdfLex.isRegularByte c
                andalso allValid (i + 1)
              end
          val looksNumeric =
            (Option.isSome (PdfLex.parsePdfNumber (nm, 0)))
            handle PdfCos.PdfError _ => true
          val () =
            if m = 0 orelse not (allValid 0)
               orelse nm = "true" orelse nm = "false" orelse nm = "null"
               orelse nm = "BI" orelse nm = "ID" orelse nm = "EI"
               orelse looksNumeric
            then
              failSyntax NONE ("invalid PDF content operator name: " ^ nm)
            else ()
        in
          List.app (fn ob => (
            PdfLex.serializeObjToBuf (b, ob);
            PdfLex.bufPushIntByte (b, 0x20)
          )) args;
          PdfLex.bufPushString (b, nm)
        end

  fun serialize (ops : op_code list) : Word8Vector.vector =
    let
      val b = PdfLex.mkBuf (List.length ops * 16 + 32)
      fun loop ([], _) = ()
        | loop (opv :: rest, first) = (
            if not first then PdfLex.bufPushIntByte (b, 0x0A) else ();
            serializeOpToBuf (b, opv);
            loop (rest, false)
          )
    in
      loop (ops, true);
      PdfLex.bufToVector b
    end

  (* ---- Geom2d and Color builders ---- *)

  fun ptsClose (p1 : Geom2d.point, p2 : Geom2d.point) : bool =
    Real.abs (#x p1 - #x p2) <= 1.0e~9 andalso Real.abs (#y p1 - #y p2) <= 1.0e~9

  fun ensureStart (curPt : Geom2d.point option, p0 : Geom2d.point, acc : op_code list)
      : op_code list =
    case curPt of
      SOME p => if ptsClose (p, p0) then acc else MoveTo (#x p0, #y p0) :: acc
    | NONE => MoveTo (#x p0, #y p0) :: acc

  fun fromGeom2dSegments (segs : Geom2d.segment list) : op_code list =
    let
      fun addCubic ((c0, c1, c2, c3), (curPt, acc)) =
        let
          val acc1 = ensureStart (curPt, c0, acc)
          val opv = CurveTo (#x c1, #y c1, #x c2, #y c2, #x c3, #y c3)
        in
          (SOME c3, opv :: acc1)
        end

      fun step (seg, (curPt, acc)) =
        case seg of
          Geom2d.SegLine (p0, p1) =>
            let val acc1 = ensureStart (curPt, p0, acc)
            in (SOME p1, LineTo (#x p1, #y p1) :: acc1) end
        | Geom2d.SegQuad (p0, q1, p2) =>
            addCubic (Geom2d.quadToCubic (p0, q1, p2), (curPt, acc))
        | Geom2d.SegCubic (p0, c1, c2, p3) =>
            addCubic ((p0, c1, c2, p3), (curPt, acc))
        | Geom2d.SegArc arc =>
            List.foldl addCubic (curPt, acc) (Geom2d.arcToCubics arc)

      val (_, revOps) = List.foldl step (NONE, []) segs
    in
      List.rev revOps
    end

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) orelse x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun setFillColor (c : Color.t) : op_code =
    let val {r, g, b, ...} = Color.toSrgb c
    in SetFillRgb (clamp01 r, clamp01 g, clamp01 b) end

  fun setStrokeColor (c : Color.t) : op_code =
    let val {r, g, b, ...} = Color.toSrgb c
    in SetStrokeRgb (clamp01 r, clamp01 g, clamp01 b) end
end
