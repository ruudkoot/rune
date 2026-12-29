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
        let
          fun scan (i, acc) =
            if i >= n then NONE
            else
              let val ch = String.sub (t, i)
              in
                if ch = #"]" then
                  if i + 1 < n andalso String.sub (t, i + 1) = #"]" then
                    scan (i + 2, #"]" :: acc)
                  else if i = n - 1 then
                    SOME (String.implode (List.rev acc))
                  else
                    NONE
                else
                  scan (i + 1, ch :: acc)
              end
        in
          case scan (1, []) of
            SOME unescaped => unescaped
          | NONE => t
        end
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
    if y < 0 then "-" ^ padLeftZero (IntInf.toString (IntInf.abs (IntInf.fromInt y)), 4)
    else padLeftZero (Int.toString y, 4)

  local
    type dec_lex = {
      neg : bool,
      intPart : string,
      fracPart : string,
      expOpt : (bool * string) option
    }

    fun lexDecimal (allowTilde : bool, s : string) : dec_lex option =
      let
        val t = trimAscii s
        val n = String.size t
        fun scanDigits i =
          if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigits (i + 1)
          else i
      in
        if n = 0 then NONE
        else
          let
            val signOpt =
              case String.sub (t, 0) of
                #"+" => SOME (false, 1)
              | #"-" => SOME (true, 1)
              | #"~" => if allowTilde then SOME (true, 1) else NONE
              | _ => SOME (false, 0)
          in
            case signOpt of
              NONE => NONE
            | SOME (neg, i0) =>
                let
                  val i1 = scanDigits i0
                  val (fStart, fEnd) =
                    if i1 < n andalso String.sub (t, i1) = #"." then
                      (i1 + 1, scanDigits (i1 + 1))
                    else
                      (i1, i1)
                in
                  if (i1 - i0) + (fEnd - fStart) = 0 then NONE
                  else if fEnd = n then
                    SOME {
                      neg = neg,
                      intPart = String.substring (t, i0, i1 - i0),
                      fracPart = String.substring (t, fStart, fEnd - fStart),
                      expOpt = NONE
                    }
                  else
                    let val ch = String.sub (t, fEnd)
                    in
                      if ch <> #"e" andalso ch <> #"E" then NONE
                      else if fEnd + 1 >= n then NONE
                      else
                        let
                          val eSignOpt =
                            case String.sub (t, fEnd + 1) of
                              #"+" => SOME (false, fEnd + 2)
                            | #"-" => SOME (true, fEnd + 2)
                            | #"~" => if allowTilde then SOME (true, fEnd + 2) else NONE
                            | _ => SOME (false, fEnd + 1)
                        in
                          case eSignOpt of
                            NONE => NONE
                          | SOME (eNeg, eStart) =>
                              let val eEnd = scanDigits eStart
                              in
                                if eEnd = eStart orelse eEnd <> n then NONE
                                else
                                  SOME {
                                    neg = neg,
                                    intPart = String.substring (t, i0, i1 - i0),
                                    fracPart = String.substring (t, fStart, fEnd - fStart),
                                    expOpt = SOME (eNeg, String.substring (t, eStart, eEnd - eStart))
                                  }
                              end
                        end
                    end
                end
          end
      end

    fun stripLeadingZeros (s : string) : string =
      let
        val n = String.size s
        fun go i =
          if i >= n then ""
          else if String.sub (s, i) = #"0" then go (i + 1)
          else String.substring (s, i, n - i)
      in
        go 0
      end

    fun stripTrailingZeros (s : string) : string * int =
      let
        val n = String.size s
        fun go i =
          if i <= 0 then (0, n)
          else if String.sub (s, i - 1) = #"0" then go (i - 1)
          else (i, n - i)
        val (stop, dropped) = go n
      in
        (String.substring (s, 0, stop), dropped)
      end
  in
    fun parseStrictReal (allowTilde : bool) (s : string) : real option =
      case lexDecimal (allowTilde, s) of
        NONE => NONE
      | SOME {neg, intPart, fracPart, expOpt} =>
          let
            val sgn = if neg then "~" else ""
            val ip = if intPart = "" then "0" else intPart
            val fp = if fracPart = "" then "0" else fracPart
            val ep =
              case expOpt of
                NONE => ""
              | SOME (eNeg, eDigits) =>
                  "e" ^ (if eNeg then "~" else "") ^ eDigits
          in
            Real.fromString (sgn ^ ip ^ "." ^ fp ^ ep)
          end

    fun parseDecimalParts (allowTilde : bool) (s : string) : {neg : bool, digits : string, exp10 : int} option =
      case lexDecimal (allowTilde, s) of
        NONE => NONE
      | SOME {neg, intPart, fracPart, expOpt} =>
          let
            val noLead = stripLeadingZeros (intPart ^ fracPart)
          in
            if noLead = "" then
              SOME {neg = false, digits = "0", exp10 = 0}
            else
              let
                val (digits, dropped) = stripTrailingZeros noLead
                val expInfOpt =
                  case expOpt of
                    NONE => SOME (IntInf.fromInt 0)
                  | SOME (eNeg, eDigits) =>
                      let val eClean = stripLeadingZeros eDigits
                      in
                        if eClean = "" then SOME (IntInf.fromInt 0)
                        else if String.size eClean > 9 then NONE
                        else
                          case IntInf.fromString eClean of
                            NONE => NONE
                          | SOME ev => SOME (if eNeg then IntInf.~ ev else ev)
                      end
              in
                case expInfOpt of
                  NONE => NONE
                | SOME expInf =>
                    let
                      val netExpInf =
                        IntInf.+ (IntInf.- (expInf, IntInf.fromInt (String.size fracPart)),
                                  IntInf.fromInt dropped)
                    in
                      if IntInf.> (IntInf.abs netExpInf, IntInf.fromInt 10000) then NONE
                      else SOME {neg = neg, digits = digits, exp10 = IntInf.toInt netExpInf}
                    end
              end
          end
  end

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
