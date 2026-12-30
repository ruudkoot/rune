(* NetAddrText: the pieces of text the addresses share -- decimal numbers,
   ports, zones and the characters a name may hold. The library's own: it
   exports none of it. *)
structure NetAddrText =
struct
  fun isDigit c = #"0" <= c andalso c <= #"9"

  fun hexValue c =
    if isDigit c then SOME (Char.ord c - Char.ord #"0")
    else if #"a" <= c andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
    else if #"A" <= c andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
    else NONE

  (* the value of a run of one or more decimal digits, at most `limit`
     (caller ensures `limit <= 65535` so `limit * 10 + 9` never overflows
     31-bit `int`); stops as soon as the value exceeds `limit` *)
  fun decimalUpTo limit s =
    let
      val n = String.size s
      fun go (i, acc) =
        if i = n then SOME acc
        else
          let val c = String.sub (s, i)
          in
            if isDigit c then
              let val next = acc * 10 + (Char.ord c - Char.ord #"0")
              in if next > limit then NONE else go (i + 1, next) end
            else NONE
          end
    in if n = 0 then NONE else go (0, 0) end

  (* a port: decimal digits whose value is at most 65535 *)
  val port = decimalUpTo 65535

  fun isPort p = 0 <= p andalso p <= 65535

  (* an interface's number: decimal digits whose value is below 2^32 *)
  fun index s =
    let
      val n = String.size s
      val maxQ : Word32.word = 0w429496729
      val maxR : Word32.word = 0w5
      fun go (i, acc : Word32.word) =
        if i = n then SOME acc
        else
          let val c = String.sub (s, i)
          in
            if isDigit c then
              let val d = Word32.fromInt (Char.ord c - Char.ord #"0")
              in
                if Word32.> (acc, maxQ) orelse (acc = maxQ andalso Word32.> (d, maxR)) then NONE
                else go (i + 1, Word32.+ (Word32.* (acc, 0w10), d))
              end
            else NONE
          end
    in if n = 0 then NONE else go (0, 0w0) end

  (* the characters WHATWG's URL Standard forbids in a domain (its "forbidden
     domain code points" that are ASCII): the controls, space, delete and
     # % / : < > ? @ [ \ ] ^ | *)
  fun forbidden c =
    Char.ord c <= 32 orelse Char.ord c = 127
    orelse (case c of
              #"#" => true | #"%" => true | #"/" => true | #":" => true
            | #"<" => true | #">" => true | #"?" => true | #"@" => true
            | #"[" => true | #"\\" => true | #"]" => true | #"^" => true
            | #"|" => true | _ => false)

  (* a zone: one or more characters a name may hold *)
  fun isZone s = s <> "" andalso not (CharVector.exists forbidden s)

  (* the text before and after the first `c`, if there is one *)
  fun splitFirst (s, c) =
    case CharVector.findi (fn (_, d) => d = c) s of
      SOME (i, _) => SOME (String.substring (s, 0, i), String.extract (s, i + 1, NONE))
    | NONE => NONE

  (* the text before and after the last `c`, if there is one *)
  fun splitLast (s, c) =
    let
      fun go i =
        if i < 0 then NONE
        else if String.sub (s, i) = c then SOME (String.substring (s, 0, i), String.extract (s, i + 1, NONE))
        else go (i - 1)
    in go (String.size s - 1) end

  fun count (s, c) = CharVector.foldl (fn (d, n) => if d = c then n + 1 else n) 0 s
end
