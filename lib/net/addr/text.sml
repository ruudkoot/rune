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

  (* the value of a run of one or more decimal digits *)
  fun decimal s =
    if s = "" orelse not (CharVector.all isDigit s) then NONE
    else SOME (CharVector.foldl (fn (c, n) => IntInf.+ (IntInf.* (n, IntInf.fromInt 10),
                                                         IntInf.fromInt (Char.ord c - Char.ord #"0")))
                                (IntInf.fromInt 0) s)

  (* a port: decimal digits whose value is at most 65535 *)
  fun port s =
    case decimal s of
      SOME n => if IntInf.<= (n, IntInf.fromInt 65535) then SOME (IntInf.toInt n) else NONE
    | NONE => NONE

  fun isPort p = 0 <= p andalso p <= 65535

  (* an interface's number: decimal digits whose value is below 2^32 *)
  fun index s =
    case decimal s of
      SOME n => if IntInf.< (n, IntInf.* (NetAddrBits.w16, NetAddrBits.w16)) then SOME (NetAddrBits.infToWord n) else NONE
    | NONE => NONE

  (* the characters WHATWG's URL Standard forbids in a domain (its "forbidden
     domain code points" that are ASCII): the controls, space, delete and
     # % / : < > ? @ [ \ ] ^ | *)
  fun forbidden c =
    Char.ord c <= 32 orelse Char.ord c = 127 orelse CharVector.exists (fn d => d = c) "#%/:<>?@[\\]^|"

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
