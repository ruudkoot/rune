(* Source positions, spans, and structured diagnostics for lib/sgml. *)
structure SgmlPos :> SGML_POS =
struct
  type pos = {byteOffset : int, line : int, column : int}
  type span = {source : string option, startPos : pos, endPos : pos}

  datatype error_category =
      Lexical
    | Syntax
    | Declaration
    | Dtd
    | Validity
    | Entity
    | Catalog
    | Link
    | Concur
    | Encoding
    | Limit
    | EntityBoundary
    | Serialization

  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    entityStack : string list
  }

  exception SgmlError of error

  val start : pos = {byteOffset = 0, line = 1, column = 1}

  fun spanAt (src, p) = {source = src, startPos = p, endPos = p}

  fun spanBetween (s1 : span, s2 : span) =
    {source = #source s1, startPos = #startPos s1, endPos = #endPos s2}

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | Syntax => "Syntax"
    | Declaration => "Declaration"
    | Dtd => "Dtd"
    | Validity => "Validity"
    | Entity => "Entity"
    | Catalog => "Catalog"
    | Link => "Link"
    | Concur => "Concur"
    | Encoding => "Encoding"
    | Limit => "Limit"
    | EntityBoundary => "EntityBoundary"
    | Serialization => "Serialization"

  fun formatPos (p : pos) =
    Int.toString (#line p) ^ ":" ^ Int.toString (#column p)

  fun formatError (e : error) =
    let
      val prefix =
        case #source (#span e) of
          SOME s => s ^ ":"
        | NONE => ""
      val stackSuffix =
        case #entityStack e of
          [] => ""
        | xs => " (entities: " ^ String.concatWith " -> " xs ^ ")"
    in
      prefix ^ formatPos (#startPos (#span e)) ^ ": [" ^
      categoryName (#category e) ^ "/" ^ #code e ^ "] " ^
      #message e ^ stackSuffix
    end

  fun extractLine (src : string, targetLine : int) : string option =
    let
      val n = String.size src
      fun scan (i, line, lineStart) =
        if line = targetLine then
          let
            fun findEnd j =
              if j >= n then j
              else
                let val c = String.sub (src, j)
                in if c = #"\n" orelse c = #"\r" then j else findEnd (j + 1)
                end
          in
            SOME (String.substring (src, lineStart, findEnd lineStart - lineStart))
          end
        else if i >= n then NONE
        else
          let val c = String.sub (src, i)
          in
            if c = #"\r" then
              let val nextI = if i + 1 < n andalso String.sub (src, i + 1) = #"\n" then i + 2 else i + 1
              in scan (nextI, line + 1, nextI)
              end
            else if c = #"\n" then
              scan (i + 1, line + 1, i + 1)
            else
              scan (i + 1, line, lineStart)
          end
    in
      if targetLine < 1 then NONE else scan (0, 1, 0)
    end

  fun formatErrorWithSource (src : string) (e : error) =
    let
      val head = formatError e
      val lineNo = #line (#startPos (#span e))
      val colNo = #column (#startPos (#span e))
    in
      case extractLine (src, lineNo) of
        NONE => head
      | SOME lineText =>
          let
            val padCount = if colNo > 1 then colNo - 1 else 0
            val pad = CharVector.tabulate (padCount, fn _ => #" ")
          in
            head ^ "\n  " ^ lineText ^ "\n  " ^ pad ^ "^"
          end
    end
end
