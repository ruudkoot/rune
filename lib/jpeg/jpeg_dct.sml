(* ITU-T T.81 8x8 FDCT and IDCT (IJG ISLOW 13-bit fixed-point Loeffler-
   Ligtenberg-Moschytz and IEEE-754 double-precision cosine reference),
   ZigZag scan table, and Annex K.1 / IJG quantization tables. *)
structure JpegDct =
struct
  (* ZigZag index k (0..63) -> natural 8x8 row-major index (8*r + c). *)
  val zigzagToNatural : int vector = Vector.fromList [
     0,  1,  8, 16,  9,  2,  3, 10,
    17, 24, 32, 25, 18, 11,  4,  5,
    12, 19, 26, 33, 40, 48, 41, 34,
    27, 20, 13,  6,  7, 14, 21, 28,
    35, 42, 49, 56, 57, 50, 43, 36,
    29, 22, 15, 23, 30, 37, 44, 51,
    58, 59, 52, 45, 38, 31, 39, 46,
    53, 60, 61, 54, 47, 55, 62, 63
  ]

  (* Standard ITU-T T.81 Table K.1 luminance quantization table (natural order). *)
  val stdLumaQuant : int vector = Vector.fromList [
    16, 11, 10, 16,  24,  40,  51,  61,
    12, 12, 14, 19,  26,  58,  60,  55,
    14, 13, 16, 24,  40,  57,  69,  56,
    14, 17, 22, 29,  51,  87,  80,  62,
    18, 22, 37, 56,  68, 109, 103,  77,
    24, 35, 55, 64,  81, 104, 113,  92,
    49, 64, 78, 87, 103, 121, 120, 101,
    72, 92, 95, 98, 112, 100, 103,  99
  ]

  (* Standard ITU-T T.81 Table K.2 chrominance quantization table (natural order). *)
  val stdChromaQuant : int vector = Vector.fromList [
    17, 18, 24, 47, 99, 99, 99, 99,
    18, 21, 26, 66, 99, 99, 99, 99,
    24, 26, 56, 99, 99, 99, 99, 99,
    47, 66, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99
  ]

  (* IJG quality 1..100 scaling formula clamped to Baseline 1..255. *)
  fun scaleQuantTable (base : int vector, quality : int) : int vector =
    let
      val scale = if quality < 50 then 5000 div quality else 200 - 2 * quality
    in
      Vector.tabulate (64, fn i =>
        let val v = (Vector.sub (base, i) * scale + 50) div 100
        in JpegBits.clampInt (1, 255, v) end)
    end

  fun encodeDqtPayload (tables : (int * int vector) list) : Word8Vector.vector =
    let
      val b = JpegBits.bufNew 140
      fun emitOne (tq : int, qNat : int vector) =
        let
          val need16 = Vector.exists (fn v => v > 255) qNat
          val pq = if need16 then 1 else 0
          val () = JpegBits.bufPush8 (b, pq * 16 + tq)
          fun loop k =
            if k >= 64 then ()
            else
              let val v = Vector.sub (qNat, Vector.sub (zigzagToNatural, k))
              in
                if need16 then JpegBits.bufPush16 (b, v)
                else JpegBits.bufPush8 (b, v);
                loop (k + 1)
              end
        in
          loop 0
        end
      val () = List.app emitOne tables
    in
      JpegBits.bufToVector b
    end

  (* ---- IJG ISLOW 13-bit fixed-point LLM 8x8 IDCT ---- *)

  fun descale2 (x : int) : int = (x + 2) div 4
  fun descale5 (x : int) : int = (x + 16) div 32
  fun descale11 (x : int) : int = (x + 1024) div 2048
  fun descale15 (x : int) : int = (x + 16384) div 32768
  fun descale18 (x : int) : int = (x + 131072) div 262144

  fun idctLlm (coeffs : int array, coff : int, quant : int vector,
               precision : int, out : int array, outOff : int,
               outStride : int, ws : int array) : unit =
    let
      val levelShift = if precision = 12 then 2048 else 128
      val maxVal = if precision = 12 then 4095 else 255

      (* Pass 1: columns c = 0..7 *)
      fun clampCoef x = JpegBits.clampInt (~32768, 32767, x)
      fun pass1 c =
        if c >= 8 then ()
        else
          let
            val d0 = clampCoef (Array.sub (coeffs, coff + c)) * Vector.sub (quant, c)
            val d1 = clampCoef (Array.sub (coeffs, coff + 8 + c)) * Vector.sub (quant, 8 + c)
            val d2 = clampCoef (Array.sub (coeffs, coff + 16 + c)) * Vector.sub (quant, 16 + c)
            val d3 = clampCoef (Array.sub (coeffs, coff + 24 + c)) * Vector.sub (quant, 24 + c)
            val d4 = clampCoef (Array.sub (coeffs, coff + 32 + c)) * Vector.sub (quant, 32 + c)
            val d5 = clampCoef (Array.sub (coeffs, coff + 40 + c)) * Vector.sub (quant, 40 + c)
            val d6 = clampCoef (Array.sub (coeffs, coff + 48 + c)) * Vector.sub (quant, 48 + c)
            val d7 = clampCoef (Array.sub (coeffs, coff + 56 + c)) * Vector.sub (quant, 56 + c)
          in
            if d1 = 0 andalso d2 = 0 andalso d3 = 0 andalso d4 = 0
               andalso d5 = 0 andalso d6 = 0 andalso d7 = 0 then
              let val dc = d0 * 4
              in
                Array.update (ws, c, dc);
                Array.update (ws, 8 + c, dc);
                Array.update (ws, 16 + c, dc);
                Array.update (ws, 24 + c, dc);
                Array.update (ws, 32 + c, dc);
                Array.update (ws, 40 + c, dc);
                Array.update (ws, 48 + c, dc);
                Array.update (ws, 56 + c, dc)
              end
            else
              let
                (* Even part *)
                val z1e = (d2 + d6) * 4433
                val tmp2e = z1e + d6 * (~15137)
                val tmp3e = z1e + d2 * 6270
                val tmp0e = (d0 + d4) * 8192
                val tmp1e = (d0 - d4) * 8192
                val tmp10 = tmp0e + tmp3e
                val tmp13 = tmp0e - tmp3e
                val tmp11 = tmp1e + tmp2e
                val tmp12 = tmp1e - tmp2e

                (* Odd part *)
                val z1o = d7 + d1
                val z2o = d5 + d3
                val z3o = d7 + d3
                val z4o = d5 + d1
                val z5o = (z3o + z4o) * 9633
                val o0 = d7 * 2446
                val o1 = d5 * 16819
                val o2 = d3 * 25172
                val o3 = d1 * 12299
                val z1s = z1o * (~7373)
                val z2s = z2o * (~20995)
                val z3s = z3o * (~16069) + z5o
                val z4s = z4o * (~3196) + z5o
                val t0 = o0 + z1s + z3s
                val t1 = o1 + z2s + z4s
                val t2 = o2 + z2s + z3s
                val t3 = o3 + z1s + z4s
              in
                Array.update (ws, c, descale11 (tmp10 + t3));
                Array.update (ws, 56 + c, descale11 (tmp10 - t3));
                Array.update (ws, 8 + c, descale11 (tmp11 + t2));
                Array.update (ws, 48 + c, descale11 (tmp11 - t2));
                Array.update (ws, 16 + c, descale11 (tmp12 + t1));
                Array.update (ws, 40 + c, descale11 (tmp12 - t1));
                Array.update (ws, 24 + c, descale11 (tmp13 + t0));
                Array.update (ws, 32 + c, descale11 (tmp13 - t0))
              end;
            pass1 (c + 1)
          end

      (* Pass 2: rows r = 0..7 *)
      fun pass2 r =
        if r >= 8 then ()
        else
          let
            val wBase = r * 8
            val oBase = outOff + r * outStride
            val w0 = Array.sub (ws, wBase)
            val w1 = Array.sub (ws, wBase + 1)
            val w2 = Array.sub (ws, wBase + 2)
            val w3 = Array.sub (ws, wBase + 3)
            val w4 = Array.sub (ws, wBase + 4)
            val w5 = Array.sub (ws, wBase + 5)
            val w6 = Array.sub (ws, wBase + 6)
            val w7 = Array.sub (ws, wBase + 7)
          in
            if w1 = 0 andalso w2 = 0 andalso w3 = 0 andalso w4 = 0
               andalso w5 = 0 andalso w6 = 0 andalso w7 = 0 then
              let val dc = JpegBits.clampInt (0, maxVal, levelShift + descale5 w0)
              in
                Array.update (out, oBase, dc);
                Array.update (out, oBase + 1, dc);
                Array.update (out, oBase + 2, dc);
                Array.update (out, oBase + 3, dc);
                Array.update (out, oBase + 4, dc);
                Array.update (out, oBase + 5, dc);
                Array.update (out, oBase + 6, dc);
                Array.update (out, oBase + 7, dc)
              end
            else
              let
                val z1e = (w2 + w6) * 4433
                val tmp2e = z1e + w6 * (~15137)
                val tmp3e = z1e + w2 * 6270
                val tmp0e = (w0 + w4) * 8192
                val tmp1e = (w0 - w4) * 8192
                val tmp10 = tmp0e + tmp3e
                val tmp13 = tmp0e - tmp3e
                val tmp11 = tmp1e + tmp2e
                val tmp12 = tmp1e - tmp2e

                val z1o = w7 + w1
                val z2o = w5 + w3
                val z3o = w7 + w3
                val z4o = w5 + w1
                val z5o = (z3o + z4o) * 9633
                val o0 = w7 * 2446
                val o1 = w5 * 16819
                val o2 = w3 * 25172
                val o3 = w1 * 12299
                val z1s = z1o * (~7373)
                val z2s = z2o * (~20995)
                val z3s = z3o * (~16069) + z5o
                val z4s = z4o * (~3196) + z5o
                val t0 = o0 + z1s + z3s
                val t1 = o1 + z2s + z4s
                val t2 = o2 + z2s + z3s
                val t3 = o3 + z1s + z4s

                fun store (idx, v) =
                  Array.update (out, oBase + idx,
                    JpegBits.clampInt (0, maxVal, levelShift + descale18 v))
              in
                store (0, tmp10 + t3);
                store (7, tmp10 - t3);
                store (1, tmp11 + t2);
                store (6, tmp11 - t2);
                store (2, tmp12 + t1);
                store (5, tmp12 - t1);
                store (3, tmp13 + t0);
                store (4, tmp13 - t0)
              end;
            pass2 (r + 1)
          end
    in
      pass1 0;
      pass2 0
    end

  (* ---- IJG ISLOW 13-bit fixed-point LLM 8x8 FDCT + quantization ---- *)

  fun quantize8x (val8x : int, q : int) : int =
    let val q8 = q * 8
    in
      if val8x < 0 then ~((~val8x + (q8 div 2)) div q8)
      else (val8x + (q8 div 2)) div q8
    end

  fun fdctQuantLlm (src : int array, srcOff : int, srcStride : int,
                    quant : int vector, dst : int array, dstOff : int,
                    ws : int array) : unit =
    let
      (* Pass 1: rows r = 0..7 *)
      fun pass1 r =
        if r >= 8 then ()
        else
          let
            val sBase = srcOff + r * srcStride
            val wBase = r * 8
            val x0 = Array.sub (src, sBase) - 128
            val x1 = Array.sub (src, sBase + 1) - 128
            val x2 = Array.sub (src, sBase + 2) - 128
            val x3 = Array.sub (src, sBase + 3) - 128
            val x4 = Array.sub (src, sBase + 4) - 128
            val x5 = Array.sub (src, sBase + 5) - 128
            val x6 = Array.sub (src, sBase + 6) - 128
            val x7 = Array.sub (src, sBase + 7) - 128

            val tmp0 = x0 + x7
            val tmp7 = x0 - x7
            val tmp1 = x1 + x6
            val tmp6 = x1 - x6
            val tmp2 = x2 + x5
            val tmp5 = x2 - x5
            val tmp3 = x3 + x4
            val tmp4 = x3 - x4

            val tmp10 = tmp0 + tmp3
            val tmp13 = tmp0 - tmp3
            val tmp11 = tmp1 + tmp2
            val tmp12 = tmp1 - tmp2

            val z1e = (tmp12 + tmp13) * 4433
            val e2 = descale11 (z1e + tmp13 * 6270)
            val e6 = descale11 (z1e + tmp12 * (~15137))

            val z1o = tmp4 + tmp7
            val z2o = tmp5 + tmp6
            val z3o = tmp4 + tmp6
            val z4o = tmp5 + tmp7
            val z5o = (z3o + z4o) * 9633
            val o4 = tmp4 * 2446
            val o5 = tmp5 * 16819
            val o6 = tmp6 * 25172
            val o7 = tmp7 * 12299
            val z1s = z1o * (~7373)
            val z2s = z2o * (~20995)
            val z3s = z3o * (~16069) + z5o
            val z4s = z4o * (~3196) + z5o
          in
            Array.update (ws, wBase, (tmp10 + tmp11) * 4);
            Array.update (ws, wBase + 4, (tmp10 - tmp11) * 4);
            Array.update (ws, wBase + 2, e2);
            Array.update (ws, wBase + 6, e6);
            Array.update (ws, wBase + 7, descale11 (o4 + z1s + z3s));
            Array.update (ws, wBase + 5, descale11 (o5 + z2s + z4s));
            Array.update (ws, wBase + 3, descale11 (o6 + z2s + z3s));
            Array.update (ws, wBase + 1, descale11 (o7 + z1s + z4s));
            pass1 (r + 1)
          end

      (* Pass 2: columns c = 0..7 *)
      fun pass2 c =
        if c >= 8 then ()
        else
          let
            val w0 = Array.sub (ws, c)
            val w1 = Array.sub (ws, 8 + c)
            val w2 = Array.sub (ws, 16 + c)
            val w3 = Array.sub (ws, 24 + c)
            val w4 = Array.sub (ws, 32 + c)
            val w5 = Array.sub (ws, 40 + c)
            val w6 = Array.sub (ws, 48 + c)
            val w7 = Array.sub (ws, 56 + c)

            val tmp0 = w0 + w7
            val tmp7 = w0 - w7
            val tmp1 = w1 + w6
            val tmp6 = w1 - w6
            val tmp2 = w2 + w5
            val tmp5 = w2 - w5
            val tmp3 = w3 + w4
            val tmp4 = w3 - w4

            val tmp10 = tmp0 + tmp3
            val tmp13 = tmp0 - tmp3
            val tmp11 = tmp1 + tmp2
            val tmp12 = tmp1 - tmp2

            val z1e = (tmp12 + tmp13) * 4433
            val e2 = descale15 (z1e + tmp13 * 6270)
            val e6 = descale15 (z1e + tmp12 * (~15137))

            val z1o = tmp4 + tmp7
            val z2o = tmp5 + tmp6
            val z3o = tmp4 + tmp6
            val z4o = tmp5 + tmp7
            val z5o = (z3o + z4o) * 9633
            val o4 = tmp4 * 2446
            val o5 = tmp5 * 16819
            val o6 = tmp6 * 25172
            val o7 = tmp7 * 12299
            val z1s = z1o * (~7373)
            val z2s = z2o * (~20995)
            val z3s = z3o * (~16069) + z5o
            val z4s = z4o * (~3196) + z5o

            fun put (row, val8x) =
              let val idx = row * 8 + c
              in Array.update (dst, dstOff + idx, quantize8x (val8x, Vector.sub (quant, idx))) end
          in
            put (0, descale2 (tmp10 + tmp11));
            put (4, descale2 (tmp10 - tmp11));
            put (2, e2);
            put (6, e6);
            put (7, descale15 (o4 + z1s + z3s));
            put (5, descale15 (o5 + z2s + z4s));
            put (3, descale15 (o6 + z2s + z3s));
            put (1, descale15 (o7 + z1s + z4s));
            pass2 (c + 1)
          end
    in
      pass1 0;
      pass2 0
    end

  (* ---- IEEE-754 double-precision reference 8x8 FDCT & IDCT ---- *)

  (* Orthonormal 1D DCT-II basis matrix: cosM[8*k + x] = 0.5 * alpha(k) * cos((2x+1)*k*pi/16). *)
  val cosM : real vector =
    let
      val invSqrt2 = 1.0 / Math.sqrt 2.0
    in
      Vector.tabulate (64, fn idx =>
        let
          val k = idx div 8
          val x = idx mod 8
          val alpha = if k = 0 then invSqrt2 else 1.0
          val angle = Real.fromInt ((2 * x + 1) * k) * Math.pi / 16.0
        in
          0.5 * alpha * Math.cos angle
        end)
    end

  fun idctFloat (coeffs : int array, coff : int, quant : int vector,
                 precision : int, out : int array, outOff : int,
                 outStride : int, ws : real array) : unit =
    let
      val levelShift = if precision = 12 then 2048.0 else 128.0
      val maxVal = if precision = 12 then 4095 else 255
      val maxValR = Real.fromInt maxVal

      (* Pass 1: columns (ws[8*r + c] = sum_u cosM[8*u + r] * deq[8*u + c]) *)
      fun pass1 r =
        if r >= 8 then ()
        else
          let
            fun col c =
              if c >= 8 then ()
              else
                let
                  fun sumU (u, acc) =
                    if u >= 8 then acc
                    else
                      let
                        val idx = u * 8 + c
                        val coef = JpegBits.clampInt (~32768, 32767, Array.sub (coeffs, coff + idx))
                        val deq = Real.fromInt (coef * Vector.sub (quant, idx))
                      in
                        sumU (u + 1, acc + Vector.sub (cosM, u * 8 + r) * deq)
                      end
                in
                  Array.update (ws, r * 8 + c, sumU (0, 0.0));
                  col (c + 1)
                end
          in
            col 0;
            pass1 (r + 1)
          end

      (* Pass 2: rows (s[r, x] = sum_v ws[8*r + v] * cosM[8*v + x]) *)
      fun pass2 r =
        if r >= 8 then ()
        else
          let
            val wBase = r * 8
            val oBase = outOff + r * outStride
            fun col x =
              if x >= 8 then ()
              else
                let
                  fun sumV (v, acc) =
                    if v >= 8 then acc
                    else sumV (v + 1, acc + Array.sub (ws, wBase + v) * Vector.sub (cosM, v * 8 + x))
                  val s = sumV (0, 0.0) + levelShift
                  val iv =
                    if not (Real.isFinite s) orelse s <= 0.0 then 0
                    else if s >= maxValR then maxVal
                    else JpegBits.clampInt (0, maxVal, Real.floor (s + 0.5))
                in
                  Array.update (out, oBase + x, iv);
                  col (x + 1)
                end
          in
            col 0;
            pass2 (r + 1)
          end
    in
      pass1 0;
      pass2 0
    end

  fun fdctQuantFloat (src : int array, srcOff : int, srcStride : int,
                      quant : int vector, dst : int array, dstOff : int,
                      ws : real array) : unit =
    let
      (* Pass 1: rows (ws[8*r + v] = sum_x (src[r,x]-128) * cosM[8*v + x]) *)
      fun pass1 r =
        if r >= 8 then ()
        else
          let
            val sBase = srcOff + r * srcStride
            val wBase = r * 8
            fun col v =
              if v >= 8 then ()
              else
                let
                  fun sumX (x, acc) =
                    if x >= 8 then acc
                    else
                      let val sv = Real.fromInt (Array.sub (src, sBase + x) - 128)
                      in sumX (x + 1, acc + sv * Vector.sub (cosM, v * 8 + x)) end
                in
                  Array.update (ws, wBase + v, sumX (0, 0.0));
                  col (v + 1)
                end
          in
            col 0;
            pass1 (r + 1)
          end

      (* Pass 2: columns (F[u,v] = sum_r cosM[8*u + r] * ws[8*r + v]) *)
      fun pass2 u =
        if u >= 8 then ()
        else
          let
            fun col v =
              if v >= 8 then ()
              else
                let
                  fun sumR (r, acc) =
                    if r >= 8 then acc
                    else sumR (r + 1, acc + Vector.sub (cosM, u * 8 + r) * Array.sub (ws, r * 8 + v))
                  val f = sumR (0, 0.0)
                  val idx = u * 8 + v
                  val rq = Real.fromInt (Vector.sub (quant, idx))
                  val qv =
                    if f < 0.0 then ~(Real.trunc (~f / rq + 0.5))
                    else Real.trunc (f / rq + 0.5)
                in
                  Array.update (dst, dstOff + idx, qv);
                  col (v + 1)
                end
          in
            col 0;
            pass2 (u + 1)
          end
    in
      pass1 0;
      pass2 0
    end
end
