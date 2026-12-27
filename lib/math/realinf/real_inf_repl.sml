(* REPL display precision controls, canonical `print_options`, and
   `Compiler.addPrettyPrinter` hooks for `BigFloat.t`, `RealBall.t`,
   `ComplexBall.t`, `RealInf.t`, and `ComplexInf.t` backed by `PrettyRepl`.

   Implements: REAL_INF_REPL *)
structure RealInfRepl :> REAL_INF_REPL =
struct
  val minDigits : int = 1
  val maxDigits : int = 100000
  val minMaxBits : int = 64
  val maxMaxBits : int = 1048576

  type print_options = {
    digits : int,
    maxBits : int,
    style : RealInf.repl_style,
    ascii : bool
  }

  val defaultOptions : print_options = {
    digits = 20,
    maxBits = 1024,
    style = RealInf.StyleAuto,
    ascii = false
  }

  val replOptions : print_options ref = ref defaultOptions

  fun clampInt (lo : int, hi : int, v : int) : int =
    if Int.< (v, lo) then lo else if Int.> (v, hi) then hi else v

  fun syncFromGlobals () : print_options =
    let
      val opts = {
        digits = clampInt (minDigits, maxDigits, !RealInf.replDigits),
        maxBits = clampInt (minMaxBits, maxMaxBits, !RealInf.replMaxBits),
        style = !RealInf.replStyle,
        ascii = !RealInf.replAscii
      }
    in
      replOptions := opts;
      opts
    end

  fun setPrintOptions (opts : print_options) : unit =
    let
      val d = clampInt (minDigits, maxDigits, #digits opts)
      val b = clampInt (minMaxBits, maxMaxBits, #maxBits opts)
      val st = #style opts
      val asc = #ascii opts
    in
      RealInf.replDigits := d;
      RealInf.replMaxBits := b;
      RealInf.replStyle := st;
      RealInf.replAscii := asc;
      replOptions := {digits = d, maxBits = b, style = st, ascii = asc}
    end

  fun getPrintOptions () : print_options = syncFromGlobals ()

  fun setDigits (d : int) : unit =
    (RealInf.replDigits := clampInt (minDigits, maxDigits, d);
     ignore (syncFromGlobals ()))

  fun getDigits () : int = !RealInf.replDigits

  fun setMaxBits (bits : int) : unit =
    (RealInf.replMaxBits := clampInt (minMaxBits, maxMaxBits, bits);
     ignore (syncFromGlobals ()))

  fun getMaxBits () : int = !RealInf.replMaxBits

  fun setStyle (style : RealInf.repl_style) : unit =
    (RealInf.replStyle := style;
     ignore (syncFromGlobals ()))

  fun getStyle () : RealInf.repl_style = !RealInf.replStyle

  fun setAscii (flag : bool) : unit =
    (RealInf.replAscii := flag;
     ignore (syncFromGlobals ()))

  fun getAscii () : bool = !RealInf.replAscii

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  datatype role =
      RoleNumber
    | RoleImaginary
    | RoleFaint

  fun roleName (r : role) : string =
    case r of
      RoleNumber => "syn.number"
    | RoleImaginary => "syn.imaginary"
    | RoleFaint => "faint"

  fun effWidth () : int =
    Int.max (40, !Compiler.lineLength)

  fun renderDoc (doc : role Pretty.doc) : Compiler.pretty =
    PrettyRepl.docToPrettyWith {width = effWidth (), roleName = roleName} doc

  fun normalizeLeafWidths (p : Compiler.pretty) : Compiler.pretty =
    case p of
      Compiler.PrettyString s => PrettyRepl.textNode s
    | Compiler.PrettyStringWithWidth (s, _) => PrettyRepl.textNode s
    | Compiler.PrettyBlock (ind, con, props, items) =>
        Compiler.PrettyBlock (ind, con, props, List.map normalizeLeafWidths items)
    | other => other

  fun tailDoc (ascii : bool, r : Mag.t) : role Pretty.doc =
    let
      val pm = if ascii then " +/- " else " \194\177 "
    in
      Pretty.annotate (RoleFaint, Pretty.text (pm ^ Mag.toString r))
    end

  fun realBallParts (digits : int, ascii : bool, x : RealBall.t) : role Pretty.doc * bool =
    if not (RealBall.isFinite x) andalso BigFloat.isNan (RealBall.mid x) then
      let
        val pm = if ascii then " +/- " else " \194\177 "
      in
        (Pretty.annotate (RoleFaint, Pretty.text ("[NaN" ^ pm ^ "inf]")), true)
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
        val midDoc : role Pretty.doc = Pretty.text mStr
      in
        if Mag.isZero effRad then (midDoc, false)
        else (Pretty.concat [midDoc, tailDoc (ascii, effRad)], true)
      end

  fun prettyBigFloat (depth : int) () (x : BigFloat.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = syncFromGlobals ()
      in
        normalizeLeafWidths (BigFloat.pretty (#digits opts, x))
      end

  fun prettyRealBall (depth : int) () (x : RealBall.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = syncFromGlobals ()
        val (doc, _) = realBallParts (#digits opts, #ascii opts, x)
      in
        renderDoc (Pretty.annotate (RoleNumber, doc))
      end

  fun prettyComplexBall (depth : int) () (z : ComplexBall.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = syncFromGlobals ()
        val digits = #digits opts
        val ascii = #ascii opts
        val r = ComplexBall.re z
        val imB = ComplexBall.im z
        val iTok : role Pretty.doc = Pretty.annotate (RoleImaginary, Pretty.text "i")
        fun parenWrap (b : RealBall.t) : role Pretty.doc =
          let
            val (doc, isBall) = realBallParts (digits, ascii, b)
          in
            if not isBall then doc
            else Pretty.concat [Pretty.text "(", doc, Pretty.text ")"]
          end
      in
        if RealBall.isZero imB then
          let val (doc, _) = realBallParts (digits, ascii, r)
          in renderDoc (Pretty.annotate (RoleNumber, doc)) end
        else if RealBall.isZero r then
          renderDoc (Pretty.annotate (RoleNumber, Pretty.concat [parenWrap imB, iTok]))
        else
          let
            val negParts =
              if RealBall.isExact imB andalso RealBall.isNegative imB then
                SOME (realBallParts (digits, ascii, RealBall.neg imB))
              else NONE
          in
            case negParts of
              SOME (negDoc, false) =>
                renderDoc
                  (Pretty.annotate (RoleNumber,
                     Pretty.concat [parenWrap r, Pretty.text " - ", negDoc, iTok]))
            | _ =>
                renderDoc
                  (Pretty.annotate (RoleNumber,
                     Pretty.concat [parenWrap r, Pretty.text " + ", parenWrap imB, iTok]))
          end
      end

  fun prettyRealInf (depth : int) () (x : RealInf.t) : Compiler.pretty =
    if depth <= 0 then dots
    else normalizeLeafWidths (RealInf.pretty x)

  fun prettyComplexInf (depth : int) () (z : ComplexInf.t) : Compiler.pretty =
    if depth <= 0 then dots
    else normalizeLeafWidths (ComplexInf.pretty z)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyBigFloat;
     Compiler.addPrettyPrinter prettyRealBall;
     Compiler.addPrettyPrinter prettyComplexBall;
     Compiler.addPrettyPrinter prettyRealInf;
     Compiler.addPrettyPrinter prettyComplexInf)

  val () = installPrinters ()
end
