(* YAML source positions and structured diagnostics (docs/plans/lib/yaml.md, M1). *)

(* Implements: YAML_POS *)
structure YamlPos :> YAML_POS =
struct
  type pos = {byteOffset : int, line : int, column : int}
  type span = {source : string option, startPos : pos, endPos : pos}

  datatype error_category =
      Lexical
    | Syntax
    | Directive
    | Tag
    | Anchor
    | Alias
    | CyclicAlias
    | DuplicateKey
    | Schema
    | Encoding
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  exception YamlError of error

  val start : pos = {byteOffset = 0, line = 1, column = 1}
  val emptySpan : span = {source = NONE, startPos = start, endPos = start}

  fun formatPos ({line, column, ...} : pos) =
    Int.toString line ^ ":" ^ Int.toString column

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | Syntax => "Syntax"
    | Directive => "Directive"
    | Tag => "Tag"
    | Anchor => "Anchor"
    | Alias => "Alias"
    | CyclicAlias => "CyclicAlias"
    | DuplicateKey => "DuplicateKey"
    | Schema => "Schema"
    | Encoding => "Encoding"
    | Limit => "Limit"
    | Path => "Path"
    | Patch => "Patch"
    | Serialization => "Serialization"
    | Io => "Io"

  fun formatError ({category, code, message, span, context} : error) =
    let
      val src = case #source span of SOME s => s ^ ":" | NONE => ""
      val ctx = case context of SOME c => " (" ^ c ^ ")" | NONE => ""
    in
      src ^ formatPos (#startPos span) ^ ": [" ^ categoryName category ^ "/" ^ code ^ "] " ^ message ^ ctx
    end

  fun nthLine (src : string, targetLine : int) : string option =
    if targetLine < 1 then NONE
    else
      let
        val n = String.size src
        fun scan (i, curLine, lineStart) =
          if i >= n then
            if curLine = targetLine then SOME (String.substring (src, lineStart, n - lineStart))
            else NONE
          else
            let
              val c = String.sub (src, i)
            in
              if c = #"\n" then
                if curLine = targetLine then
                  let
                    val lineEnd =
                      if i > lineStart andalso String.sub (src, i - 1) = #"\r" then i - 1 else i
                  in
                    SOME (String.substring (src, lineStart, lineEnd - lineStart))
                  end
                else
                  scan (i + 1, curLine + 1, i + 1)
              else if c = #"\r" then
                if curLine = targetLine then
                  SOME (String.substring (src, lineStart, i - lineStart))
                else
                  let
                    val nextI = if i + 1 < n andalso String.sub (src, i + 1) = #"\n" then i + 2 else i + 1
                  in
                    scan (nextI, curLine + 1, nextI)
                  end
              else
                scan (i + 1, curLine, lineStart)
            end
      in
        scan (0, 1, 0)
      end

  fun repeatChar (c : char, count : int) : string =
    if count <= 0 then ""
    else CharVector.tabulate (count, fn _ => c)

  fun formatErrorWithSource (src : string, e : error) : string =
    let
      val header = formatError e
      val sp = #span e
      val startLine = #line (#startPos sp)
      val startCol = #column (#startPos sp)
      val endLine = #line (#endPos sp)
      val endCol = #column (#endPos sp)
    in
      case nthLine (src, startLine) of
        NONE => header
      | SOME lineText =>
          let
            val lineNumStr = Int.toString startLine
            val pad = repeatChar (#" ", String.size lineNumStr)
            val caretOffset = Int.max (0, startCol - 1)
            val caretLen =
              if endLine = startLine andalso endCol > startCol then
                Int.min (endCol - startCol, Int.max (1, String.size lineText - caretOffset + 1))
              else 1
          in
            header ^ "\n"
            ^ lineNumStr ^ " | " ^ lineText ^ "\n"
            ^ pad ^ " | " ^ repeatChar (#" ", caretOffset) ^ repeatChar (#"^", caretLen)
          end
    end
end
