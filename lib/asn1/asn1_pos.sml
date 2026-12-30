(* Implements: ASN1_POS *)
structure Asn1Pos :> ASN1_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Lexical
    | Tag
    | Length
    | Content
    | Canonical
    | Indefinite
    | Pem
    | Schema
    | Constraint
    | Per
    | Oer
    | Xer
    | Jer
    | Path
    | Limit
    | Serialization
    | Io

  type error = error_category SourcePos.diagnostic

  exception Asn1Error of error

  val start : pos = SourcePos.start
  val emptySpan : span = SourcePos.emptySpan

  fun byteSpan (src, offset, len) : span =
    let
      val off = IntInf.fromInt (Int.max (0, offset))
      val endOff = IntInf.+ (off, IntInf.fromInt (Int.max (0, len)))
    in
      SourcePos.byteRange (src, off, endOff)
    end

  fun bitSpan (src, byteOff, bitOff) : span =
    let
      val bo = IntInf.fromInt (Int.max (0, byteOff))
      val bi = Int.max (0, Int.min (7, bitOff))
      val p : pos = {byteOffset = bo, bitOffset = bi, line = 0, column = 0}
    in
      {source = src, startPos = p, endPos = p}
    end

  fun categoryName c =
    case c of
        Lexical => "Lexical"
      | Tag => "Tag"
      | Length => "Length"
      | Content => "Content"
      | Canonical => "Canonical"
      | Indefinite => "Indefinite"
      | Pem => "Pem"
      | Schema => "Schema"
      | Constraint => "Constraint"
      | Per => "Per"
      | Oer => "Oer"
      | Xer => "Xer"
      | Jer => "Jer"
      | Path => "Path"
      | Limit => "Limit"
      | Serialization => "Serialization"
      | Io => "Io"

  val formatPos = SourcePos.formatPos

  fun formatError (e : error) =
    SourcePos.formatDiagnostic categoryName e

  fun formatErrorWithSource (src, e : error) =
    SourcePos.formatDiagnosticWithSource categoryName (src, e)

  fun formatHexDump (bytes, e : error) =
    let
      val header = formatError e
      val dump = SourcePos.formatHexDump (bytes, #byteOffset (#startPos (#span e)), 16)
    in
      if dump = "" then header else header ^ "\n" ^ dump
    end
end
