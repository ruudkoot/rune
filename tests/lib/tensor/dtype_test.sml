(* libraries: test/unit rational binary tensor *)
(* Black-box acceptance tests for TensorError, TensorDtype (Float16, BFloat16
   exhaustive 65,536-pattern verification, double-rounding-free binary64->16bit,
   all 17 built-in dtypes, NEP-50 promoteId & canSafeCast matrix, and generative
   prism IDs for custom boxed/ring/field witnesses). *)
structure TensorDtypeTests =
struct
  structure E = TensorError
  structure L = TensorLimits
  structure D = TensorDtype
  structure F16 = D.Float16
  structure BF16 = D.BFloat16
  structure Q = Rational

  val check = Expect.that

  fun f64SignBit (x : real) : int =
    let
      val v = BinaryFloat.encodeF64 (Binary.LittleEndian, x)
      val b7 = Word8Vector.sub (v, 7)
    in
      if Word8.andb (b7, 0wx80) <> 0w0 then 1 else 0
    end

  fun testTensorError () =
    let
      val allCodes = [
        E.InvalidShape, E.InvalidStride, E.InvalidAxis, E.ShapeMismatch,
        E.BroadcastError, E.DtypeMismatch, E.UnsupportedDtype, E.OutOfBounds,
        E.NonContiguous, E.NonFiniteInput, E.SingularMatrix,
        E.NotPositiveDefinite, E.NotSymmetric, E.ConvergenceFailure,
        E.InvalidEinsum, E.InvalidFormat, E.LimitExceeded, E.BackendFailure
      ]
      val names = List.map E.codeToString allCodes
      fun allDistinct [] = true
        | allDistinct (x :: xs) =
            not (List.exists (fn y => y = x) xs) andalso allDistinct xs
      val lim = E.defaultLimits
    in
      Expect.eq Int.toString ("18 error_code variants", 18, fn () => List.length allCodes);
      check ("codeToString non-empty", List.all (fn s => String.size s > 0) names);
      check ("codeToString all distinct", allDistinct names);
      List.app (fn c =>
        let
          val cname = E.codeToString c
          val msg = "sample failure for " ^ cname
          val formatted = E.format {code = c, message = msg}
        in
          Expect.eq (fn s => s) ("format " ^ cname, "[" ^ cname ^ "] " ^ msg, fn () => formatted);
          Expect.raises ("fail raises " ^ cname,
            fn E.Error {code, message} => code = c andalso message = msg
             | _ => false,
            fn () => E.fail (c, msg));
          Expect.raises ("TensorError alias matches " ^ cname,
            fn E.TensorError {code, message} => code = c andalso message = msg
             | _ => false,
            fn () => E.fail (c, msg))
        end) allCodes;
      check ("defaultLimits positive",
        #maxRank lim > 0
        andalso IntInf.> (#maxElements lim, 0)
        andalso IntInf.> (#maxBytes lim, 0)
        andalso #maxHeaderBytes lim > 0
        andalso #maxEntries lim > 0
        andalso #maxEinsumOperands lim > 0
        andalso #maxLapackIter lim > 0);
      let
        val dLim = L.default
        val sLim = L.strict
        val uLim = L.unlimited
        val badLims : L.t list = [
          {maxRank = 0, maxElements = IntInf.fromInt 1, maxBytes = IntInf.fromInt 1, maxHeaderBytes = 1, maxEntries = 1, maxEinsumOperands = 1, maxLapackIter = 1},
          {maxRank = 1, maxElements = IntInf.fromInt 0, maxBytes = IntInf.fromInt 1, maxHeaderBytes = 1, maxEntries = 1, maxEinsumOperands = 1, maxLapackIter = 1},
          {maxRank = 1, maxElements = IntInf.fromInt 1, maxBytes = IntInf.fromInt ~1, maxHeaderBytes = 1, maxEntries = 1, maxEinsumOperands = 1, maxLapackIter = 1},
          {maxRank = 1, maxElements = IntInf.fromInt 1, maxBytes = IntInf.fromInt 1, maxHeaderBytes = 0, maxEntries = 1, maxEinsumOperands = 1, maxLapackIter = 1},
          {maxRank = 1, maxElements = IntInf.fromInt 1, maxBytes = IntInf.fromInt 1, maxHeaderBytes = 1, maxEntries = ~2, maxEinsumOperands = 1, maxLapackIter = 1},
          {maxRank = 1, maxElements = IntInf.fromInt 1, maxBytes = IntInf.fromInt 1, maxHeaderBytes = 1, maxEntries = 1, maxEinsumOperands = 0, maxLapackIter = 1},
          {maxRank = 1, maxElements = IntInf.fromInt 1, maxBytes = IntInf.fromInt 1, maxHeaderBytes = 1, maxEntries = 1, maxEinsumOperands = 1, maxLapackIter = ~1}
        ]
      in
        L.validate dLim;
        L.validate sLim;
        L.validate uLim;
        check ("TensorLimits ordering unlimited >= default >= strict > 0",
          #maxRank uLim >= #maxRank dLim andalso #maxRank dLim >= #maxRank sLim andalso #maxRank sLim > 0
          andalso IntInf.>= (#maxElements uLim, #maxElements dLim)
          andalso IntInf.>= (#maxElements dLim, #maxElements sLim)
          andalso IntInf.> (#maxElements sLim, IntInf.fromInt 0)
          andalso IntInf.>= (#maxBytes uLim, #maxBytes dLim)
          andalso IntInf.>= (#maxBytes dLim, #maxBytes sLim)
          andalso IntInf.> (#maxBytes sLim, IntInf.fromInt 0));
        List.app (fn bl =>
          Expect.raises ("TensorLimits.validate rejects non-positive",
            fn E.Error {code = E.LimitExceeded, ...} => true | _ => false,
            fn () => L.validate bl)) badLims
      end
    end

  fun testFloat16Exhaustive () =
    let
      fun pow2 (e : int) : real = Math.pow (2.0, Real.fromInt e)
      fun loop w =
        if w >= 65536 then ()
        else
          let
            val w16 = Word16.fromInt w
            val x = F16.fromBits w16
            val sign = Word.toInt (Word.>> (Word.fromInt w, 0w15))
            val exp16 = Word.toInt (Word.andb (Word.>> (Word.fromInt w, 0w10), 0wx1F))
            val frac16 = Word.toInt (Word.andb (Word.fromInt w, 0wx03FF))
            val expectedNan = exp16 = 31 andalso frac16 <> 0
            val expectedFinite = exp16 <> 31
            val r = F16.toReal x
            val r32 = F16.toReal32 x
          in
            if F16.toBits x <> w16 then
              Expect.fail ("Float16 toBits mismatch at " ^ Int.toString w)
            else ();
            if F16.isNan x <> expectedNan then
              Expect.fail ("Float16 isNan mismatch at " ^ Int.toString w)
            else ();
            if F16.isFinite x <> expectedFinite then
              Expect.fail ("Float16 isFinite mismatch at " ^ Int.toString w)
            else ();
            if expectedNan then
              (if not (Real.isNan r) then
                 Expect.fail ("Float16 NaN toReal not NaN at " ^ Int.toString w)
               else ();
               let
                 val rt = F16.fromReal r
                 val rtBits = F16.toBits rt
               in
                 if not (F16.isNan rt) orelse Word16.andb (rtBits, 0wx0200) = 0w0 then
                   Expect.fail ("Float16 NaN round-trip lost NaN/quiet bit at " ^ Int.toString w)
                 else ()
               end)
            else if exp16 = 31 then
              (if Real.isFinite r orelse Real.isNan r then
                 Expect.fail ("Float16 Inf not inf at " ^ Int.toString w)
               else if (sign = 1 andalso r > 0.0) orelse (sign = 0 andalso r < 0.0) then
                 Expect.fail ("Float16 Inf wrong sign at " ^ Int.toString w)
               else if F16.toBits (F16.fromReal r) <> w16 then
                 Expect.fail ("Float16 Inf round-trip mismatch at " ^ Int.toString w)
               else ();
               if F16.toBits (F16.fromReal32 r32) <> w16 then
                 Expect.fail ("Float16 Inf f32 round-trip mismatch at " ^ Int.toString w)
               else ())
            else if exp16 = 0 andalso frac16 = 0 then
              (if not (Real.== (r, 0.0)) orelse f64SignBit r <> sign then
                 Expect.fail ("Float16 signed zero mismatch at " ^ Int.toString w)
               else if F16.toBits (F16.fromReal r) <> w16 then
                 Expect.fail ("Float16 signed zero round-trip mismatch at " ^ Int.toString w)
               else ();
               if F16.toBits (F16.fromReal32 r32) <> w16 then
                 Expect.fail ("Float16 signed zero f32 round-trip mismatch at " ^ Int.toString w)
               else ())
            else
              let
                val sgn = if sign = 1 then ~1.0 else 1.0
                val expected =
                  if exp16 = 0 then sgn * pow2 ~24 * Real.fromInt frac16
                  else sgn * pow2 (exp16 - 25) * Real.fromInt (1024 + frac16)
              in
                if not (Real.== (r, expected)) then
                  Expect.fail ("Float16 toReal mismatch at " ^ Int.toString w
                    ^ ": expected " ^ Real.toString expected ^ ", got " ^ Real.toString r)
                else if F16.toBits (F16.fromReal r) <> w16 then
                  Expect.fail ("Float16 fromReal(toReal) mismatch at " ^ Int.toString w)
                else if F16.toBits (F16.fromReal32 r32) <> w16 then
                  Expect.fail ("Float16 fromReal32(toReal32) mismatch at " ^ Int.toString w)
                else ()
              end;
            loop (w + 1)
          end
    in
      loop 0;
      check ("Float16 zero/one constants",
        F16.toBits F16.zero = 0w0 andalso F16.toBits F16.one = 0wx3C00
        andalso Real.== (F16.toReal F16.zero, 0.0)
        andalso Real.== (F16.toReal F16.one, 1.0));
      (* Double-rounding-free and tie-to-even boundaries for Float16:
         Around 1.0 (0x3C00) and 1.0 + 2^-10 (0x3C01):
         - Exact midpoint 1.0 + 2^-11 -> ties to even 0x3C00
         - Strictly above midpoint 1.0 + 2^-11 + 2^-52 -> rounds to 0x3C01
         - Midpoint between 0x3C01 (odd) and 0x3C02 (even) is 1.0 + 2^-10 + 2^-11.
           Value v = 1.0 + 2^-10 + 2^-11 - 2^-26 rounds in f32 (ulp 2^-23) UP to
           exact midpoint 1.0 + 2^-10 + 2^-11, so f64->f32->f16 would double-round
           to 0x3C02, whereas single-step f64->f16 MUST round to 0x3C01. *)
      Expect.eq Word16.toString ("F16 tie-to-even 1.0 + 2^-11", 0wx3C00,
        fn () => F16.toBits (F16.fromReal (1.0 + pow2 ~11)));
      Expect.eq Word16.toString ("F16 above midpoint 1.0 + 2^-11 + 2^-52", 0wx3C01,
        fn () => F16.toBits (F16.fromReal (1.0 + pow2 ~11 + pow2 ~52)));
      Expect.eq Word16.toString ("F16 tie-to-even odd->even 1.0 + 3*2^-11", 0wx3C02,
        fn () => F16.toBits (F16.fromReal (1.0 + 3.0 * pow2 ~11)));
      Expect.eq Word16.toString ("F16 double-rounding-free below odd/even midpoint", 0wx3C01,
        fn () => F16.toBits (F16.fromReal (1.0 + pow2 ~10 + pow2 ~11 - pow2 ~26)));
      (* Subnormal tie-to-even boundaries: min subnormal is 2^-24 (0x0001).
         Midpoint 2^-25 -> even 0x0000; 2^-25 + 2^-52 -> 0x0001;
         3 * 2^-25 -> even 0x0002; 3 * 2^-25 - 2^-40 -> 0x0001. *)
      Expect.eq Word16.toString ("F16 subnormal tie 2^-25 -> 0", 0wx0000,
        fn () => F16.toBits (F16.fromReal (pow2 ~25)));
      Expect.eq Word16.toString ("F16 subnormal above 2^-25 -> 0x0001", 0wx0001,
        fn () => F16.toBits (F16.fromReal (pow2 ~25 * (1.0 + pow2 ~20))));
      Expect.eq Word16.toString ("F16 subnormal tie 3*2^-25 -> 0x0002", 0wx0002,
        fn () => F16.toBits (F16.fromReal (3.0 * pow2 ~25)));
      Expect.eq Word16.toString ("F16 subnormal double-rounding-free below 3*2^-25", 0wx0001,
        fn () => F16.toBits (F16.fromReal (3.0 * pow2 ~25 - pow2 ~40)));
      (* Overflow boundary: 65504.0 is max finite (0x7BFF); 65519.999 rounds down;
         65520.0 (midpoint between 65504 and 65536) rounds to +inf (0x7C00). *)
      Expect.eq Word16.toString ("F16 max finite 65504", 0wx7BFF,
        fn () => F16.toBits (F16.fromReal 65504.0));
      Expect.eq Word16.toString ("F16 just below overflow midpoint", 0wx7BFF,
        fn () => F16.toBits (F16.fromReal (65520.0 - pow2 ~20)));
      Expect.eq Word16.toString ("F16 overflow midpoint -> +inf", 0wx7C00,
        fn () => F16.toBits (F16.fromReal 65520.0))
    end

  fun testBFloat16Exhaustive () =
    let
      fun pow2 (e : int) : real = Math.pow (2.0, Real.fromInt e)
      fun loop w =
        if w >= 65536 then ()
        else
          let
            val w16 = Word16.fromInt w
            val x = BF16.fromBits w16
            val sign = Word.toInt (Word.>> (Word.fromInt w, 0w15))
            val exp8 = Word.toInt (Word.andb (Word.>> (Word.fromInt w, 0w7), 0wxFF))
            val frac7 = Word.toInt (Word.andb (Word.fromInt w, 0wx007F))
            val expectedNan = exp8 = 255 andalso frac7 <> 0
            val expectedFinite = exp8 <> 255
            val r = BF16.toReal x
            val r32 = BF16.toReal32 x
          in
            if BF16.toBits x <> w16 then
              Expect.fail ("BFloat16 toBits mismatch at " ^ Int.toString w)
            else ();
            if BF16.isNan x <> expectedNan then
              Expect.fail ("BFloat16 isNan mismatch at " ^ Int.toString w)
            else ();
            if BF16.isFinite x <> expectedFinite then
              Expect.fail ("BFloat16 isFinite mismatch at " ^ Int.toString w)
            else ();
            if expectedNan then
              (if not (Real.isNan r) then
                 Expect.fail ("BFloat16 NaN toReal not NaN at " ^ Int.toString w)
               else ();
               let
                 val rt = BF16.fromReal r
                 val rtBits = BF16.toBits rt
               in
                 if not (BF16.isNan rt) orelse Word16.andb (rtBits, 0wx0040) = 0w0 then
                   Expect.fail ("BFloat16 NaN round-trip lost NaN/quiet bit at " ^ Int.toString w)
                 else ()
               end)
            else if exp8 = 255 then
              (if Real.isFinite r orelse Real.isNan r then
                 Expect.fail ("BFloat16 Inf not inf at " ^ Int.toString w)
               else if (sign = 1 andalso r > 0.0) orelse (sign = 0 andalso r < 0.0) then
                 Expect.fail ("BFloat16 Inf wrong sign at " ^ Int.toString w)
               else if BF16.toBits (BF16.fromReal r) <> w16 then
                 Expect.fail ("BFloat16 Inf round-trip mismatch at " ^ Int.toString w)
               else ();
               if BF16.toBits (BF16.fromReal32 r32) <> w16 then
                 Expect.fail ("BFloat16 Inf f32 round-trip mismatch at " ^ Int.toString w)
               else ())
            else if exp8 = 0 andalso frac7 = 0 then
              (if not (Real.== (r, 0.0)) orelse f64SignBit r <> sign then
                 Expect.fail ("BFloat16 signed zero mismatch at " ^ Int.toString w)
               else if BF16.toBits (BF16.fromReal r) <> w16 then
                 Expect.fail ("BFloat16 signed zero round-trip mismatch at " ^ Int.toString w)
               else ();
               if BF16.toBits (BF16.fromReal32 r32) <> w16 then
                 Expect.fail ("BFloat16 signed zero f32 round-trip mismatch at " ^ Int.toString w)
               else ())
            else
              let
                val sgn = if sign = 1 then ~1.0 else 1.0
                val expected =
                  if exp8 = 0 then sgn * pow2 ~133 * Real.fromInt frac7
                  else sgn * pow2 (exp8 - 134) * Real.fromInt (128 + frac7)
              in
                if not (Real.== (r, expected)) then
                  Expect.fail ("BFloat16 toReal mismatch at " ^ Int.toString w
                    ^ ": expected " ^ Real.toString expected ^ ", got " ^ Real.toString r)
                else if BF16.toBits (BF16.fromReal r) <> w16 then
                  Expect.fail ("BFloat16 fromReal(toReal) mismatch at " ^ Int.toString w)
                else if BF16.toBits (BF16.fromReal32 r32) <> w16 then
                  Expect.fail ("BFloat16 fromReal32(toReal32) mismatch at " ^ Int.toString w)
                else ()
              end;
            loop (w + 1)
          end
    in
      loop 0;
      check ("BFloat16 zero/one constants",
        BF16.toBits BF16.zero = 0w0 andalso BF16.toBits BF16.one = 0wx3F80
        andalso Real.== (BF16.toReal BF16.zero, 0.0)
        andalso Real.== (BF16.toReal BF16.one, 1.0));
      (* Double-rounding-free and tie-to-even boundaries for BFloat16:
         Around 1.0 (0x3F80) and 1.0 + 2^-7 (0x3F81):
         - Exact midpoint 1.0 + 2^-8 -> ties to even 0x3F80
         - Strictly above midpoint 1.0 + 2^-8 + 2^-52 -> 0x3F81
         - Midpoint between 0x3F81 and 0x3F82 is 1.0 + 2^-7 + 2^-8.
           1.0 + 2^-7 + 2^-8 - 2^-26 rounds in f32 UP to midpoint, so f64->f32->bf16
           would double-round to 0x3F82; direct f64->bf16 MUST stay 0x3F81. *)
      Expect.eq Word16.toString ("BF16 tie-to-even 1.0 + 2^-8", 0wx3F80,
        fn () => BF16.toBits (BF16.fromReal (1.0 + pow2 ~8)));
      Expect.eq Word16.toString ("BF16 above midpoint 1.0 + 2^-8 + 2^-52", 0wx3F81,
        fn () => BF16.toBits (BF16.fromReal (1.0 + pow2 ~8 + pow2 ~52)));
      Expect.eq Word16.toString ("BF16 tie-to-even odd->even 1.0 + 3*2^-8", 0wx3F82,
        fn () => BF16.toBits (BF16.fromReal (1.0 + 3.0 * pow2 ~8)));
      Expect.eq Word16.toString ("BF16 double-rounding-free below odd/even midpoint", 0wx3F81,
        fn () => BF16.toBits (BF16.fromReal (1.0 + pow2 ~7 + pow2 ~8 - pow2 ~26)));
      (* Subnormal BF16 tie-to-even *)
      Expect.eq Word16.toString ("BF16 subnormal tie 2^-134 -> 0", 0wx0000,
        fn () => BF16.toBits (BF16.fromReal (pow2 ~134)));
      Expect.eq Word16.toString ("BF16 subnormal tie 3*2^-134 -> 0x0002", 0wx0002,
        fn () => BF16.toBits (BF16.fromReal (3.0 * pow2 ~134)));
      Expect.eq Word16.toString ("BF16 subnormal double-rounding-free below 3*2^-134", 0wx0001,
        fn () => BF16.toBits (BF16.fromReal (3.0 * pow2 ~134 - pow2 ~145)))
    end

  fun testDtypeMetadataAndTraits () =
    let
      val builtins = [
        (D.F64, SOME 8), (D.F32, SOME 4), (D.F16, SOME 2), (D.BF16, SOME 2),
        (D.C128, SOME 16), (D.C64, SOME 8),
        (D.I64, SOME 8), (D.I32, SOME 4), (D.I16, SOME 2), (D.I8, SOME 1),
        (D.U64, SOME 8), (D.U32, SOME 4), (D.U16, SOME 2), (D.U8, SOME 1),
        (D.Bool, SOME 1), (D.IntInf, NONE), (D.Rational, NONE)
      ]
      fun checkPredicates (did, szOpt) =
        let
          val nm = D.idName did
          val flt = D.isFloat did
          val cpx = D.isComplex did
          val sint = D.isSignedInt did
          val uint = D.isUnsignedInt did
          val isint = D.isInt did
          val isb = D.isBool did
          val isex = D.isExact did
          val isub = D.isUnboxed did
        in
          check ("idName non-empty " ^ nm, String.size nm > 0);
          check ("itemSize " ^ nm, D.itemSize did = szOpt);
          check ("isInt = isSignedInt orelse isUnsignedInt " ^ nm, isint = (sint orelse uint));
          check ("partition of categories " ^ nm,
            (if flt then 1 else 0) + (if cpx then 1 else 0)
            + (if isint then 1 else 0) + (if isb then 1 else 0)
            + (if did = D.Rational then 1 else 0) = 1);
          check ("isExact " ^ nm, isex = (did = D.IntInf orelse did = D.Rational));
          check ("isUnboxed " ^ nm, isub = Option.isSome szOpt)
        end
    in
      Expect.eq Int.toString ("17 built-in dtypes", 17, fn () => List.length builtins);
      List.app checkPredicates builtins;
      check ("witness ids match",
        D.id D.f64 = D.F64 andalso D.id D.f32 = D.F32 andalso D.id D.f16 = D.F16
        andalso D.id D.bf16 = D.BF16 andalso D.id D.c128 = D.C128 andalso D.id D.c64 = D.C64
        andalso D.id D.i64 = D.I64 andalso D.id D.i32 = D.I32 andalso D.id D.i16 = D.I16
        andalso D.id D.i8 = D.I8 andalso D.id D.u64 = D.U64 andalso D.id D.u32 = D.U32
        andalso D.id D.u16 = D.U16 andalso D.id D.u8 = D.U8 andalso D.id D.bool = D.Bool
        andalso D.id D.intInf = D.IntInf andalso D.id D.rational = D.Rational);
      check ("ringOps/fieldOps/ordOps availability",
        Option.isSome (D.ringOps D.f64) andalso Option.isSome (D.fieldOps D.f64)
        andalso Option.isSome (D.ordOps D.f64)
        andalso Option.isSome (D.ringOps D.c128) andalso Option.isSome (D.fieldOps D.c128)
        andalso not (Option.isSome (D.ordOps D.c128))
        andalso Option.isSome (D.ringOps D.i64) andalso not (Option.isSome (D.fieldOps D.i64))
        andalso Option.isSome (D.ordOps D.i64)
        andalso Option.isSome (D.ringOps D.rational) andalso Option.isSome (D.fieldOps D.rational)
        andalso Option.isSome (D.ordOps D.rational));
      check ("zeroOf/formatElem",
        Real.== (D.zeroOf D.f64, 0.0)
        andalso D.zeroOf D.bool = false
        andalso D.zeroOf D.rational = Q.zero
        andalso String.size (D.formatElem D.f64 1.5) > 0
        andalso String.size (D.formatElem D.c128 {re = 1.0, im = ~2.0}) > 0)
    end

  fun testNep50AndSafeCastMatrix () =
    let
      val allIds = [
        D.Bool, D.U8, D.U16, D.U32, D.U64, D.I8, D.I16, D.I32, D.I64,
        D.F16, D.BF16, D.F32, D.F64, D.C64, D.C128, D.IntInf, D.Rational
      ]
      fun expectedPromote (a, b) =
        if a = b then SOME a else D.promoteId (a, b)
    in
      (* Symmetry and reflexivity across all 17x17 = 289 pairs *)
      List.app (fn a =>
        (check ("promoteId reflexive " ^ D.idName a, D.promoteId (a, a) = SOME a);
         check ("canSafeCast reflexive " ^ D.idName a, D.canSafeCast (a, a));
         List.app (fn b =>
           let
             val pab = D.promoteId (a, b)
             val pba = D.promoteId (b, a)
           in
             check ("promoteId symmetric " ^ D.idName a ^ "," ^ D.idName b, pab = pba);
             let val _ = expectedPromote (a, b) in () end
           end) allIds)) allIds;
      (* Key NEP-50 lattice cases *)
      check ("F16 + BF16 -> F32", D.promoteId (D.F16, D.BF16) = SOME D.F32);
      check ("F16 + F32 -> F32", D.promoteId (D.F16, D.F32) = SOME D.F32);
      check ("BF16 + F32 -> F32", D.promoteId (D.BF16, D.F32) = SOME D.F32);
      check ("F32 + F64 -> F64", D.promoteId (D.F32, D.F64) = SOME D.F64);
      check ("F32 + C64 -> C64", D.promoteId (D.F32, D.C64) = SOME D.C64);
      check ("F64 + C64 -> C128", D.promoteId (D.F64, D.C64) = SOME D.C128);
      check ("C64 + C128 -> C128", D.promoteId (D.C64, D.C128) = SOME D.C128);
      check ("I8 + U8 -> I16", D.promoteId (D.I8, D.U8) = SOME D.I16);
      check ("I16 + U16 -> I32", D.promoteId (D.I16, D.U16) = SOME D.I32);
      check ("I32 + U32 -> I64", D.promoteId (D.I32, D.U32) = SOME D.I64);
      check ("I64 + U64 -> F64 or IntInf",
        case D.promoteId (D.I64, D.U64) of
          SOME D.F64 => true | SOME D.IntInf => true | _ => false);
      check ("I32 + F32 -> F64", D.promoteId (D.I32, D.F32) = SOME D.F64);
      check ("I16 + F16 -> F32", D.promoteId (D.I16, D.F16) = SOME D.F32);
      check ("IntInf + Rational -> Rational", D.promoteId (D.IntInf, D.Rational) = SOME D.Rational);
      check ("Bool + U8 -> U8", D.promoteId (D.Bool, D.U8) = SOME D.U8);
      check ("Bool + F16 -> F16", D.promoteId (D.Bool, D.F16) = SOME D.F16);
      (* Safe-cast matrix key assertions *)
      check ("canSafeCast F16 -> F32 -> F64 -> C128",
        D.canSafeCast (D.F16, D.F32) andalso D.canSafeCast (D.F32, D.F64)
        andalso D.canSafeCast (D.F64, D.C128) andalso not (D.canSafeCast (D.F64, D.F32)));
      check ("canSafeCast BF16 -> F32 but not F16 <-> BF16",
        D.canSafeCast (D.BF16, D.F32) andalso not (D.canSafeCast (D.BF16, D.F16))
        andalso not (D.canSafeCast (D.F16, D.BF16)));
      check ("canSafeCast I8->I16->I32->I64->IntInf->Rational",
        D.canSafeCast (D.I8, D.I16) andalso D.canSafeCast (D.I16, D.I32)
        andalso D.canSafeCast (D.I32, D.I64) andalso D.canSafeCast (D.I64, D.IntInf)
        andalso D.canSafeCast (D.IntInf, D.Rational) andalso not (D.canSafeCast (D.I32, D.F32)));
      check ("canSafeCast I16 -> F32 and I8 -> F16",
        D.canSafeCast (D.I16, D.F32) andalso D.canSafeCast (D.I8, D.F16))
    end

  fun mkGf7 (tag : string) : int D.dtype =
    let
      fun norm x = let val r = x mod 7 in if r < 0 then r + 7 else r end
      fun inv x =
        let
          val a = norm x
          fun find k = if k >= 7 then raise Div else if (a * k) mod 7 = 1 then k else find (k + 1)
        in
          find 1
        end
      val rops : int D.ring_ops = {
        zero = 0,
        one = 1,
        add = fn (a, b) => norm (a + b),
        sub = fn (a, b) => norm (a - b),
        mul = fn (a, b) => norm (a * b),
        neg = fn a => norm (~a),
        eq = fn (a, b) => norm a = norm b,
        toString = Int.toString
      }
    in
      D.exactField (tag, {
        ring = rops,
        div = fn (a, b) => norm (a * inv b),
        inv = inv,
        isZero = fn a => norm a = 0,
        abs = NONE
      })
    end

  fun testGenerativeBoxedPrisms () =
    let
      val gfA = mkGf7 "GF(7)"
      val gfB = mkGf7 "GF(7)"
      val approxField = D.field ("ApproxBall", {
        ring = {
          zero = 0.0, one = 1.0,
          add = Real.+, sub = Real.-, mul = Real.*, neg = Real.~,
          eq = Real.==, toString = Real.toString
        },
        div = Real./,
        inv = fn x => 1.0 / x,
        isZero = fn x => Real.== (x, 0.0),
        abs = SOME Real.abs
      })
      val ring1 = D.ring ("Z/5Z", {
        zero = 0, one = 1,
        add = fn (a, b) => (a + b) mod 5,
        sub = fn (a, b) => (a - b + 5) mod 5,
        mul = fn (a, b) => (a * b) mod 5,
        neg = fn a => (5 - (a mod 5)) mod 5,
        eq = fn (a, b) => (a mod 5) = (b mod 5),
        toString = Int.toString
      })
      val exactRing1 = D.exactRing ("Z/5Z-exact", {
        zero = 0, one = 1,
        add = fn (a, b) => (a + b) mod 5,
        sub = fn (a, b) => (a - b + 5) mod 5,
        mul = fn (a, b) => (a * b) mod 5,
        neg = fn a => (5 - (a mod 5)) mod 5,
        eq = fn (a, b) => (a mod 5) = (b mod 5),
        toString = Int.toString
      })
      val box1 = D.boxed {
        name = "TagOnly", zero = "nil", exact = false,
        ring = NONE, field = NONE,
        ord = SOME {compare = String.compare, eq = op=, toString = fn s => s},
        toString = fn s => s
      }
      val boxExact = D.boxed {
        name = "ExactTag", zero = "nil", exact = true,
        ring = NONE, field = NONE,
        ord = SOME {compare = String.compare, eq = op=, toString = fn s => s},
        toString = fn s => s
      }
      val idA = D.id gfA
      val idB = D.id gfB
      val idR = D.id ring1
      val idBox = D.id box1
    in
      check ("Boxed id distinct across separate field() calls", idA <> idB);
      check ("Boxed id distinct across ring/boxed", idA <> idR andalso idR <> idBox);
      check ("isExact respects built-in exacts and boxed exact flag (B26)",
        D.isExact D.IntInf
        andalso D.isExact D.Rational
        andalso D.isExact idA
        andalso D.isExact (D.id exactRing1)
        andalso D.isExact (D.id boxExact)
        andalso not (D.isExact D.F64)
        andalso not (D.isExact (D.id approxField))
        andalso not (D.isExact idR)
        andalso not (D.isExact idBox));
      check ("Boxed exactField isExact and not isUnboxed",
        D.isExact idA andalso not (D.isUnboxed idA) andalso D.itemSize idA = NONE);
      check ("Boxed promoteId same vs different",
        D.promoteId (idA, idA) = SOME idA
        andalso D.promoteId (idA, idB) = NONE
        andalso D.promoteId (idA, D.F64) = NONE);
      check ("Boxed canSafeCast same vs different",
        D.canSafeCast (idA, idA) andalso not (D.canSafeCast (idA, idB)));
      check ("Boxed traits present/absent as constructed",
        Option.isSome (D.fieldOps gfA) andalso Option.isSome (D.ringOps gfA)
        andalso not (Option.isSome (D.ordOps gfA))
        andalso Option.isSome (D.ringOps ring1) andalso not (Option.isSome (D.fieldOps ring1))
        andalso Option.isSome (D.ordOps box1) andalso not (Option.isSome (D.ringOps box1)))
    end

  fun testDtypeEdgeCases () =
    let
      val c128Div = #div (Option.valOf (D.fieldOps D.c128))
      val c64Div = #div (Option.valOf (D.fieldOps D.c64))
      val f16Neg = #neg (Option.valOf (D.ringOps D.f16))
      val bf16Neg = #neg (Option.valOf (D.ringOps D.bf16))
      fun r32 x = Real32.fromLarge IEEEReal.TO_NEAREST x

      (* Complex division extreme-scale overflow/underflow & infinite denominator *)
      val qHuge = c128Div ({re = 1.0e308, im = 1.0e308}, {re = 1.0e308, im = 1.0e308})
      val qTiny = c128Div ({re = 1.0e~308, im = 1.0e~308}, {re = 1.0e~308, im = 1.0e~308})
      val qInfDen = c128Div ({re = 1.0, im = 2.0}, {re = Real.posInf, im = Real.posInf})
      val qZeroDen = c128Div ({re = 1.0, im = 0.0}, {re = 0.0, im = 0.0})
      val q64Huge = c64Div ({re = r32 1.0e38, im = r32 1.0e38}, {re = r32 1.0e38, im = r32 1.0e38})

      (* Float16 / BFloat16 sign-bit negation preserves -0.0 and NaN *)
      val negF16Zero = f16Neg F16.zero
      val negF16Nan = f16Neg (F16.fromBits 0wx7E01)
      val negBF16Zero = bf16Neg BF16.zero
      val negBF16Nan = bf16Neg (BF16.fromBits 0wx7FC1)

      (* Two's complement wrapping casts matching NumPy/PyTorch astype *)
      val u8ToI8 = Tensor.cast D.i8 (Tensor.fromList D.u8 ([2], [0w255, 0w128]))
      val i8ToU8 = Tensor.cast D.u8 (Tensor.fromList D.i8 ([2], [Int8.fromInt ~1, Int8.fromInt ~128]))
      val i32ToI8 = Tensor.cast D.i8 (Tensor.fromList D.i32 ([3], List.map Int32.fromInt [256, ~129, 128]))
      val f64ToI8 = Tensor.cast D.i8 (Tensor.fromList D.f64 ([2], [256.0, ~129.0]))

      val nan = Real.posInf - Real.posInf
      fun isNonFin (E.TensorError {code = E.NonFiniteInput, ...}) = true | isNonFin _ = false
    in
      check ("c128Div huge/tiny scaling avoids overflow/underflow",
        Real.abs (#re qHuge - 1.0) <= 1.0e~14 andalso Real.abs (#im qHuge) <= 1.0e~14
        andalso Real.abs (#re qTiny - 1.0) <= 1.0e~14 andalso Real.abs (#im qTiny) <= 1.0e~14);
      check ("c128Div finite / (inf + inf*i) = 0 + 0i and zero den non-finite",
        Real.== (#re qInfDen, 0.0) andalso Real.== (#im qInfDen, 0.0)
        andalso not (Real.isFinite (#re qZeroDen)));
      check ("c64Div huge scaling avoids overflow",
        Real.abs (Real32.toLarge (#re q64Huge) - 1.0) <= 1.0e~6
        andalso Real.abs (Real32.toLarge (#im q64Huge)) <= 1.0e~6);
      check ("f16/bf16 ring neg flips sign bit cleanly on 0 and NaN",
        F16.toBits negF16Zero = 0wx8000
        andalso F16.isNan negF16Nan
        andalso BF16.toBits negBF16Zero = 0wx8000
        andalso BF16.isNan negBF16Nan);
      check ("two's complement wrapping int casts",
        Tensor.toList u8ToI8 = [Int8.fromInt ~1, Int8.fromInt ~128]
        andalso Tensor.toList i8ToU8 = [0w255, 0w128]
        andalso Tensor.toList i32ToI8 = [Int8.fromInt 0, Int8.fromInt 127, Int8.fromInt ~128]
        andalso Tensor.toList f64ToI8 = [Int8.fromInt 0, Int8.fromInt 127]);
      Expect.raises ("cast NaN to i64 raises NonFiniteInput", isNonFin,
        fn () => Tensor.cast D.i64 (Tensor.scalar D.f64 nan));
      Expect.raises ("cast +Inf to i32 raises NonFiniteInput", isNonFin,
        fn () => Tensor.cast D.i32 (Tensor.scalar D.f64 Real.posInf));
      Expect.raises ("cast -Inf to intInf raises NonFiniteInput", isNonFin,
        fn () => Tensor.cast D.intInf (Tensor.scalar D.f64 Real.negInf))
    end

  val tests =
    Test.describe "tensor/dtype"
      [Test.it "tensor-error" testTensorError,
       Test.it "float16-exhaustive-65536" testFloat16Exhaustive,
       Test.it "bfloat16-exhaustive-65536" testBFloat16Exhaustive,
       Test.it "dtype-metadata-traits" testDtypeMetadataAndTraits,
       Test.it "nep50-and-safe-cast-matrix" testNep50AndSafeCastMatrix,
       Test.it "generative-boxed-prisms" testGenerativeBoxedPrisms,
       Test.it "dtype-edge-cases" testDtypeEdgeCases]
end

structure TensorDtypeTestsMain =
  Main (struct val name = "tensor/dtype" val tests = TensorDtypeTests.tests end)
val () = TensorDtypeTestsMain.main ()
