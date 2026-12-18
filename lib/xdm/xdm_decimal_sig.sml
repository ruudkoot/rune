(* Exact base-10 arithmetic for XML Schema 1.1 `xs:decimal` and XPath 3.1.

   Values are represented exactly as `unscaled * 10^(-scale)` with
   arbitrary-precision `IntInf.int` significands and normalized `scale >= 0`
   (trailing fractional zeros stripped, zero normalized to scale 0). All
   addition, subtraction, multiplication, integer division, remainder,
   comparison and rounding operations are exact with no binary floating-point
   rounding drift.

   Area: XML and Web *)
signature XDM_DECIMAL =
sig
  (* An exact normalized base-10 decimal value (`unscaled * 10^(-scale)`). *)
  type decimal

  (* Raised when a decimal operation exceeds the supported scale bound. *)
  exception DecimalOverflow

  (* Raised on division, integer division or remainder by zero. *)
  exception DivideByZero

  (* The exact decimal value `0`.

     Example: `toString zero = "0"` *)
  val zero : decimal

  (* The exact decimal value `1`.

     Example: `toString one = "1"` *)
  val one : decimal

  (* `fromInt n` converts fixed-width integer `n` to an exact decimal.

     Example: `toString (fromInt ~42) = "-42"` *)
  val fromInt : int -> decimal

  (* `fromIntInf n` converts arbitrary-precision integer `n` to a decimal.

     Example: `toString (fromIntInf (IntInf.fromInt 12345)) = "12345"` *)
  val fromIntInf : IntInf.int -> decimal

  (* `fromString s` parses XSD lexical decimal `s`, returning `NONE` if invalid.

     Leading and trailing XML whitespace is trimmed. Scientific notation
     (`e`/`E`) and SML's `~` sign are rejected per XSD 1.1 `xs:decimal`.

     Example: `Option.map toString (fromString "  -00.500 ") = SOME "-0.5"` *)
  val fromString : string -> decimal option

  (* `toString d` formats `d` in XPath 3.1 canonical lexical form.

     No scientific notation is emitted, trailing fractional zeros are stripped,
     integer-valued decimals omit `.0`, and zero always formats as `"0"`.

     Example: `Option.map toString (fromString "12.00") = SOME "12"` *)
  val toString : decimal -> string

  (* `toIntInfTrunc d` truncates `d` toward zero to an `IntInf.int`.

     Example: `toIntInfTrunc (valOf (fromString "-2.9")) = IntInf.fromInt ~2` *)
  val toIntInfTrunc : decimal -> IntInf.int

  (* `toReal d` converts `d` to the nearest IEEE 754 binary64 `real`. *)
  val toReal : decimal -> real

  (* `toReal32 d` converts `d` directly to the nearest IEEE 754 binary32 float. *)
  val toReal32 : decimal -> Real32.real

  (* `fromReal r` converts finite binary64 `r` to a decimal, or `NONE` on NaN/Inf.

     Uses the shortest decimal representation that rounds back to `r`.

     Example: `Option.map toString (fromReal 0.1) = SOME "0.1" andalso not (isSome (fromReal Real.posInf))` *)
  val fromReal : real -> decimal option

  (* `add (a, b)` is the exact sum `a + b`.

     Example: `toString (add (valOf (fromString "0.1"), valOf (fromString "0.2"))) = "0.3"` *)
  val add : decimal * decimal -> decimal

  (* `sub (a, b)` is the exact difference `a - b`.

     Example: `toString (sub (valOf (fromString "1.0"), valOf (fromString "0.3"))) = "0.7"` *)
  val sub : decimal * decimal -> decimal

  (* `mul (a, b)` is the exact product `a * b`.

     Raises: `DecimalOverflow` if the resulting scale exceeds the scale limit.

     Example: `toString (mul (valOf (fromString "1.25"), valOf (fromString "0.4"))) = "0.5"` *)
  val mul : decimal * decimal -> decimal

  (* `divWithPrecision prec (a, b)` divides `a` by `b` to `prec` decimal places.

     Rounds ties to even (half-to-even) and strips trailing fractional zeros.

     Raises: `DivideByZero` when `b` is zero.

     Raises: `DecimalOverflow` when `prec` exceeds the scale limit.

     Example: `toString (divWithPrecision 6 (one, fromInt 3)) = "0.333333"` *)
  val divWithPrecision : int -> decimal * decimal -> decimal

  (* `idiv (a, b)` is the integer quotient of `a / b` truncated toward zero.

     Raises: `DivideByZero` when `b` is zero.

     Example: `idiv (valOf (fromString "-10.5"), fromInt 3) = IntInf.fromInt ~3` *)
  val idiv : decimal * decimal -> IntInf.int

  (* `rem (a, b)` is the exact remainder `a - (idiv (a, b)) * b`.

     Raises: `DivideByZero` when `b` is zero.

     Example: `toString (rem (valOf (fromString "4.5"), valOf (fromString "1.2"))) = "0.9"` *)
  val rem : decimal * decimal -> decimal

  (* `neg d` is `-d`.

     Example: `toString (neg (valOf (fromString "3.5"))) = "-3.5"` *)
  val neg : decimal -> decimal

  (* `abs d` is the absolute value `|d|`.

     Example: `toString (abs (valOf (fromString "-3.5"))) = "3.5"` *)
  val abs : decimal -> decimal

  (* `compare (a, b)` orders `a` and `b` by exact mathematical value.

     Example: `compare (valOf (fromString "1.50"), valOf (fromString "1.5")) = EQUAL` *)
  val compare : decimal * decimal -> order

  (* `round (d, prec)` rounds `d` to `prec` fractional digits using XPath rules.

     Ties at half are rounded toward positive infinity (XPath `fn:round`).
     Negative `prec` rounds to powers of ten to the left of the decimal point.

     Example: `toString (round (valOf (fromString "-2.5"), 0)) = "-2" andalso toString (round (valOf (fromString "2.5"), 0)) = "3"` *)
  val round : decimal * int -> decimal

  (* `roundHalfToEven (d, prec)` rounds `d` to `prec` digits with ties to even.

     Negative `prec` rounds to powers of ten to the left of the decimal point.

     Example: `toString (roundHalfToEven (valOf (fromString "2.5"), 0)) = "2" andalso toString (roundHalfToEven (valOf (fromString "3.5"), 0)) = "4"` *)
  val roundHalfToEven : decimal * int -> decimal

  (* `floor d` is the largest integer less than or equal to `d`.

     Example: `floor (valOf (fromString "-2.1")) = IntInf.fromInt ~3` *)
  val floor : decimal -> IntInf.int

  (* `ceiling d` is the smallest integer greater than or equal to `d`.

     Example: `ceiling (valOf (fromString "-2.1")) = IntInf.fromInt ~2` *)
  val ceiling : decimal -> IntInf.int
end
