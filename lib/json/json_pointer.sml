(* RFC 6901 JSON Pointer implementation. *)

(* Implements: JSON_POINTER *)
structure JsonPointer :> JSON_POINTER =
struct
  datatype pointer = Ptr of string list

  val root = Ptr []

  fun fail (code, msg) =
    raise JsonPos.JsonError {
      category = JsonPos.Pointer,
      code = code,
      message = msg,
      span = JsonPos.emptySpan,
      context = NONE
    }

  fun fromTokens ts = Ptr ts
  fun tokens (Ptr ts) = ts

  fun child (Ptr ts, k) = Ptr (ts @ [k])

  fun index (Ptr ts, i) =
    if i < 0 then fail ("E_POINTER_INDEX", "JSON Pointer array index must be non-negative")
    else Ptr (ts @ [Int.toString i])

  fun append (Ptr ts) = Ptr (ts @ ["-"])

  fun concat (Ptr a, Ptr b) = Ptr (a @ b)

  fun isProperPrefix (Ptr a, Ptr b) =
    let
      fun go ([], _ :: _) = true
        | go (x :: xs, y :: ys) = x = y andalso go (xs, ys)
        | go _ = false
    in
      go (a, b)
    end

  fun unescapeToken (s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new n
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = #"~" then
              if i + 1 >= n then
                fail ("E_POINTER_ESCAPE", "trailing '~' in JSON Pointer token")
              else
                case String.sub (s, i + 1) of
                  #"0" => (CharBuf.pushChar (buf, #"~"); go (i + 2))
                | #"1" => (CharBuf.pushChar (buf, #"/"); go (i + 2))
                | _ => fail ("E_POINTER_ESCAPE", "invalid '~' escape in JSON Pointer token")
            else (CharBuf.pushChar (buf, c); go (i + 1))
          end
    in
      go 0
    end

  fun escapeToken (s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new n
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = #"~" then CharBuf.pushString (buf, "~0")
            else if c = #"/" then CharBuf.pushString (buf, "~1")
            else CharBuf.pushChar (buf, c);
            go (i + 1)
          end
    in
      go 0
    end

  fun parse (s : string) : pointer =
    if size s = 0 then root
    else if String.sub (s, 0) <> #"/" then
      fail ("E_POINTER_SYNTAX", "non-empty JSON Pointer must start with '/'")
    else
      let
        val n = size s
        fun split (startIdx, i, acc) =
          if i >= n then
            let val tok = unescapeToken (String.substring (s, startIdx, i - startIdx))
            in Ptr (List.rev (tok :: acc)) end
          else if String.sub (s, i) = #"/" then
            let val tok = unescapeToken (String.substring (s, startIdx, i - startIdx))
            in split (i + 1, i + 1, tok :: acc) end
          else split (startIdx, i + 1, acc)
      in
        split (1, 1, [])
      end

  fun toString (Ptr []) = ""
    | toString (Ptr ts) =
        let
          val buf = CharBuf.new 32
          val () = List.app (fn t => (CharBuf.pushChar (buf, #"/"); CharBuf.pushString (buf, escapeToken t))) ts
        in
          CharBuf.toString buf
        end

  fun hexUpper n = if n < 10 then Char.chr (48 + n) else Char.chr (55 + n)

  fun isUriSafeByte b =
    (b >= 0x41 andalso b <= 0x5A) orelse (b >= 0x61 andalso b <= 0x7A)
    orelse (b >= 0x30 andalso b <= 0x39)
    orelse b = 0x2D orelse b = 0x2E orelse b = 0x5F orelse b = 0x7E
    orelse b = 0x2F (* '/' *)
    orelse b = 0x21 orelse b = 0x24 orelse b = 0x26 orelse b = 0x27
    orelse b = 0x28 orelse b = 0x29 orelse b = 0x2A orelse b = 0x2B
    orelse b = 0x2C orelse b = 0x3B orelse b = 0x3D orelse b = 0x3A
    orelse b = 0x40

  fun parseUriFragment (s : string) : pointer =
    if size s = 0 orelse String.sub (s, 0) <> #"#" then
      fail ("E_POINTER_URI", "URI fragment JSON Pointer must start with '#'")
    else
      let
        val n = size s
        val buf = CharBuf.new n
        fun go i =
          if i >= n then CharBuf.toString buf
          else
            let val c = String.sub (s, i)
            in
              if c = #"%" then
                if i + 2 >= n then
                  fail ("E_POINTER_URI", "incomplete percent-encoding in URI fragment")
                else
                  case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
                    (SOME hi, SOME lo) =>
                      (CharBuf.pushChar (buf, Char.chr (hi * 16 + lo)); go (i + 3))
                  | _ => fail ("E_POINTER_URI", "invalid percent-encoding in URI fragment")
              else (CharBuf.pushChar (buf, c); go (i + 1))
            end
        val decoded = go 1
      in
        if Utf8.isValid decoded then parse decoded
        else fail ("E_POINTER_URI", "URI fragment does not decode to valid UTF-8")
      end

  fun toUriFragment (p : pointer) : string =
    let
      val raw = toString p
      val n = size raw
      val buf = CharBuf.new (n + 1)
      val () = CharBuf.pushChar (buf, #"#")
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (raw, i)
              val b = Char.ord c
          in
            if isUriSafeByte b then CharBuf.pushChar (buf, c)
            else
              (CharBuf.pushChar (buf, #"%");
               CharBuf.pushChar (buf, hexUpper (b div 16));
               CharBuf.pushChar (buf, hexUpper (b mod 16)));
            go (i + 1)
          end
    in
      go 0
    end

  (* Strict RFC 6901 section 4 array index: "0" or "[1-9][0-9]*" *)
  fun parseArrayIndex (s : string) : int option =
    let val n = size s
    in
      if n = 0 then NONE
      else if s = "0" then SOME 0
      else if String.sub (s, 0) = #"0" then NONE
      else if not (CharVector.all Ascii.isDigit s) then NONE
      else (Int.fromString s handle Overflow => NONE)
    end

  fun get (Ptr ts, rootVal : Json.value) : Json.value option =
    let
      fun walk ([], v) = SOME v
        | walk (tok :: rest, Json.Object ms) =
            (case Json.member (tok, Json.Object ms) of
               SOME v' => walk (rest, v')
             | NONE => NONE)
        | walk (tok :: rest, Json.Array xs) =
            (case parseArrayIndex tok of
               SOME i =>
                 (case Json.getIndex (i, Json.Array xs) of
                    SOME v' => walk (rest, v')
                  | NONE => NONE)
             | NONE => NONE)
        | walk _ = NONE
    in
      walk (ts, rootVal)
    end

  fun exists (p, v) = Option.isSome (get (p, v))

  fun set (Ptr ts, newVal : Json.value, rootVal : Json.value) : Json.value =
    let
      fun go ([], _) = newVal
        | go ([tok], Json.Object ms) =
            let
              fun upd ([], found, acc) =
                    if found then List.rev acc else List.rev ((tok, newVal) :: acc)
                | upd ((k, v) :: rest, found, acc) =
                    if k = tok andalso not found then upd (rest, true, (k, newVal) :: acc)
                    else upd (rest, found, (k, v) :: acc)
            in
              Json.Object (upd (ms, false, []))
            end
        | go ([tok], Json.Array xs) =
            if tok = "-" then Json.Array (xs @ [newVal])
            else
              (case parseArrayIndex tok of
                 NONE => fail ("E_POINTER_INDEX", "invalid array index '" ^ tok ^ "'")
               | SOME idx =>
                   let val len = List.length xs
                   in
                     if idx < 0 orelse idx > len then
                       fail ("E_POINTER_BOUNDS", "array index " ^ Int.toString idx ^ " out of bounds")
                     else if idx = len then Json.Array (xs @ [newVal])
                     else
                       let
                         fun rep (_, [], acc) = List.rev acc
                           | rep (0, _ :: r, acc) = List.revAppend (acc, newVal :: r)
                           | rep (i, x :: r, acc) = rep (i - 1, r, x :: acc)
                       in Json.Array (rep (idx, xs, [])) end
                   end)
        | go (tok :: rest, Json.Object ms) =
            let
              fun step ([], _) = fail ("E_POINTER_MISSING", "missing object key '" ^ tok ^ "'")
                | step ((k, v) :: tail, acc) =
                    if k = tok then Json.Object (List.revAppend (acc, (k, go (rest, v)) :: tail))
                    else step (tail, (k, v) :: acc)
            in
              step (ms, [])
            end
        | go (tok :: rest, Json.Array xs) =
            (case parseArrayIndex tok of
               NONE => fail ("E_POINTER_INDEX", "invalid array index '" ^ tok ^ "'")
             | SOME idx =>
                 let
                   fun step (_, [], _) = fail ("E_POINTER_BOUNDS", "array index out of bounds")
                     | step (0, x :: tail, acc) = Json.Array (List.revAppend (acc, go (rest, x) :: tail))
                     | step (i, x :: tail, acc) = step (i - 1, tail, x :: acc)
                 in step (idx, xs, []) end)
        | go _ = fail ("E_POINTER_TYPE", "cannot traverse scalar JSON value")
    in
      go (ts, rootVal)
    end

  fun remove (Ptr ts, rootVal : Json.value) : Json.value =
    let
      fun go ([], _) = fail ("E_POINTER_ROOT", "cannot remove root JSON value")
        | go ([tok], Json.Object ms) =
            let
              fun del ([], found, acc) =
                    if found then Json.Object (List.rev acc)
                    else fail ("E_POINTER_MISSING", "missing object key '" ^ tok ^ "'")
                | del ((k, v) :: rest, found, acc) =
                    if k = tok andalso not found then del (rest, true, acc)
                    else del (rest, found, (k, v) :: acc)
            in del (ms, false, []) end
        | go ([tok], Json.Array xs) =
            (case parseArrayIndex tok of
               NONE => fail ("E_POINTER_INDEX", "invalid array index '" ^ tok ^ "'")
             | SOME idx =>
                 let
                   fun del (_, [], _) = fail ("E_POINTER_BOUNDS", "array index out of bounds")
                     | del (0, _ :: tail, acc) = Json.Array (List.revAppend (acc, tail))
                     | del (i, x :: tail, acc) = del (i - 1, tail, x :: acc)
                 in del (idx, xs, []) end)
        | go (tok :: rest, Json.Object ms) =
            let
              fun step ([], _) = fail ("E_POINTER_MISSING", "missing object key '" ^ tok ^ "'")
                | step ((k, v) :: tail, acc) =
                    if k = tok then Json.Object (List.revAppend (acc, (k, go (rest, v)) :: tail))
                    else step (tail, (k, v) :: acc)
            in step (ms, []) end
        | go (tok :: rest, Json.Array xs) =
            (case parseArrayIndex tok of
               NONE => fail ("E_POINTER_INDEX", "invalid array index '" ^ tok ^ "'")
             | SOME idx =>
                 let
                   fun step (_, [], _) = fail ("E_POINTER_BOUNDS", "array index out of bounds")
                     | step (0, x :: tail, acc) = Json.Array (List.revAppend (acc, go (rest, x) :: tail))
                     | step (i, x :: tail, acc) = step (i - 1, tail, x :: acc)
                 in step (idx, xs, []) end)
        | go _ = fail ("E_POINTER_TYPE", "cannot traverse scalar JSON value")
    in
      go (ts, rootVal)
    end
end
