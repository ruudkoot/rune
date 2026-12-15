(* REPL display precision controls and Compiler.addPrettyPrinter hooks for
   BigFloat.t, RealBall.t, ComplexBall.t, RealInf.t, and ComplexInf.t
   (docs/plans/lib/realinf.md, D5, Section 14, M13).

   Area: Mathematics *)

structure RealInfRepl :> REAL_INF_REPL =
struct
  val minDigits : int = 1
  val maxDigits : int = 100000
  val minMaxBits : int = 64
  val maxMaxBits : int = 1048576

  fun clampInt (lo : int, hi : int, v : int) : int =
    if Int.< (v, lo) then lo else if Int.> (v, hi) then hi else v

  fun setDigits (d : int) : unit =
    RealInf.replDigits := clampInt (minDigits, maxDigits, d)

  fun getDigits () : int = !RealInf.replDigits

  fun setMaxBits (bits : int) : unit =
    RealInf.replMaxBits := clampInt (minMaxBits, maxMaxBits, bits)

  fun getMaxBits () : int = !RealInf.replMaxBits

  fun setStyle (style : RealInf.repl_style) : unit =
    RealInf.replStyle := style

  fun getStyle () : RealInf.repl_style = !RealInf.replStyle

  fun setAscii (flag : bool) : unit =
    RealInf.replAscii := flag

  fun getAscii () : bool = !RealInf.replAscii

  fun stripRole (Compiler.PrettyBlock (ind, con, _, items)) : Compiler.pretty =
        Compiler.PrettyBlock (ind, con, [], items)
    | stripRole p = p

  fun tailDoc (ascii : bool, r : Mag.t) : Compiler.pretty =
    if ascii then
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "faint")],
         [Compiler.PrettyString (" +/- " ^ Mag.toString r)])
    else
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "faint")],
         [Compiler.PrettyString " ",
          Compiler.PrettyStringWithWidth ("\194\177", 1),
          Compiler.PrettyString (" " ^ Mag.toString r)])

  fun realBallParts (digits : int, ascii : bool, x : RealBall.t) : Compiler.pretty * bool =
    if not (RealBall.isFinite x) andalso BigFloat.isNan (RealBall.mid x) then
      let
        val doc =
          if ascii then
            Compiler.PrettyBlock
              (0, false, [Compiler.ContextProperty ("role", "faint")],
               [Compiler.PrettyString "[NaN +/- inf]"])
          else
            Compiler.PrettyBlock
              (0, false, [Compiler.ContextProperty ("role", "faint")],
               [Compiler.PrettyString "[NaN ",
                Compiler.PrettyStringWithWidth ("\194\177", 1),
                Compiler.PrettyString " inf]"])
      in
        (doc, true)
      end
    else
      let
        val m = RealBall.mid x
        val r = RealBall.rad x
        val mStr = BigFloat.toDecimalString (digits, BigFloat.ToNearestEven, m)
        val effRad =
          if BigFloat.isZero m orelse not (BigFloat.isFinite m) orelse Mag.isInf r then r
          else
            let
              val strBits = Int.quot (Int.* (String.size mStr, 34), 10)
              val wp = Int.min (BigFloat.maxPrecBits,
                         Int.max (64, Int.max (Int.+ (BigFloat.bitLength m, 64), Int.+ (strBits, 64))))
            in
              case (BigFloat.fromString (wp, BigFloat.ToNegInf, mStr),
                    BigFloat.fromString (wp, BigFloat.ToPosInf, mStr)) of
                (SOME lo, SOME hi) =>
                  if BigFloat.isFinite lo andalso BigFloat.isFinite hi then
                    let
                      val d1 = BigFloat.magUpper (BigFloat.sub (64, BigFloat.AwayFromZero, m, lo))
                      val d2 = BigFloat.magUpper (BigFloat.sub (64, BigFloat.AwayFromZero, hi, m))
                    in
                      Mag.add (r, Mag.max (d1, d2))
                    end
                  else Mag.posInf
              | _ => Mag.posInf
            end
        val midDoc =
          Compiler.PrettyBlock
            (0, false, [Compiler.ContextProperty ("role", "syn.number")],
             [Compiler.PrettyString mStr])
      in
        if Mag.isZero effRad then (midDoc, false)
        else
          (Compiler.PrettyBlock
             (0, false, [Compiler.ContextProperty ("role", "syn.number")],
              [midDoc, tailDoc (ascii, effRad)]),
           true)
      end

  fun prettyBigFloat (_ : int) () (x : BigFloat.t) : Compiler.pretty =
    let
      val digits = clampInt (minDigits, maxDigits, !RealInf.replDigits)
    in
      BigFloat.pretty (digits, x)
    end

  fun prettyRealBall (_ : int) () (x : RealBall.t) : Compiler.pretty =
    let
      val digits = clampInt (minDigits, maxDigits, !RealInf.replDigits)
      val ascii = !RealInf.replAscii
    in
      #1 (realBallParts (digits, ascii, x))
    end

  fun prettyComplexBall (_ : int) () (z : ComplexBall.t) : Compiler.pretty =
    let
      val digits = clampInt (minDigits, maxDigits, !RealInf.replDigits)
      val ascii = !RealInf.replAscii
      val r = ComplexBall.re z
      val imB = ComplexBall.im z
      val iTok =
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.imaginary")],
           [Compiler.PrettyString "i"])
      fun parenWrap (b : RealBall.t) : Compiler.pretty =
        let
          val (doc, isBall) = realBallParts (digits, ascii, b)
          val inner = stripRole doc
        in
          if not isBall then inner
          else
            Compiler.PrettyBlock
              (0, false, [],
               [Compiler.PrettyString "(", inner, Compiler.PrettyString ")"])
        end
    in
      if RealBall.isZero imB then
        #1 (realBallParts (digits, ascii, r))
      else if RealBall.isZero r then
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [parenWrap imB, iTok])
      else
        let
          val negParts =
            if RealBall.isExact imB andalso RealBall.isNegative imB then
              SOME (realBallParts (digits, ascii, RealBall.neg imB))
            else NONE
        in
          case negParts of
            SOME (negDoc, false) =>
              Compiler.PrettyBlock
                (0, false, [Compiler.ContextProperty ("role", "syn.number")],
                 [parenWrap r,
                  Compiler.PrettyString " - ",
                  stripRole negDoc,
                  iTok])
          | _ =>
              Compiler.PrettyBlock
                (0, false, [Compiler.ContextProperty ("role", "syn.number")],
                 [parenWrap r,
                  Compiler.PrettyString " + ",
                  parenWrap imB,
                  iTok])
        end
    end

  fun prettyRealInf (_ : int) () (x : RealInf.t) : Compiler.pretty =
    RealInf.pretty x

  fun prettyComplexInf (_ : int) () (z : ComplexInf.t) : Compiler.pretty =
    ComplexInf.pretty z

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyBigFloat;
     Compiler.addPrettyPrinter prettyRealBall;
     Compiler.addPrettyPrinter prettyComplexBall;
     Compiler.addPrettyPrinter prettyRealInf;
     Compiler.addPrettyPrinter prettyComplexInf)

  val () = installPrinters ()
end
