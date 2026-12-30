(* Exact normalized base-10 decimal arithmetic for XSD 1.1 and XPath 3.1
   (docs/plans/lib/xml-part2.md, M4). *)

(* Implements: XDM_DECIMAL *)
structure XdmDecimal :> XDM_DECIMAL =
struct
  type decimal = {unscaled : IntInf.int, scale : int}

  exception DecimalOverflow
  exception DivideByZero

  val maxScale = 100000

  val iZero = IntInf.fromInt 0
  val iOne = IntInf.fromInt 1
  val iTwo = IntInf.fromInt 2
  val iTen = IntInf.fromInt 10
  val iBillion = IntInf.fromInt 1000000000

  fun pow10 (n : int) : IntInf.int =
    if n < 0 then raise DecimalOverflow
    else if n > maxScale then raise DecimalOverflow
    else IntInf.pow (iTen, n)

  fun normalize (u : IntInf.int, s : int) : decimal =
    if IntInf.sign u = 0 then {unscaled = iZero, scale = 0}
    else if s < 0 then
      if s < ~maxScale then raise DecimalOverflow
      else {unscaled = IntInf.* (u, pow10 (~s)), scale = 0}
    else
      let
        fun stripChunk (v, sc) =
          if sc >= 9 then
            let val (q, r) = IntInf.quotRem (v, iBillion)
            in if IntInf.sign r = 0 then stripChunk (q, sc - 9) else (v, sc) end
          else (v, sc)
        fun stripOne (v, sc) =
          if sc > 0 then
            let val (q, r) = IntInf.quotRem (v, iTen)
            in if IntInf.sign r = 0 then stripOne (q, sc - 1) else (v, sc) end
          else (v, sc)
        val (u1, s1) = stripChunk (u, s)
        val (u2, s2) = stripOne (u1, s1)
      in
        if s2 > maxScale then raise DecimalOverflow
        else {unscaled = u2, scale = s2}
      end

  val zero : decimal = {unscaled = iZero, scale = 0}
  val one : decimal = {unscaled = iOne, scale = 0}

  fun fromInt (n : int) : decimal =
    {unscaled = IntInf.fromInt n, scale = 0}

  fun fromIntInf (n : IntInf.int) : decimal =
    {unscaled = n, scale = 0}

  fun isXmlSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  val isDigit = Ascii.isDigit

  fun fromString (s : string) : decimal option =
    let
      val n = size s
      fun skipLeft i =
        if i < n andalso isXmlSpace (String.sub (s, i)) then skipLeft (i + 1) else i
      fun skipRight i =
        if i > 0 andalso isXmlSpace (String.sub (s, i - 1)) then skipRight (i - 1) else i
      val lo = skipLeft 0
      val hi = skipRight n
    in
      if lo >= hi then NONE
      else
        let
          val (negSign, pos0) =
            case String.sub (s, lo) of
              #"-" => (true, lo + 1)
            | #"+" => (false, lo + 1)
            | _ => (false, lo)
          fun scanDigits i =
            if i < hi andalso isDigit (String.sub (s, i)) then scanDigits (i + 1) else i
          val pos1 = scanDigits pos0
          val (fracStart, pos2) =
            if pos1 < hi andalso String.sub (s, pos1) = #"." then
              (pos1 + 1, scanDigits (pos1 + 1))
            else (pos1, pos1)
          val intLen = pos1 - pos0
          val fracLen = pos2 - fracStart
        in
          if pos2 <> hi then NONE
          else if intLen = 0 andalso fracLen = 0 then NONE
          else
            let
              fun skipZerosLeft (i, stop) =
                if i < stop andalso String.sub (s, i) = #"0" then skipZerosLeft (i + 1, stop)
                else i
              fun skipZerosRight (loB, j) =
                if j > loB andalso String.sub (s, j - 1) = #"0" then skipZerosRight (loB, j - 1)
                else j
              val intNzStart = skipZerosLeft (pos0, pos1)
              val intNzLen = pos1 - intNzStart
              val fracNzEnd = skipZerosRight (fracStart, pos2)
              val scale = fracNzEnd - fracStart
            in
              if intNzLen = 0 andalso scale = 0 then SOME zero
              else if scale > maxScale then raise DecimalOverflow
              else
                let
                  val rawDigits =
                    if intNzLen > 0 then
                      String.substring (s, intNzStart, intNzLen) ^
                      String.substring (s, fracStart, scale)
                    else
                      let val fracNzStart = skipZerosLeft (fracStart, fracNzEnd)
                      in String.substring (s, fracNzStart, fracNzEnd - fracNzStart) end
                in
                  if size rawDigits > maxScale then raise DecimalOverflow
                  else
                    case IntInf.fromString rawDigits of
                      NONE => NONE
                    | SOME uMag =>
                        let val u = if negSign then IntInf.~ uMag else uMag
                        in SOME {unscaled = u, scale = scale} end
                end
            end
        end
    end

  fun intInfToAscii (n : IntInf.int) : string =
    if IntInf.sign n < 0 then "-" ^ IntInf.toString (IntInf.abs n)
    else IntInf.toString n

  fun toString ({unscaled, scale} : decimal) : string =
    if IntInf.sign unscaled = 0 then "0"
    else if scale = 0 then intInfToAscii unscaled
    else
      let
        val signStr = if IntInf.sign unscaled < 0 then "-" else ""
        val digits = IntInf.toString (IntInf.abs unscaled)
        val len = size digits
      in
        if len > scale then
          signStr ^ String.substring (digits, 0, len - scale) ^ "." ^
          String.extract (digits, len - scale, NONE)
        else
          signStr ^ "0." ^
          String.implode (List.tabulate (scale - len, fn _ => #"0")) ^
          digits
      end

  fun toIntInfTrunc ({unscaled, scale} : decimal) : IntInf.int =
    if scale = 0 then unscaled
    else IntInf.quot (unscaled, pow10 scale)

  fun toDecimalApprox ({unscaled, scale} : decimal) : IEEEReal.decimal_approx =
    if IntInf.sign unscaled = 0 then
      {class = IEEEReal.ZERO, sign = false, digits = [], exp = 0}
    else
      let
        val sign = IntInf.sign unscaled < 0
        val s = IntInf.toString (IntInf.abs unscaled)
        val len = size s
        fun charToDigit c = Char.ord c - Char.ord #"0"
        (* 800 significant digits + sticky digit exceeds worst-case IEEE 754 binary64 halfway length (768). *)
        val maxKeep = 800
        val digits =
          if len <= maxKeep then
            List.tabulate (len, fn i => charToDigit (String.sub (s, i)))
          else
            let
              fun anyNonZero i =
                if i >= len then false
                else if String.sub (s, i) <> #"0" then true
                else anyNonZero (i + 1)
              val headDigits = List.tabulate (maxKeep, fn i => charToDigit (String.sub (s, i)))
            in
              if anyNonZero maxKeep then headDigits @ [1] else headDigits
            end
      in
        {class = IEEEReal.NORMAL, sign = sign, digits = digits, exp = len - scale}
      end

  fun toReal (d as {unscaled, scale} : decimal) : real =
    if IntInf.sign unscaled = 0 then 0.0
    else if scale = 0 then Real.fromLargeInt unscaled
    else
      let
        val approx = toDecimalApprox d
        val exp = #exp approx
        val sign = #sign approx
      in
        if exp > 310 then if sign then Real.negInf else Real.posInf
        else if exp < ~326 then if sign then Real.~ 0.0 else 0.0
        else
          case Real.fromDecimal approx of
            SOME r => r
          | NONE => 0.0
      end

  fun toReal32 (d as {unscaled, scale} : decimal) : Real32.real =
    if IntInf.sign unscaled = 0 then Real32.fromInt 0
    else if scale = 0 then Real32.fromLargeInt unscaled
    else
      let
        val approx = toDecimalApprox d
        val exp = #exp approx
        val sign = #sign approx
      in
        if exp > 40 then if sign then Real32.negInf else Real32.posInf
        else if exp < ~48 then if sign then Real32.~ (Real32.fromInt 0) else Real32.fromInt 0
        else
          case Real32.fromDecimal approx of
            SOME r => r
          | NONE => Real32.fromInt 0
      end

  fun fromReal (r : real) : decimal option =
    if not (Real.isFinite r) then NONE
    else if Real.== (r, 0.0) then SOME zero
    else
      let
        val {sign, digits, exp, ...} = Real.toDecimal r
        val uMag =
          List.foldl
            (fn (d, acc) => IntInf.+ (IntInf.* (acc, iTen), IntInf.fromInt d))
            iZero digits
        val len = List.length digits
        val u = if sign then IntInf.~ uMag else uMag
      in
        if exp >= len then
          SOME (normalize (IntInf.* (u, pow10 (exp - len)), 0))
        else
          SOME (normalize (u, len - exp))
      end

  fun align ({unscaled = ua, scale = sa} : decimal, {unscaled = ub, scale = sb} : decimal)
      : IntInf.int * IntInf.int * int =
    if sa = sb then (ua, ub, sa)
    else if sa < sb then (IntInf.* (ua, pow10 (sb - sa)), ub, sb)
    else (ua, IntInf.* (ub, pow10 (sa - sb)), sa)

  fun add (a : decimal, b : decimal) : decimal =
    let val (ua, ub, s) = align (a, b)
    in normalize (IntInf.+ (ua, ub), s) end

  fun sub (a : decimal, b : decimal) : decimal =
    let val (ua, ub, s) = align (a, b)
    in normalize (IntInf.- (ua, ub), s) end

  fun mul ({unscaled = ua, scale = sa} : decimal, {unscaled = ub, scale = sb} : decimal) : decimal =
    if IntInf.sign ua = 0 orelse IntInf.sign ub = 0 then zero
    else normalize (IntInf.* (ua, ub), sa + sb)

  fun digitCount (u : IntInf.int) : int =
    if IntInf.sign u = 0 then 1
    else size (IntInf.toString (IntInf.abs u))

  fun divWithPrecision (prec : int) ({unscaled = ua, scale = sa} : decimal,
                                     {unscaled = ub, scale = sb} : decimal) : decimal =
    if IntInf.sign ub = 0 then raise DivideByZero
    else if prec > maxScale orelse prec < ~maxScale then raise DecimalOverflow
    else if IntInf.sign ua = 0 then zero
    else
      let
        val (ua', ub') =
          if IntInf.sign ub < 0 then (IntInf.~ ua, IntInf.~ ub) else (ua, ub)
        val kInf = IntInf.+ (IntInf.- (IntInf.fromInt sb, IntInf.fromInt sa), IntInf.fromInt prec)
        val maxSInf = IntInf.fromInt maxScale
      in
        if IntInf.< (kInf, IntInf.~ maxSInf) then
          let
            val magBound =
              IntInf.+ (IntInf.- (IntInf.fromInt (digitCount ua'), IntInf.fromInt (digitCount ub')), kInf)
          in
            if IntInf.< (magBound, IntInf.fromInt ~2) then zero
            else raise DecimalOverflow
          end
        else if IntInf.> (kInf, maxSInf) then raise DecimalOverflow
        else
          let
            val k = IntInf.toInt kInf
            val (num, den) =
              if k >= 0 then (IntInf.* (ua', pow10 k), ub')
              else (ua', IntInf.* (ub', pow10 (~k)))
            val (q, r) = IntInf.quotRem (num, den)
            val twoAbsR = IntInf.* (iTwo, IntInf.abs r)
            val qRounded =
              case IntInf.compare (twoAbsR, den) of
                LESS => q
              | GREATER =>
                  if IntInf.sign num >= 0 then IntInf.+ (q, iOne) else IntInf.- (q, iOne)
              | EQUAL =>
                  if IntInf.sign (IntInf.rem (q, iTwo)) = 0 then q
                  else if IntInf.sign num >= 0 then IntInf.+ (q, iOne) else IntInf.- (q, iOne)
          in
            if IntInf.sign qRounded = 0 then zero
            else if prec >= 0 then normalize (qRounded, prec)
            else normalize (IntInf.* (qRounded, pow10 (~prec)), 0)
          end
      end

  fun idiv (a : decimal, b : decimal) : IntInf.int =
    if IntInf.sign (#unscaled b) = 0 then raise DivideByZero
    else
      let val (ua, ub, _) = align (a, b)
      in IntInf.quot (ua, ub) end

  fun rem (a : decimal, b : decimal) : decimal =
    if IntInf.sign (#unscaled b) = 0 then raise DivideByZero
    else
      let val (ua, ub, s) = align (a, b)
      in normalize (IntInf.rem (ua, ub), s) end

  fun neg ({unscaled, scale} : decimal) : decimal =
    {unscaled = IntInf.~ unscaled, scale = scale}

  fun abs ({unscaled, scale} : decimal) : decimal =
    {unscaled = IntInf.abs unscaled, scale = scale}

  fun compare (a : decimal, b : decimal) : order =
    let
      val sa = IntInf.sign (#unscaled a)
      val sb = IntInf.sign (#unscaled b)
    in
      if sa < sb then LESS
      else if sa > sb then GREATER
      else if sa = 0 then EQUAL
      else
        let val (ua, ub, _) = align (a, b)
        in IntInf.compare (ua, ub) end
    end

  fun roundWith (modeEven : bool) (d as {unscaled, scale} : decimal, prec : int) : decimal =
    if IntInf.sign unscaled = 0 then zero
    else
      let val shiftInf = IntInf.- (IntInf.fromInt scale, IntInf.fromInt prec)
      in
        if IntInf.<= (shiftInf, iZero) then d
        else if IntInf.> (shiftInf, IntInf.fromInt (digitCount unscaled + 1)) then zero
        else
          let
            val shift = IntInf.toInt shiftInf
            val factor = pow10 shift
            val half = IntInf.quot (factor, iTwo)
            val (q, r) = IntInf.quotRem (unscaled, factor)
            val absR = IntInf.abs r
            val qRounded =
              if modeEven then
                case IntInf.compare (absR, half) of
                  LESS => q
                | GREATER =>
                    if IntInf.sign unscaled >= 0 then IntInf.+ (q, iOne)
                    else IntInf.- (q, iOne)
                | EQUAL =>
                    if IntInf.sign (IntInf.rem (q, iTwo)) = 0 then q
                    else if IntInf.sign unscaled >= 0 then IntInf.+ (q, iOne)
                    else IntInf.- (q, iOne)
              else
                if IntInf.sign unscaled >= 0 then
                  if IntInf.compare (absR, half) <> LESS then IntInf.+ (q, iOne) else q
                else
                  if IntInf.compare (absR, half) = GREATER then IntInf.- (q, iOne) else q
          in
            if IntInf.sign qRounded = 0 then zero
            else if prec >= 0 then normalize (qRounded, prec)
            else normalize (IntInf.* (qRounded, pow10 (~prec)), 0)
          end
      end

  fun round (d, prec) = roundWith false (d, prec)

  fun roundHalfToEven (d, prec) = roundWith true (d, prec)

  fun floor ({unscaled, scale} : decimal) : IntInf.int =
    if scale = 0 then unscaled
    else IntInf.div (unscaled, pow10 scale)

  fun ceiling (d : decimal) : IntInf.int =
    IntInf.~ (floor (neg d))
end
