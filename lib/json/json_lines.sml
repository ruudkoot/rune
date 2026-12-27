(* The reader of lines: a parser over a string, which is what has been read of
   the file, and around it what reads more of the file where a line is not
   whole. A line that was cut is parsed again from its start, and as much is
   read each time as there was, so that a long line is parsed twice at most
   for each doubling of what was read.

   Implements: JSON_LINES *)
structure JsonLines :> JSON_LINES =
struct
  datatype value =
      Null
    | Bool of bool
    | Number of string
    | String of string
    | Array of value list
    | Object of (string * value) list

  type lines =
    {more : unit -> string,
     text : string ref,      (* ends in `stop` *)
     start : int ref,        (* of the line *)
     line : int ref,
     ended : bool ref}       (* whether `more` has given all *)

  exception Error of {line : int, column : int, why : string}

  (* The character after the text. JSON has it nowhere, so every loop below
     that passes over what it knows stops there. *)
  val stop = "\000"

  val maxDepth = 512

  fun fromChunks more : lines =
    {more = more, text = ref stop, start = ref 0, line = ref 1, ended = ref false}

  fun fromString s : lines =
    {more = fn () => "", text = ref (s ^ stop), start = ref 0, line = ref 1, ended = ref true}

  fun text ({text, ...} : lines) = !text
  fun start ({start, ...} : lines) = !start
  fun line ({line, ...} : lines) = !line

  fun next ({start, line, ...} : lines, i) = (start := i; line := !line + 1)

  (* Where the text ends, which is where `stop` stands. *)
  fun limit s = size s - 1

  (* ---- Parsing ----

     Every function takes the text and where to begin, and gives where it
     ended. *)

  (* What is wrong, and where in the text. *)
  exception Fault of int * string

  fun blanks (s, i) =
    case String.sub (s, i) of
      #" " => blanks (s, i + 1)
    | #"\t" => blanks (s, i + 1)
    | #"\r" => blanks (s, i + 1)
    | _ => i

  fun digit c = #"0" <= c andalso c <= #"9"

  (* The end of the digits at `i`, of which there may be none. *)
  fun digits (s, i) = if digit (String.sub (s, i)) then digits (s, i + 1) else i

  fun someDigits (s, i) =
    if digit (String.sub (s, i)) then digits (s, i + 1) else raise Fault (i, "a digit is missing")

  fun number (s, i) =
    let
      val j = if String.sub (s, i) = #"-" then i + 1 else i
      val j = if String.sub (s, j) = #"0" then j + 1 else someDigits (s, j)
      val j = if String.sub (s, j) = #"." then someDigits (s, j + 1) else j
      fun exponent j =
        case String.sub (s, j) of
          #"+" => someDigits (s, j + 1)
        | #"-" => someDigits (s, j + 1)
        | _ => someDigits (s, j)
      val c = String.sub (s, j)
      val j = if c = #"e" orelse c = #"E" then exponent (j + 1) else j
    in
      (Number (String.substring (s, i, j - i)), j)
    end

  (* The word, which begins at `i`. *)
  fun word (s, i, w, v) =
    let
      fun go k =
        if k = size w then (v, i + k)
        else if String.sub (s, i + k) = String.sub (w, k) then go (k + 1)
        else raise Fault (i + k, "not a value of JSON")
    in
      go 0
    end

  fun hex (s, i) =
    let
      fun go (i, n, v) =
        if n = 0 then v
        else
          case Ascii.hexVal (String.sub (s, i)) of
            SOME d => go (i + 1, n - 1, v * 16 + d)
          | NONE => raise Fault (i, "a \\u without four hexadecimal digits")
    in
      go (i, 4, 0)
    end

  (* The characters that `\u` at `i` stands for, and where they end. *)
  fun escaped (s, i) =
    let val c = hex (s, i + 2)
    in
      if c < 0xD800 orelse c > 0xDFFF then (Utf8.encode c, i + 6)
      else if c > 0xDBFF orelse String.sub (s, i + 6) <> #"\\" orelse String.sub (s, i + 7) <> #"u"
      then raise Fault (i, "a surrogate alone")
      else
        let val d = hex (s, i + 8)
        in
          if d < 0xDC00 orelse d > 0xDFFF then raise Fault (i, "a surrogate alone")
          else (Utf8.encode (0x10000 + (c - 0xD800) * 0x400 + (d - 0xDC00)), i + 12)
        end
    end

  (* The string whose first character is at `i`. *)
  fun string (s, i) =
    let
      (* The first character from `j` on that does not stand for itself. *)
      fun plain j =
        let val c = String.sub (s, j)
        in
          if c = #"\"" orelse c = #"\\" then j
          else if c < #" " then
            raise Fault (j, if j = limit s then "a string without its end"
                            else "a control character in a string")
          else if c < #"\128" then plain (j + 1)
          else
            case Utf8.decode (s, j) of
              SOME (_, k) => plain (j + k)
            | NONE => raise Fault (j, "bytes that are not UTF-8")
        end

      fun go (i, pieces) =
        let
          val j = plain i
          val pieces = if j = i then pieces else String.substring (s, i, j - i) :: pieces
          fun one c = go (j + 2, c :: pieces)
        in
          if String.sub (s, j) = #"\"" then
            (case pieces of [p] => p | _ => String.concat (rev pieces), j + 1)
          else
            case String.sub (s, j + 1) of
              #"\"" => one "\""
            | #"\\" => one "\\"
            | #"/" => one "/"
            | #"b" => one "\b"
            | #"f" => one "\f"
            | #"n" => one "\n"
            | #"r" => one "\r"
            | #"t" => one "\t"
            | #"u" => let val (c, k) = escaped (s, j) in go (k, c :: pieces) end
            | _ => raise Fault (j, "an escape that JSON has not")
        end
    in
      go (i, [])
    end

  (* Whether no name is twice among the members. Most objects are written with
     their names in order, which one look at each shows. *)
  fun distinct members =
    let
      fun ascending ((a, _) :: (rest as (b, _) :: _)) = a < b andalso ascending rest
        | ascending _ = true
    in
      ascending members
      orelse ascending (ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) members)
    end

  (* What stands between brackets, of which the first is at `i`: things that
     `item` reads. *)
  fun list (s, i, depth, close, item) =
    let
      val depth = if depth = maxDepth then raise Fault (i, "values nested too deep") else depth + 1

      fun items (i, acc) =
        let
          val (v, i) = item (s, i, depth)
          val i = blanks (s, i)
          val c = String.sub (s, i)
        in
          if c = #"," then items (i + 1, v :: acc)
          else if c = close then (rev (v :: acc), i + 1)
          else raise Fault (i, "a comma or a closing bracket is missing")
        end

      val first = blanks (s, i + 1)
    in
      if String.sub (s, first) = close then ([], first + 1) else items (first, [])
    end

  fun value (s, i, depth) =
    let val i = blanks (s, i)
    in
      case String.sub (s, i) of
        #"{" =>
          let val (members, j) = list (s, i, depth, #"}", member)
          in
            if distinct members then (Object members, j)
            else raise Fault (i, "an object with a name twice")
          end
      | #"[" => let val (vs, j) = list (s, i, depth, #"]", value) in (Array vs, j) end
      | #"\"" => let val (x, j) = string (s, i + 1) in (String x, j) end
      | #"t" => word (s, i, "true", Bool true)
      | #"f" => word (s, i, "false", Bool false)
      | #"n" => word (s, i, "null", Null)
      | c => if c = #"-" orelse digit c then number (s, i) else raise Fault (i, "not a value of JSON")
    end

  and member (s, i, depth) =
    let
      val i = blanks (s, i)
      val () = if String.sub (s, i) = #"\"" then () else raise Fault (i, "a name is missing")
      val (name, i) = string (s, i + 1)
      val i = blanks (s, i)
      val () = if String.sub (s, i) = #":" then () else raise Fault (i, "a colon is missing")
      val (v, i) = value (s, i + 1, depth)
    in
      ((name, v), i)
    end

  (* ---- Reading ---- *)

  (* Reads on: as much as there is from the line's start, or to the end. *)
  fun grow ({more, text, start, ended, ...} : lines) =
    let
      val held = limit (!text) - !start

      fun read (n, pieces) =
        case more () of
          "" => (ended := true; pieces)
        | p => if n + size p >= held then p :: pieces else read (n + size p, p :: pieces)

      val pieces = read (0, [String.substring (!text, !start, held)])
    in
      text := String.concat (rev (stop :: pieces));
      start := 0
    end

  (* Whether the line at the start is there whole. *)
  fun whole ({text, start, ended, ...} : lines) =
    let
      val s = !text
      fun go i = i < limit s andalso (String.sub (s, i) = #"\n" orelse go (i + 1))
    in
      !ended orelse go (!start)
    end

  fun error (f as {start, ...} : lines, i, why) =
    raise Error {line = line f, column = i - !start + 1, why = why}

  fun more f =
    let
      val s = text f
      val i = blanks (s, start f)
    in
      if String.sub (s, i) = #"\n" then (next (f, i + 1); more f)
      else if i < limit s then true
      else if !(#ended f) then false
      else (grow f; more f)
    end

  (* The value on a line, and where the next line starts. *)
  fun parse f =
    let
      val s = text f
      val (v, i) = value (s, start f, 0)
      val i = blanks (s, i)
    in
      if String.sub (s, i) = #"\n" then (v, i + 1)
      else if i = limit s andalso !(#ended f) then (v, i)
      else raise Fault (i, "more after the value")
    end

  fun read f =
    let val (v, i) = parse f
    in next (f, i); v
    end
    handle Fault (i, why) => if whole f then error (f, i, why) else (grow f; read f)

  val value = read
end
