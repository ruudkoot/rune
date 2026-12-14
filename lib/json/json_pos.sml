(* Source positions, spans, and structured diagnostics for lib/json. *)

(* Implements: JSON_POS *)
structure JsonPos :> JSON_POS =
struct
  type pos = {byteOffset : int, line : int, column : int}

  type span = {source : string option, startPos : pos, endPos : pos}

  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | DuplicateKey
    | DialectError
    | Limit
    | Pointer
    | Patch
    | PatchTestFailed
    | Path
    | Canonical
    | Serialization
    | Io

  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  exception JsonError of error

  val start : pos = {byteOffset = 0, line = 1, column = 1}

  val emptySpan : span = {source = NONE, startPos = start, endPos = start}

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | Syntax => "Syntax"
    | Utf8 => "Utf8"
    | DuplicateKey => "DuplicateKey"
    | DialectError => "DialectError"
    | Limit => "Limit"
    | Pointer => "Pointer"
    | Patch => "Patch"
    | PatchTestFailed => "PatchTestFailed"
    | Path => "Path"
    | Canonical => "Canonical"
    | Serialization => "Serialization"
    | Io => "Io"

  fun formatPos ({line, column, ...} : pos) : string =
    Int.toString line ^ ":" ^ Int.toString column

  fun formatError ({category, code, message, span, context} : error) : string =
    let
      val prefix =
        case #source span of
          SOME name => name ^ ":" ^ formatPos (#startPos span) ^ ": "
        | NONE => formatPos (#startPos span) ^ ": "
      val ctx =
        case context of
          SOME c => " (" ^ c ^ ")"
        | NONE => ""
    in
      prefix ^ "[" ^ categoryName category ^ "/" ^ code ^ "] " ^ message ^ ctx
    end

  fun extractLine (src : string, targetLine : int) : string option =
    if targetLine < 1 then NONE
    else
      let
        val n = size src
        fun findStart (i, ln) =
          if ln = targetLine then SOME i
          else if i >= n then NONE
          else
            let val c = String.sub (src, i)
            in
              if c = #"\n" then findStart (i + 1, ln + 1)
              else if c = #"\r" then
                if i + 1 < n andalso String.sub (src, i + 1) = #"\n" then
                  findStart (i + 2, ln + 1)
                else
                  findStart (i + 1, ln + 1)
              else findStart (i + 1, ln)
            end
        fun findEnd i =
          if i >= n then n
          else
            let val c = String.sub (src, i)
            in if c = #"\n" orelse c = #"\r" then i else findEnd (i + 1) end
      in
        case findStart (0, 1) of
          NONE => NONE
        | SOME st => SOME (String.substring (src, st, findEnd st - st))
      end

  fun formatErrorWithSource (src : string, err : error) : string =
    let
      val header = formatError err
      val sp = #span err
      val sPos = #startPos sp
      val ePos = #endPos sp
      val lineNo = #line sPos
      val colNo = Int.max (1, #column sPos)
    in
      case extractLine (src, lineNo) of
        NONE => header
      | SOME lineText =>
          let
            val gutter = Int.toString lineNo
            val padGutter = CharVector.tabulate (size gutter, fn _ => #" ")
            val caretOffset = colNo - 1
            val caretLen =
              if #line ePos = lineNo andalso #column ePos > colNo then
                #column ePos - colNo
              else 1
            val spaces = CharVector.tabulate (caretOffset, fn _ => #" ")
            val carets = CharVector.tabulate (caretLen, fn _ => #"^")
          in
            header ^ "\n"
            ^ gutter ^ " | " ^ lineText ^ "\n"
            ^ padGutter ^ " | " ^ spaces ^ carets
          end
    end
end
