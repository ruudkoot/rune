(* Full WHATWG HTML Living Standard §13.2.5 80-state streaming tokenizer
   (pull reader, pure incremental push decoder) and symmetric bounded-memory
   streaming writer. *)

structure HtmlStream :> HTML_STREAM =
struct
  (* The tokenizer, push decoder and pull reader live in HtmlTokenizer. *)
  open HtmlTokenizer

  (* ---- Streaming HTML Writer ---- *)

  datatype write_event =
      WriteDoctype of {name : string option, publicId : string option, systemId : string option}
    | WriteStartTag of {name : string, attributes : (string * string) list}
    | WriteVoidTag of {name : string, attributes : (string * string) list}
    | WriteEndTag of string
    | WriteText of string
    | WriteRawText of string
    | WriteComment of string
    | WriteProcessingInstruction of {target : string, data : string}

  type write_options = {
    encoding : WhatwgEncoding.encoding,
    escapeNbsp : bool,
    escapeNonAscii : bool,
    minimizeBooleanAttrs : bool,
    validateBalance : bool
  }

  val defaultWriteOptions : write_options = {
    encoding = WhatwgEncoding.Utf8,
    escapeNbsp = false,
    escapeNonAscii = false,
    minimizeBooleanAttrs = true,
    validateBalance = true
  }

  type writer = {
    options : write_options,
    sink : string -> unit,
    tagStack : string list ref
  }

  fun escapeText (opts : write_options, s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new (n + 16)
      fun loop i =
        if i >= n then CharBuf.contents buf
        else
          let val c = String.sub (s, i) in
            if c = #"&" then (CharBuf.pushString (buf, "&amp;"); loop (i + 1))
            else if c = #"<" then (CharBuf.pushString (buf, "&lt;"); loop (i + 1))
            else if c = #">" then (CharBuf.pushString (buf, "&gt;"); loop (i + 1))
            else if #escapeNbsp opts andalso i + 1 < n andalso
                    String.sub (s, i) = #"\194" andalso String.sub (s, i + 1) = #"\160" then
              (CharBuf.pushString (buf, "&nbsp;"); loop (i + 2))
            else if #escapeNonAscii opts andalso ord c >= 128 then
              let
                val (cp, width) = case Utf8.decode (s, i) of SOME v => v | NONE => (ord c, 1)
              in
                CharBuf.pushString (buf, "&#x" ^ Int.fmt StringCvt.HEX cp ^ ";");
                loop (i + width)
              end
            else
              (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  fun escapeAttr (opts : write_options, s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new (n + 16)
      fun loop i =
        if i >= n then CharBuf.contents buf
        else
          let val c = String.sub (s, i) in
            if c = #"&" then (CharBuf.pushString (buf, "&amp;"); loop (i + 1))
            else if c = #"\"" then (CharBuf.pushString (buf, "&quot;"); loop (i + 1))
            else if #escapeNbsp opts andalso i + 1 < n andalso
                    String.sub (s, i) = #"\194" andalso String.sub (s, i + 1) = #"\160" then
              (CharBuf.pushString (buf, "&nbsp;"); loop (i + 2))
            else
              (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  fun formatAttrs (opts : write_options, attrs : (string * string) list) : string =
    String.concat
      (List.map
        (fn (k, v) =>
          if #minimizeBooleanAttrs opts andalso HtmlTables.isBooleanAttr k andalso
             (v = "" orelse toLowerStr v = toLowerStr k) then
            " " ^ k
          else
            " " ^ k ^ "=\"" ^ escapeAttr (opts, v) ^ "\"")
        attrs)

  fun writerToSink opts sink =
    {options = opts, sink = sink, tagStack = ref []}

  fun writerToTextStream opts strm =
    writerToSink opts (fn s => TextIO.output (strm, s))

  fun writerToBinStream opts strm =
    writerToSink opts (fn s => BinIO.output (strm, Byte.stringToBytes s))

  fun writeEvent (w : writer, ev : write_event) : unit =
    let
      val opts = #options w
      val emit = #sink w
      val stack = #tagStack w
    in
      case ev of
          WriteDoctype {name, publicId, systemId} =>
            let
              val n = case name of SOME s => s | NONE => "html"
              val pub = case publicId of SOME p => " PUBLIC \"" ^ p ^ "\"" | NONE => ""
              val sys = case systemId of SOME s => (if pub = "" then " SYSTEM \"" else " \"") ^ s ^ "\"" | NONE => ""
            in
              emit ("<!DOCTYPE " ^ n ^ pub ^ sys ^ ">")
            end
        | WriteStartTag {name, attributes} =>
            let
              val () = if #validateBalance opts then stack := name :: (!stack) else ()
            in
              emit ("<" ^ name ^ formatAttrs (opts, attributes) ^ ">")
            end
        | WriteVoidTag {name, attributes} =>
            emit ("<" ^ name ^ formatAttrs (opts, attributes) ^ ">")
        | WriteEndTag name =>
            let
              val () =
                if #validateBalance opts then
                  case !stack of
                      [] => raise HtmlPos.HtmlError {
                              category = HtmlPos.Serialization,
                              code = "unbalanced-tag",
                              message = "unexpected end tag: " ^ name,
                              span = {source = NONE, startPos = HtmlPos.start, endPos = HtmlPos.start}
                            }
                    | top :: rest =>
                        if toLowerStr top <> toLowerStr name then
                          raise HtmlPos.HtmlError {
                            category = HtmlPos.Serialization,
                            code = "unbalanced-tag",
                            message = "mismatched end tag: expected " ^ top ^ ", got " ^ name,
                            span = {source = NONE, startPos = HtmlPos.start, endPos = HtmlPos.start}
                          }
                        else
                          stack := rest
                else ()
            in
              emit ("</" ^ name ^ ">")
            end
        | WriteText s =>
            emit (escapeText (opts, s))
        | WriteRawText s =>
            emit s
        | WriteComment s =>
            emit ("<!--" ^ s ^ "-->")
        | WriteProcessingInstruction {target, data} =>
            emit ("<?" ^ target ^ " " ^ data ^ "?>")
    end

  fun finishWriter (w : writer) : unit =
    let
      val opts = #options w
      val stack = #tagStack w
    in
      if #validateBalance opts andalso not (List.null (!stack)) then
        raise HtmlPos.HtmlError {
          category = HtmlPos.Serialization,
          code = "unclosed-tags",
          message = "unclosed tags remaining in writer: " ^ String.concatWith ", " (!stack),
          span = {source = NONE, startPos = HtmlPos.start, endPos = HtmlPos.start}
        }
      else ()
    end
end
