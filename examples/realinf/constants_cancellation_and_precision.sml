(* Standalone Rune-only example: 1,000+ digit mathematical constants with
   timing/scaling, catastrophic IEEE-754 binary64 cancellation vs certified
   RealBall and exact RealInf (Rump's polynomial, Ramanujan's constant,
   Wilkinson's polynomial), non-hanging formatting of unseparated zeros
   (sin(pi), exp(i*pi) + 1), and dynamic RealInf.replDigits formatting.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure ConstantsCancellationAndPrecisionExample =
struct
  structure BF = BigFloat
  structure RB = RealBall
  structure RC = RealConst
  structure RI = RealInf
  structure CI = ComplexInf
  structure R = Rational

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("constants_cancellation_and_precision failed: " ^ msg)

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun fmtReal6 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.GEN (SOME 8)) (~x)
    else Real.fmt (StringCvt.GEN (SOME 8)) x

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun containsSubstr (needle : string, hay : string) : bool =
    let
      val nLen = String.size needle
      val hLen = String.size hay
      fun loop i =
        if i + nLen > hLen then false
        else if String.substring (hay, i, nLen) = needle then true
        else loop (i + 1)
    in
      if nLen = 0 then true else loop 0
    end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  (* Expand monic polynomial prod_{k=1..n} (x - k) into ascending coefficients *)
  fun wilkinsonCoeffs (n : int) : R.t list =
    let
      fun mulLinear (coeffs : R.t list, k : int) : R.t list =
        let
          val c = R.fromInt (~k)
          val shifted = R.zero :: coeffs
          val scaled = List.map (fn a => R.* (c, a)) coeffs @ [R.zero]
        in
          ListPair.map R.+ (shifted, scaled)
        end
      fun loop (k, acc) =
        if k > n then acc
        else loop (k + 1, mulLinear (acc, k))
    in
      loop (1, [R.one])
    end

  fun evalHornerReal (coeffs : real list, x : real) : real =
    List.foldr (fn (c, acc) => c + x * acc) 0.0 coeffs

  fun evalHornerBall (prec : int, coeffs : RB.t list, x : RB.t) : RB.t =
    List.foldr (fn (c, acc) => RB.add prec (c, RB.mul prec (x, acc))) RB.zero coeffs

  fun evalHornerInf (coeffs : RI.t list, x : RI.t) : RI.t =
    List.foldr (fn (c, acc) => RI.+ (c, RI.* (x, acc))) RI.zero coeffs

  fun runExample (outOpt : string option) : unit =
    let
      val lines : string list ref = ref []
      fun emit s = (lines := s :: !lines; print s)

      (* ================================================================== *)
      (* 1. 1,000+ Digit Mathematical Constants with Timing & Scaling       *)
      (* ================================================================== *)
      val () = emit "=== 1. High-Precision Mathematical Constants (up to 1,053 digits) ===\n"
      val precs = [256, 1024, 2048, 3500]
      val constSpecs : (string * (int -> RB.t)) list = [
        ("pi", RC.pi),
        ("e", RC.e),
        ("ln(2)", RC.ln2),
        ("gamma", RC.eulerGamma),
        ("Catalan G", RC.catalan),
        ("Apery zeta(3)", RC.apery)
      ]

      fun benchPrec p =
        let
          val () = RC.clearCache ()
          val (balls, ms) = timeMs (fn () =>
            List.map (fn (nm, f) => (nm, f p)) constSpecs)
          val minAcc =
            List.foldl (fn ((_, b), m) => Int.min (m, RB.relAccuracyBits b)) p balls
          val () = need (List.all (fn (_, b) => RB.isFinite b) balls,
                         "non-finite constant at prec " ^ Int.toString p)
          val () = need (minAcc >= p - 32,
                         "insufficient accuracy at prec " ^ Int.toString p)
        in
          emit ("  prec=" ^ Int.toString p ^ "b (~"
                ^ Int.toString (Real.floor (Real.fromInt p * 0.30103)) ^ " dec): "
                ^ fmt2 ms ^ " ms, minAcc=" ^ Int.toString minAcc ^ "b\n");
          balls
        end

      val _ = List.map benchPrec [256, 1024, 2048]
      val balls1000 = benchPrec (List.last precs)
      val _ =
        List.app (fn (nm, b) =>
          let
            val s = RB.toString {digits = 1050, mode = RB.FmtMidpoint} b
            val preview =
              if String.size s > 56 then
                String.substring (s, 0, 32) ^ "..." ^ String.extract (s, String.size s - 16, NONE)
              else s
          in
            need (String.size s >= 1000, nm ^ " formatted string shorter than 1000 digits");
            emit ("  " ^ nm ^ " (" ^ Int.toString (String.size s) ^ " chars): " ^ preview ^ "\n")
          end) balls1000

      (* ================================================================== *)
      (* 2. Catastrophic IEEE-754 Cancellation vs RealBall & RealInf        *)
      (* ================================================================== *)
      val () = emit "\n=== 2. Catastrophic Cancellation: IEEE-754 vs RealBall vs RealInf ===\n"

      (* 2a. Rump's polynomial at a = 77617, b = 33096 *)
      val aR = 77617.0
      val bR = 33096.0
      val bR2 = bR * bR
      val bR4 = bR2 * bR2
      val bR6 = bR4 * bR2
      val bR8 = bR4 * bR4
      val rumpIeee =
        333.75 * bR6
        + aR * aR * (11.0 * aR * aR * bR2 - bR6 - 121.0 * bR4 - 2.0)
        + 5.5 * bR8
        + aR / (2.0 * bR)

      fun rumpBall p =
        let
          val a = RB.fromInt 77617
          val b = RB.fromInt 33096
          val c333 = RB.fromRational p (q (1335, 4))
          val c55 = RB.fromRational p (q (11, 2))
          val a2 = RB.sqr p a
          val b2 = RB.sqr p b
          val b4 = RB.sqr p b2
          val b6 = RB.mul p (b4, b2)
          val b8 = RB.sqr p b4
          val inner =
            RB.sub p (RB.sub p (RB.sub p (RB.mul p (RB.fromInt 11, RB.mul p (a2, b2)), b6),
                                RB.mul p (RB.fromInt 121, b4)),
                      RB.fromInt 2)
        in
          RB.add p (RB.add p (RB.mul p (c333, b6), RB.mul p (a2, inner)),
                    RB.add p (RB.mul p (c55, b8), RB.divide p (a, RB.mul p (RB.fromInt 2, b))))
        end

      val rumpBall53 = rumpBall 53
      val rumpBall256 = rumpBall 256

      val aI = RI.fromInt 77617
      val bI = RI.fromInt 33096
      val aI2 = RI.sqr aI
      val bI2 = RI.sqr bI
      val bI4 = RI.sqr bI2
      val bI6 = RI.* (bI4, bI2)
      val bI8 = RI.sqr bI4
      val rumpInf =
        RI.+ (RI.+ (RI.* (RI.fromRational (q (1335, 4)), bI6),
                    RI.* (aI2, RI.- (RI.- (RI.- (RI.* (RI.fromInt 11, RI.* (aI2, bI2)), bI6),
                                           RI.* (RI.fromInt 121, bI4)),
                                     RI.fromInt 2))),
              RI.+ (RI.* (RI.fromRational (q (11, 2)), bI8),
                    RI./ (aI, RI.* (RI.fromInt 2, bI))))
      val rumpRat = Option.valOf (RI.toRationalExact rumpInf)

      val () = need (Real.abs (rumpIeee - (~0.8273960599468214)) > 1.0,
                     "expected IEEE-754 Rump catastrophic cancellation")
      val () = need (RB.containsZero rumpBall53, "expected 53-bit RealBall to detect Rump cancellation")
      val () = need (RB.isNegative rumpBall256, "expected 256-bit RealBall to certify Rump negative")
      val () = need (RI.isExactRational rumpInf andalso R.compare (rumpRat, q (~54767, 66192)) = EQUAL,
                     "exact RealInf Rump value mismatch")

      val () = emit ("  Rump IEEE-754:      " ^ fmtReal6 rumpIeee ^ " (CATASTROPHIC ERROR)\n")
      val () = emit ("  Rump RealBall(53b): " ^ RB.toBallString (6, rumpBall53) ^ " (cancellation detected)\n")
      val () = emit ("  Rump RealBall(256b):" ^ RB.toBallString (16, rumpBall256) ^ "\n")
      val () = emit ("  Rump RealInf exact: " ^ R.toString rumpRat
                     ^ " = " ^ RI.toDecimalFixed {digits = 20, maxBits = 256} rumpInf ^ "\n")

      (* 2b. Ramanujan's constant: exp(pi * sqrt(163)) - 262537412640768744 *)
      val ramInt = Option.valOf (IntInf.fromString "262537412640768744")
      val ramIeee = Math.exp (Math.pi * Math.sqrt 163.0) - Real.fromLargeInt ramInt
      val ramBall64 =
        RB.sub 64 (RealElem.exp 64 (RB.mul 64 (RC.pi 64, RB.sqrt 64 (RB.fromInt 163))),
                   RB.fromIntInf ramInt)
      val ramInf = RI.- (RI.exp (RI.* (RI.pi, RI.sqrt (RI.fromInt 163))), RI.fromIntInf ramInt)
      val ramSign = RI.decideSign {maxBits = 512} ramInf
      val () = need (RB.containsZero ramBall64, "expected 64-bit Ramanujan ball to straddle zero")
      val () = need (ramSign = SOME ~1, "expected RealInf Ramanujan residual strictly negative")

      val () = emit ("  Ramanujan IEEE-754:      " ^ fmtReal6 ramIeee ^ "\n")
      val () = emit ("  Ramanujan RealBall(64b): " ^ RB.toBallString (6, ramBall64) ^ "\n")
      val () = emit ("  Ramanujan RealInf:       " ^ RI.toDecimalSci {sigDigits = 16, maxBits = 512} ramInf
                     ^ " (sign=-1)\n")

      (* 2c. Wilkinson's polynomial W_20(x) at x = 20 *)
      val w20Rat = wilkinsonCoeffs 20
      val w20Ieee = evalHornerReal (List.map R.toReal w20Rat, 20.0)
      val w20Ball53 = evalHornerBall (53, List.map (RB.fromRational 53) w20Rat, RB.fromInt 20)
      val w20Inf = evalHornerInf (List.map RI.fromRational w20Rat, RI.fromInt 20)
      val w20Exact = Option.valOf (RI.toRationalExact w20Inf)
      val () = need (Real.abs w20Ieee > 1.0e6, "expected IEEE-754 W_20(20) catastrophic cancellation")
      val () = need (RB.containsZero w20Ball53, "expected 53-bit W_20(20) ball to contain 0")
      val () = need (RI.isExactRational w20Inf andalso R.compare (w20Exact, R.zero) = EQUAL,
                     "expected exact W_20(20) = 0 on RealInf rational fast-path")

      val () = emit ("  Wilkinson W_20(20) IEEE-754:      " ^ fmtReal6 w20Ieee ^ " (CATASTROPHIC ERROR)\n")
      val () = emit ("  Wilkinson W_20(20) RealBall(53b): " ^ RB.toBallString (6, w20Ball53) ^ "\n")
      val () = emit ("  Wilkinson W_20(20) RealInf exact: " ^ R.toString w20Exact ^ "\n")

      (* ================================================================== *)
      (* 3. Unseparated Zeros & Dynamic RealInf.replDigits Display          *)
      (* ================================================================== *)
      val () = emit "\n=== 3. Non-Hanging Unseparated Zeros & REPL Display Formatting ===\n"
      val zSinPi = RI.sin RI.pi
      val zEuler = CI.+ (CI.exp (CI.scale (RI.pi, CI.i)), CI.one)
      val cmpSinPi = RI.decideCompare {maxBits = 256} (zSinPi, RI.zero)
      val zeroEuler = CI.decideZero {maxBits = 256} zEuler
      val () = need (cmpSinPi = NONE andalso zeroEuler = NONE,
                     "expected unseparated zeros to terminate cleanly with NONE")

      val savedDigits = !RI.replDigits
      val savedMaxBits = !RI.replMaxBits
      val savedStyle = !RI.replStyle
      val savedAscii = !RI.replAscii
      fun restore () = (
        RI.replDigits := savedDigits;
        RI.replMaxBits := savedMaxBits;
        RI.replStyle := savedStyle;
        RI.replAscii := savedAscii
      )
      val () = (
        RI.replMaxBits := 256;
        RI.replAscii := true;
        RI.replStyle := RI.StyleAuto;
        RI.replDigits := 10;
        let val sPi10 = RI.toReplString RI.pi
        in
          RI.replDigits := 40;
          let
            val sPi40 = RI.toReplString RI.pi
            val sSinPi = RI.toReplString zSinPi
            val sEuler = CI.toReplString zEuler
          in
            RI.replStyle := RI.StyleBall;
            RI.replDigits := 12;
            let val sPiBall = RI.toReplString RI.pi
            in
              restore ();
              need (String.size sPi40 > String.size sPi10, "replDigits=40 should exceed replDigits=10");
              need (containsSubstr ("+/-", sSinPi) orelse containsSubstr ("\194\177", sSinPi),
                    "expected ball fallback on sin(pi)");
              need (String.size sEuler > 0, "expected non-empty exp(i*pi)+1 formatting");
              emit ("  sin(pi) decideCompare(256b) = NONE; repl = " ^ sSinPi ^ "\n");
              emit ("  exp(i*pi)+1 decideZero(256b) = NONE; repl = " ^ sEuler ^ "\n");
              emit ("  pi (replDigits=10, Auto) = " ^ sPi10 ^ "\n");
              emit ("  pi (replDigits=40, Auto) = " ^ sPi40 ^ "\n");
              emit ("  pi (replDigits=12, Ball) = " ^ sPiBall ^ "\n")
            end
          end
        end
      ) handle ex => (restore (); raise ex)

      val reportText = String.concat (List.rev (!lines))
      val () =
        case outOpt of
          NONE => ()
        | SOME dir =>
            let val p = OS.Path.concat (dir, "constants_cancellation_and_precision.txt")
            in
              ensureDir dir;
              writeText (p, reportText);
              print ("  saved: " ^ p ^ " (" ^ Int.toString (String.size reportText) ^ "B)\n")
            end
    in
      ()
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: constants_cancellation_and_precision [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = ConstantsCancellationAndPrecisionExample.main ()
