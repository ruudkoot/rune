(* Internal shared ASCII, bracket, and numeric/boolean parsing helpers for `lib/cube`.
   Uses only Basis and `Ascii` so demand-loaded core isolation is preserved. *)
structure CubeUtil =
struct
  fun lowerAscii (s : string) : string = Ascii.toLower s
  fun upperAscii (s : string) : string = Ascii.toUpper s
  fun trimAscii (s : string) : string = Ascii.trim s

  fun tildeToMinus (s : string) : string =
    let
      val n = String.size s
      fun hasTilde i =
        if i >= n then false
        else if String.sub (s, i) = #"~" then true
        else hasTilde (i + 1)
    in
      if not (hasTilde 0) then s
      else String.translate (fn #"~" => "-" | c => String.str c) s
    end

  fun intStr (n : int) : string = tildeToMinus (Int.toString n)
  fun int64Str (n : Int64.int) : string = tildeToMinus (Int64.toString n)

  fun stripBrackets (s : string) : string =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n >= 2 andalso String.sub (t, 0) = #"[" andalso String.sub (t, n - 1) = #"]" then
        String.substring (t, 1, n - 2)
      else t
    end

  fun eqCi (a : string, b : string) : bool =
    lowerAscii (trimAscii a) = lowerAscii (trimAscii b)

  fun repeatChar (c : char, n : int) : string =
    if n <= 0 then ""
    else CharVector.tabulate (n, fn _ => c)

  fun padLeftZero (s : string, width : int) : string =
    let val len = String.size s
    in if len >= width then s else repeatChar (#"0", width - len) ^ s end

  fun padYear4 (y : int) : string =
    if y < 0 then "-" ^ padLeftZero (Int.toString (~y), 4)
    else padLeftZero (Int.toString y, 4)

  fun parseSignedDigits (s : string) : string option =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, startIdx) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"~" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if startIdx >= n then NONE
          else
            let
              fun allDigits i =
                if i >= n then true
                else Char.isDigit (String.sub (t, i)) andalso allDigits (i + 1)
            in
              if not (allDigits startIdx) then NONE
              else
                let val magStr = String.substring (t, startIdx, n - startIdx)
                in SOME (if neg then "~" ^ magStr else magStr)
                end
            end
        end
    end

  fun parseSignedInt (s : string) : int option =
    case parseSignedDigits s of
      NONE => NONE
    | SOME smlStr => (Int.fromString smlStr handle General.Overflow => NONE)

  fun parseSignedInt64 (s : string) : Int64.int option =
    case parseSignedDigits s of
      NONE => NONE
    | SOME smlStr => (Int64.fromString smlStr handle General.Overflow => NONE)

  fun parseBoolStr (s : string) : bool option =
    case lowerAscii (trimAscii s) of
      "true" => SOME true
    | "1" => SOME true
    | "yes" => SOME true
    | "false" => SOME false
    | "0" => SOME false
    | "no" => SOME false
    | _ => NONE

  fun parseXmlBoolStr (s : string) : bool option =
    case lowerAscii (trimAscii s) of
      "true" => SOME true
    | "1" => SOME true
    | "false" => SOME false
    | "0" => SOME false
    | _ => NONE
end
