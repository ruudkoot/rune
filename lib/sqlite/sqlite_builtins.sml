(* file: lib/sqlite/sqlite_builtins.sml *)
(* Internal SQLite 3 built-in function library: all 36+ core scalars
   (including full printf/format, UTF-8 substr/instr/length, trim/replace,
   hex/unhex, round/sign, likelihood/likely/unlikely, random/randomblob,
   zeroblob respecting maxLength), all 7 aggregates with DISTINCT and
   FILTER support plus json_group_array/json_group_object, all 7 Date/Time
   functions (SqliteDateTime), all 28 ENABLE_MATH_FUNCTIONS math functions,
   all JSON1 scalars + ->/->> arrows (SqliteJson1), and connection-context
   callback hooks for SqliteExpr and SqliteExec. *)
structure SqliteBuiltins =
struct
  exception BuiltinError of string
  exception TooBig of string

  type agg_acc =
    {step : SqliteValue.value list -> unit,
     final : unit -> SqliteValue.value}

  type tagged_agg_acc =
    {step : (SqliteValue.value * bool) list -> unit,
     final : unit -> SqliteValue.value}

  type window_acc =
    {step : SqliteValue.value list -> unit,
     inverse : SqliteValue.value list -> unit,
     value : unit -> SqliteValue.value,
     final : unit -> SqliteValue.value}

  type context =
    {changes : unit -> Int64.int,
     totalChanges : unit -> Int64.int,
     lastInsertRowid : unit -> Int64.int,
     maxLength : unit -> int,
     randomBytes : int -> Word8Vector.vector,
     caseSensitiveLike : unit -> bool,
     customScalar : string -> (SqliteValue.value list -> SqliteValue.value) option,
     customAggregate : string -> (unit -> agg_acc) option,
     customWindow : string -> (unit -> window_acc) option}

  val sqliteVersionString : string = "3.45.1"
  val sqliteSourceIdString : string =
    "2024-01-30 16:01:20 e876e51a0ed5c5b3126f52e532044363a014bc594cfefa87ffb5b82257ccalt1"

  fun randomBytesFromGen (genRef : Random.gen ref) (n : int) : Word8Vector.vector =
    if n <= 0 then Word8Vector.fromList []
    else
      let
        val buf = ByteBuf.new n
        fun loop rem =
          if rem <= 0 then ()
          else
            let
              val (w, g') = Random.word64 (!genRef)
              val () = genRef := g'
              val take = if rem < 8 then rem else 8
              fun emit (k, curW) =
                if k >= take then ()
                else
                  let
                    val b = Word8.fromLargeWord (Word64.toLargeWord (Word64.andb (curW, 0wxFF)))
                  in
                    ByteBuf.pushByte (buf, b);
                    emit (k + 1, Word64.>> (curW, 0w8))
                  end
            in
              emit (0, w);
              loop (rem - take)
            end
      in
        loop n;
        ByteBuf.toVector buf
      end

  fun makeDeterministicContext (seed : Word64.word) : context =
    let
      val genRef = ref (Random.fromSeed seed)
    in
      {changes = fn () => 0 : Int64.int,
       totalChanges = fn () => 0 : Int64.int,
       lastInsertRowid = fn () => 0 : Int64.int,
       maxLength = fn () => 1000000000,
       randomBytes = randomBytesFromGen genRef,
       caseSensitiveLike = fn () => false,
       customScalar = fn _ => NONE,
       customAggregate = fn _ => NONE,
       customWindow = fn _ => NONE}
    end

  fun makeDefaultContext () : context =
    let
      val genRef = ref (Random.fromEntropy ())
    in
      {changes = fn () => 0 : Int64.int,
       totalChanges = fn () => 0 : Int64.int,
       lastInsertRowid = fn () => 0 : Int64.int,
       maxLength = fn () => 1000000000,
       randomBytes = randomBytesFromGen genRef,
       caseSensitiveLike = fn () => false,
       customScalar = fn _ => NONE,
       customAggregate = fn _ => NONE,
       customWindow = fn _ => NONE}
    end

  val defaultContext : context =
    {changes = fn () => 0 : Int64.int,
     totalChanges = fn () => 0 : Int64.int,
     lastInsertRowid = fn () => 0 : Int64.int,
     maxLength = fn () => 1000000000,
     randomBytes = fn n =>
       let val gRef = ref (Random.fromEntropy ())
       in randomBytesFromGen gRef n
       end,
     caseSensitiveLike = fn () => false,
     customScalar = fn _ => NONE,
     customAggregate = fn _ => NONE,
     customWindow = fn _ => NONE}

  fun normVal (v : SqliteValue.value) : SqliteValue.value =
    case v of
      SqliteValue.Real r => if Real.isNan r then SqliteValue.Null else v
    | _ => v

  fun boolToVal (b : bool) : SqliteValue.value =
    SqliteValue.Int (if b then 1 : Int64.int else 0 : Int64.int)

  fun realOrNull (r : real) : SqliteValue.value =
    if Real.isNan r then SqliteValue.Null else SqliteValue.Real r

  fun checkLenLimit (ctx : context, n : int) : unit =
    let
      val limit = #maxLength ctx ()
    in
      if n > limit then raise TooBig "string or blob too big" else ()
    end

  fun checkLenLimit64 (ctx : context, n : Int64.int) : int =
    let
      val limit = Int64.fromInt (#maxLength ctx ())
    in
      if n > limit then raise TooBig "string or blob too big"
      else if n <= 0 then 0
      else Int64.toInt n
    end

  fun formatInt64 (i : Int64.int) : string =
    let
      val s = Int64.toString i
    in
      if String.size s > 0 andalso String.sub (s, 0) = #"~" then
        "-" ^ String.extract (s, 1, NONE)
      else s
    end

  fun formatWord64Dec (w : Word64.word) : string =
    if w = 0w0 then "0"
    else
      let
        fun loop (cur, acc) =
          if cur = 0w0 then String.implode acc
          else
            let
              val q = Word64.div (cur, 0w10)
              val r = Word64.toInt (Word64.mod (cur, 0w10))
              val ch = Char.chr (Char.ord #"0" + r)
            in
              loop (q, ch :: acc)
            end
      in
        loop (w, [])
      end

  fun formatWord64Base (w : Word64.word, base : Word64.word, upper : bool) : string =
    if w = 0w0 then "0"
    else
      let
        val hexBase = if upper then Char.ord #"A" else Char.ord #"a"
        fun digitChar d =
          if d < 10 then Char.chr (Char.ord #"0" + d)
          else Char.chr (hexBase + (d - 10))
        fun loop (cur, acc) =
          if cur = 0w0 then String.implode acc
          else
            let
              val q = Word64.div (cur, base)
              val r = Word64.toInt (Word64.mod (cur, base))
            in
              loop (q, digitChar r :: acc)
            end
      in
        loop (w, [])
      end

  (* Parse strict numeric value (as SQLite math functions and sign() require):
     returns NONE for Null, Blob, or non-numeric Text with trailing garbage. *)
  fun parseStrictReal (v : SqliteValue.value) : real option =
    case normVal v of
      SqliteValue.Null => NONE
    | SqliteValue.Blob _ => NONE
    | SqliteValue.Int i => SOME (Real.fromLargeInt (Int64.toLarge i))
    | SqliteValue.Real r => SOME r
    | SqliteValue.Text s =>
        let
          val trimmed = Ascii.trim s
          val n = String.size trimmed
        in
          if n = 0 orelse CharVector.exists (fn c => c = #"~") trimmed then NONE
          else
            let
              fun scanDigits i =
                if i < n andalso Ascii.isDigit (String.sub (trimmed, i)) then scanDigits (i + 1)
                else i
              val i0 =
                if String.sub (trimmed, 0) = #"-" orelse String.sub (trimmed, 0) = #"+" then 1
                else 0
              val i1 = scanDigits i0
              val hasInt = i1 > i0
              val (hasFrac, i2) =
                if i1 < n andalso String.sub (trimmed, i1) = #"." then
                  let val j = scanDigits (i1 + 1)
                  in (j > i1 + 1, j) end
                else (false, i1)
              val (expOk, i3) =
                if i2 < n andalso (String.sub (trimmed, i2) = #"e" orelse String.sub (trimmed, i2) = #"E") then
                  let
                    val e0 = i2 + 1
                    val e1 =
                      if e0 < n andalso (String.sub (trimmed, e0) = #"+" orelse String.sub (trimmed, e0) = #"-")
                      then e0 + 1 else e0
                    val e2 = scanDigits e1
                  in
                    (e2 > e1, e2)
                  end
                else (true, i2)
            in
              if (hasInt orelse hasFrac) andalso expOk andalso i3 = n then
                let
                  val smlStr =
                    String.translate
                      (fn #"-" => "~" | #"+" => "" | #"e" => "E" | c => String.str c)
                      trimmed
                in
                  case Real.fromString smlStr of
                    SOME r => if Real.isNan r then NONE else SOME r
                  | NONE => NONE
                end
              else NONE
            end
        end

  (* ====================================================================== *)
  (* UTF-8 & String/Blob Helpers                                            *)
  (* ====================================================================== *)

  fun countUtf8Prefix (s : string, byteEnd : int) : int =
    let
      fun loop (i, cnt) =
        if i >= byteEnd then cnt
        else
          let val (_, step) = Utf8.next (s, i)
          in loop (i + step, cnt + 1) end
    in
      loop (0, 0)
    end

  fun utf8TakeCodepoints (s : string, maxCps : int) : string =
    if maxCps <= 0 then ""
    else
      let
        val n = String.size s
        fun loop (i, k) =
          if i >= n orelse k >= maxCps then String.substring (s, 0, i)
          else
            let val (_, step) = Utf8.next (s, i)
            in loop (i + step, k + 1) end
      in
        loop (0, 0)
      end

  fun sliceCodepoints (s : string, start1Inf : IntInf.int, lenOpt : IntInf.int option) : string =
    let
      val cps = Vector.fromList (Utf8.explode s)
      val n = Vector.length cps
      val nInf = IntInf.fromInt n
      val adjStart =
        if start1Inf < 0 then nInf + start1Inf + 1
        else start1Inf
      val (loInf, hiInf) =
        case lenOpt of
          NONE => (if adjStart < 1 then 1 else adjStart, nInf + 1)
        | SOME lenInf =>
            if lenInf >= 0 then (adjStart, adjStart + lenInf)
            else (adjStart + lenInf, adjStart)
      val lo =
        if loInf <= 1 then 0
        else if loInf > nInf + 1 then n
        else IntInf.toInt (loInf - 1)
      val hi =
        if hiInf <= 1 then 0
        else if hiInf > nInf + 1 then n
        else IntInf.toInt (hiInf - 1)
    in
      if hi <= lo then ""
      else
        let
          fun gather (i, acc) =
            if i >= hi then Utf8.implode (List.rev acc)
            else gather (i + 1, Vector.sub (cps, i) :: acc)
        in
          gather (lo, [])
        end
    end

  fun sliceBlob (b : Word8Vector.vector, start1Inf : IntInf.int, lenOpt : IntInf.int option)
      : Word8Vector.vector =
    let
      val n = Word8Vector.length b
      val nInf = IntInf.fromInt n
      val adjStart =
        if start1Inf < 0 then nInf + start1Inf + 1
        else start1Inf
      val (loInf, hiInf) =
        case lenOpt of
          NONE => (if adjStart < 1 then 1 else adjStart, nInf + 1)
        | SOME lenInf =>
            if lenInf >= 0 then (adjStart, adjStart + lenInf)
            else (adjStart + lenInf, adjStart)
      val lo =
        if loInf <= 1 then 0
        else if loInf > nInf + 1 then n
        else IntInf.toInt (loInf - 1)
      val hi =
        if hiInf <= 1 then 0
        else if hiInf > nInf + 1 then n
        else IntInf.toInt (hiInf - 1)
    in
      if hi <= lo then Word8Vector.fromList []
      else Word8Vector.tabulate (hi - lo, fn i => Word8Vector.sub (b, lo + i))
    end

  fun findBytesSubseq (hay : Word8Vector.vector, needle : Word8Vector.vector) : int =
    let
      val hn = Word8Vector.length hay
      val nn = Word8Vector.length needle
    in
      if nn = 0 then 1
      else if nn > hn then 0
      else
        let
          fun matchesAt i =
            let
              fun loop j =
                if j >= nn then true
                else if Word8Vector.sub (hay, i + j) = Word8Vector.sub (needle, j) then loop (j + 1)
                else false
            in
              loop 0
            end
          fun scan i =
            if i + nn > hn then 0
            else if matchesAt i then i + 1
            else scan (i + 1)
        in
          scan 0
        end
    end

  fun findStringSubstrByte (hay : string, needle : string) : int option =
    let
      val hn = String.size hay
      val nn = String.size needle
    in
      if nn = 0 then SOME 0
      else if nn > hn then NONE
      else
        let
          fun matchesAt i =
            let
              fun loop j =
                if j >= nn then true
                else if String.sub (hay, i + j) = String.sub (needle, j) then loop (j + 1)
                else false
            in
              loop 0
            end
          fun scan i =
            if i + nn > hn then NONE
            else if matchesAt i then SOME i
            else scan (i + 1)
        in
          scan 0
        end
    end

  fun trimCps (cps : int list, stripSet : int list, left : bool, right : bool) : string =
    let
      fun inSet cp = List.exists (fn x => x = cp) stripSet
      fun dropLeft xs =
        case xs of
          [] => []
        | c :: rest => if inSet c then dropLeft rest else xs
      val lTrimmed = if left then dropLeft cps else cps
      val rTrimmed = if right then List.rev (dropLeft (List.rev lTrimmed)) else lTrimmed
    in
      Utf8.implode rTrimmed
    end

  fun replaceAll (ctx : context, src : string, target : string, repl : string) : string =
    let
      val sn = String.size src
      val tn = String.size target
    in
      if tn = 0 then src
      else
        let
          val limit = #maxLength ctx ()
          val buf = CharBuf.new (Int.min (sn + 16, 4096))
          fun matchAt i =
            if i + tn > sn then false
            else
              let
                fun loop j =
                  if j >= tn then true
                  else if String.sub (src, i + j) = String.sub (target, j) then loop (j + 1)
                  else false
              in
                loop 0
              end
          fun pushWithLimit s =
            (if CharBuf.length buf + String.size s > limit then
               raise TooBig "string or blob too big"
             else CharBuf.pushString (buf, s))
          fun pushCharWithLimit c =
            (if CharBuf.length buf + 1 > limit then
               raise TooBig "string or blob too big"
             else CharBuf.pushChar (buf, c))
          fun scan i =
            if i >= sn then CharBuf.contents buf
            else if matchAt i then
              (pushWithLimit repl; scan (i + tn))
            else
              (pushCharWithLimit (String.sub (src, i)); scan (i + 1))
        in
          scan 0
        end
    end

  (* ====================================================================== *)
  (* printf / format Implementation                                         *)
  (* ====================================================================== *)

  fun addThousandsCommas (digits : string) : string =
    let
      val n = String.size digits
    in
      if n <= 3 then digits
      else
        let
          val buf = CharBuf.new (n + n div 3)
          fun loop i =
            if i >= n then CharBuf.contents buf
            else
              let
                val rem = n - i
              in
                if i > 0 andalso (rem mod 3) = 0 then CharBuf.pushChar (buf, #",") else ();
                CharBuf.pushChar (buf, String.sub (digits, i));
                loop (i + 1)
              end
        in
          loop 0
        end
    end

  fun stripLeadingTildeAndMap (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun formatFixRaw (r : real, prec : int) : bool * string * string =
    let
      val neg = Real.signBit r
      val absR = Real.abs r
      val raw = Real.fmt (StringCvt.FIX (SOME prec)) absR
      val n = String.size raw
      fun findDot i =
        if i >= n then NONE
        else if String.sub (raw, i) = #"." then SOME i
        else findDot (i + 1)
    in
      case findDot 0 of
        NONE => (neg, raw, "")
      | SOME di => (neg, String.substring (raw, 0, di), String.extract (raw, di + 1, NONE))
    end

  fun formatSciRaw (r : real, prec : int) : bool * string * int =
    let
      val neg = Real.signBit r
      val absR = Real.abs r
      val raw = Real.fmt (StringCvt.SCI (SOME prec)) absR
      val n = String.size raw
      fun findE i =
        if i >= n then NONE
        else if String.sub (raw, i) = #"E" then SOME i
        else findE (i + 1)
    in
      case findE 0 of
        NONE => (neg, raw, 0)
      | SOME ei =>
          let
            val mant = String.substring (raw, 0, ei)
            val expS = String.extract (raw, ei + 1, NONE)
            val expVal = Option.getOpt (Int.fromString expS, 0)
          in
            (neg, mant, expVal)
          end
    end

  fun formatExpSuffix (eChar : char, expVal : int) : string =
    let
      val sgn = if expVal < 0 then "-" else "+"
      val absE = Int.abs expVal
      val digits = Int.toString absE
      val padded = if String.size digits < 2 then "0" ^ digits else digits
    in
      String.str eChar ^ sgn ^ padded
    end

  fun formatFloatSpec (specCh : char, r : real, precOpt : int option,
                       alt : bool, commas : bool) : bool * string =
    if Real.isNan r then (false, "NaN")
    else if not (Real.isFinite r) then (r < 0.0, "Inf")
    else
      let
        val defaultPrec = 6
        val p0 = Option.getOpt (precOpt, defaultPrec)
        val p = if p0 < 0 then 0 else if p0 > 30 then 30 else p0
        val upper = (specCh = #"E" orelse specCh = #"G")
        val eCh = if upper then #"E" else #"e"
      in
        if specCh = #"f" then
          let
            val (neg, intPart, fracPart) = formatFixRaw (r, p)
            val intOut = if commas then addThousandsCommas intPart else intPart
            val dotPart =
              if p > 0 then "." ^ fracPart
              else if alt then "."
              else ""
          in
            (neg, intOut ^ dotPart)
          end
        else if specCh = #"e" orelse specCh = #"E" then
          let
            val (neg, mant, expVal) = formatSciRaw (r, p)
            val mantOut =
              if p = 0 andalso alt andalso not (CharVector.exists (fn c => c = #".") mant) then
                mant ^ "."
              else mant
          in
            (neg, mantOut ^ formatExpSuffix (eCh, expVal))
          end
        else
          (* %g / %G *)
          let
            val sigP = if p = 0 then 1 else p
            val (neg, mantSci, expVal) = formatSciRaw (r, sigP - 1)
            fun stripTrailingZeros s =
              let
                fun findDot i =
                  if i >= String.size s then NONE
                  else if String.sub (s, i) = #"." then SOME i
                  else findDot (i + 1)
              in
                case findDot 0 of
                  NONE => s
                | SOME _ =>
                    let
                      fun trim i =
                        if i <= 0 then ""
                        else
                          let val c = String.sub (s, i - 1)
                          in
                            if c = #"0" then trim (i - 1)
                            else if c = #"." then String.substring (s, 0, i - 1)
                            else String.substring (s, 0, i)
                          end
                    in
                      trim (String.size s)
                    end
              end
          in
            if expVal < ~4 orelse expVal >= sigP then
              let
                val mant1 =
                  if sigP = 1 andalso alt andalso not (CharVector.exists (fn c => c = #".") mantSci) then
                    mantSci ^ "."
                  else mantSci
                val mantOut = if alt then mant1 else stripTrailingZeros mant1
              in
                (neg, mantOut ^ formatExpSuffix (eCh, expVal))
              end
            else
              let
                val fracDigits = Int.max (0, sigP - 1 - expVal)
                val (_, intPart, fracPart) = formatFixRaw (r, fracDigits)
                val intOut = if commas then addThousandsCommas intPart else intPart
                val combined =
                  if fracDigits > 0 then intOut ^ "." ^ fracPart
                  else if alt then intOut ^ "."
                  else intOut
                val out = if alt then combined else stripTrailingZeros combined
              in
                (neg, out)
              end
          end
      end

  fun evalPrintf (ctx : context, args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [] => raise BuiltinError "wrong number of arguments to function printf()"
    | SqliteValue.Null :: _ => SqliteValue.Null
    | fmtVal :: restArgs =>
        let
          val fmt = SqliteValue.toText fmtVal
          val fnLen = String.size fmt
          val limit = #maxLength ctx ()
          val argArr = Vector.fromList restArgs
          val nArgs = Vector.length argArr
          val argIdx = ref 0
          fun nextArgOpt () : SqliteValue.value option =
            if !argIdx < nArgs then
              let val v = Vector.sub (argArr, !argIdx)
              in argIdx := !argIdx + 1; SOME v end
            else NONE
          fun nextArg () : SqliteValue.value =
            case nextArgOpt () of
              SOME v => v
            | NONE => SqliteValue.Null

          val buf = CharBuf.new (Int.min (fnLen + 32, 4096))
          fun appendStr s =
            if CharBuf.length buf + String.size s > limit then
              raise TooBig "string or blob too big"
            else CharBuf.pushString (buf, s)
          fun appendChar c =
            if CharBuf.length buf + 1 > limit then
              raise TooBig "string or blob too big"
            else CharBuf.pushChar (buf, c)

          fun padAndEmit (leftAlign : bool, zeroPad : bool, width : int,
                          prefix : string, body : string, utf8Mode : bool) : unit =
            let
              val pLen = if utf8Mode then Utf8.size prefix else String.size prefix
              val bLen = if utf8Mode then Utf8.size body else String.size body
              val totalLen = pLen + bLen
              val padCnt = Int.max (0, width - totalLen)
              fun repeatCh (ch, k) =
                if k <= 0 then ()
                else if CharBuf.length buf + k > limit then
                  raise TooBig "string or blob too big"
                else
                  let
                    fun go i = if i >= k then () else (CharBuf.pushChar (buf, ch); go (i + 1))
                  in
                    go 0
                  end
            in
              if padCnt = 0 then
                (appendStr prefix; appendStr body)
              else if leftAlign then
                (appendStr prefix; appendStr body; repeatCh (#" ", padCnt))
              else if zeroPad then
                (appendStr prefix; repeatCh (#"0", padCnt); appendStr body)
              else
                (repeatCh (#" ", padCnt); appendStr prefix; appendStr body)
            end

          fun parseSpec (i : int) : int =
            let
              val leftRef = ref false
              val plusRef = ref false
              val spaceRef = ref false
              val zeroRef = ref false
              val altRef = ref false
              val commaRef = ref false
              val utf8Ref = ref false
              fun readFlags j =
                if j >= fnLen then j
                else
                  case String.sub (fmt, j) of
                    #"-" => (leftRef := true; readFlags (j + 1))
                  | #"+" => (plusRef := true; readFlags (j + 1))
                  | #" " => (spaceRef := true; readFlags (j + 1))
                  | #"0" => (zeroRef := true; readFlags (j + 1))
                  | #"#" => (altRef := true; readFlags (j + 1))
                  | #"," => (commaRef := true; readFlags (j + 1))
                  | #"!" => (utf8Ref := true; readFlags (j + 1))
                  | _ => j
              val j1 = readFlags i
              fun readDigits (j, acc) =
                if j < fnLen andalso Ascii.isDigit (String.sub (fmt, j)) then
                  let
                    val d = Char.ord (String.sub (fmt, j)) - Char.ord #"0"
                    val nextAcc = if acc > 10000000 then acc else acc * 10 + d
                  in
                    readDigits (j + 1, nextAcc)
                  end
                else (acc, j)
              val (width, j2) =
                if j1 < fnLen andalso String.sub (fmt, j1) = #"*" then
                  let
                    val w0 = Int64.toInt (SqliteValue.toInt64 (nextArg ()))
                      handle Overflow => 0
                    val w =
                      if w0 < 0 then (leftRef := true; Int.abs w0)
                      else w0
                  in
                    (w, j1 + 1)
                  end
                else if j1 < fnLen andalso Ascii.isDigit (String.sub (fmt, j1)) then
                  readDigits (j1, 0)
                else (0, j1)
              val (precOpt, j3) =
                if j2 < fnLen andalso String.sub (fmt, j2) = #"." then
                  let val k0 = j2 + 1
                  in
                    if k0 < fnLen andalso String.sub (fmt, k0) = #"*" then
                      let
                        val p0 = Int64.toInt (SqliteValue.toInt64 (nextArg ()))
                          handle Overflow => 0
                      in
                        if p0 < 0 then (NONE, k0 + 1) else (SOME p0, k0 + 1)
                      end
                    else
                      let val (p, k1) = readDigits (k0, 0)
                      in (SOME p, k1) end
                  end
                else (NONE, j2)
              (* Skip optional length modifiers l, ll, h *)
              fun skipLenMods j =
                if j < fnLen andalso (String.sub (fmt, j) = #"l" orelse String.sub (fmt, j) = #"h")
                then skipLenMods (j + 1)
                else j
              val j4 = skipLenMods j3
            in
              if j4 >= fnLen then j4
              else
                let
                  val specCh = String.sub (fmt, j4)
                  val left = !leftRef
                  val zeroPad = (!zeroRef) andalso not left
                  val utf8Mode = !utf8Ref
                  val _ =
                    case specCh of
                      #"%" => appendChar #"%"
                    | #"d" =>
                        let
                          val iv = SqliteValue.toInt64 (nextArg ())
                          val neg = iv < 0
                          val u =
                            if neg then Word64.fromLargeInt (IntInf.~ (Int64.toLarge iv))
                            else Word64.fromLargeInt (Int64.toLarge iv)
                          val rawDigits = formatWord64Dec u
                          val digits = if !commaRef then addThousandsCommas rawDigits else rawDigits
                          val digitsP =
                            case precOpt of
                              NONE => digits
                            | SOME p =>
                                if p = 0 andalso iv = 0 then ""
                                else if String.size digits < p then
                                  CharVector.tabulate (p - String.size digits, fn _ => #"0") ^ digits
                                else digits
                          val pfx =
                            if neg then "-"
                            else if !plusRef then "+"
                            else if !spaceRef then " "
                            else ""
                          val useZero = zeroPad andalso not (Option.isSome precOpt)
                        in
                          padAndEmit (left, useZero, width, pfx, digitsP, false)
                        end
                    | #"i" =>
                        let
                          val iv = SqliteValue.toInt64 (nextArg ())
                          val neg = iv < 0
                          val u =
                            if neg then Word64.fromLargeInt (IntInf.~ (Int64.toLarge iv))
                            else Word64.fromLargeInt (Int64.toLarge iv)
                          val rawDigits = formatWord64Dec u
                          val digits = if !commaRef then addThousandsCommas rawDigits else rawDigits
                          val digitsP =
                            case precOpt of
                              NONE => digits
                            | SOME p =>
                                if p = 0 andalso iv = 0 then ""
                                else if String.size digits < p then
                                  CharVector.tabulate (p - String.size digits, fn _ => #"0") ^ digits
                                else digits
                          val pfx =
                            if neg then "-"
                            else if !plusRef then "+"
                            else if !spaceRef then " "
                            else ""
                          val useZero = zeroPad andalso not (Option.isSome precOpt)
                        in
                          padAndEmit (left, useZero, width, pfx, digitsP, false)
                        end
                    | #"u" =>
                        let
                          val iv = SqliteValue.toInt64 (nextArg ())
                          val u = Word64.fromLargeInt (Int64.toLarge iv)
                          val rawDigits = formatWord64Dec u
                          val digits = if !commaRef then addThousandsCommas rawDigits else rawDigits
                          val digitsP =
                            case precOpt of
                              NONE => digits
                            | SOME p =>
                                if p = 0 andalso u = 0w0 then ""
                                else if String.size digits < p then
                                  CharVector.tabulate (p - String.size digits, fn _ => #"0") ^ digits
                                else digits
                          val useZero = zeroPad andalso not (Option.isSome precOpt)
                        in
                          padAndEmit (left, useZero, width, "", digitsP, false)
                        end
                    | #"x" =>
                        let
                          val iv = SqliteValue.toInt64 (nextArg ())
                          val u = Word64.fromLargeInt (Int64.toLarge iv)
                          val digits = formatWord64Base (u, 0w16, false)
                          val digitsP =
                            case precOpt of
                              NONE => digits
                            | SOME p =>
                                if p = 0 andalso u = 0w0 then ""
                                else if String.size digits < p then
                                  CharVector.tabulate (p - String.size digits, fn _ => #"0") ^ digits
                                else digits
                          val pfx = if !altRef andalso u <> 0w0 then "0x" else ""
                          val useZero = zeroPad andalso not (Option.isSome precOpt)
                        in
                          padAndEmit (left, useZero, width, pfx, digitsP, false)
                        end
                    | #"X" =>
                        let
                          val iv = SqliteValue.toInt64 (nextArg ())
                          val u = Word64.fromLargeInt (Int64.toLarge iv)
                          val digits = formatWord64Base (u, 0w16, true)
                          val digitsP =
                            case precOpt of
                              NONE => digits
                            | SOME p =>
                                if p = 0 andalso u = 0w0 then ""
                                else if String.size digits < p then
                                  CharVector.tabulate (p - String.size digits, fn _ => #"0") ^ digits
                                else digits
                          val pfx = if !altRef andalso u <> 0w0 then "0X" else ""
                          val useZero = zeroPad andalso not (Option.isSome precOpt)
                        in
                          padAndEmit (left, useZero, width, pfx, digitsP, false)
                        end
                    | #"p" =>
                        let
                          val iv = SqliteValue.toInt64 (nextArg ())
                          val u = Word64.fromLargeInt (Int64.toLarge iv)
                          val digits = formatWord64Base (u, 0w16, true)
                        in
                          padAndEmit (left, zeroPad, width, "", digits, false)
                        end
                    | #"o" =>
                        let
                          val iv = SqliteValue.toInt64 (nextArg ())
                          val u = Word64.fromLargeInt (Int64.toLarge iv)
                          val digits = formatWord64Base (u, 0w8, false)
                          val digitsP =
                            case precOpt of
                              NONE => digits
                            | SOME p =>
                                if p = 0 andalso u = 0w0 then ""
                                else if String.size digits < p then
                                  CharVector.tabulate (p - String.size digits, fn _ => #"0") ^ digits
                                else digits
                          val pfx =
                            if !altRef andalso u <> 0w0 andalso
                               not (String.isPrefix "0" digitsP) then "0"
                            else ""
                          val useZero = zeroPad andalso not (Option.isSome precOpt)
                        in
                          padAndEmit (left, useZero, width, pfx, digitsP, false)
                        end
                    | #"f" =>
                        let
                          val r = SqliteValue.toReal (nextArg ())
                          val (neg, body) = formatFloatSpec (#"f", r, precOpt, !altRef, !commaRef)
                          val pfx =
                            if neg then "-"
                            else if !plusRef then "+"
                            else if !spaceRef then " "
                            else ""
                        in
                          padAndEmit (left, zeroPad andalso Real.isFinite r, width, pfx, body, false)
                        end
                    | #"e" =>
                        let
                          val r = SqliteValue.toReal (nextArg ())
                          val (neg, body) = formatFloatSpec (#"e", r, precOpt, !altRef, false)
                          val pfx =
                            if neg then "-"
                            else if !plusRef then "+"
                            else if !spaceRef then " "
                            else ""
                        in
                          padAndEmit (left, zeroPad andalso Real.isFinite r, width, pfx, body, false)
                        end
                    | #"E" =>
                        let
                          val r = SqliteValue.toReal (nextArg ())
                          val (neg, body) = formatFloatSpec (#"E", r, precOpt, !altRef, false)
                          val pfx =
                            if neg then "-"
                            else if !plusRef then "+"
                            else if !spaceRef then " "
                            else ""
                        in
                          padAndEmit (left, zeroPad andalso Real.isFinite r, width, pfx, body, false)
                        end
                    | #"g" =>
                        let
                          val r = SqliteValue.toReal (nextArg ())
                          val (neg, body) = formatFloatSpec (#"g", r, precOpt, !altRef, !commaRef)
                          val pfx =
                            if neg then "-"
                            else if !plusRef then "+"
                            else if !spaceRef then " "
                            else ""
                        in
                          padAndEmit (left, zeroPad andalso Real.isFinite r, width, pfx, body, false)
                        end
                    | #"G" =>
                        let
                          val r = SqliteValue.toReal (nextArg ())
                          val (neg, body) = formatFloatSpec (#"G", r, precOpt, !altRef, !commaRef)
                          val pfx =
                            if neg then "-"
                            else if !plusRef then "+"
                            else if !spaceRef then " "
                            else ""
                        in
                          padAndEmit (left, zeroPad andalso Real.isFinite r, width, pfx, body, false)
                        end
                    | #"s" =>
                        let
                          val s0 = SqliteValue.toText (nextArg ())
                          val s =
                            case precOpt of
                              NONE => s0
                            | SOME p =>
                                if utf8Mode then utf8TakeCodepoints (s0, p)
                                else if p < String.size s0 then String.substring (s0, 0, p)
                                else s0
                        in
                          padAndEmit (left, false, width, "", s, utf8Mode)
                        end
                    | #"z" =>
                        let
                          val s0 = SqliteValue.toText (nextArg ())
                          val s =
                            case precOpt of
                              NONE => s0
                            | SOME p =>
                                if utf8Mode then utf8TakeCodepoints (s0, p)
                                else if p < String.size s0 then String.substring (s0, 0, p)
                                else s0
                        in
                          padAndEmit (left, false, width, "", s, utf8Mode)
                        end
                    | #"q" =>
                        let
                          val v = normVal (nextArg ())
                          val s0 =
                            case v of
                              SqliteValue.Null => "(NULL)"
                            | _ =>
                                let
                                  val raw = SqliteValue.toText v
                                  val b = CharBuf.new (String.size raw)
                                in
                                  CharVector.app (fn c =>
                                    if c = #"'" then CharBuf.pushString (b, "''")
                                    else CharBuf.pushChar (b, c)) raw;
                                  CharBuf.contents b
                                end
                          val s =
                            case precOpt of
                              NONE => s0
                            | SOME p =>
                                if utf8Mode then utf8TakeCodepoints (s0, p)
                                else if p < String.size s0 then String.substring (s0, 0, p)
                                else s0
                        in
                          padAndEmit (left, false, width, "", s, utf8Mode)
                        end
                    | #"Q" =>
                        let
                          val v = normVal (nextArg ())
                          val s0 =
                            case v of
                              SqliteValue.Null => "NULL"
                            | SqliteValue.Int i => formatInt64 i
                            | SqliteValue.Real _ => SqliteValue.toText v
                            | _ =>
                                let
                                  val raw = SqliteValue.toText v
                                  val b = CharBuf.new (String.size raw + 2)
                                in
                                  CharBuf.pushChar (b, #"'");
                                  CharVector.app (fn c =>
                                    if c = #"'" then CharBuf.pushString (b, "''")
                                    else CharBuf.pushChar (b, c)) raw;
                                  CharBuf.pushChar (b, #"'");
                                  CharBuf.contents b
                                end
                          val s =
                            case precOpt of
                              NONE => s0
                            | SOME p =>
                                if utf8Mode then utf8TakeCodepoints (s0, p)
                                else if p < String.size s0 then String.substring (s0, 0, p)
                                else s0
                        in
                          padAndEmit (left, false, width, "", s, utf8Mode)
                        end
                    | #"w" =>
                        let
                          val v = normVal (nextArg ())
                          val s0 =
                            case v of
                              SqliteValue.Null => "(NULL)"
                            | _ =>
                                let
                                  val raw = SqliteValue.toText v
                                  val b = CharBuf.new (String.size raw)
                                in
                                  CharVector.app (fn c =>
                                    if c = #"\"" then CharBuf.pushString (b, "\"\"")
                                    else CharBuf.pushChar (b, c)) raw;
                                  CharBuf.contents b
                                end
                          val s =
                            case precOpt of
                              NONE => s0
                            | SOME p =>
                                if utf8Mode then utf8TakeCodepoints (s0, p)
                                else if p < String.size s0 then String.substring (s0, 0, p)
                                else s0
                        in
                          padAndEmit (left, false, width, "", s, utf8Mode)
                        end
                    | #"c" =>
                        let
                          val v = normVal (nextArg ())
                          val chStr =
                            case v of
                              SqliteValue.Null => "\000"
                            | _ =>
                                let val s = SqliteValue.toText v
                                in
                                  if s = "" then "\000"
                                  else
                                    let val (_, step) = Utf8.next (s, 0)
                                    in String.substring (s, 0, step)
                                    end
                                end
                          val rep =
                            case precOpt of
                              NONE => 1
                            | SOME p => Int.max (1, p)
                          val body = String.concat (List.tabulate (rep, fn _ => chStr))
                        in
                          padAndEmit (left, false, width, "", body, true)
                        end
                    | _ => ()
                in
                  j4 + 1
                end
            end

          fun scan i =
            if i >= fnLen then SqliteValue.Text (CharBuf.contents buf)
            else
              let val c = String.sub (fmt, i)
              in
                if c = #"%" then scan (parseSpec (i + 1))
                else (appendChar c; scan (i + 1))
              end
        in
          scan 0
        end

  (* ====================================================================== *)
  (* Rounding & Math Functions (ENABLE_MATH_FUNCTIONS)                      *)
  (* ====================================================================== *)

  fun evalRound (xVal : SqliteValue.value, nVal : SqliteValue.value) : SqliteValue.value =
    case (normVal xVal, normVal nVal) of
      (SqliteValue.Null, _) => SqliteValue.Null
    | (_, SqliteValue.Null) => SqliteValue.Null
    | (xv, nv) =>
        let
          val x = SqliteValue.toReal xv
        in
          if not (Real.isFinite x) then SqliteValue.Real x
          else
            let
              val n64 = SqliteValue.toInt64 nv
              val n =
                if n64 <= 0 then 0
                else if n64 > 30 then 30
                else Int64.toInt n64
              fun roundHalfAwayZero (v : real) : real =
                if Real.abs v >= 4503599627370496.0 then v
                else
                  let
                    val {whole, frac} = Real.split v
                    val r =
                      if v >= 0.0 then (if frac >= 0.5 then whole + 1.0 else whole)
                      else (if frac <= ~0.5 then whole - 1.0 else whole)
                  in
                    if Real.== (r, 0.0) then 0.0 else r
                  end
            in
              if n = 0 then
                SqliteValue.Real (roundHalfAwayZero x)
              else
                let
                  val scale = Math.pow (10.0, Real.fromInt n)
                  val scaled = x * scale
                in
                  if not (Real.isFinite scaled) orelse Real.abs scaled >= 4503599627370496.0 then
                    SqliteValue.Real x
                  else
                    let val r = roundHalfAwayZero scaled / scale
                    in SqliteValue.Real (if Real.== (r, 0.0) then 0.0 else r)
                    end
                end
            end
        end

  val ln2Val : real = Math.ln 2.0

  fun mathUnary (f : real -> real) (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [v] =>
        (case parseStrictReal v of
           NONE => SqliteValue.Null
         | SOME x => realOrNull (f x))
    | _ => raise BuiltinError "wrong number of arguments to math function"

  fun mathBinary (f : real * real -> real) (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [a, b] =>
        (case (parseStrictReal a, parseStrictReal b) of
           (SOME x, SOME y) => realOrNull (f (x, y))
         | _ => SqliteValue.Null)
    | _ => raise BuiltinError "wrong number of arguments to math function"

  fun calcAcosh (x : real) : real =
    if x < 1.0 then 0.0 / 0.0
    else if x > 1.0e8 then Math.ln x + ln2Val
    else Math.ln (x + Math.sqrt (x * x - 1.0))

  fun calcAsinh (x : real) : real =
    let
      val ax = Real.abs x
      val r =
        if ax < 1.0e~8 then ax
        else if ax > 1.0e8 then Math.ln ax + ln2Val
        else Math.ln (ax + Math.sqrt (ax * ax + 1.0))
    in
      if x < 0.0 then ~r else r
    end

  fun calcAtanh (x : real) : real =
    let val ax = Real.abs x
    in
      if ax > 1.0 then 0.0 / 0.0
      else if Real.== (x, 1.0) then Real.posInf
      else if Real.== (x, ~1.0) then Real.negInf
      else if ax < 1.0e~8 then x
      else 0.5 * Math.ln ((1.0 + x) / (1.0 - x))
    end

  fun calcLn (x : real) : real =
    if x <= 0.0 then 0.0 / 0.0 else Math.ln x

  fun calcLog10 (x : real) : real =
    if x <= 0.0 then 0.0 / 0.0 else Math.log10 x

  fun calcLog2 (x : real) : real =
    if x <= 0.0 then 0.0 / 0.0 else Math.ln x / ln2Val

  fun calcLogBase (b : real, x : real) : real =
    if b <= 0.0 orelse Real.== (b, 1.0) orelse x <= 0.0 then 0.0 / 0.0
    else Math.ln x / Math.ln b

  fun calcMod (x : real, y : real) : real =
    if Real.== (y, 0.0) then 0.0 / 0.0
    else Real.rem (x, y)

  (* ====================================================================== *)
  (* Unhex & Char                                                           *)
  (* ====================================================================== *)

  fun evalUnhex (s : string, ignoreOpt : string option) : SqliteValue.value =
    let
      val n = String.size s
      val ignoreCps =
        case ignoreOpt of
          NONE => []
        | SOME ig => Utf8.explode ig
      fun isIgnoredCp cp = List.exists (fn x => x = cp) ignoreCps
      val buf = ByteBuf.new (n div 2 + 1)
      fun readByte (i : int) : SqliteValue.value =
        if i >= n then SqliteValue.Blob (ByteBuf.toVector buf)
        else
          case Hex.digitVal (String.sub (s, i)) of
            SOME hi =>
              if i + 1 >= n then SqliteValue.Null
              else
                (case Hex.digitVal (String.sub (s, i + 1)) of
                   SOME lo =>
                     (ByteBuf.pushByte (buf, Word8.fromInt (hi * 16 + lo));
                      readByte (i + 2))
                 | NONE => SqliteValue.Null)
          | NONE =>
              if Option.isSome ignoreOpt then
                let val (cp, step) = Utf8.next (s, i)
                in
                  if isIgnoredCp cp then readByte (i + step)
                  else SqliteValue.Null
                end
              else SqliteValue.Null
    in
      readByte 0
    end

  fun evalChar (ctx : context, args : SqliteValue.value list) : SqliteValue.value =
    let
      val limit = #maxLength ctx ()
      val buf = CharBuf.new (List.length args * 2)
      fun pushCp v =
        let
          val cp64 = SqliteValue.toInt64 v
          val s =
            if cp64 < 0 orelse cp64 > 0x10FFFF then Utf8.encode Utf8.replacement
            else
              let val cp = Int64.toInt cp64
              in
                if Utf8.isScalar cp then Utf8.encode cp
                else Utf8.encode Utf8.replacement
              end
        in
          if CharBuf.length buf + String.size s > limit then
            raise TooBig "string or blob too big"
          else CharBuf.pushString (buf, s)
        end
    in
      List.app pushCp args;
      SqliteValue.Text (CharBuf.contents buf)
    end

  (* ====================================================================== *)
  (* LIKE and GLOB Pattern Matching (UTF-8 Codepoints)                      *)
  (* ====================================================================== *)

  fun foldAsciiCodePoint (cp : int) : int =
    if cp >= 65 andalso cp <= 90 then cp + 32 else cp

  datatype like_tok =
      LikeAnySeq
    | LikeAnyOne
    | LikeLit of int

  fun likeMatch {text : string, pattern : string, escape : string option, caseSensitive : bool} : bool =
    let
      val escCpOpt : int option =
        case escape of
          NONE => NONE
        | SOME es =>
            (case Utf8.explode es of
               [cp] => SOME cp
             | _ => raise BuiltinError "ESCAPE expression must be a single character")
      val foldCp = if caseSensitive then (fn x => x) else foldAsciiCodePoint
      fun compile ([], acc) = SOME (List.rev acc)
        | compile (cp :: rest, acc) =
            if escCpOpt = SOME cp then
              (case rest of
                 [] => NONE
               | nextCp :: rest2 => compile (rest2, LikeLit (foldCp nextCp) :: acc))
            else if cp = 37 then
              (case acc of
                 LikeAnySeq :: _ => compile (rest, acc)
               | _ => compile (rest, LikeAnySeq :: acc))
            else if cp = 95 then
              compile (rest, LikeAnyOne :: acc)
            else
              compile (rest, LikeLit (foldCp cp) :: acc)
      val toks =
        case compile (Utf8.explode pattern, []) of
          SOME ts => ts
        | NONE => [LikeLit ~1]
      val patVec = Vector.fromList toks
      val plen = Vector.length patVec
      val strVec = Vector.fromList (List.map foldCp (Utf8.explode text))
      val slen = Vector.length strVec
      fun step (pi, si, starPi, starSi) =
        if si < slen then
          if pi < plen then
            case Vector.sub (patVec, pi) of
              LikeAnySeq => step (pi + 1, si, pi + 1, si)
            | LikeAnyOne => step (pi + 1, si + 1, starPi, starSi)
            | LikeLit cp =>
                if Vector.sub (strVec, si) = cp then step (pi + 1, si + 1, starPi, starSi)
                else if starPi >= 0 then step (starPi, starSi + 1, starPi, starSi + 1)
                else false
          else if starPi >= 0 then
            step (starPi, starSi + 1, starPi, starSi + 1)
          else false
        else
          let
            fun restAllWild i =
              if i >= plen then true
              else
                case Vector.sub (patVec, i) of
                  LikeAnySeq => restAllWild (i + 1)
                | _ => false
          in
            restAllWild pi
          end
    in
      step (0, 0, ~1, ~1)
    end

  datatype glob_tok =
      GlobStar
    | GlobQMark
    | GlobLit of int
    | GlobClass of {negated : bool, ranges : (int * int) list}
    | GlobInvalid

  fun globMatch {text : string, pattern : string} : bool =
    let
      fun parseClass cps =
        let
          val (neg, rest0) =
            case cps of
              94 :: r => (true, r)
            | _ => (false, cps)
          val (firstClose, rest1) =
            case rest0 of
              93 :: r => ([(93, 93)], r)
            | _ => ([], rest0)
          fun loop (xs, ranges) =
            case xs of
              [] => (GlobInvalid, [])
            | 93 :: r => (GlobClass {negated = neg, ranges = List.rev ranges}, r)
            | c1 :: 45 :: c2 :: r =>
                if c2 = 93 then
                  (GlobClass {negated = neg, ranges = List.rev ((45, 45) :: (c1, c1) :: ranges)}, r)
                else
                  loop (r, (c1, c2) :: ranges)
            | c1 :: r => loop (r, (c1, c1) :: ranges)
        in
          loop (rest1, firstClose)
        end
      fun compile ([], acc) = List.rev acc
        | compile (42 :: r, acc) =
            (case acc of
               GlobStar :: _ => compile (r, acc)
             | _ => compile (r, GlobStar :: acc))
        | compile (63 :: r, acc) = compile (r, GlobQMark :: acc)
        | compile (91 :: r, acc) =
            let val (tok, r') = parseClass r
            in
              case tok of
                GlobInvalid => [GlobInvalid]
              | _ => compile (r', tok :: acc)
            end
        | compile (c :: r, acc) = compile (r, GlobLit c :: acc)
      val toks = compile (Utf8.explode pattern, [])
    in
      if List.exists (fn GlobInvalid => true | _ => false) toks then false
      else
        let
          val patVec = Vector.fromList toks
          val plen = Vector.length patVec
          val strVec = Vector.fromList (Utf8.explode text)
          val slen = Vector.length strVec
          fun matchClass (negated, ranges, cp) =
            let val hit = List.exists (fn (lo, hi) => cp >= lo andalso cp <= hi) ranges
            in if negated then not hit else hit
            end
          fun step (pi, si, starPi, starSi) =
            if si < slen then
              if pi < plen then
                case Vector.sub (patVec, pi) of
                  GlobStar => step (pi + 1, si, pi + 1, si)
                | GlobQMark => step (pi + 1, si + 1, starPi, starSi)
                | GlobLit cp =>
                    if Vector.sub (strVec, si) = cp then step (pi + 1, si + 1, starPi, starSi)
                    else if starPi >= 0 then step (starPi, starSi + 1, starPi, starSi + 1)
                    else false
                | GlobClass {negated, ranges} =>
                    if matchClass (negated, ranges, Vector.sub (strVec, si)) then
                      step (pi + 1, si + 1, starPi, starSi)
                    else if starPi >= 0 then
                      step (starPi, starSi + 1, starPi, starSi + 1)
                    else false
                | GlobInvalid => false
              else if starPi >= 0 then
                step (starPi, starSi + 1, starPi, starSi + 1)
              else false
            else
              let
                fun restAllStar i =
                  if i >= plen then true
                  else
                    case Vector.sub (patVec, i) of
                      GlobStar => restAllStar (i + 1)
                    | _ => false
              in
                restAllStar pi
              end
        in
          step (0, 0, ~1, ~1)
        end
    end

  (* ====================================================================== *)
  (* Scalar Function Dispatcher                                             *)
  (* ====================================================================== *)

  fun evalScalarCore (ctx : context) (name : string, args : SqliteValue.value list)
      : SqliteValue.value =
    let
      val ln = Ascii.toLower name
    in
      case (ln, args) of
        (* Core scalars *)
        ("abs", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | SqliteValue.Int i =>
               if i < 0 then
                 (SqliteValue.Int (Int64.~ i)
                  handle Overflow => raise BuiltinError "integer overflow")
               else SqliteValue.Int i
           | SqliteValue.Real r => SqliteValue.Real (Real.abs r)
           | other => SqliteValue.Real (Real.abs (SqliteValue.toReal other)))
      | ("changes", []) => SqliteValue.Int (#changes ctx ())
      | ("total_changes", []) => SqliteValue.Int (#totalChanges ctx ())
      | ("last_insert_rowid", []) => SqliteValue.Int (#lastInsertRowid ctx ())
      | ("sqlite_version", []) => SqliteValue.Text sqliteVersionString
      | ("sqlite_source_id", []) => SqliteValue.Text sqliteSourceIdString
      | ("char", xs) => evalChar (ctx, xs)
      | ("coalesce", x :: xs) =>
          (case List.find (fn v => not (SqliteValue.isNull v)) (x :: xs) of
             SOME v => normVal v
           | NONE => SqliteValue.Null)
      | ("concat", []) => raise BuiltinError "wrong number of arguments to function concat()"
      | ("concat", xs) =>
          let
            val limit = #maxLength ctx ()
            val buf = CharBuf.new 64
            fun push v =
              case normVal v of
                SqliteValue.Null => ()
              | other =>
                  let val s = SqliteValue.toText other
                  in
                    if CharBuf.length buf + String.size s > limit then
                      raise TooBig "string or blob too big"
                    else CharBuf.pushString (buf, s)
                  end
          in
            List.app push xs;
            SqliteValue.Text (CharBuf.contents buf)
          end
      | ("concat_ws", []) => raise BuiltinError "wrong number of arguments to function concat_ws()"
      | ("concat_ws", [_]) => raise BuiltinError "wrong number of arguments to function concat_ws()"
      | ("concat_ws", sepV :: xs) =>
          (case normVal sepV of
             SqliteValue.Null => SqliteValue.Null
           | sepClean =>
               let
                 val sep = SqliteValue.toText sepClean
                 val limit = #maxLength ctx ()
                 val buf = CharBuf.new 64
                 val first = ref true
                 fun push v =
                   case normVal v of
                     SqliteValue.Null => ()
                   | other =>
                       let
                         val s = SqliteValue.toText other
                         val extra = (if !first then 0 else String.size sep) + String.size s
                       in
                         if CharBuf.length buf + extra > limit then
                           raise TooBig "string or blob too big"
                         else
                           (if !first then first := false else CharBuf.pushString (buf, sep);
                            CharBuf.pushString (buf, s))
                       end
               in
                 List.app push xs;
                 SqliteValue.Text (CharBuf.contents buf)
               end)
      | ("format", xs) => evalPrintf (ctx, xs)
      | ("printf", xs) => evalPrintf (ctx, xs)
      | ("glob", [pat, str]) =>
          if SqliteValue.isNull pat orelse SqliteValue.isNull str then SqliteValue.Null
          else boolToVal (globMatch
            {text = SqliteValue.toText str, pattern = SqliteValue.toText pat})
      | ("hex", [v]) =>
          let
            val hexStr =
              case normVal v of
                SqliteValue.Null => ""
              | SqliteValue.Blob b => Hex.encodeBytesUpper b
              | other => Hex.fromBytesUpper (SqliteValue.toText other)
          in
            checkLenLimit (ctx, String.size hexStr);
            SqliteValue.Text hexStr
          end
      | ("unhex", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | other => evalUnhex (SqliteValue.toText other, NONE))
      | ("unhex", [v, ig]) =>
          (case (normVal v, normVal ig) of
             (SqliteValue.Null, _) => SqliteValue.Null
           | (_, SqliteValue.Null) => SqliteValue.Null
           | (v1, ig1) => evalUnhex (SqliteValue.toText v1, SOME (SqliteValue.toText ig1)))
      | ("ifnull", [a, b]) =>
          if not (SqliteValue.isNull a) then normVal a else normVal b
      | ("iif", [c, t, f]) =>
          if SqliteValue.isTruthy c then normVal t else normVal f
      | ("instr", [hayV, needleV]) =>
          (case (normVal hayV, normVal needleV) of
             (SqliteValue.Null, _) => SqliteValue.Null
           | (_, SqliteValue.Null) => SqliteValue.Null
           | (SqliteValue.Blob hb, SqliteValue.Blob nb) =>
               SqliteValue.Int (Int64.fromInt (findBytesSubseq (hb, nb)))
           | (hv, nv) =>
               let
                 val hs = SqliteValue.toText hv
                 val ns = SqliteValue.toText nv
               in
                 case findStringSubstrByte (hs, ns) of
                   NONE => SqliteValue.Int (0 : Int64.int)
                 | SOME bOff => SqliteValue.Int (Int64.fromInt (countUtf8Prefix (hs, bOff) + 1))
               end)
      | ("length", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | SqliteValue.Blob b => SqliteValue.Int (Int64.fromInt (Word8Vector.length b))
           | other => SqliteValue.Int (Int64.fromInt (Utf8.size (SqliteValue.toText other))))
      | ("octet_length", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | SqliteValue.Blob b => SqliteValue.Int (Int64.fromInt (Word8Vector.length b))
           | other => SqliteValue.Int (Int64.fromInt (String.size (SqliteValue.toText other))))
      | ("like", [pat, str]) =>
          if SqliteValue.isNull pat orelse SqliteValue.isNull str then SqliteValue.Null
          else boolToVal (likeMatch
            {text = SqliteValue.toText str,
             pattern = SqliteValue.toText pat,
             escape = NONE,
             caseSensitive = #caseSensitiveLike ctx ()})
      | ("like", [pat, str, esc]) =>
          if SqliteValue.isNull pat orelse SqliteValue.isNull str orelse SqliteValue.isNull esc then
            SqliteValue.Null
          else boolToVal (likeMatch
            {text = SqliteValue.toText str,
             pattern = SqliteValue.toText pat,
             escape = SOME (SqliteValue.toText esc),
             caseSensitive = #caseSensitiveLike ctx ()})
      | ("likelihood", [v, p]) =>
          (case parseStrictReal p of
             NONE => raise BuiltinError "second argument to likelihood() must be a constant between 0.0 and 1.0"
           | SOME pr =>
               if pr >= 0.0 andalso pr <= 1.0 then normVal v
               else raise BuiltinError "second argument to likelihood() must be a constant between 0.0 and 1.0")
      | ("likely", [v]) => normVal v
      | ("unlikely", [v]) => normVal v
      | ("lower", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | other => SqliteValue.Text (Ascii.toLower (SqliteValue.toText other)))
      | ("upper", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | other => SqliteValue.Text (Ascii.toUpper (SqliteValue.toText other)))
      | ("ltrim", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | other => SqliteValue.Text (trimCps (Utf8.explode (SqliteValue.toText other), [32], true, false)))
      | ("ltrim", [v, chars]) =>
          (case (normVal v, normVal chars) of
             (SqliteValue.Null, _) => SqliteValue.Null
           | (_, SqliteValue.Null) => SqliteValue.Null
           | (v1, c1) =>
               SqliteValue.Text (trimCps (Utf8.explode (SqliteValue.toText v1),
                                          Utf8.explode (SqliteValue.toText c1), true, false)))
      | ("rtrim", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | other => SqliteValue.Text (trimCps (Utf8.explode (SqliteValue.toText other), [32], false, true)))
      | ("rtrim", [v, chars]) =>
          (case (normVal v, normVal chars) of
             (SqliteValue.Null, _) => SqliteValue.Null
           | (_, SqliteValue.Null) => SqliteValue.Null
           | (v1, c1) =>
               SqliteValue.Text (trimCps (Utf8.explode (SqliteValue.toText v1),
                                          Utf8.explode (SqliteValue.toText c1), false, true)))
      | ("trim", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | other => SqliteValue.Text (trimCps (Utf8.explode (SqliteValue.toText other), [32], true, true)))
      | ("trim", [v, chars]) =>
          (case (normVal v, normVal chars) of
             (SqliteValue.Null, _) => SqliteValue.Null
           | (_, SqliteValue.Null) => SqliteValue.Null
           | (v1, c1) =>
               SqliteValue.Text (trimCps (Utf8.explode (SqliteValue.toText v1),
                                          Utf8.explode (SqliteValue.toText c1), true, true)))
      | ("min", []) => raise BuiltinError "wrong number of arguments to function min()"
      | ("min", x :: xs) =>
          if List.exists SqliteValue.isNull (x :: xs) then SqliteValue.Null
          else
            List.foldl (fn (v, best) =>
              if SqliteValue.compare (v, best) <> GREATER then normVal v else best)
              (normVal x) xs
      | ("max", []) => raise BuiltinError "wrong number of arguments to function max()"
      | ("max", x :: xs) =>
          if List.exists SqliteValue.isNull (x :: xs) then SqliteValue.Null
          else
            List.foldl (fn (v, best) =>
              if SqliteValue.compare (v, best) = GREATER then normVal v else best)
              (normVal x) xs
      | ("nullif", [a, b]) =>
          (case (normVal a, normVal b) of
             (SqliteValue.Null, _) => SqliteValue.Null
           | (_, SqliteValue.Null) => a
           | (av, bv) => if SqliteValue.compare (av, bv) = EQUAL then SqliteValue.Null else av)
      | ("quote", [v]) =>
          let
            val q = SqliteValue.sqlQuote v
          in
            checkLenLimit (ctx, String.size q);
            SqliteValue.Text q
          end
      | ("random", []) =>
          let
            val bs = #randomBytes ctx 8
            fun byteAt i = Word64.fromLargeWord (Word8.toLargeWord (Word8Vector.sub (bs, i)))
            val w =
              Word64.orb (byteAt 0,
              Word64.orb (Word64.<< (byteAt 1, 0w8),
              Word64.orb (Word64.<< (byteAt 2, 0w16),
              Word64.orb (Word64.<< (byteAt 3, 0w24),
              Word64.orb (Word64.<< (byteAt 4, 0w32),
              Word64.orb (Word64.<< (byteAt 5, 0w40),
              Word64.orb (Word64.<< (byteAt 6, 0w48),
                          Word64.<< (byteAt 7, 0w56))))))))
          in
            SqliteValue.Int (Int64.fromLarge (Word64.toLargeIntX w))
          end
      | ("randomblob", [nVal]) =>
          let
            val n64 = SqliteValue.toInt64 nVal
            val effN64 = if n64 < 1 then 1 : Int64.int else n64
            val n = checkLenLimit64 (ctx, effN64)
          in
            SqliteValue.Blob (#randomBytes ctx n)
          end
      | ("zeroblob", [nVal]) =>
          let
            val n64 = SqliteValue.toInt64 nVal
            val n = checkLenLimit64 (ctx, n64)
          in
            SqliteValue.Blob (Word8Vector.tabulate (n, fn _ => 0w0))
          end
      | ("replace", [srcV, tgtV, replV]) =>
          (case (normVal srcV, normVal tgtV, normVal replV) of
             (SqliteValue.Null, _, _) => SqliteValue.Null
           | (_, SqliteValue.Null, _) => SqliteValue.Null
           | (_, _, SqliteValue.Null) => SqliteValue.Null
           | (sv, tv, rv) =>
               SqliteValue.Text
                 (replaceAll (ctx, SqliteValue.toText sv, SqliteValue.toText tv, SqliteValue.toText rv)))
      | ("round", [x]) => evalRound (x, SqliteValue.Int 0)
      | ("round", [x, n]) => evalRound (x, n)
      | ("sign", [v]) =>
          (case parseStrictReal v of
             NONE => SqliteValue.Null
           | SOME r =>
               if Real.== (r, 0.0) then SqliteValue.Int (0 : Int64.int)
               else if r > 0.0 then SqliteValue.Int (1 : Int64.int)
               else SqliteValue.Int (~1 : Int64.int))
      | ("substr", [v, stV]) =>
          (case (normVal v, normVal stV) of
             (SqliteValue.Null, _) => SqliteValue.Null
           | (_, SqliteValue.Null) => SqliteValue.Null
           | (SqliteValue.Blob b, _) =>
               SqliteValue.Blob (sliceBlob (b, Int64.toLarge (SqliteValue.toInt64 stV), NONE))
           | (vv, _) =>
               SqliteValue.Text
                 (sliceCodepoints (SqliteValue.toText vv, Int64.toLarge (SqliteValue.toInt64 stV), NONE)))
      | ("substr", [v, stV, lenV]) =>
          (case (normVal v, normVal stV, normVal lenV) of
             (SqliteValue.Null, _, _) => SqliteValue.Null
           | (_, SqliteValue.Null, _) => SqliteValue.Null
           | (_, _, SqliteValue.Null) => SqliteValue.Null
           | (SqliteValue.Blob b, _, _) =>
               SqliteValue.Blob
                 (sliceBlob (b, Int64.toLarge (SqliteValue.toInt64 stV),
                             SOME (Int64.toLarge (SqliteValue.toInt64 lenV))))
           | (vv, _, _) =>
               SqliteValue.Text
                 (sliceCodepoints (SqliteValue.toText vv, Int64.toLarge (SqliteValue.toInt64 stV),
                                   SOME (Int64.toLarge (SqliteValue.toInt64 lenV)))))
      | ("substring", xs) => evalScalarCore ctx ("substr", xs)
      | ("typeof", [v]) => SqliteValue.Text (SqliteValue.typeName v)
      | ("unicode", [v]) =>
          (case normVal v of
             SqliteValue.Null => SqliteValue.Null
           | other =>
               let val s = SqliteValue.toText other
               in
                 if s = "" then SqliteValue.Null
                 else SqliteValue.Int (Int64.fromInt (#1 (Utf8.next (s, 0))))
               end)

        (* Date/Time (7 functions) *)
      | ("date", xs) => SqliteDateTime.fnDate xs
      | ("time", xs) => SqliteDateTime.fnTime xs
      | ("datetime", xs) => SqliteDateTime.fnDatetime xs
      | ("julianday", xs) => SqliteDateTime.fnJulianday xs
      | ("unixepoch", xs) => SqliteDateTime.fnUnixepoch xs
      | ("strftime", xs) => SqliteDateTime.fnStrftime xs
      | ("timediff", xs) => SqliteDateTime.fnTimediff xs

        (* Math (28 ENABLE_MATH_FUNCTIONS) *)
      | ("acos", xs) => mathUnary Math.acos xs
      | ("asin", xs) => mathUnary Math.asin xs
      | ("atan", xs) => mathUnary Math.atan xs
      | ("atan2", xs) => mathBinary Math.atan2 xs
      | ("acosh", xs) => mathUnary calcAcosh xs
      | ("asinh", xs) => mathUnary calcAsinh xs
      | ("atanh", xs) => mathUnary calcAtanh xs
      | ("ceil", xs) => mathUnary Real.realCeil xs
      | ("ceiling", xs) => mathUnary Real.realCeil xs
      | ("cos", xs) => mathUnary Math.cos xs
      | ("cosh", xs) => mathUnary Math.cosh xs
      | ("degrees", xs) => mathUnary (fn x => x * 180.0 / Math.pi) xs
      | ("exp", xs) => mathUnary Math.exp xs
      | ("floor", xs) => mathUnary Real.realFloor xs
      | ("ln", xs) => mathUnary calcLn xs
      | ("log", [v]) => mathUnary calcLog10 [v]
      | ("log", [b, x]) => mathBinary calcLogBase [b, x]
      | ("log2", xs) => mathUnary calcLog2 xs
      | ("log10", xs) => mathUnary calcLog10 xs
      | ("mod", xs) => mathBinary calcMod xs
      | ("pi", []) => SqliteValue.Real Math.pi
      | ("pow", xs) => mathBinary Math.pow xs
      | ("power", xs) => mathBinary Math.pow xs
      | ("radians", xs) => mathUnary (fn x => x * Math.pi / 180.0) xs
      | ("sin", xs) => mathUnary Math.sin xs
      | ("sinh", xs) => mathUnary Math.sinh xs
      | ("sqrt", xs) => mathUnary Math.sqrt xs
      | ("tan", xs) => mathUnary Math.tan xs
      | ("tanh", xs) => mathUnary Math.tanh xs
      | ("trunc", xs) => mathUnary Real.realTrunc xs

        (* JSON1 scalar functions *)
      | ("json", xs) => SqliteJson1.fnJson xs
      | ("json_array", xs) => SqliteJson1.fnJsonArray xs
      | ("json_array_length", xs) => SqliteJson1.fnJsonArrayLength xs
      | ("json_error_position", xs) => SqliteJson1.fnJsonErrorPosition xs
      | ("json_extract", xs) => SqliteJson1.fnJsonExtract xs
      | ("json_insert", xs) => SqliteJson1.fnJsonInsert xs
      | ("json_object", xs) => SqliteJson1.fnJsonObject xs
      | ("json_patch", xs) => SqliteJson1.fnJsonPatch xs
      | ("json_remove", xs) => SqliteJson1.fnJsonRemove xs
      | ("json_replace", xs) => SqliteJson1.fnJsonReplace xs
      | ("json_set", xs) => SqliteJson1.fnJsonSet xs
      | ("json_type", xs) => SqliteJson1.fnJsonType xs
      | ("json_valid", xs) => SqliteJson1.fnJsonValid xs
      | ("json_quote", xs) => SqliteJson1.fnJsonQuote xs

        (* Custom UDFs or unknown *)
      | _ =>
          (case #customScalar ctx name of
             SOME f => normVal (f args)
           | NONE => raise BuiltinError ("no such function: " ^ name))
    end

  fun checkTextValLimit (ctx : context, v : SqliteValue.value) : SqliteValue.value =
    (case v of
       SqliteValue.Text s => checkLenLimit (ctx, String.size s)
     | SqliteValue.Blob b => checkLenLimit (ctx, Word8Vector.length b)
     | _ => ();
     v)

  fun toJsonArg ((v, isJson) : SqliteValue.value * bool) : SqliteJson1.arg_val =
    if isJson then SqliteJson1.JsonTagged v else SqliteJson1.Plain v

  fun evalScalarWithSubtypes (ctx : context)
                             (name : string, taggedArgs : (SqliteValue.value * bool) list)
      : SqliteValue.value * bool =
    let
      val ln = Ascii.toLower name
    in
      case (ln, taggedArgs) of
        ("coalesce", x :: xs) =>
          (case List.find (fn (v, _) => not (SqliteValue.isNull v)) (x :: xs) of
             SOME (v, sub) => (normVal v, sub)
           | NONE => (SqliteValue.Null, false))
      | ("ifnull", [(a, sa), (b, sb)]) =>
          if not (SqliteValue.isNull a) then (normVal a, sa) else (normVal b, sb)
      | ("iif", [(c, _), (t, st), (f, sf)]) =>
          if SqliteValue.isTruthy c then (normVal t, st) else (normVal f, sf)
      | ("nullif", [(a, sa), (b, _)]) =>
          (case (normVal a, normVal b) of
             (SqliteValue.Null, _) => (SqliteValue.Null, false)
           | (_, SqliteValue.Null) => (a, sa)
           | (av, bv) =>
               if SqliteValue.compare (av, bv) = EQUAL then (SqliteValue.Null, false)
               else (av, sa))
      | ("likelihood", [(v, sv), (p, _)]) =>
          (case parseStrictReal p of
             NONE => raise BuiltinError "second argument to likelihood() must be a constant between 0.0 and 1.0"
           | SOME pr =>
               if pr >= 0.0 andalso pr <= 1.0 then (normVal v, sv)
               else raise BuiltinError "second argument to likelihood() must be a constant between 0.0 and 1.0")
      | ("likely", [(v, sv)]) => (normVal v, sv)
      | ("unlikely", [(v, sv)]) => (normVal v, sv)
      | ("json", _) =>
          let
            val r = checkTextValLimit (ctx, SqliteJson1.fnJson (List.map #1 taggedArgs))
          in
            (r, not (SqliteValue.isNull r))
          end
      | ("json_array", _) =>
          let
            val r = checkTextValLimit (ctx, SqliteJson1.fnJsonArrayTagged (List.map toJsonArg taggedArgs))
          in
            (r, true)
          end
      | ("json_object", _) =>
          let
            val r = checkTextValLimit (ctx, SqliteJson1.fnJsonObjectTagged (List.map toJsonArg taggedArgs))
          in
            (r, true)
          end
      | ("json_insert", _) =>
          let
            val r = checkTextValLimit (ctx, SqliteJson1.fnJsonInsertTagged (List.map toJsonArg taggedArgs))
          in
            (r, not (SqliteValue.isNull r))
          end
      | ("json_replace", _) =>
          let
            val r = checkTextValLimit (ctx, SqliteJson1.fnJsonReplaceTagged (List.map toJsonArg taggedArgs))
          in
            (r, not (SqliteValue.isNull r))
          end
      | ("json_set", _) =>
          let
            val r = checkTextValLimit (ctx, SqliteJson1.fnJsonSetTagged (List.map toJsonArg taggedArgs))
          in
            (r, not (SqliteValue.isNull r))
          end
      | ("json_remove", _) =>
          let
            val r = checkTextValLimit (ctx, SqliteJson1.fnJsonRemove (List.map #1 taggedArgs))
          in
            (r, not (SqliteValue.isNull r))
          end
      | ("json_patch", _) =>
          let
            val r = checkTextValLimit (ctx, SqliteJson1.fnJsonPatch (List.map #1 taggedArgs))
          in
            (r, not (SqliteValue.isNull r))
          end
      | ("json_extract", _) =>
          let
            val (r, sub) = SqliteJson1.fnJsonExtractWithSubtype (List.map #1 taggedArgs)
          in
            (checkTextValLimit (ctx, r), sub)
          end
      | ("json_quote", _) =>
          let
            val r = checkTextValLimit (ctx, SqliteJson1.fnJsonQuoteTagged (List.map toJsonArg taggedArgs))
          in
            (r, true)
          end
      | _ => (evalScalarCore ctx (name, List.map #1 taggedArgs), false)
    end

  fun evalScalar (ctx : context) (name : string, args : SqliteValue.value list)
      : SqliteValue.value =
    #1 (evalScalarWithSubtypes ctx (name, List.map (fn v => (v, false)) args))

  fun evalJsonArrowWithSubtype (extractText : bool, lhs : SqliteValue.value, rhs : SqliteValue.value)
      : SqliteValue.value * bool =
    let
      val r =
        if extractText then SqliteJson1.fnJsonExtractArrowText (lhs, rhs)
        else SqliteJson1.fnJsonExtractArrow (lhs, rhs)
    in
      (r, not extractText andalso not (SqliteValue.isNull r))
    end

  fun evalJsonArrow (extractText : bool, lhs : SqliteValue.value, rhs : SqliteValue.value)
      : SqliteValue.value =
    #1 (evalJsonArrowWithSubtype (extractText, lhs, rhs))

  (* ====================================================================== *)
  (* Aggregates (with DISTINCT & FILTER support)                            *)
  (* ====================================================================== *)

  fun isAggregateName (name : string) : bool =
    case Ascii.toLower name of
      "avg" => true
    | "count" => true
    | "group_concat" => true
    | "string_agg" => true
    | "max" => true
    | "min" => true
    | "sum" => true
    | "total" => true
    | "json_group_array" => true
    | "json_group_object" => true
    | _ => false

  fun isAggregateCall (ctx : context) (name : string, nArgs : int, star : bool) : bool =
    let
      val ln = Ascii.toLower name
    in
      case ln of
        "count" => true
      | "sum" => true
      | "total" => true
      | "avg" => true
      | "group_concat" => true
      | "string_agg" => true
      | "json_group_array" => true
      | "json_group_object" => true
      | "min" => nArgs = 1 andalso not star
      | "max" => nArgs = 1 andalso not star
      | _ => Option.isSome (#customAggregate ctx name)
    end

  fun makeAvgAcc () : agg_acc =
    let
      val cnt = ref (0 : Int64.int)
      val sum = ref 0.0
      fun addVal v =
        case normVal v of
          SqliteValue.Null => ()
        | other =>
            let val r = SqliteValue.toReal other
            in if Real.isNan r then () else (cnt := !cnt + 1; sum := !sum + r)
            end
    in
      {step = fn vs => (case vs of v :: _ => addVal v | [] => ()),
       final = fn () =>
         if !cnt = 0 then SqliteValue.Null
         else SqliteValue.Real (!sum / Real.fromLargeInt (Int64.toLarge (!cnt)))}
    end

  fun makeCountAcc () : agg_acc =
    let
      val cnt = ref (0 : Int64.int)
    in
      {step = fn vs =>
         (case vs of
            [] => cnt := !cnt + 1
          | v :: _ => if SqliteValue.isNull v then () else cnt := !cnt + 1),
       final = fn () => SqliteValue.Int (!cnt)}
    end

  fun makeSumAcc () : agg_acc =
    let
      val sawNonNull = ref false
      val intSum = ref (0 : Int64.int)
      val intOverflow = ref false
      val isReal = ref false
      val realSum = ref 0.0
      fun addInt (i : Int64.int) =
        (sawNonNull := true;
         if !isReal then
           realSum := !realSum + Real.fromLargeInt (Int64.toLarge i)
         else if !intOverflow then
           realSum := !realSum + Real.fromLargeInt (Int64.toLarge i)
         else
           let
             val prev = !intSum
           in
             intSum := Int64.+ (prev, i)
             handle Overflow =>
               (intOverflow := true;
                realSum := Real.fromLargeInt (Int64.toLarge prev) +
                           Real.fromLargeInt (Int64.toLarge i))
           end)
      fun addReal (r : real) =
        if Real.isNan r then ()
        else
          let
            val curReal =
              if !isReal orelse !intOverflow then !realSum
              else Real.fromLargeInt (Int64.toLarge (!intSum))
          in
            sawNonNull := true;
            isReal := true;
            realSum := curReal + r
          end
      fun addVal v =
        case normVal v of
          SqliteValue.Null => ()
        | SqliteValue.Int i => addInt i
        | SqliteValue.Real r => addReal r
        | other =>
            (case SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, other) of
               SqliteValue.Int i => addInt i
             | SqliteValue.Real r => addReal r
             | _ => addReal (SqliteValue.toReal other))
    in
      {step = fn vs => (case vs of v :: _ => addVal v | [] => ()),
       final = fn () =>
         if not (!sawNonNull) then SqliteValue.Null
         else if !isReal then
           if Real.isNan (!realSum) then SqliteValue.Null else SqliteValue.Real (!realSum)
         else if !intOverflow then
           raise BuiltinError "integer overflow"
         else SqliteValue.Int (!intSum)}
    end

  fun makeTotalAcc () : agg_acc =
    let
      val sum = ref 0.0
      fun addVal v =
        case normVal v of
          SqliteValue.Null => ()
        | other =>
            let val r = SqliteValue.toReal other
            in if Real.isNan r then () else sum := !sum + r
            end
    in
      {step = fn vs => (case vs of v :: _ => addVal v | [] => ()),
       final = fn () => SqliteValue.Real (!sum)}
    end

  fun makeMinAcc (coll : SqliteValue.collation) : agg_acc =
    let
      val best : SqliteValue.value option ref = ref NONE
    in
      {step = fn vs =>
         (case vs of
            v :: _ =>
              let val vn = normVal v
              in
                if SqliteValue.isNull vn then ()
                else
                  case !best of
                    NONE => best := SOME vn
                  | SOME b =>
                      if SqliteValue.compareWith coll (vn, b) <> GREATER then best := SOME vn
                      else ()
              end
          | [] => ()),
       final = fn () => Option.getOpt (!best, SqliteValue.Null)}
    end

  fun makeMaxAcc (coll : SqliteValue.collation) : agg_acc =
    let
      val best : SqliteValue.value option ref = ref NONE
    in
      {step = fn vs =>
         (case vs of
            v :: _ =>
              let val vn = normVal v
              in
                if SqliteValue.isNull vn then ()
                else
                  case !best of
                    NONE => best := SOME vn
                  | SOME b =>
                      if SqliteValue.compareWith coll (vn, b) = GREATER then best := SOME vn
                      else ()
              end
          | [] => ()),
       final = fn () => Option.getOpt (!best, SqliteValue.Null)}
    end

  fun makeGroupConcatAcc (ctx : context) : agg_acc =
    let
      val buf = CharBuf.new 64
      val hasAny = ref false
      fun appendText (sepOpt : string option, txt : string) : unit =
        let
          val limit = #maxLength ctx ()
          val sep = if !hasAny then Option.getOpt (sepOpt, ",") else ""
          val extra = String.size sep + String.size txt
        in
          if CharBuf.length buf + extra > limit then
            raise TooBig "string or blob too big"
          else
            (if !hasAny then CharBuf.pushString (buf, sep) else hasAny := true;
             CharBuf.pushString (buf, txt))
        end
    in
      {step = fn vs =>
         (case vs of
            [v] =>
              (case normVal v of
                 SqliteValue.Null => ()
               | vn => appendText (NONE, SqliteValue.toText vn))
          | [v, sepV] =>
              (case normVal v of
                 SqliteValue.Null => ()
               | vn =>
                   let
                     val sep =
                       if SqliteValue.isNull sepV then ""
                       else SqliteValue.toText sepV
                   in
                     appendText (SOME sep, SqliteValue.toText vn)
                   end)
          | _ => ()),
       final = fn () =>
         if not (!hasAny) then SqliteValue.Null
         else
           let val s = CharBuf.contents buf
           in
             checkLenLimit (ctx, String.size s);
             SqliteValue.Text s
           end}
    end

  fun minJsonArgLen (v : SqliteValue.value, isJson : bool) : int =
    case normVal v of
      SqliteValue.Null => 4
    | SqliteValue.Text s => if isJson then 1 else String.size s + 2
    | SqliteValue.Int _ => 1
    | SqliteValue.Real _ => 1
    | SqliteValue.Blob _ => 0

  fun toTaggedAggArg (v : SqliteValue.value, isJson : bool) : SqliteJson1.arg_val =
    let val vn = normVal v
    in
      if SqliteValue.isNull vn then SqliteJson1.Plain SqliteValue.Null
      else if isJson then SqliteJson1.JsonTagged vn
      else SqliteJson1.Plain vn
    end

  fun makeJsonGroupArrayAccTagged (ctx : context) : tagged_agg_acc =
    let
      val acc = SqliteJson1.groupArrayNew ()
      val minBytes = ref 2
      val count = ref 0
    in
      {step = fn vs =>
         (case vs of
            [(v, isJson)] =>
              let
                val nextMin = !minBytes + minJsonArgLen (v, isJson) + (if !count > 0 then 1 else 0)
              in
                checkLenLimit (ctx, nextMin);
                minBytes := nextMin;
                count := !count + 1;
                SqliteJson1.groupArrayStepTagged (acc, toTaggedAggArg (v, isJson))
              end
          | _ => raise BuiltinError "wrong number of arguments to function json_group_array()"),
       final = fn () => checkTextValLimit (ctx, SqliteJson1.groupArrayFinal acc)}
    end

  fun makeJsonGroupObjectAccTagged (ctx : context) : tagged_agg_acc =
    let
      val acc = SqliteJson1.groupObjectNew ()
      val minBytes = ref 2
      val count = ref 0
    in
      {step = fn vs =>
         (case vs of
            [(k, _), (v, isJson)] =>
              (case normVal k of
                 SqliteValue.Null => ()
               | SqliteValue.Blob _ => raise SqliteJson1.JsonError "json_group_object() labels must be TEXT"
               | kn =>
                   let
                     val kLen = String.size (SqliteValue.toText kn)
                     val nextMin = !minBytes + kLen + 3 + minJsonArgLen (v, isJson) + (if !count > 0 then 1 else 0)
                   in
                     checkLenLimit (ctx, nextMin);
                     minBytes := nextMin;
                     count := !count + 1;
                     SqliteJson1.groupObjectStepTagged (acc, kn, toTaggedAggArg (v, isJson))
                   end)
          | _ => raise BuiltinError "wrong number of arguments to function json_group_object()"),
       final = fn () => checkTextValLimit (ctx, SqliteJson1.groupObjectFinal acc)}
    end

  fun makeJsonGroupArrayAcc (ctx : context) : agg_acc =
    let
      val tagged = makeJsonGroupArrayAccTagged ctx
    in
      {step = fn vs => (#step tagged) (List.map (fn v => (v, false)) vs),
       final = #final tagged}
    end

  fun makeJsonGroupObjectAcc (ctx : context) : agg_acc =
    let
      val tagged = makeJsonGroupObjectAccTagged ctx
    in
      {step = fn vs => (#step tagged) (List.map (fn v => (v, false)) vs),
       final = #final tagged}
    end

  fun makeAggregate (ctx : context) (name : string) : (unit -> agg_acc) option =
    case Ascii.toLower name of
      "avg" => SOME makeAvgAcc
    | "count" => SOME makeCountAcc
    | "group_concat" => SOME (fn () => makeGroupConcatAcc ctx)
    | "string_agg" => SOME (fn () => makeGroupConcatAcc ctx)
    | "max" => SOME (fn () => makeMaxAcc SqliteValue.binaryCollation)
    | "min" => SOME (fn () => makeMinAcc SqliteValue.binaryCollation)
    | "sum" => SOME makeSumAcc
    | "total" => SOME makeTotalAcc
    | "json_group_array" => SOME (fn () => makeJsonGroupArrayAcc ctx)
    | "json_group_object" => SOME (fn () => makeJsonGroupObjectAcc ctx)
    | _ => #customAggregate ctx name

  fun makeAggregateWithSubtypes (ctx : context) (name : string) : (unit -> tagged_agg_acc) option =
    case Ascii.toLower name of
      "json_group_array" => SOME (fn () => makeJsonGroupArrayAccTagged ctx)
    | "json_group_object" => SOME (fn () => makeJsonGroupObjectAccTagged ctx)
    | _ =>
        case makeAggregate ctx name of
          SOME mk => SOME (fn () =>
            let val a = mk ()
            in {step = fn args => (#step a) (List.map #1 args), final = #final a}
            end)
        | NONE => NONE

  fun wrapDistinct (coll : SqliteValue.collation) (acc : agg_acc) : agg_acc =
    let
      val seen : SqliteValue.value list list ref = ref []
      fun sameTuple (xs : SqliteValue.value list, ys : SqliteValue.value list) : bool =
        ListPair.allEq (fn (a, b) => SqliteValue.compareWith coll (a, b) = EQUAL) (xs, ys)
      fun isDup vs = List.exists (fn prev => sameTuple (prev, vs)) (!seen)
    in
      {step = fn vs =>
         (case vs of
            [] => (#step acc) []
          | [v] =>
              let val vn = normVal v
              in
                if SqliteValue.isNull vn then ()
                else if isDup [vn] then ()
                else (seen := [vn] :: !seen; (#step acc) [vn])
              end
          | _ =>
              let val vns = List.map normVal vs
              in
                if isDup vns then ()
                else (seen := vns :: !seen; (#step acc) vns)
              end),
       final = #final acc}
    end

  fun makeAggregateConfigured (ctx : context)
                              {name : string,
                               distinct : bool,
                               collation : SqliteValue.collation option}
      : agg_acc =
    let
      val base =
        case Ascii.toLower name of
          "min" => makeMinAcc (Option.getOpt (collation, SqliteValue.binaryCollation))
        | "max" => makeMaxAcc (Option.getOpt (collation, SqliteValue.binaryCollation))
        | _ =>
            case makeAggregate ctx name of
              SOME mk => mk ()
            | NONE => raise BuiltinError ("no such aggregate function: " ^ name)
    in
      if distinct then wrapDistinct (Option.getOpt (collation, SqliteValue.binaryCollation)) base
      else base
    end

  fun makeWindow (ctx : context) (name : string) : (unit -> window_acc) option =
    #customWindow ctx name

  fun isScalarName (ctx : context) (name : string) : bool =
    case Ascii.toLower name of
      "abs" => true | "changes" => true | "char" => true | "coalesce" => true
    | "concat" => true | "concat_ws" => true | "format" => true | "printf" => true
    | "glob" => true | "hex" => true | "unhex" => true | "ifnull" => true | "iif" => true
    | "instr" => true | "length" => true | "octet_length" => true | "like" => true
    | "likelihood" => true | "likely" => true | "unlikely" => true
    | "lower" => true | "upper" => true | "ltrim" => true | "rtrim" => true | "trim" => true
    | "max" => true | "min" => true | "nullif" => true | "quote" => true
    | "random" => true | "randomblob" => true | "replace" => true | "round" => true
    | "sign" => true | "substr" => true | "substring" => true | "total_changes" => true
    | "typeof" => true | "unicode" => true | "zeroblob" => true
    | "last_insert_rowid" => true | "sqlite_version" => true | "sqlite_source_id" => true
    | "date" => true | "time" => true | "datetime" => true | "julianday" => true
    | "unixepoch" => true | "strftime" => true | "timediff" => true
    | "acos" => true | "asin" => true | "atan" => true | "atan2" => true
    | "acosh" => true | "asinh" => true | "atanh" => true
    | "ceil" => true | "ceiling" => true | "cos" => true | "cosh" => true
    | "degrees" => true | "exp" => true | "floor" => true
    | "ln" => true | "log" => true | "log2" => true | "log10" => true
    | "mod" => true | "pi" => true | "pow" => true | "power" => true | "radians" => true
    | "sin" => true | "sinh" => true | "sqrt" => true | "tan" => true | "tanh" => true
    | "trunc" => true
    | "json" => true | "json_array" => true | "json_array_length" => true
    | "json_error_position" => true | "json_extract" => true | "json_insert" => true
    | "json_object" => true | "json_patch" => true | "json_remove" => true
    | "json_replace" => true | "json_set" => true | "json_type" => true
    | "json_valid" => true | "json_quote" => true
    | _ => Option.isSome (#customScalar ctx name)

end
