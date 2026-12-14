(* Bidirectional PDF page and Form XObject graphics content-stream AST.

   Parses and serializes ISO 32000-2 sections 8-9 graphics state, path,
   clipping, color, shading, XObject, inline image (`BI`/`ID`/`EI`), text, and
   Marked Content operators, with `Geom2d` curve/arc lowering and `Color` helpers.

   Area: Graphics *)
signature PDF_CONTENT =
sig
  (* ---- Types ---- *)

  (* Element of a `TJ` (`ShowTextAdjusted`) array: encoded text bytes or kerning adjustment. *)
  datatype tj_item =
      TjText of Word8Vector.vector (* Encoded glyph or character bytes to show. *)
    | TjAdjust of real             (* Horizontal displacement in thousandths of a text space unit. *)

  (* A PDF page or Form XObject graphics content-stream operator with typed operands. *)
  datatype op_code =
      Save                       (* `q`: push current graphics state onto the stack. *)
    | Restore                    (* `Q`: pop graphics state from the stack. *)
    | ConcatMatrix of Geom2d.matrix (* `cm`: concatenate affine matrix onto the CTM. *)
    | SetLineWidth of real       (* `w`: set stroke line width in user space units. *)
    | SetLineCap of int          (* `J`: set line cap style (`0` butt, `1` round, `2` square). *)
    | SetLineJoin of int         (* `j`: set line join style (`0` miter, `1` round, `2` bevel). *)
    | SetMiterLimit of real      (* `M`: set stroke miter limit ratio. *)
    | SetDash of real list * real (* `d`: set line dash pattern `(dashArray, dashPhase)`. *)
    | SetRenderingIntent of string (* `ri`: set color rendering intent name. *)
    | SetFlatness of real        (* `i`: set flatness tolerance in output device pixels. *)
    | SetExtGState of string     (* `gs`: apply named graphics state parameter dictionary. *)
    | MoveTo of real * real      (* `m`: begin new subpath at `(x, y)`. *)
    | LineTo of real * real      (* `l`: append straight line segment to `(x, y)`. *)
    | CurveTo of real * real * real * real * real * real (* `c`: append cubic Bezier `(x1, y1, x2, y2, x3, y3)`. *)
    | CurveToV of real * real * real * real (* `v`: append cubic Bezier with initial control point at current point. *)
    | CurveToY of real * real * real * real (* `y`: append cubic Bezier with final control point at `(x3, y3)`. *)
    | Rect of real * real * real * real (* `re`: append closed rectangle `(x, y, width, height)`. *)
    | ClosePath                  (* `h`: close current subpath with a straight line to its start. *)
    | Stroke                     (* `S`: stroke the current path. *)
    | CloseStroke                (* `s`: close and stroke the current path. *)
    | Fill                       (* `f` (or `F`): fill the current path using the nonzero winding rule. *)
    | FillEvenOdd                (* `f*`: fill the current path using the even-odd rule. *)
    | FillStroke                 (* `B`: fill (nonzero winding) and then stroke the current path. *)
    | FillStrokeEvenOdd          (* `B*`: fill (even-odd) and then stroke the current path. *)
    | CloseFillStroke            (* `b`: close, fill (nonzero winding), and stroke the current path. *)
    | CloseFillStrokeEvenOdd     (* `b*`: close, fill (even-odd), and stroke the current path. *)
    | EndPath                    (* `n`: end the current path without filling or stroking. *)
    | Clip                       (* `W`: intersect current clipping path using nonzero winding rule. *)
    | ClipEvenOdd                (* `W*`: intersect current clipping path using even-odd rule. *)
    | SetFillGray of real        (* `g`: set nonstroking color space to DeviceGray and gray level. *)
    | SetStrokeGray of real      (* `G`: set stroking color space to DeviceGray and gray level. *)
    | SetFillRgb of real * real * real (* `rg`: set nonstroking DeviceRGB color `(r, g, b)`. *)
    | SetStrokeRgb of real * real * real (* `RG`: set stroking DeviceRGB color `(r, g, b)`. *)
    | SetFillCmyk of real * real * real * real (* `k`: set nonstroking DeviceCMYK color `(c, m, y, k)`. *)
    | SetStrokeCmyk of real * real * real * real (* `K`: set stroking DeviceCMYK color `(c, m, y, k)`. *)
    | SetFillColorSpace of string (* `cs`: set nonstroking color space by name. *)
    | SetStrokeColorSpace of string (* `CS`: set stroking color space by name. *)
    | SetFillColorN of real list * string option (* `scn` (or `sc`): set nonstroking color components and optional pattern name. *)
    | SetStrokeColorN of real list * string option (* `SCN` (or `SC`): set stroking color components and optional pattern name. *)
    | PaintShading of string     (* `sh`: paint shape and color shading defined by named shading dictionary. *)
    | PaintXObject of string     (* `Do`: paint named Image or Form XObject. *)
    | InlineImage of {dict : (string * PdfCos.obj) list, data : Word8Vector.vector} (* `BI .. ID .. EI`: inline image dictionary and raw image bytes. *)
    | BeginText                  (* `BT`: begin a text object, initializing text matrices to identity. *)
    | EndText                    (* `ET`: end the current text object. *)
    | SetCharSpacing of real     (* `Tc`: set character spacing in unscaled text space units. *)
    | SetWordSpacing of real     (* `Tw`: set word spacing in unscaled text space units. *)
    | SetHorizScale of real      (* `Tz`: set horizontal text scaling percentage. *)
    | SetLeading of real         (* `TL`: set text leading in unscaled text space units. *)
    | SetFont of string * real   (* `Tf`: set text font resource name and font size. *)
    | SetTextRenderMode of int   (* `Tr`: set text rendering mode (`0..7`). *)
    | SetTextRise of real        (* `Ts`: set text rise offset from baseline. *)
    | MoveText of real * real    (* `Td`: move to start of next line offset by `(tx, ty)`. *)
    | MoveTextSetLeading of real * real (* `TD`: move to `(tx, ty)` and set leading to `-ty`. *)
    | SetTextMatrix of Geom2d.matrix (* `Tm`: set text matrix and text line matrix. *)
    | NextLine                   (* `T*`: move to start of next line using current leading. *)
    | ShowText of Word8Vector.vector (* `Tj`: show a text string. *)
    | NextLineShowText of Word8Vector.vector (* `'`: move to next line and show a text string. *)
    | NextLineSpacingShowText of real * real * Word8Vector.vector (* `"`: set word/char spacing, move to next line, and show text. *)
    | ShowTextAdjusted of tj_item list (* `TJ`: show one or more text strings with kerning adjustments. *)
    | BeginMarked of string      (* `BMC`: begin a marked-content sequence with tag name. *)
    | BeginMarkedProps of string * PdfCos.obj (* `BDC`: begin a marked-content sequence with tag and properties dict or name. *)
    | EndMarked                  (* `EMC`: end the current marked-content sequence. *)
    | RawOp of string * PdfCos.obj list (* Unrecognized or extension operator with its raw COS operands. *)

  (* ---- Parsing, serialization, and builders ---- *)

  (* `parse data` parses a PDF graphics content stream into a list of `op_code` values.

     Handles all standard graphics, path, color, text, inline image (`BI`/`ID`/`EI`),
     and Marked Content operators, preserving unrecognized operators as `RawOp`.

     Raises: `PdfCos.PdfError` with `PdfCos.SyntaxError`, `PdfCos.TruncatedData`,
     or `PdfCos.LimitExceeded` on malformed content streams.

     Example: `case parse (serialize [Save, MoveTo (1.0, 2.0), LineTo (3.0, 4.0), Stroke, Restore]) of [Save, MoveTo _, LineTo _, Stroke, Restore] => true | _ => false` *)
  val parse : Word8Vector.vector -> op_code list

  (* `serialize ops` serializes `ops` into canonical ASCII-safe PDF content-stream bytes.

     Formats all numbers via `PdfCos.formatReal` (no scientific notation, ASCII `-`).

     Raises: `PdfCos.PdfError` with `PdfCos.SyntaxError` on non-finite real operands.

     Example: `Byte.bytesToString (serialize [BeginText, SetFont ("F1", 12.0), ShowText (Byte.stringToBytes "Hi"), EndText]) = "BT\n/F1 12 Tf\n(Hi) Tj\nET"` *)
  val serialize : op_code list -> Word8Vector.vector

  (* `fromGeom2dSegments segs` converts `Geom2d` path segments into PDF path operators.

     Chains contiguous segments without redundant `MoveTo` operators, elevates
     quadratic Bezier segments (`SegQuad`) to cubics, and approximates elliptical
     arc segments (`SegArc`) as cubic Bezier chains.

     Example: `case fromGeom2dSegments [Geom2d.SegLine (Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0)), Geom2d.SegLine (Geom2d.pt (10.0, 0.0), Geom2d.pt (10.0, 5.0))] of [MoveTo _, LineTo _, LineTo _] => true | _ => false` *)
  val fromGeom2dSegments : Geom2d.segment list -> op_code list

  (* `setFillColor c` builds a `SetFillRgb` operator from `Color.toSrgb c` clamped to `[0, 1]`.

     Example: `case setFillColor Color.white of SetFillRgb (r, g, b) => Real.== (r, 1.0) andalso Real.== (g, 1.0) andalso Real.== (b, 1.0) | _ => false` *)
  val setFillColor : Color.t -> op_code

  (* `setStrokeColor c` builds a `SetStrokeRgb` operator from `Color.toSrgb c` clamped to `[0, 1]`. *)
  val setStrokeColor : Color.t -> op_code
end
