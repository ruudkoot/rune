(* Cycle-aware ANSI Common Lisp base printer.

   Implements: CL_PRINT *)
structure ClPrint :> CL_PRINT =
struct
  structure R = ClReader
  structure Rt = ClReadtable
  structure P = ClPackage

  datatype print_case =
      CaseUpcase
    | CaseDowncase
    | CaseCapitalize

  type config = {
    escape : bool,
    readably : bool,
    printCase : print_case,
    printBase : int,
    radix : bool,
    circle : bool,
    level : int option,
    length : int option,
    array : bool,
    gensym : bool,
    pkgReg : P.registry option,
    currentPkg : P.package option,
    readtableCase : Rt.readtable_case,
    defaultFloatFormat : R.float_format
  }

  exception PrintNotReadable of string

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z10 = IntInf.fromInt 10

  fun defaultConfig (regOpt : P.registry option, pkgOpt : P.package option) : config =
    {
      escape = true,
      readably = false,
      printCase = CaseUpcase,
      printBase = 10,
      radix = false,
      circle = false,
      level = NONE,
      length = NONE,
      array = true,
      gensym = true,
      pkgReg = regOpt,
      currentPkg = pkgOpt,
      readtableCase = Rt.Upcase,
      defaultFloatFormat = R.SingleFloat
    }

  fun prin1Config (regOpt : P.registry option, pkgOpt : P.package option) : config =
    defaultConfig (regOpt, pkgOpt)

  fun princConfig (regOpt : P.registry option, pkgOpt : P.package option) : config =
    {
      escape = false,
      readably = false,
      printCase = CaseUpcase,
      printBase = 10,
      radix = false,
      circle = false,
      level = NONE,
      length = NONE,
      array = true,
      gensym = true,
      pkgReg = regOpt,
      currentPkg = pkgOpt,
      readtableCase = Rt.Upcase,
      defaultFloatFormat = R.SingleFloat
    }

  (* ---- Integer & ratio formatting ---- *)

  fun digitChar (d : int) : char =
    if d < 10 then Char.chr (48 + d)
    else Char.chr (55 + d)

  fun formatUnsignedIntInf (base : int, n : IntInf.int) : string =
    if IntInf.compare (n, z0) = EQUAL then "0"
    else
      let
        val b = IntInf.fromInt base
        fun loop (v, acc) =
          if IntInf.compare (v, z0) = EQUAL then String.implode acc
          else
            let val (q, r) = IntInf.divMod (v, b) in
              loop (q, digitChar (IntInf.toInt r) :: acc)
            end
      in
        loop (n, [])
      end

  fun formatSignedIntInf (base : int, n : IntInf.int) : string =
    if IntInf.< (n, z0) then "-" ^ formatUnsignedIntInf (base, IntInf.~ n)
    else formatUnsignedIntInf (base, n)

  fun radixPrefix (base : int) : string =
    case base of
      2 => "#b"
    | 8 => "#o"
    | 16 => "#x"
    | _ => "#" ^ Int.toString base ^ "r"

  (* ---- Shortest round-trip binary32 & binary64 float formatting ---- *)

  fun zeros (n : int) : string =
    if n <= 0 then ""
    else String.implode (List.tabulate (n, fn _ => #"0"))

  fun digitsToStr (ds : int list) : string =
    String.implode (List.map (fn d => Char.chr (48 + d)) ds)

  fun bytesEq (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun loop i =
        if i >= n then true
        else Word8Vector.sub (a, i) = Word8Vector.sub (b, i) andalso loop (i + 1)
    in
      n = Word8Vector.length b andalso loop 0
    end

  fun powIntInf (base : IntInf.int, exp : int) : IntInf.int =
    if exp <= 0 then z1
    else
      let
        fun loop (b, e, acc) =
          if e = 0 then acc
          else if e mod 2 = 1 then loop (IntInf.* (b, b), e div 2, IntInf.* (acc, b))
          else loop (IntInf.* (b, b), e div 2, acc)
      in
        loop (base, exp, z1)
      end

  fun digitsToReal (sign : bool, digits : int list, exp : int) : real =
    let
      val dlen = List.length digits
      val exp10 = exp - dlen
      val m =
        List.foldl (fn (d, acc) => IntInf.+ (IntInf.* (acc, z10), IntInf.fromInt d)) z0 digits
      val sm = if sign then IntInf.~ m else m
      val rat =
        if exp10 >= 0 then
          Rational.fromIntInf (IntInf.* (sm, powIntInf (z10, exp10)))
        else
          Rational.make (sm, powIntInf (z10, ~exp10))
      val rv = Rational.toReal rat
    in
      if Real.== (rv, 0.0) andalso sign then Real.copySign (0.0, ~1.0) else rv
    end

  fun incDigitsRev ([] : int list) : int list * bool = ([1], true)
    | incDigitsRev (9 :: rest) =
        let val (r, carry) = incDigitsRev rest in
          (0 :: r, carry)
        end
    | incDigitsRev (d :: rest) = ((d + 1) :: rest, false)

  fun stripTrailingZeros (ds : int list) : int list =
    case List.rev ds of
      [] => []
    | revDs =>
        let
          fun drop (0 :: rest) = drop rest
            | drop xs = List.rev xs
        in
          case drop revDs of
            [] => [0]
          | kept => kept
        end

  fun shortenBinary32 (sign : bool, digits : int list, exp : int, target : Word8Vector.vector)
    : int list * int =
    let
      val maxK = Int.min (10, List.length digits)
      fun matches (ds, e) =
        let val rv = digitsToReal (sign, ds, e) in
          bytesEq (BinaryFloat.encodeF32 (Binary.BigEndian, rv), target)
        end
      fun tryLen k =
        if k > maxK then (digits, exp)
        else
          let
            val pfx = List.take (digits, k)
            val pfxClean = stripTrailingZeros pfx
          in
            if matches (pfxClean, exp) then (pfxClean, exp)
            else
              let
                val (incRev, carry) = incDigitsRev (List.rev pfx)
                val incDs = stripTrailingZeros (List.rev incRev)
                val incExp = if carry then exp + 1 else exp
              in
                if matches (incDs, incExp) then (incDs, incExp)
                else tryLen (k + 1)
              end
          end
    in
      tryLen 1
    end

  fun formatFloat (cfg : config, isSingle : bool, r : real) : string =
    if not (Real.isFinite r) then
      if #readably cfg then
        raise PrintNotReadable "cannot print non-finite float readably"
      else if Real.isNan r then "#<NaN>"
      else if Real.signBit r then "#<-Infinity>"
      else "#<+Infinity>"
    else
      let
        val defaultIsSingle =
          case #defaultFloatFormat cfg of
            R.ShortFloat => true
          | R.SingleFloat => true
          | R.DoubleFloat => false
          | R.LongFloat => false
        val sameAsDefault = (isSingle = defaultIsSingle)
        val marker =
          if sameAsDefault then "e"
          else if isSingle then "f"
          else "d"
        val {class, sign, digits = rawDigits, exp = rawExp} = Real.toDecimal r
        val signStr = if sign then "-" else ""
      in
        case class of
          IEEEReal.ZERO =>
            if sameAsDefault then signStr ^ "0.0"
            else signStr ^ "0.0" ^ marker ^ "0"
        | _ =>
            let
              val (digits, exp) =
                if isSingle then
                  let val target = BinaryFloat.encodeF32 (Binary.BigEndian, r) in
                    shortenBinary32 (sign, rawDigits, rawExp, target)
                  end
                else
                  (rawDigits, rawExp)
            in
              case digits of
                [] =>
                  if sameAsDefault then signStr ^ "0.0"
                  else signStr ^ "0.0" ^ marker ^ "0"
              | d0 :: rest =>
                  let val len = List.length digits in
                    if sameAsDefault andalso exp >= 1 andalso exp <= 7 then
                      if len <= exp then
                        signStr ^ digitsToStr digits ^ zeros (exp - len) ^ ".0"
                      else
                        signStr ^ digitsToStr (List.take (digits, exp)) ^ "." ^
                        digitsToStr (List.drop (digits, exp))
                    else if sameAsDefault andalso exp >= ~2 andalso exp <= 0 then
                      signStr ^ "0." ^ zeros (~exp) ^ digitsToStr digits
                    else
                      let
                        val e = exp - 1
                        val fracStr = if List.null rest then "0" else digitsToStr rest
                        val eStr = if e < 0 then "-" ^ Int.toString (~e) else Int.toString e
                      in
                        signStr ^ String.str (Char.chr (48 + d0)) ^ "." ^ fracStr ^ marker ^ eStr
                      end
                  end
            end
      end

  fun formatNum (cfg : config) (n : R.num_lit) : string =
    let
      val base = #printBase cfg
      val useRadix = #radix cfg
    in
      case n of
        R.NumInt v =>
          if not useRadix then formatSignedIntInf (base, v)
          else if base = 10 then formatSignedIntInf (10, v) ^ "."
          else radixPrefix base ^ formatSignedIntInf (base, v)
      | R.NumRat (p, q) =>
          let
            val body = formatSignedIntInf (base, p) ^ "/" ^ formatUnsignedIntInf (base, q)
          in
            if useRadix then radixPrefix base ^ body else body
          end
      | R.NumSFloat r => formatFloat (cfg, true, r)
      | R.NumDFloat r => formatFloat (cfg, false, r)
      | R.NumComp (re, im) =>
          "#C(" ^ formatNum cfg re ^ " " ^ formatNum cfg im ^ ")"
    end

  (* ---- Symbol escaping and *print-case* ---- *)

  fun isAlnum (cp : int) : bool =
    (cp >= 48 andalso cp <= 57) orelse
    CodePoint.toUpper cp <> cp orelse
    CodePoint.toLower cp <> cp

  fun applyPrintCase (rtCase : Rt.readtable_case, pc : print_case, cps : int list) : string =
    let
      val buf = CharBuf.new (List.length cps)
      fun emit cp = CharBuf.pushString (buf, Utf8.encode cp)
      fun isUpper cp = CodePoint.toLower cp <> cp
      fun isLower cp = CodePoint.toUpper cp <> cp
      fun eligible cp =
        case rtCase of
          Rt.Upcase => isUpper cp
        | Rt.Downcase => isLower cp
        | _ => false
      fun walk ([], _) = ()
        | walk (cp :: rest, inWord) =
            let
              val al = isAlnum cp
              val outCp =
                if not (eligible cp) then cp
                else
                  case pc of
                    CaseUpcase => CodePoint.toUpper cp
                  | CaseDowncase => CodePoint.toLower cp
                  | CaseCapitalize => if inWord then CodePoint.toLower cp else CodePoint.toUpper cp
            in
              emit outCp;
              walk (rest, al)
            end
    in
      walk (cps, false);
      CharBuf.toString buf
    end

  fun isDigitInBase (base : int, cp : int) : bool =
    if cp >= 48 andalso cp <= 57 then (cp - 48) < base
    else if cp >= 65 andalso cp <= 90 then (cp - 55) < base
    else if cp >= 97 andalso cp <= 122 then (cp - 87) < base
    else false

  fun isPotentialNumberToken (base : int, cps : int list) : bool =
    case cps of
      [] => false
    | _ =>
        let
          val allDots = List.all (fn c => c = 46) cps
          val rest =
            case cps of
              43 :: r => r
            | 45 :: r => r
            | _ => cps
          fun looksLikeIntOrRatio [] = false
            | looksLikeIntOrRatio cs =
                List.all (fn c => isDigitInBase (base, c) orelse c = 47 orelse c = 46) cs
                andalso List.exists (fn c => isDigitInBase (base, c)) cs
          fun looksLikeFloat cs =
            List.all (fn c =>
              (c >= 48 andalso c <= 57) orelse c = 46 orelse c = 43 orelse c = 45
              orelse c = 101 orelse c = 69 orelse c = 115 orelse c = 83
              orelse c = 102 orelse c = 70 orelse c = 100 orelse c = 68
              orelse c = 108 orelse c = 76) cs
            andalso List.exists (fn c => c >= 48 andalso c <= 57) cs
        in
          allDots orelse looksLikeIntOrRatio rest orelse looksLikeFloat rest
        end

  fun needsBarEscape (cfg : config, s : string) : bool =
    let
      val cps = Utf8.explode s
      val rtCase = if #readably cfg then Rt.Upcase else #readtableCase cfg
      fun badChar (idx, cp) =
        Rt.isInvalidConstituent cp orelse
        cp = 9 orelse cp = 10 orelse cp = 12 orelse cp = 13 orelse cp = 32 orelse
        cp = 34 orelse cp = 39 orelse cp = 40 orelse cp = 41 orelse cp = 44 orelse
        cp = 58 orelse cp = 59 orelse cp = 92 orelse cp = 96 orelse cp = 124 orelse
        (idx = 0 andalso cp = 35) orelse
        (case rtCase of
           Rt.Upcase => CodePoint.toUpper cp <> cp
         | Rt.Downcase => CodePoint.toLower cp <> cp
         | Rt.Preserve => false
         | Rt.Invert => false)
      fun hasMixedCase () =
        let
          val hasU = List.exists (fn c => CodePoint.toLower c <> c) cps
          val hasL = List.exists (fn c => CodePoint.toUpper c <> c) cps
        in
          hasU andalso hasL
        end
      fun checkIdx (_, []) = false
        | checkIdx (i, c :: cs) = badChar (i, c) orelse checkIdx (i + 1, cs)
    in
      null cps orelse
      isPotentialNumberToken (#printBase cfg, cps) orelse
      checkIdx (0, cps) orelse
      (rtCase = Rt.Invert andalso hasMixedCase ())
    end

  fun formatSymbolName (cfg : config, name : string) : string =
    let
      val esc = #escape cfg orelse #readably cfg
      val rtCase = if #readably cfg then Rt.Upcase else #readtableCase cfg
      val cps = Utf8.explode name
    in
      if not esc then
        case rtCase of
          Rt.Preserve => name
        | Rt.Invert =>
            let
              val hasU = List.exists (fn c => CodePoint.toLower c <> c) cps
              val hasL = List.exists (fn c => CodePoint.toUpper c <> c) cps
            in
              if hasU andalso not hasL then
                Utf8.implode (List.map CodePoint.toLower cps)
              else if hasL andalso not hasU then
                Utf8.implode (List.map CodePoint.toUpper cps)
              else name
            end
        | _ => applyPrintCase (rtCase, #printCase cfg, cps)
      else if needsBarEscape (cfg, name) then
        let
          val buf = CharBuf.new (String.size name + 2)
          val () = CharBuf.pushChar (buf, #"|")
          val () =
            List.app
              (fn cp =>
                if cp = 124 then CharBuf.pushString (buf, "\\|")
                else if cp = 92 then CharBuf.pushString (buf, "\\\\")
                else CharBuf.pushString (buf, Utf8.encode cp))
              cps
          val () = CharBuf.pushChar (buf, #"|")
        in
          CharBuf.toString buf
        end
      else
        case rtCase of
          Rt.Preserve => name
        | Rt.Invert =>
            let
              val hasU = List.exists (fn c => CodePoint.toLower c <> c) cps
              val hasL = List.exists (fn c => CodePoint.toUpper c <> c) cps
            in
              if hasU andalso not hasL then
                Utf8.implode (List.map CodePoint.toLower cps)
              else if hasL andalso not hasU then
                Utf8.implode (List.map CodePoint.toUpper cps)
              else name
            end
        | _ => applyPrintCase (rtCase, #printCase cfg, cps)
    end

  fun findPackageById (reg : P.registry, pid : int) : P.package option =
    List.find (fn p => P.packageId p = pid) (P.listAllPackages reg)

  fun formatSym (cfg : config) (sym : ClSym.sym) : string =
    let
      val esc = #escape cfg orelse #readably cfg
      val nameStr = formatSymbolName (cfg, ClSym.name sym)
    in
      if not esc then nameStr
      else
        case ClSym.homePkgId sym of
          NONE =>
            if #gensym cfg orelse #readably cfg then "#:" ^ nameStr
            else nameStr
        | SOME pid =>
            if pid = ClSym.keywordPkgId then ":" ^ nameStr
            else
              let
                val accessibleInCur =
                  case #currentPkg cfg of
                    NONE => (pid = ClSym.clPkgId orelse pid = ClSym.clUserPkgId)
                  | SOME curPkg =>
                      if P.isDeleted curPkg then false
                      else
                        case P.findSymbol (ClSym.name sym, curPkg) of
                          SOME (s, _) => ClSym.equal (s, sym)
                        | NONE => false
              in
                if accessibleInCur then nameStr
                else
                  case #pkgReg cfg of
                    NONE =>
                      if pid = ClSym.clPkgId then
                        formatSymbolName (cfg, "COMMON-LISP") ^ ":" ^ nameStr
                      else "#:" ^ nameStr
                  | SOME reg =>
                      case findPackageById (reg, pid) of
                        NONE => "#:" ^ nameStr
                      | SOME hp =>
                          case P.packageName hp of
                            NONE => "#:" ^ nameStr
                          | SOME pName =>
                              let
                                val pStr = formatSymbolName (cfg, pName)
                                val sep =
                                  case P.findSymbol (ClSym.name sym, hp) of
                                    SOME (_, P.External) => ":"
                                  | _ => "::"
                              in
                                pStr ^ sep ^ nameStr
                              end
              end
    end

  (* ---- Strings and characters ---- *)

  fun formatString (cfg : config, s : string) : string =
    if not (#escape cfg orelse #readably cfg) then s
    else
      let
        val buf = CharBuf.new (String.size s + 2)
        val () = CharBuf.pushChar (buf, #"\"")
        val () =
          List.app
            (fn cp =>
              if cp = 34 then CharBuf.pushString (buf, "\\\"")
              else if cp = 92 then CharBuf.pushString (buf, "\\\\")
              else CharBuf.pushString (buf, Utf8.encode cp))
            (Utf8.explode s)
        val () = CharBuf.pushChar (buf, #"\"")
      in
        CharBuf.toString buf
      end

  fun needsCharHex (cp : int) : bool =
    if cp < 32 orelse cp = 127 then true
    else if cp < 128 then false
    else
      case CodePoint.category cp of
        CodePoint.Control => true
      | CodePoint.Format => true
      | CodePoint.Surrogate => true
      | CodePoint.Unassigned => true
      | CodePoint.LineSeparator => true
      | CodePoint.ParagraphSeparator => true
      | _ => false

  fun formatChar (cfg : config, cp : int) : string =
    if not (#escape cfg orelse #readably cfg) then Utf8.encode cp
    else
      case cp of
        0 => "#\\Null"
      | 8 => "#\\Backspace"
      | 9 => "#\\Tab"
      | 10 => "#\\Newline"
      | 12 => "#\\Page"
      | 13 => "#\\Return"
      | 32 => "#\\ "
      | 127 => "#\\Rubout"
      | _ =>
          if needsCharHex cp then
            "#\\U+" ^ String.map Char.toUpper (Int.fmt StringCvt.HEX cp)
          else "#\\" ^ Utf8.encode cp

  (* ---- Graph analysis for *print-circle* ---- *)

  fun hasLabels (d : R.datum) : bool =
    case d of
      R.DLabelDef _ => true
    | R.DLabelRef _ => true
    | R.DCons (a, b) => hasLabels a orelse hasLabels b
    | R.DVec v =>
        let
          val n = Vector.length v
          fun loop i = i < n andalso (hasLabels (Vector.sub (v, i)) orelse loop (i + 1))
        in
          loop 0
        end
    | R.DStruct {slots, ...} => List.exists (fn (_, v) => hasLabels v) slots
    | R.DArray {elems, ...} =>
        let
          val n = Vector.length elems
          fun loop i = i < n andalso (hasLabels (Vector.sub (elems, i)) orelse loop (i + 1))
        in
          loop 0
        end
    | _ => false

  type graph_info = {
    defs : R.datum IntMap.map,
    needsLabel : IntSet.set
  }

  fun analyzeGraph (circle : bool, root : R.datum) : graph_info =
    let
      val defsRef : R.datum IntMap.map ref = ref IntMap.empty
      fun collect d =
        case d of
          R.DLabelDef (id, body) =>
            (defsRef := IntMap.insert (!defsRef, id, body); collect body)
        | R.DCons (a, b) => (collect a; collect b)
        | R.DVec v => Vector.app collect v
        | R.DStruct {slots, ...} => List.app (fn (_, v) => collect v) slots
        | R.DArray {elems, ...} => Vector.app collect elems
        | _ => ()
      val () = collect root
      val defs = !defsRef

      val refCounts : int IntMap.map ref = ref IntMap.empty
      val expanded : IntSet.set ref = ref IntSet.empty

      fun incRef id =
        let val prev = Option.getOpt (IntMap.find (!refCounts, id), 0) in
          refCounts := IntMap.insert (!refCounts, id, prev + 1)
        end

      fun walk (active : IntSet.set, d : R.datum) : unit =
        case d of
          R.DLabelDef (id, body) => walk (IntSet.add (active, id), body)
        | R.DLabelRef id =>
            (incRef id;
             if not (IntSet.member (active, id)) andalso not (IntSet.member (!expanded, id)) then
               (expanded := IntSet.add (!expanded, id);
                case IntMap.find (defs, id) of
                  SOME body => walk (IntSet.add (active, id), body)
                | NONE => ())
             else ())
        | R.DCons (a, b) => (walk (active, a); walk (active, b))
        | R.DVec v => Vector.app (fn x => walk (active, x)) v
        | R.DStruct {slots, ...} => List.app (fn (_, x) => walk (active, x)) slots
        | R.DArray {elems, ...} => Vector.app (fn x => walk (active, x)) elems
        | _ => ()

      val () = walk (IntSet.empty, root)

      val needs =
        if not circle then IntSet.empty
        else
          IntMap.foldli
            (fn (id, cnt, acc) =>
              if cnt >= 1 andalso IntMap.member (defs, id) then IntSet.add (acc, id)
              else acc)
            IntSet.empty
            (!refCounts)
    in
      {defs = defs, needsLabel = needs}
    end

  (* ---- Core datum formatting ---- *)

  fun writeToString (cfg : config) (root : R.datum) : string =
    let
      val buf = CharBuf.new 64
      val labeled = hasLabels root
      val {defs, needsLabel} =
        if labeled then analyzeGraph (#circle cfg, root)
        else {defs = IntMap.empty, needsLabel = IntSet.empty}

      val maxLevel = if #readably cfg then NONE else #level cfg
      val maxLength = if #readably cfg then NONE else #length cfg
      val showArray = #array cfg orelse #readably cfg

      val assigned : int IntMap.map ref = ref IntMap.empty
      val emitted : IntSet.set ref = ref IntSet.empty
      val nextLabel : int ref = ref 1

      fun atDepthLimit (depth : int) : bool =
        case maxLevel of
          SOME lv => depth >= lv
        | NONE => false

      fun atLengthLimit (idx : int) : bool =
        case maxLength of
          SOME ln => idx >= ln
        | NONE => false

      fun unwrapTail (active : IntSet.set, d : R.datum) : IntSet.set * R.datum =
        case d of
          R.DLabelDef (id, body) =>
            if IntSet.member (needsLabel, id) then (active, d)
            else unwrapTail (IntSet.add (active, id), body)
        | R.DLabelRef id =>
            if IntSet.member (needsLabel, id) orelse IntSet.member (active, id) then (active, d)
            else
              (case IntMap.find (defs, id) of
                 SOME body => unwrapTail (IntSet.add (active, id), body)
               | NONE => (active, d))
        | _ => (active, d)

      fun emitAtom a =
        case a of
          R.ANil => CharBuf.pushString (buf, formatSym cfg ClSym.nilSym)
        | R.AT => CharBuf.pushString (buf, formatSym cfg ClSym.tSym)
        | R.ASym s => CharBuf.pushString (buf, formatSym cfg s)
        | R.AChar cp => CharBuf.pushString (buf, formatChar (cfg, cp))
        | R.ANum n => CharBuf.pushString (buf, formatNum cfg n)

      fun emitDatum (active : IntSet.set, depth : int, d : R.datum) : unit =
        case d of
          R.DAtom a => emitAtom a
        | R.DStr s => CharBuf.pushString (buf, formatString (cfg, s))
        | R.DPath p =>
            if #escape cfg orelse #readably cfg then
              (CharBuf.pushString (buf, "#P");
               CharBuf.pushString (buf, formatString (cfg, p)))
            else
              CharBuf.pushString (buf, p)
        | R.DCons (a, b) =>
            if atDepthLimit depth then
              CharBuf.pushChar (buf, #"#")
            else
              let
                fun emitTail (act, idx, tail) =
                  let val (act', unwrapped) = unwrapTail (act, tail) in
                    case unwrapped of
                      R.DAtom R.ANil => ()
                    | t as R.DLabelDef _ =>
                        (CharBuf.pushString (buf, " . ");
                         emitDatum (act', depth + 1, t))
                    | t as R.DLabelRef _ =>
                        (CharBuf.pushString (buf, " . ");
                         emitDatum (act', depth + 1, t))
                    | R.DCons (car2, cdr2) =>
                        if atLengthLimit idx then
                          CharBuf.pushString (buf, " ...")
                        else
                          (CharBuf.pushChar (buf, #" ");
                           emitDatum (act', depth + 1, car2);
                           emitTail (act', idx + 1, cdr2))
                    | other =>
                        (CharBuf.pushString (buf, " . ");
                         emitDatum (act', depth + 1, other))
                  end
              in
                CharBuf.pushChar (buf, #"(");
                if atLengthLimit 0 then
                  CharBuf.pushString (buf, "...")
                else
                  (emitDatum (active, depth + 1, a);
                   emitTail (active, 1, b));
                CharBuf.pushChar (buf, #")")
              end
        | R.DVec v =>
            if not showArray then
              CharBuf.pushString (buf, "#<VECTOR " ^ Int.toString (Vector.length v) ^ ">")
            else if atDepthLimit depth then
              CharBuf.pushChar (buf, #"#")
            else
              let
                val n = Vector.length v
                fun loop i =
                  if i >= n then ()
                  else if atLengthLimit i then
                    (if i > 0 then CharBuf.pushChar (buf, #" ") else ();
                     CharBuf.pushString (buf, "..."))
                  else
                    (if i > 0 then CharBuf.pushChar (buf, #" ") else ();
                     emitDatum (active, depth + 1, Vector.sub (v, i));
                     loop (i + 1))
              in
                CharBuf.pushString (buf, "#(");
                loop 0;
                CharBuf.pushChar (buf, #")")
              end
        | R.DBitVec bv =>
            if not showArray then
              CharBuf.pushString (buf, "#<BIT-VECTOR " ^ Int.toString (Vector.length bv) ^ ">")
            else
              (CharBuf.pushString (buf, "#*");
               Vector.app (fn b => CharBuf.pushChar (buf, if b then #"1" else #"0")) bv)
        | R.DStruct {typeName, slots} =>
            if atDepthLimit depth then
              CharBuf.pushChar (buf, #"#")
            else
              let
                val cfgEsc = {
                  escape = true,
                  readably = #readably cfg,
                  printCase = #printCase cfg,
                  printBase = #printBase cfg,
                  radix = #radix cfg,
                  circle = #circle cfg,
                  level = #level cfg,
                  length = #length cfg,
                  array = #array cfg,
                  gensym = #gensym cfg,
                  pkgReg = #pkgReg cfg,
                  currentPkg = #currentPkg cfg,
                  readtableCase = #readtableCase cfg,
                  defaultFloatFormat = #defaultFloatFormat cfg
                }
              in
                CharBuf.pushString (buf, "#S(");
                CharBuf.pushString (buf, formatSym cfgEsc typeName);
                List.app
                  (fn (k, v) =>
                    (CharBuf.pushChar (buf, #" ");
                     CharBuf.pushString (buf, formatSym cfgEsc k);
                     CharBuf.pushChar (buf, #" ");
                     emitDatum (active, depth + 1, v)))
                  slots;
                CharBuf.pushChar (buf, #")")
              end
        | R.DArray {rank, dims, elems} =>
            if not showArray then
              let
                val dimStr =
                  if null dims then "0"
                  else String.concatWith "x" (List.map Int.toString dims)
              in
                CharBuf.pushString (buf, "#<ARRAY " ^ dimStr ^ ">")
              end
            else if atDepthLimit depth then
              CharBuf.pushChar (buf, #"#")
            else
              let
                fun emitNested (curDepth : int, ds : int list, off : int) : int =
                  case ds of
                    [] =>
                      (emitDatum (active, curDepth, Vector.sub (elems, off));
                       off + 1)
                  | d :: restDims =>
                      if atDepthLimit curDepth then
                        (CharBuf.pushChar (buf, #"#");
                         let
                           val stride = List.foldl (fn (x, acc) => x * acc) 1 restDims
                         in
                           off + d * stride
                         end)
                      else
                        let
                          fun loop (i, curOff) =
                            if i >= d then curOff
                            else if atLengthLimit i then
                              (if i > 0 then CharBuf.pushChar (buf, #" ") else ();
                               CharBuf.pushString (buf, "...");
                               let
                                 val stride = List.foldl (fn (x, acc) => x * acc) 1 restDims
                               in
                                 curOff + (d - i) * stride
                               end)
                            else
                              (if i > 0 then CharBuf.pushChar (buf, #" ") else ();
                               let val nextOff = emitNested (curDepth + 1, restDims, curOff) in
                                 loop (i + 1, nextOff)
                               end)
                        in
                          CharBuf.pushChar (buf, #"(");
                          let val endOff = loop (0, off) in
                            CharBuf.pushChar (buf, #")");
                            endOff
                          end
                        end
              in
                CharBuf.pushString (buf, "#" ^ Int.toString rank ^ "A");
                ignore (emitNested (depth, dims, 0))
              end
        | R.DLabelDef (id, body) =>
            if IntSet.member (needsLabel, id) then
              if IntSet.member (!emitted, id) then
                let val canon = Option.valOf (IntMap.find (!assigned, id)) in
                  CharBuf.pushString (buf, "#" ^ Int.toString canon ^ "#")
                end
              else
                let val canon = !nextLabel in
                  nextLabel := canon + 1;
                  assigned := IntMap.insert (!assigned, id, canon);
                  emitted := IntSet.add (!emitted, id);
                  CharBuf.pushString (buf, "#" ^ Int.toString canon ^ "=");
                  emitDatum (IntSet.add (active, id), depth, body)
                end
            else
              emitDatum (IntSet.add (active, id), depth, body)
        | R.DLabelRef id =>
            if IntSet.member (needsLabel, id) then
              if IntSet.member (!emitted, id) then
                let val canon = Option.valOf (IntMap.find (!assigned, id)) in
                  CharBuf.pushString (buf, "#" ^ Int.toString canon ^ "#")
                end
              else
                case IntMap.find (defs, id) of
                  SOME body => emitDatum (IntSet.add (active, id), depth, body)
                | NONE => CharBuf.pushString (buf, "#" ^ Int.toString id ^ "#")
            else if IntSet.member (active, id) then
              if #readably cfg then
                raise PrintNotReadable "cannot print circular object with *print-circle* NIL"
              else
                CharBuf.pushString (buf, "#<cycle>")
            else
              case IntMap.find (defs, id) of
                SOME body => emitDatum (IntSet.add (active, id), depth, body)
              | NONE => CharBuf.pushString (buf, "#" ^ Int.toString id ^ "#")

      val () = emitDatum (IntSet.empty, 0, root)
    in
      CharBuf.toString buf
    end

  fun writeSpannedToString (cfg : config) (sp : R.spanned) : string =
    writeToString cfg (R.toPlain sp)

  fun prin1ToString (regOpt : P.registry option, pkgOpt : P.package option) (d : R.datum) : string =
    writeToString (prin1Config (regOpt, pkgOpt)) d

  fun princToString (regOpt : P.registry option, pkgOpt : P.package option) (d : R.datum) : string =
    writeToString (princConfig (regOpt, pkgOpt)) d
end
